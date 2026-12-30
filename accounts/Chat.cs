using System.Globalization;
using System.Text;
using Npgsql;

namespace Bay13.Accounts;

/// Kind is lobby, platoon or dm, and To is only for the last.
public sealed record Saying(string? Kind, long To, string? Said);
public sealed record Complaining(long Id, string? Reason);

/// What players say to each other outside matches: to everyone, to their platoon, or to a friend. As with friends, each game keeps a question
/// waiting here (Wait), answered as soon as somebody says something. Only what friends say to each other is saved. The rest is forgotten, unless it's reported.
public sealed class Chat(NpgsqlDataSource data, Store store, Friends friends, Platoons platoons, Staff staff, IHostApplicationLifetime life, ILogger<Chat> log) : BackgroundService {
	public sealed record Line(long Id, string Kind, long By, string Name, long To, string Said, DateTime At);
	/// Last is what to ask after next time.
	public sealed record Heard(long Last, IEnumerable<Line> Lines);
	public sealed record Message(long Id, long By, string Said, DateTime At);
	sealed record Kept(Line Line, long[]? For); // null is everyone
	sealed class Pace { public readonly Queue<DateTime> Said = new(); public string Last = ""; public DateTime At; }

	const int LONGEST = 200, MOST = 2000, SHOWN = 20, HISTORY = 100, QUOTED = 30;
	const int BURST = 5; // lines in OVER
	static readonly TimeSpan OVER = TimeSpan.FromSeconds(10), SAME = TimeSpan.FromSeconds(30);
	static readonly TimeSpan WAIT = TimeSpan.FromSeconds(25), LATELY = TimeSpan.FromMinutes(10), REMEMBERED = TimeSpan.FromHours(6), KEPT = TimeSpan.FromDays(30);

	readonly Lock _lock = new();
	readonly LinkedList<Kept> _lines = [];
	readonly Dictionary<long, Pace> _paces = [];
	long _last = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(); // so none are the same as before it was restarted
	TaskCompletionSource _rung = new(TaskCreationOptions.RunContinuationsAsynchronously);

	// --- Hearing ---

	/// What's been said since then that this one can hear, or null if nothing has for a while. After 0 is somebody who's just come, who gets the last few.
	public async Task<Heard?> Wait(long account, long after, CancellationToken left) {
		using var stop = CancellationTokenSource.CreateLinkedTokenSource(left, life.ApplicationStopping);
		var late = Task.Delay(WAIT, stop.Token);
		while (true) {
			Task rung;
			Line[] fresh;
			long last;
			lock (_lock) {
				rung = _rung.Task;
				last = _last;
				fresh = [.. _lines.Where(one => one.Line.Id > after && (one.For == null || one.For.Contains(account))).Select(one => one.Line)];
			}
			// Messages from friends are counted for them instead
			if (after <= 0) fresh = [.. fresh.Where(one => one.Kind != "dm" && DateTime.UtcNow - one.At < LATELY).TakeLast(SHOWN)];
			if (fresh.Length > 0) {
				var blocked = await Blocked(account, fresh);
				fresh = [.. fresh.Where(one => !blocked.Contains(one.By))];
			}
			if (fresh.Length > 0 || after <= 0 || after > last) return new(last, fresh);
			after = last;
			await Task.WhenAny(rung, late);
			if (!rung.IsCompleted || stop.IsCancellationRequested) return null;
		}
	}

