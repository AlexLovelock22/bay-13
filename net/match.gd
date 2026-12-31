class_name RCMatch
extends SubViewport
## A match for robots of one tier, and when everyone's gone from that, another. A team deathmatch is first to so many kills, or whoever's ahead when time is up. In the
## arena it's whoever destroys the other side's reactor (build/arena.gd), or has more of their own left when time is up. The server
## (net/server.gd) has several, and says who comes into which. Each has the map to itself: a viewport with a world of its own.
## Each player's own computer moves their robot and fires its guns, so both answer at once. This checks they could have gone
## where they say, and passes it on; and it decides what every shot and beam does, by putting whoever was shot at back to where
## the shooter saw them. Bots are driven here. They make each team up to size, and people come and go as they like.

const TELL_EVERY := 1.0 # seconds
const LAG := 1.0 # seconds of RCServer.TOP_SPEED they can make up for at once after a bad moment on the line
const REWIND := 0.6 # seconds back a shot can be at someone
const SPOTTED := 45.0 # seconds the other team can see someone through walls, after they're hit or pointed out
const STAND_EVERY := 0.1 # seconds between saying how the towers and bases stand, while that's changing
const BASE := 10 # more than there are towers (standing)
const LINGER := 4.0 # seconds they get to go by themselves once the result's been up for long enough, before they're made to
const HELD := 120.0 # seconds a place is kept for somebody who's lost the line, with a bot driving their robot
const SETTLED := 60.0 # seconds after joining: by then their game has loaded

signal fought(battle: Dictionary) ## It's over, or everyone's left it: what happened, for the accounts service to keep (accounts/Battles.cs).
signal earned(account: int, pay: PackedInt32Array) ## Somebody's round is over, or they've left it: this is what they get (RCPay).

const SAID := 100 # lines it remembers
const QUOTED := 30 # and how many of somebody's go with a report

class Player:
	var number := 0 # what everyone calls them
	var peer := 0 # 0 for a bot, or while they've lost the line
	var account := 0 # whose it is, if everyone's signed in
	var named := ""
	var slot := 0 # their place in the line their team starts in
	var design: PackedInt32Array
	var tier := 1 # of their robot, and so of the tech points they're paid
	var entry: RCArena.Entry
	var bot_robot := "" # what RCBotRobots calls the one it has
	var bot: RCWanderer
	var person := false # it's somebody's place, even if a bot's looking after it
	var away := 0.0 # seconds left of keeping it for them
	var arriving := false # they're back, but their game's still loading
	var kills := 0
	var deaths := 0
	var healed := 0.0
	var harm := 0.0 # damage they've done
	var mended := 0.0 # healing they've done, in whole robots
	var destroyed_with := {} # part -> how many robots
	var died_at: Array[int] = [] # how much of their robot was left each time they were destroyed by somebody, in hundredths
	var killed_at: Array[int] = [] # and of whoever they destroyed
	var played := 0.0 # seconds of this round
	var work := 0.0 # damage and healing they've done in it, in whole robots
	var pay := PackedInt32Array() # what they've earned in it, as they were last told
	var settled := false # and they've been given it
	var resting := false # a bot has their robot (net/spectator.gd), and
	var stopped := false # it has had for some of this round, so their pay stays as it was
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
	var was_reloading := false # and whether a bot was, last time anyone was told where it is
	var news := PackedByteArray() # their state, if it hasn't been passed on yet

