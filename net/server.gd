class_name RCServer
extends Node
## The server: the same test area and robots as the game, with no window, pictures or sound. Run it with server.bat, or
##   Godot --headless --path <this folder> res://net/server.tscn -- --port=8442 --fill=6
## The options can be in server.cfg instead: port, mode (deathmatch or arena), matches, players, fill, wait, kills and minutes. Or they can be in the environment, as
## BAY13_FILL and so on, which is how Docker sets them (docker/). Those win over the file, and the command line over both.
## It finds everyone a match (net/match.gd) for their robot's tier, and passes on what they say to it. If there's one going with room they're
## straight in. If not they wait in their tier's queue, and the first one there starts a countdown to a new match. A queue that's short of
## people when it's done goes in with the tier next to it, if there's anyone there.
## Bots are most of the work, so it times them, and with several matches going it makes the sides up to fewer if it couldn't keep up.
## If it's been told where the accounts service is, only people who are signed in can play, with parts they own, and what they earn goes into their
## accounts (net/teller.gd). accounts and match_key say so, best as BAY13_ACCOUNTS and BAY13_MATCH_KEY. Without them anyone can play, and nobody's checked.
## Games that aren't playing keep a line open too (net/watch.gd), to show how many are in each tier's queue and matches.

const TEAM := 6 # on each side, bots included, unless it's asked for more
const BIG_TEAM := 10 # the most it can be asked for (Advanced, in net/lobby.gd)
const MOST_PLAYERS := TEAM * 2 # people in a match. server.cfg can ask for fewer
const MOST_WAITING := 60
const MOST_ONLINE := 200 # people with the game open
const MOST_MATCHES := 20
const RESULT := 12.0 # seconds the result's up for, before everyone goes back to their hangar
const HOLD := 5.0 # seconds at the start of a round before anyone can move or shoot. Each game holds its own player (net/client.gd)
const TOP_SPEED := 60.0 # m/s: faster than anything can go, falling included
const SHY := 5.0 # seconds someone can be connected without saying who they are
const SHORT := 4 # fewer in a queue than this, and it goes in with the next tier's if it can
const AGAIN := 1.0 # seconds someone in the queue has to wait before they can say they've changed their robot
const NEWS_EVERY := 1.0 # seconds
const WARNED: Array[int] = [1, 5, 15] # minutes before it restarts that everyone's told
const LAST_CALL := 120.0 # seconds before it that nobody new gets a match
const CLOSED := 180.0 # and after it, in case it hasn't quite restarted yet
const STOPPING := 6.0 # seconds to pay everyone in when it's told to stop. Docker gives it 10
const BUSY := 0.55 # how much of its time matches can take. The physics engine and everything else have the rest
const PERSON := 0.25 # how much work someone playing is, next to a bot: their own computer drives their robot
const LOOK_EVERY := 2.0 # seconds between seeing how long they do
const GATHER := 15.0 # seconds a platoon waits for the last of it to get here
const LATE := 90.0 # and that anyone in it can still be put with the others
const BURST := 5 # lines somebody can say in OVER seconds, as at home (accounts/Chat.cs)
const OVER := 10.0
const SAME := 30.0 # seconds before they can say the same again
const EMPTY := 60.0 # seconds with nobody in it before it closes, with --until-empty

## Someone in the queue.
class Guest:
	var peer := 0
	var tier := 1
	var place := 0 # as they were last told
	var waited := 0.0
	var robot := 1 # their robot's tier. The queue they're in is their platoon's best one's
	var platoon: Platoon

## Friends who've set off together (accounts/Platoons.cs). They wait for each other, and then go into the same match on the same side.
class Platoon:
	var many := 0 # how many of them there are to wait for
	var wait := GATHER # seconds left of that
	var into: RCMatch # where they went, for anyone who's late
	var side := -1
	var age := 0.0

