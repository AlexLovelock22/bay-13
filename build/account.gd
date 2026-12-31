class_name RCAccount
extends Node
## Signing in, and keeping your robots on the server as well as here (accounts/). What you've unlocked and printed is there too: build/stash.gd says what's
## been done, this asks the server for it, and the server says what you have. The game always goes by the copies on this computer, so it
## all works without the server: whatever's changed is sent when it can be, and whatever's changed on another computer is fetched.
## Signing in is done in a browser, on Steam's own page. The game shows a code, and then asks every so often whether it's worked.

signal changed ## Something that's shown about it.
signal leaving ## Somebody else is about to be playing: save anything that isn't yet.
signal arrived ## They are now, so everything's different.
signal refused(why: String) ## The server wouldn't do something that was done here, so it's been undone.
signal swapped ## The robot that's out isn't what it was a moment ago, as it had changed on the server.
signal fetched(both: String) ## Any of the robots here have. Both is the name of one that had been changed here too, so there are now two, or "".

enum { OUT, ASKING, WAITING, ARRIVING, IN, LAPSED } ## Lapsed is signed in here, but the server wants them to do it again.

const ASK_EVERY := 2.0 # seconds between asking whether they've signed in
const SETTLE := 3.0 # seconds after a robot's saved before it's sent, as there's usually more to come
const LOOK_EVERY := 60.0 # seconds between looking for what's been done on another computer
const AGAIN := 20.0 # and before trying again, when it couldn't
const AGAIN_PLEASE := "You've been signed out of the server. Everything's still on this computer, and is sent when you sign in again."
const BASE := "server.json" # in their garage: what each robot was when it was last the same here and there

var state := OUT
var code := "" ## To show while they sign in.
var trouble := "" ## What went wrong, for them to read.
var behind := false ## Something here isn't on the server yet.
var can_change := func() -> bool: return true ## Whether the robot that's out can be swapped for a newer one. Not while they're building.
var can_swap := func() -> bool: return true ## Whether somebody else can take over. Not in the middle of a match.
var open_page := func(to: String) -> void: OS.shell_open(to)
var _try := 0 # goes up to give up on whatever's being waited for
var _syncing := false
var _wait := 0.0 # seconds until it looks again
var _ask_in := 0.0 # seconds until it asks for what's in RCStash.pending
var _look_in := -1.0 # seconds until it finds out what they have, or below 0 if there's no need
var _looked := false # it has, since they signed in or the game started
var _emptying := false # they've been signed out by the server, and what's theirs is still out
var _late := false # some robot isn't there yet
var _seen := 0 # RCGarage.changes, when it last did
var _marks := {} # key -> [RCGarage.changed(key), its mark], as reading them all takes a while
var _both := ""

static var _good_key := RegEx.create_from_string("^robot-[0-9a-z]{1,32}$") # they become file names here

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if is_offered() and RCPlayer.is_signed_in():
		state = IN if RCPlayer.token() else LAPSED
		trouble = "" if state == IN else AGAIN_PLEASE

## Whether there's anywhere to sign in to.
static func is_offered() -> bool:
	return RCPlayer.accounts() != ""

func _process(delta: float) -> void:
	if _emptying and not _syncing and can_swap.call():
		_swap()
	if state != IN or _syncing:
		return
	if _seen != RCGarage.changes:
		_seen = RCGarage.changes
		_wait = SETTLE
		_late = true
	if not behind and (_late or RCStash.pending):
		behind = true
		changed.emit()
	_wait -= delta
	_ask_in -= delta
	if _look_in >= 0.0:
		_look_in -= delta
		if _look_in < 0.0:
			_syncing = true
			_finish(await _look())
			return
	if _wait <= 0.0:
		sync()
	elif RCStash.pending and _ask_in <= 0.0:
		_syncing = true
		_finish(await _ask_for())

func _say(now: int, what := "") -> void:
	state = now
	trouble = what
	changed.emit()

# --- Asking the server ---

