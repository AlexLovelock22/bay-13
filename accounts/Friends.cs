using System.Collections.Concurrent;
using System.Security.Cryptography;
using Npgsql;

namespace Bay13.Accounts;

/// One or the other: the code they gave out, or the number of somebody who's been met.
public sealed record Befriending(string? Code, long Id);
public sealed record Meaning(long Id);

/// Who's friends with whom, and what they're doing. Each game always has a question waiting here (Wait), which is answered as soon as
/// there's something new to tell it, so it hears at once wherever it is.
public sealed class Friends(NpgsqlDataSource data, Settings settings, Steam steam, Store store, Staff staff, Platoons platoons, IHostApplicationLifetime life, ILogger<Friends> log) : BackgroundService {
	/// Doing is off, garage, queue or match, and tier is the match's. Unread is messages (Chat).
	public sealed record Friend(long Id, string Name, string Doing, int Tier, DateTime Seen, long Unread);
	public sealed record Person(long Id, string Name);
	public sealed record All(long Version, long Me, string Code, Platoons.Shown? Platoon, List<Platoons.Invited> Invited, List<Friend> Friends, List<Person> Asking, List<Person> Asked, List<Person> Lately, List<Person> Blocked);

	/// Those of somebody's Steam friends who play this. State is ok, private if Steam won't say who they are, down if it can't be asked now, or off if it never can.
	public sealed record Steamed(string State, List<Person> People);

	const int MOST = 200, MOST_ASKED = 30, MOST_BLOCKED = 500, LATELY = 8;
	const string LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // nothing that looks like something else
	const string MET = "exists (select from fighters mine join fighters theirs on theirs.battle = mine.battle join battles b on b.request = mine.battle where mine.account = $1 and theirs.account = $2 and b.ended > now() - interval '14 days')";
	static readonly TimeSpan WAIT = TimeSpan.FromSeconds(25); // less than any proxy gives up in
	static readonly TimeSpan GONE = TimeSpan.FromSeconds(12); // without a question waiting, before they're off
	static readonly TimeSpan LOOK = TimeSpan.FromSeconds(2);

	/// What one player's game has waiting here.
	sealed class Line {
		public long Version;
		public TaskCompletionSource Rung = new(TaskCreationOptions.RunContinuationsAsynchronously);
		public int Open;
		public DateTime Last = DateTime.UtcNow;
	}
	readonly ConcurrentDictionary<long, Line> _lines = new();
	long _last = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(); // so none are the same as before it was restarted
	Dictionary<long, (string Doing, int Tier)> _doing = [];

	readonly ConcurrentDictionary<long, (DateTime Until, string State, string[] Them)> _steamed = new(); // what Steam said, for a while

	Line On(long account) => _lines.GetOrAdd(account, _ => new Line { Version = Interlocked.Increment(ref _last) });

	/// Whether somebody's said something in the lobby lately (Chat, which sets it, as that needs this).
	public Func<long, bool> HasTalked = _ => false;

	public void Tell(long account) => Ring(account);

	/// There's something new for them.
	void Ring(params IEnumerable<long> accounts) {
		foreach (var account in accounts) {
			if (!_lines.TryGetValue(account, out var line)) continue;
			lock (line) {
				line.Version = Interlocked.Increment(ref _last);
				line.Rung.TrySetResult();
				line.Rung = new(TaskCreationOptions.RunContinuationsAsynchronously);
			}
		}
	}

	/// Everything, once it's changed from what they've seen, or null if it hasn't for a while.
	public async Task<All?> Wait(long account, long seen, CancellationToken left) {
		var line = On(account);
		Task rung;
		lock (line) {
			line.Open++;
			rung = line.Version == seen ? line.Rung.Task : Task.CompletedTask;
		}
		try {
			using var stop = CancellationTokenSource.CreateLinkedTokenSource(left, life.ApplicationStopping); // or stopping would wait for all of them
			await Task.WhenAny(rung, Task.Delay(WAIT, stop.Token));
			if (!rung.IsCompleted || stop.IsCancellationRequested) return null;
			long version;
			lock (line) version = line.Version; // before looking, so anything that happens meanwhile is news
			return await Look(account, version);
		} finally {
			lock (line) {
				line.Open--;
				line.Last = DateTime.UtcNow;
			}
		}
	}

