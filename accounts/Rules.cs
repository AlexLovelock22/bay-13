using System.Text.Json;

namespace Bay13.Accounts;

/// What everything costs and comes after: rules.json, which tools/export_rules.gd writes from the game's own numbers.
public sealed class Rules {
	/// A part and its tier (build/tiers.gd). After is the one that has to be unlocked first, or -1.
	public sealed record Kind(string Name, int Tier, int After, int Tech, int Bolts, int Start) {
		/// Only the pilot seat: there's no end to those.
		public bool Endless => Bolts == 0;
	}

	/// Something to do in a day (build/challenges.gd). Needs is the part they have to own, On the one it has to be done on, and With the gun it has to be done with, or -1.
	public sealed record Challenge(string Key, int Set, string What, int Many, int Needs, int On, int With, bool Other, string Says);

	sealed record File(int Tiers, int Most, double Back, int StartTech, int StartBolts, int FirstTech, int FirstBolts, int QuickSteps, int ChallengeBolts, int ChallengesBolts, int[] ChallengesTech, Dictionary<string, Challenge> Challenges, Dictionary<int, Kind> Kinds);

	public int Tiers { get; }
	public int Most { get; }
	/// How much of what a part cost comes back for scrapping it.
	public double Back { get; }
	public int StartTech { get; }
	public int StartBolts { get; }
	/// What winning the tutorial's fight pays, once. The points are tier 1's.
	public int FirstTech { get; }
	public int FirstBolts { get; }
	/// How many steps towards the next level it is till a win stops being two (build/levels.gd).
	public int QuickSteps { get; }
	/// What each of a day's challenges pays, and all three on top: cores, and points by the tier they were playing in.
	public int ChallengeBolts { get; }
	public int ChallengesBolts { get; }
	public int[] ChallengesTech { get; }
	public IReadOnlyDictionary<string, Challenge> Challenges { get; }
	public IReadOnlyDictionary<int, Kind> Kinds { get; }

	public Rules() {
		using var from = typeof(Rules).Assembly.GetManifestResourceStream("rules.json")!;
		var file = JsonSerializer.Deserialize<File>(from, new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower })!;
		(ChallengeBolts, ChallengesBolts, ChallengesTech, Challenges) = (file.ChallengeBolts, file.ChallengesBolts, file.ChallengesTech, file.Challenges);
		(Tiers, Most, Back, StartTech, StartBolts, FirstTech, FirstBolts, QuickSteps, Kinds) = (file.Tiers, file.Most, file.Back, file.StartTech, file.StartBolts, file.FirstTech, file.FirstBolts, file.QuickSteps, file.Kinds);
	}
}
