class_name RCClient
extends Node
## This computer's end of a match on a server: gets into it, tells it where your robot is, and moves everyone else's.
## build/drive.gd does the rest, as in the test area.

const PATIENCE := 12.0 # seconds before giving up on getting in
const TRY_AGAIN := 1.5
const BLAME := 0.15 # seconds to wait before saying who hurt you: others are shown a little in the past, so their shots land here late
const WARN := 15.0 # seconds you're told about a restart for
const GOODBYE := 0.3 # seconds the line's kept open after saying you're leaving
const SILENCE := 5.0 # seconds without a word before the server's taken to be gone

signal begun ## You're in: team, place and design are set.
signal queued(position: int) ## You're in your tier's queue. 0: there is now, so set design to the robot to bring, and call come_in().
signal news_heard(news: PackedInt32Array) ## While you're in the queue (RCNews).
signal destroyed(number: int, by: int) ## By is -1 if it was nobody.
signal hurt(share: float, from: RCRobot) ## You lost this much of your robot, 0 to 1, to whoever that was. Null if it can't be told.
signal dealt(to: RCRobot, amount: float, place: Vector3) ## As RCWeapons.dealt: what your shots did.
signal tower_dealt(tower: RCCells, amount: float, where: Vector3) ## The same for a tower or a reactor.
signal round_begun
signal round_over
signal banked ## The server's put some pay into your account.
signal words_heard(number: int, everyone: bool, said: String) ## Somebody's said something. -1: the server has, to you.
signal warned ## The server's said when it's restarting: see notice().
signal ended(why: String) ## It couldn't get in, or it's over. Why is empty if you left yourself.

var named := ""
var design: RCDesign # yours, as the server has it
var team := 0
var place := Transform3D()
var inside := false
var mine: RCArena.Entry
var arena: RCArena: set = _set_arena
var waiting := false # in the queue
var turned := false # put on the other side, so facing the other way: whoever moves the camera sets it back
var hud := RCMatchHud.new(self)
# How the match stands, as the server last said. Score is by team.
var over := false
var left := 0.0 # seconds of this round, or until you're taken back to the hangar (build/drive.gd)
var limit := 0
var score := Vector2i.ZERO # with bases, how each one stands: see RCMatch.standing()
var bases := 0 # the tier the towers and bases are for, or 0 if there aren't any: it's a deathmatch
var _stand := PackedInt32Array() # and how they stood when we last heard
var table := PackedInt32Array() # four for each player: who, kills, deaths, health given
var pay := PackedInt32Array() # what you've earned this round (RCPay), as the server last said
var watching := false: set = _set_watching # a bot has your robot (net/spectator.gd), and
var watched := -1 # this is who you're following. -1: nobody
var following := -1 # and this is who you're shown while you wait to come back (net/kill_cam.gd)
var _unpaid := false # it isn't in your stash yet
var pass_ := "" ## Shows the server whose account you're playing as. "" if you aren't signed in.
var accounted := false ## It knows, and what you earn goes into that by itself.
var payless := false ## You're signed in, but this server doesn't know about accounts, so nothing's earned.
var met := {} ## number -> { named, team } of everyone you've played with who isn't a bot, even if they've left.
var reported := {} ## Those you've told the staff about.
var muted := {} ## And those you don't want to hear any more of in this match.
var restart_in := INF ## Seconds until the server restarts, if it's going to.
var _warned := 0.0 # seconds left of saying so
var stopped := false # it's all you'll get this round: a bot's had your robot for some of it
var spotted := {} # enemy's number -> seconds left of seeing them through walls
var _number := -1
var _whole_round := 0.0 # seconds in this one, if you were here when it began
var _hurts: Array[Array] = [] # [when, how much] each, until it's known who did it
var _strikes: Array[Array] = [] # [when, whose shot] each, those that landed on you
var _link := RCLink.new()
var returning := false ## You only want to get back into the match you lost the line to.
var _peer: ENetMultiplayerPeer
var _where := "" # as it was given
var _until_kept := 0.0 # seconds until RCWayBack's told again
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
	_where = address
	_address = address.strip_edges()
	if _address.count(":") == 1:
		_port = int(_address.get_slice(":", 1))
		_address = _address.get_slice(":", 0)
	get_tree().root.add_child(_link)
	_link.refused.connect(func(why: String) -> void:
		RCWayBack.drop()
		leave(why), CONNECT_DEFERRED)
	_link.player_joined.connect(_on_joined)
	_link.player_left.connect(_on_left)
	_link.states_heard.connect(_on_states)
	_link.put_back.connect(_on_put_back)
	_link.parts_changed.connect(_on_parts_changed)
	_link.robot_destroyed.connect(_on_destroyed)
	_link.robot_back.connect(_on_back)
	_link.hit_counted.connect(func(destroyed: bool, shielded: bool) -> void:
		if mine and mine.robot:
			mine.robot.guns.hit.emit(destroyed, shielded))
	_link.wounds_told.connect(func(number: int, amount: float, at: Vector3) -> void:
		if number < 0:
			if arena and -1 - number < arena.cells.size():
				tower_dealt.emit(arena.cells[-1 - number], amount, at)
			return
		var entry := _entry(number)
		if entry and entry.robot:
			dealt.emit(entry.robot, amount, at))
	_link.match_heard.connect(_on_match)
	_link.yards_heard.connect(_on_yards)
	_link.side_changed.connect(_on_side_changed)
	_link.spotted.connect(func(number: int, seconds: float) -> void: spotted[number] = seconds)
	_link.paid.connect(_on_paid)
	_link.account_told.connect(func(is_paid: bool) -> void:
		accounted = true
		if is_paid:
			banked.emit())
	_link.words_told.connect(func(number: int, everyone: bool, said: String) -> void:
		if not muted.has(number):
			words_heard.emit(number, everyone, said))
	_link.queue_heard.connect(func(position: int) -> void:
		waiting = position > 0
		_waited = 0.0
		queued.emit(position))
	_link.news_heard.connect(news_heard.emit)
	_link.restart_told.connect(func(seconds: float) -> void:
		restart_in = seconds if seconds >= 0.0 else INF
		_warned = WARN
		warned.emit())
	_link.shoved.connect(func(impulse: Vector3, offset: Vector3) -> void:
		if mine and mine.robot:
			mine.robot.body.apply_impulse(impulse, offset))
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.server_disconnected.connect(_lose, CONNECT_DEFERRED)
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

