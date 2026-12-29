class_name RCKeys
## Every control, and the keys and mouse buttons it's on. Anything that wants to know asks here by the control's name, so all of
## them can be changed (build/keys_menu.gd). Changes are kept in user://controls.cfg.
## A key is known by where it is on the keyboard (its physical keycode), so the defaults are in the same place on any layout; what
## it's called comes from the layout. Shift, Ctrl and Alt can be added to one with Godot's masks.

const FILE := "user://controls.cfg"
const MOUSE := 1 << 30 # added to a mouse button's number
const MODIFIERS := { KEY_CTRL: KEY_MASK_CTRL, KEY_ALT: KEY_MASK_ALT, KEY_SHIFT: KEY_MASK_SHIFT }
const MASKS := KEY_MASK_CTRL | KEY_MASK_ALT | KEY_MASK_SHIFT
const LMB := MOUSE | MOUSE_BUTTON_LEFT
const RMB := MOUSE | MOUSE_BUTTON_RIGHT
const MMB := MOUSE | MOUSE_BUTTON_MIDDLE
const WHEEL_UP := MOUSE | MOUSE_BUTTON_WHEEL_UP
const WHEEL_DOWN := MOUSE | MOUSE_BUTTON_WHEEL_DOWN

## Where each works: while building, while driving, or in both. The same key can do one thing in each of the first two.
enum { BUILDING, DRIVING, ALWAYS }
## Section -> control -> [what it's called, where it works, up to two keys].
const LIST := {
	"FLYING ROUND THE BAY": {
		fly_ahead = ["Forward", BUILDING, KEY_W], fly_back = ["Back", BUILDING, KEY_S], fly_left = ["Left", BUILDING, KEY_A],
		fly_right = ["Right", BUILDING, KEY_D], fly_up = ["Up", BUILDING, KEY_SPACE], fly_down = ["Down", BUILDING, KEY_SHIFT],
	},
	"PARTS": {
		place = ["Place", BUILDING, LMB], remove = ["Remove", BUILDING, RMB], copy = ["Copy", BUILDING, MMB],
		turn = ["Turn", BUILDING, KEY_R, WHEEL_UP], turn_back = ["Turn back", BUILDING, WHEEL_DOWN], other_hand = ["Left / right plate", BUILDING, KEY_X], mirror = ["Mirror", BUILDING, KEY_M],
		shapes = ["Show hitboxes", BUILDING, KEY_F4], balance = ["Show centre of mass", BUILDING, KEY_F5],
	},
	"YOUR ROBOT": {
		raise = ["Raise", BUILDING, KEY_PERIOD], lower = ["Lower", BUILDING, KEY_COMMA], slide_ahead = ["To the window", BUILDING, KEY_UP],
		slide_back = ["From the window", BUILDING, KEY_DOWN], slide_left = ["Left", BUILDING, KEY_LEFT], slide_right = ["Right", BUILDING, KEY_RIGHT],
		centre = ["Centre", BUILDING, KEY_HOME], undo = ["Undo", BUILDING, KEY_MASK_CTRL | KEY_Z],
		redo = ["Redo", BUILDING, KEY_MASK_CTRL | KEY_Y, KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_Z],
	},
	"OPEN": {
		inventory = ["Inventory", BUILDING, KEY_Q], garage = ["Garage", BUILDING, KEY_G], edit = ["Edit robot", BUILDING, KEY_E], forge = ["Forge", BUILDING, KEY_F], blueprints = ["Blueprints", BUILDING, KEY_B], accent = ["Accent colour", BUILDING, KEY_C], delete = ["Delete robot", BUILDING, KEY_DELETE],
		test_robot = ["Test robot", BUILDING, KEY_F2],
	},
	"DRIVING": {
		ahead = ["Forward", DRIVING, KEY_W], back = ["Back", DRIVING, KEY_S], left = ["Left", DRIVING, KEY_A], right = ["Right", DRIVING, KEY_D],
		higher = ["Higher / jump", DRIVING, KEY_SPACE], lower_down = ["Lower / crouch", DRIVING, KEY_SHIFT], fire = ["Fire", DRIVING, LMB],
		second = ["Zoom / heal all", DRIVING, RMB], reload = ["Reload", DRIVING, KEY_R], spot = ["Spot enemy", DRIVING, KEY_Q], flip = ["Flip upright", DRIVING, KEY_F],
	},
	"ANYWHERE": {
		hide = ["Hide the screen", ALWAYS, KEY_F1], slim = ["Slim models", ALWAYS, KEY_F3], fullscreen = ["Fullscreen", ALWAYS, KEY_F11],
	},
	"VIEW": {
		closer = ["Camera closer", DRIVING, WHEEL_UP], further = ["Camera further", DRIVING, WHEEL_DOWN],
		view_up = ["Camera higher", DRIVING, KEY_MASK_ALT | WHEEL_UP], view_down = ["Camera lower", DRIVING, KEY_MASK_ALT | WHEEL_DOWN],
		sky = ["From the sky", DRIVING, KEY_V], swap_sky = ["Other sky", DRIVING, KEY_K], scores = ["Scores", DRIVING, KEY_TAB], map = ["Big map", DRIVING, KEY_M],
		leave = ["Back to the bay", DRIVING, KEY_T], hitboxes = ["Show hitboxes", DRIVING, KEY_F4],
	},
	"GO TO": {
		test_area = ["Test area", BUILDING, KEY_T],
		multiplayer = ["Multiplayer", BUILDING, KEY_N],
	},
}
## These work for as long as they're held, which the wheel can't be.
const HELD: Array[String] = ["fly_ahead", "fly_back", "fly_left", "fly_right", "fly_up", "fly_down", "slide_ahead", "slide_back", "slide_left", "slide_right",
	"ahead", "back", "left", "right", "higher", "lower_down", "fire", "second", "scores"]
