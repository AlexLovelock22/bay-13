extends SceneTree
## Somebody to try friends out on by yourself ("Pretend friend.bat"): signs in to this computer's development server as another of its test
## players, says what their code is, and says yes to anyone who asks. It has no window, and stops when its own is closed.
##   Godot --headless --path <this folder> --script res://tools/pretend_friend.gd -- --who=2 --accounts=http://localhost:8480
## --ask=CODE has it ask you instead. It joins any platoon it's asked into, with a robot of the same tier as whoever leads it, and a bot drives that in the match.
## It answers whatever's said to it, and in the lobby, its platoon or a match. --say=WORDS has it say those in the lobby first.
## --join= is where matches are, if it isn't the server the game's own PLAY joins.

var _at := "http://localhost:8480"
var _me: Array = []
var _join := ""
var _number := 0
var _client: RCClient
var _went := {} # platoon -> how many times it had set off
var _owns := false

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var who := 2
	var ask := ""
	var words := ""
	for one in OS.get_cmdline_user_args():
		match one.get_slice("=", 0):
			"--accounts": _at = one.get_slice("=", 1).rstrip("/")
			"--who": who = clampi(int(one.get_slice("=", 1)), 1, 99)
			"--join": _join = one.get_slice("=", 1)
			"--ask": ask = one.get_slice("=", 1)
			"--say": words = one.get_slice("=", 1)
	RCWayBack.off = true # those files are the player's
	if not _join:
		_join = str(RCLink.config().get_value("join", "address", RCLink.USUAL))
	if not _at.begins_with("http://localhost:"): # only a development server has test players
		return _stop("That only works with a development server on this computer.")
	var begun: Dictionary = (await _say(HTTPClient.METHOD_POST, "/signin"))[1]
	if not begun.has("id"):
		return _stop("The development server isn't running. Start \"Development server.bat\" first.")
	await _say(HTTPClient.METHOD_POST, "/signin/%s/pretend/%d" % [begun.id, who], {}, ["Origin: " + _at])
	var token := str((await _say(HTTPClient.METHOD_POST, "/signin/claim", { id = begun.id, secret = begun.secret }))[1].get("token", ""))
	if not token:
		return _stop("Couldn't sign in as test player %d." % who)
	_me = ["Authorization: Bearer " + token]
	await _say(HTTPClient.METHOD_POST, "/me/name", { name = "Pretend friend" if who == 2 else "Pretend friend %d" % who }, _me)
	_talk(words)
	var seen := 0
	var known := {}
	while true:
		var got := await _say(HTTPClient.METHOD_GET, "/me/friends?seen=%d" % seen, null, _me)
		if got[0] == 204:
			continue
		if got[0] != 200:
			print("The server isn't answering (%d). Trying again." % got[0])
			await create_timer(5.0).timeout
			continue
		var said: Dictionary = got[1]
		if not seen:
			print("Signed in. Add them in the game with this code:  %s-%s" % [str(said.code).left(4), str(said.code).substr(4)])
			if ask:
				var asked := await _say(HTTPClient.METHOD_POST, "/me/friends/add", { code = ask }, _me)
				print("Asked you." if asked[0] == 204 else str(asked[1].get("error", "Couldn't ask you.")))
		seen = int(said.version)
		for one: Dictionary in said.asking:
			await _say(HTTPClient.METHOD_POST, "/me/friends/add", { id = int(one.id) }, _me)
			print("Said yes to %s." % one.name)
		_number = int(said.me)
		for one: Dictionary in said.invited:
			if (await _say(HTTPClient.METHOD_POST, "/me/platoon/answer", { platoon = one.platoon, yes = true }, _me))[0] == 204:
				print("Joined %s's platoon." % one.name)
		if said.platoon is Dictionary:
			await _march(said.platoon)
		for one: Dictionary in said.friends:
			var doing := RCFriends.says(one)
			if known.get(one.id) != doing:
				known[one.id] = doing
				print("%s: %s" % [one.name, doing.to_lower()])

