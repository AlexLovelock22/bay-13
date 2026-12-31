using System.Text.Json;
using Npgsql;

namespace Bay13.Accounts;

/// One of today's, as the game shows it. Unit is how many make one of whatever's counted. Bolts is what it pays.
public sealed record Challenge(int Slot, string Key, string Says, int Done, int Many, int Unit, bool Paid, int Bolts);
/// Left is the seconds till there are new ones. Swap is whether one can still be changed for another. The rest is what all three pay on top, tier 1's points.
public sealed record Today(Challenge[] All, bool Swap, int Left, int Bolts, int Tech);

/// Three small things a day for everyone to do in matches. What there is, and what it pays, is up to build/challenges.gd, by way of the rules.
public sealed class Challenges(Store store, Rules rules) {
	const int SETS = 3, KEEP = 7; // days
	const int PART = 7; // bytes each on a robot (net/match.gd)

	sealed class Row { public int Slot; public string Key = ""; public int Tier; public int Done; public bool Paid; public string? Was; }

	static DateOnly Day => DateOnly.FromDateTime(DateTime.UtcNow);

	public Task<Today> Look(long account) => store.Whole(async on => {
		await Hold(on, account);
		return Said(await Rows(on, account, Day));
	});

	/// Changes one for another of its kind, once a day. What they'd done towards it is gone.
	public Task<Today> Swap(long account, int slot) => store.Whole(async on => {
		await Hold(on, account);
		var day = Day;
		var rows = await Rows(on, account, day);
		if (rows.Find(row => row.Slot == slot) is not Row one) throw new Trouble("There's no such challenge");
		if (one.Paid) throw new Trouble("You've done that one already");
		if (rows.Any(row => row.Was != null)) throw new Trouble("You can only swap one a day");
		var (to, tier) = await Pick(on, account, slot, [one.Key]);
		if (to == null) throw new Trouble("There's nothing to swap it for");
		(one.Was, one.Key, one.Tier, one.Done) = (one.Key, to.Key, tier, 0);
		await Store.Say(on, "update challenges set key = $4, tier = $5, done = 0, was = $6 where account = $1 and day = $2 and slot = $3", account, day, slot, one.Key, one.Tier, one.Was).ExecuteNonQueryAsync();
		return Said(rows);
	});

	/// A match has just been kept, for the first time. Only those who saw it through get anything for it.
	internal async Task Count(NpgsqlConnection on, Battle one) {
		if (!one.Finished) return;
		var day = Day;
		foreach (var who in one.Who.Where(who => who.Account != 0 && who.Stayed && who.Worth > 0).DistinctBy(who => who.Account).OrderBy(who => who.Account)) { // in order, so two matches can't each wait for the other
			if (!await IsHeld(on, who.Account)) continue;
			var rows = await Rows(on, who.Account, day);
			if (rows.All(row => row.Paid)) continue;
			foreach (var row in rows.Where(row => !row.Paid)) {
				if (!rules.Challenges.TryGetValue(row.Key, out var about)) continue;
				var more = Worth(about, row.Tier, one, who);
				if (more <= 0) continue;
				row.Done = (int)Math.Min(row.Done + more, about.Many);
				row.Paid = row.Done >= about.Many;
				await Store.Say(on, "update challenges set done = $4, paid = $5 where account = $1 and day = $2 and slot = $3", who.Account, day, row.Slot, row.Done, row.Paid).ExecuteNonQueryAsync();
				if (row.Paid) await Pay(on, who.Account, "challenge", rules.ChallengeBolts, 0, 1, new { key = row.Key });
			}
			if (rows.All(row => row.Paid)) {
				var tier = Math.Clamp(who.Tier, 1, rules.Tiers);
				await Pay(on, who.Account, "challenges", rules.ChallengesBolts, rules.ChallengesTech[tier - 1], tier, null);
			}
		}
	}

	/// How far one match gets them.
	static long Worth(Rules.Challenge about, int tier, Battle one, Fighter who) {
		if (tier != 0 && who.Tier != tier || about.On >= 0 && !Has(who.Robot, about.On)) return 0;
		var there = who.Seconds * 3 >= one.Seconds; // as for being paid for it (RCPay.THERE)
		return about.What switch {
			"finish" => there ? 1 : 0,
			"win" => there && one.Score[who.Team] > one.Score[1 - who.Team] ? 1 : 0,
			"kills" => about.With < 0 ? Math.Max(who.Kills, 0) : Math.Max(who.With?.GetValueOrDefault(about.With) ?? 0, 0),
			"worth" => (long)Math.Clamp(who.Worth * 100.0, 0, 1_000_000), // in hundredths of a robot
			"mended" => (long)Math.Clamp(who.Mended * 100.0, 0, 1_000_000),
			_ => 0,
		};
	}

