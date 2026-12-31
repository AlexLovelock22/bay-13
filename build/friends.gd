class_name RCFriends
extends Node
## Your friends, as the accounts service has them (accounts/Friends.cs), for the page that shows them (build/friends_page.gd). For as long as you're
## signed in there's a question waiting there, answered as soon as there's news, so it's heard at once in the bay, in a queue or in a match.

signal changed
signal asked_by(named: String) ## Somebody new wants to be friends.
signal invited_by(named: String) ## Or wants you in their platoon.
signal set_off ## Your platoon's going to a match, and you with it.

const PATIENCE := 40.0 # seconds: longer than the service ever holds on to a question
const AGAIN := 10.0 # seconds before asking again, if it couldn't be
const TELL_AGAIN := 1.5 # seconds between saying your robot's changed
const NOT_THERE := 120.0 # and if that service doesn't have friends yet

var heard := false ## Whether what's below is known.
var trouble := "" ## Why not, for them to read.
var code := "" ## What you give somebody so they can ask you.
var friends: Array = [] ## { id, name, doing, tier, seen, unread } of each. Doing is off, garage, queue or match, and unread is messages.
var asking: Array = [] ## { id, name } of those who want to be, and the same for the rest.
var asked: Array = [] ## Those you've asked.
var lately: Array = [] ## Those you've played with.
var blocked: Array = []
var me := 0 ## Your number.
var platoon := {} ## { id, leader, went, members }, or empty. Each member's { id, name, doing, tier, ready }. Doing is asked if they haven't answered.
var invited: Array = [] ## { platoon, id, name } of each you've been asked into, and who by.
var steam := [] ## Those of your Steam friends who play this and aren't anywhere above, as { id, name }.
var steam_says := "" ## ok, private, down or off, as the service has it, or "" till it's known.
var _on_steam: Array = [] # all of them
var _looking := false
var _tier := 0 # of the robot you'd bring, or 0 if it can't fight
var _until_tell := 0.0
var _version := 0
var _http: HTTPRequest # the question that's waiting
var _wait := 0.0
var _whose := "" # the token it was asked with
var _account: RCAccount

func _init(account: RCAccount) -> void:
	_account = account
	process_mode = Node.PROCESS_MODE_ALWAYS # the test area stops while the settings are open

func _process(delta: float) -> void:
	var token := RCPlayer.token() if _account.state == RCAccount.IN else ""
	if token != _whose:
		_forget()
		_whose = token
	_wait -= delta
	if token and not _http and _wait <= 0.0:
		_listen()
	_until_tell -= delta
	if platoon and _until_tell <= 0.0 and mine().get("tier", _tier) != _tier: # the others see what you'd bring
		_until_tell = TELL_AGAIN
		be_ready(mine().ready)

func _forget() -> void:
	_hang_up()
	heard = false
	trouble = ""
	code = ""
	for list: Array in [friends, asking, asked, lately, blocked, invited, _on_steam, steam]:
		list.clear()
	steam_says = ""
	platoon = {}
	me = 0
	_version = 0
	_wait = 0.0
	changed.emit()

func _hang_up() -> void:
	if _http:
		_http.queue_free() # which closes the line
		_http = null

func _listen() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = false # on a thread, closing the game would wait for the service to answer, which can be 25 seconds
	_http.timeout = PATIENCE
	_http.max_redirects = 0
	_http.body_size_limit = 1 << 20
	add_child(_http)
	_http.request_completed.connect(_on_answer.bind(_http))
	if _http.request("%s/me/friends?seen=%d" % [RCPlayer.accounts(), _version], PackedStringArray(["Authorization: Bearer " + _whose])) != OK:
		_hang_up()
		_wait = AGAIN

func _on_answer(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray, from: HTTPRequest) -> void:
	if from != _http: # it was hung up on
		return
	_hang_up()
	if result == HTTPRequest.RESULT_SUCCESS and status == 204: # nothing's happened
		return
	var said: Variant = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and status == 200 else null
	if not said is Dictionary or not ["friends", "asking", "asked", "lately", "blocked"].all(func(which: String) -> bool: return said.get(which) is Array):
		_wait = NOT_THERE if status == 404 else AGAIN # if they have to sign in again, the account finds that out for itself
		trouble = "This server doesn't have friends yet." if status == 404 else "Can't reach the server. Trying again."
		changed.emit()
		return
	var known := asking.map(func(one: Dictionary) -> int: return one.id)
	var fresh := heard
	heard = true
	trouble = ""
	_version = int(said.get("version", 0))
	code = str(said.get("code", ""))
	friends = _people(said.friends)
	asking = _people(said.asking)
	asked = _people(said.asked)
	lately = _people(said.lately)
	blocked = _people(said.blocked)
	me = int(said.get("me", 0))
	_sort_steam()
	var were := invited.map(func(one: Dictionary) -> String: return one.platoon)
	invited = said.get("invited", []).map(func(one: Dictionary) -> Dictionary: return { platoon = str(one.platoon), id = int(one.id), name = str(one.name).strip_escapes() })
	var was := platoon
	platoon = _read_platoon(said.get("platoon"))
	changed.emit()
	if platoon and platoon.id == was.get("id") and platoon.went > was.went:
		set_off.emit()
	if fresh:
		for one: Dictionary in invited:
			if not one.platoon in were:
				invited_by.emit(one.name)
		for one: Dictionary in asking:
			if not one.id in known:
				asked_by.emit(one.name)

