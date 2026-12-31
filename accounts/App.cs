using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.AspNetCore.Mvc;
using Npgsql;

namespace Bay13.Accounts;

public sealed record Claiming(string Id, string Secret);
public sealed record Naming(string Name);
public sealed record Unlocking(Guid Request, int Kind);
public sealed record Printing(Guid Request, int Kind, int Many);
public sealed record Taught(Guid Request);
public sealed record Swapping(int Slot);
public sealed record Resetting(Guid Request, int[] Points, long Bolts, int[] Known, Dictionary<int, int> Own, int Climbed = 0) { internal Having All => new(Points, Bolts, Known, Own, Climbed); }
public sealed record Giving(Guid Request, int[] Points, long Bolts, bool Fought = false, bool Won = false);
public sealed record Entering(string Pass);
public sealed record Looking(long Account);
public sealed record Paying(Guid Request, long Account, int[] Points, long Bolts, bool Fought = false, bool Won = false);

/// What can be asked of it. The game asks in JSON, and browsers only for the pages under /signin.
public static class App {
	const string COOKIE = "bay13-signin";
	const int NAME = 32; // as long as RCLink.NAME_LENGTH, and as Steam lets them be

	/// Steam is what answers for it, when that's not to be the real one (check/).
	public static WebApplication Build(Settings settings, HttpMessageHandler? steam = null) {
		var builder = WebApplication.CreateSlimBuilder();
		builder.Logging.SetMinimumLevel(LogLevel.Information).AddFilter("Microsoft", LogLevel.Warning).AddFilter("Npgsql", LogLevel.Warning).AddFilter("System", LogLevel.Warning);
		builder.WebHost.ConfigureKestrel(kestrel => {
			kestrel.AddServerHeader = false;
			kestrel.Limits.MaxRequestBodySize = 128 * 1024; // the biggest robot there can be is about 40
		});
		builder.Services.ConfigureHttpJsonOptions(json => json.SerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower);
		var rules = new Rules();
		builder.Services.AddSingleton(settings).AddSingleton(rules).AddSingleton(NpgsqlDataSource.Create(settings.Database)).AddSingleton<Store>().AddSingleton<Garage>().AddSingleton<Challenges>().AddSingleton<Battles>().AddSingleton<Public>().AddSingleton<Staff>().AddSingleton<Platoons>().AddSingleton<Friends>().AddHostedService(all => all.GetRequiredService<Friends>()).AddSingleton<Chat>().AddHostedService(all => all.GetRequiredService<Chat>());
		builder.Services.AddOutputCache();
		builder.Services.AddSingleton(new Steam(new HttpClient(steam ?? new SocketsHttpHandler { AllowAutoRedirect = false, PooledConnectionLifetime = TimeSpan.FromMinutes(5) }) { Timeout = TimeSpan.FromSeconds(10) }));
		builder.Services.AddRateLimiter(limits => {
			limits.RejectionStatusCode = 429;
			// The game asks every couple of seconds while it waits for somebody to sign in
			limits.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(on => IsMatches(on, settings) ? RateLimitPartition.GetNoLimiter("matches") : Limit(on, "", 240));
			limits.AddPolicy("start", on => Limit(on, "start ", 20));
		});
		var app = builder.Build();
		if (settings.Proxied) {
			var from = new ForwardedHeadersOptions { ForwardedHeaders = ForwardedHeaders.XForwardedFor, ForwardLimit = 1 };
			from.KnownIPNetworks.Clear();
			from.KnownProxies.Clear();
			app.UseForwardedHeaders(from);
		}
		app.Use(async (on, next) => {
			on.Response.Headers.CacheControl = "no-store";
			on.Response.Headers.XContentTypeOptions = "nosniff";
			on.Response.Headers["Referrer-Policy"] = "same-origin";
			on.Response.Headers.ContentSecurityPolicy = "default-src 'none'; style-src 'unsafe-inline'; form-action 'self' https://steamcommunity.com; frame-ancestors 'none'; base-uri 'none'";
			try { await next(on); }
			catch (Trouble why) when (!on.Response.HasStarted) { // it's no more than they were told they could do
				on.Response.StatusCode = 409;
				await on.Response.WriteAsJsonAsync(new { error = why.Message });
			}
		});
		app.UseRateLimiter();
		app.UseOutputCache();

		app.MapGet("/health", async (Store store) => await store.Works() ? Results.Ok(new { ok = true }) : Results.StatusCode(503));
		SigningIn(app, settings);
		Having(app, settings);
		Showing(app);
		if (settings.MatchKey != "") Matches(app, settings);
		if (settings.PageKey != "" || settings.Pretend) Looking(app, settings);
		if (settings.Owner != "" || settings.Pretend) app.Services.GetRequiredService<Staff>().Map(app);
		return app;
	}

