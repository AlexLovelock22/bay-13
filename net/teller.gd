class_name RCTeller
extends Node
## The match server's line to the accounts service (accounts/): it asks who's joining and what they have, and has them paid. Only a server that's
## been told where that is, and has its key, has one of these working. Then everyone has to be signed in to play on it.
## Each game brings a pass, which works once, so what signs a player in never comes here.
## Pay, and what happened in each match, is kept in a file till it's been sent. Each has a number of its own, so sending it twice does it once.

signal paid(account: int) ## It's in their account now.
signal unwanted(account: int, why: String) ## They're to be sent away.
signal hushed(asked: Array, those: Array) ## Of the accounts it asked about, those who can't say anything.
signal restarting(at: int) ## When, in seconds since 1970, or 0 if it isn't.

const OWED := "user://owed.json"
const TIMEOUT := 4.0 # seconds
const ORDERS_EVERY := 8.0 # seconds between asking whether anyone's to be sent away
const AGAIN := 15.0 # seconds before trying again, when it couldn't

var owed: Array[Dictionary] = [] ## What hasn't been paid or told yet, oldest first.
var _at := ""
var _key := ""
var _busy := false
var _wait := 0.0
var _until_orders := 0.0
var _kicked := 0 # the last one it's heard of
var _asking := false

## Why it can't be used, or "".
func use(address: String, key: String) -> String:
	address = address.strip_edges().rstrip("/")
	if not address and not key:
		return ""
	if not address.begins_with("https://") and not address.begins_with("http://localhost:"):
		return "accounts has to start with https://" # or the key could be read on the way
	if key.length() < 32:
		return "match_key has to be the accounts service's, at least 32 letters long"
	_at = address
	_key = key
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(OWED)) if FileAccess.file_exists(OWED) else null
	if kept is Array:
		for one: Variant in kept:
			if one is Dictionary and one.get("battle") is String:
				owed.append({ battle = one.battle })
			elif one is Dictionary and one.get("request") is String and one.get("points") is Array:
				owed.append({ request = one.request, account = int(one.account), points = one.points.map(func(many: Variant) -> int: return int(many)), bolts = int(one.bolts), fought = one.get("fought") == true, won = one.get("won") == true })
	return ""

func is_on() -> bool:
	return _at != ""

## Whose pass that is and what they have, as { id, name, known, own, hushed, blocked, cpu }, with platoon if they've come with one, or { why } if they can't come in.
func enter(pass_: String) -> Dictionary:
	return _read(await _ask("/match/enter", { "pass": pass_ }))

## The same for somebody who's shown theirs already, as they may have printed something since.
func look(account: int) -> Dictionary:
	return _read(await _ask("/match/look", { account = account }))

static func _read(got: Array) -> Dictionary:
	if got[0] == 410:
		return { why = "Your sign-in ran out on the way here. Try again." }
	var said: Dictionary = got[1]
	if got[0] == 403:
		return { why = str(said.get("error", "You can't play here.")) }
	if got[0] != 200 or not said.get("known") is Array or not said.get("own") is Dictionary:
		if got[0] == 401:
			printerr("The accounts service won't take this server's match_key")
		return { why = "The server can't reach your account. Try again in a while." }
	var who := { id = int(said.id), name = str(said.name), known = {}, own = {}, hushed = said.get("hushed") == true, blocked = {}, cpu = RCLevels.cpu(RCLevels.at(int(said.climbed)).x) if said.has("climbed") else RCGrid.MAX_CPU }
	for other: Variant in said.get("blocked", []):
		who.blocked[int(other)] = true
	for kind: Variant in said.known:
		who.known[int(kind)] = true
	for kind: String in said.own:
		who.own[int(kind)] = int(said.own[kind])
	var with: Variant = said.get("platoon")
	if with is Dictionary and with.get("members") is Array:
		who.platoon = { id = str(with.get("id", "")), many = with.members.size() }
	return who

## What a robot has that they don't, to tell them, or that it's too big for their level, or "" if it's all theirs.
static func lacks(who: Dictionary, design: RCDesign) -> String:
	if design.cpu > who.cpu:
		return "That robot's %d CPU, and your level lets you have %d." % [design.cpu, who.cpu]
	var fitted := {}
	for block: RCGrid.Block in design.blocks.values():
		fitted[block.kind] = fitted.get(block.kind, 0) + 1
	for kind: int in fitted:
		if RCStash.is_endless(kind):
			if RCStash.tech_cost(kind) and not who.known.has(kind):
				return "You haven't unlocked %s, and it's on that robot." % RCTiers.named(kind)
		elif who.own.get(kind, 0) < fitted[kind]:
			return "That robot has %d of %s, and you own %d." % [fitted[kind], RCTiers.named(kind), who.own.get(kind, 0)]
	return ""

