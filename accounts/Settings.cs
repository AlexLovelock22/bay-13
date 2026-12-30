using Npgsql;

namespace Bay13.Accounts;

/// How it's been set up, from the environment: BAY13_DATABASE_HOST and so on. The development server (tools/dev.ps1) and the live one
/// (docker/bay13-accounts.xml) differ only in these.
public sealed class Settings {
	public required string Database { get; init; }
	/// Where players' browsers find it: https://..., or http://localhost:8480 while it's being made.
	public required Uri Address { get; init; }
	/// Lets anyone sign in as a made-up player, without Steam.
	public bool Pretend { get; init; }
	/// It's behind something that passes on who's really asking, such as Nginx Proxy Manager. Only say so if nothing else can reach it.
	public bool Proxied { get; init; }
	/// What the match server proves it's ours with, or "" if there isn't one to talk to. Whoever has it can pay anybody anything.
	public string MatchKey { get; init; } = "";
	/// The password for the page of everyone's matches (/battles), or "" for no page. With Pretend it needs none.
	public string PageKey { get; init; } = "";

	/// Asks Steam who people's friends are, or "" if they can only be added by code. Whoever has it can ask Steam things as whoever it was given to.
	public string SteamKey { get; init; } = "";

	/// Whose game it is, unless BAY13_OWNER says otherwise. It's a public Steam profile, and nobody gets in with it but by signing in to Steam as them.
	const string OURS = "76561198153052876";

	/// The Steam ID of whoever says who's staff, or "" for no staff page (/staff). With Pretend it's test player 1.
	public string Owner { get; init; } = "";

	public static Settings Read() {
		string Get(string name, string? otherwise = null) {
			var said = Environment.GetEnvironmentVariable("BAY13_" + name)?.Trim();
			return !string.IsNullOrEmpty(said) ? said : otherwise ?? throw new Trouble($"BAY13_{name} needs setting");
		}
		var database = new NpgsqlConnectionStringBuilder {
			Host = Get("DATABASE_HOST"), Port = int.Parse(Get("DATABASE_PORT", "5432")), Database = Get("DATABASE_NAME", "bay13"),
			Username = Get("DATABASE_USER", "bay13"), Password = Get("DATABASE_PASSWORD"),
		};
		return new Settings {
			Database = database.ConnectionString, Address = new Uri(Get("ADDRESS").TrimEnd('/')),
			Pretend = Get("PRETEND", "no") == "yes", Proxied = Get("PROXIED", "no") == "yes", MatchKey = Get("MATCH_KEY", ""), PageKey = Get("PAGE_KEY", ""), SteamKey = Get("STEAM_KEY", ""), Owner = Get("OWNER", OURS),
		}.Checked();
	}

	/// Pretend players are for one computer only, and everywhere else it has to be https, or sign-ins could be read on the way.
	public Settings Checked() {
		if (Pretend && !Address.IsLoopback) throw new Trouble("BAY13_PRETEND is only for a server on this computer, at http://localhost");
		if (Address.Scheme != "https" && !Address.IsLoopback) throw new Trouble("BAY13_ADDRESS has to start with https://");
		if (Address.AbsolutePath != "/") throw new Trouble("BAY13_ADDRESS can't have anything after the name");
		if (MatchKey != "" && MatchKey.Length < 32) throw new Trouble("BAY13_MATCH_KEY has to be at least 32 letters long: openssl rand -hex 32 makes one");
		if (PageKey != "" && PageKey.Length < 16) throw new Trouble("BAY13_PAGE_KEY has to be at least 16 letters long");
		if (SteamKey != "" && (SteamKey.Length != 32 || !SteamKey.All(char.IsAsciiHexDigit))) throw new Trouble("BAY13_STEAM_KEY has to be the 32 letters and numbers from https://steamcommunity.com/dev/apikey");
		if (Owner != "" && (Owner.Length != 17 || !Owner.All(char.IsAsciiDigit))) throw new Trouble("BAY13_OWNER has to be a Steam ID, which is 17 numbers");
		return this;
	}

	/// Somewhere on it.
	public string At(string path) => Address.GetLeftPart(UriPartial.Authority) + path;
}

/// Something that can be put to whoever's asking, or whoever's running it, as it is.
public sealed class Trouble(string says) : Exception(says);
