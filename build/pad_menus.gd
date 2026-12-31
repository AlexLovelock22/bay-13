class_name RCPadMenus
extends CanvasLayer
## The menus with a controller: jumps from one thing to the next with the left stick or the D-pad, and draws a frame round the one it's on.
## It puts the mouse pointer there and clicks with it, so everything lights up and works just as it does with a mouse. Only the few buttons
## that do something by themselves, like going from tab to tab, are done here. build/gamepad.gd says what the sticks and buttons are doing.

const FIRST := 0.32 # seconds a stick's held before it goes on by itself
const AGAIN := 0.11 # and between one step and the next after that
const SLIDE := 0.05 # the same along a slider
const PUSHED := 0.55 # how far over a stick has to be
const TURN := 130.0 # degrees a second, round the robot
const PAN := 1000.0 # pixels a second, over the blueprints
const PAGES := ["garage", "inventory", "forge", "blueprints", "friends"] # as LB and RB go through them
const WAYS := { JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT, JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN }
const HIDDEN: Array[Input.CursorShape] = [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_IBEAM]

var _frame := Control.new()
var _version := -1 # of the keys on the Back buttons
var _shown := Rect2() # where the frame is, on its way to what it's round
var _on := {} # what it's on: `who`, the control, and `tag`, which part of it if there's more than one thing on it
var _where := "" # which menu that's in
var _heard: Array[InputEventJoypadButton] = [] # since the last frame
var _way := Vector2.ZERO
var _again_in := 0.0
var _fresh := false # a stick that was held as the menu opened has to be let go first
var _put := Vector2.INF # where the pointer was last put
var _down := Callable() # what to do when A's let go
var _slid: RCSlider # it's been moved, and is still to be told that's all
var _blank: ImageTexture
var _is_hidden := false

@onready var _garage: RCGarageMenu = $"../Garage"
@onready var _builder: RCBuilder = $"../Builder"
@onready var _lobby: RCLobby = $"../Lobby"
@onready var _tutorial: RCTutorial = $"../Tutorial"
@onready var _gate: RCGate = $"../Gate"
@onready var _settings: RCSettings = get_parent()._settings

func _ready() -> void:
	layer = 21 # over all of them
	process_mode = PROCESS_MODE_ALWAYS # the test area stops while the settings are open
	_blank = ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	add_child(_frame)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.draw.connect(_draw_frame)
	_frame.hide()

# --- Which menu ---

## The one that's on top, and what's on it. Nothing if there isn't one: then the buttons are for building or driving.
func _menu() -> String:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or RCCurtain.is_up():
		return ""
	if _settings.is_open():
		return "complaint" if _settings._complaint.visible else "settings " + _settings._tab
	if _gate.visible:
		return "gate"
	if _lobby.is_open():
		return "lobby"
	if _garage._open:
		if _garage._page == "friends" and _garage._people.is_reporting():
			return "complaint"
		return "sure" if _garage._sure.visible else "accents" if _garage._accents.is_open() else "all" if _garage._all.is_open() else _garage._page
	if _builder._hud.inventory.is_asking():
		return "delete"
	if _builder._hud.inventory.is_open():
		return "inventory"
	return "colours" if _builder._hud.accents.is_open() else ""

func _roots() -> Array:
	match _where.get_slice(" ", 0):
		"settings": return [_settings._root]
		"complaint": return [_settings._complaint if _settings.is_open() else _garage._people._complaint]
		"gate": return [_gate._root]
		"lobby": return [_lobby._page]
		"sure": return [_garage._sure]
		"accents": return [_garage._accents]
		"all": return [_garage._all]
		"delete": return [_builder._hud.inventory._sure]
		"inventory": return [_builder._hud.inventory, _garage._over_parts]
		"colours": return [_builder._hud.accents]
	return [_garage._root]

func _shelf() -> RCPartShelf:
	return _garage._forge._shelf if _where == "forge" else _builder._hud.inventory._shelf if _where == "inventory" else null

# The tutorial only lets you use what it's lit up.
func _is_taught() -> bool:
	return _tutorial.is_running() and _tutorial.visible

# --- What there is to go to ---

func _things() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for root: Node in _roots():
		_look_in(root, found)
	if _is_taught():
		var step: Dictionary = _tutorial._steps[_tutorial._at]
		var use: Array = step.at.call().get("use", []) if step.has("at") else []
		found = found.filter(func(one: Dictionary) -> bool: return use.any(func(lit: Rect2) -> bool: return lit.has_point(_rect(one).get_center())))
		_look_in(_tutorial._card, found)
	return found