## These go by the letter on the key, wherever that is.
const LETTERS: Array[String] = ["undo", "redo"]
const SHORT := { KEY_ESCAPE: "ESC", KEY_SPACE: "SPACE", KEY_SHIFT: "SHIFT", KEY_CTRL: "CTRL", KEY_ALT: "ALT", KEY_META: "WIN", KEY_MENU: "MENU", KEY_TAB: "TAB",
	KEY_CAPSLOCK: "CAPS", KEY_ENTER: "ENTER", KEY_BACKSPACE: "BACK", KEY_DELETE: "DEL", KEY_INSERT: "INS", KEY_HOME: "HOME", KEY_END: "END", KEY_PAGEUP: "PGUP",
	KEY_PAGEDOWN: "PGDN", KEY_UP: "↑", KEY_DOWN: "↓", KEY_LEFT: "←", KEY_RIGHT: "→", KEY_PRINT: "PRT", KEY_SCROLLLOCK: "SCR", KEY_PAUSE: "PAU",
	KEY_NUMLOCK: "NUM", KEY_KP_DIVIDE: "NUM /", KEY_KP_MULTIPLY: "NUM *", KEY_KP_SUBTRACT: "NUM -", KEY_KP_ADD: "NUM +", KEY_KP_ENTER: "NUM ENT",
	KEY_KP_PERIOD: "NUM .", LMB: "LMB", RMB: "RMB", MMB: "MMB", WHEEL_UP: "WHEEL ↑", WHEEL_DOWN: "WHEEL ↓", MOUSE | MOUSE_BUTTON_XBUTTON1: "MOUSE 4", MOUSE | MOUSE_BUTTON_XBUTTON2: "MOUSE 5" }
## In a sentence, where that's not how you'd say it.
const LONG := { LMB: "left click", RMB: "right click", MMB: "middle click", WHEEL_UP: "wheel up", WHEEL_DOWN: "wheel down", KEY_UP: "Up", KEY_DOWN: "Down",
	KEY_LEFT: "Left", KEY_RIGHT: "Right", KEY_PRINT: "Print Screen", KEY_SCROLLLOCK: "Scroll Lock", KEY_PAUSE: "Pause", KEY_CAPSLOCK: "Caps Lock", KEY_META: "Windows",
	KEY_BACKSPACE: "Backspace", KEY_DELETE: "Delete", KEY_INSERT: "Insert", KEY_PAGEUP: "Page Up", KEY_PAGEDOWN: "Page Down" }