var arena: RCArena
var players: Array[Player] = []
var home := 1 # the tier it's for. Its bots are that
var coming := {} # peer -> tier: they've been told there's room, and aren't in yet
var sides := {} # peer -> team, for those of them in a platoon, who have to be together
var spent := 0 # microseconds it's taken to run, for the server to see how busy it is
var _link: RCLink
var _peer: ENetMultiplayerPeer
var _met := {} # number -> account of everyone who's been in it, for when they're reported
var _said: Array[Dictionary] = [] # what's been said lately, for the same: { by, team, at, said }. Team is -1 if it was to everyone
var _next_number := 0
var _time := 0.0
var _until_send := 0.0
var _most := RCServer.MOST_PLAYERS
var _fill := RCServer.TEAM # how many each team is made up to with bots
var _limit := 15 # kills to win
var _minutes := 15.0
var _score := Vector2i.ZERO # by team: kills, or standing()
var _mode := "deathmatch" # one of RCModes.LIST
var _stand := PackedInt32Array() # how the towers and bases were when anyone was last told
var _until_stand := 0.0
var _left := 0.0 # seconds of this round, or until everyone goes back to their hangar
var _over := false
var _gone: Array[Dictionary] = [] # who's left this round before it ended (_row)
var _lingered := 0.0
var _ran := 0.0 # seconds this round's been going
var _until_tell := 0.0

func _init(link: RCLink, peer: ENetMultiplayerPeer, most: int, fill: int, limit: int, minutes: float, mode := "deathmatch") -> void:
	_mode = mode
	_link = link
	_peer = peer
	_most = most
	_fill = fill
	_limit = limit
	_minutes = minutes
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED

func _ready() -> void:
	arena = RCArena.new(RCTuning.new(), RCStage.new(), RCModes.MAP)
	add_child(arena)
	arena.spawned.connect(_on_spawned)
	arena.open()

## The same robot made of that tier's parts, less a gun or two if it'd be a better tier than that.
static func raised(design: RCDesign, tier: int) -> RCDesign:
	var rows := design.to_data()
	for row: Array in rows.slice(1):
		var part := RCTiers.part_of(row[3])
		var better := RCTiers.at(RCTiers.body(row[3]) if tier > 1 else part, tier) # light chassis only in tier 1
		row[3] = better if better >= 0 else RCTiers.settled(RCTiers.kind(part, tier))
	var made := RCDesign.new()
	made.from_data(rows)
	var guns := made.blocks.values().filter(func(b: RCGrid.Block) -> bool: return RCGrid.is_weapon(b.type))
	while made.tier() > tier and guns.size() > 1:
		made.remove(guns.pop_back().cell)
	return made.connected()

# --- Who's here ---

func is_empty() -> bool:
	return not _persons() and not coming

## How many more people it can have.
func room() -> int:
	return _most - _persons().size() - coming.size()

## Whether a robot of that tier can play here. Everyone's within one tier of everyone else. Nobody comes in for the end of one.
func takes(tier: int) -> bool:
	return takes_all([tier])

func takes_all(those: Array) -> bool:
	if _over and _persons():
		return false
	var tiers: Array = coming.values() + _persons().map(func(p: Player) -> int: return p.tier) + [home] + those
	return tiers.max() - tiers.min() <= 1

## The side that many people could be on together, or -1 if there isn't one. With one given, it's whether they could be on that.
func side_for(many: int, side := -1) -> int:
	if room() < many:
		return -1
	if side < 0:
		side = _smaller_team()
	var there := _on_team(side, true).size() + sides.values().count(side)
	return side if is_empty() or there + many <= ceili(_most / 2.0) else -1

## They aren't coming after all, or they're here.
func expect_no_more(peer: int) -> void:
	coming.erase(peer)
	sides.erase(peer)

## How many people have a robot of that tier.
func playing(tier: int) -> int:
	return _people().filter(func(p: Player) -> bool: return p.tier == tier).size()

func people() -> int:
	return _people().size()

func bots() -> int:
	return players.size() - _people().size()

## How many each side's made up to from now on. Any bots over that go at once; if it's more, they come when there's next a gap or a new round.
func set_fill(to: int) -> void:
	_fill = to
	for team in 2:
		var there := _on_team(team).filter(func(p: Player) -> bool: return not p.person)
		there.sort_custom(func(a: Player, b: Player) -> bool: return a.entry.robot == null and b.entry.robot != null) # destroyed ones first
		for bot: Player in there.slice(0, maxi(_on_team(team).size() - to, 0)):
			_remove(bot)