# What it says: the status, or 0 if it can't be reached, and what came with it.
func _ask(method: HTTPClient.Method, path: String, body: Variant = null, token := RCPlayer.token()) -> Array:
	var http := HTTPRequest.new()
	http.use_threads = false # as closing the game would wait for one that is
	http.timeout = 10.0
	http.max_redirects = 0
	http.body_size_limit = 1 << 20
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token:
		headers.append("Authorization: Bearer " + token)
	if http.request(RCPlayer.accounts() + path, headers, method, "" if body == null else JSON.stringify(body)) != OK:
		http.queue_free()
		return [0, {}]
	var got: Array = await http.request_completed
	http.queue_free()
	var said: Variant = JSON.parse_string(got[3].get_string_from_utf8()) if got[0] == HTTPRequest.RESULT_SUCCESS and got[3] else {}
	return [got[1] if got[0] == HTTPRequest.RESULT_SUCCESS else 0, said if said is Dictionary else {}]

static func _why(got: Array) -> String:
	return "Can't reach the server. Try again in a while." if got[0] == 0 or got[0] >= 500 else "Too many tries. Wait a minute." if got[0] == 429 else str(got[1].get("error", "That didn't work."))

# --- Signing in and out ---

func start() -> void:
	if not state in [OUT, LAPSED]:
		return
	var was := state
	_try += 1
	var mine := _try
	_say(ASKING)
	var got := await _ask(HTTPClient.METHOD_POST, "/signin", null, "")
	if mine != _try:
		return
	var page := str(got[1].get("address", ""))
	if got[0] != 200 or not page.begins_with(RCPlayer.accounts() + "/signin/"):
		_say(was, _why(got))
		return
	code = str(got[1].code)
	_say(WAITING)
	open_page.call(page)
	var until := Time.get_ticks_msec() + int(got[1].seconds) * 1000
	while Time.get_ticks_msec() < until:
		await get_tree().create_timer(ASK_EVERY).timeout
		if mine != _try:
			return
		var answer := await _ask(HTTPClient.METHOD_POST, "/signin/claim", { id = got[1].id, secret = got[1].secret }, "")
		if mine != _try:
			return
		if answer[0] == 200:
			_say(ARRIVING)
			_say_how(await _arrive(str(answer[1].token)), was)
			return
		if answer[0] == 410:
			break
	_say(was, "That took too long. Try again.")

func _say_how(why: String, was: int) -> void:
	if why:
		_say(was, why)
	else:
		_say(IN)
		sync()

func cancel() -> void:
	if state in [ASKING, WAITING]:
		_try += 1
		_say(LAPSED if RCPlayer.is_signed_in() else OUT)

# Gets their folder ready before anything else knows about it, so it's never half there. Returns what went wrong.
func _arrive(token: String) -> String:
	var me := await _ask(HTTPClient.METHOD_GET, "/me", null, token)
	var there := await _ask(HTTPClient.METHOD_GET, "/me/robots", null, token)
	if me[0] != 200 or there[0] != 200:
		return _why(me if me[0] != 200 else there)
	var folder := "account-%s-%s" % [RCPlayer.mark(), str(me[1].uid)]
	var to := "user://players/" + folder
	var is_new := int(there[1].revision) == 0
	var before := "user://players/account-%s-%d" % [RCPlayer.mark(), int(me[1].id)] # what they were called at first
	if not is_new and DirAccess.dir_exists_absolute(before) and not DirAccess.dir_exists_absolute(to):
		DirAccess.rename_absolute(before, to)
	while not can_swap.call():
		await get_tree().process_frame
	leaving.emit()
	if not DirAccess.dir_exists_absolute(to):
		var making := to + ".new"
		_clear(making)
		DirAccess.make_dir_recursive_absolute(making + "/garage")
		if not is_new: # a new one starts with nothing, whatever's on this computer
			var why := await _fetch_all(there[1], making + "/garage/", token)
			if why:
				return why
			RCTutorial.set_seen_in(making + "/") # they've played before
		if DirAccess.rename_absolute(making, to) != OK:
			return "Couldn't make a folder for your account."
	while not can_swap.call(): # it's a while since that was asked, if they had to be fetched
		await get_tree().process_frame
	leaving.emit() # and they may have gone on building
	RCPlayer.sign_in(folder, token)
	if not is_new or str(me[1].name) != "Player": # it's their Steam name, unless Steam wouldn't say
		RCPlayer.set_named(str(me[1].name))
	_swap()
	return ""

