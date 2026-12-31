using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Npgsql;

namespace Bay13.Accounts;

/// What someone has, as the game's told it.
public sealed record Stash(long Id, string Name, long Bolts, int[] Tech, int[] Known, Dictionary<int, int> Own, Guid Uid, bool Taught, int Climbed);
/// All of what somebody has, as the game keeps it.
public sealed record Having(int[] Points, long Bolts, int[] Known, Dictionary<int, int> Own, int Climbed = 0);

/// Everything that's said to the database, along with Garage, Battles and Challenges. Nothing else touches it.
public sealed class Store(NpgsqlDataSource data, Rules rules) {
	public static readonly TimeSpan SIGNING_IN = TimeSpan.FromMinutes(10);
	static readonly TimeSpan SIGNED_IN = TimeSpan.FromDays(90); // from when they last played
	static readonly TimeSpan PASS = TimeSpan.FromMinutes(2);
	const long LOCK = 13_2014; // so only one copy of this brings the database up to date
	const string CODE = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // nothing that looks like something else

	public static string Secret() => Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
	static byte[] Hash(string secret) => SHA256.HashData(Encoding.UTF8.GetBytes(secret));

	internal static NpgsqlCommand Say(NpgsqlConnection on, string sql, params object[] with) {
		var made = new NpgsqlCommand(sql, on);
		foreach (var one in with) made.Parameters.Add(new NpgsqlParameter { Value = one });
		return made;
	}

	/// All of it happens, or none of it does.
	internal async Task<T> Whole<T>(Func<NpgsqlConnection, Task<T>> work) {
		await using var on = await data.OpenConnectionAsync();
		await using var all = await on.BeginTransactionAsync();
		var got = await work(on);
		await all.CommitAsync();
		return got;
	}

	// --- Bringing it up to date ---

	/// Runs whichever of sql/ this database hasn't had, in order. Never change one that's been released: add another.
	public Task Update() => Whole(async on => {
		await Say(on, "select pg_advisory_xact_lock($1)", LOCK).ExecuteNonQueryAsync();
		await Say(on, "create table if not exists updates (name text primary key, made timestamptz not null default now())").ExecuteNonQueryAsync();
		var from = typeof(Store).Assembly;
		foreach (var name in from.GetManifestResourceNames().Where(name => name.StartsWith("sql/")).Order(StringComparer.Ordinal)) {
			if (await Say(on, "insert into updates (name) values ($1) on conflict do nothing", name).ExecuteNonQueryAsync() == 0) continue;
			using var text = new StreamReader(from.GetManifestResourceStream(name)!);
			await Say(on, await text.ReadToEndAsync()).ExecuteNonQueryAsync();
		}
		return 0;
	});

	public async Task<bool> Works() {
		await using var on = await data.OpenConnectionAsync();
		return await Say(on, "select 1").ExecuteScalarAsync() is 1;
	}

	// --- Signing in ---

	/// The game's asked to. Id goes to the browser, secret stays with the game, and both show the code.
	public Task<(string Id, string Secret, string Code)> Start() => Whole(async on => {
		await Say(on, "delete from signins where until < now()").ExecuteNonQueryAsync();
		await Say(on, "delete from sessions where until < now()").ExecuteNonQueryAsync();
		var (id, secret, code) = (Secret(), Secret(), RandomNumberGenerator.GetString(CODE, 5));
		await Say(on, "insert into signins (id, secret, code, until) values ($1, $2, $3, now() + $4)", id, Hash(secret), code, SIGNING_IN).ExecuteNonQueryAsync();
		return (id, secret, code);
	});

	/// The code of one that's still waiting for somebody.
	public async Task<string?> Code(string id) {
		await using var on = await data.OpenConnectionAsync();
		return await Say(on, "select code from signins where id = $1 and account is null and until > now()", id).ExecuteScalarAsync() as string;
	}

	/// From here on only this browser can finish it.
	public async Task<bool> Take(string id, string browser) {
		await using var on = await data.OpenConnectionAsync();
		return await Say(on, "update signins set browser = $2 where id = $1 and account is null and until > now()", id, Hash(browser)).ExecuteNonQueryAsync() == 1;
	}

	public async Task<bool> IsTaken(string id, string browser) {
		await using var on = await data.OpenConnectionAsync();
		return await Say(on, "select 1 from signins where id = $1 and browser = $2 and account is null and until > now()", id, Hash(browser)).ExecuteScalarAsync() is 1;
	}

