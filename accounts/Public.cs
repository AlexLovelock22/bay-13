using Npgsql;

namespace Bay13.Accounts;

/// What the website shows (website/js/data.js): matches that were played to the end, and how everyone's done in them. Anybody can read it, so there's nothing
/// here but names, results, the robots they fought in and numbers of our own: no Steam IDs. What each match paid people and which blueprints they've unlocked are here too, but not what they have left or own.
public sealed class Public(NpgsqlDataSource data, Rules rules) {
	const int EACH = 50, MOST = 1000, RIDES = 6;

	public sealed record Match(long Id, DateTime At, int Tier, string Mode, int Seconds, int[] Score, List<Who> Fighters);
	/// Pilot is empty for bots, and for people who aren't here any more. Left is how much of their robot there was when it was destroyed, from 0 to 1.
	public sealed record Who(long? Pilot, string Name, bool Bot, int Team, int Kills, int Deaths, long Damage, long Healing, double? Left, bool Stayed, long? Cores, int? Points);
	/// Damage and healing are for each match. Leaving early is never a win. Cores and points, each tier's, are what their matches have paid.
	public sealed record Pilot(long Id, string Name, int Tier, long Matches, long Wins, long Kills, long Deaths, long Damage, long Healing, double? Left, long Cores, long[] Points);
	/// A robot somebody's fought in. Parts are as _ride in net/match.gd writes them.
	public sealed record Ride(byte[] Parts, int Tier, long Matches, DateTime Last);

	/// The latest, newest first: of one tier, with one player in them, or from before one we've had.
	public Task<List<Match>> Latest(int? tier, long? pilot, long? before) => Matches("""
		b.finished and ($1 = 0 or b.tier = $1) and ($2 = 0 or exists (select from fighters where battle = b.request and account = $2)) and ($3 = 0 or b.number < $3)
		""", tier ?? 0, pilot ?? 0L, before ?? 0L);

	public async Task<Match?> One(long number) => (await Matches("b.finished and b.number = $1", number)).FirstOrDefault();

	async Task<List<Match>> Matches(string which, params object[] with) {
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, $"""
			with latest as (select * from battles b where {which} order by b.number desc limit {EACH})
			select b.number, b.ended, b.tier, b.mode, b.seconds, b.score, a.id, coalesce(a.named, f.named, 'Someone who has left'), f.bot, f.team, f.kills, f.deaths, f.damage, f.healed,
				(select avg(left_) / 100 from unnest(f.died_at) left_)::float8, f.stayed, f.bolts, f.points
			from latest b join fighters f on f.battle = b.request left join accounts a on a.id = f.account order by b.number desc, f.team, f.kills desc, f.damage desc, f.place
			""", with).ExecuteReaderAsync();
		var all = new List<Match>();
		while (await got.ReadAsync()) {
			if (all.Count == 0 || all[^1].Id != got.GetInt64(0))
				all.Add(new(got.GetInt64(0), got.GetDateTime(1), got.GetInt32(2), got.GetString(3), got.GetInt32(4), got.GetFieldValue<int[]>(5), []));
			all[^1].Fighters.Add(new(got.IsDBNull(6) ? null : got.GetInt64(6), got.GetString(7), got.GetBoolean(8), got.GetInt32(9), got.GetInt32(10), got.GetInt32(11), got.GetInt64(12), got.GetInt64(13),
				got.IsDBNull(14) ? null : got.GetDouble(14), got.GetBoolean(15), got.IsDBNull(16) ? null : got.GetInt64(16), got.IsDBNull(17) ? null : got.GetInt32(17)));
		}
		return all;
	}

	/// Everyone who's played a match to its end, or only one of them.
	public async Task<List<Pilot>> Pilots(long? only = null) {
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, $"""
			select a.id, a.named, max(f.tier), count(distinct b.request), count(distinct b.request) filter (where f.stayed and b.score[f.team + 1] > b.score[2 - f.team]),
				sum(f.kills)::bigint, sum(f.deaths)::bigint, (sum(f.damage) / count(distinct b.request))::bigint, (sum(f.healed) / count(distinct b.request))::bigint,
				(select avg(left_) / 100 from fighters g join battles c on c.request = g.battle and c.finished cross join unnest(g.died_at) left_ where g.account = a.id)::float8,
				coalesce(sum(f.bolts), 0)::bigint, array(select coalesce(sum(g.points), 0)::bigint from generate_series(1, $2) t left join fighters g on g.account = a.id and g.tier = t
					and exists (select from battles c where c.request = g.battle and c.finished) group by t order by t)
			from accounts a join fighters f on f.account = a.id join battles b on b.request = f.battle where b.finished and ($1 = 0 or a.id = $1)
			group by a.id order by sum(f.kills) desc, a.id limit {MOST}
			""", only ?? 0L, rules.Tiers).ExecuteReaderAsync();
		var all = new List<Pilot>();
		while (await got.ReadAsync())
			all.Add(new(got.GetInt64(0), got.GetString(1), got.GetInt32(2), got.GetInt64(3), got.GetInt64(4), got.GetInt64(5), got.GetInt64(6), got.GetInt64(7), got.GetInt64(8), got.IsDBNull(9) ? null : got.GetDouble(9), got.GetInt64(10), got.GetFieldValue<long[]>(11)));
		return all;
	}

	/// How far they've got with the blueprints.
	public async Task<List<Battles.Leaf>> Tree(long pilot) {
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, "select kind from blueprints where account = $1", pilot).ExecuteReaderAsync();
		var known = new HashSet<int>();
		while (await got.ReadAsync()) known.Add(got.GetInt32(0));
		return Battles.Tree(rules, known);
	}

	/// The robots somebody's used lately, the latest first.
	public async Task<List<Ride>> Rides(long pilot) {
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, $"""
			select r.parts, max(f.tier), count(distinct b.request), max(b.ended) from fighters f join battles b on b.request = f.battle join rides r on r.id = f.ride
			where b.finished and f.account = $1 group by r.id order by max(b.number) desc limit {RIDES}
			""", pilot).ExecuteReaderAsync();
		var all = new List<Ride>();
		while (await got.ReadAsync()) all.Add(new(got.GetFieldValue<byte[]>(0), got.GetInt32(1), got.GetInt64(2), got.GetDateTime(3)));
		return all;
	}
}