	async Task<All> Look(long account, long version) {
		await using var on = await data.OpenConnectionAsync();
		async Task<List<Person>> People(string sql, params object[] with) {
			var all = new List<Person>();
			await using var got = await Store.Say(on, sql, [account, .. with]).ExecuteReaderAsync();
			while (await got.ReadAsync()) all.Add(new(got.GetInt64(0), got.GetString(1)));
			return all;
		}
		var doing = _doing;
		var friends = new List<Friend>();
		await using (var got = await Store.Say(on, """
			select a.id, a.named, a.seen, (select count(*) from messages m where m.told = $1 and m.teller = a.id and not m.seen) from friends f join accounts a on a.id = case when f.asker = $1 then f.asked else f.asker end
			where (f.asker = $1 or f.asked = $1) and f.since is not null order by lower(a.named), a.id
			""", account).ExecuteReaderAsync())
			while (await got.ReadAsync()) {
				var (what, tier) = doing.GetValueOrDefault(got.GetInt64(0), ("off", 0));
				friends.Add(new(got.GetInt64(0), got.GetString(1), what, tier, got.GetDateTime(2), got.GetInt64(3)));
			}
		var names = new Dictionary<long, string>();
		await using (var got = await Store.Say(on, "select id, named from accounts where id = any($1)", platoons.Around(account)).ExecuteReaderAsync())
			while (await got.ReadAsync()) names[got.GetInt64(0)] = got.GetString(1);
		var (platoon, invited) = platoons.Show(account, one => doing.GetValueOrDefault(one, ("off", 0)).Item1, names);
		return new(version, account, await Code(on, account), platoon, invited, friends,
			await People("select a.id, a.named from friends f join accounts a on a.id = f.asker where f.asked = $1 and f.since is null and not exists (select from blocks where account = $1 and other = f.asker) order by f.made"),
			await People("select a.id, a.named from friends f join accounts a on a.id = f.asked where f.asker = $1 and f.since is null order by f.made"),
			await People("""
				select a.id, a.named from (select theirs.account as id, max(b.ended) as last from fighters mine join battles b on b.request = mine.battle join fighters theirs on theirs.battle = mine.battle
					where mine.account = $1 and theirs.account <> $1 and b.ended > now() - interval '14 days' group by theirs.account) met join accounts a on a.id = met.id
				where not exists (select from friends where asker = $1 and asked = a.id or asker = a.id and asked = $1) and not exists (select from blocks where account = $1 and other = a.id)
				order by met.last desc limit $2
				""", LATELY),
			await People("select a.id, a.named from blocks b join accounts a on a.id = b.other where b.account = $1 order by lower(a.named)"));
	}

	static async Task<string> Code(NpgsqlConnection on, long account) {
		while (true) {
			if (await Store.Say(on, "select code from accounts where id = $1", account).ExecuteScalarAsync() is string code) return code;
			try { await Store.Say(on, "update accounts set code = $2 where id = $1 and code is null", account, RandomNumberGenerator.GetString(LETTERS, 8)).ExecuteNonQueryAsync(); }
			catch (PostgresException why) when (why.SqlState == PostgresErrorCodes.UniqueViolation) { } // somebody else's already
		}
	}

	/// They're players here only if they've signed in, and what's sent is the same as for anybody else: never a Steam ID.
	public async Task<Steamed> OnSteam(long account) {
		await using var on = await data.OpenConnectionAsync();
		async Task<string?> Subject(string provider) => await Store.Say(on, "select subject from identities where account = $1 and provider = $2", account, provider).ExecuteScalarAsync() as string;
		var provider = "steam";
		if (!_steamed.TryGetValue(account, out var known) || known.Until < DateTime.UtcNow) {
			if (await Subject("steam") is string who) known = await AskSteam(who);
			else if (settings.Pretend && await Subject("pretend") is string made) { // test players 1 to 9 are each other's, but 3's list is private
				provider = "pretend";
				known = (DateTime.MinValue, made == "3" ? "private" : "ok", made.Length == 1 && made != "3" ? [.. Enumerable.Range(1, 9).Select(one => $"{one}")] : []);
			} else known = (DateTime.UtcNow.AddHours(1), "off", []);
			if (provider == "steam") _steamed[account] = known;
		}
		var people = new List<Person>();
		if (known.Them.Length > 0) {
			await using var got = await Store.Say(on, """
				select a.id, a.named from identities i join accounts a on a.id = i.account
				where i.provider = $2 and i.subject = any($3) and a.id <> $1 and not exists (select from blocks where account = $1 and other = a.id) order by lower(a.named), a.id limit $4
				""", account, provider, known.Them, MOST).ExecuteReaderAsync();
			while (await got.ReadAsync()) people.Add(new(got.GetInt64(0), got.GetString(1)));
		}
		return new(known.State, people);
	}