	/// That's who it is. Makes them an account if they've never been. Named is what they're called there now, and here from now on, if it's known.
	public Task<bool> Finish(string id, string browser, string provider, string subject, string? named = null) => Whole(async on => {
		// The same person twice at once would make two accounts, so they go one after the other
		await Say(on, "select pg_advisory_xact_lock(hashtextextended($1, 0))", provider + ":" + subject).ExecuteNonQueryAsync();
		if (await Say(on, "select 1 from signins where id = $1 and browser = $2 and account is null and until > now() for update", id, Hash(browser)).ExecuteScalarAsync() is null)
			return false;
		if (await Say(on, "select account from identities where provider = $1 and subject = $2", provider, subject).ExecuteScalarAsync() is not long account) {
			var tech = new int[rules.Tiers];
			tech[0] = rules.StartTech;
			account = (long)(await Say(on, "insert into accounts (named, bolts, tech) values ($1, $2, $3) returning id", named ?? "Player", (long)rules.StartBolts, tech).ExecuteScalarAsync())!;
			await Say(on, "insert into identities (provider, subject, account) values ($1, $2, $3)", provider, subject, account).ExecuteNonQueryAsync();
			foreach (var (kind, about) in rules.Kinds.Where(one => one.Value.Start > 0))
				await Say(on, "insert into owned (account, kind, many) values ($1, $2, $3)", account, kind, about.Start).ExecuteNonQueryAsync();
			await Say(on, "insert into ledger (account, request, what, bolts, tier, tech) values ($1, $2, 'start', $3, 1, $4)", account, Guid.NewGuid(), (long)rules.StartBolts, rules.StartTech).ExecuteNonQueryAsync();
		}
		else if (named != null)
			await Say(on, "update accounts set named = $2 where id = $1", account, named).ExecuteNonQueryAsync();
		await Say(on, "update signins set account = $2 where id = $1", id, account).ExecuteNonQueryAsync();
		return true;
	});

	public enum Waiting { Gone, Still, Done }

	/// The game asking whether it's worked yet. What it's given then is only ever given once.
	public Task<(Waiting, string Token)> Claim(string id, string secret) => Whole(async on => {
		var found = await Say(on, "select coalesce(account, 0) from signins where id = $1 and secret = $2 and until > now() for update", id, Hash(secret)).ExecuteScalarAsync();
		if (found is not long account) return (Waiting.Gone, "");
		if (account == 0) return (Waiting.Still, "");
		var token = Secret();
		await Say(on, "delete from signins where id = $1", id).ExecuteNonQueryAsync();
		await Say(on, "insert into sessions (token, account, until) values ($1, $2, now() + $3)", Hash(token), account, SIGNED_IN).ExecuteNonQueryAsync();
		return (Waiting.Done, token);
	});

	/// Whose that is, or null.
	public async Task<long?> Who(string token) {
		await using var on = await data.OpenConnectionAsync();
		return await Say(on, """
			with whose as (update sessions set until = now() + $2 where token = $1 and until > now() returning account)
			update accounts set seen = now() from whose where id = whose.account returning id
			""", Hash(token), SIGNED_IN).ExecuteScalarAsync() as long?;
	}

	public async Task SignOut(string token) {
		await using var on = await data.OpenConnectionAsync();
		await Say(on, "delete from sessions where token = $1", Hash(token)).ExecuteNonQueryAsync();
	}

	// --- Getting into a match ---

	/// Something to show the match server, once and soon.
	public Task<string> Pass(long account) => Whole(async on => {
		var pass = Secret();
		await Say(on, "delete from passes where until < now()").ExecuteNonQueryAsync();
		await Say(on, "insert into passes (pass, account, until) values ($1, $2, now() + $3)", Hash(pass), account, PASS).ExecuteNonQueryAsync();
		return pass;
	});

	/// Whose it was, and what they have, or null. That's it used.
	public Task<Stash?> Enter(string pass) => Whole<Stash?>(async on =>
		await Say(on, "delete from passes where pass = $1 and until > now() returning account", Hash(pass)).ExecuteScalarAsync() is long account ? await Look(on, account) : null);

	// --- What they have ---

	public Task<Stash> Look(long account) => Whole(on => Look(on, account));

