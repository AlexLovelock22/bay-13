using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Xml;
using System.Xml.Linq;

namespace Bay13.Accounts;

/// Signing in on Steam's own page (OpenID 2.0). It needs nothing set up with Steam. We never see a password: Steam sends the browser back
/// with who they are, and then we ask Steam itself whether it really said that.
public sealed partial class Steam(HttpClient http) {
	const string LOGIN = "https://steamcommunity.com/openid/login";
	const string NS = "http://specs.openid.net/auth/2.0";
	static readonly string[] SIGNED = ["op_endpoint", "claimed_id", "identity", "return_to", "response_nonce", "assoc_handle"];

	[GeneratedRegex(@"\Ahttps://steamcommunity\.com/openid/id/([0-9]{17})\z", RegexOptions.CultureInvariant)]
	private static partial Regex Claimed();

	public static string Page(string back, string realm) => LOGIN + QueryString.Create(new Dictionary<string, string?> {
		["openid.ns"] = NS, ["openid.mode"] = "checkid_setup", ["openid.return_to"] = back, ["openid.realm"] = realm,
		["openid.identity"] = NS + "/identifier_select", ["openid.claimed_id"] = NS + "/identifier_select",
	});

	/// Their Steam ID, or null if it isn't Steam that says so, or it wasn't for us.
	public async Task<string?> Who(IQueryCollection said, string back) {
		var fields = said.Where(one => one.Key.StartsWith("openid.")).ToDictionary(one => one.Key, one => one.Value);
		if (fields.Values.Any(value => value.Count != 1)) return null; // said twice, so we and Steam might not read the same one
		string Get(string name) => fields.TryGetValue("openid." + name, out var value) ? value.ToString() : "";
		var who = Claimed().Match(Get("claimed_id"));
		var signed = Get("signed").Split(',');
		if (Get("ns") != NS || Get("mode") != "id_res" || Get("op_endpoint") != LOGIN || Get("return_to") != back || !who.Success
			|| Get("identity") != Get("claimed_id") || SIGNED.Any(name => !signed.Contains(name)))
			return null;
		var ask = fields.ToDictionary(one => one.Key, one => one.Value.ToString());
		ask["openid.mode"] = "check_authentication";
		using var answer = await http.PostAsync(LOGIN, new FormUrlEncodedContent(ask));
		if (!answer.IsSuccessStatusCode) throw new HttpRequestException($"Steam said {(int)answer.StatusCode}");
		var lines = (await answer.Content.ReadAsStringAsync()).Split('\n').Select(line => line.Trim());
		return lines.Contains("is_valid:true") ? who.Groups[1].Value : null;
	}

	/// The Steam IDs of somebody's friends. Null if they keep them private. Anything else that's wrong is an HttpRequestException.
	public async Task<string[]?> Friends(string who, string key) {
		using var ask = new HttpRequestMessage(HttpMethod.Get, $"https://api.steampowered.com/ISteamUser/GetFriendList/v1/?steamid={who}&relationship=friend");
		ask.Headers.Add("x-webapi-key", key); // not in the address, which can end up in logs
		using var soon = new CancellationTokenSource(TimeSpan.FromSeconds(5)); // somebody's looking at the page
		try {
			using var answer = await http.SendAsync(ask, soon.Token);
			if (answer.StatusCode == HttpStatusCode.Unauthorized) return null;
			if (!answer.IsSuccessStatusCode) throw new HttpRequestException($"Steam said {(int)answer.StatusCode}{(answer.StatusCode == HttpStatusCode.Forbidden ? ", so BAY13_STEAM_KEY is wrong" : "")}");
			using var said = JsonDocument.Parse(await answer.Content.ReadAsStringAsync(soon.Token));
			return said.RootElement.TryGetProperty("friendslist", out var list) ? [.. list.GetProperty("friends").EnumerateArray().Select(one => one.GetProperty("steamid").GetString()!)] : null;
		} catch (Exception why) when (why is OperationCanceledException or JsonException or KeyNotFoundException or InvalidOperationException) {
			throw new HttpRequestException("Steam didn't answer as it should", why);
		}
	}

	/// What they're called on Steam just now, from their public page, which says so even if the rest of it's private. Null if it can't be
	/// found out: that's no reason not to let them in.
	public async Task<string?> Name(string who) {
		try {
			using var answer = await http.GetAsync($"https://steamcommunity.com/profiles/{who}/?xml=1");
			if (!answer.IsSuccessStatusCode) return null;
			var said = XDocument.Parse(await answer.Content.ReadAsStringAsync()).Root?.Element("steamID")?.Value;
			return said is null ? null : WebUtility.HtmlDecode(said); // quotes and so on are written as they would be in a page, even here
		} catch (Exception why) when (why is HttpRequestException or TaskCanceledException or XmlException) {
			return null;
		}
	}
}
