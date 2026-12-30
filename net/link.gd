class_name RCLink
extends Node
## Everything the game and the server say to each other. Both have one of these, in the same place in their trees (at the
## top, named Link), and hear the other's messages as its signals.
## The server believes nothing it's told without checking it first (net/server.gd).

const VERSION := 17 # goes up whenever what's said changes, or the map does: a game and a server with different ones can't play together
const PORT := 8442 # UDP
const USUAL := "mc.sconch.cc:8442" # the server PLAY joins, unless a server.cfg says otherwise
const LOADING := 30000 # ms the other side can say nothing: a game stops dead while it loads the map, longest the first time ever
const RATE := 60.0 # times a second each robot's state is sent
const NAME_LENGTH := 32

signal hello_heard(peer: int, version: int, named: String, design: PackedInt32Array)
signal state_heard(peer: int, state: PackedByteArray)
signal claim_heard(peer: int, kind: int, from: Vector3, dir: Vector3, number: int, seen: float, part: Vector3i)
signal refused(why: String)
signal player_joined(number: int, named: String, team: int, place: Transform3D, design: PackedInt32Array, yours: bool, person: bool)
signal player_left(number: int)
signal states_heard(states: PackedByteArray)
signal put_back(epoch: int, place: Transform3D)
signal parts_changed(number: int, changes: PackedInt32Array)
signal robot_destroyed(number: int, by: int)
signal robot_back(number: int, epoch: int)
signal hit_counted(destroyed: bool, shielded: bool)
signal shoved(impulse: Vector3, offset: Vector3)
signal match_heard(over: bool, left: float, limit: int, score: Vector2i, table: PackedInt32Array)
signal queue_heard(place: int)
signal spot_heard(peer: int, number: int)
signal spotted(number: int, left: float)
signal side_changed(number: int, team: int, place: Transform3D)
signal paid(pay: PackedInt32Array, final: bool)
signal wounds_told(number: int, amount: float, place: Vector3)
signal watch_heard(peer: int, version: int)
signal news_heard(news: PackedInt32Array)
signal pass_heard(peer: int, pass_: String)
signal rest_heard(peer: int, on: bool)
signal seat_heard(peer: int, wanted: bool)
signal word_heard(peer: int, number: int, reason: int)
signal words_heard(peer: int, everyone: bool, said: String)
signal words_told(number: int, everyone: bool, said: String)
signal restart_told(left: float)
signal account_told(is_paid: bool)
signal yards_heard(tier: int, fresh: bool, numbers: PackedInt32Array)

func _init() -> void:
	name = "Link"

## The settings in server.cfg, which is next to the program. Run from Godot, it's the one in the project's folder, or else the
## last game that was packaged. Empty if there isn't one.
static func config() -> ConfigFile:
	var folder := OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://")
	var file := ConfigFile.new()
	var path := folder.path_join("server.cfg")
	if not OS.has_feature("template") and not FileAccess.file_exists(path):
		path = folder.path_join("builds/Bay13/server.cfg")
	if FileAccess.file_exists(path) and file.load(path) != OK:
		printerr("Can't read %s, so it isn't used." % path)
		file.clear()
	return file

# --- From the game to the server ---

@rpc("any_peer", "call_remote", "reliable")
func say_hello(version: int, named: String, design: PackedInt32Array) -> void:
	if multiplayer.is_server():
		hello_heard.emit(multiplayer.get_remote_sender_id(), version, named, design)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func send_state(state: PackedByteArray) -> void:
	if multiplayer.is_server():
		state_heard.emit(multiplayer.get_remote_sender_id(), state)

## My shot hit something. Kind is the gun's part and tier, number is whose robot, or -1 for something else, and seen is the moment it was being shown at here
## (by the clock its states came with), so the server can put it back there to see for itself.
## Part is the cell of what it hit on that robot, as guns and legs aren't in quite the same place there (RCMovingHits).
@rpc("any_peer", "call_remote", "reliable")
func claim(kind: int, from: Vector3, dir: Vector3, number: int, seen: float, part: Vector3i) -> void:
	if multiplayer.is_server():
		claim_heard.emit(multiplayer.get_remote_sender_id(), kind, from, dir, number, seen, part)

# --- From the server to the game ---

@rpc("authority", "call_remote", "reliable")
func refuse(why: String) -> void:
	refused.emit(why)

@rpc("authority", "call_remote", "reliable")
func add_player(number: int, named: String, team: int, place: Transform3D, design: PackedInt32Array, yours: bool, person: bool) -> void:
	player_joined.emit(number, named, team, place, design, yours, person)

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

## Your shot hurt someone, or their shield took it.
@rpc("authority", "call_remote", "reliable")
func count_hit(destroyed: bool, shielded: bool) -> void:
	hit_counted.emit(destroyed, shielded)

## A shot pushed your robot, which only your own computer moves.
@rpc("authority", "call_remote", "reliable")
func shove(impulse: Vector3, offset: Vector3) -> void:
	shoved.emit(impulse, offset)

# New messages' names must come after all the old ones' in the alphabet: that's how they're numbered, and it lets an old game
# understand "refuse", so it can be told it's out of date.

## How the match stands. Score is by team, and table is four numbers for each player: who, kills, deaths and health given.
@rpc("authority", "call_remote", "reliable")
func tell_match(over: bool, left: float, limit: int, score: Vector2i, table: PackedInt32Array) -> void:
	match_heard.emit(over, left, limit, score, table)

