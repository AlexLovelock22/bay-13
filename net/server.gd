class_name RCServer
extends Node
## The server: the same test area and robots as the game, with no window, pictures or sound. Run it with server.bat, or
##   Godot --headless --path <this folder> res://net/server.tscn -- --port=8442 --fill=6
## The options can be in server.cfg instead: port, players, fill, kills and minutes. Or they can be in the environment, as
## BAY13_FILL and so on, which is how Docker sets them (docker/). Those win over the file, and the command line over both.
## Each player's own computer moves their robot and fires its guns, so both answer at once. This checks they could have gone
## where they say, and passes it on; and it decides what every shot and beam does, by putting whoever was shot at back to where
## the shooter saw them. Bots are driven here.
## It plays one team deathmatch after another: first to so many kills, or whoever's ahead when time is up. People come and go
## as they like. Bots make each team up to size, and anyone there's no room for waits in a queue.

const TEAM := 6 # the most on each side, bots included
const MOST_PLAYERS := TEAM * 2 # people. server.cfg can ask for fewer
const MOST_WAITING := 20
const RESULT := 12.0 # seconds between one round and the next
const HOLD := 5.0 # seconds at the start of a round before anyone can move or shoot. Each game holds its own player (net/client.gd)
const TELL_EVERY := 1.0 # seconds
const TOP_SPEED := 60.0 # m/s: faster than anything can go, falling included
const LAG := 1.0 # seconds of that they can make up for at once after a bad moment on the line
const SHY := 5.0 # seconds someone can be connected without saying who they are
const REWIND := 0.6 # seconds back a shot can be at someone
const SPOTTED := 45.0 # seconds the other team can see someone through walls, after they're hit or pointed out
const EMPTY := 60.0 # seconds with nobody in it before it closes, with --until-empty

class Player:
	var number := 0 # what everyone calls them
	var peer := 0 # 0 for a bot
	var named := ""
	var slot := 0 # their place in the line their team starts in
	var design: PackedInt32Array
	var tier := 1 # of their robot, and so of the tech points they're paid
	var entry: RCArena.Entry
	var bot: RCWanderer
	var kills := 0
	var deaths := 0
	var healed := 0.0
	var played := 0.0 # seconds of this round
	var work := 0.0 # damage and healing they've done in it, in whole robots
	var whole := 1.0 # how much of their robot there was when it was last looked at
	var spotted := 0.0 # seconds left of it
	var dealt := {} # number -> [how much damage they've done them, where], until they're told
	var epoch := 0
	var allowance := 0.0 # metres they can have moved by now
	var past: RCFollow # where they've been lately
	var shots := 0.0 # how many of their shots can have hit something by now
	var bites := 0.0 # and how many times their tesla blades can have
	var rails := 0 # rail shots they have left, as far as we know
	var reloading := 0.0
	var reloads := 0
	var news := PackedByteArray() # their state, if it hasn't been passed on yet

var arena: RCArena
var players: Array[Player] = []
var _link := RCLink.new()
var _bot_robots: Array[PackedInt32Array] = []
var _peer := ENetMultiplayerPeer.new()
var _strangers := {} # peer -> seconds they've been connected without saying hello
var _next_number := 0
var _time := 0.0
var _until_send := 0.0
var _empty := 0.0
var _until_empty := false
var _queue: Array[int] = [] # peers waiting for room, first come first served
var _called := {} # peer -> seconds since they were told there's room
var _fill := TEAM # how many each team is made up to with bots
var _limit := 20 # kills to win
var _minutes := 15.0
var _score := Vector2i.ZERO # by team
var _left := 0.0 # seconds of this round, or until the next
var _over := false
var _ran := 0.0 # seconds this round's been going
var _until_tell := 0.0
const SETTLED := 60.0 # seconds after joining: by then their game has loaded
var _most := MOST_PLAYERS
var asked := {} # options from whatever started it (tools/host.gd). The ones on the command line win

