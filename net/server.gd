class_name RCServer
extends Node
## The server: the same test area and robots as the game, with no window, pictures or sound. Run it with server.bat, or
##   Godot --headless --path <this folder> res://net/server.tscn -- --port=8442 --bots=2
## The options can be in server.cfg instead: bots, port, players and password. The ones on the command line win.
## Each player's own computer moves their robot and fires its guns, so both answer at once. This checks they could have gone
## where they say, and passes it on; and it decides what every shot and beam does, by putting whoever was shot at back to where
## the shooter saw them. Bots are driven here.

const MOST_PLAYERS := 16 # bots included. server.cfg can ask for fewer
const TOP_SPEED := 60.0 # m/s: faster than anything can go, falling included
const LAG := 1.0 # seconds of that they can make up for at once after a bad moment on the line
const SHY := 5.0 # seconds someone can be connected without saying who they are
const REWIND := 0.6 # seconds back a shot can be at someone
const EMPTY := 60.0 # seconds with nobody in it before it closes, with --until-empty

class Player:
	var number := 0 # what everyone calls them
	var peer := 0 # 0 for a bot
	var named := ""
	var slot := 0 # their place in the line their team starts in
	var design: PackedInt32Array
	var entry: RCArena.Entry
	var bot: RCWanderer
	var epoch := 0
	var allowance := 0.0 # metres they can have moved by now
	var past: RCFollow # where they've been lately
	var shots := 0.0 # how many of their shots can have hit something by now
	var rails := 0 # rail shots they have left, as far as we know
	var reloading := 0.0
	var reloads := 0
	var news := PackedByteArray() # their state, if it hasn't been passed on yet

var arena: RCArena
var players: Array[Player] = []
var _link := RCLink.new()
var _peer := ENetMultiplayerPeer.new()
var _strangers := {} # peer -> seconds they've been connected without saying hello
var _next_number := 0
var _time := 0.0
var _until_send := 0.0
var _empty := 0.0
var _until_empty := false
var _most := MOST_PLAYERS
var _password := ""

func _ready() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.max_fps = 120 # the guns are worked out every frame
	var options := { "port": str(RCLink.PORT), "bots": "0", "players": str(MOST_PLAYERS), "password": "" }
	var file := RCLink.config()
	for option: String in options.keys():
		options[option] = str(file.get_value("server", option, options[option]))
	for option in OS.get_cmdline_user_args():
		var parts := option.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_until_empty = options.has("until-empty")
	_most = clampi(int(options.players), 1, MOST_PLAYERS)
	_password = options.password.left(RCLink.PASSWORD_LENGTH)
	var failed := _peer.create_server(int(options.port), MOST_PLAYERS + 4)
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
		_peer.get_peer(peer).set_timeout(0, 4000, 8000)) # a game that crashed is noticed within 8 s
	multiplayer.peer_disconnected.connect(_on_gone)
	_link.hello_heard.connect(_on_hello)
	_link.state_heard.connect(_on_state)
	_link.claim_heard.connect(_on_claim)

	arena = RCArena.new(RCTuning.new(), RCStage.new())
	add_child(arena)
	arena.spawned.connect(_on_spawned)
	arena.open(false)
	var robots := [RCArena._heavy_tank(), _smg_hover()]
	for i in clampi(int(options.bots), 0, _most - 1):
		var bot := _add(0, "Bot %d" % (i + 1), RCLink.pack(robots[i / 2 % robots.size()]))
		bot.bot = RCWanderer.new(bot.entry, arena)
	print("Bay 13 server: listening on UDP port %s, with %d bots, room for %d and %s" % [options.port, players.size(), _most, "a password" if _password else "no password"])

static func _smg_hover() -> RCDesign:
	var design := RCDesign.new()
	design.from_data(JSON.parse_string(FileAccess.get_file_as_string(RCBuilder.TEST_ROBOT)).parts)
	return design.connected()

# --- Who's here ---

func _on_hello(peer: int, version: int, named: String, numbers: PackedInt32Array, password: String) -> void:
	if not _strangers.has(peer):
		return # they're in already
	var why := ""
	var design: RCDesign
	if version != RCLink.VERSION:
		why = "The server has a different version of the game."
	elif _password and password != _password:
		why = "That isn't the server's password."
	elif players.size() >= _most:
		why = "The server is full."
	else:
		design = RCLink.unpack(numbers)
		if not design:
			why = "The server can't use that robot."
	_strangers.erase(peer)
	if why:
		print("Someone was turned away: %s" % why)
		_link.refuse.rpc_id(peer, why)
		_peer.get_peer(peer).peer_disconnect_later()
		return
	named = named.strip_escapes().strip_edges().left(RCLink.NAME_LENGTH)
	var player := _add(peer, named if named else "Player", RCLink.pack(design))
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
			if other.peer:
				_introduce(player, other.peer)
	print("%s joined: %d playing" % [player.named, players.filter(func(p: Player) -> bool: return p.peer != 0).size()])

func _introduce(who: Player, to: int) -> void:
	_link.add_player.rpc_id(to, who.number, who.named, who.entry.team, who.entry.place, who.design, who.peer == to)

