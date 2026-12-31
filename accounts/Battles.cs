using System.Net;
using System.Security.Cryptography;
using System.Text;
using Npgsql;

namespace Bay13.Accounts;

/// A match, and one of those in it, as net/match.gd has them. Bots have no account. Mended is how much of Worth was healing, and With is how many they destroyed with each gun.
public sealed record Battle(Guid Request, long Ended, int Tier, string Mode, int Seconds, bool Finished, int[] Score, Fighter[] Who);
public sealed record Fighter(long Account, string Named, int Team, int Tier, int Seconds, int Kills, int Deaths, long Damage, long Healed, float Worth, bool Stayed, int[] DiedAt, int[] KilledAt, byte[]? Robot = null, long? Bolts = null, int? Points = null, float Mended = 0, Dictionary<int, int>? With = null);

/// The matches that have been played, and the page that shows them.
public sealed class Battles(NpgsqlDataSource data, Store store, Rules rules, Challenges challenges) {
	const int LATEST = 100, DAYS = 30;
	const int PART = 7, PARTS = 1600; // bytes each, and the most on a robot (RCGrid.MAX_BLOCKS)

	public Task Keep(Battle one) => store.Whole(async on => {
		if (one.Score?.Length != 2 || one.Who == null || one.Who.Length > 200 || one.Mode is not { Length: > 0 and <= 40 } || one.Ended is < 0 or > 100_000_000_000
			|| one.Who.Any(who => who?.DiedAt == null || who.KilledAt == null || who.Bolts is < 0 or > 1_000_000_000 || who.Points is < 0 or > 1_000_000 || who.DiedAt.Length > 1000 || who.KilledAt.Length > 1000 || who.Team is < 0 or > 1 || who.Robot is byte[] its && (its.Length % PART != 0 || its.Length > PART * PARTS))) throw new Trouble("That isn't a match");
		if (await Store.Say(on, "insert into battles (request, ended, tier, mode, seconds, finished, score) values ($1, $2, $3, $4, $5, $6, $7) on conflict do nothing",
			one.Request, DateTimeOffset.FromUnixTimeSeconds(one.Ended).UtcDateTime, one.Tier, one.Mode, one.Seconds, one.Finished, one.Score).ExecuteNonQueryAsync() == 0) return 0;
		for (var i = 0; i < one.Who.Length; i++) {
			var who = one.Who[i];
			var ride = who.Account != 0 && who.Robot is { Length: > 0 } ? SHA256.HashData(who.Robot) : null;
			if (ride != null) await Store.Say(on, "insert into rides (id, parts) values ($1, $2) on conflict do nothing", ride, who.Robot!).ExecuteNonQueryAsync();
			await Store.Say(on, "insert into fighters (battle, place, bot, account, named, team, tier, seconds, kills, deaths, damage, healed, worth, stayed, died_at, killed_at, ride, bolts, points) "
				+ "values ($1, $2, $3, (select id from accounts where id = $4), $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17::bytea, $18::bigint, $19::int)",
				one.Request, i, who.Account == 0, who.Account, who.Account == 0 ? who.Named ?? "Bot" : (object)DBNull.Value, who.Team, who.Tier, who.Seconds, who.Kills, who.Deaths, who.Damage, who.Healed, who.Worth, who.Stayed,
				who.DiedAt, who.KilledAt, (object?)ride ?? DBNull.Value, who.Account == 0 ? DBNull.Value : (object?)who.Bolts ?? DBNull.Value, who.Account == 0 ? DBNull.Value : (object?)who.Points ?? DBNull.Value).ExecuteNonQueryAsync();
		}
		await challenges.Count(on, one);
		return 0;
	});

	// --- The page ---

	sealed record Row(Guid Battle, DateTime Ended, int Tier, string Mode, int Seconds, bool Finished, int[] Score, bool Bot, long? Account, string Named, int Team, int Robot, int Played, int Kills, int Deaths,
		long Damage, long Healed, float Worth, bool Stayed, int[] DiedAt, int[] KilledAt, long? Bolts, int? Points);

