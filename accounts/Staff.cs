using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Npgsql;

namespace Bay13.Accounts;

/// What the match server says every few seconds: who's on it, and the last kick it's heard of.
public sealed record Checking(Playing[] Who, long After);
/// Tier 0 is waiting for a match.
public sealed record Playing(long Account, int Tier);
/// Said is what they'd said in the match that whoever's reporting them could hear.
public sealed record Reporting(long By, long About, string Reason, int Tier, Told[]? Said = null);
/// At is seconds since 1970.
public sealed record Told(long At, string? Said);

/// Whoever looks after the game: what's been reported, who can't play, and the page they see to it on (/staff).
public sealed partial class Staff(NpgsqlDataSource data, Store store, Settings settings) {
	const string COOKIE = "bay13-staff", WAY = "bay13-staff-way";
	const int EACH_DAY = 10; // reports from one player
	static readonly TimeSpan SIGNED_IN = TimeSpan.FromHours(12);
	static readonly TimeSpan FRESH = TimeSpan.FromSeconds(45); // after that the match server's gone quiet
	static readonly Dictionary<string, string> REASONS = new() { ["cheating"] = "Cheating", ["name"] = "Offensive name", ["spoiling"] = "Spoiling it for their own team", ["other"] = "Something else", ["chat"] = "Offensive chat" };
	static readonly int[] MINUTES = [5, 15, 30, 60], DAYS = [1, 7, 30, 0];

	sealed record Member(long Account, string Name, bool Owner);
	(DateTime At, Playing[] Who) _on = (DateTime.MinValue, []);
	/// Who's on the match server, or nobody if it hasn't said lately.
	public Playing[] On => DateTime.UtcNow - _on.At < FRESH ? _on.Who : [];

	[GeneratedRegex("[0-9]{17}")]
	private static partial Regex SteamId();

	// --- What the match server asks ---

	/// Said is what they'd said to whoever's reporting them (Chat.Quote).
	public Task Report(Reporting one, string said) => store.Whole(async on => {
		if (!REASONS.ContainsKey(one.Reason ?? "") || one.By == one.About) throw new Trouble("That isn't a report");
		await Store.Say(on, "select 1 from accounts where id = $1 for update", one.By).ExecuteScalarAsync(); // one at a time from each player
		// Saying it again the same day adds nothing but what they've said since. What they say and what they do are apart
		await Store.Say(on, "update reports set said = $3 where teller = $1 and about = $2 and done is null and made > now() - interval '1 day' and (reason = 'chat') = ($4 = 'chat')", one.By, one.About, said, one.Reason!).ExecuteNonQueryAsync();
		await Store.Say(on, """
			insert into reports (teller, about, named, reason, tier, said) select $1, a.id, a.named, $3, $4, $6 from accounts a where a.id = $2 and exists (select from accounts where id = $1)
				and not exists (select from reports where teller = $1 and about = $2 and made > now() - interval '1 day' and (reason = 'chat') = ($3 = 'chat'))
				and (select count(*) from reports where teller = $1 and made > now() - interval '1 day') < $5
			""", one.By, one.About, one.Reason!, one.Tier, (long)EACH_DAY, said).ExecuteNonQueryAsync();
		return 0;
	});

	/// Who it's to send away, who can't say anything, and when it's to restart (seconds since 1970, or 0).
	public async Task<object> Orders(Checking said) {
		if (said.Who == null || said.Who.Length > 1000) throw new Trouble("That isn't who's playing");
		_on = (DateTime.UtcNow, said.Who);
		await using var on = await data.OpenConnectionAsync();
		var kicks = new List<object>();
		await using (var got = await Store.Say(on, "select id, account from kicks where id > $1 and made > now() - interval '2 minutes' order by id", said.After).ExecuteReaderAsync())
			while (await got.ReadAsync()) kicks.Add(new { id = got.GetInt64(0), account = got.GetInt64(1) });
		var banned = new List<long>();
		await using (var got = await Store.Say(on, "select account from bans where account = any($1) and (until is null or until > now())", said.Who.Select(one => one.Account).ToArray()).ExecuteReaderAsync())
			while (await got.ReadAsync()) banned.Add(got.GetInt64(0));
		var hushed = new List<long>();
		await using (var got = await Store.Say(on, "select account from silences where account = any($1) and (until is null or until > now())", said.Who.Select(one => one.Account).ToArray()).ExecuteReaderAsync())
			while (await got.ReadAsync()) hushed.Add(got.GetInt64(0));
		var due = await Store.Say(on, "select extract(epoch from due)::bigint from restart where due > now() - interval '5 minutes'").ExecuteScalarAsync() as long? ?? 0;
		return new { kicks, banned, hushed, restart = due };
	}