## Whether the server's on this computer.
func is_near() -> bool:
	return _address in ["127.0.0.1", "localhost"]

func _connected() -> bool:
	return _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _on_connected() -> void:
	_peer.get_peer(1).set_timeout(0, RCLink.LOADING, RCLink.LOADING) # once inside, SILENCE is much sooner
	come_in()

func come_in() -> void:
	if pass_:
		_link.your_pass.rpc_id(1, pass_)
		pass_ = ""
	if returning:
		_link.your_seat.rpc_id(1, true)
	_link.say_hello.rpc_id(1, RCLink.VERSION, named, RCLink.pack(design))

func _process(delta: float) -> void:
	while _hurts and _time_now() - _hurts[0][0] > BLAME:
		var blow: Array = _hurts.pop_front()
		if mine and mine.robot:
			hurt.emit(blow[1], _who_hurt_you())
	left = maxf(left - delta, 0.0)
	restart_in = maxf(restart_in - delta, 0.0)
	_warned -= delta
	for number: int in spotted.keys():
		spotted[number] -= delta
		if spotted[number] <= 0.0:
			spotted.erase(number)
	if inside:
		_quiet += minf(delta, 0.1) # however long this computer stalls, that's not the server's doing
		if _quiet > SILENCE:
			_lose()
			return
		_until_kept -= delta
		if _until_kept <= 0.0 and accounted:
			_until_kept = RCWayBack.EVERY
			if over:
				RCWayBack.drop()
			else:
				RCWayBack.keep(_where)
	if inside or _over or waiting or not _address: # it hasn't been told where to go yet
		return
	_waited += delta
	_tried += delta
	if _waited > PATIENCE:
		leave("No answer from %s." % _address)
	elif _tried > TRY_AGAIN and not _connected(): # it may still be starting
		_try()

# Not your doing, so there may be a way back.
func _lose() -> void:
	if _over:
		return
	if inside and accounted and not over:
		RCWayBack.keep(_where)
	_finish("The server's restarting. Try again in a few minutes." if restart_in <= 0.0 else "Lost the server.")

func leave(why := "") -> void:
	if _over:
		return
	if inside:
		RCWayBack.drop()
		if _connected():
			_link.your_seat.rpc_id(1, false)
			_peer.host.flush()
			var line := _peer # hanging up in the same breath, it wouldn't be heard
			get_tree().create_timer(GOODBYE).timeout.connect(func() -> void: line.close())
			_peer = null
	_finish(why)

func _finish(why: String) -> void:
	_over = true
	inside = false
	_bank()
	if _peer:
		_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _link.get_parent():
		_link.get_parent().remove_child(_link)
	_link.queue_free()
	hud.queue_free()
	ended.emit(why)
	queue_free()

# However it ends, even if the game's closed, what's been earned is kept.
func _exit_tree() -> void:
	_bank()