func _fetch_all(there: Dictionary, into: String, token: String) -> String:
	var base := { robots = {}, order = [] }
	for one: Dictionary in there.all:
		var got := await _ask(HTTPClient.METHOD_GET, "/me/robots/" + str(one.key).uri_encode(), null, token)
		if got[0] == 404: # it's just been deleted
			continue
		if got[0] != 200 or not _is_robot(got[1]):
			return _why(got)
		var parts := _plain(got[1].parts)
		_write(into + str(one.key) + ".json", { version = 1, name = got[1].name, parts = parts })
		base.robots[one.key] = [int(got[1].revision), _mark(str(got[1].name), parts)]
	base.order = there.order.filter(func(key: Variant) -> bool: return base.robots.has(key))
	_write(into + "garage.json", { version = 1, order = base.order, current = "" })
	_write(into + BASE, base)
	return ""

func sign_out() -> void:
	if not state in [IN, LAPSED]:
		return
	leaving.emit()
	if state == IN:
		_say(ARRIVING)
		while _syncing:
			await get_tree().process_frame
		await sync()
		await _ask(HTTPClient.METHOD_POST, "/me/signout")
	leaving.emit()
	RCPlayer.sign_out()
	_swap()
	_say(OUT)

func _swap() -> void:
	RCGarage.forget()
	RCStash.forget()
	RCChallenges.forget()
	_emptying = false
	_marks.clear()
	_looked = false
	_seen = RCGarage.changes
	behind = false
	arrived.emit()

static func _clear(folder: String) -> void:
	if DirAccess.dir_exists_absolute(folder):
		for inside in DirAccess.get_directories_at(folder):
			_clear(folder + "/" + inside)
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder + "/" + file)
		DirAccess.remove_absolute(folder)

static func _write(to: String, what: Dictionary) -> void:
	var file := FileAccess.open(to + ".new", FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(what)):
		push_warning("Couldn't save %s" % to)
		return
	file.close()
	DirAccess.rename_absolute(to + ".new", to)

# --- Matches ---

## A match has paid them, or is about to.
func look_soon(after := 0.0) -> void:
	_look_in = after

## Waits a moment for the server to hear about anything they've just printed, as it checks that they own what's on their robot.
func settle(most := 3.0) -> void:
	var until := Time.get_ticks_msec() + most * 1000.0
	_ask_in = 0.0
	if not _looked:
		look_soon()
	while state == IN and (RCStash.pending or not _looked) and Time.get_ticks_msec() < until:
		await get_tree().process_frame

## Something to show a match server, once, to say who they are. "" if it can't be had, and then trouble says why.
func bring_pass() -> String:
	await settle(6.0)
	var got := await _ask(HTTPClient.METHOD_POST, "/me/pass")
	if got[0] != 200:
		trouble = _why(got)
		if got[0] == 401:
			_wrong(got)
		return ""
	return str(got[1].get("pass", ""))

# --- Robots ---

# Whole numbers, and nothing but rows a robot can have.
static func _plain(parts: Variant) -> Array:
	return (parts as Array).filter(func(row: Variant) -> bool:
		return row is Array and row.size() in [1, 3, 6] and row.all(func(one: Variant) -> bool: return one is float or one is int)).map(func(row: Array) -> Array:
		return row.map(func(one: Variant) -> int: return int(one)))

static func _mark(named: String, parts: Array) -> String:
	return (named + "\n" + JSON.stringify(parts)).md5_text()

static func _is_robot(said: Dictionary) -> bool:
	return said.get("parts") is Array and said.get("name") is String and _good_key.search(str(said.get("key"))) != null

# The mark of the one that's here, or "" if it can't be read.
func _here(key: String) -> String:
	var now := RCGarage.changed(key)
	if not _marks.has(key) or _marks[key][0] != now:
		var parts := _plain(RCGarage.parts_of(key))
		_marks[key] = [now, _mark(RCGarage.name_of(key), parts) if parts else ""]
	return _marks[key][1]