var matches: Array[RCMatch] = []
var asked := {} # options from whatever started it (tools/host.gd). The ones on the command line win
var _link := RCLink.new()
var _peer := ENetMultiplayerPeer.new()
var _strangers := {} # peer -> seconds they've been connected without saying hello
var _watching := {} # peers that are only here for the news
var _queue: Array[Guest] = [] # first come first served
var _until := {} # tier -> seconds until its queue's match starts, while there's one to start
var _called := {} # peer -> [the match there's room in, seconds since they were told]
var _playing := {} # peer -> their match
var _teller := RCTeller.new()
var _passes := {} # peer -> what they've shown to say who they are, till it's been used
var _who := {} # peer -> whose account they're playing as (RCTeller.enter)
var _platoons := {} # id -> those who've set off lately
var _with := {} # peer -> the one they came with
var _paces := {} # peer -> when they last said anything, in ms, and what, as [times, words]
var _checking := {} # peers the accounts service is being asked about
var _wait := 30.0
var _fill := TEAM # what the sides are made up to with bots, if there's time for that many
var _bot_cost := 0.02 # how much of its time each bot takes: a guess, until it's seen some
var _shared := TEAM # what they're made up to now
var _until_look := LOOK_EVERY
var _ticks := 0 # since it last looked
var _empty := 0.0
var _until_empty := false
var _returning := {} # peer -> true: they only want the place they had
var _until_news := 0.0
var _due := 0.0 # when it's restarting, in seconds since 1970, or 0
var _due_told := INF # how many minutes there were when that was last said
var _daily := "" # the time of day it's always restarted at, as 04:00, or ""
var _stop_file := "" # it's there when this is to stop (docker/run.sh)
var _until_stop := 0.0
var _stopping := false
var _told := PackedInt32Array() # the last news

func _ready() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.max_fps = 120 # the guns are worked out every frame
	var options := { "port": str(RCLink.PORT), "mode": "deathmatch", "matches": str(RCTiers.COUNT), "players": str(MOST_PLAYERS), "fill": str(TEAM), "wait": "30", "kills": "15", "minutes": "15", "restart": "", "accounts": "", "match_key": "" }
	var file := RCLink.config()
	var names := options.keys()
	for option: String in names:
		options[option] = str(file.get_value("server", option, options[option]))
	options.merge(asked, true)
	for option: String in names:
		var said := OS.get_environment("BAY13_" + option.to_upper()).strip_edges()
		if said and option != "kills": # one that's left blank doesn't count. Unraid keeps the kills from when it was set up, so those never do
			options[option] = said
	for option in OS.get_cmdline_user_args():
		var parts := option.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_until_empty = options.has("until-empty")
	_wait = clampf(float(options.wait), 0.0, 600.0)
	var most := clampi(int(options.players), 1, MOST_PLAYERS)
	_fill = clampi(int(options.fill), 0, BIG_TEAM)
	_shared = _fill
	var limit := clampi(int(options.kills), 1, 9999)
	var mode: Dictionary = RCModes.called(options.mode)
	var wrong := _teller.use(options.accounts, options.match_key)
	if wrong: # or it'd let anyone in
		printerr("Can't use the accounts service: %s" % wrong)
		set_process(false)
		set_physics_process(false)
		get_tree().quit(1)
		return
	add_child(_teller)
	_daily = str(options.restart).strip_edges()
	if _daily and _next(_daily) == 0.0:
		printerr("restart has to be a time of day, such as 04:00, and not %s" % _daily)
		_daily = ""
	_stop_file = OS.get_environment("BAY13_STOP")
	_teller.unwanted.connect(_send_away)
	_teller.hushed.connect(func(asked_: Array, those: Array) -> void:
		for one: Dictionary in _who.values():
			if one.id in asked_:
				one.hushed = one.id in those)
	_teller.restarting.connect(func(at: int) -> void: _set_due(float(at) if at else _next(_daily)))
	_teller.paid.connect(func(account: int) -> void:
		for peer: int in _who:
			if _who[peer].id == account and _playing.has(peer):
				_link.your_account.rpc_id(peer, true))
	var failed := _peer.create_server(int(options.port), MOST_ONLINE)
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
	_link.watch_heard.connect(_on_watch)
	_link.state_heard.connect(func(peer: int, state: PackedByteArray) -> void:
		if _playing.has(peer):
			_playing[peer].on_state(peer, state))
	_link.claim_heard.connect(func(peer: int, kind: int, from: Vector3, dir: Vector3, number: int, seen: float, part: Vector3i) -> void:
		if _playing.has(peer):
			_playing[peer].on_claim(peer, kind, from, dir, number, seen, part))
	_link.pass_heard.connect(func(peer: int, pass_: String) -> void:
		if _strangers.has(peer) and not _checking.has(peer) and pass_.length() <= 128:
			_passes[peer] = pass_)
	_link.rest_heard.connect(func(peer: int, on: bool) -> void:
		if _playing.has(peer):
			_playing[peer].on_rest(peer, on))
	_link.seat_heard.connect(func(peer: int, wanted: bool) -> void:
		if wanted and _strangers.has(peer):
			_returning[peer] = true
		elif not wanted and _playing.has(peer):
			var from: RCMatch = _playing[peer]
			_forget(peer)
			from.leave(peer))
	_link.words_heard.connect(_on_words)
	_link.word_heard.connect(func(peer: int, number: int, reason: int) -> void:
		if not _playing.has(peer) or not _who.has(peer) or reason < 0 or reason >= RCComplaint.REASONS.size():
			return
		var about: int = _playing[peer].account_of(number)
		if about and about != _who[peer].id:
			_teller.report(_who[peer].id, about, RCComplaint.REASONS.keys()[reason], _playing[peer].home, _playing[peer].quote(peer, about)))
	_link.spot_heard.connect(func(peer: int, number: int) -> void:
		if _playing.has(peer):
			_playing[peer].on_spot(peer, number))
	for i in clampi(int(options.matches), 1, MOST_MATCHES): # all of them now, as making one holds the others up
		var one := RCMatch.new(_link, _peer, most, _fill, limit, clampf(float(options.minutes), 0.2, 600.0), mode.key)
		one.earned.connect(_teller.pay)
		one.fought.connect(_teller.tell)
		matches.append(one)
		add_child(one)
	print("Bay 13 server: %s, listening on UDP port %s. Up to %d matches at once, %dv%d with %s, %s or %s minutes, room for %d people in each" % [
		mode.name.to_lower(), options.port, matches.size(), maxi(TEAM, _fill), maxi(TEAM, _fill), "bots up to %d a side" % _fill if _fill else "no bots", "first to %d" % limit if mode.key == "deathmatch" else "until a reactor goes", options.minutes, most])
	print("Everyone has to be signed in" if _teller.is_on() else "No accounts: anyone can play, and nothing's checked")