func _look_in(node: Node, found: Array[Dictionary]) -> void:
	var one := node as Control
	if one and not one.visible:
		return
	if one is BaseButton:
		if one.mouse_filter != Control.MOUSE_FILTER_IGNORE and (not one.disabled or one is RCPartTile): # you can still read about those
			found.append({ who = one, tag = null })
	elif one is RCSlider or one is RCHold:
		found.append({ who = one, tag = null })
	else:
		for tag: Variant in _tags(one):
			found.append({ who = one, tag = tag })
	if not (one is ScrollBar):
		for child in node.get_children():
			_look_in(child, found)

# The ones that draw several things to click themselves.
func _tags(on: Control) -> Array:
	if on is RCSideRail:
		return RCSideRail.tabs().filter(func(tab: String) -> bool: return tab != on.here and (tab != "challenges" or RCChallenges.today)) if on.coming >= 1.0 else []
	if on is RCBayWheel:
		return on.shown()
	if on is RCSectionBays:
		return on.names
	if on is RCForge.Switch:
		return RCForge.Switch.MODES
	if on is RCModeCards:
		return range(on._cards.size())
	if on is RCQueueBoard: # its tiers, and then the robots under them, from 100
		return range(1, RCTiers.COUNT + 1) + range(mini(on._room(), on._listed().size() - on._first)).map(func(row: int) -> int: return 100 + row)
	if on is RCBlueprints:
		return on._spots.keys()
	return []

## Where it is on the screen.
func _rect(one: Dictionary) -> Rect2:
	var on: Control = one.who
	var at := Rect2(Vector2.ZERO, on.size)
	var tag: Variant = one.tag
	if on is RCSideRail:
		at = on.place(tag)
	elif on is RCBayWheel:
		at = on.box_of(tag)
	elif on is RCSectionBays:
		at = on.place(tag)
	elif on is RCForge.Switch:
		at = Rect2(on.size.x / 2.0 * RCForge.Switch.MODES.find(tag), 0.0, on.size.x / 2.0, on.size.y)
	elif on is RCModeCards:
		var card: Control = on._cards[tag]
		var from := RCModeCards.OFF if tag == 0 else 0.0 # that much of the first is off the screen
		at = Rect2(card.position + Vector2(from, 0.0), card.size - Vector2(from, 0.0))
	elif on is RCQueueBoard:
		var top: float = on._robot_top(tag - 100) if tag >= 100 else RCQueueBoard._top(tag)
		var tall := RCQueueBoard.ROBOT if tag >= 100 else RCQueueBoard.ROW
		var from: float = on._left(top + tall / 2.0) + RCQueueBoard.EDGE
		at = Rect2(from, top, on.size.x - 56.0 - from, tall) # its right side's off the screen
	elif on is RCBlueprints:
		at = on._box_of(tag)
	return on.get_global_transform_with_canvas() * at

func _is_there(one: Dictionary) -> bool:
	return not one.is_empty() and is_instance_valid(one.who) and one.who.is_visible_in_tree() and (one.tag == null or one.tag in _tags(one.who))

## Where to start on a menu.
func _start() -> Dictionary:
	var things := _things()
	if not things:
		return {}
	var who: Control
	var tag: Variant = null
	if not _is_taught():
		match _where:
			"garage":
				who = _garage._wheel
				tag = RCGarage.current()
			"all": who = _garage._tile_of(RCGarage.current())
			"sure": who = _garage._sure._keep
			"delete": who = _builder._hud.inventory._sure._keep
			"accents": who = _garage._accents._swatches[_garage._accents._was]
			"colours": who = _builder._hud.accents._swatches[_builder._hud.accents._was]
			"lobby": who = _lobby._play
			"blueprints":
				who = _garage._blueprints
				tag = _garage._blueprints._place_of(_garage._blueprints._chosen)
			"friends": who = _garage._people.first()
			"forge", "inventory":
				var shelf := _shelf()
				var kind: int = _garage._forge._chosen if _where == "forge" else _builder._hud.inventory._held
				who = shelf.tiles.get(kind)
				if not who or not who.is_visible_in_tree(): # it's in another section
					who = shelf.tiles[shelf._kinds()[0]]
	for one in things:
		if one.who == who and one.tag == tag:
			return one
	if _where.begins_with("settings"): # past the tabs
		things = things.filter(func(one: Dictionary) -> bool: return not _settings._tabs.is_ancestor_of(one.who))
	things.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var one := _rect(a).get_center()
		var two := _rect(b).get_center()
		return one.x < two.x if absf(one.y - two.y) < 8.0 else one.y < two.y)
	return things[0] if things else {}

