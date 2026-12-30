using System.Text.Json;

namespace Bay13.Accounts;

/// What everything costs and comes after: rules.json, which tools/export_rules.gd writes from the game's own numbers.
public sealed class Rules {
	/// A part and its tier (build/tiers.gd). After is the one that has to be unlocked first, or -1.
	public sealed record Kind(string Name, int Tier, int After, int Tech, int Bolts, int Start) {
		/// Only the pilot seat: there's no end to those.
		public bool Endless => Bolts == 0;
	}

	sealed record File(int Tiers, int Most, double Back, int StartTech, int StartBolts, int FirstTech, int FirstBolts, int QuickSteps, Dictionary<int, Kind> Kinds);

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
	public IReadOnlyDictionary<int, Kind> Kinds { get; }

	public Rules() {
		using var from = typeof(Rules).Assembly.GetManifestResourceStream("rules.json")!;
		var file = JsonSerializer.Deserialize<File>(from, new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower })!;
		(Tiers, Most, Back, StartTech, StartBolts, FirstTech, FirstBolts, QuickSteps, Kinds) = (file.Tiers, file.Most, file.Back, file.StartTech, file.StartBolts, file.FirstTech, file.FirstBolts, file.QuickSteps, file.Kinds);
	}
}