	async Task<(DateTime, string, string[])> AskSteam(string who) {
		if (settings.SteamKey == "") return (DateTime.UtcNow.AddHours(1), "off", []);
		try {
			return await steam.Friends(who, settings.SteamKey) is string[] them ? (DateTime.UtcNow.AddMinutes(10), "ok", them)
				: (DateTime.UtcNow.AddSeconds(20), "private", []); // they may be about to change that
		} catch (HttpRequestException why) {
			log.LogWarning("Couldn't ask Steam for somebody's friends: {Why}", why.Message);
			return (DateTime.UtcNow.AddMinutes(1), "down", []);
		}
	}

	// --- What they can do about it ---

	// One change to these two at a time, whichever of them it's from.
	static async Task Hold(NpgsqlConnection on, long one, long two) {
		await using var got = await Store.Say(on, "select id from accounts where id = any($1) order by id for update", new[] { one, two }).ExecuteReaderAsync();
		var many = 0;
		while (await got.ReadAsync()) many++;
		if (many != 2) throw new Trouble(one == two ? "That's you" : "There's no such player");
	}

	static async Task<long> Count(NpgsqlConnection on, string sql, params object[] with) => (long)(await Store.Say(on, sql, with).ExecuteScalarAsync())!;

	/// Asks them, or says yes if they've asked already.
	public async Task Add(long account, Befriending who) {
		if (await staff.Bars(account) is string why) throw new Trouble(why);
		var onSteam = who.Code == null && (await OnSteam(account)).People.Any(one => one.Id == who.Id); // before anything's held, as Steam can be slow
		var other = await store.Whole(async on => {
			var id = who.Id;
			if (who.Code != null) {
				var code = string.Concat(who.Code.ToUpperInvariant().Where(char.IsAsciiLetterOrDigit));
				id = await Store.Say(on, "select id from accounts where code = $1", code).ExecuteScalarAsync() as long? ?? throw new Trouble("Nobody has that code. Check it with whoever gave it to you.");
			}
			await Hold(on, account, id);
			if (await Count(on, "select count(*) from blocks where account = $1 and other = $2", account, id) > 0) throw new Trouble("You've blocked them. Unblock them first.");
			const string MANY = "select count(*) from friends where (asker = $1 or asked = $1) and since is not null";
			var full = await Count(on, MANY, account) >= MOST;
			if (await Store.Say(on, "select asker = $1 or since is not null from friends where asker = $1 and asked = $2 or asker = $2 and asked = $1", account, id).ExecuteScalarAsync() is bool settled) {
				if (settled) return id; // there's nothing left to do here
				if (full || await Count(on, MANY, id) >= MOST) throw new Trouble("One of you has as many friends as there's room for.");
				await Store.Say(on, "update friends set since = now() where asker = $2 and asked = $1", account, id).ExecuteNonQueryAsync();
				return id;
			}
			// Numbers are easy to guess, so without a code it's only for people they've really met, or heard, or know on Steam
			if (who.Code == null && !onSteam && !HasTalked(id) && await Count(on, $"select count(*) where {MET}", account, id) == 0) throw new Trouble("You can only ask people you've played or talked with lately, or whose code you have.");
			if (full) throw new Trouble("You have as many friends as there's room for.");
			if (await Count(on, "select count(*) from friends where asker = $1 and since is null", account) >= MOST_ASKED) throw new Trouble("You're waiting for too many answers already.");
			// If they've blocked this one it's kept as well, but never shown to them, so nobody can tell
			await Store.Say(on, "insert into friends (asker, asked) values ($1, $2)", account, id).ExecuteNonQueryAsync();
			return id;
		});
		Ring(account, other);
	}

	/// Asks a friend who's on into this one's platoon, which starts with that if there isn't one.
	public async Task Invite(long account, long other) {
		if (await staff.Bars(account) is string why) throw new Trouble(why);
		await using var on = await data.OpenConnectionAsync();
		if (await Count(on, "select count(*) from friends where (asker = $1 and asked = $2 or asker = $2 and asked = $1) and since is not null", account, other) == 0) throw new Trouble("You can only ask friends into your platoon.");
		if (!_doing.ContainsKey(other)) throw new Trouble("They aren't playing just now.");
		Ring(platoons.Invite(account, other));
	}

	/// Not friends any more, or no, or never mind.
	public async Task Remove(long account, long other) {
		await store.Whole(on => Store.Say(on, "delete from friends where asker = $1 and asked = $2 or asker = $2 and asked = $1", account, other).ExecuteNonQueryAsync());
		Ring(account, other);
	}