# --- Who's here ---

func _on_hello(peer: int, version: int, named: String, numbers: PackedInt32Array) -> void:
	if _checking.has(peer):
		return
	var waiting := _queue.find_custom(func(g: Guest) -> bool: return g.peer == peer)
	if waiting >= 0 and _queue[waiting].waited < AGAIN or waiting < 0 and not _called.has(peer) and not _strangers.has(peer):
		return
	var why := ""
	var design: RCDesign
	if version != RCLink.VERSION:
		why = "The server has a different version of the game."
	elif waiting < 0 and _queue.size() >= MOST_WAITING:
		why = "The server and its queue are full."
	else:
		design = RCLink.unpack(numbers)
		if not design:
			why = "The server can't use that robot."
	if not why and _teller.is_on():
		_checking[peer] = true
		var who := await _find_out(peer)
		if not _checking.erase(peer): # they've gone
			return
		why = who.why if who.has("why") else "" if _returning.has(peer) else RCTeller.lacks(who, design)
		if not why:
			named = who.name
			for other: int in _who.keys():
				if other != peer and _who[other].id == who.id:
					if _playing.has(other): # or their old line, that hasn't been given up on yet
						_playing[other].lose(other)
					_forget(other)
					_who.erase(other)
					_refuse(other, "You've joined from somewhere else.")
			_who[peer] = who
			if who.has("platoon") and who.platoon.many <= matches[0]._most:
				if not _platoons.has(who.platoon.id):
					_platoons[who.platoon.id] = Platoon.new()
					_platoons[who.platoon.id].many = who.platoon.many
				_with[peer] = _platoons[who.platoon.id]
			_link.your_account.rpc_id(peer, false)
	if not why and _is_closed():
		why = "The server's about to restart. Try again in a few minutes."
	if not why:
		var kept := matches.find_custom(func(one: RCMatch) -> bool: return _who.has(peer) and one.holds(_who[peer].id))
		if _returning.has(peer):
			if kept >= 0:
				_forget(peer)
				_playing[peer] = matches[kept]
				matches[kept].come_back(peer, _who[peer].id)
				return
			why = "That match has finished, or it couldn't wait any longer."
		elif kept >= 0: # they'd rather start another
			matches[kept].give_up(_who[peer].id)
	var called: RCMatch = _called[peer][0] if _called.has(peer) else null
	var side: int = called.sides.get(peer, -1) if called else -1
	var platoon: Platoon = _with.get(peer)
	_forget(peer)
	if platoon and not why and not called:
		var tiers := _of(platoon).map(func(g: Guest) -> int: return g.robot) + [design.tier()]
		if tiers.max() - tiers.min() > 1: # no match would take them all
			why = "Your robot has to be within one tier of the rest of your platoon's."
			platoon.many -= 1
	if why:
		_refuse(peer, why)
		return
	named = named.strip_escapes().strip_edges().left(RCLink.NAME_LENGTH)
	var tier := design.tier()
	var into := called if called and called.takes(tier) else null
	if not into and platoon and platoon.into and not platoon.into.is_empty() and platoon.into.takes(tier): # the others didn't wait
		side = platoon.into.side_for(1, platoon.side)
		into = platoon.into if side >= 0 else null
	if not into and not platoon and not _in_queue(tier):
		into = _going(tier)
	if into:
		_playing[peer] = into
		into.enter(peer, named if named else "Player", design, _who[peer].id if _who.has(peer) else 0, side)
	else:
		var guest := Guest.new()
		guest.peer = peer
		guest.tier = tier
		guest.robot = tier
		guest.platoon = platoon
		_queue.append(guest)
		_line_up(platoon)
		print("Someone is waiting for T%d: %d in its queue" % [tier, _in_queue(tier).size()])
	_tell_places()
	_until_news = 0.0
	if _due_told < INF and (_playing.has(peer) or _in_line(peer)):
		_link.your_server.rpc_id(peer, _left())

