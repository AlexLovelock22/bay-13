class_name RCClient
extends Node
## This computer's end of a match on a server: gets into it, tells it where your robot is, and moves everyone else's.
## build/drive.gd does the rest, as in the test area.

const PATIENCE := 12.0 # seconds before giving up on getting in
const TRY_AGAIN := 1.5
const SILENCE := 5.0 # seconds without a word before the server's taken to be gone

signal begun ## You're in: team, place and design are set.
signal queued(position: int) ## There's no room yet. 0: there is now, so set design to the robot to bring, and call come_in().
signal ended(why: String) ## It couldn't get in, or it's over. Why is empty if you left yourself.

var named := ""
var password := ""
var design: RCDesign # yours, as the server has it
var team := 0
var place := Transform3D()
var inside := false
var mine: RCArena.Entry
var arena: RCArena: set = _set_arena
var feed := Label.new() # who destroyed whom
var waiting := false # in the queue
var turned := false # put on the other side, so facing the other way: whoever moves the camera sets it back
var hud := RCMatchHud.new(self)
# How the match stands, as the server last said. Score is by team.
var over := false
var left := 0.0 # seconds of this round, or until the next
var limit := 0
var score := Vector2i.ZERO
var table := PackedInt32Array() # four for each player: who, kills, deaths, health given
var _number := -1
var _news: Array[Array] = [] # [text, seconds left]
var _link := RCLink.new()
var _peer: ENetMultiplayerPeer
var _address := ""
var _port := RCLink.PORT
var _waited := 0.0
var _tried := 0.0
var _over := false
var _quiet := 0.0 # seconds since we last heard from it
var _others := {} # number -> what we were told about them, and once there's an arena their entry
var _epoch := 0
var _time := 0.0
var _until_send := 0.0
var _fired := false # since the last state was sent: a quick click mustn't be missed
var _second := false
var _reloads := 0

## Address: a name or number, with :port on the end if it isn't the usual one.
func go(address: String, as_name: String, robot: RCDesign) -> void:
	named = as_name
	design = robot
	_address = address.strip_edges()
	if _address.count(":") == 1:
		_port = int(_address.get_slice(":", 1))
		_address = _address.get_slice(":", 0)
	get_tree().root.add_child(_link)
	_link.refused.connect(leave, CONNECT_DEFERRED)
	_link.player_joined.connect(_on_joined)
	_link.player_left.connect(_on_left)
	_link.states_heard.connect(_on_states)
	_link.put_back.connect(_on_put_back)
	_link.parts_changed.connect(_on_parts_changed)
	_link.robot_destroyed.connect(_on_destroyed)
	_link.robot_back.connect(_on_back)
	_link.hit_counted.connect(func(destroyed: bool) -> void:
		if mine and mine.robot:
			mine.robot.guns.hit.emit(destroyed))
	_link.match_heard.connect(_on_match)
	_link.side_changed.connect(_on_side_changed)
	_link.queue_heard.connect(func(position: int) -> void:
		waiting = position > 0
		_waited = 0.0
		queued.emit(position))
	_link.shoved.connect(func(impulse: Vector3, offset: Vector3) -> void:
		if mine and mine.robot:
			mine.robot.body.apply_impulse(impulse, offset))
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.server_disconnected.connect(leave.bind("Lost the server."), CONNECT_DEFERRED)
	_try()

func _try() -> void:
	_tried = 0.0
	if _peer:
		_peer.close()
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(_address, _port) != OK:
		leave.call_deferred("Can't find %s." % _address)
		return
	multiplayer.multiplayer_peer = _peer

func _connected() -> bool:
	return _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _on_connected() -> void:
	_peer.get_peer(1).set_timeout(0, 4000, 8000)
	come_in()

func come_in() -> void:
	_link.say_hello.rpc_id(1, RCLink.VERSION, named, RCLink.pack(design), password)

func _process(delta: float) -> void:
	if _news:
		for item in _news:
			item[1] -= delta
		if _news[0][1] <= 0.0:
			_news.pop_front()
			_show_news()
	left = maxf(left - delta, 0.0)
	if inside:
		_quiet += minf(delta, 0.1) # however long this computer stalls, that's not the server's doing
		if _quiet > SILENCE:
			leave("Lost the server.")
	if inside or _over or waiting:
		return
	_waited += delta
	_tried += delta
	if _waited > PATIENCE:
		leave("No answer from %s." % _address)
	elif _tried > TRY_AGAIN and not _connected(): # it may still be starting
		_try()

func leave(why := "") -> void:
	if _over:
		return
	_over = true
	inside = false
	if _peer:
		_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_link.get_parent().remove_child(_link)
	_link.queue_free()
	feed.queue_free()
	hud.queue_free()
	ended.emit(why)
	queue_free()

## What to show about it at the top of the screen.
func status() -> String:
	return "%d in the match    Ping %d ms" % [robots(), ping()]

func robots() -> int:
	return _others.size() + 1

