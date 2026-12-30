namespace Bay13.Accounts;

public sealed record Answering(string Platoon, bool Yes);
/// The robot they'd bring: its tier, or 0 if it can't fight.
public sealed record Readying(int Tier, bool Ready);

/// Friends who fight together, always on the same side. They're only kept in memory: they're for as long as everyone's about. Who can ask
/// whom is up to Friends, which also tells everyone. Whatever's done here gives back whoever has something new to be told.
public sealed class Platoons {
	public const int MOST = 4;
	static readonly TimeSpan SENT = TimeSpan.FromSeconds(60); // after setting off, how long the match server's told who belongs together
	static readonly TimeSpan MISSED = TimeSpan.FromMinutes(2); // how long somebody can be gone before they're out of it

	public sealed record Member(long Id, string Name, int Tier, bool Ready, string Doing);
	/// Goes up by one each time they set off.
	public sealed record Shown(string Id, long Leader, int Went, List<Member> Members);
	public sealed record Invited(string Platoon, long Id, string Name);
	/// For the match server: who's to be waited for.
	public sealed record Group(string Id, long[] Members);

	sealed class Seat { public int Tier; public bool Ready; public DateTime Seen = DateTime.UtcNow; }
	sealed class Platoon {
		public readonly string Id = Guid.NewGuid().ToString("N");
		public readonly List<long> Order = []; // the leader's first, and then whoever's been in it longest
		public readonly Dictionary<long, Seat> Seats = [];
		public readonly Dictionary<long, (long By, DateTime When)> Asked = [];
		public int Went;
		public DateTime At = DateTime.MinValue;
		public long[] Sent = [];
		public readonly HashSet<long> Due = []; // who hasn't got to the match server yet
		public string Trip = "";
		public IEnumerable<long> All => Order.Concat(Asked.Keys);
	}
	readonly Lock _lock = new();
	readonly Dictionary<long, Platoon> _in = [];
	readonly Dictionary<string, Platoon> _all = [];

	void Join(Platoon to, long account) {
		to.Asked.Remove(account);
		to.Order.Add(account);
		to.Seats[account] = new();
		_in[account] = to;
	}

	// There's no platoon of one, unless it's waiting for somebody.
	void Tidy(Platoon one) {
		if (one.Order.Count > 1 || one.Order.Count == 1 && one.Asked.Count > 0) return;
		foreach (var account in one.Order) _in.Remove(account);
		_all.Remove(one.Id);
	}

	long[] Go(long account) {
		if (!_in.Remove(account, out var from)) return [];
		long[] told = [.. from.All];
		from.Order.Remove(account);
		from.Seats.Remove(account);
		Tidy(from);
		return told;
	}

	public long[] Invite(long by, long other) {
		lock (_lock) {
			if (_in.TryGetValue(by, out var to) && to.Order.Contains(other)) throw new Trouble("They're in your platoon already.");
			if (to != null && to.Order.Count + to.Asked.Keys.Count(one => one != other) >= MOST) throw new Trouble($"There's only room for {MOST} in a platoon.");
			if (to == null) {
				to = new();
				_all[to.Id] = to;
				Join(to, by);
			}
			to.Asked[other] = (by, DateTime.UtcNow);
			return [.. to.All];
		}
	}

	public long[] Answer(long account, Answering said) {
		lock (_lock) {
			if (!_all.TryGetValue(said.Platoon ?? "", out var to) || !to.Asked.ContainsKey(account)) {
				if (said.Yes) throw new Trouble("That platoon's gone.");
				return [account];
			}
			long[] told = [.. to.All];
			if (!said.Yes) {
				to.Asked.Remove(account);
				Tidy(to);
				return told;
			}
			if (to.Order.Count >= MOST) throw new Trouble("That platoon's full.");
			told = [.. told, .. Go(account)];
			Join(to, account);
			return told;
		}
	}

	public long[] Leave(long account) {
		lock (_lock) return Go(account);
	}

	/// The leader sending somebody away, or not waiting for their answer any more.
	public long[] Dismiss(long by, long other) {
		lock (_lock) {
			if (!_in.TryGetValue(by, out var from) || from.Order[0] != by || by == other) throw new Trouble("Only the platoon's leader can do that.");
			long[] told = [.. from.All];
			if (from.Asked.Remove(other)) Tidy(from);
			else if (from.Order.Contains(other)) Go(other);
			return told;
		}
	}