func _ready() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.max_fps = 120 # the guns are worked out every frame
	var options := { "port": str(RCLink.PORT), "players": str(MOST_PLAYERS), "fill": str(TEAM), "kills": "20", "minutes": "15" }
	var file := RCLink.config()
	for option: String in options.keys():
		options[option] = str(file.get_value("server", option, options[option]))
	options.merge(asked, true)
	for option: String in ["port", "players", "fill", "kills", "minutes"]:
		var said := OS.get_environment("BAY13_" + option.to_upper()).strip_edges()
		if said: # one that's left blank doesn't count
			options[option] = said
	for option in OS.get_cmdline_user_args():
		var parts := option.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_until_empty = options.has("until-empty")
	_most = clampi(int(options.players), 1, MOST_PLAYERS)
	_fill = clampi(int(options.fill), 0, TEAM)
	_limit = clampi(int(options.kills), 1, 9999)
	_minutes = clampf(float(options.minutes), 0.2, 600.0)
	var failed := _peer.create_server(int(options.port), MOST_PLAYERS + MOST_WAITING + 4)
	if failed:
		printerr("Couldn't open UDP port %s: %s. Is there a server running already?" % [options.port, error_string(failed)])
		set_process(false)
		set_physics_process(false)
		get_tree().quit(1)
		return
	get_tree().root.add_child.call_deferred(_link)
	(multiplayer as SceneMultiplayer).server_relay = false # players only ever talk to the server
	multiplayer.multiplayer_peer = _peer
	multiplayer.peer_connected.connect(func(peer: int) -> void:
		_strangers[peer] = 0.0
		_peer.get_peer(peer).set_timeout(0, RCLink.LOADING, RCLink.LOADING))
	multiplayer.peer_disconnected.connect(_on_gone)
	_link.hello_heard.connect(_on_hello)
	_link.state_heard.connect(_on_state)
	_link.claim_heard.connect(_on_claim)
	_link.spot_heard.connect(_on_spot)

	arena = RCArena.new(RCTuning.new(), RCStage.new(), RCModes.MAP)
	add_child(arena)
	arena.spawned.connect(_on_spawned)
	arena.open()
	_bot_robots = [RCLink.pack(RCArena._heavy_tank()), RCLink.pack(_smg_hover())]
	_begin_round()
	print("Bay 13 server: listening on UDP port %s. %dv%d with %s, first to %d or %s minutes, room for %d people" % [
		options.port, TEAM, TEAM, "bots up to %d a side" % _fill if _fill else "no bots", _limit, options.minutes, _most])

static func _smg_hover() -> RCDesign:
	var design := RCDesign.new()
	design.from_data(JSON.parse_string(FileAccess.get_file_as_string(RCBuilder.TEST_ROBOT)).parts)
	return design.connected()

# --- Who's here ---

func _on_hello(peer: int, version: int, named: String, numbers: PackedInt32Array) -> void:
	var called := _called.has(peer)
	if not called and not _strangers.has(peer):
		return # they're in already, or waiting
	var why := ""
	var design: RCDesign
	if version != RCLink.VERSION:
		why = "The server has a different version of the game."
	elif _queue.size() >= MOST_WAITING:
		why = "The server and its queue are full."
	else:
		design = RCLink.unpack(numbers)
		if not design:
			why = "The server can't use that robot."
	_strangers.erase(peer)
	_called.erase(peer)
	if why:
		print("Someone was turned away: %s" % why)
		_link.refuse.rpc_id(peer, why)
		_peer.get_peer(peer).peer_disconnect_later()
		_let_in()
		return
	if not called and (_queue or _people().size() + _called.size() >= _most):
		_queue.append(peer)
		_link.tell_queue.rpc_id(peer, _queue.size())
		print("Someone is waiting: %d in the queue" % _queue.size())
		return
	if not _people(): # it stopped when the last one left
		_begin_round()
	named = named.strip_escapes().strip_edges().left(RCLink.NAME_LENGTH)
	var team := _smaller_team()
	_make_room(team)
	var player := _add(peer, named if named else "Player", RCLink.pack(design), team)
	_introduce(player, peer) # they hear about themselves first
	for other in players:
		if other != player:
			_introduce(other, peer)
			if not other.entry.robot:
				_link.destroy.rpc_id(peer, other.number, -1)
			else:
				var changes := other.entry.robot.all_changes()
				if changes:
					_link.change_parts.rpc_id(peer, other.number, changes)
				if other.spotted > 0.0 and other.entry.team != team:
					_link.tell_spotted.rpc_id(peer, other.number, other.spotted)
			if other.peer:
				_introduce(player, other.peer)
	_until_tell = 0.0
	print("%s joined: %d playing" % [player.named, _people().size()])

