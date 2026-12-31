using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Web;
using Bay13.Accounts;
using Npgsql;

// Checks the accounts service against a real database, which it makes for itself and then drops, and a pretend Steam. Nothing it does
// leaves this computer. "tools\dev.ps1 -Check" runs it here, and .github/workflows/accounts.yml before a release.

const string LOGIN = "https://steamcommunity.com/openid/login";
var failed = 0;
void Is(string what, bool right) {
	if (!right) failed++;
	Console.WriteLine($"  {(right ? "ok    " : "WRONG ")} {what}");
	if (!right && Environment.GetEnvironmentVariable("GITHUB_ACTIONS") == "true") Console.WriteLine($"::error title=Wrong::{what}"); // so it's on the run's own page, not only in its log
}

string Said(string name, string otherwise = "") => Environment.GetEnvironmentVariable("BAY13_DATABASE_" + name) is { Length: > 0 } said ? said : otherwise;
var main = new NpgsqlConnectionStringBuilder { Host = Said("HOST", "127.0.0.1"), Port = int.Parse(Said("PORT", "5432")), Database = Said("NAME", "postgres"), Username = Said("USER", "bay13"), Password = Said("PASSWORD") };
var own = new NpgsqlConnectionStringBuilder(main.ConnectionString) { Database = "bay13_check_" + Guid.NewGuid().ToString("N")[..8] };
await using var maker = NpgsqlDataSource.Create(main.ConnectionString);
await using (var make = maker.CreateCommand($"create database {own.Database}")) await make.ExecuteNonQueryAsync();
try {
	var steam = new PretendSteam();
	var port = Free();
	var settings = new Settings { Database = own.ConnectionString, Address = new Uri($"http://localhost:{port}"), Pretend = true, MatchKey = new string('k', 32) }.Checked();
	var app = App.Build(settings, steam);
	app.Urls.Add($"http://localhost:{port}");
	var store = app.Services.GetRequiredService<Store>();
	await Task.WhenAll(store.Update(), store.Update()); // two copies starting at once
	await store.Update(); // and again, when there's nothing to do
	await app.StartAsync();
	await Everything(settings, steam, store);
	await app.StopAsync();
	await app.DisposeAsync();
} finally {
	NpgsqlConnection.ClearAllPools();
	await using var drop = maker.CreateCommand($"drop database {own.Database} with (force)");
	await drop.ExecuteNonQueryAsync();
}
Console.WriteLine(failed == 0 ? "CHECK PASSED" : $"CHECK FAILED: {failed} wrong");
return failed == 0 ? 0 : 1;