# Whose account they're playing as, and what's theirs now, or { why } they can't.
func _find_out(peer: int) -> Dictionary:
	if _who.has(peer):
		return await _teller.look(_who[peer].id)
	if not _passes.has(peer):
		return { why = "You have to be signed in with Steam to play here." }
	var pass_: String = _passes[peer]
	_passes.erase(peer)
	return await _teller.enter(pass_)

func _on_watch(peer: int, version: int) -> void:
	if not _strangers.has(peer):
		return
	_strangers.erase(peer)
	if version != RCLink.VERSION:
		_refuse(peer, "The server has a different version of the game.")
		return
	_watching[peer] = true
	_told.clear() # so there's news for them
	_until_news = 0.0

func _refuse(peer: int, why: String) -> void:
	print("Someone was turned away: %s" % why)
	_link.refuse.rpc_id(peer, why)
	_peer.get_peer(peer).peer_disconnect_later()

# Something to say to the match they're in.
func _on_words(peer: int, everyone: bool, said: String) -> void:
	if not _playing.has(peer) or said.length() > RCChat.LONGEST * 2: # the game never sends that
		return
	said = RCChat.clean(said).left(RCChat.LONGEST)
	if not said:
		return
	var why := "You've been banned from chat." if _who.has(peer) and _who[peer].hushed else _hurry(peer, said)
	if why:
		_link.yours_to_hear.rpc_id(peer, -1, everyone, why)
		return
	_playing[peer].say(peer, everyone, said, func(other: int, account: int) -> bool: return not account or not _who.has(other) or not _who[other].blocked.has(account))

func _hurry(peer: int, said: String) -> String:
	var now := Time.get_ticks_msec()
	var pace: Array = _paces.get(peer, [[], ""])
	pace[0] = pace[0].filter(func(at: int) -> bool: return now - at < SAME * 1000.0)
	if pace[0].filter(func(at: int) -> bool: return now - at < OVER * 1000.0).size() >= BURST:
		return "You're saying too much at once. Wait a few seconds."
	if pace[0] and pace[1] == said:
		return "You've just said that."
	pace[0].append(now)
	pace[1] = said
	_paces[peer] = pace
	return ""