## Kills, or how much of each side's reactor is left out of 100.
func score() -> Vector2i:
	return _score / BASE if _has_bases() else _score

## Team is for whoever's with a platoon. Anyone else goes where they're needed.
func enter(peer: int, named: String, design: RCDesign, account := 0, team := -1) -> void:
	expect_no_more(peer)
	if not _persons(): # it stopped when the last one left
		_begin_round()
	if team < 0:
		team = _smaller_team()
	_make_room(team)
	if _has_bases(): # before they hear they're in, so they know what they're in
		_link.yards_held.rpc_id(peer, home, true, _stands())
	var player := _add(peer, named, RCLink.pack(design), team)
	player.account = account
	_met[player.number] = account
	_show_round(player)
	for other in players:
		if other != player and other.peer:
			_introduce(player, other.peer)
	_until_tell = 0.0
	print("%s joined the T%d match with a T%d robot: %d playing" % [player.named, home, player.tier, _people().size()])

func _show_round(player: Player) -> void:
	_introduce(player, player.peer) # they hear about themselves first
	for other in players:
		if other != player:
			_introduce(other, player.peer)
			_tell_state_of(other, player)

func _tell_state_of(other: Player, to: Player) -> void:
	if not other.entry.robot:
		_link.destroy.rpc_id(to.peer, other.number, -1)
		return
	var changes := other.entry.robot.all_changes()
	if changes:
		_link.change_parts.rpc_id(to.peer, other.number, changes)
	if other.spotted > 0.0 and other.entry.team != to.entry.team:
		_link.tell_spotted.rpc_id(to.peer, other.number, other.spotted)

func _introduce(who: Player, to: int) -> void:
	_link.add_player.rpc_id(to, who.number, who.named, who.entry.team, who.entry.place, who.design, who.peer == to, who.person)

func _add(peer: int, named: String, design: PackedInt32Array, team: int) -> Player:
	var player := Player.new()
	while players.any(func(p: Player) -> bool: return p.number == _next_number):
		_next_number = (_next_number + 1) & 255
	player.number = _next_number
	_next_number = (_next_number + 1) & 255 # not used again for a while: there may still be news about whoever had it
	_met.erase(player.number)
	player.peer = peer
	player.person = peer != 0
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
		_settle_down(player, peer)
	else:
		player.past = RCFollow.new()
	players.append(player)
	_fit(player)
	return player

# From when their game's sure to have loaded, one that's crashed is noticed within 8 s.
func _settle_down(player: Player, peer: int) -> void:
	get_tree().create_timer(SETTLED).timeout.connect(func() -> void:
		if player in players and player.peer == peer:
			_peer.get_peer(peer).set_timeout(0, 4000, 8000))

# --- Losing the line, and getting back in ---

## They've lost the line. A bot drives their robot for a while, in case they come back. Nothing it does counts for them, for or against.
## Only somebody who's signed in can be known again.
func lose(peer: int) -> void:
	for player in _people():
		if player.peer != peer:
			continue
		if _over or not player.account:
			leave(peer)
			return
		_count_healing(player)
		player.peer = 0
		player.away = HELD
		player.arriving = false
		player.resting = false
		player.dealt.clear()
		if not player.bot: # it still has it, if they'd only just come back
			player.bot = RCWanderer.new(player.entry, arena)
			player.bot.gives_up = false
			player.entry.follow = null
			player.entry.controls.flip = false
			player.past = RCFollow.new()
			if player.entry.robot:
				player.entry.robot.let_go()
			player.epoch = (player.epoch + 1) & 255 # the bot's clock isn't theirs
			_tell(func(to: int) -> void: _link.bring_back.rpc_id(to, player.number, player.epoch))
		print("%s lost the line, so a bot has their robot in the T%d match: %d playing" % [player.named, home, _people().size()])