## Sends what's changed here, and fetches what's changed there. If the same robot has in both, they're both kept.
func sync() -> void:
	if _syncing or state == LAPSED or not RCPlayer.token():
		return
	_syncing = true
	var why := await _sync()
	_wait = AGAIN if why else LOOK_EVERY
	_late = why != "" or _seen != RCGarage.changes
	var other := "" if state == LAPSED else await _look()
	_finish(why if why else other)

func _finish(why: String) -> void:
	_syncing = false
	_ask_in = AGAIN if why else 0.0
	if state == LAPSED:
		return
	behind = _late or not RCStash.pending.is_empty()
	trouble = why
	changed.emit()

# --- What they have ---

# Finds out what they have there, as it may have been spent on another computer, and then asks for whatever's been done here.
func _look() -> String:
	var got := await _ask(HTTPClient.METHOD_GET, "/me")
	if got[0] != 200:
		return _wrong(got)
	_looked = true
	RCStash.answered("", got[1])
	var who := RCPlayer.id()
	var things := await _ask(HTTPClient.METHOD_GET, "/me/challenges") # a service from before there were any hasn't got it, and that's fine
	if things[0] == 200 and who == RCPlayer.id():
		RCChallenges.answered(things[1])
	return await _ask_for()

## Changes one of today's challenges for another. Returns what went wrong.
func swap_challenge(slot: int) -> String:
	if state != IN:
		return AGAIN_PLEASE
	var who := RCPlayer.id()
	var got := await _ask(HTTPClient.METHOD_POST, "/me/challenges/swap", { slot = slot })
	if who != RCPlayer.id():
		return ""
	if got[0] != 200:
		return _why(got)
	RCChallenges.answered(got[1])
	return ""

func _ask_for() -> String:
	while RCStash.pending:
		var change := RCStash.pending[0]
		var got := await _ask(HTTPClient.METHOD_POST, "/me/" + change.what, change)
		if got[0] == 200:
			RCStash.answered(change.request, got[1])
		elif got[0] in [400, 404, 409]: # it never will, so it's as if it hadn't been done
			var now := await _ask(HTTPClient.METHOD_GET, "/me")
			if now[0] != 200:
				return _wrong(now)
			RCStash.answered(change.request, now[1])
			refused.emit(str(got[1].get("error", "This server can't do that")))
		else:
			return _wrong(got)
	return ""

# What went wrong, and if it's that they aren't signed in any more, sees to that.
func _wrong(got: Array) -> String:
	if got[0] != 401:
		return _why(got)
	leaving.emit() # while it can still be saved
	RCPlayer.sign_in(RCPlayer.id(), "")
	_emptying = true
	_say(LAPSED, AGAIN_PLEASE)
	return "lapsed"

func _sync() -> String:
	var who := RCPlayer.id()
	_seen = RCGarage.changes
	var got := await _ask(HTTPClient.METHOD_GET, "/me/robots")
	if got[0] != 200:
		return _wrong(got)
	var there := {}
	for one: Dictionary in got[1].all:
		if _good_key.search(str(one.key)):
			there[one.key] = int(one.revision)
	var file := RCPlayer.folder() + "garage/" + BASE
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	var base: Dictionary = read if read is Dictionary and read.get("robots") is Dictionary and read.get("order") is Array else { robots = {}, order = [] }
	if int(got[1].revision) < int(base.get("revision", 0)): # it's been put back to how it was before, so what's missing there wasn't deleted
		base = { robots = {}, order = [] }
	var was := base.hash()
	base.revision = int(got[1].revision)
	var moved: bool = Array(RCGarage.keys()) != base.order
	var all := {}
	for key: String in Array(RCGarage.keys()) + base.robots.keys() + there.keys():
		all[key] = true
	var why := ""
	var brought := [false]
	_both = ""
	if base.get("name") != RCPlayer.named():
		var named := RCPlayer.named()
		var said := await _ask(HTTPClient.METHOD_POST, "/me/name", { name = named })
		if said[0] in [200, 204, 409]: # there's no use asking again if it doesn't like it
			base.name = named
	for key: String in all:
		if not _good_key.search(key):
			continue
		if not _marks.has(key):
			await get_tree().process_frame # one a frame, the first time
		var wrong := await _sync_one(key, there.get(key, 0), base.robots, brought)
		if RCPlayer.id() != who:
			return ""
		if base.hash() != was:
			_write(file, base)
			was = base.hash()
		why = wrong if wrong else why
	if not moved:
		RCGarage.arrange(got[1].order)
	var order := Array(RCGarage.keys()).filter(func(key: String) -> bool: return base.robots.has(key))
	if order != got[1].order:
		var put := await _ask(HTTPClient.METHOD_PUT, "/me/order", { order = order })
		if put[0] != 204:
			why = _why(put)
	if not why and RCPlayer.id() == who:
		base.order = Array(RCGarage.keys())
		if base.hash() != was:
			_write(file, base)
	if brought[0]:
		fetched.emit(_both)
	return why