# Answers people, but never another of these, or they'd go on for ever.
func _talk(words: String) -> void:
	if words:
		await _say(HTTPClient.METHOD_POST, "/me/chat", { kind = "lobby", said = words }, _me)
	var last := 0
	while true:
		var got := await _say(HTTPClient.METHOD_GET, "/me/chat?after=%d" % last, null, _me)
		if got[0] != 200:
			await create_timer(0.1 if got[0] == 204 else 5.0).timeout
			continue
		var fresh := last > 0
		last = int(got[1].last)
		for line: Dictionary in got[1].lines if fresh else []:
			if int(line.by) == _number or str(line.name).begins_with("Pretend friend"):
				continue
			print("%s (%s): %s" % [line.name, line.kind, line.said])
			await create_timer(1.0).timeout
			await _say(HTTPClient.METHOD_POST, "/me/chat", { kind = line.kind, to = int(line.by), said = "You said \"%s\"" % str(line.said).left(150) }, _me)

# Says it's ready whenever it isn't, and goes when the platoon does.
func _march(platoon: Dictionary) -> void:
	var went: int = _went.get(platoon.id, int(platoon.went))
	_went[platoon.id] = int(platoon.went)
	var tier := 0
	var ready_ := false
	for one: Dictionary in platoon.members:
		if one.id == platoon.leader:
			tier = int(one.tier)
		if one.id == _number:
			ready_ = one.ready
	if int(platoon.went) > went and tier:
		_fight(tier)
	elif not _client and not ready_ and tier and int(platoon.leader) != _number:
		await _say(HTTPClient.METHOD_POST, "/me/platoon/ready", { tier = tier, ready = true }, _me)

func _fight(tier: int) -> void:
	if _client:
		_client.leave()
	var client := RCClient.new()
	_client = client
	client.accounted = true # what it earns is the server's to pay, and never goes in the player's own stash
	if not _owns:
		_owns = true
		await _stock()
	client.pass_ = str((await _say(HTTPClient.METHOD_POST, "/me/pass", {}, _me))[1].get("pass", ""))
	client.queued.connect(func(position: int) -> void:
		if position == 0:
			client.come_in()
		else:
			print("In the queue."))
	client.begun.connect(func() -> void:
		print("In the match, on team %d." % client.team)
		client.set_deferred("watching", true)) # a bot drives
	client.words_heard.connect(func(number: int, everyone: bool, said: String) -> void:
		if client.is_me(number) or number < 0 or client.called(number).begins_with("Pretend friend"):
			return
		print("%s (%s): %s" % [client.called(number), "game" if everyone else "team", said])
		await create_timer(1.0).timeout
		if is_instance_valid(client):
			client.say(everyone, "You said \"%s\"" % said.left(150)))
	client.round_over.connect(func() -> void: client.leave.call_deferred())
	client.ended.connect(func(why: String) -> void:
		print("Out of the match. " + why)
		if _client == client:
			_client = null
			_say(HTTPClient.METHOD_POST, "/me/platoon/ready", { tier = tier, ready = true }, _me))
	root.add_child(client)
	client.go(_join, "Pretend", RCBotRobots.design(RCBotRobots.wanted(tier, []), tier))

# Plenty of everything, so it can bring any robot.
func _stock() -> void:
	var known := []
	var own := {}
	for part: int in RCStash.TREE:
		for tier in range(1, RCTiers.COUNT + 1):
			var kind := RCTiers.kind(part, tier)
			if RCTiers.exists(kind):
				known.append(kind)
				if not RCStash.is_endless(kind):
					own[kind] = RCStash.MOST
	await _say(HTTPClient.METHOD_POST, "/me/reset", { request = RCTeller._number(), points = [0, 0, 0, 0, 0], bolts = 1000, known = known, own = own, climbed = 459 }, _me)

func _stop(why: String) -> void:
	print(why)
	quit(1)

# The status, or 0 if it can't be reached, and what came with it.
func _say(how: HTTPClient.Method, path: String, body: Variant = {}, more := []) -> Array:
	var http := HTTPRequest.new()
	http.timeout = 40.0
	root.add_child(http)
	if http.request(_at + path, PackedStringArray(["Content-Type: application/json"] + more), how, "" if body == null else JSON.stringify(body)) != OK:
		http.queue_free()
		return [0, {}]
	var got: Array = await http.request_completed
	http.queue_free()
	var said: Variant = JSON.parse_string(got[3].get_string_from_utf8()) if got[3] and got[3][0] == 123 else {}
	return [got[1] if got[0] == HTTPRequest.RESULT_SUCCESS else 0, said if said is Dictionary else {}]