func _introduce(who: Player, to: int) -> void:
	_link.add_player.rpc_id(to, who.number, who.named, who.entry.team, who.entry.place, who.design, who.peer == to)

func _add(peer: int, named: String, design: PackedInt32Array, team: int) -> Player:
	var player := Player.new()
	while players.any(func(p: Player) -> bool: return p.number == _next_number):
		_next_number = (_next_number + 1) & 255
	player.number = _next_number
	_next_number = (_next_number + 1) & 255 # not used again for a while: there may still be news about whoever had it
	player.peer = peer
	player.named = named
	player.design = design
	while players.any(func(p: Player) -> bool: return p.entry.team == team and p.slot == player.slot):
		player.slot += 1
	var robot := RCLink.unpack(design)
	player.tier = robot.tier()
	player.entry = arena.join(robot, team, RCArena.start_of(team, player.slot), RCControls.new())
	if peer:
		player.entry.follow = RCFollow.new()
		player.entry.follow.smooth = false
		player.past = player.entry.follow
		get_tree().create_timer(SETTLED).timeout.connect(func() -> void:
			if player in players:
				_peer.get_peer(peer).set_timeout(0, 4000, 8000)) # from now on, a game that crashed is noticed within 8 s
	else:
		player.past = RCFollow.new()
	players.append(player)
	_fit(player)
	return player

func _on_gone(peer: int) -> void:
	_strangers.erase(peer)
	_called.erase(peer)
	if peer in _queue:
		_queue.erase(peer)
		_tell_queue()
	for player in _people():
		if player.peer == peer:
			_remove(player)
			print("%s left: %d playing" % [player.named, _people().size()])
	_let_in()
	_add_bots()

func _remove(player: Player) -> void:
	players.erase(player)
	arena.leave(player.entry)
	_tell(func(to: int) -> void: _link.remove_player.rpc_id(to, player.number))

func _people() -> Array[Player]:
	return players.filter(func(p: Player) -> bool: return p.peer != 0)

func _on_team(team: int, people_only := false) -> Array[Player]:
	return players.filter(func(p: Player) -> bool: return p.entry.team == team and (p.peer != 0 or not people_only))

# The one with fewer people on it, or if they're the same the one that's behind.
func _smaller_team() -> int:
	var more := _on_team(RCArena.YOURS, true).size() - _on_team(RCArena.FOES, true).size()
	if more == 0:
		more = _score[RCArena.YOURS] - _score[RCArena.FOES]
	return RCArena.YOURS if more <= 0 else RCArena.FOES

# Takes a bot off a team if it's full: one that's destroyed, if there is one.
func _make_room(team: int) -> void:
	var bots := _on_team(team).filter(func(p: Player) -> bool: return p.bot != null)
	if _on_team(team).size() < maxi(_fill, 1) and _on_team(team).size() < TEAM or not bots:
		return
	for bot: Player in bots:
		if not bot.entry.robot:
			_remove(bot)
			return
	_remove(bots.back())