# --- What the buttons do ---

## A row of them, for whatever it's on. The rail and some buttons have theirs on already.
func _hints() -> Array:
	var list := []
	var a := _does()
	if a:
		list.append([[RCPadIcons.DPAD if _on.get("who") is RCSlider else JOY_BUTTON_A], a])
	if not _where in ["garage", "gate"]:
		list.append([[JOY_BUTTON_B], "Back"])
	if _where.begins_with("settings"):
		list.append([[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Tab"])
		if _where.ends_with("Controls"):
			list.append([[JOY_BUTTON_X], "Take off"]) # build/keys_menu.gd does that itself
	elif _is_taught():
		return list
	elif _where == "lobby":
		list.append([[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER], "Mode"])
	elif _shelf():
		list.append([[RCGamepad.LT, RCGamepad.RT], "Section"])
	elif _where in ["garage", "blueprints"]:
		if _where == "garage":
			list.append([[JOY_BUTTON_X], "Colour"])
		list.append([[RCGamepad.LT, RCGamepad.RT], "Zoom"])
		list.append([[RCPadIcons.RIGHT], "Look round" if _where == "garage" else "Move"])
	return list

# What A does to it.
func _does() -> String:
	if not _is_there(_on):
		return ""
	var on: Control = _on.who
	if on is RCSlider:
		return "Change"
	if on is RCHold:
		return "Hold"
	if on is RCPlayButton:
		return on.says.capitalize()
	if on is RCModeCards:
		return "Play" if _on.tag == on.at else "Choose"
	if on is RCRobotTile:
		return "New robot" if not on.key else "Build" if on.key == RCGarage.current() else "Take out"
	if on is RCBayWheel:
		return "See them all" if _on.tag == "all" else "New robot" if not _on.tag else "Build" if _on.tag == RCGarage.current() else "Take out"
	if _is_taught():
		return "Select"
	if _where == "forge" and on is RCPartTile:
		var forge := _garage._forge
		return ("Hold to print" if forge._mode == "print" else "Hold to salvage") if forge._buying.visible else "See its blueprint" if forge._other.visible else ""
	if on is RCBlueprints:
		return "Hold to unlock" if on._hold.visible else "Go and print it" if on._next.visible else ""
	return _builder._hud.inventory.does(on.part) if on is RCLocker else "Select"

func _draw_hints() -> void:
	var view := get_viewport().get_visible_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0)
	if _where == "garage": # under what they've got to spend
		RCPadIcons.row(_frame, _hints(), Vector2(view.x - 52.0 * by, 106.0 * by), 19.0 * by, 1.0)
	elif _where == "inventory" or _where in PAGES: # in the corner, under what's on the right
		RCPadIcons.row(_frame, _hints(), Vector2(view.x - 52.0 * by, view.y - 34.0 * by), 19.0 * by, 1.0)
	elif _where == "lobby": # across from Back
		RCPadIcons.row(_frame, _hints(), Vector2(48.0 * by, 60.0 * by), 19.0 * by, 0.0)
	else:
		RCPadIcons.row(_frame, _hints(), Vector2(view.x / 2.0, view.y - 19.0 * by), 19.0 * by, 0.5)

## The nearest thing that way: what's straight on counts for more than what's near but off to one side.
func _next(way: Vector2) -> Dictionary:
	var from := _rect(_on)
	var best := {}
	var least := INF
	var down_here: Control = _garage._forge._side if _on.who is RCForge.Switch and way.y > 0.0 else null # rather than back to the lockers, which are nearer
	for one in _things():
		if one.who == _on.who and one.tag == _on.tag or down_here and not down_here.is_ancestor_of(one.who):
			continue
		var to := _rect(one)
		var gap := to.get_center() - from.get_center()
		var along := gap.dot(way)
		if along < 6.0:
			continue
		var across := int(way.x != 0.0) # the other axis: 0 is x
		var between := maxf(along - (from.size[1 - across] + to.size[1 - across]) / 2.0, 0.0)
		var off := maxf(absf(gap[across]) - (from.size[across] + to.size[across]) / 2.0, 0.0)
		if off > along * 3.0:
			continue
		var far := between + off * 2.5 + absf(gap[across]) * 0.3
		if far < least:
			least = far
			best = one
	return best

# --- Going there ---

func _go_to(one: Dictionary) -> void:
	_let_go()
	_on = one
	if not one:
		return
	var on: Control = one.who
	if on is RCRobotTile:
		_garage._all.show_tile(on)
	elif on is RCPartTile:
		if _where == "forge" and not _is_taught():
			_garage._forge._choose(on.part) # as its keys do
		_shelf().show_part(on.part)
	elif _where == "friends":
		_garage._people.reveal(on)
	elif on is RCBlueprints:
		if not _is_taught():
			on._pick(one.tag)
		on._look_at(one.tag)

# Keeps the pointer on it, wherever it's slid or scrolled to.
func _point() -> void:
	var at := _rect(_on).get_center()
	if at.distance_to(_put) < 1.5 or not get_viewport().get_visible_rect().has_point(at):
		return
	_put = at
	RCGamepad.is_pointing()
	get_viewport().warp_mouse(at)
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	_send(event)

func _click(on: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if on else 0
	event.pressed = on
	event.position = _put
	event.global_position = _put
	_send(event)

func _send(event: InputEvent) -> void:
	RCGamepad.faking = true
	get_viewport().push_input(event, true)
	RCGamepad.faking = false

func _escape() -> void:
	for on: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.pressed = on
		_send(event)

# --- The buttons ---

func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if not button or RCGamepad.is_away():
		return
	if _menu() or not button.pressed and button.button_index == JOY_BUTTON_A and _down:
		_heard.append(button) # not in the middle of another event
		if _menu():
			get_viewport().set_input_as_handled()

func _press(button: JoyButton) -> void:
	var by := int(button == JOY_BUTTON_RIGHT_SHOULDER) - int(button == JOY_BUTTON_LEFT_SHOULDER)
	if button == JOY_BUTTON_A:
		_use()
	elif button == JOY_BUTTON_B:
		if not _where in ["garage", "gate"]: # there's nowhere to go back to
			_escape()
	elif _where.begins_with("settings"):
		if by:
			var tabs: Array = RCSettings.TABS.keys()
			_settings._show_tab(tabs[posmod(tabs.find(_settings._tab) + by, tabs.size())])
			RCSound.menu("press")
	elif _is_taught():
		return
	elif _where == "lobby":
		if by:
			_lobby._cards.pick(_lobby._cards.at + by)
	elif _where in PAGES:
		if by:
			_go_to_page(PAGES[posmod(PAGES.find(_where) + by, PAGES.size())])
		elif button == JOY_BUTTON_X and _where == "garage":
			_garage._choose_accent()
		elif button == JOY_BUTTON_Y:
			if _where == "inventory":
				_builder.show_inventory(false)
			else:
				_go_to_page("inventory")
		elif button == JOY_BUTTON_BACK:
			_go_to_page("test")
		elif button == JOY_BUTTON_START:
			_go_to_page("settings")
		elif button in [RCGamepad.LT, RCGamepad.RT] and _shelf():
			var shelf := _shelf()
			var names: Array = RCPartShelf.SECTIONS.keys()
			RCSound.menu("press")
			shelf.show_section(names[posmod(names.find(shelf.section) + (1 if button == RCGamepad.RT else -1), names.size())])
			_on = {}

func _go_to_page(to: String) -> void:
	RCSound.menu("press")
	if _where == "inventory":
		_garage._leave_parts(to)
	else:
		_garage._on_tab(to)

func _use() -> void:
	if not _is_there(_on) or _on.who is RCSlider: # left and right move those
		return
	var on: Control = _on.who
	if not _is_taught():
		if on is RCRobotTile and on.key and on.key == RCGarage.current() or on is RCBayWheel and _on.tag == RCGarage.current(): # it's out already, so on to building
			_garage._go_build()
			return
		if on is RCModeCards and _on.tag == on.at:
			_lobby._on_play()
			return
		if _where == "forge" and on is RCPartTile or on is RCBlueprints: # it's chosen already: this is to print or unlock it
			_enter(true)
			_down = _enter.bind(false)
			return
	if not get_viewport().get_visible_rect().has_point(_rect(_on).get_center()):
		return
	_point()
	_down = _click.bind(false)
	_click(true)

# As the Enter key does on those two pages.
func _enter(on: bool) -> void:
	var page := _garage._page_now()
	if not page:
		return
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.pressed = on
	if on:
		page.key(event)
	else:
		page._input(event)

func _let_go() -> void:
	var down := _down
	_down = Callable()
	if down:
		down.call()

# --- Every frame ---

func _process(delta: float) -> void:
	if _version != RCKeys.version:
		_version = RCKeys.version
		var back := "Back  (%s)" % (RCPadIcons.word(JOY_BUTTON_B) if RCGamepad.used else "Esc")
		_settings.back.text = back
		_lobby._leave.set_to(back)
	var menu := _menu()
	if menu != _where:
		if not _where: # it was being used for something else
			_fresh = true
		_let_go()
		_where = menu
		_on = {}
		_put = Vector2.INF
		_drop_slider()
	var heard := _heard.duplicate()
	_heard.clear()
	for event: InputEventJoypadButton in heard:
		if not event.pressed:
			if event.button_index == JOY_BUTTON_A:
				_let_go()
		elif _where and _menu() == _where and not _garage._swap:
			if not _is_there(_on):
				_go_to(_start())
			_press(event.button_index)
	var using := RCGamepad.used and _where != "" and not RCGamepad.is_away()
	_hide_pointer(using)
	if not using:
		_frame.hide()
		_put = Vector2.INF
		if not RCGamepad.used:
			_on = {}
		return
	if _menu() != _where or _garage._swap:
		return
	if not _is_there(_on):
		_go_to(_start())
		_shown = Rect2()
	_step(delta)
	_look_round(delta)
	if _is_there(_on):
		_point()
		var to := _rect(_on)
		_shown = to if not _shown.size else Rect2(_shown.position.lerp(to.position, 1.0 - exp(-28.0 * delta)), _shown.size.lerp(to.size, 1.0 - exp(-28.0 * delta)))
	_frame.visible = _is_there(_on)
	_frame.queue_redraw()

func _way_now() -> Vector2:
	for button: JoyButton in WAYS:
		if RCGamepad.any_down([button]):
			return WAYS[button]
	var at := RCGamepad.left()
	if _shelf() and at.length() < PUSHED:
		at = RCGamepad.right() # there's nothing else for it to do there
	if at.length() < PUSHED:
		return Vector2.ZERO
	return Vector2(signf(at.x), 0.0) if absf(at.x) > absf(at.y) else Vector2(0.0, signf(at.y))

func _step(delta: float) -> void:
	if _settings.is_open() and _settings._keys.is_waiting(): # what's pressed next goes on a control
		_fresh = true
		return
	var way := _way_now()
	if _fresh:
		_fresh = way != Vector2.ZERO
		return
	if way != _way:
		_way = way
		_again_in = 0.0
		_drop_slider()
	elif way:
		_again_in -= delta
	if not way or _again_in > 0.0 or not _is_there(_on):
		return
	var first := _again_in == 0.0
	if _on.who is RCSlider and way.x:
		_slid = _on.who
		_slid._set_to(_slid.value + _slid.step * way.x)
		_again_in = FIRST if first else SLIDE
		return
	_again_in = FIRST if first else AGAIN
	var to := _next(way)
	if to:
		_go_to(to)

func _drop_slider() -> void:
	if is_instance_valid(_slid):
		_slid.dropped.emit()
	_slid = null

## The right stick goes round the robot or over the blueprints, and the triggers go nearer and further.
func _look_round(delta: float) -> void:
	var at := RCGamepad.right() * delta
	var nearer := pow(3.0, delta * (float(RCGamepad.any_down([RCGamepad.RT])) - float(RCGamepad.any_down([RCGamepad.LT]))))
	if _where in ["garage", "accents"]:
		_garage._yaw += at.x * TURN
		_garage._pitch = clampf(_garage._pitch - at.y * TURN * 0.6, -80.0, 4.0)
		_garage._zoom = clampf(_garage._zoom / nearer, 0.45, 1.5)
	elif _where == "blueprints":
		var page := _garage._blueprints
		page._zoom_to = clampf(page._zoom_to * nearer, page.furthest(), 2.2)
		if at:
			page._at_to += at * PAN / page._zoom
			page._keep_near()

func _hide_pointer(on: bool) -> void:
	if on == _is_hidden:
		return
	_is_hidden = on
	for shape in HIDDEN:
		Input.set_custom_mouse_cursor(_blank if on else null, shape)

func _draw_frame() -> void:
	_draw_hints()
	var by := get_viewport().get_visible_rect().size.y / 1080.0
	var at := _shown.grow((5.0 - 2.0 * float(_down.is_valid())) * by)
	var long := minf(18.0 * by, minf(at.size.x, at.size.y) * 0.35)
	for look: Array in [[Color(0, 0, 0, 0.65), 7.0], [RCUi.AMBER, 3.5]]:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var spot := at.position + at.size * corner
			var into := Vector2.ONE - corner * 2.0
			_frame.draw_polyline(PackedVector2Array([spot + Vector2(into.x * long, 0), spot, spot + Vector2(0, into.y * long)]), look[0], look[1] * by, true)
