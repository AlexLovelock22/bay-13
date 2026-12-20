class_name RCLink
extends Node
## Everything the game and the server say to each other. Both have one of these, in the same place in their trees (at the
## top, named Link), and hear the other's messages as its signals.
## The server believes nothing it's told without checking it first (net/server.gd).

const VERSION := 3 # goes up whenever what's said changes: a game and a server with different ones can't play together
const PORT := 8442 # UDP
const RATE := 60.0 # times a second each robot's state is sent
const NAME_LENGTH := 20
const PASSWORD_LENGTH := 64

signal hello_heard(peer: int, version: int, named: String, design: PackedInt32Array, password: String)
signal state_heard(peer: int, state: PackedByteArray)
signal claim_heard(peer: int, type: int, from: Vector3, dir: Vector3, number: int, seen: float)
signal refused(why: String)
signal player_joined(number: int, named: String, team: int, place: Transform3D, design: PackedInt32Array, yours: bool)
signal player_left(number: int)
signal states_heard(states: PackedByteArray)
signal put_back(epoch: int, place: Transform3D)
signal parts_changed(number: int, changes: PackedInt32Array)
signal robot_destroyed(number: int, by: int)
signal robot_back(number: int, epoch: int)
signal hit_counted(destroyed: bool)
signal shoved(impulse: Vector3, offset: Vector3)

func _init() -> void:
	name = "Link"

## The settings in server.cfg, which is next to the program, or in the project's folder while it's run from Godot.
## Empty if there isn't one.
static func config() -> ConfigFile:
	var folder := OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://")
	var file := ConfigFile.new()
	var path := folder.path_join("server.cfg")
	if FileAccess.file_exists(path) and file.load(path) != OK:
		printerr("Can't read %s, so it isn't used." % path)
		file.clear()
	return file

# --- From the game to the server ---

@rpc("any_peer", "call_remote", "reliable")
func say_hello(version: int, named: String, design: PackedInt32Array, password := "") -> void:
	if multiplayer.is_server():
		hello_heard.emit(multiplayer.get_remote_sender_id(), version, named, design, password)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func send_state(state: PackedByteArray) -> void:
	if multiplayer.is_server():
		state_heard.emit(multiplayer.get_remote_sender_id(), state)

## My shot hit something. Number is whose robot, or -1 for something else, and seen is the moment it was being shown at here
## (by the clock its states came with), so the server can put it back there to see for itself.
@rpc("any_peer", "call_remote", "reliable")
func claim(type: int, from: Vector3, dir: Vector3, number: int, seen: float) -> void:
	if multiplayer.is_server():
		claim_heard.emit(multiplayer.get_remote_sender_id(), type, from, dir, number, seen)

# --- From the server to the game ---

@rpc("authority", "call_remote", "reliable")
func refuse(why: String) -> void:
	refused.emit(why)

@rpc("authority", "call_remote", "reliable")
func add_player(number: int, named: String, team: int, place: Transform3D, design: PackedInt32Array, yours: bool) -> void:
	player_joined.emit(number, named, team, place, design, yours)

@rpc("authority", "call_remote", "reliable")
func remove_player(number: int) -> void:
	player_left.emit(number)

## Each player's number, then their state, one after another.
@rpc("authority", "call_remote", "unreliable_ordered", 1)
func send_states(states: PackedByteArray) -> void:
	states_heard.emit(states)

@rpc("authority", "call_remote", "reliable")
func send_back(epoch: int, place: Transform3D) -> void:
	put_back.emit(epoch, place)

## See RCRobot.take_changes().
@rpc("authority", "call_remote", "reliable")
func change_parts(number: int, changes: PackedInt32Array) -> void:
	parts_changed.emit(number, changes)

## By is -1 if it was nobody.
@rpc("authority", "call_remote", "reliable")
func destroy(number: int, by: int) -> void:
	robot_destroyed.emit(number, by)

@rpc("authority", "call_remote", "reliable")
func bring_back(number: int, epoch: int) -> void:
	robot_back.emit(number, epoch)

## Your shot hurt someone.
@rpc("authority", "call_remote", "reliable")
func count_hit(destroyed: bool) -> void:
	hit_counted.emit(destroyed)

## A shot pushed your robot, which only your own computer moves.
@rpc("authority", "call_remote", "reliable")
func shove(impulse: Vector3, offset: Vector3) -> void:
	shoved.emit(impulse, offset)

# --- Robots, as plain numbers ---

static func pack(design: RCDesign) -> PackedInt32Array:
	var numbers := PackedInt32Array()
	for row: Array in design.to_data():
		numbers.append_array(PackedInt32Array(row))
	return numbers

## Only what could really have been built: RCDesign drops anything that breaks its rules. Null if that leaves no pilot seat.
static func unpack(numbers: PackedInt32Array) -> RCDesign:
	if numbers.size() < 7 or numbers.size() > 1 + 6 * RCGrid.MAX_BLOCKS or numbers.size() % 6 != 1:
		return null
	var rows := [[numbers[0]]]
	for i in range(1, numbers.size(), 6):
		rows.append(Array(numbers.slice(i, i + 6)))
	var design := RCDesign.new()
	design.from_data(rows)
	return design.connected() if design.seat else null