# --- Sending people away, and restarting ---

func _in_line(peer: int) -> bool:
	return _queue.any(func(g: Guest) -> bool: return g.peer == peer)

# Their place isn't kept either.
func _send_away(account: int, why: String) -> void:
	for one in matches:
		one.give_up(account)
	for peer: int in _who.keys():
		if _who[peer].id != account or _checking.has(peer):
			continue
		var from: RCMatch = _playing.get(peer)
		_forget(peer)
		if from:
			from.leave(peer)
		_who.erase(peer)
		_refuse(peer, why)
	_tell_places()

# Everyone here with an account: which tier's match they're in, or 0.
func _here() -> Array:
	return _who.keys().map(func(peer: int) -> Dictionary: return { account = _who[peer].id, tier = _playing[peer].home if _playing.has(peer) else 0 })

# When it's next that time of day (UTC), or 0 if it isn't one.
static func _next(time: String) -> float:
	var parts := time.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not int(parts[0]) in range(24) or not int(parts[1]) in range(60):
		return 0.0
	var now := Time.get_unix_time_from_system()
	var at := floorf(now / 86400.0) * 86400.0 + int(parts[0]) * 3600.0 + int(parts[1]) * 60.0
	return at if at > now - CLOSED else at + 86400.0

func _set_due(at: float) -> void:
	if at != _due:
		if _due_told < INF: # they'd been told something else
			_warn(-1.0)
		_due = at
		_due_told = INF

func _left() -> float:
	return _due - Time.get_unix_time_from_system()

# Whether it's too close to it, or hardly past it, for anyone to start.
func _is_closed() -> bool:
	return _stopping or _due > 0.0 and _left() < LAST_CALL and _left() > -CLOSED

func _warn(left: float) -> void:
	for peer: int in _playing.keys() + _queue.map(func(g: Guest) -> int: return g.peer):
		_link.your_server.rpc_id(peer, left)

func _keep_time(delta: float) -> void:
	_until_stop -= delta
	if _until_stop <= 0.0:
		_until_stop = 0.5
		if _stop_file and not _stopping and FileAccess.file_exists(_stop_file):
			_stop()
	if not _due or _stopping:
		return
	var left := _left()
	if left <= -CLOSED: # it's been and gone
		_due = _next(_daily)
		_due_told = INF
		return
	if left <= 0.0:
		if _due_told > 0.0:
			_due_told = 0.0
			_warn(0.0)
			_end_all()
		return
	for minutes: int in WARNED:
		if left <= minutes * 60.0 and _due_told > minutes:
			_due_told = minutes
			_warn(left)
			break # the closest one's first

# Every match ends as it stands, and is paid for. Nobody who's waiting gets one.
func _end_all() -> void:
	for one in matches:
		one.finish()
	for guest: Guest in _queue.duplicate():
		_forget(guest.peer)
		_refuse(guest.peer, "The server's about to restart. Try again in a few minutes.")

# It's being shut down, and there are only seconds.
func _stop() -> void:
	_stopping = true
	print("Stopping: ending every match")
	_warn(0.0)
	_end_all()
	await get_tree().create_timer(1.0).timeout # so everyone hears how it ended
	await _teller.finish(STOPPING)
	get_tree().quit()

func _on_gone(peer: int) -> void:
	var from: RCMatch = _playing.get(peer)
	_forget(peer)
	if from:
		from.lose(peer)
	_who.erase(peer)
	_with.erase(peer)
	_passes.erase(peer)
	_paces.erase(peer)
	_checking.erase(peer)
	_tell_places()

# They're not waiting for anything, or playing.
func _forget(peer: int) -> void:
	_returning.erase(peer)
	_strangers.erase(peer)
	_watching.erase(peer)
	_playing.erase(peer)
	if _called.has(peer):
		_called[peer][0].expect_no_more(peer)
		_called.erase(peer)
	_queue = _queue.filter(func(g: Guest) -> bool: return g.peer != peer)
	_line_up(_with.get(peer))

# --- Finding a match ---

func _in_queue(tier: int) -> Array[Guest]:
	return _queue.filter(func(g: Guest) -> bool: return g.tier == tier)