func holds(account: int) -> bool:
	return not _over and _persons().any(func(p: Player) -> bool: return p.account == account and p.peer == 0)

## Here they are again. The bot goes on till their game has loaded, which is when it first says where they are.
func come_back(peer: int, account: int) -> void:
	for player in _persons():
		if player.account != account or player.peer:
			continue
		player.peer = peer
		player.away = 0.0
		player.arriving = true
		if _has_bases():
			_link.yards_held.rpc_id(peer, home, true, _stands())
		_show_round(player)
		_settle_down(player, peer)
		_until_tell = 0.0
		print("%s is back in the T%d match: %d playing" % [player.named, home, _people().size()])

# Their game's ready, so it's theirs to drive.
func _hand_over(player: Player) -> void:
	player.arriving = false
	player.bot = null
	player.entry.lane = "" # nobody goes by what it was up to
	player.entry.foe = null
	player.entry.bound = Vector3.INF
	player.entry.to_go = INF
	player.entry.heading = Vector2.ZERO
	player.entry.fights = false
	player.entry.pressed = 0.0
	player.reloads = 0
	player.dealt.clear()
	player.entry.follow = RCFollow.new()
	player.entry.follow.smooth = false
	player.past = player.entry.follow
	player.epoch = (player.epoch + 1) & 255
	for other in players: # what they were told while it loaded had no robots to go on
		_tell_state_of(other, player)
	if player.entry.robot:
		_link.send_back.rpc_id(player.peer, player.epoch, player.entry.robot.body.transform)
	_tell(func(to: int) -> void:
		if to != player.peer:
			_link.bring_back.rpc_id(to, player.number, player.epoch))

## They don't want it any more.
func give_up(account: int) -> void:
	for player in _persons():
		if player.account == account and player.peer == 0:
			_let_go(player)

## They've left.
func leave(peer: int) -> void:
	for player in _people():
		if player.peer == peer:
			_let_go(player)

## Whose number that is, or was if they've left. 0 for a bot.
func account_of(number: int) -> int:
	return _met.get(number, 0)

## Passes on what somebody's said to everyone, or only their team. Hears is given a peer and whose words they are, and says if they want them.
func say(peer: int, everyone: bool, said: String, hears: Callable) -> void:
	var those := _people()
	var at := those.find_custom(func(p: Player) -> bool: return p.peer == peer)
	if at < 0:
		return
	var by := those[at]
	_said.append({ by = by.account, team = -1 if everyone else by.entry.team, at = int(Time.get_unix_time_from_system()), said = said })
	if _said.size() > SAID:
		_said.pop_front()
	for other in those:
		if (everyone or other.entry.team == by.entry.team) and hears.call(other.peer, by.account):
			_link.yours_to_hear.rpc_id(other.peer, by.number, everyone, said)

## What an account's said here that this one could hear, for when they're reported.
func quote(peer: int, about: int) -> Array:
	var those := _people()
	var at := those.find_custom(func(p: Player) -> bool: return p.peer == peer)
	if at < 0 or not about:
		return []
	return _said.filter(func(one: Dictionary) -> bool: return one.by == about and one.team in [-1, those[at].entry.team]).slice(-QUOTED).map(func(one: Dictionary) -> Dictionary:
		return { at = one.at, said = ("Game: " if one.team < 0 else "Team: ") + one.said })

## It ends now, as it stands: the server's going to restart.
func finish() -> void:
	if is_empty() or _over:
		return
	_end_round()
	for player in _persons():
		if not player.peer: # there'll be nothing to come back to
			_let_go(player)

# With nobody to see it, or coming back to it, a match stops, and its robots go.
func _let_go(player: Player) -> void:
	_settle(player)
	if not _over:
		_gone.append(_row(player, false))
	_remove(player)
	print("%s left the T%d match: %d playing" % [player.named, home, _people().size()])
	if _persons():
		_add_bots()
	else:
		if not _over:
			fought.emit(_battle())
		for other in players.duplicate():
			_remove(other)
		_said.clear()