async Task Everything(Settings settings, PretendSteam steam, Store store) {
	var game = new HttpClient { BaseAddress = settings.Address };
	HttpClient Browser() => new(new HttpClientHandler { AllowAutoRedirect = false }) { BaseAddress = settings.Address };
	async Task<HttpResponseMessage> Press(HttpClient browser, string at, string? origin) {
		var press = new HttpRequestMessage(HttpMethod.Post, at);
		if (origin != null) press.Headers.Add("Origin", origin);
		return await browser.SendAsync(press);
	}
	var here = settings.At("");
	async Task<JsonElement> Start() => await (await game.PostAsync("/signin", null)).Content.ReadFromJsonAsync<JsonElement>();
	Task<HttpResponseMessage> Claim(JsonElement one, string? secret = null) => game.PostAsJsonAsync("/signin/claim", new { id = one.GetProperty("id").GetString(), secret = secret ?? one.GetProperty("secret").GetString() });
	Dictionary<string, string> Answer(string id, string who) => new() {
		["openid.ns"] = "http://specs.openid.net/auth/2.0", ["openid.mode"] = "id_res", ["openid.op_endpoint"] = LOGIN,
		["openid.claimed_id"] = "https://steamcommunity.com/openid/id/" + who, ["openid.identity"] = "https://steamcommunity.com/openid/id/" + who,
		["openid.return_to"] = settings.At($"/signin/{id}/back"), ["openid.response_nonce"] = "2026-12-26T00:00:00Zabc", ["openid.assoc_handle"] = "1234567890",
		["openid.signed"] = "signed,op_endpoint,claimed_id,identity,return_to,response_nonce,assoc_handle", ["openid.sig"] = "good",
	};
	string Back(string id, Dictionary<string, string> said) => $"/signin/{id}/back?" + string.Join("&", said.Select(one => one.Key + "=" + Uri.EscapeDataString(one.Value)));

	Console.WriteLine("Signing in with Steam");
	Is("it's well", (await game.GetAsync("/health")).IsSuccessStatusCode);
	var first = await Start();
	var id = first.GetProperty("id").GetString()!;
	var browser = Browser();
	var page = await browser.GetAsync("/signin/" + id);
	Is("the page shows the game's code", (await page.Content.ReadAsStringAsync()).Contains(first.GetProperty("code").GetString()!));
	Is("the game's told to wait", (await Claim(first)).StatusCode == HttpStatusCode.Accepted);
	Is("another site can't press the button", (await Press(browser, $"/signin/{id}/steam", "https://example.com")).StatusCode == HttpStatusCode.Gone);
	Is("nor can one that won't say where it is", (await Press(browser, $"/signin/{id}/steam", null)).StatusCode == HttpStatusCode.Gone);
	var sent = await Press(browser, $"/signin/{id}/steam", here);
	var asked = HttpUtility.ParseQueryString(sent.Headers.Location?.Query ?? "");
	Is("the button goes to Steam", sent.StatusCode == HttpStatusCode.Redirect && sent.Headers.Location!.ToString().StartsWith(LOGIN + "?") && asked["openid.return_to"] == settings.At($"/signin/{id}/back"));

	const string WHO = "76561190000000001";
	async Task<bool> Refuses(Action<Dictionary<string, string>> change, HttpClient? from = null, string extra = "") {
		var said = Answer(id, WHO);
		change(said);
		var got = await (from ?? browser).GetAsync(Back(id, said) + extra);
		return !got.IsSuccessStatusCode && (await Claim(first)).StatusCode == HttpStatusCode.Accepted;
	}
	Is("an answer Steam didn't sign is refused", await Refuses(said => said["openid.sig"] = "forged"));
	Is("so is one from another site", await Refuses(said => said["openid.op_endpoint"] = "https://example.com/openid/login"));
	Is("and one about somebody at another site", await Refuses(said => said["openid.claimed_id"] = said["openid.identity"] = "https://example.com/openid/id/" + WHO));
	Is("and one that was for another site", await Refuses(said => said["openid.return_to"] = "https://example.com/"));
	Is("and one that isn't signed all through", await Refuses(said => said["openid.signed"] = "signed,op_endpoint,return_to"));
	Is("and one that says two things", await Refuses(_ => { }, extra: "&openid.claimed_id=https%3A%2F%2Fsteamcommunity.com%2Fopenid%2Fid%2F76561190000000002"));
	Is("and somebody saying no", await Refuses(said => said["openid.mode"] = "cancel"));
	Is("another browser can't finish it", await Refuses(_ => { }, Browser()));
	steam.Down = true;
	Is("it survives Steam being down", await Refuses(_ => { }));
	steam.Down = false;
	Is("a real one works", (await browser.GetAsync(Back(id, Answer(id, WHO)))).IsSuccessStatusCode);
	Is("once", !(await browser.GetAsync(Back(id, Answer(id, WHO)))).IsSuccessStatusCode);
	Is("the wrong game can't have it", (await Claim(first, new string('0', 64))).StatusCode == HttpStatusCode.Gone);
	var token = (await (await Claim(first)).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString()!;
	Is("the right one can", token.Length == 64);
	Is("once", (await Claim(first)).StatusCode == HttpStatusCode.Gone);

	Console.WriteLine("What they have");
	HttpClient As(string with) {
		var made = new HttpClient { BaseAddress = settings.Address };
		made.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", with);
		return made;
	}
	async Task<string> Be(int who) {
		var one = await Start();
		var at = one.GetProperty("id").GetString();
		await Press(Browser(), $"/signin/{at}/pretend/{who}", here);
		return (await (await Claim(one)).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString()!;
	}
	var me = As(token);
	Is("they're called what they are on Steam", (await me.GetFromJsonAsync<JsonElement>("/me")).GetProperty("name").GetString() == "Rabscuttle");
	async Task<JsonElement> Mine(HttpClient whose) => await whose.GetFromJsonAsync<JsonElement>("/me");
	long Bolts(JsonElement of) => of.GetProperty("bolts").GetInt64();
	int Tech(JsonElement of, int tier) => of.GetProperty("tech")[tier - 1].GetInt32();
	int Many(JsonElement of, int kind) => of.GetProperty("own").TryGetProperty(kind.ToString(), out var many) ? many.GetInt32() : 0;
	Task<HttpResponseMessage> Print(HttpClient whose, int kind, int many, Guid? request = null) => whose.PostAsJsonAsync("/me/print", new { request = request ?? Guid.NewGuid(), kind, many });
	Task<HttpResponseMessage> Unlock(HttpClient whose, int kind) => whose.PostAsJsonAsync("/me/unlock", new { request = Guid.NewGuid(), kind });
	var rules = new Rules();
	const int WHEEL = 2, HOVER = 3, LASER = 4, PLASMA = 5;

	Is("nobody gets in without signing in", (await game.GetAsync("/me")).StatusCode == HttpStatusCode.Unauthorized && (await As(new string('0', 64)).GetAsync("/me")).StatusCode == HttpStatusCode.Unauthorized);
	var has = await Mine(me);
	Is("they start with what the game gives", Bolts(has) == rules.StartBolts && Tech(has, 1) == rules.StartTech && Many(has, WHEEL) == rules.Kinds[WHEEL].Start && rules.Kinds[WHEEL].Start > 0);
	const int TECH = 100, BOLTS = 3000; // given to them, as they start with too little to try things with
	Task<HttpResponseMessage> Fund(HttpClient whose) => whose.PostAsJsonAsync("/me/give", new { request = Guid.NewGuid(), points = new[] { TECH, 0, 0, 0, 0 }, bolts = BOLTS });
	await Fund(me);
	var once = Guid.NewGuid();
	await Print(me, WHEEL, 3, once);
	await Print(me, WHEEL, 3, once);
	has = await Mine(me);
	Is("asking twice prints once", Many(has, WHEEL) == rules.Kinds[WHEEL].Start + 3 && Bolts(has) == rules.StartBolts + BOLTS - 3 * rules.Kinds[WHEEL].Bolts);
	Is("but not for something else", (await Print(me, HOVER, 3, once)).StatusCode == HttpStatusCode.Conflict);
	Is("they can't print without a blueprint", (await Print(me, PLASMA, 1)).StatusCode == HttpStatusCode.Conflict);
	Is("or what never runs out", (await Print(me, 0, 1)).StatusCode == HttpStatusCode.Conflict);
	Is("or none, or fewer", (await Print(me, WHEEL, 0)).StatusCode == HttpStatusCode.Conflict && (await Print(me, WHEEL, -5)).StatusCode == HttpStatusCode.Conflict);
	Is("or more than they can pay for", (await Print(me, WHEEL, 900)).StatusCode == HttpStatusCode.Conflict);
	Is("or what there isn't", (await Print(me, 77, 1)).StatusCode == HttpStatusCode.Conflict);
	await Unlock(me, PLASMA);
	has = await Mine(me);
	Is("unlocking takes tech points", Tech(has, 1) == rules.StartTech + TECH - rules.Kinds[PLASMA].Tech && has.GetProperty("known").EnumerateArray().Any(one => one.GetInt32() == PLASMA));
	Is("once", (await Unlock(me, PLASMA)).StatusCode == HttpStatusCode.Conflict);
	Is("not without what's before it", (await Unlock(me, 200 + WHEEL)).StatusCode == HttpStatusCode.Conflict);
	await Unlock(me, 100 + WHEEL);
	Is("the tier below's points will do", Tech(await Mine(me), 1) == Tech(has, 1) - rules.Kinds[100 + WHEEL].Tech);
	Is("but not from further down", (await Unlock(me, 200 + WHEEL)).StatusCode == HttpStatusCode.Conflict);
	has = await Mine(me);
	await me.PostAsJsonAsync("/me/give", new { request = Guid.NewGuid(), points = new[] { 0, rules.Kinds[200 + WHEEL].Tech, 0, 0, 0 }, bolts = 0 });
	await Unlock(me, 100 + HOVER);
	await Unlock(me, 100 + LASER);
	var both = await Mine(me);
	Is("and its own make up the rest", Tech(both, 1) == 0 && Tech(both, 2) == rules.Kinds[200 + WHEEL].Tech - (rules.Kinds[100 + HOVER].Tech + rules.Kinds[100 + LASER].Tech - Tech(has, 1)));
	Is("then it can be printed", (await Print(me, PLASMA, 1)).IsSuccessStatusCode);
	Is("nothing refused was charged for", Bolts(await Mine(me)) == Bolts(has) - rules.Kinds[PLASMA].Bolts);

	var other = As(await Be(2));
	await Fund(other);
	var cost = rules.Kinds[HOVER].Bolts;
	var most = (rules.StartBolts + BOLTS) / cost;
	var rush = await Task.WhenAll(Enumerable.Range(0, most + 10).Select(_ => Print(other, HOVER, 1)));
	has = await Mine(other);
	Is("a rush can't spend the same bolts twice", rush.Count(one => one.IsSuccessStatusCode) == most && Bolts(has) == rules.StartBolts + BOLTS - most * cost && Many(has, HOVER) == rules.Kinds[HOVER].Start + most);
	Is("and nobody else is charged", Many(await Mine(me), HOVER) == rules.Kinds[HOVER].Start);
	Is("names are kept", (await (await me.PostAsJsonAsync("/me/name", new { name = " Zoë\n " })).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("name").GetString() == "Zoë");
	Is("if they fit", (await me.PostAsJsonAsync("/me/name", new { name = new string('a', 33) })).StatusCode == HttpStatusCode.Conflict && (await me.PostAsJsonAsync("/me/name", new { name = " " })).StatusCode == HttpStatusCode.Conflict);
	async Task<string> Again(string? called) { // signing in with Steam again, after changing their name there
		steam.Called = called;
		var one = await Start();
		var at = one.GetProperty("id").GetString()!;
		var with = Browser();
		await Press(with, $"/signin/{at}/steam", here);
		await with.GetAsync(Back(at, Answer(at, WHO)));
		var now = As((await (await Claim(one)).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString()!);
		return (await Mine(now)).GetProperty("name").GetString()!;
	}
	Is("until they sign in with another on Steam", await Again("Ann <3 \"The Brand\" & Co") == "Ann <3 \"The Brand\" & Co");
	Is("as much of it as fits", await Again("1234567890123456789012345678901\U0001F916") == "1234567890123456789012345678901");
	Is("and they still get in if Steam won't say", await Again(null) == "1234567890123456789012345678901" && await Again(" ") == "1234567890123456789012345678901");
	Task<HttpResponseMessage> Scrap(HttpClient whose, int kind, int many, Guid? request = null) => whose.PostAsJsonAsync("/me/scrap", new { request = request ?? Guid.NewGuid(), kind, many });
	once = Guid.NewGuid();
	await Scrap(other, HOVER, 2, once);
	await Scrap(other, HOVER, 2, once);
	Is("salvaging gives half back, once", Bolts(await Mine(other)) == Bolts(has) + cost / 2 * 2 && Many(await Mine(other), HOVER) == Many(has, HOVER) - 2);
	has = await Mine(other);
	Is("but only for what they have", (await Scrap(other, HOVER, 900)).StatusCode == HttpStatusCode.Conflict && (await Scrap(other, HOVER, -1)).StatusCode == HttpStatusCode.Conflict && (await Scrap(other, 0, 1)).StatusCode == HttpStatusCode.Conflict && Bolts(await Mine(other)) == Bolts(has));
	var third = As(await Be(3));
	Task<HttpResponseMessage> Reset(HttpClient whose, object own, Guid? request = null, int[]? points = null, long bolts = 777) =>
		whose.PostAsJsonAsync("/me/reset", new { request = request ?? Guid.NewGuid(), points = points ?? [9, 8, 7, 6, 5], bolts, known = new[] { PLASMA }, own });
	var old = new Dictionary<string, int> { [WHEEL.ToString()] = 11, [PLASMA.ToString()] = 3 };
	var start = await Mine(third);
	Is("nobody can say what a new account starts with", (await third.PostAsJsonAsync("/me/bring", new { request = Guid.NewGuid(), points = new[] { 9, 8, 7, 6, 5 }, bolts = 777, known = new[] { PLASMA }, own = new Dictionary<string, int>() })).StatusCode == HttpStatusCode.NotFound && Bolts(await Mine(third)) == Bolts(start));
	Is("a server on this computer can say what they have, but not nonsense", (await Task.WhenAll(Reset(third, new Dictionary<string, int> { ["0"] = 5 }), Reset(third, new Dictionary<string, int> { ["77"] = 5 }), Reset(third, new Dictionary<string, int> { ["2"] = rules.Most + 1 }),
		Reset(third, old, points: [1]), Reset(third, old, points: [-1, 0, 0, 0, 0]), Reset(third, old, bolts: -1))).All(got => got.StatusCode == HttpStatusCode.Conflict));
	once = Guid.NewGuid();
	await Reset(third, old, once);
	Is("asking twice is all right", (await Reset(third, old, once)).IsSuccessStatusCode);
	var theirs = await Mine(third);
	Is("it's all as asked", Bolts(theirs) == 777 && Tech(theirs, 1) == 9 && Tech(theirs, 5) == 5 && Many(theirs, WHEEL) == 11 && Many(theirs, PLASMA) == 3 && Many(theirs, HOVER) == 0 && theirs.GetProperty("known").GetArrayLength() == 1);
	await third.PostAsJsonAsync("/me/give", new { request = Guid.NewGuid(), points = new[] { 1, 0, 0, 0, 2 }, bolts = 23 });
	theirs = await Mine(third);
	Is("it can give them more", Bolts(theirs) == 800 && Tech(theirs, 1) == 10 && Tech(theirs, 5) == 7);
	Is("and start them over", (await Reset(third, old, bolts: 5)).IsSuccessStatusCode && Bolts(await Mine(third)) == 5);
	once = Guid.NewGuid();
	var third_ = theirs.GetProperty("id").GetInt64(); // straight to the store but for the one, as there's a limit to how much is asked from the same place
	var untaught = await store.Look(third_);
	theirs = await (await third.PostAsJsonAsync("/me/taught", new { request = once })).Content.ReadFromJsonAsync<JsonElement>();
	Is("winning the tutorial's fight pays", rules.FirstBolts > 0 && Bolts(theirs) == untaught.Bolts + rules.FirstBolts && Tech(theirs, 1) == untaught.Tech[0] + rules.FirstTech && !untaught.Taught && theirs.GetProperty("taught").GetBoolean());
	async Task<bool> Refused(Guid request) { try { await store.Teach(third_, request); return false; } catch (Trouble) { return true; } }
	Is("once, however often it's asked", !await Refused(once) && (await Task.WhenAll(Refused(Guid.NewGuid()), Refused(Guid.NewGuid()))).All(one => one) && (await store.Look(third_)).Bolts == Bolts(theirs));
	Is("signing in again finds the same account", Bolts(await Mine(As(await Be(2)))) == Bolts(has));

	Console.WriteLine("Matches");
	var match = As(settings.MatchKey);
	async Task<string> Pass(HttpClient whose) => (await (await whose.PostAsync("/me/pass", null)).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("pass").GetString()!;
	Task<HttpResponseMessage> Enter(string pass, HttpClient? by = null) => (by ?? match).PostAsJsonAsync("/match/enter", new { pass });
	Task<HttpResponseMessage> Pay(long account, Guid request, long bolts, HttpClient? by = null) => (by ?? match).PostAsJsonAsync("/match/pay", new { request, account, points = new[] { 0, 4, 0, 0, 0 }, bolts });
	var pass = await Pass(other);
	var id2 = (await Mine(other)).GetProperty("id").GetInt64();
	Is("only the match server can use a pass", (await Enter(pass, game)).StatusCode == HttpStatusCode.Unauthorized && (await Enter(pass, other)).StatusCode == HttpStatusCode.Unauthorized);
	var entered = await Enter(pass);
	Is("it says whose it is, and what they have", await entered.Content.ReadFromJsonAsync<JsonElement>() is var who && who.GetProperty("id").GetInt64() == id2 && Many(who, HOVER) == Many(has, HOVER));
	Is("once", (await Enter(pass)).StatusCode == HttpStatusCode.Gone && (await Enter("")).StatusCode == HttpStatusCode.Gone);
	pass = await Pass(other);
	await using (var on = NpgsqlDataSource.Create(own.ConnectionString)) await on.CreateCommand("update passes set until = now() - interval '1 second'").ExecuteNonQueryAsync();
	Is("and not when it's old", (await Enter(pass)).StatusCode == HttpStatusCode.Gone);
	Is("a pass doesn't sign anyone in", (await As(await Pass(other)).GetAsync("/me")).StatusCode == HttpStatusCode.Unauthorized);
	once = Guid.NewGuid();
	Is("players can't pay themselves", (await Pay(id2, once, 50, other)).StatusCode == HttpStatusCode.Unauthorized && Bolts(await Mine(other)) == Bolts(has));
	Is("a match can", (await Pay(id2, once, 50)).IsSuccessStatusCode && (await Pay(id2, once, 50)).IsSuccessStatusCode);
	var richer = await Mine(other);
	Is("once, however often it asks", Bolts(richer) == Bolts(has) + 50 && Tech(richer, 2) == Tech(has, 2) + 4);
	async Task<int> Steps(bool fought, bool won) => (await store.Give(id2, Guid.NewGuid(), [0, 0, 0, 0, 0], 0, "pay", fought, won)).Climbed;
	Is("matches raise a level: one for seeing it through, and two for winning", (await store.Look(id2)).Climbed == 0 && await Steps(true, false) == 1 && await Steps(true, true) == 3 && await Steps(false, true) == 3);
	for (var i = 0; i < 8; i++) await Steps(true, true);
	Is("till level 20, when they're all one", await Steps(true, true) == 20 && await Steps(true, true) == 21 && rules.QuickSteps == 19);
	once = Guid.NewGuid();
	Task<HttpResponseMessage> Won() => match.PostAsJsonAsync("/match/pay", new { request = once, account = id2, points = new[] { 0, 0, 0, 0, 0 }, bolts = 0, fought = true, won = true });
	Is("the match server says so, once", (await Won()).IsSuccessStatusCode && (await Won()).IsSuccessStatusCode && (await store.Look(id2)).Climbed == 22);
	Is("but not less than nothing, or nobody", (await Pay(id2, Guid.NewGuid(), -5)).StatusCode == HttpStatusCode.Conflict && (await Pay(999999, Guid.NewGuid(), 5)).StatusCode == HttpStatusCode.Conflict);
	Is("and it can look again", Bolts(await (await match.PostAsJsonAsync("/match/look", new { account = id2 })).Content.ReadFromJsonAsync<JsonElement>()) == Bolts(richer));
	var often = true;
	for (var i = 0; i < 30; i++) often &= (await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => match.PostAsJsonAsync("/match/look", new { account = id2 })))).All(got => got.IsSuccessStatusCode);
	Is("as often as it likes", often);
	await using (var on = NpgsqlDataSource.Create(own.ConnectionString)) {
		await using var sums = on.CreateCommand("select count(*) from accounts a where bolts <> (select sum(bolts) from ledger l where l.account = a.id) or (select sum(t) from unnest(tech) t) <> (select sum(tech) from ledger l where l.account = a.id)");
		Is("the ledger adds up to what everyone has", (long)(await sums.ExecuteScalarAsync())! == 0);
		await using var bare = on.CreateCommand($"select count(*) from sessions where encode(token, 'hex') = '{token.ToLower()}'");
		Is("the database doesn't have what signs them in", (long)(await bare.ExecuteScalarAsync())! == 0);
	}
	Console.WriteLine("Staff");
	var before_staff = (settings, here, game, match); // on a copy of its own, as there's a limit to how much one takes from the same place
	var staffPort = Free();
	settings = new Settings { Database = own.ConnectionString, Address = new Uri($"http://localhost:{staffPort}"), Pretend = true, MatchKey = settings.MatchKey }.Checked();
	(here, game) = (settings.At(""), new HttpClient { BaseAddress = settings.Address });
	match = As(settings.MatchKey);
	var staffed = App.Build(settings, steam);
	staffed.Urls.Add(here);
	await staffed.StartAsync();
	async Task<(HttpClient, HttpStatusCode)> Staffed(int who) {
		var one = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false }) { BaseAddress = settings.Address };
		one.DefaultRequestHeaders.Add("Origin", here);
		return (one, (await one.PostAsync($"/staff/pretend/{who}", null)).StatusCode);
	}
	Task<HttpResponseMessage> Do(HttpClient by, string what, params (string, string)[] with) => by.PostAsync("/staff/" + what, new FormUrlEncodedContent(with.Select(one => KeyValuePair.Create(one.Item1, one.Item2))));
	Task<HttpResponseMessage> Report(long by, long about, string reason = "cheating") => match.PostAsJsonAsync("/match/report", new { by, about, reason, tier = 2 });
	async Task<JsonElement> Orders(params long[] on) => await (await match.PostAsJsonAsync("/match/orders", new { who = on.Select(account => new { account, tier = 2 }), after = 0 })).Content.ReadFromJsonAsync<JsonElement>();
	var guest = As(await Be(3));
	var id3 = (await Mine(guest)).GetProperty("id").GetInt64();
	var owner1 = (await Mine(As(await Be(1)))).GetProperty("id").GetInt64();
	var (boss, let_in) = await Staffed(1);
	Is("the owner can get to the page", let_in == HttpStatusCode.Redirect && (await boss.GetStringAsync("/staff")).Contains("Restarting"));
	var (helper, kept_out) = await Staffed(2);
	Is("nobody else can", kept_out == HttpStatusCode.Forbidden && !(await helper.GetStringAsync("/staff")).Contains("Restarting") && (await Do(helper, "ban", ("account", $"{id3}"), ("days", "0"))).StatusCode == HttpStatusCode.Redirect);
	Is("or press its buttons from another site", await Elsewhere());
	async Task<bool> Elsewhere() {
		var press = new HttpRequestMessage(HttpMethod.Post, "/staff/ban") { Content = new FormUrlEncodedContent([new("account", $"{id3}"), new("days", "0")]) };
		var from = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false }) { BaseAddress = settings.Address };
		await from.SendAsync(new HttpRequestMessage(HttpMethod.Post, "/staff/pretend/1") { Headers = { { "Origin", here } } });
		press.Headers.Add("Origin", "https://example.com");
		return (await from.SendAsync(press)).StatusCode == HttpStatusCode.Forbidden && (await Orders(id3)).GetProperty("banned").GetArrayLength() == 0;
	}
	Is("players can't report by themselves", (await guest.PostAsJsonAsync("/match/report", new { by = id2, about = id3, reason = "cheating", tier = 1 })).StatusCode == HttpStatusCode.Unauthorized);
	await Report(id2, id3);
	await Report(id2, id3, "other");
	Is("a report's on the page, once a day", (await boss.GetStringAsync("/staff")) is var said2 && said2.Contains("1 report<") && said2.Contains("Cheating"));
	Is("but not nonsense, or about themselves", (await Report(id2, id3, "x")).StatusCode == HttpStatusCode.Conflict && (await Report(id2, id2)).StatusCode == HttpStatusCode.Conflict);
	Is("the owner can make somebody staff", (await Do(boss, "add", ("account", $"{id2}"))).StatusCode == HttpStatusCode.Redirect);
	(helper, let_in) = await Staffed(2);
	Is("and then they're in", let_in == HttpStatusCode.Redirect && (await helper.GetStringAsync("/staff")).Contains("Cheating"));
	Is("but can't add others, or touch the owner", (await Do(helper, "add", ("account", $"{id3}"))).StatusCode == HttpStatusCode.Conflict && (await Do(helper, "ban", ("account", $"{owner1}"), ("days", "1"))).StatusCode == HttpStatusCode.Conflict);
	pass = await Pass(guest);
	await Do(helper, "ban", ("account", $"{id3}"), ("days", "7"));
	var orders = await Orders(id2, id3);
	Is("a ban sends them away", orders.GetProperty("banned").EnumerateArray().Single().GetInt64() == id3 && orders.GetProperty("kicks").EnumerateArray().Single().GetProperty("account").GetInt64() == id3);
	var barred = await Enter(pass);
	Is("and they can't come back in", barred.StatusCode == HttpStatusCode.Forbidden && (await barred.Content.ReadAsStringAsync()).Contains("until"));
	Is("which deals with the reports", (await boss.GetStringAsync("/staff")).Contains("Nothing to look at"));
	await Do(boss, "unban", ("account", $"{id3}"));
	Is("till they're let back", (await Enter(await Pass(guest))).IsSuccessStatusCode);
	Is("nothing's restarting", (await Orders()).GetProperty("restart").GetInt64() == 0);
	await Do(helper, "restart", ("minutes", "15"));
	Is("then it is, and it can be called off", Math.Abs((await Orders()).GetProperty("restart").GetInt64() - DateTimeOffset.UtcNow.ToUnixTimeSeconds() - 900) < 10 && await Off());
	async Task<bool> Off() { await Do(boss, "restart", ("minutes", "0")); return (await Orders()).GetProperty("restart").GetInt64() == 0; }
	await Do(boss, "remove", ("account", $"{id2}"));
	Is("somebody who isn't staff any more is out at once", !(await helper.GetStringAsync("/staff")).Contains("Restarting"));
	await staffed.DisposeAsync();
	(settings, here, game, match) = before_staff;

	Console.WriteLine("Friends");
	var pals = (settings, here, game, match); // on a copy of its own too
	var friendsPort = Free();
	settings = new Settings { Database = own.ConnectionString, Address = new Uri($"http://localhost:{friendsPort}"), Pretend = true, MatchKey = settings.MatchKey, SteamKey = PretendSteam.KEY }.Checked();
	(here, game) = (settings.At(""), new HttpClient { BaseAddress = settings.Address });
	match = As(settings.MatchKey);
	var befriending = App.Build(settings, steam);
	befriending.Urls.Add(here);
	await befriending.StartAsync();
	var (ann, bob, cat) = (As(await Be(11)), As(await Be(12)), As(await Be(13)));
	async Task<JsonElement> Friends(HttpClient whose, long seen = 0) => await whose.GetFromJsonAsync<JsonElement>($"/me/friends?seen={seen}");
	Task<HttpResponseMessage> Say(HttpClient whose, string what, object with) => whose.PostAsJsonAsync("/me/friends/" + what, with);
	int Size(JsonElement all, string which) => all.GetProperty(which).GetArrayLength();
	var (annId, bobId, catId) = ((await Mine(ann)).GetProperty("id").GetInt64(), (await Mine(bob)).GetProperty("id").GetInt64(), (await Mine(cat)).GetProperty("id").GetInt64());
	var anns = await Friends(ann);
	var bobs = await Friends(bob);
	var bobsCode = bobs.GetProperty("code").GetString()!;
	Is("everyone has a code of their own, and it stays", bobsCode.Length == 8 && bobsCode != anns.GetProperty("code").GetString() && (await Friends(bob)).GetProperty("code").GetString() == bobsCode);
	Is("a wrong code finds nobody, and nor does your own", (await Say(ann, "add", new { code = "AAAA" })).StatusCode == HttpStatusCode.Conflict && (await Say(bob, "add", new { code = bobsCode })).StatusCode == HttpStatusCode.Conflict);
	Is("strangers can't be asked by number", (await Say(ann, "add", new { id = bobId })).StatusCode == HttpStatusCode.Conflict);
	var hearing = Friends(bob, bobs.GetProperty("version").GetInt64());
	await Task.Delay(300);
	Is("a game that's waiting isn't answered till there's news", !hearing.IsCompleted);
	await Say(ann, "add", new { code = bobsCode[..4].ToLower() + "-" + bobsCode[4..] });
	Is("being asked is, and it's heard at once", await Task.WhenAny(hearing, Task.Delay(3000)) == hearing && (await hearing).GetProperty("asking")[0].GetProperty("id").GetInt64() == annId);
	Is("they aren't friends until it's a yes", Size(await Friends(ann), "friends") == 0 && Size(await Friends(ann), "asked") == 1);
	await Say(ann, "add", new { code = bobsCode });
	Is("asking twice asks once, and isn't a yes", Size(await Friends(bob), "asking") == 1 && Size(await Friends(ann), "friends") == 0);
	await Say(bob, "add", new { id = annId });
	Is("then they both are", Size(await Friends(ann), "friends") == 1 && Size(await Friends(bob), "friends") == 1 && Size(await Friends(bob), "asking") == 0);
	async Task<bool> Sees(string doing, int tier) {
		for (var i = 0; i < 30; i++) {
			var one = (await Friends(ann)).GetProperty("friends")[0];
			if (one.GetProperty("doing").GetString() == doing && one.GetProperty("tier").GetInt32() == tier) return true;
			await Task.Delay(200);
		}
		return false;
	}
	Is("a friend can be seen in their garage", await Sees("garage", 0));
	await match.PostAsJsonAsync("/match/orders", new { who = new[] { new { account = bobId, tier = 3 } }, after = 0 });
	Is("and in a match", await Sees("match", 3));
	Is("nothing says what they sign in with", !(await ann.GetStringAsync("/me/friends")).Contains("subject") && !(await ann.GetStringAsync("/me/friends")).Contains("pretend"));
	await Say(cat, "add", new { code = bobsCode });
	await Say(bob, "block", new { id = catId });
	Is("blocking hides them from one, and the other can't tell", Size(await Friends(bob), "asking") == 0 && Size(await Friends(bob), "blocked") == 1 && Size(await Friends(cat), "asked") == 1);
	await Say(cat, "add", new { code = bobsCode });
	Is("however often they ask", Size(await Friends(bob), "asking") == 0);
	await Say(bob, "block", new { id = annId });
	Is("blocking a friend ends it", Size(await Friends(ann), "friends") == 0 && Size(await Friends(bob), "friends") == 0);
	await Say(bob, "unblock", new { id = annId });
	Is("and it can be undone", Size(await Friends(bob), "blocked") == 1 && (await Say(ann, "add", new { code = bobsCode })).IsSuccessStatusCode && Size(await Friends(bob), "asking") == 1);
	await Say(bob, "remove", new { id = annId });
	Is("no is no", Size(await Friends(bob), "asking") == 0 && Size(await Friends(ann), "asked") == 0);
	await match.PostAsJsonAsync("/match/battle", new { request = Guid.NewGuid(), ended = DateTimeOffset.UtcNow.ToUnixTimeSeconds(), tier = 1, mode = "deathmatch", seconds = 60, finished = true, score = new[] { 1, 0 },
		who = new[] { annId, catId }.Select((account, team) => new { account, named = "", team, tier = 1, seconds = 60, kills = 0, deaths = 0, damage = 1, healed = 0, worth = 0.1, stayed = true, died_at = Array.Empty<int>(), killed_at = Array.Empty<int>() }) });
	Is("people they've played with can be asked without a code", Size(await Friends(ann), "lately") == 1 && (await Say(ann, "add", new { id = catId })).IsSuccessStatusCode && Size(await Friends(cat), "asking") == 1);

	Console.WriteLine("Steam friends");
	var (dan, eve, fay) = (As(await Be(14)), As(await Be(15)), As(await Be(16)));
	var (danId, eveId, fayId) = ((await Mine(dan)).GetProperty("id").GetInt64(), (await Mine(eve)).GetProperty("id").GetInt64(), (await Mine(fay)).GetProperty("id").GetInt64());
	await using (var link = NpgsqlDataSource.Create(own.ConnectionString))
		foreach (var (whose, onSteam) in new[] { (danId, "76561197777700001"), (eveId, "76561197777700002"), (fayId, "76561197777700003") })
			await using (var say = link.CreateCommand($"insert into identities (provider, subject, account) values ('steam', '{onSteam}', {whose})")) await say.ExecuteNonQueryAsync();
	steam.Pals["76561197777700001"] = ["76561197777700002", "76561197777700009"];
	steam.Pals["76561197777700002"] = null;
	async Task<JsonElement> Known(HttpClient whose) => await whose.GetFromJsonAsync<JsonElement>("/me/friends/steam");
	var dans = await Known(dan);
	Is("those who play are found, and nobody else", dans.GetProperty("state").GetString() == "ok" && dans.GetProperty("people").EnumerateArray().Single().GetProperty("id").GetInt64() == eveId);
	Is("without saying their Steam IDs", !dans.ToString().Contains("7656119"));
	Is("a private list says so", (await Known(eve)).GetProperty("state").GetString() == "private");
	Is("they can be asked without a code", (await Say(dan, "add", new { id = eveId })).IsSuccessStatusCode && Size(await Friends(eve), "asking") == 1);
	Is("but nobody who isn't one", (await Say(dan, "add", new { id = fayId })).StatusCode == HttpStatusCode.Conflict);
	var times = steam.Listed;
	await Known(dan);
	Is("Steam isn't asked every time", steam.Listed == times);
	await Say(dan, "block", new { id = eveId });
	Is("not those they've blocked", Size(await Known(dan), "people") == 0);
	steam.Down = true;
	Is("if Steam's down it says so, and codes still work", (await Known(fay)).GetProperty("state").GetString() == "down" && (await Say(fay, "add", new { code = bobsCode })).IsSuccessStatusCode);
	steam.Down = false;
	await Say(fay, "remove", new { id = bobId });
	Is("nobody can ask without signing in", (await game.GetAsync("/me/friends/steam")).StatusCode == HttpStatusCode.Unauthorized);
	var started = true;
	try { new Settings { Database = "", Address = settings.Address, SteamKey = "hello" }.Checked(); }
	catch (Trouble) { started = false; }
	Is("a key that can't be one stops it starting", !started);

	Console.WriteLine("Platoons");
	Task<HttpResponseMessage> March(HttpClient whose, string what, object? with = null) => whose.PostAsJsonAsync("/me/platoon/" + what, with ?? new { });
	async Task<bool> Fails(Task<HttpResponseMessage> what) => (await what).StatusCode == HttpStatusCode.Conflict;
	async Task<JsonElement> Platoon(HttpClient whose) => (await Friends(whose)).GetProperty("platoon");
	Is("only friends can be asked", await Fails(March(ann, "invite", new { id = bobId })));
	await Say(ann, "add", new { code = bobsCode });
	await Say(bob, "add", new { id = annId });
	await Say(cat, "add", new { id = annId });
	await Sees("match", 3);
	Is("a friend can", (await March(ann, "invite", new { id = bobId })).IsSuccessStatusCode && Size(await Friends(bob), "invited") == 1);
	var platoon = (await Friends(bob)).GetProperty("invited")[0].GetProperty("platoon").GetString();
	Is("it can't start by itself", await Fails(March(ann, "go")));
	Is("nobody else can join it", await Fails(March(cat, "answer", new { platoon, yes = true })));
	await March(bob, "answer", new { platoon, yes = true });
	Is("then they're both in it", (await Platoon(ann)).GetProperty("members").GetArrayLength() == 2 && (await Platoon(bob)).GetProperty("leader").GetInt64() == annId);
	await March(ann, "ready", new { tier = 3, ready = false });
	await March(bob, "ready", new { tier = 1, ready = false });
	Is("it waits for everyone", await Fails(March(ann, "go")));
	await March(bob, "ready", new { tier = 1, ready = true });
	Is("and for robots of about the same tier", await Fails(March(ann, "go")));
	await March(bob, "ready", new { tier = 2, ready = true });
	Is("only its leader starts it", await Fails(March(bob, "go")));
	async Task<JsonElement> Arrives(HttpClient whose) => (await (await Enter(await Pass(whose))).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("platoon");
	Is("nobody's sent till it's started", (await Arrives(bob)).ValueKind == JsonValueKind.Null);
	Is("then everyone's told", (await March(ann, "go")).IsSuccessStatusCode && (await Platoon(bob)).GetProperty("went").GetInt32() == 1);
	var (anns_, bobs_) = (await Arrives(ann), await Arrives(bob));
	Is("and the match server knows they belong together", anns_.GetProperty("id").GetString() == bobs_.GetProperty("id").GetString() && bobs_.GetProperty("members").GetArrayLength() == 2);
	Is("only the once", (await Arrives(bob)).ValueKind == JsonValueKind.Null && await Fails(March(ann, "go")));
	await Friends(cat); // people are only on for a while after they've asked
	for (var i = 0; i < 40 && await Fails(March(ann, "invite", new { id = catId })); i++) await Task.Delay(250);
	platoon = (await Friends(cat)).GetProperty("invited")[0].GetProperty("platoon").GetString();
	await March(cat, "answer", new { platoon, yes = true });
	await March(ann, "leave");
	Is("when the leader goes, whoever's been there longest leads", (await Platoon(cat)).GetProperty("leader").GetInt64() == bobId && (await Platoon(ann)).ValueKind == JsonValueKind.Null);
	Is("who can send others away", await Fails(March(cat, "dismiss", new { id = bobId })) && (await March(bob, "dismiss", new { id = catId })).IsSuccessStatusCode && (await Platoon(cat)).ValueKind == JsonValueKind.Null);
	Is("and nobody's left in one alone", (await Platoon(bob)).ValueKind == JsonValueKind.Null);
	Console.WriteLine("Chat");
	Task<HttpResponseMessage> Tell(HttpClient whose, string kind, string said, long to = 0) => whose.PostAsJsonAsync("/me/chat", new { kind, said, to });
	async Task<JsonElement> Hears(HttpClient whose, long after = 0) => await whose.GetFromJsonAsync<JsonElement>($"/me/chat?after={after}");
	string[] Said(JsonElement heard) => [.. heard.GetProperty("lines").EnumerateArray().Select(one => one.GetProperty("said").GetString()!)];
	long Last(JsonElement heard) => heard.GetProperty("last").GetInt64();
	await Say(bob, "unblock", new { id = catId });
	var (anns0, cats0) = (Last(await Hears(ann)), Last(await Hears(cat)));
	var listening = Hears(ann, anns0);
	await Task.Delay(100);
	Is("nobody hears anything till it's said", !listening.IsCompleted);
	await Tell(bob, "lobby", "  <b>hello</b>\n\u202Eall  ");
	Is("the lobby hears it at once, as plain letters", Said(await listening.WaitAsync(TimeSpan.FromSeconds(3))).SequenceEqual(["<b>hello</b> all"]));
	Is("and whoever comes in later sees it too", Said(await Hears(cat)).Length == 1);
	Is("not nothing, or too much, or twice", await Fails(Tell(bob, "lobby", " \u200B ")) && await Fails(Tell(bob, "lobby", new string('a', 201))) && await Fails(Tell(bob, "lobby", "<b>hello</b> all")) && await Fails(Tell(bob, "nowhere", "a")));
	await Say(cat, "block", new { id = bobId });
	Is("not from somebody they've blocked", Said(await Hears(cat)).Length == 0);
	await Say(cat, "unblock", new { id = bobId });
	Is("messages are only for friends", await Fails(Tell(bob, "dm", "psst", catId)) && await Fails(Tell(bob, "platoon", "anyone?")));
	Is("a friend can be sent one", (await Tell(bob, "dm", "psst", annId)).IsSuccessStatusCode && Said(await Hears(ann, anns0)).Contains("psst"));
	Is("and nobody else hears it", !Said(await Hears(cat, cats0)).Contains("psst") && (await cat.GetFromJsonAsync<JsonElement>($"/me/chat/with/{bobId}")).GetProperty("lines").GetArrayLength() == 0);
	async Task<long> Unread() => (await Friends(ann)).GetProperty("friends").EnumerateArray().First(one => one.GetProperty("id").GetInt64() == bobId).GetProperty("unread").GetInt64();
	Is("it's kept, and counted till it's read", await Unread() == 1 && Said(await ann.GetFromJsonAsync<JsonElement>($"/me/chat/with/{bobId}")).SequenceEqual(["psst"]) && (await ann.PostAsJsonAsync("/me/chat/read", new { id = bobId })).IsSuccessStatusCode && await Unread() == 0);
	Is("a platoon hears its own, and nobody else does", await Marches());
	async Task<bool> Marches() {
		await Friends(bob);
		for (var i = 0; i < 40 && !(await March(ann, "invite", new { id = bobId })).IsSuccessStatusCode; i++) await Task.Delay(250);
		await March(bob, "answer", new { platoon = (await Friends(bob)).GetProperty("invited")[0].GetProperty("platoon").GetString(), yes = true });
		var said = (await Tell(ann, "platoon", "this way")).IsSuccessStatusCode;
		return said && Said(await Hears(bob)).Contains("this way") && !Said(await Hears(cat)).Contains("this way");
	}
	var many = 0;
	for (var i = 0; i < 7; i++) many += (await Tell(cat, "lobby", $"spam {i}")).IsSuccessStatusCode ? 1 : 0;
	Is("nobody can say too much at once", many == 5);
	Task<HttpResponseMessage> Complain(HttpClient whose, long id, string reason) => whose.PostAsJsonAsync("/me/report", new { id, reason });
	Is("somebody can be reported for what they say", (await Complain(ann, bobId, "chat")).IsSuccessStatusCode && (await Complain(cat, bobId, "chat")).IsSuccessStatusCode && await Fails(Complain(ann, annId, "chat")));
	var (chief, _) = await Staffed(1);
	var page_ = await chief.GetStringAsync("/staff");
	Is("and staff see it, with nothing in it run", page_.Contains("Offensive chat") && page_.Contains("Lobby: &lt;b&gt;hello&lt;/b&gt; all") && page_.Contains("Message: psst") && !page_.Contains("<b>hello"));
	Is("but not what whoever reported them couldn't hear", page_.Split("Message: psst").Length == 2 && !page_.Contains("this way"));
	await Do(chief, "ban", ("account", $"{bobId}"), ("days", "1"), ("only", "chat"));
	var hushed = await Tell(bob, "lobby", "still here");
	Is("they can be banned from only chat", hushed.StatusCode == HttpStatusCode.Conflict && (await hushed.Content.ReadAsStringAsync()).Contains("banned from chat") && (await Enter(await Pass(bob))).IsSuccessStatusCode);
	Is("the match server hears of it when they come, and while they're there", (await (await Enter(await Pass(bob))).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("hushed").GetBoolean()
		&& (await (await match.PostAsJsonAsync("/match/orders", new { who = new[] { new { account = bobId, tier = 1 }, new { account = annId, tier = 1 } }, after = 0 })).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("hushed").EnumerateArray().Single().GetInt64() == bobId);
	await Do(chief, "unban", ("account", $"{bobId}"), ("only", "chat"));
	await Say(cat, "block", new { id = bobId });
	var cats_ = await (await Enter(await Pass(cat))).Content.ReadFromJsonAsync<JsonElement>();
	Is("and of whoever somebody's blocked", !cats_.GetProperty("hushed").GetBoolean() && cats_.GetProperty("blocked").EnumerateArray().Single().GetInt64() == bobId);
	await Say(cat, "unblock", new { id = bobId });
	await match.PostAsJsonAsync("/match/report", new { by = annId, about = catId, reason = "chat", tier = 2, said = new[] { new { at = DateTimeOffset.UtcNow.ToUnixTimeSeconds(), said = "Team: <i>rude</i>" } } });
	Is("what's said in a match comes with the report", (await chief.GetStringAsync("/staff")).Contains("Team: &lt;i&gt;rude&lt;/i&gt;"));
	Is("and let back", (await Tell(bob, "lobby", "sorry")).IsSuccessStatusCode);
	await Do(chief, "ban", ("account", $"{bobId}"), ("days", "1"));
	Is("somebody who can't play can't talk either", await Fails(Tell(bob, "lobby", "me again")));
	await Do(chief, "unban", ("account", $"{bobId}"));
	Is("nobody can without signing in", (await game.GetAsync("/me/chat")).StatusCode == HttpStatusCode.Unauthorized && (await game.GetAsync("/me/friends")).StatusCode == HttpStatusCode.Unauthorized);
	var stopping = System.Diagnostics.Stopwatch.StartNew();
	var held = ann.GetAsync($"/me/friends?seen={(await Friends(ann)).GetProperty("version").GetInt64()}");
	var held2 = ann.GetAsync($"/me/chat?after={Last(await Hears(ann))}");
	await Task.Delay(200);
	await befriending.StopAsync();
	Is("games that are waiting don't hold it up when it stops", stopping.Elapsed < TimeSpan.FromSeconds(5));
	try { await held; await held2; } catch (HttpRequestException) { }
	await befriending.DisposeAsync();
	await using (var on = NpgsqlDataSource.Create(own.ConnectionString)) // or it's in the way of what's checked below
		await using (var clear = on.CreateCommand("delete from battles")) await clear.ExecuteNonQueryAsync();
	(settings, here, game, match) = pals;

	Console.WriteLine("Their robots");
	int[][] parts = [[3, 0, 0], [0, 0, 1, 0, 0, 0], [1, 0, 0, 1, 0, 0]];
	async Task<(HttpStatusCode, long)> Put(HttpClient whose, string key, object what, long seen, string name = "Robot 1") {
		var got = await whose.PutAsJsonAsync("/me/robots/" + key, new { name, parts = what, @base = seen });
		return (got.StatusCode, got.IsSuccessStatusCode ? (await got.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("revision").GetInt64() : 0);
	}
	async Task<JsonElement> Garage(HttpClient whose) => await whose.GetFromJsonAsync<JsonElement>("/me/robots");
	Is("a new garage is empty", (await Garage(me)).GetProperty("revision").GetInt64() == 0);
	var (_, one) = await Put(me, "robot-aa", parts, 0);
	var back = await me.GetFromJsonAsync<JsonElement>("/me/robots/robot-aa");
	Is("a robot comes back as it was", one == 1 && back.GetProperty("parts").GetRawText().Replace(" ", "") == JsonSerializer.Serialize(parts) && back.GetProperty("name").GetString() == "Robot 1");
	var (_, two) = await Put(me, "robot-aa", parts, one, "Renamed");
	Is("it can be changed by whoever's up to date", two > one);
	Is("and not by whoever isn't", (await Put(me, "robot-aa", parts, one)).Item1 == HttpStatusCode.PreconditionFailed && (await Put(me, "robot-aa", parts, 0)).Item1 == HttpStatusCode.PreconditionFailed);
	Is("nobody else can see it", (await other.GetAsync("/me/robots/robot-aa")).StatusCode == HttpStatusCode.NotFound && (await Garage(other)).GetProperty("all").GetArrayLength() == 0);
	Is("or delete it", (await other.DeleteAsync($"/me/robots/robot-aa?seen={two}")).IsSuccessStatusCode && (await Garage(me)).GetProperty("all").GetArrayLength() == 1);
	Is("deleting needs them to be up to date too", (await me.DeleteAsync($"/me/robots/robot-aa?seen={one}")).StatusCode == HttpStatusCode.PreconditionFailed);
	Is("then it goes", (await me.DeleteAsync($"/me/robots/robot-aa?seen={two}")).StatusCode == HttpStatusCode.NoContent && (await me.GetAsync("/me/robots/robot-aa")).StatusCode == HttpStatusCode.NotFound);
	object[] bad = ["no", Array.Empty<int[]>(), new object[] { new object[] { 1, "2", 3 } }, new object[] { new[] { 1, 2 } }, new object[] { new[] { 1, 2, 99999 } }, Enumerable.Repeat(new[] { 0, 0, 1, 0, 0, 0 }, 1602).ToArray()];
	Is("only robots can be put there", (await Task.WhenAll(bad.Select(what => Put(me, "robot-bb", what, 0)))).All(got => got.Item1 == HttpStatusCode.Conflict));
	Is("with proper keys and names", (await Put(me, "robot-A.B", parts, 0)).Item1 == HttpStatusCode.Conflict && (await Put(me, "robot-bb", parts, 0, "")).Item1 == HttpStatusCode.Conflict);
	Is("the biggest there can be fits", (await Put(me, "robot-big", Enumerable.Repeat(new[] { -12, -12, 24, 418, 13, 23 }, 1601).ToArray(), 0)).Item1 == HttpStatusCode.OK);
	var filled = await Task.WhenAll(Enumerable.Range(0, 45).Select(i => Put(me, $"robot-{i}", parts, 0)));
	Is("there's room for 40", filled.Count(got => got.Item1 == HttpStatusCode.OK) == 39 && (await Garage(me)).GetProperty("all").GetArrayLength() == 40);
	await me.PutAsJsonAsync("/me/order", new { order = new[] { "robot-5", "robot-big" } });
	Is("their order's kept", (await Garage(me)).GetProperty("order").EnumerateArray().Select(key => key.GetString()).SequenceEqual(["robot-5", "robot-big"]));

	int[] Block(int kind) => [1, 0, 0, kind, 0, 0];
	await Put(other, "robot-blocks", new[] { new[] { 3 } }.Concat(Enumerable.Repeat(Block(101), 1200)).Append(Block(1)).ToArray(), 0);
	await Put(other, "robot-few", new[] { new[] { 3 } }.Concat(Enumerable.Repeat(Block(101), 7)).Append(Block(406)).ToArray(), 0);
	await using (var on = NpgsqlDataSource.Create(own.ConnectionString)) // as if they'd been built while blocks were free
		await using (var before = on.CreateCommand("delete from updates where name = 'sql/005_blocks.sql'")) await before.ExecuteNonQueryAsync();
	await store.Update();
	var blocks = await Mine(other);
	Is("they were given the blocks their robots are made of", Many(blocks, 101) == 1200 && Many(blocks, 406) == 1);
	Is("and kept what they had", rules.Kinds[1].Start > 1 && Many(blocks, 1) == rules.Kinds[1].Start && Many(blocks, HOVER) == Many(has, HOVER));

	await me.PostAsync("/me/signout", null);
	Is("signing out works", (await me.GetAsync("/me")).StatusCode == HttpStatusCode.Unauthorized);

	Console.WriteLine("How it's set up");
	bool Wrong(string address, bool pretend) {
		try { new Settings { Database = "", Address = new Uri(address), Pretend = pretend }.Checked(); return false; } catch (Trouble) { return true; }
	}
	Is("no test players on a live server", Wrong("https://accounts.example.com", true) && !Wrong("https://accounts.example.com", false));
	var live = App.Build(new Settings { Database = own.ConnectionString, Address = new Uri("https://accounts.example.com") }.Checked(), steam);
	var livePort = Free();
	live.Urls.Add($"http://localhost:{livePort}");
	await live.StartAsync();
	var there = As(await Be(4));
	there = new HttpClient { BaseAddress = new Uri($"http://localhost:{livePort}"), DefaultRequestHeaders = { Authorization = there.DefaultRequestHeaders.Authorization } };
	Is("nor anything for the asking", (await there.GetAsync("/me")).IsSuccessStatusCode && (await there.PostAsJsonAsync("/me/give", new { request = Guid.NewGuid(), points = new[] { 1, 1, 1, 1, 1 }, bolts = 1 })).StatusCode == HttpStatusCode.NotFound
		&& (await Reset(there, old)).StatusCode == HttpStatusCode.NotFound
		&& (await there.PostAsJsonAsync("/match/enter", new { pass = "" })).StatusCode == HttpStatusCode.NotFound);
	Is("nor everyone's matches", (await there.GetAsync("/battles")).StatusCode == HttpStatusCode.NotFound);
	Is("nor a staff page, with nobody to own it", (await there.GetAsync("/staff")).StatusCode == HttpStatusCode.NotFound);
	await live.DisposeAsync();
	var kept = App.Build(new Settings { Database = own.ConnectionString, Address = new Uri("https://accounts.example.com"), MatchKey = settings.MatchKey, PageKey = "a-long-enough-one", Owner = WHO }.Checked(), steam);
	var keptPort = Free();
	kept.Urls.Add($"http://localhost:{keptPort}");
	await kept.StartAsync();
	async Task<HttpStatusCode> Look(string? said) {
		var ask = new HttpRequestMessage(HttpMethod.Get, $"http://localhost:{keptPort}/battles");
		if (said != null) ask.Headers.Authorization = new AuthenticationHeaderValue("Basic", said);
		return (await new HttpClient().SendAsync(ask)).StatusCode;
	}
	string Basic(string said) => Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(said));
	Is("unless there's a password for them", await Look(Basic("me:a-long-enough-one")) == HttpStatusCode.OK && await Look(null) == HttpStatusCode.Unauthorized
		&& await Look(Basic("me:wrong")) == HttpStatusCode.Unauthorized && await Look("***") == HttpStatusCode.Unauthorized);
	var looking = new HttpClient { BaseAddress = new Uri($"http://localhost:{keptPort}"), DefaultRequestHeaders = { Authorization = new("Basic", Basic("me:a-long-enough-one")) } };
	var telling = new HttpClient { BaseAddress = looking.BaseAddress, DefaultRequestHeaders = { Authorization = new("Bearer", settings.MatchKey) } };
	var outside = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false }) { BaseAddress = looking.BaseAddress };
	Is("there, staff sign in with Steam, and nobody can pretend", (await outside.GetStringAsync("/staff")).Contains("Sign in with Steam") && (await outside.PostAsync("/staff/pretend/1", null)).StatusCode == HttpStatusCode.NotFound);
	var off = await Press(outside, "/staff/signin", "https://accounts.example.com");
	var home = HttpUtility.ParseQueryString(off.Headers.Location!.Query)["openid.return_to"]!;
	var way = off.Headers.GetValues("Set-Cookie").Single().Split(';')[0]; // it's only for https, so it has to be carried by hand
	async Task<HttpResponseMessage> Return(string who, string? carry) {
		var said = Answer("", who);
		said["openid.return_to"] = home;
		var ask = new HttpRequestMessage(HttpMethod.Get, new Uri(home).PathAndQuery + "&" + string.Join("&", said.Select(one => one.Key + "=" + Uri.EscapeDataString(one.Value))));
		if (carry != null) ask.Headers.Add("Cookie", carry);
		return await new HttpClient(new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false }) { BaseAddress = looking.BaseAddress }.SendAsync(ask);
	}
	Is("only in the browser that set out", (await Return(WHO, null)).StatusCode == HttpStatusCode.Gone);
	Is("and only if they're staff", (await Return("76561190000000002", way)).StatusCode == HttpStatusCode.Forbidden && (await Return(WHO, way)).StatusCode == HttpStatusCode.Redirect);
	var number = Guid.NewGuid();
	var ride = new byte[7 * 1600]; // the biggest there can be
	new Random(13).NextBytes(ride);
	object Fighter(long account, string named, int team, int kills, bool stayed, int[] died) => new { account, named, team, tier = 1, seconds = 300, kills, deaths = died.Length, damage = 4321, healed = 0, worth = 2.5, stayed, died_at = died, killed_at = new[] { 80 }, robot = account == 0 ? null : ride, bolts = 321, points = 6 };
	Task<HttpResponseMessage> Fought(Guid request, HttpClient? by = null, int[]? score = null) => (by ?? telling).PostAsJsonAsync("/match/battle", new { request, ended = DateTimeOffset.UtcNow.ToUnixTimeSeconds(), tier = 1, mode = "deathmatch", seconds = 300, finished = true,
		score = score ?? [15, 9], who = new[] { Fighter(id2, "ignored", 0, 7, true, [90, 70]), Fighter(999_999, "gone", 1, 1, false, []), Fighter(0, "Bot <1>", 1, 3, true, [20]) } });
	Is("only the match server can tell of one", (await Fought(number, looking)).StatusCode == HttpStatusCode.Unauthorized);
	Is("it's kept, once", (await Fought(number)).StatusCode == HttpStatusCode.NoContent && (await Fought(number)).StatusCode == HttpStatusCode.NoContent);
	Is("nonsense isn't", (await Fought(Guid.NewGuid(), null, [1])).StatusCode == HttpStatusCode.Conflict);
	var shown = await looking.GetStringAsync("/battles");
	Is("the page shows it", shown.Contains("15 to 9") && shown.Contains("Bot &lt;1&gt;") && !shown.Contains("Bot <1>") && shown.Contains("1 of 1") && shown.Contains("80%") && shown.Contains("Someone who has left"));
	Is("and one player's", (await looking.GetStringAsync($"/battles?player={id2}")).Contains("15 to 9") && !(await looking.GetStringAsync("/battles?player=999999")).Contains("15 to 9"));
	var anyone = new HttpClient { BaseAddress = looking.BaseAddress };
	var battles = await anyone.GetAsync("/public/battles");
	var latest = await battles.Content.ReadFromJsonAsync<JsonElement>();
	Is("any website can read them", battles.Headers.TryGetValues("Access-Control-Allow-Origin", out var sites) && sites.Single() == "*" && latest.GetArrayLength() == 1);
	var newest = latest[0];
	var fighters = newest.GetProperty("fighters").EnumerateArray().ToArray();
	Is("with who was in them", newest.GetProperty("score")[0].GetInt32() == 15 && fighters.Length == 3 && fighters[0].GetProperty("pilot").GetInt64() == id2 && fighters[0].GetProperty("name").GetString() != "ignored"
		&& Math.Abs(fighters[0].GetProperty("left").GetDouble() - 0.8) < 0.001 && fighters.Any(one => one.GetProperty("name").GetString() == "Someone who has left" && one.GetProperty("pilot").ValueKind == JsonValueKind.Null)
		&& fighters.Single(one => one.GetProperty("bot").GetBoolean()).GetProperty("pilot").ValueKind == JsonValueKind.Null);
	Is("and nothing else about them", fighters[0].EnumerateObject().Select(one => one.Name).Order().SequenceEqual(new[] { "bot", "cores", "damage", "deaths", "healing", "kills", "left", "name", "pilot", "points", "stayed", "team" }));
	var numbered = newest.GetProperty("id").GetInt64();
	async Task<int> Found(string asked) => (await anyone.GetFromJsonAsync<JsonElement>("/public/battles?" + asked)).GetArrayLength();
	Is("by tier, by player and by age", await Found("tier=1") == 1 && await Found("tier=2") == 0 && await Found($"pilot={id2}") == 1 && await Found("pilot=999999") == 0 && await Found($"before={numbered}") == 0);
	Is("or one by its number", (await anyone.GetAsync($"/public/battles/{numbered}")).IsSuccessStatusCode && (await anyone.GetAsync("/public/battles/999999")).StatusCode == HttpStatusCode.NotFound);
	var pilot = await anyone.GetFromJsonAsync<JsonElement>($"/public/pilots/{id2}");
	Is("and how somebody's done", pilot.GetProperty("wins").GetInt64() == 1 && pilot.GetProperty("matches").GetInt64() == 1 && pilot.GetProperty("kills").GetInt64() == 7 && pilot.GetProperty("deaths").GetInt64() == 2
		&& pilot.GetProperty("damage").GetInt64() == 4321 && (await anyone.GetFromJsonAsync<JsonElement>("/public/pilots")).GetArrayLength() == 1 && (await anyone.GetAsync("/public/pilots/999999")).StatusCode == HttpStatusCode.NotFound);
	Is("and what they were paid, but not bots", fighters[0].GetProperty("cores").GetInt64() == 321 && fighters[0].GetProperty("points").GetInt32() == 6 && pilot.GetProperty("cores").GetInt64() == 321 && pilot.GetProperty("points")[0].GetInt64() == 6
		&& fighters.Single(one => one.GetProperty("bot").GetBoolean()).GetProperty("cores").ValueKind == JsonValueKind.Null);
	var overview = await looking.GetStringAsync($"/battles?player={id2}");
	Is("their own page says so too, with their tech tree", overview.Contains("+321 cores, +6 T1 TP") && overview.Contains("Tech tree") && overview.Contains("Unlocked") && (await looking.GetStringAsync("/battles?player=999999")).Contains("no such player"));
	var tree = (await anyone.GetFromJsonAsync<JsonElement>($"/public/pilots/{id2}/tree")).EnumerateArray().ToDictionary(one => one.GetProperty("kind").GetInt32(), one => one.GetProperty("state").GetString());
	Is("and any website can read the tree", tree[1] == "known" && tree.Values.Contains("next") && tree.Values.Contains("shut") && !tree.ContainsKey(0) && (await anyone.GetAsync("/public/pilots/999999/tree")).StatusCode == HttpStatusCode.NotFound);
	var rides = await anyone.GetFromJsonAsync<JsonElement>($"/public/pilots/{id2}/robots");
	Is("and what in", rides.GetArrayLength() == 1 && rides[0].GetProperty("parts").GetBytesFromBase64().SequenceEqual(ride) && rides[0].GetProperty("matches").GetInt64() == 1);
	Is("a full match of the biggest robots fits", (await telling.PostAsJsonAsync("/match/battle", new { request = Guid.NewGuid(), ended = 1, tier = 5, mode = "deathmatch", seconds = 1, finished = false, score = new[] { 0, 0 },
		who = Enumerable.Range(0, 24).Select(_ => Fighter(id2, "", 0, 0, true, [])) })).StatusCode == HttpStatusCode.NoContent);

	Console.WriteLine("Challenges");
	var (days, kills) = (kept.Services.GetRequiredService<Challenges>(), kept.Services.GetRequiredService<Battles>());
	await using var under = NpgsqlDataSource.Create(own.ConnectionString);
	async Task Set(string key0, string key1, string key2, int tier2 = 0) {
		await using var set = under.CreateCommand("update challenges set key = (array[$2, $3, $4])[slot + 1], tier = case slot when 2 then $5 else 0 end, done = 0, paid = false, was = null where account = $1");
		foreach (var one in new object[] { id2, key0, key1, key2, tier2 }) set.Parameters.Add(new NpgsqlParameter { Value = one });
		await set.ExecuteNonQueryAsync();
	}
	Battle Match(Fighter who, bool finished = true, int[]? score = null) => new(Guid.NewGuid(), DateTimeOffset.UtcNow.ToUnixTimeSeconds(), 1, "deathmatch", 300, finished, score ?? [15, 9], [who]);
	var fought = new Fighter(id2, "", 0, 2, 300, 5, 1, 1000, 500, 2.5f, true, [], [], [0, 0, 0, (byte)RulesPart("Wheel"), 0, 0, 0], 0, 0, 1.25f, new() { [RulesPart("Plasma")] = 3 });
	int RulesPart(string named) => rules.Kinds.First(one => one.Value.Name.StartsWith(named) && one.Value.Tier == 1).Key;
	var today = await days.Look(id2);
	Is("there are three a day, one of each kind", today.All.Select(one => one.Slot).SequenceEqual([0, 1, 2]) && today.All.All(one => rules.Challenges[one.Key].Set == one.Slot) && today is { Swap: true, Left: > 0 and <= 86400 });
	Is("and they stay the same", (await days.Look(id2)).All.Select(one => one.Key).SequenceEqual(today.All.Select(one => one.Key)));
	Is("only for whoever's signed in", (await anyone.GetAsync("/me/challenges")).StatusCode == HttpStatusCode.Unauthorized);
	await Set("win_1", "kills_8", "plasma");
	var had = await store.Look(id2);
	await kills.Keep(Match(fought, false));
	await kills.Keep(Match(fought with { Stayed = false }));
	Is("a match that wasn't seen through counts for nothing", (await days.Look(id2)).All.All(one => one.Done == 0));
	var counted = Match(fought);
	await kills.Keep(counted);
	await kills.Keep(counted);
	today = await days.Look(id2);
	var got = await store.Look(id2);
	Is("one that was counts, once", today.All.Select(one => one.Done).SequenceEqual([1, 5, 3]) && today.All.Select(one => one.Paid).SequenceEqual([true, false, true]));
	Is("and what's done is paid for", rules.ChallengeBolts > 0 && got.Bolts == had.Bolts + 2 * rules.ChallengeBolts && got.Tech.SequenceEqual(had.Tech));
	await kills.Keep(Match(fought));
	today = await days.Look(id2);
	got = await store.Look(id2);
	Is("all three pay more, by the robot's tier", today.All.All(one => one.Paid) && !today.Swap && today.All[1].Done == 8 && got.Bolts == had.Bolts + 3 * rules.ChallengeBolts + rules.ChallengesBolts && got.Tech[1] == had.Tech[1] + rules.ChallengesTech[1] && got.Tech[0] == had.Tech[0]);
	await kills.Keep(Match(fought));
	Is("and that's it for the day", (await store.Look(id2)).Bolts == got.Bolts);
	await Set("finish_3", "worth_5", "heal");
	await kills.Keep(Match(fought, true, [3, 9]));
	Is("losing counts, and so does healing", (await days.Look(id2)).All.Select(one => one.Done).SequenceEqual([1, 250, 125]));
	await Set("win_2", "worth_5", "wheels");
	await kills.Keep(Match(fought));
	Is("and what they were on", (await days.Look(id2)).All[2].Paid);
	await Set("win_2", "worth_5", "legs");
	await kills.Keep(Match(fought));
	Is("but not what they weren't", !(await days.Look(id2)).All[2].Paid);
	await Set("win_2", "worth_5", "other_tier", 1);
	await kills.Keep(Match(fought));
	Is("nor another tier", (await days.Look(id2)).All[2] is { Done: 0 } last && last.Says.Contains("T1"));
	Is("one can be swapped for another of its kind", (await days.Swap(id2, 1)) is { Swap: false } swapped && swapped.All[1] is { Key: "kills_8", Done: 0 } && swapped.All[0].Done == 1);
	Is("once a day", await Declined(() => days.Swap(id2, 0)));
	await Set("win_1", "kills_8", "plasma");
	await kills.Keep(Match(fought));
	Is("and not once it's done", await Declined(() => days.Swap(id2, 0)) && await Declined(() => days.Swap(id2, 7)));
	await using (var past = under.CreateCommand($"update challenges set day = day - 1 where account = {id2}")) await past.ExecuteNonQueryAsync();
	var next = await days.Look(id2);
	Is("the next day got others", next.All.Length == 3 && next.All.All(one => one.Done == 0 && one.Key is not ("win_1" or "kills_8" or "plasma")));
	var could = (await store.Look(id2)).Own.Where(one => one.Value > 0).Select(one => one.Key % 100).ToHashSet();
	Is("that they own the parts for", rules.Challenges[next.All[2].Key].Needs is var needs && (needs < 0 || could.Contains(needs)));
	static async Task<bool> Declined(Func<Task> what) { try { await what(); return false; } catch (Trouble) { return true; } }
	await kept.DisposeAsync();
	Is("a match server's key can't be a short one", new[] { "short", new string('k', 31) }.All(key => { try { new Settings { Database = "", Address = new Uri("https://accounts.example.com"), MatchKey = key }.Checked(); return false; } catch (Trouble) { return true; } }));
	Is("and none of it without https", Wrong("http://accounts.example.com", false));
	Is("there's an end to how often anyone can ask", (await Task.WhenAll(Enumerable.Range(0, 30).Select(_ => game.PostAsync("/signin", null)))).Any(one => (int)one.StatusCode == 429));
}