static var version := 0 # goes up whenever one changes, for anything that shows them
static var _info := {}  # control -> its row in LIST
static var _keys := {}  # control -> its two keys, 0 for none
static var _said := {}

# --- Asking ---

## Whether an event is a control being pressed. A key that also has a control with Shift, say, does only that one with it held.
static func is_it(event: InputEvent, what: String) -> bool:
	if not event.is_pressed():
		return false
	var code := code_of(event)
	if not code:
		return false
	var with := _mods_of(event) & ~int(MODIFIERS.get(code, 0))
	var mine := keys(what)
	if code | with in mine:
		return true
	if not with or not code in mine:
		return false
	if not code & MOUSE:
		for key: int in [KEY_CTRL, KEY_ALT]:
			if with & MODIFIERS[key] and users(key, ALWAYS).is_empty():
				return false # Ctrl+R isn't R, unless Ctrl does something by itself
	return users(code | with, _info[what][1]).is_empty()

## Whether a control is down now.
static func held(what: String) -> bool:
	for code: int in keys(what):
		if code and _is_down(code & ~MASKS) and MODIFIERS.keys().all(func(key: int) -> bool: return not code & MODIFIERS[key] or Input.is_key_pressed(key)):
			return true
	return false

static func axis(plus: String, minus: String) -> float:
	return float(held(plus)) - float(held(minus))

## Ctrl or Alt is down as part of some shortcut, not because something is on that key alone.
static func chording() -> bool:
	for key: int in [KEY_CTRL, KEY_ALT]:
		if Input.is_key_pressed(key) and users(key, ALWAYS).is_empty():
			return true
	return false

static func _is_down(code: int) -> bool:
	if code & MOUSE:
		var button := code & ~MOUSE
		return not button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and Input.is_mouse_button_pressed(button)
	return Input.is_physical_key_pressed(code)

## The key or button an event is about, without what's held with it. 0 if it isn't about one.
static func code_of(event: InputEvent) -> int:
	if event is InputEventKey:
		return event.physical_keycode if event.physical_keycode else event.keycode
	if event is InputEventMouseButton and event.button_index <= MOUSE_BUTTON_XBUTTON2 and not event.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		return MOUSE | event.button_index
	return 0

static func _mods_of(event: InputEventWithModifiers) -> int:
	return (KEY_MASK_CTRL if event.ctrl_pressed else 0) | (KEY_MASK_ALT if event.alt_pressed else 0) | (KEY_MASK_SHIFT if event.shift_pressed else 0)

static func whole_code_of(event: InputEvent) -> int:
	var code := code_of(event)
	return code | _mods_of(event) & ~int(MODIFIERS.get(code, 0)) if code else 0

## A control's two keys, 0 for none.
static func keys(what: String) -> Array:
	if not _keys:
		_load()
	return _keys[what]

## The controls on exactly this key that could clash with one that works there.
static func users(code: int, where: int) -> Array[String]:
	var found: Array[String] = []
	if not _keys:
		_load()
	for what: String in _keys:
		if code in _keys[what] and (_info[what][1] == where or where == ALWAYS or _info[what][1] == ALWAYS):
			found.append(what)
	return found

## The others that would happen too.
static func clashes(what: String, code: int) -> Array[String]:
	var found := users(code, _info[what][1])
	found.erase(what)
	return found

## Everything a key has a part in: [control, its whole code] each.
static func uses(key: int) -> Array:
	var found := []
	keys("fire") # loads them, if nothing has yet
	for what: String in _info:
		for code: int in _keys[what]:
			if code and (code & ~MASKS == key or code & int(MODIFIERS.get(key, 0))):
				found.append([what, code])
	return found

static func title(what: String) -> String:
	return _info[what][0]

static func where(what: String) -> int:
	return _info[what][1]

# --- What they're called ---