	static RateLimitPartition<string> Limit(HttpContext on, string what, int each) =>
		RateLimitPartition.GetFixedWindowLimiter(what + (on.Connection.RemoteIpAddress ?? IPAddress.None), _ => new FixedWindowRateLimiterOptions { PermitLimit = each, Window = TimeSpan.FromMinutes(1) });

	static void SigningIn(WebApplication app, Settings settings) {
		// The game: start one, open the address in a browser, then keep asking whether it's worked
		app.MapPost("/signin", async (Store store) => {
			var (id, secret, code) = await store.Start();
			return Results.Ok(new { id, secret, code, address = settings.At("/signin/" + id), seconds = (int)Store.SIGNING_IN.TotalSeconds });
		}).RequireRateLimiting("start");
		app.MapPost("/signin/claim", async (Claiming asked, Store store) => {
			var (how, token) = await store.Claim(asked.Id ?? "", asked.Secret ?? "");
			return how switch {
				Store.Waiting.Done => Results.Ok(new { token }),
				Store.Waiting.Still => Results.StatusCode(202),
				_ => Results.Json(new { error = "That took too long. Try again" }, statusCode: 410),
			};
		});

		// The browser
		app.MapGet("/signin/{id}", async (string id, Store store) =>
			await store.Code(id) is string code ? Pages.Ask(id, code, settings.Pretend) : Pages.Failed("That link's been used, or it's too old.", 410));
		app.MapPost("/signin/{id}/steam", async (string id, HttpContext on, Store store) =>
			await Take(on, id, store) is null ? Pages.Failed("That link's been used, or it's too old.", 410) : Results.Redirect(Steam.Page(settings.At($"/signin/{id}/back"), settings.At("/"))));
		app.MapGet("/signin/{id}/back", async (string id, HttpContext on, Store store, Steam steam, ILogger<Steam> log) => {
			var browser = on.Request.Cookies[COOKIE] ?? "";
			if (!await store.IsTaken(id, browser)) return Pages.Failed("That link's been used, or it's from another browser.", 410);
			string? who;
			try { who = await steam.Who(on.Request.Query, settings.At($"/signin/{id}/back")); }
			catch (Exception why) when (why is HttpRequestException or TaskCanceledException) {
				log.LogWarning("Steam couldn't be asked: {Why}", why.Message);
				return Pages.Failed("Steam isn't answering.", 502);
			}
			if (who == null) return Pages.Failed("Steam didn't sign you in.");
			on.Response.Cookies.Delete(COOKIE, new CookieOptions { Path = "/signin/" + id });
			return await store.Finish(id, browser, "steam", who, Short(await steam.Name(who))) ? Pages.Done() : Pages.Failed("That link's been used.", 410);
		});
		if (settings.Pretend)
			app.MapPost("/signin/{id}/pretend/{who:int:range(1,99)}", async (string id, int who, HttpContext on, Store store) =>
				await Take(on, id, store) is string browser && await store.Finish(id, browser, "pretend", who.ToString()) ? Pages.Done() : Pages.Failed("That link's been used, or it's too old.", 410));

		// Only from our own page, so nobody gets past the code without seeing it
		async Task<string?> Take(HttpContext on, string id, Store store) {
			if (on.Request.Headers.Origin != settings.At("")) return null;
			var browser = Store.Secret();
			if (!await store.Take(id, browser)) return null;
			on.Response.Cookies.Append(COOKIE, browser, new CookieOptions { HttpOnly = true, Secure = settings.Address.Scheme == "https", SameSite = SameSiteMode.Lax, Path = "/signin/" + id, MaxAge = Store.SIGNING_IN });
			return browser;
		}
	}