	static bool Has(byte[]? robot, int part) {
		for (var i = 0; i + PART <= (robot?.Length ?? 0); i += PART)
			if ((robot![i + 3] | robot[i + 4] << 8) % 100 == part) return true;
		return false;
	}

	static async Task Pay(NpgsqlConnection on, long account, string what, int bolts, int tech, int tier, object? detail) {
		await Store.Say(on, "update accounts set bolts = bolts + $2, tech[$3] = tech[$3] + $4 where id = $1", account, (long)bolts, tier, tech).ExecuteNonQueryAsync();
		await Store.Say(on, "insert into ledger (account, request, what, bolts, tier, tech, detail) values ($1, $2, $3, $4, $5, $6, $7::text::jsonb)", account, Guid.NewGuid(), what, (long)bolts, tier, tech,
			detail == null ? DBNull.Value : JsonSerializer.Serialize(detail)).ExecuteNonQueryAsync();
	}

	// So nothing else changes what they have, or theirs, in the meantime
	static async Task<bool> IsHeld(NpgsqlConnection on, long account) =>
		await Store.Say(on, "select id from accounts where id = $1 for no key update", account).ExecuteScalarAsync() is long;

	static async Task Hold(NpgsqlConnection on, long account) {
		if (!await IsHeld(on, account)) throw new Trouble("There's no such account");
	}

	// Theirs for the day, which are made if there aren't any yet. They have to be held.
	async Task<List<Row>> Rows(NpgsqlConnection on, long account, DateOnly day) {
		var rows = new List<Row>();
		await using (var got = await Store.Say(on, "select slot, key, tier, done, paid, was from challenges where account = $1 and day = $2 order by slot", account, day).ExecuteReaderAsync())
			while (await got.ReadAsync()) rows.Add(new Row { Slot = got.GetInt32(0), Key = got.GetString(1), Tier = got.GetInt32(2), Done = got.GetInt32(3), Paid = got.GetBoolean(4), Was = got.IsDBNull(5) ? null : got.GetString(5) });
		if (rows.Count > 0) return rows;
		await Store.Say(on, "delete from challenges where account = $1 and day < $2", account, day.AddDays(-KEEP)).ExecuteNonQueryAsync();
		var before = new List<string>(); // not the same as yesterday
		await using (var got = await Store.Say(on, "select key from challenges where account = $1 and day = $2", account, day.AddDays(-1)).ExecuteReaderAsync())
			while (await got.ReadAsync()) before.Add(got.GetString(0));
		for (var slot = 0; slot < SETS; slot++) {
			var (about, tier) = await Pick(on, account, slot, before);
			if (about == null) (about, tier) = await Pick(on, account, slot, []);
			if (about == null) continue;
			rows.Add(new Row { Slot = slot, Key = about.Key, Tier = tier });
			await Store.Say(on, "insert into challenges (account, day, slot, key, tier) values ($1, $2, $3, $4, $5)", account, day, slot, about.Key, tier).ExecuteNonQueryAsync();
		}
		return rows;
	}

	// One of that set they could do with what they own.
	async Task<(Rules.Challenge? About, int Tier)> Pick(NpgsqlConnection on, long account, int slot, IReadOnlyCollection<string> but) {
		var parts = new HashSet<int>();
		await using (var got = await Store.Say(on, "select distinct kind % 100 from owned where account = $1 and many > 0", account).ExecuteReaderAsync())
			while (await got.ReadAsync()) parts.Add(got.GetInt32(0));
		var tiers = new List<int>(); // that they've fought in, the latest first
		await using (var got = await Store.Say(on, "select f.tier from fighters f join battles b on b.request = f.battle where f.account = $1 group by f.tier order by max(b.ended) desc", account).ExecuteReaderAsync())
			while (await got.ReadAsync()) tiers.Add(got.GetInt32(0));
		var could = rules.Challenges.Values.Where(one => one.Set == slot && !but.Contains(one.Key) && (one.Needs < 0 || parts.Contains(one.Needs)) && (!one.Other || tiers.Count > 1)).ToArray();
		if (could.Length == 0) return (null, 0);
		var about = could[Random.Shared.Next(could.Length)];
		return (about, about.Other ? tiers[Random.Shared.Next(1, tiers.Count)] : 0);
	}

	Today Said(List<Row> rows) => new([.. rows.Where(row => rules.Challenges.ContainsKey(row.Key)).Select(row => {
		var about = rules.Challenges[row.Key];
		return new Challenge(row.Slot, row.Key, about.Says.Replace("{tier}", row.Tier.ToString()), row.Done, about.Many, about.What is "worth" or "mended" ? 100 : 1, row.Paid, rules.ChallengeBolts);
	})], rows.All(row => row.Was == null) && rows.Any(row => !row.Paid), (int)(DateTime.UtcNow.Date.AddDays(1) - DateTime.UtcNow).TotalSeconds, rules.ChallengesBolts, rules.ChallengesTech[0]);
}