func _remove(player: Player) -> void:
	players.erase(player)
	arena.leave(player.entry)
	_tell(func(to: int) -> void: _link.remove_player.rpc_id(to, player.number))

func _people() -> Array[Player]:
	return players.filter(func(p: Player) -> bool: return p.peer != 0)

# Them, and anyone whose place is being kept.
func _persons() -> Array[Player]:
	return players.filter(func(p: Player) -> bool: return p.person)

func _on_team(team: int, people_only := false) -> Array[Player]:
	return players.filter(func(p: Player) -> bool: return p.entry.team == team and (p.person or not people_only))

# The one with fewer people on it, or on their way to it, or if they're the same the one that's behind.
func _smaller_team() -> int:
	var more := _on_team(RCArena.YOURS, true).size() - _on_team(RCArena.FOES, true).size() + sides.values().count(RCArena.YOURS) - sides.values().count(RCArena.FOES)
	if more == 0:
		more = _score[RCArena.YOURS] - _score[RCArena.FOES]
	return RCArena.YOURS if more <= 0 else RCArena.FOES

# Takes a bot off a team if it's full: one that's destroyed, if there is one.
func _make_room(team: int) -> void:
	var bots := _on_team(team).filter(func(p: Player) -> bool: return not p.person)
	if _on_team(team).size() < maxi(_fill, 1) or not bots:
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
			var robot := RCBotRobots.wanted(home, _on_team(team).filter(func(p: Player) -> bool: return not p.person).map(func(p: Player) -> String: return p.bot_robot))
			var bot := _add(0, "Bot %d" % i, RCBotRobots.packed(robot, home), team)
			bot.bot_robot = robot
			bot.bot = RCWanderer.new(bot.entry, arena)
			_tell(func(to: int) -> void: _introduce(bot, to))

# --- Rounds ---

## Starts again from nothing, with the teams evened out: the best players of the last round take turns to be on each.
func _begin_round() -> void:
	_score = Vector2i.ZERO
	if _has_bases():
		_put_bases()
	_left = _minutes * 60.0
	_ran = 0.0
	_over = false
	_gone.clear()
	_lingered = 0.0
	_until_tell = 0.0
	for player in players.duplicate():
		if not player.person:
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
		player.harm = 0.0
		player.mended = 0.0
		player.destroyed_with.clear()
		player.died_at.clear()
		player.killed_at.clear()
		player.played = 0.0
		player.work = 0.0
		player.pay = PackedInt32Array()
		player.settled = false
		player.stopped = player.resting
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

# Left is how much of the robot there still was, from 0 to 1. With is the part that did it.
func _count_kill(player: Player, by: int, left: float, with := -1) -> void:
	if _over:
		return
	var counts := not _is_kept(player)
	if counts:
		player.deaths += 1
	if by < 0:
		return
	if counts:
		player.died_at.append(roundi(left * 100.0))
	if not _has_bases():
		_score[1 - player.entry.team] += 1 # whoever it was may have left, but their team still gets it
	for other in players:
		if other.number == by and not _is_kept(other):
			other.kills += 1
			other.killed_at.append(roundi(left * 100.0))
			if with >= 0:
				other.destroyed_with[with] = other.destroyed_with.get(with, 0) + 1
	_until_tell = 0.0
	if not _has_bases() and _score[1 - player.entry.team] >= _limit or not _has_bases() and _left <= 0.0: # with time up it was a draw, so that settles it
		_end_round()

# Their games go by themselves, so this is only for one that hasn't.
func _send_home() -> void:
	for player in _people():
		_link.refuse.rpc_id(player.peer, "That match is over.")
		_peer.get_peer(player.peer).peer_disconnect_later()

