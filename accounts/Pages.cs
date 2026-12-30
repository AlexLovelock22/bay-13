namespace Bay13.Accounts;

/// What players see in their browser while they sign in.
public static class Pages {
	static IResult Page(string title, string inside, int status = 200) => Results.Content($$"""
		<!doctype html>
		<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Bay 13: {{title}}</title>
		<style>
		body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: #0b0f13; color: #d6e0e8; font: 18px/1.5 system-ui, sans-serif }
		main { max-width: 26rem; margin: 1rem; padding: 2rem; background: #141a20; border: 2px solid #35404a; border-top: 4px solid #ffa93a }
		h1 { margin: 0 0 1rem; font-size: 1.5rem; color: #fff }
		.code { margin: 1rem 0; padding: .5rem; text-align: center; font: 700 2.2rem/1.4 ui-monospace, monospace; letter-spacing: .3em; color: #5adcff; background: #0b0f13 }
		button { width: 100%; margin-top: .75rem; padding: .9rem; border: 0; background: #ffb52e; color: #14181c; font: 700 1.1rem system-ui, sans-serif; cursor: pointer }
		button.pretend { background: #35404a; color: #d6e0e8 }
		</style></head><body><main><h1>{{title}}</h1>{{inside}}</main></body></html>
		""", "text/html; charset=utf-8", statusCode: status);

	public static IResult Ask(string id, string code, bool pretend) => Page("Sign in", $"""
		<p>Is your game showing this code?</p><div class="code">{code}</div>
		<p>If it isn't, or somebody sent you this link, close this page: carrying on would give them your account.</p>
		<form method="post" action="/signin/{id}/steam"><button>Yes, sign in with Steam</button></form>
		""" + (pretend ? string.Concat(Enumerable.Range(1, 3).Select(who => $"""<form method="post" action="/signin/{id}/pretend/{who}"><button class="pretend">Be test player {who}</button></form>""")) : ""));

	public static IResult StaffOnly(bool pretend) => Page("Staff", """<p>This page is for whoever looks after Bay 13.</p><form method="post" action="/staff/signin"><button>Sign in with Steam</button></form>"""
		+ (pretend ? string.Concat(Enumerable.Range(1, 3).Select(who => $"""<form method="post" action="/staff/pretend/{who}"><button class="pretend">Be test player {who}</button></form>""")) : ""));

	public static IResult Refused(string why) => Page("That didn't work", $"<p>{why}</p><p><a href=\"/staff\" style=\"color:#5adcff\">Back</a></p>", 409);

	/// One with room for lists.
	public static IResult Wide(string title, string inside) => Results.Content($$"""
		<!doctype html>
		<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Bay 13: {{title}}</title>
		<style>
		body { margin: 0; background: #0b0f13; color: #d6e0e8; font: 16px/1.5 system-ui, sans-serif } main { max-width: 62rem; margin: 0 auto; padding: 1.5rem 1rem 4rem }
		header, .row { display: flex; flex-wrap: wrap; align-items: center; gap: .4rem .75rem } header span, .row .note { flex: 1 }
		h1 { margin: 0; font-size: 1.6rem; color: #fff } h2 { margin: 2rem 0 .5rem; font-size: 1.2rem; color: #fff } b { color: #fff } a { color: #5adcff } .note { color: #9fb0bd; margin: 0 0 .4rem }
		.row { padding: .45rem 0 } .row .note { margin: 0; min-width: 9rem } .row + .row { border-top: 1px solid #252e37 }
		section { margin-bottom: .6rem; padding: .25rem .9rem; background: #141a20; border: 1px solid #35404a } ul { margin: 0 0 .5rem; padding-left: 1.2rem } blockquote { margin: .2rem 0 .4rem; padding: .2rem .7rem; border-left: 3px solid #35404a; white-space: pre-wrap; overflow-wrap: anywhere; max-height: 16rem; overflow-y: auto }
		form { display: inline-flex; gap: .3rem } .find { display: flex; margin: .5rem 0; max-width: 34rem } .find input { flex: 1; min-width: 0 }
		button, select, input { padding: .35rem .7rem; border: 1px solid #35404a; background: #1b232b; color: #d6e0e8; font: inherit } button { cursor: pointer } button:hover { background: #2a3540 } button.bad { background: #7a2620; border-color: #a83a30; color: #fff }
		</style></head><body><main>{{inside}}</main></body></html>
		""", "text/html; charset=utf-8");

	public static IResult Done() => Page("You're signed in", "<p>You can close this and go back to the game.</p>");
	public static IResult Failed(string why, int status = 400) => Page("That didn't work", $"<p>{why} Go back to the game and try again.</p>", status);
}