	public long[] Ready(long account, Readying said) {
		lock (_lock) {
			if (!_in.TryGetValue(account, out var here)) return [account];
			var seat = here.Seats[account];
			seat.Tier = Math.Clamp(said.Tier, 0, 5);
			seat.Ready = said.Ready && seat.Tier > 0;
			return [.. here.Order];
		}
	}

	/// They're off to find a match. Matches take robots within a tier of each other, so so do platoons.
	public long[] Set(long by) {
		lock (_lock) {
			if (!_in.TryGetValue(by, out var here)) throw new Trouble("You aren't in a platoon.");
			if (here.Order[0] != by) throw new Trouble("Only the platoon's leader can start.");
			if (here.Order.Count < 2) throw new Trouble("Nobody's joined your platoon yet.");
			var tiers = here.Seats.Values.Select(one => one.Tier).ToArray();
			if (here.Seats[by].Tier == 0) throw new Trouble("Your robot needs a pilot seat first.");
			if (here.Order.Skip(1).Any(one => !here.Seats[one].Ready)) throw new Trouble("Not everyone in your platoon is ready.");
			if (tiers.Max() - tiers.Min() > 1) throw new Trouble($"Your platoon has robots from tier {tiers.Min()} to tier {tiers.Max()}. They have to be within one tier of each other.");
			foreach (var seat in here.Seats.Values) seat.Ready = false; // each match is asked about afresh
			here.Went++;
			here.At = DateTime.UtcNow;
			here.Sent = [.. here.Order];
			here.Trip = $"{here.Id}-{here.Went}";
			here.Due.Clear();
			here.Due.UnionWith(here.Order);
			return here.Sent;
		}
	}

	/// They've got to the match server. Says who belongs with them, once each time they set off, or null if they've come by themselves.
	public Group? Arrive(long account) {
		lock (_lock)
			return _in.TryGetValue(account, out var here) && DateTime.UtcNow - here.At < SENT && here.Due.Remove(account) ? new(here.Trip, here.Sent) : null;
	}

	/// Puts out whoever's been gone for too long, and forgets invitations nobody's answered.
	public List<long> Look(Func<long, bool> isOn) {
		var told = new List<long>();
		lock (_lock) {
			var now = DateTime.UtcNow;
			foreach (var one in _all.Values.ToArray()) {
				foreach (var (account, seat) in one.Seats.ToArray()) {
					if (isOn(account)) seat.Seen = now;
					else if (now - seat.Seen > MISSED) told.AddRange(Go(account));
				}
				var late = one.Asked.Where(asked => now - asked.Value.When > MISSED).Select(asked => asked.Key).ToArray();
				if (late.Length == 0) continue;
				told.AddRange(one.All);
				foreach (var account in late) one.Asked.Remove(account);
				Tidy(one);
			}
		}
		return told;
	}

	/// Whoever has to be named to show this one what they're in.
	public (Shown?, List<Invited>) Show(long account, Func<long, string> doing, Dictionary<long, string> names) {
		lock (_lock) {
			string Name(long one) => names.GetValueOrDefault(one, "Player");
			var mine = _in.GetValueOrDefault(account);
			return (mine == null ? null : new(mine.Id, mine.Order[0], mine.Went, [.. mine.Order.Select(one => new Member(one, Name(one), mine.Seats[one].Tier, mine.Seats[one].Ready, doing(one))), .. mine.Asked.Keys.Select(one => new Member(one, Name(one), 0, false, "asked"))]),
				[.. _all.Values.Where(one => one.Asked.ContainsKey(account)).Select(one => new Invited(one.Id, one.Asked[account].By, Name(one.Asked[account].By)))]);
		}
	}

	/// Everyone who's really in it with them, themselves too.
	public long[] Together(long account) {
		lock (_lock) return [.. _in.GetValueOrDefault(account)?.Order ?? []];
	}

	public long[] Around(long account) {
		lock (_lock) return [.. (_in.GetValueOrDefault(account)?.All ?? []).Concat(_all.Values.Where(one => one.Asked.ContainsKey(account)).Select(one => one.Asked[account].By)).Distinct()];
	}
}