	static void Having(WebApplication app, Settings settings) {
		var me = app.MapGroup("/me").AddEndpointFilter(async (asked, next) => {
			var token = Token(asked.HttpContext);
			if (token == "" || await asked.HttpContext.RequestServices.GetRequiredService<Store>().Who(token) is not long account)
				return Results.Json(new { error = "You need to sign in" }, statusCode: 401);
			asked.HttpContext.Items["account"] = account;
			return await next(asked);
		});
		me.MapGet("", (HttpContext on, Store store) => store.Look(Account(on)));
		me.MapPost("/name", async (Naming asked, HttpContext on, Store store) => {
			var name = Clean(asked.Name);
			if (name == "" || name.Length > NAME) throw new Trouble($"A name has to be 1 to {NAME} letters long");
			await store.Rename(Account(on), name);
			return await store.Look(Account(on));
		});
		me.MapPost("/unlock", (Unlocking asked, HttpContext on, Store store) => store.Unlock(Account(on), Numbered(asked.Request), asked.Kind));
		me.MapPost("/print", (Printing asked, HttpContext on, Store store) => store.Print(Account(on), Numbered(asked.Request), asked.Kind, asked.Many));
		me.MapPost("/scrap", (Printing asked, HttpContext on, Store store) => store.Scrap(Account(on), Numbered(asked.Request), asked.Kind, asked.Many));
		me.MapGet("/challenges", (HttpContext on, Challenges challenges) => challenges.Look(Account(on)));
		me.MapPost("/challenges/swap", (Swapping asked, HttpContext on, Challenges challenges) => challenges.Swap(Account(on), asked.Slot));
		me.MapPost("/taught", (Taught asked, HttpContext on, Store store) => store.Teach(Account(on), Numbered(asked.Request)));
		if (settings.Pretend) { // the game's testing buttons. Never on a live server: anyone could ask
			me.MapPost("/give", (Giving asked, HttpContext on, Store store) => store.Give(Account(on), Numbered(asked.Request), asked.Points, asked.Bolts, "give", asked.Fought, asked.Won));
			me.MapPost("/reset", (Resetting asked, HttpContext on, Store store) => store.Reset(Account(on), Numbered(asked.Request), asked.All));
		}
		me.MapGet("/robots", (HttpContext on, Garage garage) => garage.List(Account(on)));
		me.MapGet("/robots/{key}", async (string key, HttpContext on, Garage garage) => await garage.Get(Account(on), key) is Robot robot ? Results.Ok(robot) : Results.NotFound());
		me.MapPut("/robots/{key}", async (string key, Putting asked, HttpContext on, Garage garage) =>
			await garage.Put(Account(on), key, asked) is long revision ? Results.Ok(new { revision }) : Results.StatusCode(412));
		me.MapDelete("/robots/{key}", async (string key, long seen, HttpContext on, Garage garage) =>
			Results.StatusCode(await garage.Remove(Account(on), key, seen) ? 204 : 412));
		me.MapPut("/order", async (Ordering asked, HttpContext on, Garage garage) => {
			await garage.Arrange(Account(on), asked.Order);
			return Results.NoContent();
		});
		app.Services.GetRequiredService<Friends>().Map(me, Account);
		app.Services.GetRequiredService<Chat>().Map(me, Account);
		me.MapPost("/pass", async (HttpContext on, Store store) => Results.Ok(new { pass = await store.Pass(Account(on)) }));
		me.MapPost("/signout", async (HttpContext on, Store store) => {
			await store.SignOut(Token(on));
			return Results.NoContent();
		});
	}

	/// What only the match server can ask (net/teller.gd).
	static void Matches(WebApplication app, Settings settings) {
		var match = app.MapGroup("/match").AddEndpointFilter(async (asked, next) =>
			IsMatches(asked.HttpContext, settings) ? await next(asked) : Results.Json(new { error = "That's only for the match server" }, statusCode: 401));
		match.MapPost("/enter", async (Entering asked, Store store, Staff staff, Platoons platoons, Chat chat) =>
			await store.Enter(asked.Pass ?? "") is not Stash who ? Results.Json(new { error = "That pass has been used, or it's too old" }, statusCode: 410)
				: await staff.Bars(who.Id) is string why ? Results.Json(new { error = why }, statusCode: 403)
				: await Shown(who, chat, platoons.Arrive(who.Id)));
		match.MapPost("/look", async (Looking asked, Store store, Chat chat) => await Shown(await store.Look(asked.Account), chat, null));
		static async Task<IResult> Shown(Stash who, Chat chat, Platoons.Group? platoon) {
			var (hushed, blocked) = await chat.Manners(who.Id);
			return Results.Ok(new { who.Id, who.Name, who.Bolts, who.Tech, who.Known, who.Own, who.Uid, who.Climbed, platoon, hushed, blocked });
		}
		match.MapPost("/orders", (Checking asked, Staff staff) => staff.Orders(asked));
		match.MapPost("/report", async (Reporting asked, Chat chat) => {
			await chat.Report(asked);
			return Results.NoContent();
		});
		match.MapPost("/pay", async (Paying asked, Store store) => {
			await store.Give(asked.Account, Numbered(asked.Request), asked.Points, asked.Bolts, "pay", asked.Fought, asked.Won);
			return Results.NoContent();
		});
		match.MapPost("/battle", async (Battle asked, Battles battles) => {
			Numbered(asked.Request);
			await battles.Keep(asked);
			return Results.NoContent();
		}).WithMetadata(new RequestSizeLimitAttribute(1024 * 1024)); // it has everyone's robots in it
	}