func _add(peer: int, named: String, design: PackedInt32Array) -> Player:
	var player := Player.new()
	while players.any(func(p: Player) -> bool: return p.number == _next_number):
		_next_number = (_next_number + 1) & 255
	player.number = _next_number
	_next_number = (_next_number + 1) & 255 # not used again for a while: there may still be news about whoever had it
	player.peer = peer
	player.named = named
	player.design = design
	var sizes := [0, 0]
	for other in players:
		sizes[other.entry.team] += 1
	var team := RCArena.YOURS if sizes[RCArena.YOURS] <= sizes[RCArena.FOES] else RCArena.FOES
	while players.any(func(p: Player) -> bool: return p.entry.team == team and p.slot == player.slot):
		player.slot += 1
	player.entry = arena.join(RCLink.unpack(design), team, RCArena.start_of(team, player.slot), RCControls.new())
	if peer:
		player.entry.follow = RCFollow.new()
		player.entry.follow.smooth = false
		player.past = player.entry.follow
	else:
		player.past = RCFollow.new()
	players.append(player)
	_fit(player)
	return player

func _on_gone(peer: int) -> void:
	_strangers.erase(peer)
	for player in players:
		if player.peer == peer:
			players.erase(player)
			arena.leave(player.entry)
			for other in players:
				if other.peer:
					_link.remove_player.rpc_id(other.peer, player.number)
			print("%s left" % player.named)
			return

func _tell(message: Callable) -> void:
	for player in players:
		if player.peer:
			message.call(player.peer)

# --- Being destroyed, and coming back ---

# They have a new robot.
func _fit(player: Player) -> void:
	var robot := player.entry.robot
	player.allowance = TOP_SPEED * LAG
	player.reloading = 0.0
	player.rails = mini(robot.weapons.size(), RCWeapons.MAX_RAILS)
	player.shots = 1.0
	if player.peer:
		robot.guns.hit.connect(func(destroyed: bool) -> void: _link.count_hit.rpc_id(player.peer, destroyed))
		robot.shoved.connect(func(impulse: Vector3, offset: Vector3) -> void: _link.shove.rpc_id(player.peer, impulse, offset))
	robot.destroyed.connect(_on_destroyed.bind(player, robot))

func _on_destroyed(player: Player, robot: RCRobot) -> void:
	var by := -1
	for other in players:
		if is_instance_valid(robot.hurt_by) and other.entry.robot == robot.hurt_by:
			by = other.number
	player.news = PackedByteArray()
	_tell(func(peer: int) -> void: _link.destroy.rpc_id(peer, player.number, by))

func _on_spawned(entry: RCArena.Entry) -> void:
	for player in players: # not there yet the first time: _add does it
		if player.entry == entry:
			player.epoch = (player.epoch + 1) & 255
			player.past.forget()
			_fit(player)
			_tell(func(peer: int) -> void: _link.bring_back.rpc_id(peer, player.number, player.epoch))

# --- Shots ---

func _on_claim(peer: int, type: int, from: Vector3, dir: Vector3, number: int, seen: float) -> void:
	for player in players:
		if player.peer == peer:
			_judge(player, type, from, dir, number, seen)
			return

func _judge(player: Player, type: int, from: Vector3, dir: Vector3, number: int, seen: float) -> void:
	var robot := player.entry.robot
	if not robot or not robot.weapons or robot.weapons[0].block.type != type or type == RCGrid.Part.NANO:
		return
	if not from.is_finite() or not dir.is_finite() or not is_finite(seen) or dir.length_squared() < 0.5:
		return
	dir = dir.normalized()
	if player.shots < 1.0 or type == RCGrid.Part.RAIL and player.rails <= 0:
		return # faster than its guns can fire
	var away := from.distance_to(robot.middle())
	if away > (RCWeapons.REACH * 2.0 if type == RCGrid.Part.PLASMA else robot.extent + 5.0):
		return
	var struck := _strike(type, from, dir, number, seen)
	if not struck:
		return
	player.shots -= 1.0
	if type == RCGrid.Part.RAIL:
		player.rails -= 1
	robot.guns.report(arena.land(type, robot, from, struck.dir, struck))

# What the shot hits, with the one it was aimed at where the shooter saw them. Where it hits is moved along with them to now.
func _strike(type: int, from: Vector3, dir: Vector3, number: int, seen: float) -> Dictionary:
	var reach := 4.0 if type == RCGrid.Part.PLASMA else RCWeapons.REACH # a shell is already there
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
	if not robot or not robot.weapons:
		return
	var tune := arena.tune
	var guns := mini(robot.weapons.size(), 6)
	match robot.weapons[0].block.type:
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
	for player in players:
		if player.bot:
			player.bot.step(delta)
		_ready_guns(player, delta)
		player.allowance = minf(player.allowance + TOP_SPEED * delta, TOP_SPEED * LAG)
	arena.step(delta)
	_until_send -= delta
	if _until_send <= 0.0001:
		_until_send += 1.0 / RCLink.RATE
		_pass_on()
	for peer: int in _strangers.keys():
		_strangers[peer] += delta
		if _strangers[peer] > SHY:
			_strangers.erase(peer)
			_peer.disconnect_peer(peer)
	if _until_empty:
		_empty = 0.0 if players.any(func(p: Player) -> bool: return p.peer != 0) else _empty + delta
		if _empty > EMPTY:
			print("Nobody's here: closing")
			get_tree().quit()

func _pass_on() -> void:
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
	for player in players: # even if there's nothing to say: it's how they know we're still here
		if player.peer:
			_link.send_states.rpc_id(player.peer, states)

func _process(delta: float) -> void:
	arena.draw(delta)
	arena.act(delta)