	/// Everyone's, or one player's: how they've done, what they've earned and unlocked, and their matches.
	public async Task<IResult> Page(long? only) {
		await using var on = await data.OpenConnectionAsync();
		var page = new StringBuilder();
		string? chosen = null;
		if (only is long one_) {
			chosen = await One(on, page, one_);
			page.Append(chosen == null ? "<p>There's no such player.</p>" : "");
		}
		else await Everyone(on, page);
		await Latest(on, page, only, chosen);
		return Results.Content(TOP + page + "</main></body></html>", "text/html; charset=utf-8");
	}

	static void Tile(StringBuilder page, string named, string much, string more) => page.Append($"<div><span>{named}</span><b>{much}</b><small>{more}</small></div>");

	/// One player, and what they're called, or null if there's nobody.
	async Task<string?> One(NpgsqlConnection on, StringBuilder page, long who) {
		string named;
		await using (var got = await Store.Say(on, """
			select a.named, a.bolts, a.tech, count(distinct b.request), count(*) filter (where b.finished and f.stayed and b.score[f.team + 1] > b.score[2 - f.team]),
				coalesce(sum(f.kills), 0)::bigint, coalesce(sum(f.deaths), 0)::bigint, coalesce(sum(f.bolts), 0)::bigint, array(select coalesce(sum(g.points), 0)::bigint from generate_series(1, $2) t
				left join fighters g on g.account = a.id and g.tier = t group by t order by t), max(b.ended)
			from accounts a left join fighters f on f.account = a.id left join battles b on b.request = f.battle where a.id = $1 group by a.id
			""", who, rules.Tiers).ExecuteReaderAsync()) {
			if (!await got.ReadAsync()) return null;
			named = WebUtility.HtmlEncode(got.GetString(0));
			var (matches, won) = (got.GetInt64(3), got.GetInt64(4));
			page.Append($"<p><a href=\"/battles\">Everyone</a></p><h2 class=\"named\">{named}</h2><div class=\"tiles\">");
			Tile(page, "Matches", $"{matches:N0}", $"{won:N0} won{(got.IsDBNull(9) ? "" : ", last " + Ago(got.GetDateTime(9)))}");
			Tile(page, "Kills", $"{got.GetInt64(5):N0}", $"{Ratio(got.GetInt64(5), got.GetInt64(6))} for each death");
			Tile(page, "Cores earned", $"{got.GetInt64(7):N0}", $"in matches. They have {got.GetInt64(1):N0} now");
			Tile(page, "Tech points earned", Points(got.GetFieldValue<long[]>(8)), $"in matches. They have {Points([.. got.GetFieldValue<int[]>(2).Select(many => (long)many)])} now");
			page.Append("</div>");
		}
		var known = new HashSet<int>();
		await using (var got = await Store.Say(on, "select kind from blueprints where account = $1", who).ExecuteReaderAsync())
			while (await got.ReadAsync()) known.Add(got.GetInt32(0));
		var tree = Tree(rules, known);
		page.Append($"<h2>Tech tree</h2><p class=\"note\">{tree.Count(one => one.State == "known")} of {tree.Count} unlocked. Amber ones could be unlocked next.</p><div class=\"wide\"><table class=\"tree\"><thead><tr><th>Part");
		for (var tier = 1; tier <= rules.Tiers; tier++) page.Append($"<th>T{tier}");
		page.Append("</tr></thead><tbody>");
		foreach (var part in tree.GroupBy(one => rules.Kinds[one.Kind].Name[..^3])) {
			page.Append($"<tr><td>{WebUtility.HtmlEncode(part.Key)}");
			for (var tier = 1; tier <= rules.Tiers; tier++)
				page.Append(part.FirstOrDefault(one => rules.Kinds[one.Kind].Tier == tier) is { } one ? $"<td class=\"{one.State}\">{(one.State == "known" ? "Unlocked" : $"{rules.Kinds[one.Kind].Tech:N0} TP")}" : "<td>");
			page.Append("</tr>");
		}
		page.Append("</tbody></table></div>");
		return named;
	}