static int Free() {
	using var on = new System.Net.Sockets.TcpListener(IPAddress.Loopback, 0);
	on.Start();
	return ((IPEndPoint)on.LocalEndpoint).Port;
}

/// Says yes only to what's signed "good".
sealed class PretendSteam : HttpMessageHandler {
	public const string KEY = "0123456789ABCDEF0123456789ABCDEF";
	public readonly Dictionary<string, string[]?> Pals = []; // whose friends are who. Null: they're private
	public int Listed;
	public bool Down;
	public string? Called = "Rabscuttle"; // null: it won't say
	protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage asked, CancellationToken stop) {
		if (Down) throw new HttpRequestException("down");
		if (asked.RequestUri!.Host == "api.steampowered.com") {
			Listed++;
			if (!asked.Headers.TryGetValues("x-webapi-key", out var keys) || keys.Single() != KEY) return new HttpResponseMessage(HttpStatusCode.Forbidden);
			var them = Pals.GetValueOrDefault(HttpUtility.ParseQueryString(asked.RequestUri.Query)["steamid"]!, []);
			return them == null ? new HttpResponseMessage(HttpStatusCode.Unauthorized) { Content = new StringContent("{}") }
				: new HttpResponseMessage(HttpStatusCode.OK) { Content = JsonContent.Create(new { friendslist = new { friends = them.Select(one => new { steamid = one, relationship = "friend", friend_since = 0 }) } }) };
		}
		if (asked.Method == HttpMethod.Get)
			return Called == null ? new HttpResponseMessage(HttpStatusCode.ServiceUnavailable) : new HttpResponseMessage(HttpStatusCode.OK) {
				Content = new StringContent($"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><profile>\n\t<steamID64>1</steamID64>\n\t<steamID><![CDATA[{Called}]]></steamID>\n</profile>") };
		var said = HttpUtility.ParseQueryString(await asked.Content!.ReadAsStringAsync(stop));
		var good = asked.RequestUri!.ToString() == "https://steamcommunity.com/openid/login" && said["openid.mode"] == "check_authentication" && said["openid.sig"] == "good";
		return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent($"ns:http://specs.openid.net/auth/2.0\nis_valid:{(good ? "true" : "false")}\n") };
	}
}
