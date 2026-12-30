extends SceneTree
## Joins a server as a player would and stays a while, to check a new one works before anybody gets it:
##   Godot --headless --path <this folder> --script res://tools/check_server.gd -- 127.0.0.1:8442
## If everyone has to be signed in there, it needs --accounts=http://localhost:8480 too, to be the first of its test players, who has to own the parts:
## --stock sees to that, by giving them plenty of everything.
## Alone and with no bots is the hardest: there's nothing to be told, and it still mustn't look as if the server has gone.

const STAY := 12.0 # seconds
const WAIT := 60.0 # seconds to get in, with the wait for a match to start

func _init() -> void:
	_check.call_deferred()

func _check() -> void:
	await process_frame
	var said := OS.get_cmdline_user_args()
	var client := RCClient.new()
	var now := { "in": false, "out": "" }
	client.begun.connect(func() -> void: now.in = true)
	client.ended.connect(func(why: String) -> void: now.out = why if why else "It ended.")
	client.queued.connect(func(position: int) -> void:
		if position == 0:
			client.come_in())
	root.add_child(client)
	for one in said:
		if one.begins_with("--accounts="):
			client.pass_ = await _sign_in(one.get_slice("=", 1), "--stock" in said)
			if not client.pass_:
				print("CHECK FAILED: couldn't sign in")
				quit(1)
				return
	client.go(said[0], "Checker", RCArena._heavy_tank())
	var until := Time.get_ticks_msec() + WAIT * 1000.0
	while not now.in and not now.out and Time.get_ticks_msec() < until:
		await process_frame
	if now.in:
		until = Time.get_ticks_msec() + STAY * 1000.0
		while not now.out and Time.get_ticks_msec() < until:
			await process_frame
	var fine: bool = now.in and not now.out
	print("CHECK PASSED: joined, and stayed in" if fine else "CHECK FAILED: %s" % (now.out if now.out else "never got in"))
	if fine:
		client.leave()
		await create_timer(0.3).timeout
	quit(0 if fine else 1)

# As a browser and the game would between them. Only the development server has test players. Returns something to show the match server.
func _sign_in(at: String, stock: bool) -> String:
	var begun := await _ask(at + "/signin", {})
	if not begun.has("id"):
		return ""
	await _ask("%s/signin/%s/pretend/1" % [at, begun.id], {}, ["Origin: " + at])
	var claimed := await _ask(at + "/signin/claim", { id = begun.id, secret = begun.secret })
	var me: Array = ["Authorization: Bearer " + str(claimed.get("token", ""))]
	if stock:
		var known := []
		var own := {}
		for part: int in RCStash.TREE:
			for tier in range(1, RCTiers.COUNT + 1):
				var kind := RCTiers.kind(part, tier)
				if RCTiers.exists(kind):
					known.append(kind)
					if not RCStash.is_endless(kind):
						own[kind] = RCStash.MOST
		var id := Crypto.new().generate_random_bytes(16).hex_encode()
		await _ask(at + "/me/reset", { request = "-".join([id.substr(0, 8), id.substr(8, 4), id.substr(12, 4), id.substr(16, 4), id.substr(20)]), points = [0, 0, 0, 0, 0], bolts = 1000, known = known, own = own, climbed = 459 }, me)
	return str((await _ask(at + "/me/pass", {}, me)).get("pass", ""))

func _ask(to: String, body: Dictionary, more := []) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	root.add_child(http)
	http.request(to, PackedStringArray(["Content-Type: application/json"] + more), HTTPClient.METHOD_POST, JSON.stringify(body))
	var got: Array = await http.request_completed
	http.queue_free()
	var said: Variant = JSON.parse_string(got[3].get_string_from_utf8()) if got[3] and got[3][0] == 123 else {}
	return said if said is Dictionary else {}