	async Task<HashSet<long>> Blocked(long account, Line[] by) {
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, "select other from blocks where account = $1 and other = any($2)", account, by.Select(one => one.By).Distinct().ToArray()).ExecuteReaderAsync();
		var all = new HashSet<long>();
		while (await got.ReadAsync()) all.Add(got.GetInt64(0));
		return all;
	}

	/// Whether they've said something to everyone lately: then others can ask to be their friend.
	public bool HasTalked(long account) {
		lock (_lock) return _lines.Any(one => one.For == null && one.Line.By == account);
	}

	// --- Saying ---

	/// Without anything that isn't a letter, a mark on one, or a space: nothing that breaks the line, writes it backwards, or can't be seen.
	static string Clean(string? said) {
		var clean = new StringBuilder();
		var marks = 0;
		foreach (var letter in (said ?? "").EnumerateRunes()) {
			var kind = Rune.GetUnicodeCategory(letter);
			if (kind is UnicodeCategory.Control or UnicodeCategory.Format or UnicodeCategory.LineSeparator or UnicodeCategory.ParagraphSeparator or UnicodeCategory.PrivateUse or UnicodeCategory.OtherNotAssigned) {
				if (letter.Value is '\n' or '\t') clean.Append(' ');
				continue;
			}
			marks = kind is UnicodeCategory.NonSpacingMark or UnicodeCategory.EnclosingMark ? marks + 1 : 0;
			if (marks <= 3) clean.Append(letter); // more are only there to cover the lines round it
		}
		return clean.ToString().Trim();
	}

	void Hurry(long account, string said) {
		lock (_lock) {
			var now = DateTime.UtcNow;
			if (!_paces.TryGetValue(account, out var pace)) _paces[account] = pace = new();
			while (pace.Said.TryPeek(out var first) && now - first > OVER) pace.Said.Dequeue();
			if (pace.Said.Count >= BURST) throw new Trouble("You're saying too much at once. Wait a few seconds.");
			if (pace.Last == said && now - pace.At < SAME) throw new Trouble("You've just said that.");
			pace.Said.Enqueue(now);
			(pace.Last, pace.At) = (said, now);
		}
	}

	public async Task Say(long account, Saying what) {
		var said = Clean(what.Said);
		if (said == "") throw new Trouble("There's nothing to say there.");
		if (said.EnumerateRunes().Count() > LONGEST) throw new Trouble($"That's too long. There's room for {LONGEST} letters.");
		if (await staff.Hushes(account) is string why) throw new Trouble(why);
		long[]? hears = what.Kind switch {
			"lobby" => null,
			"platoon" => platoons.Together(account) is { Length: > 1 } all ? all : throw new Trouble("There's nobody in your platoon to hear you."),
			"dm" => [account, what.To],
			_ => throw new Trouble("That isn't anywhere to say it"),
		};
		await using var on = await data.OpenConnectionAsync();
		const string FRIENDS = "select 1 from friends where (asker = $1 and asked = $2 or asker = $2 and asked = $1) and since is not null";
		if (what.Kind == "dm" && await Store.Say(on, FRIENDS, account, what.To).ExecuteScalarAsync() is null) throw new Trouble("You can only send messages to friends.");
		Hurry(account, $"{what.Kind} {what.To} {said}");
		var name = (string)(await Store.Say(on, "select named from accounts where id = $1", account).ExecuteScalarAsync())!;
		if (what.Kind == "dm") await Store.Say(on, "insert into messages (teller, told, said) values ($1, $2, $3)", account, what.To, said).ExecuteNonQueryAsync();
		lock (_lock) {
			var now = DateTime.UtcNow;
			_lines.AddLast(new Kept(new(++_last, what.Kind!, account, name, what.Kind == "dm" ? what.To : 0, said, now), hears));
			while (_lines.Count > MOST || _lines.First is { } first && now - first.Value.Line.At > REMEMBERED) _lines.RemoveFirst();
			_rung.TrySetResult();
			_rung = new(TaskCreationOptions.RunContinuationsAsynchronously);
		}
		if (what.Kind == "dm") friends.Tell(what.To); // there's one more they haven't read
	}

	// --- Messages between friends ---

	public async Task<object> With(long account, long other) {
		var all = new List<Message>();
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, "select id, teller, said, made from messages where least(teller, told) = least($1, $2) and greatest(teller, told) = greatest($1, $2) order by id desc limit $3", account, other, HISTORY).ExecuteReaderAsync();
		while (await got.ReadAsync()) all.Add(new(got.GetInt64(0), got.GetInt64(1), got.GetString(2), got.GetDateTime(3)));
		all.Reverse();
		return new { lines = all };
	}

	public async Task Read(long account, long other) {
		await using var on = await data.OpenConnectionAsync();
		if (await Store.Say(on, "update messages set seen = true where told = $1 and teller = $2 and not seen", account, other).ExecuteNonQueryAsync() > 0) friends.Tell(account);
	}

	// --- Reporting ---

	/// What somebody's said that whoever's reporting them could hear, so nobody has to be taken at their word.
	public async Task<string> Quote(long by, long about, Told[]? inMatch) {
		List<(DateTime At, string Said)> all;
		lock (_lock) all = [.. _lines.Where(one => one.Line.By == about && one.Line.Kind != "dm" && (one.For == null || one.For.Contains(by))).TakeLast(QUOTED).Select(one => (one.Line.At, (one.Line.Kind == "lobby" ? "Lobby: " : "Platoon: ") + one.Line.Said))];
		all.AddRange((inMatch ?? []).TakeLast(QUOTED).Select(one => (DateTimeOffset.FromUnixTimeSeconds(Math.Clamp(one.At, 0, 4102444800)).UtcDateTime, new string([.. Clean(one.Said).Take(LONGEST * 2)]))));
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, "select made, said from messages where teller = $2 and told = $1 and least(teller, told) = least($1, $2) and greatest(teller, told) = greatest($1, $2) and made > now() - interval '7 days' order by id desc limit $3", by, about, QUOTED).ExecuteReaderAsync();
		while (await got.ReadAsync()) all.Add((got.GetDateTime(0), "Message: " + got.GetString(1)));
		return string.Join('\n', all.OrderBy(one => one.At).Select(one => $"{one.At:d MMM HH:mm} {one.Said}"));
	}

	public async Task Report(Reporting one) => await staff.Report(one, await Quote(one.By, one.About, one.Said));

	/// For the match server, which passes on what's said in matches itself: whether they can say anything, and who they don't want to hear.
	public async Task<(bool Hushed, long[] Blocked)> Manners(long account) {
		var hushed = await staff.Hushes(account) != null;
		var blocked = new List<long>();
		await using var on = await data.OpenConnectionAsync();
		await using var got = await Store.Say(on, "select other from blocks where account = $1", account).ExecuteReaderAsync();
		while (await got.ReadAsync()) blocked.Add(got.GetInt64(0));
		return (hushed, [.. blocked]);
	}

	public void Map(RouteGroupBuilder me, Func<HttpContext, long> whose) {
		friends.HasTalked = HasTalked;
		me.MapGet("/chat", async (long? after, HttpContext on) => await Wait(whose(on), after ?? 0, on.RequestAborted) is Heard some ? Results.Ok(some) : Results.NoContent());
		me.MapPost("/chat", async (Saying what, HttpContext on) => {
			await Say(whose(on), what);
			return Results.NoContent();
		});
		me.MapGet("/chat/with/{other:long}", (long other, HttpContext on) => With(whose(on), other));
		me.MapPost("/chat/read", async (Meaning who, HttpContext on) => {
			await Read(whose(on), who.Id);
			return Results.NoContent();
		});
		me.MapPost("/report", async (Complaining what, HttpContext on) => {
			await Report(new(whose(on), what.Id, what.Reason ?? "", 0));
			return Results.NoContent();
		});
	}

	protected override async Task ExecuteAsync(CancellationToken stop) {
		using var every = new PeriodicTimer(TimeSpan.FromHours(1));
		try {
			do {
				try { await store.Whole(on => Store.Say(on, "delete from messages where made < now() - $1", KEPT).ExecuteNonQueryAsync()); }
				catch (Exception why) when (why is NpgsqlException or TimeoutException) { log.LogWarning("Couldn't clear old messages: {Why}", why.Message); }
				lock (_lock)
					foreach (var (account, pace) in _paces.ToArray())
						if (DateTime.UtcNow - pace.At > SAME) _paces.Remove(account);
			} while (await every.WaitForNextTickAsync(stop));
		} catch (OperationCanceledException) { }
	}
}