func _on_paid(what: PackedInt32Array, final: bool) -> void:
	if what.size() != RCPay.SIZE or what[RCPay.TIER] < 1 or what[RCPay.TIER] > RCTiers.COUNT:
		return
	payless = RCPlayer.is_signed_in() and not accounted
	if payless:
		return
	if not stopped:
		pay = what
		_unpaid = true
	if final:
		_bank()

func _set_watching(on: bool) -> void:
	watching = on
	stopped = stopped or on
	if inside and _connected():
		_link.your_rest.rpc_id(1, on)

# Puts it in your stash, once, unless the server sees to that.
func _bank() -> void:
	if not _unpaid:
		return
	_unpaid = false
	var bolts := RCPay.bolts(pay)
	if not accounted and (bolts or pay[RCPay.POINTS]):
		RCStash.give(RCPay.tech(pay), bolts, pay[RCPay.POINTS] > 0, pay[RCPay.WON] > 0)

## What to say about the server restarting, or "". It's said for a while each time it's told, and all through the last minute.
func notice() -> String:
	if restart_in > 60.0 and _warned <= 0.0 or over:
		return ""
	if restart_in == INF:
		return "The server isn't restarting after all"
	if restart_in <= 0.0:
		return "The server's restarting now"
	var time := "%d minutes" % ceili(restart_in / 60.0) if restart_in > 90.0 else "%d seconds" % ceili(restart_in)
	return "The server restarts in %s. Matches end then, and you're paid for this one" % time

func report(number: int, reason: int) -> void:
	reported[number] = true
	if _connected():
		_link.your_word.rpc_id(1, number, reason)

## To everyone in the match, or only your team. You hear it like everybody else.
func say(everyone: bool, said: String) -> void:
	if _connected():
		_link.your_words.rpc_id(1, everyone, said)

func robots() -> int:
	return _others.size() + 1

