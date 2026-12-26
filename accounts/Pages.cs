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

	public static IResult Done() => Page("You're signed in", "<p>You can close this and go back to the game.</p>");
	public static IResult Failed(string why, int status = 400) => Page("That didn't work", $"<p>{why} Go back to the game and try again.</p>", status);
}