static func _read_platoon(said: Variant) -> Dictionary:
	if not said is Dictionary or not said.get("members") is Array:
		return {}
	var members := _people(said.members)
	for i in members.size():
		members[i].ready = said.members[i].get("ready") == true
	return { id = str(said.id), leader = int(said.leader), went = int(said.went), members = members }

static func _people(said: Array) -> Array:
	return said.filter(func(one: Variant) -> bool: return one is Dictionary).map(func(one: Dictionary) -> Dictionary:
		return { id = int(one.get("id", 0)), name = str(one.get("name", "")).strip_escapes(), doing = str(one.get("doing", "")), tier = int(one.get("tier", 0)), seen = str(one.get("seen", "")), unread = int(one.get("unread", 0)) })

## Asks who of your Steam friends plays, for when the page is opened. The service asks Steam, and only now and then.
func look_on_steam() -> void:
	if _looking or not _whose:
		return
	_looking = true
	var asked_as := _whose
	var got := await _account._ask(HTTPClient.METHOD_GET, "/me/friends/steam")
	_looking = false
	if asked_as != _whose: # somebody else has signed in
		return
	if got[0] == 200 and got[1].get("people") is Array:
		steam_says = str(got[1].get("state", ""))
		if steam_says != "down": # what was there is still likely right
			_on_steam = _people(got[1].people)
	elif not steam_says:
		steam_says = "off" if got[0] == 404 else "down"
	_sort_steam()
	changed.emit()

# Nobody's on the page twice.
func _sort_steam() -> void:
	var there := {}
	for list: Array in [friends, asking, asked, blocked]:
		for one: Dictionary in list:
			there[one.id] = true
	steam = _on_steam.filter(func(one: Dictionary) -> bool: return not there.has(one.id))
	var theirs := steam.map(func(one: Dictionary) -> int: return one.id)
	lately = lately.filter(func(one: Dictionary) -> bool: return not one.id in theirs)

# --- Doing something about it ---

## By their code, or by their number if you've met. Returns what went wrong, or "".
func add(with_code: String, id := 0) -> String:
	return await _do("friends/add", { code = with_code } if with_code else { id = id })

## Not friends any more, or no, or never mind.
func remove(id: int) -> String:
	return await _do("friends/remove", { id = id })

func block(id: int) -> String:
	return await _do("friends/block", { id = id })

func unblock(id: int) -> String:
	return await _do("friends/unblock", { id = id })

func _do(what: String, body: Dictionary) -> String:
	var got := await _account._ask(HTTPClient.METHOD_POST, "/me/" + what, body)
	return "" if got[0] == 204 else RCAccount._why(got)

# --- Your platoon ---

## Whoever's really in it, you included.
func members() -> Array:
	return platoon.get("members", []).filter(func(one: Dictionary) -> bool: return one.doing != "asked")

func mine() -> Dictionary:
	for one: Dictionary in members():
		if one.id == me:
			return one
	return {}

## With somebody else: until then there's nothing to wait for.
func is_together() -> bool:
	return members().size() > 1

func is_leading() -> bool:
	return platoon.get("leader", 0) == me and me != 0

## Why it can't set off yet, or "".
func holds_up() -> String:
	var tiers := members().map(func(one: Dictionary) -> int: return one.tier).filter(func(tier: int) -> bool: return tier > 0)
	if tiers and tiers.max() - tiers.min() > 1:
		return "Your robots are from tier %d to tier %d. They have to be within one tier of each other." % [tiers.min(), tiers.max()]
	var late := members().filter(func(one: Dictionary) -> bool: return one.id != platoon.leader and not one.ready).map(func(one: Dictionary) -> String: return "you" if one.id == me else one.name)
	return "Waiting for %s to be ready." % " and ".join(late) if late else ""

## The tier of matches it plays in: its best robot's.
func plays() -> int:
	return maxi(1, members().map(func(one: Dictionary) -> int: return one.tier).max()) if is_together() else 1

## The tier of the robot that's out, or 0 if it can't fight.
func bring(tier: int) -> void:
	_tier = tier

func invite(id: int) -> String:
	return await _do("platoon/invite", { id = id })

func answer(to: String, yes: bool) -> String:
	return await _do("platoon/answer", { platoon = to, yes = yes })

## Sends them away, or stops waiting for their answer.
func dismiss(id: int) -> String:
	return await _do("platoon/dismiss", { id = id })

func leave() -> String:
	return await _do("platoon/leave", {})

func be_ready(on: bool) -> String:
	return await _do("platoon/ready", { tier = _tier, ready = on })

## Everyone hears set_off, you included.
func go() -> String:
	return await _do("platoon/go", {})

## What somebody's up to, to read.
static func says(one: Dictionary) -> String:
	match one.doing:
		"garage": return "In the garage"
		"queue": return "Waiting for a match"
		"match": return "In a tier %d match" % one.tier
	var then := Time.get_unix_time_from_datetime_string(str(one.seen).left(19)) if one.seen else 0
	var days := floori((Time.get_unix_time_from_system() - then) / 86400.0)
	return "Seen a while ago" if not then or days > 60 else "Seen today" if days < 1 else "Seen yesterday" if days == 1 else "Seen %d days ago" % days

static func is_on(one: Dictionary) -> bool:
	return one.doing in ["garage", "queue", "match"]