	public sealed record Leaf(int Kind, string State);

	/// Every blueprint there is, in the game's order: "known", "next" if it could be unlocked now, or "shut" if something else has to be first.
	public static List<Leaf> Tree(Rules rules, IReadOnlySet<int> known) {
		bool Has(int kind) => rules.Kinds.TryGetValue(kind, out var about) && (about.Tech == 0 || known.Contains(kind));
		return [.. rules.Kinds.Where(one => !one.Value.Endless).Select(one => new Leaf(one.Key, Has(one.Key) ? "known" : Has(one.Value.After) ? "next" : "shut"))];
	}

	/// Tier by tier, without the ones there are none of.
	static string Points(long[] all) => all.Any(many => many > 0) ? string.Join(", ", all.Select((many, i) => (many, i)).Where(one => one.many > 0).Select(one => $"{one.many:N0} T{one.i + 1}")) : "0";

	async Task Everyone(NpgsqlConnection on, StringBuilder page) {
		await using (var all = await Store.Say(on, """
			select (select count(*) from battles), (select count(*) from battles where ended > now() - interval '7 days'),
				count(distinct account), count(distinct account) filter (where ended > now() - interval '7 days'),
				coalesce(avg(stayed::int) * 100, 0)::int, coalesce(sum(f.seconds), 0)::bigint
			from fighters f join battles b on b.request = f.battle where not bot
			""").ExecuteReaderAsync()) {
			await all.ReadAsync();
			page.Append("<div class=\"tiles\">");
			Tile(page, "Matches", $"{all.GetInt64(0):N0}", $"{all.GetInt64(1):N0} in the last 7 days");
			Tile(page, "Players", $"{all.GetInt64(2):N0}", $"{all.GetInt64(3):N0} in the last 7 days");
			Tile(page, "Stayed to the end", $"{all.GetInt32(4)}%", "of all the times someone's played");
			Tile(page, "Time in matches", Long(all.GetInt64(5)), "everyone's together");
			page.Append("</div>");
		}

		var days = new List<(DateTime Day, long Many, long People)>();
		await using (var got = await Store.Say(on, $"""
			select day, count(distinct b.request), count(distinct f.account) from generate_series((now() at time zone 'utc')::date - {DAYS - 1}, (now() at time zone 'utc')::date, interval '1 day') day
			left join battles b on (b.ended at time zone 'utc')::date = day::date left join fighters f on f.battle = b.request and not f.bot group by day order by day
			""").ExecuteReaderAsync())
			while (await got.ReadAsync()) days.Add((got.GetDateTime(0), got.GetInt64(1), got.GetInt64(2)));
		var most = Math.Max(1, days.Max(day => day.Many));
		page.Append($"<h2>Matches a day</h2><p class=\"note\">The last {DAYS} days. The busiest had {days.Max(day => day.Many)}.</p><div class=\"days\">");
		foreach (var (day, many, people) in days) {
			var says = $"{day:ddd d MMM}: {many} {(many == 1 ? "match" : "matches")}, {people} {(people == 1 ? "player" : "players")}";
			page.Append($"<div title=\"{says}\" role=\"img\" aria-label=\"{says}\"><i style=\"height:{many * 100 / most}%\"></i></div>");
		}
		page.Append($"</div><div class=\"ends\"><span>{days[0].Day:d MMM}</span><span>Today</span></div>");

		page.Append("""
			<h2>Players</h2><p class="note">Click one for their matches, what they've earned and their tech tree. Averages are for each match. Robots' worth is damage and healing counted in whole robots, so it's fair between tiers.
			Health left is how much of a robot remained when it was destroyed: high means its pilot seat was reached early.</p>
			<div class="wide"><table><thead><tr><th>Player<th>Last played<th>Matches<th>Days<th>Won<th>Stayed<th>Time<th>Best tier<th>Kills<th>Deaths<th>K/D<th>Damage<th>Healing<th>Robots' worth<th>Own health left<th>Enemies' health left</tr></thead><tbody>
			""");
		await using (var got = await Store.Say(on, """
			select a.id, a.named, max(b.ended), count(distinct b.request), count(distinct (b.ended at time zone 'utc')::date),
				count(*) filter (where b.finished and f.stayed and b.score[f.team + 1] > b.score[2 - f.team]), count(*) filter (where b.finished and f.stayed),
				coalesce(avg(f.stayed::int) * 100, 0)::int, coalesce(sum(f.seconds), 0)::bigint, max(f.tier), coalesce(sum(f.kills), 0)::bigint, coalesce(sum(f.deaths), 0)::bigint,
				coalesce(sum(f.damage) / nullif(count(distinct b.request), 0), 0)::bigint, coalesce(sum(f.healed) / nullif(count(distinct b.request), 0), 0)::bigint,
				coalesce(sum(f.worth) / nullif(count(distinct b.request), 0), 0)::float8,
				(select avg(left_) from fighters g, unnest(g.died_at) left_ where g.account = a.id)::float8, (select avg(left_) from fighters g, unnest(g.killed_at) left_ where g.account = a.id)::float8
			from accounts a left join fighters f on f.account = a.id left join battles b on b.request = f.battle group by a.id order by max(b.ended) desc nulls last, a.id
			""").ExecuteReaderAsync())
			while (await got.ReadAsync()) {
				var id = got.GetInt64(0);
				var named = WebUtility.HtmlEncode(got.GetString(1));
				page.Append($"<tr><td><a href=\"/battles?player={id}\">{named}</a>");
				if (got.IsDBNull(2)) { page.Append("<td class=\"none\" colspan=\"15\">Signed in, but hasn't finished or left a match yet</tr>"); continue; }
				page.Append($"<td>{Ago(got.GetDateTime(2))}<td>{got.GetInt64(3)}<td>{got.GetInt64(4)}<td>{(got.GetInt64(6) == 0 ? "&ndash;" : $"{got.GetInt64(5)} of {got.GetInt64(6)}")}<td>{got.GetInt32(7)}%<td>{Long(got.GetInt64(8))}<td>T{got.GetInt32(9)}"
					+ $"<td>{got.GetInt64(10)}<td>{got.GetInt64(11)}<td>{Ratio(got.GetInt64(10), got.GetInt64(11))}<td>{got.GetInt64(12):N0}<td>{got.GetInt64(13):N0}<td>{got.GetDouble(14):0.0}"
					+ $"<td>{Share(got.IsDBNull(15) ? null : got.GetDouble(15))}<td>{Share(got.IsDBNull(16) ? null : got.GetDouble(16))}</tr>");
			}
		page.Append("</tbody></table></div>");
	}