func ping() -> int:
	return roundi(_peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if _connected() else 0

# --- Who's here ---

func _on_joined(number: int, as_name: String, their_team: int, their_place: Transform3D, numbers: PackedInt32Array, yours: bool) -> void:
	var robot := RCLink.unpack(numbers)
	if not robot:
		return
	if yours:
		_number = number
		named = as_name
		team = their_team
		place = their_place
		design = robot
		inside = true
		begun.emit()
		return
	var other := { "named": as_name, "team": their_team, "place": their_place, "design": robot }
	_others[number] = other
	if arena:
		_bring_in(other)

func _set_arena(to: RCArena) -> void:
	arena = to
	arena.spawned.connect(_on_spawned)
	arena.claimed.connect(_on_claimed)
	for other: Dictionary in _others.values():
		_bring_in(other)

func _bring_in(other: Dictionary) -> void:
	other.entry = arena.join(other.design, other.team, other.place, RCControls.new(), other.named)
	other.entry.follow = RCFollow.new()

func _on_left(number: int) -> void:
	if _others.has(number):
		if _others[number].has("entry"):
			arena.leave(_others[number].entry)
		_others.erase(number)

## Who's in it and which side they're on, best first (dying doesn't move anyone): [number, name, team, kills, deaths, health given].
func standings() -> Array[Array]:
	var rows: Array[Array] = []
	for i in range(0, table.size() - 3, 4):
		var who := table[i]
		if who == _number or _others.has(who):
			rows.append([who, called(who), team if who == _number else _others[who].team, table[i + 1], table[i + 2], table[i + 3]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3] or a[3] == b[3] and (a[5] > b[5] or a[5] == b[5] and a[0] < b[0]))
	return rows

func is_me(number: int) -> bool:
	return number == _number

## The kind of weapon on their robot, or -1.
func weapon_of(number: int) -> int:
	var robot: RCDesign = design if number == _number else _others.get(number, {}).get("design")
	return robot.weapon_type() if robot else -1

func is_alive(number: int) -> bool:
	var entry := _entry(number)
	return entry != null and entry.robot != null

func _on_match(is_over: bool, time_left: float, to_win: int, by_team: Vector2i, rows: PackedInt32Array) -> void:
	over = is_over
	left = time_left
	limit = to_win
	score = by_team
	table = rows

func _on_side_changed(number: int, to: int, start: Transform3D) -> void:
	if number == _number:
		team = to
		place = start
		turned = true
	elif _others.has(number):
		_others[number].team = to
		_others[number].place = start
	var entry := _entry(number)
	if not entry:
		return
	if entry.robot:
		if arena.fx.me == entry.robot:
			arena.fx.me = null
		entry.robot.free()
		entry.robot = null
	entry.team = to
	entry.place = start

# Their name, over their robot.
func _on_spawned(entry: RCArena.Entry) -> void:
	if not entry.named:
		return
	var label := Label3D.new()
	label.text = entry.named
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 30
	label.outline_size = 8
	label.modulate = Color(0.45, 0.75, 1.0) if entry.team == team else Color(1.0, 0.42, 0.35)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	entry.robot.add_label(label)

# --- Where everyone is ---

func _on_states(bytes: PackedByteArray) -> void:
	_quiet = 0.0
	var one := RCState.SIZE + 1
	for at in range(0, bytes.size() - one + 1, one):
		var other: Dictionary = _others.get(bytes[at], {})
		if other.has("entry"):
			var state := RCState.from_bytes(bytes.slice(at + 1, at + one))
			if state and state.epoch != other.get("stale", -1):
				other.entry.follow.add(state)

## Every physics step.
func step(delta: float, robot: RCRobot, controls: RCControls) -> void:
	_time += delta
	_fired = _fired or controls.firing
	_second = _second or controls.second
	_until_send = maxf(_until_send - delta, 0.0)
	if _until_send > 0.0001 or not robot or not _connected():
		return
	_until_send += 1.0 / RCLink.RATE
	var state := RCState.of(robot, controls, _time)
	state.epoch = _epoch
	state.firing = _fired
	state.second = _second
	state.reloads = _reloads
	_fired = false
	_second = false
	_link.send_state.rpc_id(1, state.to_bytes())

func reloaded() -> void:
	_reloads += 1

# --- Fighting ---

func _entry(number: int) -> RCArena.Entry:
	return mine if number == _number else _others.get(number, {}).get("entry")

func called(number: int) -> String:
	return named if number == _number else _others.get(number, {}).get("named", "")

## Tells the server what your shot hit. It works out for itself what that does.
func _on_claimed(type: int, from: Vector3, dir: Vector3, struck: Dictionary) -> void:
	var robot: RCRobot = struck.get("robot")
	if robot:
		for number: int in _others:
			var entry := _entry(number)
			if entry and entry.robot == robot:
				_link.claim.rpc_id(1, type, from, dir, number, entry.follow.shown())
				return
	elif type == RCGrid.Part.PLASMA:
		_link.claim.rpc_id(1, type, from, dir, -1, 0.0)

func _on_parts_changed(number: int, changes: PackedInt32Array) -> void:
	var entry := _entry(number)
	if entry and entry.robot:
		RCNano.show_mended(entry.robot, entry.robot.hear_changes(changes))

func _on_destroyed(number: int, by: int) -> void:
	var entry := _entry(number)
	if entry and entry.robot:
		entry.robot.hear_destroyed()
	_news.append(["%s destroyed %s" % [called(by), called(number)] if by >= 0 and called(by) else "%s was destroyed" % called(number), 6.0])
	if _news.size() > 5:
		_news.pop_front()
	_show_news()

func _on_back(number: int, epoch: int) -> void:
	var entry := _entry(number)
	if not entry:
		return
	if number == _number:
		_epoch = epoch
	else:
		entry.follow.forget()
		_others[number].stale = (epoch - 1) & 255
	if not entry.robot:
		arena.respawn(entry)

func _show_news() -> void:
	feed.text = "\n".join(_news.map(func(item: Array) -> String: return item[0]))

func _ready() -> void:
	feed.add_theme_font_size_override("font_size", 20)
	feed.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	feed.add_theme_constant_override("outline_size", 5)
	feed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE

# The server didn't believe where we said we were.
func _on_put_back(epoch: int, to: Transform3D) -> void:
	_epoch = epoch
	if arena and arena.fx.me:
		arena.fx.me.teleport(to)