	// Holds on to them until whatever's looking has finished, so two things at once can't both spend the same bolts
	static async Task<Stash> Look(NpgsqlConnection on, long account) {
		string name;
		long bolts;
		int[] tech;
		Guid uid;
		bool taught;
		int climbed;
		await using (var row = await Say(on, "select named, bolts, tech, uid, taught, climbed from accounts where id = $1 for update", account).ExecuteReaderAsync()) {
			if (!await row.ReadAsync()) throw new Trouble("There's no such account");
			(name, bolts, tech, uid, taught, climbed) = (row.GetString(0), row.GetInt64(1), row.GetFieldValue<int[]>(2), row.GetGuid(3), row.GetBoolean(4), row.GetInt32(5));
		}
		var known = new List<int>();
		await using (var row = await Say(on, "select kind from blueprints where account = $1 order by kind", account).ExecuteReaderAsync())
			while (await row.ReadAsync()) known.Add(row.GetInt32(0));
		var own = new Dictionary<int, int>();
		await using (var row = await Say(on, "select kind, many from owned where account = $1 order by kind", account).ExecuteReaderAsync())
			while (await row.ReadAsync()) own[row.GetInt32(0)] = row.GetInt32(1);
		return new Stash(account, name, bolts, tech, [.. known], own, uid, taught, climbed);
	}

	public async Task Rename(long account, string to) {
		await using var on = await data.OpenConnectionAsync();
		await Say(on, "update accounts set named = $2 where id = $1", account, to).ExecuteNonQueryAsync();
	}

	bool IsKnown(Stash of, int kind) => rules.Kinds.TryGetValue(kind, out var about) && (about.Tech == 0 || of.Known.Contains(kind));

	/// Unlocks a blueprint with points of its own tier and the one below, which go first, as RCStash.learn() does.
	public Task<Stash> Unlock(long account, Guid request, int kind) => Once(account, request, "unlock", kind, 1, async (on, has) => {
		if (!rules.Kinds.TryGetValue(kind, out var about)) throw new Trouble("There's no such part");
		if (IsKnown(has, kind)) throw new Trouble("You have that blueprint already");
		if (!IsKnown(has, about.After)) throw new Trouble("Something else has to be unlocked first");
		var tech = has.Tech.ToArray();
		var below = about.Tier > 1 ? Math.Min(tech[about.Tier - 2], about.Tech) : 0;
		if (tech[about.Tier - 1] < about.Tech - below) throw new Trouble("You haven't enough tech points");
		if (below > 0) tech[about.Tier - 2] -= below;
		tech[about.Tier - 1] -= about.Tech - below;
		await Say(on, "update accounts set tech = $2 where id = $1", account, tech).ExecuteNonQueryAsync();
		await Say(on, "insert into blueprints (account, kind) values ($1, $2)", account, kind).ExecuteNonQueryAsync();
		return (0, about.Tier, about.Tech, below > 0 ? new { below } : null); // how many weren't its own tier's
	});

	/// Prints some of a part, as RCStash.buy() does.
	public Task<Stash> Print(long account, Guid request, int kind, int many) => Change(account, request, "print", kind, many, async (on, has, about) => {
		if (many < 1 || many > rules.Most) throw new Trouble("That isn't how many you can print");
		if (about.Endless) throw new Trouble("Those never run out");
		if (!IsKnown(has, kind)) throw new Trouble("You haven't its blueprint");
		if (has.Own.GetValueOrDefault(kind) + many > rules.Most) throw new Trouble($"You can't have more than {rules.Most}");
		var cost = (long)about.Bolts * many;
		if (has.Bolts < cost) throw new Trouble("You haven't enough cores");
		await Say(on, "update accounts set bolts = bolts - $2 where id = $1", account, cost).ExecuteNonQueryAsync();
		await Say(on, "insert into owned (account, kind, many) values ($1, $2, $3) on conflict (account, kind) do update set many = owned.many + excluded.many", account, kind, many).ExecuteNonQueryAsync();
		return (cost, 0);
	});

	/// Scraps some of a part, as RCStash.scrap() does. Whether a robot needs them is the game's business: it only makes them poorer.
	public Task<Stash> Scrap(long account, Guid request, int kind, int many) => Change(account, request, "scrap", kind, many, async (on, has, about) => {
		if (many < 1 || about.Endless || has.Own.GetValueOrDefault(kind) < many) throw new Trouble("You haven't that many to salvage");
		var worth = (long)(about.Bolts * rules.Back) * many;
		await Say(on, "update accounts set bolts = bolts + $2 where id = $1", account, worth).ExecuteNonQueryAsync();
		await Say(on, "update owned set many = many - $3 where account = $1 and kind = $2", account, kind, many).ExecuteNonQueryAsync();
		return (-worth, 0);
	});

	/// They've won the tutorial's fight, or say they have: it's in their own game, so it's only paid once, and what it pays is up to the rules.
	public Task<Stash> Teach(long account, Guid request) => Once(account, request, "taught", null, 0, async (on, has) => {
		if (has.Taught) throw new Trouble("You've been paid for the tutorial already");
		await Say(on, "update accounts set bolts = bolts + $2, tech[1] = tech[1] + $3, taught = true where id = $1", account, (long)rules.FirstBolts, rules.FirstTech).ExecuteNonQueryAsync();
		return (-rules.FirstBolts, 1, -rules.FirstTech, null);
	});