func _end_round() -> void:
	_over = true
	_left = RCServer.RESULT
	_until_tell = 0.0
	for player in players:
		if player.entry.robot:
			player.entry.robot.hurts = false
	_tell_pay()
	print("T%d round over: %d to %d" % [home, score()[RCArena.YOURS], score()[RCArena.FOES]])
	fought.emit(_battle())

# Whether a bot's looking after it for somebody.
static func _is_kept(player: Player) -> bool:
	return player.person and player.bot != null

# What happened in it, bots and those who left early included.
func _battle() -> Dictionary:
	return { ended = int(Time.get_unix_time_from_system()), tier = home, mode = _mode, seconds = roundi(_ran), finished = _over, score = [score().x, score().y],
		who = _gone + players.map(func(p: Player) -> Dictionary: return _row(p, not p.person or p.peer != 0)) }

func _row(player: Player, stayed: bool) -> Dictionary:
	_count_healing(player)
	return { account = player.account, named = player.named, team = player.entry.team, tier = player.tier, seconds = roundi(player.played), kills = player.kills, deaths = player.deaths,
		damage = roundi(player.harm), healed = roundi(player.healed), worth = snappedf(player.work, 0.01), stayed = stayed, died_at = player.died_at.duplicate(), killed_at = player.killed_at.duplicate(),
		robot = _ride(player.design) if player.person else null,
		bolts = RCPay.bolts(player.pay) if player.settled and player.pay else null, points = player.pay[RCPay.POINTS] if player.settled and player.pay else null,
		mended = snappedf(player.mended, 0.01), with = player.destroyed_with.duplicate() } # for the day's challenges (accounts/Challenges.cs)

# A robot as the website gets it, 7 bytes a part: where it is, its kind (two of them), its colour and which way round it is. website/js/stage.js reads it.
static func _ride(design: PackedInt32Array) -> String:
	var bytes := PackedByteArray()
	for i in range(3, design.size(), 6): # after what says where it stands in the bay (RCLink.pack)
		bytes.append_array(PackedByteArray([design[i] + 128, design[i + 1] + 128, design[i + 2] - design[0] + 128, design[i + 3] & 255, design[i + 3] >> 8, design[i + 4], design[i + 5]]))
	return Marshalls.raw_to_base64(bytes)

# --- Towers and bases ---

func _has_bases() -> bool:
	return _mode == "arena"

## How well a side's doing where there are bases, as one number: what's left of its reactor out of 100, and then how many towers it has, which
## only counts if those are the same.
static func standing(left: float, towers: int) -> int:
	return ceili(left * 100.0) * BASE + towers

func _put_bases() -> void:
	arena.clear_bases()
	arena.put_towers(home)
	arena.put_bases(home, false)
	for i in arena.cells.size():
		arena.cells[i].hurt_by.connect(_note_tower.bind(i))
	for reactor in arena.reactors:
		reactor.fallen.connect(func() -> void:
			_look_at_bases()
			if not _over:
				_end_round())
	_look_at_bases()
	_stand = _stands()
	_tell(func(to: int) -> void: _link.yards_held.rpc_id(to, home, true, _stand))

func _look_at_bases() -> void:
	if _over:
		return
	for team in 2:
		_score[team] = standing(arena.reactors[team].wholeness(), arena.towers.filter(func(tower: RCTower) -> bool: return tower.team == team).size())

func _stands() -> PackedInt32Array:
	var numbers := PackedInt32Array()
	for one in arena.cells:
		numbers.append_array(one.told())
	return numbers

func _tell_stands(delta: float) -> void:
	_until_stand -= delta
	if _until_stand > 0.0:
		return
	_until_stand = STAND_EVERY
	var now := _stands()
	if now != _stand:
		_stand = now
		_tell(func(to: int) -> void: _link.yards_held.rpc_id(to, home, false, now))