## What's printed on a key, going by the keyboard layout that's in use.
static func cap(key: int) -> String:
	if SHORT.has(key):
		return SHORT[key]
	if key >= KEY_KP_0 and key <= KEY_KP_9:
		return "NUM %d" % (key - KEY_KP_0)
	var printed := key
	if DisplayServer.get_name() != "headless" and key < KEY_SPECIAL:
		var says := int(DisplayServer.keyboard_get_label_from_physical(key as Key))
		if says > 32:
			printed = says
	return char(printed).to_upper() if printed < KEY_SPECIAL else OS.get_keycode_string(printed as Key).to_upper()

## Short, for a key cap: "CTRL+Z".
static func short(code: int) -> String:
	return "+".join(caps(code).map(cap))

## The keys to press for it: Ctrl, then Z.
static func caps(code: int) -> Array:
	var list := MODIFIERS.keys().filter(func(key: int) -> bool: return code & MODIFIERS[key])
	return list + [code & ~MASKS] if code else []

## For a sentence: "Shift+T", "right click".
static func says(what: String) -> String:
	if not _said.has(what):
		var code: int = keys(what)[0] if keys(what)[0] else keys(what)[1]
		_said[what] = "+".join(caps(code).map(func(key: int) -> String: return LONG.get(key, cap(key).capitalize() if cap(key).length() > 3 else cap(key)))) if code else "(no key)"
	return _said[what]

## Several that belong together: "WASD".
static func say_all(list: Array) -> String:
	var said := list.map(says)
	return ("" if said.all(func(one: String) -> bool: return one.length() == 1) else " ").join(said)

## Puts the keys into some text: "{fire} to fire". "{^fire}" starts a sentence.
static func fill(text: String) -> String:
	if not text.contains("{"):
		return text
	keys("fire")
	for what: String in _info:
		text = text.replace("{%s}" % what, says(what)).replace("{^%s}" % what, says(what).left(1).to_upper() + says(what).substr(1))
	return text

# --- Changing them ---

static func put(what: String, slot: int, code: int) -> void:
	var mine := keys(what)
	mine[slot] = code
	if code and mine[1 - slot] == code:
		mine[1 - slot] = 0
	_save()

static func reset() -> void:
	keys("fire") # loads them, if nothing has yet
	for what: String in _info:
		_keys[what] = _start(what)
	_save()

static func is_changed(what: String) -> bool:
	return keys(what) != _start(what)

static func _start(what: String) -> Array:
	var row: Array = _info[what]
	var list := [int(row[2]), int(row[3]) if row.size() > 3 else 0]
	if what in LETTERS and DisplayServer.get_name() != "headless":
		for i in 2:
			for key in range(KEY_A, KEY_Z + 1):
				if list[i] and DisplayServer.keyboard_get_label_from_physical(key as Key) == list[i] & ~MASKS:
					list[i] = list[i] & MASKS | key
					break
	return list

static func _load() -> void:
	for section: Dictionary in LIST.values():
		_info.merge(section)
	var file := ConfigFile.new()
	file.load(FILE) # there isn't one until something's changed
	for what: String in _info:
		var kept: Variant = file.get_value("keys", what, [])
		var known: bool = kept is Array and kept.size() == 2 and kept.all(func(code: Variant) -> bool: return code is int)
		_keys[what] = kept.duplicate() if known else _start(what)

static func _save() -> void:
	version += 1
	_said.clear()
	var file := ConfigFile.new()
	file.load(FILE)
	if file.has_section("keys"):
		file.erase_section("keys")
	for what: String in _info: # only what's been changed, so new defaults still reach everyone
		if is_changed(what):
			file.set_value("keys", what, _keys[what])
	file.save(FILE)

## Something else to remember about the keyboard: how its picture looks.
static func look(what: String, otherwise: Variant) -> Variant:
	var file := ConfigFile.new()
	file.load(FILE)
	return file.get_value("picture", what, otherwise)

static func set_look(what: String, to: Variant) -> void:
	var file := ConfigFile.new()
	file.load(FILE)
	file.set_value("picture", what, to)
	file.save(FILE)