	/// Only for a server on this computer (App.cs): whatever they say they have, they have.
	public Task<Stash> Reset(long account, Guid request, Having to) => Once(account, request, "reset", null, 0, async (on, has) => {
		if (!IsPay(to.Points, to.Bolts) || to.Climbed is < 0 or > 1_000_000 || to.Known == null || to.Own == null || to.Known.Any(kind => !rules.Kinds.ContainsKey(kind))
			|| to.Own.Any(one => !rules.Kinds.TryGetValue(one.Key, out var about) || about.Endless || one.Value < 0 || one.Value > rules.Most)) throw new Trouble("That can't be what you have");
		await Say(on, "update accounts set bolts = $2, tech = $3, taught = false, climbed = $4 where id = $1", account, to.Bolts, to.Points, to.Climbed).ExecuteNonQueryAsync();
		await Say(on, "delete from blueprints where account = $1", account).ExecuteNonQueryAsync();
		await Say(on, "delete from owned where account = $1", account).ExecuteNonQueryAsync();
		await Say(on, "insert into blueprints (account, kind) select $1, unnest($2)", account, to.Known.Distinct().ToArray()).ExecuteNonQueryAsync();
		await Say(on, "insert into owned (account, kind, many) select $1, * from unnest($2, $3)", account, to.Own.Keys.ToArray(), to.Own.Values.ToArray()).ExecuteNonQueryAsync();
		return (has.Bolts - to.Bolts, null, has.Tech.Sum() - to.Points.Sum(), to);
	});

	/// Fought is whether it was a match they saw through, which is a step or two towards their next level (build/levels.gd).
	/// What a match paid, when it's the match server that says so. "give" is the game's testing buttons, only for a server on this computer (App.cs).
	public Task<Stash> Give(long account, Guid request, int[] points, long bolts, string what = "give", bool fought = false, bool won = false) => Once(account, request, what, null, 0, async (on, has) => {
		if (!IsPay(points, bolts)) throw new Trouble("That can't be given");
		var steps = !fought ? 0 : won && has.Climbed < rules.QuickSteps ? 2 : 1;
		await Say(on, "update accounts set bolts = bolts + $2, tech = $3, climbed = climbed + $4 where id = $1", account, bolts, has.Tech.Zip(points, (had, more) => had + more).ToArray(), steps).ExecuteNonQueryAsync();
		return (-bolts, null, -points.Sum(), new { points, bolts, steps });
	});

	bool IsPay(int[] points, long bolts) => points?.Length == rules.Tiers && points.All(many => many is >= 0 and <= 1_000_000) && bolts is >= 0 and <= 1_000_000_000;

	Task<Stash> Change(long account, Guid request, string what, int kind, int many, Func<NpgsqlConnection, Stash, Rules.Kind, Task<(long Bolts, int Tech)>> work) => Once(account, request, what, kind, many, async (on, has) => {
		if (!rules.Kinds.TryGetValue(kind, out var about)) throw new Trouble("There's no such part");
		var (bolts, tech) = await work(on, has, about);
		return (bolts, about.Tier, tech, null);
	});

	/// Does it, unless that request's been done already. Work says what it cost, or less than nothing if they gained.
	Task<Stash> Once(long account, Guid request, string what, int? kind, int many, Func<NpgsqlConnection, Stash, Task<(long Bolts, int? Tier, int Tech, object? Detail)>> work) => Whole(async on => {
		var has = await Look(on, account);
		await using (var before = await Say(on, "select what, kind, many from ledger where account = $1 and request = $2", account, request).ExecuteReaderAsync())
			if (await before.ReadAsync()) // it's asking again, as it never heard the answer
				return (before.GetString(0), before.IsDBNull(1) ? -1 : before.GetInt32(1), before.GetInt32(2)) == (what, kind ?? -1, many) ? has : throw new Trouble("That number's been used for something else");
		var (bolts, tier, tech, detail) = await work(on, has);
		await Say(on, "insert into ledger (account, request, what, kind, many, bolts, tier, tech, detail) values ($1, $2, $3, $4::int, $5, $6, $7::int, $8, $9::text::jsonb)", account, request, what, (object?)kind ?? DBNull.Value, many,
			-bolts, (object?)tier ?? DBNull.Value, -tech, detail == null ? DBNull.Value : JsonSerializer.Serialize(detail)).ExecuteNonQueryAsync();
		return await Look(on, account);
	});
}