# It's worth as much to them as doing that to a robot like their own.
func _note_tower(who: RCRobot, amount: float, where: Vector3, i: int) -> void:
	for player in players:
		if player.entry.robot == who:
			_note(-1 - i, amount, where, player)
			if not _over and not _is_kept(player):
				player.work += amount / who.full_health()
				player.harm += amount

func _keep_time(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	if _left <= 0.0:
		if _over:
			_lingered += delta
			if _lingered > LINGER:
				_lingered = 0.0
				_send_home()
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
		if _is_kept(player):
			player.entry.robot.guns.healed = 0.0
			player.entry.robot.guns.mended = 0.0
			return
		player.healed += player.entry.robot.guns.healed
		player.entry.robot.guns.healed = 0.0
		player.work += player.entry.robot.guns.mended
		player.mended += player.entry.robot.guns.mended
		player.entry.robot.guns.mended = 0.0

# Whoever hurt a robot last is who did whatever's happened to it since it was last looked at, so this is done after every shot.
func _count_harm(player: Player, robot: RCRobot) -> void:
	var now := robot.wholeness()
	if now < player.whole and not _over:
		for other in players:
			if other.number == robot.hurt_by and not _is_kept(other) and other.entry.team != player.entry.team:
				other.work += player.whole - now
				other.harm += (player.whole - now) * robot.full_health()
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
		var pay := RCPay.reckon(player.played, player.kills, player.work, there, won, _over, player.tier)
		if not player.stopped and not player.settled and not _is_kept(player):
			player.pay = pay
		_link.wages.rpc_id(player.peer, pay, _over)
		if _over:
			_settle(player)

# Once a round.
func _settle(player: Player) -> void:
	if not player.settled:
		player.settled = true
		if player.account:
			earned.emit(player.account, player.pay)

func on_rest(peer: int, on: bool) -> void:
	for player in _people():
		if player.peer == peer:
			player.resting = on
			player.stopped = player.stopped or on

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
	player.allowance = RCServer.TOP_SPEED * LAG
	player.reloading = 0.0
	player.spotted = 0.0
	player.whole = 1.0
	player.rails = mini(robot.weapons.size(), RCWeapons.MAX_RAILS)
	player.shots = 1.0
	player.bites = 1.0
	if player.person: # none of it's for the bot that has it while they're away
		robot.guns.hit.connect(func(destroyed: bool, shielded: bool) -> void:
			if not _is_kept(player):
				_link.count_hit.rpc_id(player.peer, destroyed, shielded))
		robot.guns.dealt.connect(func(to: RCRobot, amount: float, place: Vector3) -> void:
			if not _is_kept(player):
				_note_damage(to, amount, place, player))
		robot.shoved.connect(func(impulse: Vector3, offset: Vector3) -> void:
			if not _is_kept(player):
				_link.shove.rpc_id(player.peer, impulse, offset))
	robot.wounded.connect(_spot.bind(player))
	robot.destroyed.connect(_on_destroyed.bind(player, robot))

func _note_damage(to: RCRobot, amount: float, place: Vector3, by: Player) -> void:
	_note(to.number, amount, place, by)

func _note(number: int, amount: float, place: Vector3, by: Player) -> void:
	var before: float = by.dealt[number][0] if by.dealt.has(number) else 0.0
	by.dealt[number] = [before + amount, place]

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
	_count_kill(player, by, robot.wholeness(), robot.hurt_with)

func _on_spawned(entry: RCArena.Entry) -> void:
	for player in players: # not there yet the first time: _add does it
		if player.entry == entry:
			player.epoch = (player.epoch + 1) & 255
			player.past.forget()
			_fit(player)
			_tell(func(peer: int) -> void: _link.bring_back.rpc_id(peer, player.number, player.epoch))

# --- Spotting ---

func on_spot(peer: int, number: int) -> void:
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

func on_claim(peer: int, kind: int, from: Vector3, dir: Vector3, number: int, seen: float, part: Vector3i) -> void:
	for player in players:
		if player.peer == peer:
			_judge(player, kind, from, dir, number, seen, part)
			return

func _judge(player: Player, kind: int, from: Vector3, dir: Vector3, number: int, seen: float, part: Vector3i) -> void:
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
	var struck := _strike(type, from, dir, number, seen, part, robot)
	if not struck or number >= 0 and arena.shields.any(func(shield: RCShield) -> bool: return shield.covers(struck.position, from, robot)):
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
func _strike(type: int, from: Vector3, dir: Vector3, number: int, seen: float, part: Vector3i, by: RCRobot) -> Dictionary:
	var reach := 4.0 if type == RCGrid.Part.PLASMA else RCBlades.REACH if type == RCGrid.Part.TESLA else RCWeapons.REACH # a shell is already there
	if number < 0:
		var wall := arena.trace(from, dir, reach, by) if type == RCGrid.Part.PLASMA else _strike_tower(from, dir, reach, by)
		wall.dir = dir
		return wall if wall.has("position") else {}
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
		var struck := robot.strike(from, dir, reach, robot.design.blocks.get(part))
		robot.at = now
		if not struck or not arena.clear(from, struck.position - dir * minf(0.3, struck.distance)):
			return {}
		var since := now * then.place.affine_inverse()
		struck.position = since * struck.position
		struck.dir = (since.basis * dir).normalized()
		return struck
	return {}

# The cell of a tower or reactor it hits, if there's nothing solid or a shield in the way. Robots are never in it: whoever fired saw them elsewhere.
func _strike_tower(from: Vector3, dir: Vector3, reach: float, by: RCRobot) -> Dictionary:
	var best := {}
	var floating: Array[RID] = [] # what turns round them isn't in the way: it's not quite the same way round for whoever fired
	for one in arena.cells:
		floating.append_array(one.floating())
		var struck := one.raycast(from, dir, reach)
		if struck:
			best = struck
			reach = struck.distance
	if not best or not arena.clear(from, best.position - dir * minf(0.3, best.distance), floating):
		return {}
	return {} if arena.shields.any(func(shield: RCShield) -> bool: return not shield.raycast(from, dir, reach, by).is_empty()) else best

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

func on_state(peer: int, bytes: PackedByteArray) -> void:
	for player in players:
		if player.peer == peer:
			if player.arriving:
				_hand_over(player)
				return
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
	var from := Time.get_ticks_usec()
	_step(delta)
	spent += Time.get_ticks_usec() - from

func _step(delta: float) -> void:
	_time += delta
	if not _persons(): # nobody to see it, so it can rest
		return
	_keep_time(delta)
	var going := not _over and (_left <= _minutes * 60.0 - RCServer.HOLD)
	if going:
		_ran += delta
	for player in _persons():
		if not player.peer:
			player.away -= delta
			if player.away <= 0.0 or _over: # there's nothing to come back to
				_let_go(player)
	for player in players:
		if going and not _is_kept(player):
			player.played += delta
		if player.bot and (_over or going):
			player.bot.step(delta)
		_ready_guns(player, delta)
		player.spotted = maxf(player.spotted - delta, 0.0)
		player.allowance = minf(player.allowance + RCServer.TOP_SPEED * delta, RCServer.TOP_SPEED * LAG)
	arena.step(delta)
	if _has_bases():
		_look_at_bases()
		_tell_stands(delta)
	_until_send -= delta
	if _until_send <= 0.0001:
		_until_send += 1.0 / RCLink.RATE
		_pass_on()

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
			var guns := player.entry.robot.guns
			var loads := guns != null and guns.reloading()
			if loads and not player.was_reloading: # or to everyone playing, its rail guns would stay empty
				player.reloads = (player.reloads + 1) & 63
			player.was_reloading = loads
			state.reloads = player.reloads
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
	if not _persons():
		return
	var from := Time.get_ticks_usec()
	arena.draw(delta)
	arena.act(delta)
	_count_all_harm()
	spent += Time.get_ticks_usec() - from