	public async Task Block(long account, long other) {
		await store.Whole(async on => {
			await Hold(on, account, other);
			if (await Count(on, "select count(*) from blocks where account = $1", account) >= MOST_BLOCKED) throw new Trouble("You've blocked as many people as there's room for.");
			await Store.Say(on, "insert into blocks (account, other) values ($1, $2) on conflict do nothing", account, other).ExecuteNonQueryAsync();
			return await Store.Say(on, "delete from friends where asker = $1 and asked = $2 or asker = $2 and asked = $1 and since is not null", account, other).ExecuteNonQueryAsync();
		});
		Ring(account, other);
	}

	public async Task Unblock(long account, long other) {
		await store.Whole(on => Store.Say(on, "delete from blocks where account = $1 and other = $2", account, other).ExecuteNonQueryAsync());
		Ring(account);
	}

	public void Map(RouteGroupBuilder me, Func<HttpContext, long> whose) {
		// Seen is the version they have, or 0
		me.MapGet("/friends", async (long? seen, HttpContext on) => await Wait(whose(on), seen ?? 0, on.RequestAborted) is All all ? Results.Ok(all) : Results.NoContent());
		me.MapGet("/friends/steam", async (HttpContext on) => {
			return Results.Ok(await OnSteam(whose(on))); // with only an =>, what it gives would be thrown away
		});
		void Do(string what, Func<long, long, Task> does) => me.MapPost("/friends/" + what, async (Meaning who, HttpContext on) => {
			await does(whose(on), who.Id);
			return Results.NoContent();
		});
		me.MapPost("/friends/add", async (Befriending who, HttpContext on) => {
			await Add(whose(on), who);
			return Results.NoContent();
		});
		Do("remove", Remove);
		Do("block", Block);
		Do("unblock", Unblock);
		void March<T>(string what, Func<long, T, Task> does) => me.MapPost("/platoon/" + what, async (T said, HttpContext on) => {
			await does(whose(on), said);
			return Results.NoContent();
		});
		Task Tell(long[] who) {
			Ring(who);
			return Task.CompletedTask;
		}
		March<Meaning>("invite", (account, who) => Invite(account, who.Id));
		March<Answering>("answer", (account, said) => Tell(platoons.Answer(account, said)));
		March<Meaning>("dismiss", (account, who) => Tell(platoons.Dismiss(account, who.Id)));
		March<Readying>("ready", (account, said) => Tell(platoons.Ready(account, said)));
		me.MapPost("/platoon/leave", async (HttpContext on) => {
			await Tell(platoons.Leave(whose(on)));
			return Results.NoContent();
		});
		me.MapPost("/platoon/go", async (HttpContext on) => {
			await Tell(platoons.Set(whose(on)));
			return Results.NoContent();
		});
	}

	// --- What everyone's doing ---

	protected override async Task ExecuteAsync(CancellationToken stop) {
		using var every = new PeriodicTimer(LOOK);
		try {
			while (await every.WaitForNextTickAsync(stop)) {
				try { await Notice(); }
				catch (Exception why) when (why is NpgsqlException or TimeoutException) { log.LogWarning("Couldn't tell friends who's on: {Why}", why.Message); }
			}
		} catch (OperationCanceledException) { }
	}

	/// Tells the friends of anyone who's come, gone, or started or finished a match.
	async Task Notice() {
		var now = new Dictionary<long, (string, int)>();
		foreach (var (account, line) in _lines) {
			var since = DateTime.UtcNow - line.Last;
			if (line.Open > 0 || since < GONE) now[account] = ("garage", 0);
			else if (since > TimeSpan.FromHours(1)) _lines.TryRemove(account, out _);
		}
		foreach (var (account, said) in _steamed)
			if (said.Until < DateTime.UtcNow) _steamed.TryRemove(account, out _);
		foreach (var one in staff.On) now[one.Account] = (one.Tier > 0 ? "match" : "queue", one.Tier);
		Ring(platoons.Look(now.ContainsKey));
		var was = _doing;
		var changed = now.Keys.Union(was.Keys).Where(account => now.GetValueOrDefault(account) != was.GetValueOrDefault(account)).ToArray();
		if (changed.Length == 0) return;
		var tell = new List<long>();
		await using var on = await data.OpenConnectionAsync();
		await using (var got = await Store.Say(on, "select asked from friends where asker = any($1) and since is not null union select asker from friends where asked = any($1) and since is not null", changed).ExecuteReaderAsync())
			while (await got.ReadAsync()) tell.Add(got.GetInt64(0));
		foreach (var account in changed) tell.AddRange(platoons.Around(account));
		_doing = now; // only once they can be told, or it'd never be said
		Ring(tell);
	}
}