func _add_bots() -> void:
	for team in 2:
		while _on_team(team).size() < _fill:
			var i := 1
			while players.any(func(p: Player) -> bool: return p.named == "Bot %d" % i):
				i += 1
			var mates := _on_team(team).filter(func(p: Player) -> bool: return p.bot != null).size()
			var bot := _add(0, "Bot %d" % i, _bot_robots[mates % _bot_robots.size()], team)
			bot.bot = RCWanderer.new(bot.entry, arena)
			_tell(func(to: int) -> void: _introduce(bot, to))

# --- The queue ---

func _let_in() -> void:
	var before := _queue.size()
	while _queue and _people().size() + _called.size() < _most:
		var peer: int = _queue.pop_front()
		_called[peer] = 0.0
		_link.tell_queue.rpc_id(peer, 0)
	if _queue.size() != before:
		_tell_queue()

func _tell_queue() -> void:
	for i in _queue.size():
		_link.tell_queue.rpc_id(_queue[i], i + 1)

# --- Rounds ---

## Starts again from nothing, with the teams evened out: the best players of the last round take turns to be on each.
func _begin_round() -> void:
	_score = Vector2i.ZERO
	_left = _minutes * 60.0
	_ran = 0.0
	_over = false
	_until_tell = 0.0
	for player in players.duplicate():
		if player.bot:
			_remove(player)
	var people := _people()
	people.sort_custom(func(a: Player, b: Player) -> bool: return a.kills - a.deaths > b.kills - b.deaths)
	var slots := [0, 0]
	var first := randi() % 2
	for i in people.size():
		var player := people[i]
		player.kills = 0
		player.deaths = 0
		player.healed = 0.0
		player.played = 0.0
		player.work = 0.0
		var team := (first + (i + 1) / 2) % 2 # one, then two for the other side, then two...
		player.slot = slots[team]
		slots[team] += 1
		player.entry.team = team
		player.entry.place = RCArena.start_of(team, player.slot)
	for to in people: # they need to know their own side first, to know whose robots are enemies
		_link.tell_side.rpc_id(to.peer, to.number, to.entry.team, to.entry.place)
		for player in people:
			if player != to:
				_link.tell_side.rpc_id(to.peer, player.number, player.entry.team, player.entry.place)
	for player in people:
		if player.entry.robot:
			player.entry.robot.free()
			player.entry.robot = null
		player.news = PackedByteArray()
		arena.respawn(player.entry)
	_add_bots()

func _count_kill(player: Player, by: int) -> void:
	if _over:
		return
	player.deaths += 1
	if by < 0:
		return
	_score[1 - player.entry.team] += 1 # whoever it was may have left, but their team still gets it
	for other in players:
		if other.number == by:
			other.kills += 1
	_until_tell = 0.0
	if _score[1 - player.entry.team] >= _limit or _left <= 0.0: # with time up it was a draw, so that settles it
		_end_round()

func _end_round() -> void:
	_over = true
	_left = RESULT
	_until_tell = 0.0
	for player in players:
		if player.entry.robot:
			player.entry.robot.hurts = false
	_tell_pay()
	print("Round over: %d to %d" % [_score[RCArena.YOURS], _score[RCArena.FOES]])