# Now is its revision there, or 0. Base has [revision, mark] of each as it was when they were last the same.
func _sync_one(key: String, now: int, base: Dictionary, brought: Array) -> String:
	var was: Array = base.get(key, [0, ""])
	var there_too := now != int(was[0])
	if not key in RCGarage.keys():
		if now == 0:
			base.erase(key)
		elif RCGarage.was_deleted(key) and not there_too:
			var gone := await _ask(HTTPClient.METHOD_DELETE, "/me/robots/%s?seen=%d" % [key, now])
			if gone[0] == 204:
				base.erase(key)
			elif gone[0] != 412: # or it's changed since, so it comes back next time
				return _why(gone)
		else:
			return await _bring(key, base, brought)
		return ""
	var here := _here(key)
	if not here: # it can't be read, so what's there is better
		return await _bring(key, base, brought) if now else ""
	var here_too: bool = here != was[1]
	if not there_too:
		return await _send(key, now, base) if here_too else ""
	if now == 0:
		if here_too: # deleted there, but there's been more done to it here
			return await _send(key, 0, base)
		if _can_touch(key, here):
			var out := key == RCGarage.current()
			RCGarage.remove(key)
			base.erase(key)
			if out:
				swapped.emit()
			brought[0] = true
		return ""
	return await _bring(key, base, brought, here if here_too else "")

func _send(key: String, seen: int, base: Dictionary) -> String:
	var parts := _plain(RCGarage.parts_of(key))
	var named := RCGarage.name_of(key)
	var got := await _ask(HTTPClient.METHOD_PUT, "/me/robots/" + key, { name = named, parts = parts, base = seen })
	if got[0] == 200:
		base[key] = [int(got[1].revision), _mark(named, parts)]
	return "" if got[0] in [200, 412] else _why(got) # 412 is that it's just changed there: next time

# Mine is the mark of the one here, if that's changed too.
func _bring(key: String, base: Dictionary, brought: Array, mine := "") -> String:
	var got := await _ask(HTTPClient.METHOD_GET, "/me/robots/" + key)
	if got[0] == 404:
		return ""
	if got[0] != 200 or not _is_robot(got[1]):
		return _why(got)
	var parts := _plain(got[1].parts)
	var mark := _mark(str(got[1].name), parts)
	var here := _here(key) if key in RCGarage.keys() else ""
	if here != mark:
		if here and not _can_touch(key, mine if mine else str(base.get(key, [0, ""])[1])):
			return ""
		if mine:
			_both = RCGarage.name_of(key)
			if not RCGarage.add(_both.left(RCGarage.NAME_LENGTH - 11) + " other copy", _plain(RCGarage.parts_of(key)), key):
				RCGarage.set_aside(key)
		if not RCGarage.put(key, str(got[1].name), parts):
			return "Couldn't save a robot on this computer."
		brought[0] = true
		if key == RCGarage.current():
			swapped.emit()
	base[key] = [int(got[1].revision), mark]
	return ""

# Whether the one here is still what it was when that was decided, and isn't being built.
func _can_touch(key: String, mark: String) -> bool:
	if key == RCGarage.current():
		if not can_change.call():
			return false
		leaving.emit()
	return _here(key) == mark
