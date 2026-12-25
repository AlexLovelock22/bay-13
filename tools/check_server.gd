extends SceneTree
## Joins a server as a player would and stays a while, to check a new one works before anybody gets it:
##   Godot --headless --path <this folder> --script res://tools/check_server.gd -- 127.0.0.1:8442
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