func _keep_time(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	if _left <= 0.0:
		if _over:
			_begin_round()
		elif _score.x != _score.y:
			_end_round()
	_until_tell -= delta
	if _until_tell <= 0.0:
		_until_tell = TELL_EVERY
		var table := PackedInt32Array()
		for player in players:
			_count_healing(player)
			table.append_array([player.number, player.kills, player.deaths, roundi(player.healed)])
		_tell(func(to: int) -> void: _link.tell_match.rpc_id(to, _over, _left, _limit, _score, table))
		if not _over:
			_tell_pay()

func _count_healing(player: Player) -> void:
	if player.entry.robot and player.entry.robot.guns:
		player.healed += player.entry.robot.guns.healed
		player.entry.robot.guns.healed = 0.0
		player.work += player.entry.robot.guns.mended
		player.entry.robot.guns.mended = 0.0

# Whoever hurt a robot last is who did whatever's happened to it since it was last looked at, so this is done after every shot.
func _count_harm(player: Player, robot: RCRobot) -> void:
	var now := robot.wholeness()
	if now < player.whole and not _over:
		for other in players:
			if other.number == robot.hurt_by and other.entry.team != player.entry.team:
				other.work += player.whole - now
	player.whole = now

func _count_all_harm() -> void:
	for player in players:
		if player.entry.robot:
			_count_harm(player, player.entry.robot)

# What everyone's earned so far, or in all once the round's over.
func _tell_pay() -> void:
	for player in _people():
		_count_healing(player)
		var there := player.played >= _ran * RCPay.THERE
		var won := _score[player.entry.team] > _score[1 - player.entry.team]
		_link.wages.rpc_id(player.peer, RCPay.reckon(player.played, player.kills, player.work, there, won, _over, player.tier), _over)

func _tell(message: Callable) -> void:
	for player in players:
		if player.peer:
			message.call(player.peer)

# --- Being destroyed, and coming back ---

# They have a new robot.
func _fit(player: Player) -> void:
	var robot := player.entry.robot
	robot.number = player.number
	robot.hurts = not _over
	player.allowance = TOP_SPEED * LAG
	player.reloading = 0.0
	player.spotted = 0.0
	player.whole = 1.0
	player.rails = mini(robot.weapons.size(), RCWeapons.MAX_RAILS)
	player.shots = 1.0
	player.bites = 1.0
	if player.peer:
		robot.guns.hit.connect(func(destroyed: bool) -> void: _link.count_hit.rpc_id(player.peer, destroyed))
		robot.guns.dealt.connect(_note_damage.bind(player))
		robot.shoved.connect(func(impulse: Vector3, offset: Vector3) -> void: _link.shove.rpc_id(player.peer, impulse, offset))
	robot.wounded.connect(_spot.bind(player))
	robot.destroyed.connect(_on_destroyed.bind(player, robot))

func _note_damage(to: RCRobot, amount: float, place: Vector3, by: Player) -> void:
	var before: float = by.dealt[to.number][0] if by.dealt.has(to.number) else 0.0
	by.dealt[to.number] = [before + amount, place]

# All of it since the last time in one go, however many shots that was.
func _tell_damage() -> void:
	for player in _people():
		for number: int in player.dealt:
			_link.wounds.rpc_id(player.peer, number, player.dealt[number][0], player.dealt[number][1])
		player.dealt.clear()

func _on_destroyed(player: Player, robot: RCRobot) -> void:
	var by := robot.hurt_by
	_tell_damage() # while there's still a robot to show it on
	_count_healing(player)
	_count_harm(player, robot)
	player.news = PackedByteArray()
	_tell(func(peer: int) -> void: _link.destroy.rpc_id(peer, player.number, by))
	_count_kill(player, by)

func _on_spawned(entry: RCArena.Entry) -> void:
	for player in players: # not there yet the first time: _add does it
		if player.entry == entry:
			player.epoch = (player.epoch + 1) & 255
			player.past.forget()
			_fit(player)
			_tell(func(peer: int) -> void: _link.bring_back.rpc_id(peer, player.number, player.epoch))

# --- Spotting ---

func _on_spot(peer: int, number: int) -> void:
	var by := players.find_custom(func(p: Player) -> bool: return p.peer == peer)
	var at := players.find_custom(func(p: Player) -> bool: return p.number == number)
	if by < 0 or at < 0 or players[by].entry.team == players[at].entry.team or not players[by].entry.robot or not players[at].entry.robot:
		return
	var state := players[by].past.newest()
	if state and arena.in_view(state.view(), players[at].entry.robot, 0.2): # they're a little further on than where they were seen
		_spot(players[at])

func _spot(player: Player) -> void:
	if _over or player.spotted > SPOTTED - 1.0: # not again for every shot
		return
	player.spotted = SPOTTED
	for other in players:
		if other.peer and other.entry.team != player.entry.team:
			_link.tell_spotted.rpc_id(other.peer, player.number, SPOTTED)

# --- Shots ---

func _on_claim(peer: int, kind: int, from: Vector3, dir: Vector3, number: int, seen: float) -> void:
	for player in players:
		if player.peer == peer:
			_judge(player, kind, from, dir, number, seen)
			return

func _judge(player: Player, kind: int, from: Vector3, dir: Vector3, number: int, seen: float) -> void:
	var robot := player.entry.robot
	var type := RCTiers.part_of(kind)
	if not robot or type == RCGrid.Part.NANO:
		return
	var biting := RCGrid.is_blade(type)
	var used := robot.blades if biting else robot.weapons
	if not used or used[0].block.type != type or not robot.parts.any(func(b: RCGrid.Block) -> bool: return b.kind == kind):
		return
	if not from.is_finite() or not dir.is_finite() or not is_finite(seen) or dir.length_squared() < 0.5:
		return
	dir = dir.normalized()
	var cost := RCTiers.pace(kind) # shots are counted in the slowest SMG's
	if (player.bites if biting else player.shots) < cost or type == RCGrid.Part.RAIL and player.rails <= 0:
		return # faster than its guns can fire
	var away := from.distance_to(robot.middle())
	if away > (RCWeapons.REACH * 2.0 if type == RCGrid.Part.PLASMA else robot.extent + 5.0):
		return
	var struck := _strike(type, from, dir, number, seen)
	if not struck:
		return
	if biting:
		player.bites -= 1.0
	else:
		player.shots -= cost
	if type == RCGrid.Part.RAIL:
		player.rails -= 1
	robot.guns.report(arena.land(kind, robot, from, struck.dir, struck))
	_count_all_harm()

# What the shot hits, with the one it was aimed at where the shooter saw them. Where it hits is moved along with them to now.
func _strike(type: int, from: Vector3, dir: Vector3, number: int, seen: float) -> Dictionary:
	var reach := 4.0 if type == RCGrid.Part.PLASMA else RCBlades.REACH if type == RCGrid.Part.TESLA else RCWeapons.REACH # a shell is already there
	if number < 0:
		var wall := arena.trace(from, dir, reach, null)
		wall.dir = dir
		return wall if type == RCGrid.Part.PLASMA and wall.has("position") else {}
	for target in players:
		if target.number != number:
			continue
		var robot := target.entry.robot
		var newest := target.past.newest()
		if not robot or not newest or seen < newest.time - REWIND or seen > newest.time + 0.2:
			return {}
		var then := target.past.at_time(seen)
		if not then:
			return {}
		var now := robot.at
		robot.at = then.place
		var struck := robot.raycast(from, dir, reach)
		robot.at = now
		if not struck or not arena.clear(from, struck.position - dir * minf(0.3, struck.distance)):
			return {}
		var since := now * then.place.affine_inverse()
		struck.position = since * struck.position
		struck.dir = (since.basis * dir).normalized()
		return struck
	return {}

# How fast each kind of gun can hit things, with some in hand for when messages bunch up.
func _ready_guns(player: Player, delta: float) -> void:
	var robot := player.entry.robot
	if not robot:
		return
	var tune := arena.tune
	var blades := mini(robot.blades.size(), RCBlades.MOST)
	player.bites = minf(player.bites + blades / tune.tesla_gap * 1.05 * delta, blades + 1.0)
	var guns := mini(robot.weapons.size(), 6)
	match robot.weapons[0].block.type if guns else -1:
		RCGrid.Part.LASER:
			player.shots = minf(player.shots + guns / tune.laser_refire * 1.05 * delta, 2.0 + guns / tune.laser_refire * 0.5)
		RCGrid.Part.PLASMA:
			player.shots = minf(player.shots + guns / tune.plasma_refire * 1.05 * delta, guns * 2.0)
		RCGrid.Part.RAIL:
			player.shots = minf(player.shots + 1.05 / tune.rail_refire * delta, 2.0)
	if player.reloading > 0.0:
		player.reloading -= delta
		if player.reloading <= 0.0:
			player.rails = RCWeapons.MAX_RAILS

# --- Where they are ---

func _on_state(peer: int, bytes: PackedByteArray) -> void:
	for player in players:
		if player.peer == peer:
			var state := RCState.from_bytes(bytes)
			if state and state.epoch == player.epoch:
				_check(player, state, bytes)
			return

func _check(player: Player, state: RCState, bytes: PackedByteArray) -> void:
	if not player.entry.robot:
		return
	var follow := player.entry.follow
	var before := follow.newest()
	if before and state.time <= before.time:
		return
	var was := before.place if before else player.entry.robot.body.transform
	var moved := state.place.origin.distance_to(was.origin)
	var home := state.place.origin.distance_to(player.entry.place.origin) < 10.0 # falling off the edge puts you back there
	if not arena.contains(state.place.origin) or moved > player.allowance and not home:
		player.epoch = (player.epoch + 1) & 255
		_link.send_back.rpc_id(player.peer, player.epoch, was)
		print("%s was put back: they said they'd moved %.0f m" % [player.named, moved])
		return
	if not home:
		player.allowance -= moved
	follow.add(state)
	if state.reloads != player.reloads:
		player.reloads = state.reloads
		if player.reloading <= 0.0 and player.rails < RCWeapons.MAX_RAILS:
			player.reloading = arena.tune.rail_reload * 0.97
	player.news = bytes

func _physics_process(delta: float) -> void:
	_time += delta
	_keep_order(delta)
	if not _people(): # nobody to see it, so it can rest
		return
	_keep_time(delta)
	var going := not _over and (_left <= _minutes * 60.0 - HOLD)
	if going:
		_ran += delta
	for player in players:
		if going:
			player.played += delta
		if player.bot and (_over or going):
			player.bot.step(delta)
		_ready_guns(player, delta)
		player.spotted = maxf(player.spotted - delta, 0.0)
		player.allowance = minf(player.allowance + TOP_SPEED * delta, TOP_SPEED * LAG)
	arena.step(delta)
	_until_send -= delta
	if _until_send <= 0.0001:
		_until_send += 1.0 / RCLink.RATE
		_pass_on()

func _keep_order(delta: float) -> void:
	for waiting: Dictionary in [_strangers, _called]:
		for peer: int in waiting.keys():
			waiting[peer] += delta
			if waiting[peer] > SHY:
				waiting.erase(peer)
				_peer.disconnect_peer(peer)
				_let_in()
	if _until_empty:
		_empty = 0.0 if players.any(func(p: Player) -> bool: return p.peer != 0) else _empty + delta
		if _empty > EMPTY:
			print("Nobody's here: closing")
			get_tree().quit()

func _pass_on() -> void:
	_tell_damage()
	var states := PackedByteArray()
	for player in players:
		if player.entry.robot and player.entry.robot.changed:
			var changes := player.entry.robot.take_changes()
			_tell(func(peer: int) -> void: _link.change_parts.rpc_id(peer, player.number, changes))
		if player.bot and player.entry.robot:
			var state := RCState.of(player.entry.robot, player.entry.controls, _time)
			state.epoch = player.epoch
			player.past.add(state)
			player.news = state.to_bytes()
		if player.news:
			states.append(player.number)
			states.append_array(player.news)
			player.news = PackedByteArray()
	if not states: # with nobody else about. One byte that's no robot's, as Godot won't deliver an empty list
		states.append(0)
	for player in players: # even if there's nothing to say: it's how they know we're still here
		if player.peer:
			_link.send_states.rpc_id(player.peer, states)

func _process(delta: float) -> void:
	if not _people():
		return
	arena.draw(delta)
	arena.act(delta)
	_count_all_harm()