	/// Why they can't play, or null if they can.
	public async Task<string?> Bars(long account) {
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, "select until from bans where account = $1 and (until is null or until > now())", account).ExecuteReaderAsync();
		if (!await got.ReadAsync()) return null;
		return got.IsDBNull(0) ? "You've been banned from playing online." : $"You've been banned from playing online until {got.GetDateTime(0):d MMMM, HH:mm} UTC.";
	}

	/// Why they can't say anything, or null if they can. Somebody who can't play can't talk either.
	public async Task<string?> Hushes(long account) {
		if (await Bars(account) is string why) return why;
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, "select until from silences where account = $1 and (until is null or until > now())", account).ExecuteReaderAsync();
		if (!await got.ReadAsync()) return null;
		return got.IsDBNull(0) ? "You've been banned from chat." : $"You've been banned from chat until {got.GetDateTime(0):d MMMM, HH:mm} UTC.";
	}

	// --- Signing in to the page ---

	(string Provider, string Subject) Owner => settings.Pretend ? ("pretend", "1") : ("steam", settings.Owner);
	static byte[] Hash(string secret) => SHA256.HashData(Encoding.UTF8.GetBytes(secret));
	string Back(string way) => settings.At("/staff/back?way=" + Convert.ToHexString(Hash(way)));
	bool IsOurs(HttpContext on) => on.Request.Headers.Origin == settings.At("");
	CookieOptions Kept(TimeSpan time) => new() { HttpOnly = true, Secure = settings.Address.Scheme == "https", SameSite = SameSiteMode.Lax, Path = "/staff", MaxAge = time };

	/// Looked up each time, so somebody who's no longer staff is out at once.
	async Task<Member?> Who(HttpContext asked) {
		if (asked.Request.Cookies[COOKIE] is not { Length: > 0 } token) return null;
		await using var on = await data.OpenConnectionAsync();
		return await Find(on, "a.id = (select account from staff_sessions where token = $3 and until > now())", Hash(token));
	}

	async Task<Member?> Find(NpgsqlConnection on, string where, object with) {
		await using var got = await Store.Say(on, $"""
			select * from (select a.id, a.named, exists (select from identities i where i.account = a.id and i.provider = $1 and i.subject = $2) as owns from accounts a where {where}) one
			where owns or exists (select from staff where account = one.id)
			""", Owner.Provider, Owner.Subject, with).ExecuteReaderAsync();
		return await got.ReadAsync() ? new(got.GetInt64(0), got.GetString(1), got.GetBoolean(2)) : null;
	}

	async Task<IResult> Enter(HttpContext asked, string provider, string subject) {
		await using var on = await data.OpenConnectionAsync();
		if (await Find(on, "a.id = (select account from identities where provider || ':' || subject = $3)", provider + ":" + subject) is not Member who)
			return Pages.Failed("That Steam account isn't staff. If it should be, it has to have signed in to the game once first.", 403);
		var token = Store.Secret();
		await Store.Say(on, "delete from staff_sessions where until < now()").ExecuteNonQueryAsync();
		await Store.Say(on, "insert into staff_sessions (token, account, until) values ($1, $2, now() + $3)", Hash(token), who.Account, SIGNED_IN).ExecuteNonQueryAsync();
		asked.Response.Cookies.Append(COOKIE, token, Kept(SIGNED_IN));
		return Results.Redirect("/staff");
	}

	public void Map(WebApplication app) {
		app.MapGet("/staff", async (string? find, HttpContext on) => await Who(on) is Member who ? await Page(who, find?.Trim() ?? "") : Pages.StaffOnly(settings.Pretend));
		app.MapPost("/staff/signin", (HttpContext on) => {
			if (!IsOurs(on)) return Results.StatusCode(403);
			var way = Store.Secret();
			on.Response.Cookies.Append(WAY, way, Kept(Store.SIGNING_IN));
			return Results.Redirect(Steam.Page(Back(way), settings.At("/")));
		}).RequireRateLimiting("start");
		app.MapGet("/staff/back", async (string? way, HttpContext on, Steam steam) => {
			var mine = on.Request.Cookies[WAY] ?? ""; // only the browser that set out can come back
			if (mine == "" || way != Convert.ToHexString(Hash(mine))) return Pages.Failed("That link's too old, or it's from another browser.", 410);
			string? who;
			try { who = await steam.Who(on.Request.Query, Back(mine)); }
			catch (Exception why) when (why is HttpRequestException or TaskCanceledException) { return Pages.Failed("Steam isn't answering.", 502); }
			on.Response.Cookies.Delete(WAY, new CookieOptions { Path = "/staff" });
			return who == null ? Pages.Failed("Steam didn't sign you in.") : await Enter(on, "steam", who);
		});
		if (settings.Pretend)
			app.MapPost("/staff/pretend/{who:int:range(1,99)}", async (int who, HttpContext on) => IsOurs(on) ? await Enter(on, "pretend", who.ToString()) : Results.StatusCode(403));

		void Press(string what, Func<Member, IFormCollection, NpgsqlConnection, Task> does) => app.MapPost("/staff/" + what, async (HttpContext on) => {
			if (!IsOurs(on) || !on.Request.HasFormContentType) return Results.StatusCode(403); // only from our own page
			if (await Who(on) is not Member who) return Results.Redirect("/staff");
			var said = await on.Request.ReadFormAsync();
			try { await store.Whole(async line => { await does(who, said, line); return 0; }); }
			catch (Trouble why) { return Pages.Refused(why.Message); }
			return Results.Redirect("/staff");
		});
		Press("signout", (who, _, on) => Store.Say(on, "delete from staff_sessions where account = $1", who.Account).ExecuteNonQueryAsync());
		Press("kick", async (who, said, on) => await Kick(on, who, await Allowed(on, who, said)));
		Press("ban", async (who, said, on) => {
			var about = await Allowed(on, who, said);
			var days = Number(said, "days");
			if (!DAYS.Contains((int)days)) throw new Trouble("That isn't how long somebody can be banned for");
			var chat = said["only"] == "chat";
			await Store.Say(on, $"insert into {(chat ? "silences" : "bans")} (account, until, made_by) values ($1, case when $2 > 0 then now() + $2 * interval '1 day' end, $3) on conflict (account) do update set until = excluded.until, made_by = excluded.made_by, made = now()",
				about, (int)days, who.Account).ExecuteNonQueryAsync();
			if (!chat) await Kick(on, who, about);
			await Done(on, who, about);
		});
		Press("unban", (_, said, on) => Store.Say(on, $"delete from {(said["only"] == "chat" ? "silences" : "bans")} where account = $1", Number(said, "account")).ExecuteNonQueryAsync());
		Press("done", (who, said, on) => Done(on, who, Number(said, "account")));
		Press("restart", async (_, said, on) => {
			var minutes = Number(said, "minutes");
			await Store.Say(on, "delete from restart").ExecuteNonQueryAsync();
			if (minutes == 0) return;
			if (!MINUTES.Contains((int)minutes)) throw new Trouble("That isn't when it can restart");
			await Store.Say(on, "insert into restart (due) values (now() + $1 * interval '1 minute')", (int)minutes).ExecuteNonQueryAsync();
		});
		Press("add", async (who, said, on) => {
			if (!who.Owner) throw new Trouble("Only the owner can say who's staff");
			var account = said["account"].ToString() != "" ? Number(said, "account")
				: await Store.Say(on, "select account from identities where provider = 'steam' and subject = $1", SteamId().Match(said["steam"].ToString()).Value).ExecuteScalarAsync() as long?
					?? throw new Trouble("Nobody with that Steam ID has signed in to the game yet. They have to do that once first. It's the 17 numbers in their profile's address.");
			await Store.Say(on, "insert into staff (account) select id from accounts where id = $1 on conflict do nothing", account).ExecuteNonQueryAsync();
		});
		Press("remove", async (who, said, on) => {
			if (!who.Owner) throw new Trouble("Only the owner can say who's staff");
			await Store.Say(on, "delete from staff where account = $1", Number(said, "account")).ExecuteNonQueryAsync();
		});
	}

	static long Number(IFormCollection said, string which) => long.TryParse(said[which], out var number) ? number : throw new Trouble("That isn't a number");

	/// Whoever it's about, if this one can do anything to them: nobody can to the owner, and only the owner can to staff.
	async Task<long> Allowed(NpgsqlConnection on, Member who, IFormCollection said) {
		var about = Number(said, "account");
		if (await Store.Say(on, "select 1 from accounts where id = $1", about).ExecuteScalarAsync() is null) throw new Trouble("There's no such player");
		if (await Find(on, "a.id = $3", about) is Member other && (other.Owner || !who.Owner)) throw new Trouble("You can't do that to staff");
		return about;
	}

	static Task Kick(NpgsqlConnection on, Member who, long about) => Store.Say(on, "insert into kicks (account, made_by) values ($1, $2)", about, who.Account).ExecuteNonQueryAsync();
	static Task Done(NpgsqlConnection on, Member who, long about) => Store.Say(on, "update reports set done = now(), done_by = $2 where about = $1 and done is null", about, who.Account).ExecuteNonQueryAsync();

	// --- The page ---

	static string Safe(string said) => WebUtility.HtmlEncode(said);
	static string Button(string what, string says, string kind = "", params (string, object)[] with) =>
		$"<form method=\"post\" action=\"/staff/{what}\">{string.Concat(with.Select(one => $"<input type=\"hidden\" name=\"{one.Item1}\" value=\"{one.Item2}\">"))}<button class=\"{kind}\">{says}</button></form>";
	static string Ban(long account) => $"<form method=\"post\" action=\"/staff/ban\"><input type=\"hidden\" name=\"account\" value=\"{account}\"><select name=\"days\" aria-label=\"How long for\">"
		+ string.Concat(DAYS.Select(days => $"<option value=\"{days}\">{(days == 0 ? "For good" : days == 1 ? "1 day" : days + " days")}</option>")) + "</select><button class=\"bad\">Ban</button><button name=\"only\" value=\"chat\">Ban from chat</button></form>";
	static string Ago(DateTime when) => (DateTime.UtcNow - when) switch {
		{ TotalMinutes: < 2 } => "just now", { TotalHours: < 2 } since => $"{since.TotalMinutes:0} minutes ago", { TotalDays: < 2 } since => $"{since.TotalHours:0} hours ago", var since => $"{since.TotalDays:0} days ago",
	};

	async Task<IResult> Page(Member who, string find) {
		await using var on = await data.OpenConnectionAsync();
		async Task<List<object?[]>> Rows(string sql, params object[] with) {
			var all = new List<object?[]>();
			await using var got = await Store.Say(on, sql, with).ExecuteReaderAsync();
			while (await got.ReadAsync()) all.Add([.. Enumerable.Range(0, got.FieldCount).Select(i => got.IsDBNull(i) ? null : got.GetValue(i))]);
			return all;
		}
		const string STEAM = "(select subject from identities where account = a.id and provider = 'steam' limit 1)";
		static string Name(object? named, object? steam) => steam is string id ? $"<a href=\"https://steamcommunity.com/profiles/{id}\" rel=\"noreferrer\" target=\"_blank\">{Safe((string)named!)}</a>" : Safe((string)named!);
		var page = new StringBuilder($"<header><h1>Bay 13: staff</h1><span>{Safe(who.Name)}{(who.Owner ? ", owner" : "")}</span><a href=\"/staff\">Refresh</a>{Button("signout", "Sign out")}</header>");

		page.Append("<h2>Reports</h2>");
		var reports = await Rows($"""
			select a.id, a.named, {STEAM}, r.reason, r.made, coalesce(t.named, 'Someone who has left'), r.named, r.tier, r.said from reports r join accounts a on a.id = r.about left join accounts t on t.id = r.teller
			where r.done is null order by max(r.made) over (partition by r.about) desc, r.about, r.made desc limit 300
			""");
		if (reports.Count == 0) page.Append("<p class=\"note\">Nothing to look at.</p>");
		foreach (var about in reports.GroupBy(one => (long)one[0]!)) {
			var first = about.First();
			page.Append($"<section><div class=\"row\"><b>{Name(first[1], first[2])}</b><span class=\"note\">{about.Count()} {(about.Count() == 1 ? "report" : "reports")}</span>{Button("done", "Nothing to do", "", ("account", about.Key))}{Button("kick", "Kick", "", ("account", about.Key))}{Ban(about.Key)}</div><ul>");
			foreach (var one in about)
				page.Append($"<li>{REASONS.GetValueOrDefault((string)one[3]!, "Something else")}{((string)one[6]! != (string)one[1]! ? $" (called {Safe((string)one[6]!)} then)" : "")} <span class=\"note\">from {Safe((string)one[5]!)}, {((int)one[7]! > 0 ? $"tier {one[7]}" : "outside a match")}, {Ago((DateTime)one[4]!)}</span>{((string)one[8]! != "" ? $"<blockquote>{Safe((string)one[8]!)}</blockquote>" : "")}</li>");
			page.Append("</ul></section>");
		}

		var (at, playing) = _on;
		page.Append("<h2>On now</h2>");
		if (DateTime.UtcNow - at > FRESH) page.Append("<p class=\"note\">The match server isn't saying. It may be down.</p>");
		else if (playing.Length == 0) page.Append("<p class=\"note\">Nobody.</p>");
		else foreach (var one in await Rows($"select a.id, a.named, {STEAM} from accounts a where id = any($1) order by lower(named)", playing.Select(one => one.Account).ToArray())) {
			var tier = playing.First(on => on.Account == (long)one[0]!).Tier;
			page.Append($"<div class=\"row\"><b>{Name(one[1], one[2])}</b><span class=\"note\">{(tier > 0 ? $"in a tier {tier} match" : "waiting for a match")}</span>{Button("kick", "Kick", "", ("account", one[0]!))}{Ban((long)one[0]!)}</div>");
		}

		page.Append("<h2>Restarting</h2>");
		var due = (await Rows("select due from restart where due > now()")).FirstOrDefault()?[0] as DateTime?;
		page.Append(due is DateTime then ? $"<div class=\"row\"><b>In {Math.Ceiling((then - DateTime.UtcNow).TotalMinutes):0} minutes</b><span class=\"note\">Everyone's being told. Matches end then, and are paid for.</span>{Button("restart", "Call it off", "", ("minutes", 0))}</div>"
			: $"<p class=\"note\">Warns everyone playing, and ends their matches when it's time. It doesn't restart the server itself.</p><div class=\"row\">{string.Concat(MINUTES.Select(many => Button("restart", $"In {many} minutes", "", ("minutes", many))))}</div>");

		page.Append($"<h2>Players</h2><form class=\"find\" action=\"/staff\"><input name=\"find\" value=\"{Safe(find)}\" maxlength=\"40\" placeholder=\"Name, or Steam ID\" aria-label=\"Name, or Steam ID\"><button>Find</button></form>");
		page.Append($"<p class=\"note\">{(find == "" ? "Whoever's been on most lately." : "Everyone that fits.")}</p>");
		foreach (var one in await Rows($"""
			select a.id, a.named, {STEAM}, a.seen, exists (select from bans where account = a.id and (until is null or until > now())), exists (select from staff where account = a.id), exists (select from silences where account = a.id and (until is null or until > now())) from accounts a
			where $1 = '' or strpos(lower(a.named), lower($1)) > 0 or exists (select from identities where account = a.id and subject = $1) order by a.seen desc limit 25
			""", find))
			page.Append($"<div class=\"row\"><b>{Name(one[1], one[2])}</b><span class=\"note\">{((bool)one[4]! ? "banned, " : "")}{((bool)one[6]! ? "banned from chat, " : "")}{((bool)one[5]! ? "staff, " : "")}seen {Ago((DateTime)one[3]!)}</span>{(who.Owner && !(bool)one[5]! && (long)one[0]! != who.Account ? Button("add", "Make staff", "", ("account", one[0]!)) : "")}{Ban((long)one[0]!)}</div>");

		page.Append("<h2>Banned</h2>");
		var bans = await Rows($"select a.id, a.named, {STEAM}, b.until, m.named, b.chat from (select account, until, made_by, made, false as chat from bans union all select account, until, made_by, made, true from silences) b join accounts a on a.id = b.account left join accounts m on m.id = b.made_by where b.until is null or b.until > now() order by b.made desc");
		if (bans.Count == 0) page.Append("<p class=\"note\">Nobody.</p>");
		foreach (var one in bans)
			page.Append($"<div class=\"row\"><b>{Name(one[1], one[2])}</b><span class=\"note\">{((bool)one[5]! ? "from chat " : "")}{(one[3] is DateTime until ? $"until {until:d MMM, HH:mm} UTC" : "for good")}{(one[4] is string by ? ", by " + Safe(by) : "")}</span>{Button("unban", (bool)one[5]! ? "Let them talk" : "Let them back", "", ("account", one[0]!), ("only", (bool)one[5]! ? "chat" : ""))}</div>");

		page.Append("<h2>Staff</h2>");
		var staff = await Rows($"select a.id, a.named, {STEAM} from staff s join accounts a on a.id = s.account order by lower(a.named)");
		if (staff.Count == 0) page.Append("<p class=\"note\">Only the owner.</p>");
		foreach (var one in staff) page.Append($"<div class=\"row\"><b>{Name(one[1], one[2])}</b><span class=\"note\"></span>{(who.Owner ? Button("remove", "Not staff any more", "", ("account", one[0]!)) : "")}</div>");
		if (who.Owner) page.Append("<form class=\"find\" method=\"post\" action=\"/staff/add\"><input name=\"steam\" maxlength=\"120\" placeholder=\"Steam ID, or their profile's address\" aria-label=\"Steam ID, or their profile's address\"><button>Make staff</button></form>");
		return Pages.Wide("staff", page.ToString());
	}
}
