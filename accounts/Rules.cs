using System.Text.Json;

namespace Bay13.Accounts;

/// What everything costs and comes after: rules.json, which tools/export_rules.gd writes from the game's own numbers.
public sealed class Rules {
	/// A part and its tier (build/tiers.gd). After is the one that has to be unlocked first, or -1.
	public sealed record Kind(string Name, int Tier, int After, int Tech, int Bolts, int Start) {
		/// Plain blocks: there's no end to them once they're unlocked.
		public bool Endless => Bolts == 0;
	}

	sealed record File(int Tiers, int Most, double Back, int StartTech, int StartBolts, Dictionary<int, Kind> Kinds);

	public int Tiers { get; }
	public int Most { get; }
	/// How much of what a part cost comes back for scrapping it.
	public double Back { get; }
	public int StartTech { get; }
	public int StartBolts { get; }
	public IReadOnlyDictionary<int, Kind> Kinds { get; }

	public Rules() {
		using var from = typeof(Rules).Assembly.GetManifestResourceStream("rules.json")!;
		var file = JsonSerializer.Deserialize<File>(from, new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower })!;
		(Tiers, Most, Back, StartTech, StartBolts, Kinds) = (file.Tiers, file.Most, file.Back, file.StartTech, file.StartBolts, file.Kinds);
	}
}
