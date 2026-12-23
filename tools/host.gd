extends SceneTree
## Hosts a match on this computer for friends elsewhere: starts a server, and asks the router to let them through to it for as long
## as it runs. "Host for a friend.bat" runs this. What a friend needs is put in builds/Host: a server.cfg to go next to their game.
## Options, after --, are the server's own (net/server.gd), such as --fill=3.

const FOLDER := "res://builds/Host"
const LEASE := 4 * 3600 # seconds until the router shuts it by itself, if this never gets to. It's asked again well before then
const NAMED := "Bay 13"

var _server: RCServer
var _router := UPNP.new()
var _port := RCLink.PORT
var _open := false
var _lease := LEASE
var _typing := Thread.new()
var _asked_at := 0.0 # seconds

func _init() -> void:
	_go()

func _go() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	_server = RCServer.new()
	_server.asked = { "password": _kept_password() }
	root.add_child(_server)
	if not _server.is_processing(): # its port's taken, and it has said so
		return
	_port = _server._peer.host.get_local_port()
	print("\nAsking your router to let friends in...")
	var why := _let_in()
	var address := _router.query_external_address() if _open else ""
	if _open and not _is_public(address):
		why = "Your router isn't on the internet directly: there's another one in front of it, or your provider shares its address between customers."
	if why:
		print("\nFRIENDS ELSEWHERE CAN'T JOIN: %s\nYou can still play here, and so can anyone in your home." % why)
	else:
		_write_for_friend(address)
	print("\nTo join it yourself: press N, then Advanced.  Address 127.0.0.1:%d   Password %s" % [_port, _server._password])
	print("\nPRESS ENTER HERE TO STOP. That shuts the way in, too.%s\n" % ("" if not _open or _lease else " Don't just close the window: your router would leave it open."))
	_typing.start(_wait_for_enter)
	while _typing.is_alive():
		await create_timer(0.2).timeout
		if _open and _lease and Time.get_ticks_msec() / 1000.0 > _asked_at + _lease * 0.5:
			_asked_at = Time.get_ticks_msec() / 1000.0
			WorkerThreadPool.add_task(func() -> void: _ask(_lease))
	_typing.wait_to_finish()
	_stop()

# Nothing at all, not even the Enter, means nobody can type here: then it runs until it's closed.
func _wait_for_enter() -> void:
	while OS.read_buffer_from_stdin(1).is_empty(): # as text, an Enter on its own looks like nothing
		OS.delay_msec(1000)

func _stop() -> void:
	if _open:
		var left := _router.delete_port_mapping(_port, "UDP")
		print("The way in is shut." if left == UPNP.UPNP_RESULT_SUCCESS else "Your router didn't shut UDP port %d (error %d). %s" % [_port, left, "It will by itself within 4 hours." if _lease else "Take \"%s\" off its list of open ports." % NAMED])
	_server.queue_free()
	root.get_node("Link").queue_free()
	await process_frame
	await process_frame
	quit()

# --- The router ---

# Why it couldn't, or nothing.
func _let_in() -> String:
	if _router.discover(3000, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS or not _router.get_gateway() or not _router.get_gateway().is_valid_gateway():
		return "no router here lets programs open a port. Look for UPnP in its settings, or forward UDP port %d to this computer." % _port
	var got := _ask(LEASE)
	if got == UPNP.UPNP_RESULT_ONLY_PERMANENT_LEASE_SUPPORTED:
		_lease = 0
		got = _ask(0)
	_open = got == UPNP.UPNP_RESULT_SUCCESS
	_asked_at = Time.get_ticks_msec() / 1000.0
	return "" if _open else "your router wouldn't open UDP port %d (error %d)." % [_port, got]

func _ask(seconds: int) -> int:
	return _router.add_port_mapping(_port, _port, NAMED, "UDP", seconds)

static func _is_public(address: String) -> bool:
	var parts := address.split(".")
	if parts.size() != 4:
		return false
	var a := int(parts[0])
	var b := int(parts[1])
	return not (a in [0, 10, 127] or a == 192 and b == 168 or a == 172 and b >= 16 and b < 32 or a == 169 and b == 254 or a == 100 and b >= 64 and b < 128)

# --- What a friend needs ---

func _write_for_friend(address: String) -> void:
	var file := FileAccess.open(FOLDER + "/server.cfg", FileAccess.WRITE)
	file.store_string("; Put this next to Bay13.exe, in place of the one that's there, then press PLAY.\n[join]\naddress=\"%s:%d\"\npassword=\"%s\"\n" % [address, _port, _server._password])
	file.close()
	print("\nYOUR FRIEND CAN JOIN. Send them this file, to put next to Bay13.exe in place of the one there:")
	print("    " + ProjectSettings.globalize_path(FOLDER + "/server.cfg").replace("/", "\\"))
	print("They only need a new one if your address changes: it's %s:%d now." % [address, _port])

# The same each time, so their file goes on working.
func _kept_password() -> String:
	var path := FOLDER + "/password.txt"
	var kept := FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""
	if not kept:
		kept = Crypto.new().generate_random_bytes(5).hex_encode()
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(kept)
		file.close()
	return kept