func ping() -> int:
	return roundi(_peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if _connected() else 0

# --- Who's here ---

func _on_joined(number: int, as_name: String, their_team: int, their_place: Transform3D, numbers: PackedInt32Array, yours: bool, person: bool) -> void:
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
	met.erase(number)
	muted.erase(number)
	reported.erase(number) # it may have been somebody else's
	if person:
		met[number] = { named = as_name, team = their_team }
	var other := { "named": as_name, "team": their_team, "place": their_place, "design": robot }
	_others[number] = other
	if arena:
		_bring_in(other)

func _set_arena(to: RCArena) -> void:
	arena = to
	if bases:
		arena.put_towers(bases)
		arena.put_bases(bases, false)
		_stand_up(true)
	arena.claimed.connect(_on_claimed)
	arena.struck_you.connect(func(shooter: RCRobot) -> void:
		_strikes.append([_time_now(), shooter])
		if _strikes.size() > 40:
			_strikes.pop_front())
	for other: Dictionary in _others.values():
		_bring_in(other)

## What's being played: one of RCModes.LIST.
func mode() -> Dictionary:
	return RCModes.called("arena" if bases else "deathmatch")

func _on_yards(tier: int, fresh: bool, numbers: PackedInt32Array) -> void:
	bases = clampi(tier, 1, RCTiers.COUNT)
	_stand = numbers
	if arena:
		_stand_up(fresh)

func _stand_up(fresh: bool) -> void:
	var at := 0
	for one in arena.cells:
		var long := one.told_long()
		one.hear(_stand.slice(at, at + long), fresh)
		at += long

func _bring_in(other: Dictionary) -> void:
	other.entry = arena.join(other.design, other.team, other.place, RCControls.new())
	other.entry.follow = RCFollow.new()

func _on_left(number: int) -> void:
	spotted.erase(number)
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

func is_here(number: int) -> bool:
	return number == _number or _others.has(number)

## The robot the screen's about: yours, or the one you're watching. Null if it's destroyed, or there isn't one.
func beside() -> RCRobot:
	var entry := _entry(watched) if watching else mine if following < 0 else _entry(following)
	return entry.robot if entry else null

## The kind of weapon on their robot, or -1.
func weapon_of(number: int) -> int:
	var robot: RCDesign = design if number == _number else _others.get(number, {}).get("design")
	return robot.weapon_type() if robot else -1

func is_alive(number: int) -> bool:
	var entry := _entry(number)
	return entry != null and entry.robot != null

func _on_match(is_over: bool, time_left: float, to_win: int, by_team: Vector2i, rows: PackedInt32Array) -> void:
	var began := not is_over and (over or not limit)
	var ends := is_over and not over and limit > 0
	over = is_over
	left = time_left
	limit = to_win
	score = by_team
	table = rows
	if began:
		var whole := ceilf(time_left / 60.0) * 60.0 # a round's a number of minutes, so this says if it's only just begun
		stopped = watching
		if stopped:
			pay = PackedInt32Array() # the last round's
		_whole_round = whole if whole - time_left < RCServer.HOLD and score.x == score.y else 0.0
		round_begun.emit()
	elif ends:
		round_over.emit()

## Seconds until the round starts: nobody can move or shoot before that. 0 once it has.
func until_start() -> float:
	return clampf(left - (_whole_round - RCServer.HOLD), 0.0, RCServer.HOLD) if _whole_round and not over else 0.0

func is_held() -> bool:
	return until_start() > 0.0

## Every robot there is right now: [number, team, robot] each.
func everyone() -> Array[Array]:
	var list: Array[Array] = []
	if mine and mine.robot:
		list.append([_number, team, mine.robot])
	for number: int in _others:
		var entry := _entry(number)
		if entry and entry.robot:
			list.append([number, _others[number].team, entry.robot])
	return list

## All the lists on screen show of each player besides the scores: when it's different, they need drawing again.
func lineup() -> Array:
	var list := [watching, watched, _number, named, team, weapon_of(_number), is_alive(_number)]
	for number: int in _others:
		list.append_array([number, _others[number].named, _others[number].team, weapon_of(number), is_alive(number)])
	return list

func team_of(number: int) -> int:
	return team if number == _number else _others.get(number, {}).get("team", -1)

func _on_side_changed(number: int, to: int, start: Transform3D) -> void:
	spotted.erase(number)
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

## The enemy nearest the middle of the view, if there's one there to be seen: your whole team can see them through walls for a while.
## False if there wasn't.
func spot(camera: Camera3D) -> bool:
	var best := -1
	var nearest := deg_to_rad(camera.fov) * 0.05
	for who in everyone():
		if who[1] != team and arena.in_view(camera.global_transform, who[2], nearest):
			nearest = RCArena.off_centre(camera.global_transform, who[2])
			best = who[0]
	if best >= 0:
		_link.try_spot.rpc_id(1, best)
	return best >= 0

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
	return named + (" (bot)" if watching else "") if number == _number else _others.get(number, {}).get("named", "")

## Tells the server what your shot hit. It works out for itself what that does.
func _on_claimed(kind: int, from: Vector3, dir: Vector3, struck: Dictionary) -> void:
	var robot: RCRobot = struck.get("robot")
	if robot:
		for number: int in _others:
			var entry := _entry(number)
			if entry and entry.robot == robot:
				_link.claim.rpc_id(1, kind, from, dir, number, entry.follow.shown(), struck.block.cell)
				return
	elif struck.has("tower") or RCTiers.part_of(kind) == RCGrid.Part.PLASMA:
		_link.claim.rpc_id(1, kind, from, dir, -1, 0.0, Vector3i.ZERO)

func _on_parts_changed(number: int, changes: PackedInt32Array) -> void:
	var entry := _entry(number)
	if entry and entry.robot:
		var before := entry.robot.wholeness()
		RCNano.show_mended(entry.robot, entry.robot.hear_changes(changes))
		if number == _number and entry.robot.wholeness() < before - 0.002: # a shield can be a hair further on here than there
			_hurts.append([_time_now(), before - entry.robot.wholeness()])

func _on_destroyed(number: int, by: int) -> void:
	spotted.erase(number)
	var entry := _entry(number)
	if entry and entry.robot:
		entry.robot.hear_destroyed()
	if number == _number:
		_hurts.clear()
		_strikes.clear()
	destroyed.emit(number, by)

# The server only says what you lost, so this works out whose shot it was: one that's just been seen to land on you, or else
# whoever's shooting most nearly your way.
func _who_hurt_you() -> RCRobot:
	var now := _time_now()
	for i in range(_strikes.size() - 1, -1, -1):
		if now - _strikes[i][0] < BLAME * 3.0 and is_instance_valid(_strikes[i][1]):
			return _strikes[i][1]
	var who: RCRobot
	var nearest := 0.25 # radians
	for other: Dictionary in _others.values():
		var entry: RCArena.Entry = other.get("entry")
		if entry and entry.robot and other.team != team and entry.controls.firing:
			var off := (-entry.controls.view.basis.z).angle_to(mine.robot.middle() - entry.controls.view.origin)
			if off < nearest:
				nearest = off
				who = entry.robot
	return who

static func _time_now() -> float:
	return Time.get_ticks_msec() / 1000.0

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

# The server didn't believe where we said we were.
func _on_put_back(epoch: int, to: Transform3D) -> void:
	_epoch = epoch
	if arena and arena.fx.me:
		arena.fx.me.teleport(to)