	/// The matches, with only somebody's if they're chosen.
	static async Task Latest(NpgsqlConnection on, StringBuilder page, long? only, string? chosen) {
		var rows = new List<Row>();
		await using (var got = await Store.Say(on, $"""
			with latest as (select * from battles b where $1 = 0 or exists (select from fighters where battle = b.request and account = $1) order by ended desc, request limit {LATEST})
			select b.request, b.ended, b.tier, b.mode, b.seconds, b.finished, b.score, f.bot, f.account, coalesce(a.named, f.named, 'Someone who has left'), f.team, f.tier, f.seconds, f.kills, f.deaths, f.damage, f.healed, f.worth,
				f.stayed, f.died_at, f.killed_at, f.bolts, f.points
			from latest b join fighters f on f.battle = b.request left join accounts a on a.id = f.account order by b.ended desc, b.request, f.team, f.kills desc, f.damage desc
			""", only ?? 0).ExecuteReaderAsync())
			while (await got.ReadAsync())
				rows.Add(new(got.GetGuid(0), got.GetDateTime(1), got.GetInt32(2), got.GetString(3), got.GetInt32(4), got.GetBoolean(5), got.GetFieldValue<int[]>(6), got.GetBoolean(7), got.IsDBNull(8) ? null : got.GetInt64(8), got.GetString(9),
					got.GetInt32(10), got.GetInt32(11), got.GetInt32(12), got.GetInt32(13), got.GetInt32(14), got.GetInt64(15), got.GetInt64(16), got.GetFloat(17), got.GetBoolean(18), got.GetFieldValue<int[]>(19), got.GetFieldValue<int[]>(20),
					got.IsDBNull(21) ? null : got.GetInt64(21), got.IsDBNull(22) ? null : got.GetInt32(22)));
		page.Append($"<h2 id=\"matches\">{(chosen == null ? "Latest matches" : chosen + "'s latest matches")}</h2>");
		page.Append(chosen == null ? "<p class=\"note\">Click one to see everyone in it.</p>" : "<p class=\"note\">What they earned is at the end of each. Click one to see everyone in it.</p>");
		if (rows.Count == 0) page.Append("<p>None yet. They're kept from now on, as each one ends.</p>");
		foreach (var match in rows.GroupBy(row => row.Battle)) {
			var one = match.First();
			var people = match.Where(row => !row.Bot).ToArray();
			var theirs = match.Where(row => only != null && row.Account == only).ToArray();
			page.Append($"<details><summary><span>{Ago(one.Ended)}</span><span>T{one.Tier} {WebUtility.HtmlEncode(one.Mode)}</span><span>{(one.Finished ? $"{one.Score[0]} to {one.Score[1]}" : "Everyone left")}</span><span>{Long(one.Seconds)}</span><span class=\"who\">"
				+ (theirs.Length > 0 ? $"{How(theirs)}, {theirs.Sum(row => row.Kills)}/{theirs.Sum(row => row.Deaths)}</span><span class=\"earned\">{Pay(theirs)}" : string.Join(", ", people.Select(row => $"{WebUtility.HtmlEncode(row.Named)} {row.Kills}/{row.Deaths}{(row.Stayed ? "" : " (left early)")}"))) + "</span></summary>"
				+ "<div class=\"wide\"><table><thead><tr><th>Player<th>Team<th>Robot<th>Time<th>Kills<th>Deaths<th>Damage<th>Healing<th>Robots' worth<th>Own health left<th>Enemies' health left<th>Cores<th>TP</tr></thead><tbody>");
			foreach (var row in match)
				page.Append($"<tr{(row.Bot ? " class=\"bot\"" : "")}><td>{WebUtility.HtmlEncode(row.Named)}{(row.Stayed ? "" : " (left early)")}<td>{row.Team + 1}<td>T{row.Robot}<td>{Long(row.Played)}<td>{row.Kills}<td>{row.Deaths}"
					+ $"<td>{row.Damage:N0}<td>{row.Healed:N0}<td>{row.Worth:0.0}<td>{Share(row.DiedAt.Length == 0 ? null : row.DiedAt.Average())}<td>{Share(row.KilledAt.Length == 0 ? null : row.KilledAt.Average())}<td>{(row.Bolts is long cores ? $"{cores:N0}" : "&ndash;")}<td>{(row.Points is int points ? $"{points:N0} T{row.Robot}" : "&ndash;")}</tr>");
			page.Append("</tbody></table></div></details>");
		}
	}

	/// How it went for whoever that was. They're in it more than once if they left and came back.
	static string How(Row[] who) {
		var (one, last) = (who[0], who.FirstOrDefault(row => row.Stayed));
		if (last == null) return "Left early";
		var by = one.Score[last.Team] - one.Score[1 - last.Team];
		return !one.Finished ? "Never ended" : by > 0 ? "Won" : by < 0 ? "Lost" : "Drew";
	}

	static string Pay(Row[] who) => who.All(row => row.Bolts == null) ? "Pay not known"
		: $"+{who.Sum(row => row.Bolts ?? 0):N0} cores" + string.Concat(who.Where(row => row.Points > 0).GroupBy(row => row.Robot).Select(tier => $", +{tier.Sum(row => row.Points):N0} T{tier.Key} TP"));

	static string Share(double? of) => of is double much ? $"{much:0}%" : "&ndash;";
	static string Ratio(long kills, long deaths) => $"{(double)kills / Math.Max(1, deaths):0.0}";
	static string Long(long seconds) => seconds < 60 ? $"{seconds} s" : seconds < 3600 ? $"{seconds / 60} min" : $"{seconds / 3600} h {seconds / 60 % 60} min";
	static string Ago(DateTime then) {
		var since = DateTime.UtcNow - then;
		var says = since.TotalMinutes < 1 ? "just now" : since.TotalHours < 1 ? $"{(int)since.TotalMinutes} min ago" : since.TotalDays < 1 ? $"{(int)since.TotalHours} h ago" : since.TotalDays < 7 ? $"{(int)since.TotalDays} d ago" : $"{then:d MMM yyyy}";
		return $"<time title=\"{then:d MMM yyyy, HH:mm} UTC\">{says}</time>";
	}

	const string TOP = """
		<!doctype html>
		<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Bay 13: matches</title>
		<style>
		:root { color-scheme: dark }
		body { margin: 0; background: #0b0f13; color: #d6e0e8; font: 15px/1.5 system-ui, sans-serif }
		main { max-width: 90rem; margin: 0 auto; padding: 1.5rem }
		h1, h2 { color: #fff; line-height: 1.2 } h1 { margin: 0 0 1rem; font-size: 1.6rem } h2 { margin: 2.25rem 0 .25rem; font-size: 1.2rem }
		a { color: #5adcff } .note { margin: 0 0 .75rem; max-width: 46rem; color: #9fb0bd }
		.tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(11rem, 1fr)); gap: .75rem }
		.tiles div { padding: .9rem 1rem; background: #141a20; border: 1px solid #35404a }
		.tiles span, .tiles small { display: block; color: #9fb0bd } .tiles b { font-size: 1.8rem; line-height: 1.3; color: #fff }
		.days { display: flex; gap: 2px; height: 7rem; border-bottom: 1px solid #35404a }
		.days div { flex: 1; display: flex; align-items: flex-end } .days div:hover { background: #1b232b }
		.days i { width: 100%; max-width: 24px; margin: 0 auto; background: #ffa93a; border-radius: 4px 4px 0 0 }
		.ends { display: flex; justify-content: space-between; color: #9fb0bd; font-size: .85rem }
		.wide { overflow-x: auto } table { width: 100%; border-collapse: collapse; font-variant-numeric: tabular-nums }
		th, td { padding: .4rem .6rem; text-align: right; border-bottom: 1px solid #252e37; white-space: nowrap } th { color: #9fb0bd; font-weight: 600; white-space: normal; vertical-align: bottom }
		th:first-child, td:first-child, td.none { text-align: left } td.none, tr.bot { color: #9fb0bd }
		details { background: #141a20; border: 1px solid #35404a; margin-bottom: .4rem } details .wide { padding: 0 .5rem .5rem }
		summary { display: flex; flex-wrap: wrap; gap: .25rem 1rem; padding: .6rem .9rem; cursor: pointer } summary:hover { background: #1b232b }
		h2.named { margin-top: .5rem; font-size: 1.6rem } .tree td, .tree th { text-align: center } .tree td:first-child, .tree th:first-child { text-align: left } .tree .known { color: #5adcff; background: #12303a } .tree .next { color: #ffa93a } .tree .shut { color: #7d8d99 }
		summary .earned { color: #ffa93a; min-width: 12rem; text-align: right } summary span { min-width: 7rem } summary .who { flex: 1; min-width: 12rem; color: #fff }
		</style></head><body><main><h1>Bay 13: matches</h1>
		""";
}