	/// What the website shows. Any site can read it, as it's for everyone, and it's only worked out twice a minute however many are looking.
	static void Showing(WebApplication app) {
		var shown = app.MapGroup("/public").AddEndpointFilter(async (asked, next) => {
			asked.HttpContext.Response.Headers.AccessControlAllowOrigin = "*";
			asked.HttpContext.Response.Headers.CacheControl = "public, max-age=30";
			return await next(asked);
		}).CacheOutput(kept => kept.Expire(TimeSpan.FromSeconds(30)).SetVaryByQuery("tier", "pilot", "before"));
		shown.MapGet("/battles", (int? tier, long? pilot, long? before, Public all) => all.Latest(tier, pilot, before));
		shown.MapGet("/battles/{number:long}", async (long number, Public all) => await all.One(number) is Public.Match one ? Results.Ok(one) : Results.NotFound());
		shown.MapGet("/pilots", (Public all) => all.Pilots());
		shown.MapGet("/pilots/{id:long:min(1)}", async (long id, Public all) => (await all.Pilots(id)).FirstOrDefault() is Public.Pilot one ? Results.Ok(one) : Results.NotFound());
		shown.MapGet("/pilots/{id:long:min(1)}/robots", (long id, Public all) => all.Rides(id));
		shown.MapGet("/pilots/{id:long:min(1)}/tree", async (long id, Public all) => (await all.Pilots(id)).Count > 0 ? Results.Ok(await all.Tree(id)) : Results.NotFound());
	}

	/// Everyone's matches, for whoever runs it. Browsers ask for the password themselves, and any name will do.
	static void Looking(WebApplication app, Settings settings) => app.MapGet("/battles", async (long? player, HttpContext on, Battles battles) => {
		if (settings.PageKey == "" || Same(Password(on), settings.PageKey)) return await battles.Page(player);
		on.Response.Headers.WWWAuthenticate = "Basic realm=\"Bay 13\", charset=\"UTF-8\"";
		return Results.StatusCode(401);
	});

	static string Password(HttpContext on) {
		var said = on.Request.Headers.Authorization.ToString();
		try { return said.StartsWith("Basic ") && Encoding.UTF8.GetString(Convert.FromBase64String(said[6..])).Split(':', 2) is [_, var password] ? password : ""; }
		catch (FormatException) { return ""; }
	}

	static bool Same(string said, string key) => CryptographicOperations.FixedTimeEquals(SHA256.HashData(Encoding.UTF8.GetBytes(said)), SHA256.HashData(Encoding.UTF8.GetBytes(key)));

	static bool IsMatches(HttpContext on, Settings settings) => settings.MatchKey != "" && on.Request.Path.StartsWithSegments("/match")
		&& Same(Token(on), settings.MatchKey);

	static string Clean(string? name) => string.Concat((name ?? "").Where(letter => !char.IsControl(letter))).Trim();

	/// As much of a Steam name as fits, or null if there's none.
	static string? Short(string? name) {
		var fits = "";
		foreach (var letter in Clean(name).EnumerateRunes()) { // whole letters: an emoji cut in half can't be saved
			if (fits.Length + letter.Utf16SequenceLength > NAME) break;
			fits += letter;
		}
		return fits.Trim() is { Length: > 0 } some ? some : null;
	}

	static Guid Numbered(Guid request) => request != Guid.Empty ? request : throw new Trouble("That needs a number of its own");
	static long Account(HttpContext on) => (long)on.Items["account"]!;
	static string Token(HttpContext on) => on.Request.Headers.Authorization.ToString() is var said && said.StartsWith("Bearer ") ? said[7..] : "";
}
