class_name RCChat
extends Node
## What players say to each other outside matches (accounts/Chat.cs): to everyone in the lobby, to your platoon, or to a friend. As with friends
## there's always a question waiting at the accounts service, answered as soon as somebody says something. build/chat_box.gd shows it, and
## the FRIENDS page (build/friends_page.gd) has what friends have said to each other.

signal heard(line: Dictionary, old: bool) ## Old if it was said before you came in.
signal changed ## Somebody's been muted, or everything's been forgotten.

const LONGEST := 200 # letters (accounts/Chat.cs)
const MOST := 200 # lines kept
const PATIENCE := 40.0 # seconds: longer than the service ever holds on to a question
const AGAIN := 10.0 # seconds before asking again, if it couldn't be
const NOT_THERE := 120.0 # and if that service doesn't have chat yet
const BREATH := 0.6 # seconds between questions, however much is being said

var lines: Array = [] ## { kind, by, name, to, said } of each, the newest last. Kind is lobby, platoon or dm.
var muted := {} ## Whose lines aren't shown, till the game's closed: number -> true.
var works := false ## Whether there's somewhere to say anything.
var _last := 0
var _http: HTTPRequest # the question that's waiting
var _wait := 0.0
var _whose := "" # the token it was asked with
var _account: RCAccount
var _friends: RCFriends

func _init(account: RCAccount, friends: RCFriends) -> void:
	_account = account
	_friends = friends
	process_mode = Node.PROCESS_MODE_ALWAYS # the test area stops while the settings are open

func _process(delta: float) -> void:
	var token := RCPlayer.token() if _account.state == RCAccount.IN else ""
	if token != _whose:
		_forget()
		_whose = token
	_wait -= delta
	if token and not _http and _wait <= 0.0:
		_listen()

func _forget() -> void:
	_hang_up()
	lines.clear()
	muted.clear()
	works = false
	_last = 0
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
	_http.body_size_limit = 1 << 21
	add_child(_http)
	_http.request_completed.connect(_on_answer.bind(_http))
	if _http.request("%s/me/chat?after=%d" % [RCPlayer.accounts(), _last], PackedStringArray(["Authorization: Bearer " + _whose])) != OK:
		_hang_up()
		_wait = AGAIN

func _on_answer(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray, from: HTTPRequest) -> void:
	if from != _http: # it was hung up on
		return
	_hang_up()
	if result == HTTPRequest.RESULT_SUCCESS and status == 204: # nobody's said anything
		return
	var got: Variant = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and status == 200 else null
	if not got is Dictionary or not got.get("lines") is Array:
		works = false
		_wait = NOT_THERE if status == 404 else AGAIN
		return
	works = true
	_wait = BREATH
	var old := _last == 0
	_last = int(got.get("last", 0))
	for one: Variant in got.lines:
		if one is Dictionary:
			var line := { kind = str(one.get("kind", "")), by = int(one.get("by", 0)), name = _plain(one.get("name")), to = int(one.get("to", 0)), said = _plain(one.get("said")) }
			lines.append(line)
			if lines.size() > MOST:
				lines.pop_front()
			if not muted.has(line.by):
				heard.emit(line, old)

static func _plain(said: Variant) -> String:
	return str(said).strip_escapes() if said is String else ""

func is_mine(line: Dictionary) -> bool:
	return line.by == _friends.me

## Everyone else who's said something in the lobby, the latest first: { id, name } of each.
func talkers() -> Array:
	var found := {}
	for i in range(lines.size() - 1, -1, -1):
		var line: Dictionary = lines[i]
		if line.kind == "lobby" and not is_mine(line) and not found.has(line.by):
			found[line.by] = { id = line.by, name = line.name, doing = "", tier = 0, seen = "", unread = 0 }
	return found.values()

func mute(id: int, on: bool) -> void:
	if on:
		muted[id] = true
	else:
		muted.erase(id)
	changed.emit()

## What's left of something somebody's typed without what breaks the line, writes it backwards, can't be seen, or piles up over the lines round it.
## The accounts service does the same (Clean in accounts/Chat.cs): this is for matches, whose server passes it on itself.
static func clean(said: String) -> String:
	var kept := ""
	var marks := 0
	for letter in said:
		var code := letter.unicode_at(0)
		if code in [9, 10]:
			letter = " "
		elif code < 32 or code in range(0x7f, 0xa0) or code == 0xad or code == 0x61c or code == 0x180e or code in range(0x200b, 0x2010) or code in range(0x2028, 0x202f) or code in range(0x2060, 0x2070) \
				or code in range(0xd800, 0xf900) or code == 0xfeff or code in range(0xfff0, 0xfffc) or code >= 0xe0000:
			continue
		marks = marks + 1 if code in range(0x300, 0x370) or code in range(0x483, 0x48a) or code in range(0x1ab0, 0x1b00) or code in range(0x1dc0, 0x1e00) or code in range(0x20d0, 0x2100) or code in range(0xfe20, 0xfe30) else 0
		if marks <= 3:
			kept += letter
	return kept.strip_edges()

# --- Doing something about it ---

## Returns what went wrong, or "". It's heard like anybody else's.
func say(kind: String, said: String, to := 0) -> String:
	return await _friends._do("chat", { kind = kind, said = said, to = to })

## Everything you and a friend have said to each other lately, { by, said, at } of each, or null if it can't be asked for.
func with(id: int) -> Variant:
	var got := await _account._ask(HTTPClient.METHOD_GET, "/me/chat/with/%d" % id)
	if got[0] != 200 or not got[1].get("lines") is Array:
		return null
	return got[1].lines.filter(func(one: Variant) -> bool: return one is Dictionary).map(func(one: Dictionary) -> Dictionary:
		return { by = int(one.get("by", 0)), said = _plain(one.get("said")), at = str(one.get("at", "")) })

func has_read(id: int) -> void:
	await _friends._do("chat/read", { id = id })

## Reason is one of RCComplaint.REASONS. What they've said goes with it: the service knows what that was.
func report(id: int, reason: String) -> String:
	return await _friends._do("report", { id = id, reason = reason })