# Those of it who are in the queue.
func _of(platoon: Platoon) -> Array[Guest]:
	return _queue.filter(func(g: Guest) -> bool: return g.platoon == platoon)

# They all wait in the queue for the best of their robots.
func _line_up(platoon: Platoon) -> void:
	if not platoon:
		return
	var them := _of(platoon)
	for guest in them:
		guest.tier = them.map(func(g: Guest) -> int: return g.robot).max()

# Everyone in that queue who's ready to go, as whoever has to go together: most by themselves. A platoon isn't till it's all here.
func _groups(tier: int) -> Array[Array]:
	var made: Array[Array] = []
	var seen: Array[Platoon] = []
	for guest in _in_queue(tier):
		if not guest.platoon:
			made.append([guest])
		elif not guest.platoon in seen:
			seen.append(guest.platoon)
			var them := _of(guest.platoon)
			if them.size() >= guest.platoon.many or guest.platoon.wait <= 0.0:
				guest.platoon.wait = 0.0
				made.append(them)
	return made

static func _count(groups: Array[Array]) -> int:
	return groups.reduce(func(sum: int, group: Array) -> int: return sum + group.size(), 0)

func _fits(group: Array, into: RCMatch) -> bool:
	return into.takes_all(group.map(func(g: Guest) -> int: return g.robot)) and into.side_for(group.size()) >= 0

# A match for that tier that's going and has room, or null.
func _going(tier: int) -> RCMatch:
	for one in matches:
		if not one.is_empty() and one.home == tier and one.room() > 0 and one.takes(tier):
			return one
	return null

# One that's going that they'd all fit in: for their own tier, or if not, whichever next to it has most people.
func _match_for(group: Array, own: bool) -> RCMatch:
	var best: RCMatch
	for one in matches:
		if not one.is_empty() and (one.home == group[0].tier) == own and _fits(group, one) and (not best or not own and one.room() < best.room()):
			best = one
	return best

func _call(group: Array, to: RCMatch) -> void:
	var platoon: Platoon = group[0].platoon
	if platoon:
		platoon.into = to
		platoon.side = to.side_for(group.size())
	for guest: Guest in group:
		_queue.erase(guest)
		_called[guest.peer] = [to, 0.0]
		to.coming[guest.peer] = guest.robot
		if platoon:
			to.sides[guest.peer] = platoon.side
		_link.tell_queue.rpc_id(guest.peer, 0)

func _keep_queue(delta: float) -> void:
	var before := _queue.size()
	for guest in _queue:
		guest.waited += delta
	for id: String in _platoons.keys():
		var platoon: Platoon = _platoons[id]
		platoon.wait -= delta
		platoon.age += delta
		if platoon.age > LATE:
			_platoons.erase(id)
	for tier in range(1, RCTiers.COUNT + 1):
		for group in _groups(tier):
			var into := _match_for(group, true)
			if into:
				_call(group, into)
		var waiting := _groups(tier)
		var spare := matches.find_custom(func(one: RCMatch) -> bool: return one.is_empty())
		if not waiting:
			_until.erase(tier)
			continue
		if spare < 0: # nothing to count down to. They're in as soon as anyone goes, here or next door
			_until.erase(tier)
			for group in waiting:
				var into := _match_for(group, false)
				if into:
					_call(group, into)
			continue
		_until[tier] = 0.0 if _count(waiting) >= matches[spare].room() else _until.get(tier, _wait) - delta
		if _until[tier] <= 0.0:
			_until.erase(tier)
			_start(tier, waiting, matches[spare])
	if _queue.size() != before:
		_tell_places()
		_until_news = 0.0

# The countdown's done.
func _start(tier: int, waiting: Array[Array], spare: RCMatch) -> void:
	if _count(waiting) < SHORT:
		var found := false
		for group in waiting:
			var next := _match_for(group, false)
			if next:
				_call(group, next)
				found = true
		if found:
			return # if that left anyone behind, they start counting again
		for other: int in [tier - 1, tier + 1]:
			var there := _groups(other)
			if there and _count(there) < SHORT:
				if _count(there) > _count(waiting) or _count(there) == _count(waiting) and other < tier:
					tier = other # it's for whichever there are more of
				waiting.append_array(there)
				break
	spare.home = tier
	for together: bool in [true, false]: # platoons first, while there's still a side with room for them
		for group in waiting:
			if group.size() > 1 == together and _fits(group, spare):
				_call(group, spare)
	_share()