## Their place in their tier's queue, from 1. 0 is come in: say hello again, with the robot they have now. They can say it while they wait, too, if
## their robot's tier has changed.
@rpc("authority", "call_remote", "reliable")
func tell_queue(place: int) -> void:
	queue_heard.emit(place)

## A new round: which team someone's on now and where they start. Their old robot goes, and bring_back follows.
@rpc("authority", "call_remote", "reliable")
func tell_side(number: int, team: int, place: Transform3D) -> void:
	side_changed.emit(number, team, place)

## An enemy your team can see through walls for this many seconds, however they were spotted.
@rpc("authority", "call_remote", "reliable")
func tell_spotted(number: int, left: float) -> void:
	spotted.emit(number, left)

## The other way: I'm looking at this enemy, and want my team to know where they are.
@rpc("any_peer", "call_remote", "reliable")
func try_spot(number: int) -> void:
	if multiplayer.is_server():
		spot_heard.emit(multiplayer.get_remote_sender_id(), number)

## What you've earned in this round (RCPay). Final is when it's over: until then it's what you'd keep if you left now.
@rpc("authority", "call_remote", "reliable")
func wages(pay: PackedInt32Array, final: bool) -> void:
	paid.emit(pay, final)

## How much health your shots have just taken off someone, and which part lost most: where it is on their robot. Below 0 it's a tower or reactor:
## -1 is the first of RCArena.cells, and where is in the world.
@rpc("authority", "call_remote", "reliable")
func wounds(number: int, amount: float, place: Vector3) -> void:
	wounds_told.emit(number, amount, place)

## The other way: I'm not playing, but I'd like the news.
@rpc("any_peer", "call_remote", "reliable")
func yard_watch(version: int) -> void:
	if multiplayer.is_server():
		watch_heard.emit(multiplayer.get_remote_sender_id(), version)

## How many are in each tier's queue and matches (RCNews), for anyone who isn't playing.
@rpc("authority", "call_remote", "reliable")
func yard_news(news: PackedInt32Array) -> void:
	news_heard.emit(news)

## Where there are towers and bases: which tier they're for, and how each one stands (RCCells.told), one after another in RCArena.cells' order.
## Fresh is when that isn't news: a new round, or you've only just joined. Then it comes before anything else, so you know what you're in for.
@rpc("authority", "call_remote", "reliable")
func yards_held(tier: int, fresh: bool, numbers: PackedInt32Array) -> void:
	yards_heard.emit(tier, fresh, numbers)

## You're playing as your account, so what you earn goes into it by itself. Paid is when some just has.
@rpc("authority", "call_remote", "reliable")
func your_account(is_paid: bool) -> void:
	account_told.emit(is_paid)

## The other way, before the first hello: what shows whose account I'm playing as (build/account.gd). It works once.
@rpc("any_peer", "call_remote", "reliable")
func your_pass(pass_: String) -> void:
	if multiplayer.is_server():
		pass_heard.emit(multiplayer.get_remote_sender_id(), pass_)

## The other way: a bot has my robot now, or I've got it back. That round pays no more.
@rpc("any_peer", "call_remote", "reliable")
func your_rest(on: bool) -> void:
	if multiplayer.is_server():
		rest_heard.emit(multiplayer.get_remote_sender_id(), on)

## The other way: before the first hello, that I only want to get back into the match I lost the line to. During one, not wanted: I'm leaving, so
## don't keep my place.
@rpc("any_peer", "call_remote", "reliable")
func your_seat(wanted: bool) -> void:
	if multiplayer.is_server():
		seat_heard.emit(multiplayer.get_remote_sender_id(), wanted)

## The server's restarting in this many seconds, and matches end then. Below 0, it isn't any more.
@rpc("authority", "call_remote", "reliable")
func your_server(left: float) -> void:
	restart_told.emit(left)

## The other way: somebody should have a look at this player. Reason is one of RCComplaint.REASONS.
@rpc("any_peer", "call_remote", "reliable")
func your_word(number: int, reason: int) -> void:
	if multiplayer.is_server():
		word_heard.emit(multiplayer.get_remote_sender_id(), number, reason)

## The other way: something to say, to everyone in the match or only my team.
@rpc("any_peer", "call_remote", "reliable")
func your_words(everyone: bool, said: String) -> void:
	if multiplayer.is_server():
		words_heard.emit(multiplayer.get_remote_sender_id(), everyone, said)

## Somebody's said that. Number -1 is the server itself: it's why yours weren't passed on.
@rpc("authority", "call_remote", "reliable")
func yours_to_hear(number: int, everyone: bool, said: String) -> void:
	words_told.emit(number, everyone, said)

# --- Robots, as plain numbers ---

static func pack(design: RCDesign) -> PackedInt32Array:
	var numbers := PackedInt32Array([design.lift, design.slide.x, design.slide.y])
	for row: Array in design.to_data().slice(1):
		numbers.append_array(PackedInt32Array(row))
	return numbers

## Only what could really have been built: RCDesign drops anything that breaks its rules. Null if that leaves no pilot seat.
static func unpack(numbers: PackedInt32Array) -> RCDesign:
	if numbers.size() < 9 or numbers.size() > 3 + 6 * RCGrid.MAX_BLOCKS or numbers.size() % 6 != 3:
		return null
	var rows := [Array(numbers.slice(0, 3))]
	for i in range(3, numbers.size(), 6):
		rows.append(Array(numbers.slice(i, i + 6)))
	var design := RCDesign.new()
	design.from_data(rows)
	return design.connected() if design.seat else null