## What a match earned them (RCPay).
func pay(account: int, pay_: PackedInt32Array) -> void:
	if not pay_ or not RCPay.bolts(pay_) and not pay_[RCPay.POINTS]:
		return
	owed.append({ request = _number(), account = account,
		points = Array(RCPay.tech(pay_)), bolts = RCPay.bolts(pay_), fought = pay_[RCPay.POINTS] > 0, won = pay_[RCPay.WON] > 0 }) # there are only points for seeing it through
	_keep()

## What happened in a match (RCMatch.fought).
func tell(battle: Dictionary) -> void:
	if is_on():
		owed.append({ battle = JSON.stringify(battle.merged({ request = _number() })) }) # as it'll be sent, or whole numbers come back from the file as others
		_keep()

## Somebody says another player's spoiling it. Said is what they'd said, as { at, said } of each.
func report(by: int, about: int, reason: String, tier: int, said: Array) -> void:
	var got := await _ask("/match/report", { by = by, about = about, reason = reason, tier = tier, said = said })
	if got[0] != 204:
		printerr("A report couldn't be passed on (%d)" % got[0])

## Says who's here, as [{ account, tier }], and does what staff have asked for (accounts/Staff.cs).
func look_out(delta: float, who: Callable) -> void:
	_until_orders -= delta
	if _until_orders > 0.0 or _asking or not is_on():
		return
	_until_orders = ORDERS_EVERY
	_asking = true
	var here: Array = who.call()
	var got := await _ask("/match/orders", { who = here, after = _kicked })
	_asking = false
	if got[0] != 200:
		return # it's no reason to stop anyone playing
	for one: Dictionary in got[1].get("kicks", []):
		_kicked = maxi(_kicked, int(one.id))
		unwanted.emit(int(one.account), "You've been taken out of the match by the game's staff.")
	for account: Variant in got[1].get("banned", []):
		unwanted.emit(int(account), "You've been banned from playing online.")
	hushed.emit(here.map(func(one: Dictionary) -> int: return one.account), got[1].get("hushed", []).map(func(account: Variant) -> int: return int(account)))
	restarting.emit(int(got[1].get("restart", 0)))

## Waits till everything that's owed has been sent, or for so many seconds. What hasn't been is still in the file.
func finish(within: float) -> void:
	var till := Time.get_ticks_msec() + within * 1000.0
	_wait = 0.0
	while (owed or _busy) and is_on() and Time.get_ticks_msec() < till:
		await get_tree().process_frame

static func _number() -> String:
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	return "-".join([id.substr(0, 8), id.substr(8, 4), id.substr(12, 4), id.substr(16, 4), id.substr(20)])

func _keep() -> void:
	var file := FileAccess.open(OWED, FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(owed)):
		printerr("Couldn't write down who's owed what")

func _process(delta: float) -> void:
	_wait -= delta
	if owed and not _busy and _wait <= 0.0 and is_on():
		_send()

func _send() -> void:
	_busy = true
	var one := owed[0]
	if one.has("battle"):
		await _send_battle(one)
		_busy = false
		return
	var got := await _ask("/match/pay", one)
	_busy = false
	if got[0] in [204, 400, 409]:
		if got[0] != 204: # it never will
			printerr("Somebody can't be paid %d bolts: %s" % [one.bolts, got[1].get("error", "the accounts service wouldn't")])
		owed.erase(one)
		_keep()
		if got[0] == 204:
			paid.emit(one.account)
	else:
		_wait = AGAIN
		printerr("The accounts service can't be asked (%d), so %d are waiting to be paid" % [got[0], owed.size()])

# It's only for looking at, so it never holds up anyone's pay: if it can't be sent it goes to the back.
func _send_battle(one: Dictionary) -> void:
	var got := await _ask("/match/battle", one.battle)
	owed.erase(one)
	if got[0] in [400, 404, 409, 413]: # it never will be
		printerr("The accounts service wouldn't keep a match (%d)" % got[0])
	elif got[0] != 204:
		owed.append(one)
		_wait = AGAIN
	_keep()

# The status, or 0 if it can't be reached, and what came with it.
func _ask(path: String, body: Variant) -> Array:
	var http := HTTPRequest.new()
	http.use_threads = true
	http.timeout = TIMEOUT
	http.max_redirects = 0
	http.body_size_limit = 1 << 20
	add_child(http)
	if http.request(_at + path, PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + _key]), HTTPClient.METHOD_POST, body if body is String else JSON.stringify(body)) != OK:
		http.queue_free()
		return [0, {}]
	var got: Array = await http.request_completed
	http.queue_free()
	if got[0] != HTTPRequest.RESULT_SUCCESS:
		return [0, {}]
	var said: Variant = JSON.parse_string(got[3].get_string_from_utf8()) if got[3] else {}
	return [got[1], said if said is Dictionary else {}]