func _tell_places() -> void:
	var places := {}
	for guest in _queue:
		places[guest.tier] = places.get(guest.tier, 0) + 1
		if guest.place != places[guest.tier]:
			guest.place = places[guest.tier]
			_link.tell_queue.rpc_id(guest.peer, guest.place)

# --- Keeping up ---

func _look(delta: float) -> void:
	_ticks += 1
	_until_look -= delta
	if _until_look > 0.0:
		return
	var load := 0.0
	var spent := 0
	for one in matches:
		load += one.bots() + _besides(one)
		spent += one.spent
		one.spent = 0
	if load > 0.0: # by how many steps there were, not how long it's been: if it's falling behind there are fewer
		_bot_cost = lerpf(_bot_cost, maxf(float(spent) / _ticks * Engine.physics_ticks_per_second / 1e6 / load, 0.0001), 0.3)
		_share()
	_until_look = LOOK_EVERY
	_ticks = 0

# How many bots the rest of a match is as much work as.
func _besides(one: RCMatch) -> float:
	return 0.0 if one.is_empty() else 1.0 + PERSON * one.people()

# As many bots in each match as there's time for: at least enough for one a side.
func _share() -> void:
	var going := matches.filter(func(one: RCMatch) -> bool: return not one.is_empty())
	if not going or not _fill:
		return
	var time_for := BUSY / _bot_cost # bots in all, or as much work as that
	var people := 0
	for one: RCMatch in going:
		time_for -= _besides(one)
		people += one.people()
	var most := (time_for + people) / going.size() / 2.0
	if most > _shared and most < _shared + 1.0 or most < _shared and most > _shared - 0.25: # near enough: they don't come and go over nothing
		most = _shared
	_shared = clampi(floori(most), 1, _fill)
	for one: RCMatch in going:
		one.set_fill(_shared)

# --- The news ---

## As RCNews reads it.
func _news() -> PackedInt32Array:
	var news := PackedInt32Array([_watching.size() + _queue.size() + _called.size() + _playing.size()])
	for tier in range(1, RCTiers.COUNT + 1):
		var on := matches.filter(func(one: RCMatch) -> bool: return one.playing(tier) > 0)
		var score: Vector2i = on[0].score() if on else Vector2i.ZERO
		var playing := 0
		for one: RCMatch in on:
			playing += one.playing(tier)
		news.append_array([_in_queue(tier).size(), playing, ceili(_until[tier]) if _until.has(tier) else -1, on.size(), maxi(score.x, score.y), mini(score.x, score.y)])
	return news

func _tell_news(delta: float) -> void:
	_until_news -= delta
	if _until_news > 0.0:
		return
	_until_news = NEWS_EVERY
	var news := _news()
	if news == _told:
		return
	_told = news
	for peer: int in _watching:
		_link.yard_news.rpc_id(peer, news)
	for guest in _queue:
		_link.yard_news.rpc_id(guest.peer, news)

func _physics_process(delta: float) -> void:
	for peer: int in _strangers.keys():
		if _checking.has(peer): # it's not them we're waiting for
			continue
		_strangers[peer] += delta
		if _strangers[peer] > SHY:
			_strangers.erase(peer)
			_peer.disconnect_peer(peer)
	for peer: int in _called.keys():
		if _checking.has(peer):
			continue
		_called[peer][1] += delta
		if _called[peer][1] > SHY:
			_forget(peer)
			_peer.disconnect_peer(peer)
	if not _is_closed():
		_keep_queue(delta)
	_keep_time(delta)
	_teller.look_out(delta, _here)
	_look(delta)
	_tell_news(delta)
	if _until_empty:
		_empty = 0.0 if _playing or _queue or _called or matches.any(func(one: RCMatch) -> bool: return not one.is_empty()) else _empty + delta
		if _empty > EMPTY:
			print("Nobody's here: closing")
			get_tree().quit()
