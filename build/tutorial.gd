class_name RCTutorial
extends CanvasLayer
## Shown the first time the game's opened, and again from the settings: unlock a part, print some, go and pick it up in build mode, and come
## back to the garage. It's all done for real, on the real menus. What to use is lit up and nothing else can be clicked or pressed, so
## there's no way to get lost. Every step waits for the thing itself to happen, however that's done.

const SIDE := 30.0 # between the card and what it's about
const EDGE := 24.0 # and the edge of the screen
const FLY := ["fly_ahead", "fly_back", "fly_left", "fly_right", "fly_up", "fly_down"]

var _shade := Shade.new()
var _card := RCPlate.new()
var _where := Pips.new()
var _title := RCUi.text(28, Color.WHITE, 700)
var _says := RCUi.text(18, Color(0.80, 0.84, 0.87))
var _keys := RCKeyHints.new()
var _next: Button
var _steps: Array[Dictionary] = []
var _at := -1 # the step it's on, or -1 if it isn't running
var _part := RCGrid.Part.ROD_2 # the one they unlock and print
var _can_unlock := true
var _had := 0 # how many of those there were

@onready var _garage: RCGarageMenu = $"../Garage"
@onready var _builder: RCBuilder = $"../Builder"
@onready var _drive: RCDrive = $"../Drive"
@onready var _lobby: RCLobby = $"../Lobby"

func _ready() -> void:
	layer = 19 # over the garage, under the settings
	hide()
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_make_card()
	_make_steps()
	if not RCPlayer.is_nobody() and not was_seen() and DisplayServer.get_name() != "headless":
		start.call_deferred() # once the garage is open

func _make_card() -> void:
	add_child(_card)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 430
	rows.add_theme_constant_override("separation", 12)
	_card.add_child(rows)
	rows.add_child(_where)
	rows.add_child(_title)
	_says.custom_minimum_size.x = 430
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_says)
	rows.add_child(_keys)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	rows.add_child(foot)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	_next = RCSettings._button(foot, "", _go_on)
	_next.custom_minimum_size = Vector2(170, 42)
	_next.add_theme_font_size_override("font_size", 18)
	RCSettings._paint(_next, true)

# --- Whether it's been seen ---

static func _file() -> String:
	return RCPlayer.folder() + "tutorial.cfg"

static func was_seen() -> bool:
	return FileAccess.file_exists(_file())

static func _set_seen() -> void:
	DirAccess.make_dir_recursive_absolute(RCPlayer.folder())
	set_seen_in(RCPlayer.folder())

static func set_seen_in(folder: String) -> void:
	var file := ConfigFile.new()
	file.set_value("tutorial", "seen", true)
	if file.save(folder + "tutorial.cfg") != OK:
		push_warning("Couldn't save that the tutorial's been seen")

# --- The steps ---

## Each has a title and what it says, and can have: the page it's on, what's lit up (`use` can be clicked, `look` can't), which
## side of the first of those the card goes, the controls that work, keys to show, `next` for a button, and `done`.
func _make_steps() -> void:
	var tab := func(which: String) -> Callable:
		return func() -> Dictionary: return { use = [_tab(which)] }
	var named := func() -> String: return RCGrid.NAMES[_part].to_lower()
	_steps = [
		{ title = "WELCOME TO BAY 13", page = "garage", next = "Show me round",
			says = "This is your garage, where every robot you build is kept.\n\nHere's how to get new parts and where to build with them. It takes about a minute." },
		{ title = "OPEN THE BLUEPRINTS", page = "garage", at = tab.call("blueprints"), side = "below", keys = ["blueprints"], hints = [[["blueprints"], "Blueprints"]],
			says = "You start with the basics, and the rest is locked. The blueprints are where you unlock new parts.",
			done = func() -> bool: return _garage._page == "blueprints" },
		{ title = "UNLOCK A PART", page = "blueprints", side = "left", at = _at_blueprint,
			begin = func() -> void: _garage._blueprints._choose(_part),
			says = func() -> String: return ("Unlocking costs tech points of the part's own tier: yours are in the top corner. Amber parts are ready to unlock, and grey ones need the part before them first.\n\nHold the mouse down on the %s until it's powered up." if _can_unlock \
				else "Unlocking costs tech points of the part's own tier: yours are in the top corner. Hold the mouse down on an amber part to unlock it. Grey ones need the part before them first.\n\nYou've unlocked the %s already, so we'll use that.") % named.call(),
			next = func() -> String: return "" if _can_unlock else "Next",
			done = func() -> bool: return _can_unlock and RCStash.is_known(_part) and _garage._blueprints._parts[_part].fill < 0.0 },
		{ title = "TAKE IT TO THE FORGE", page = "blueprints", side = "left", keys = ["forge"], hints = [[["forge"], "Forge"]],
			at = func() -> Dictionary: return { use = [_rect(_garage._blueprints._next), _tab("forge")] },
			says = func() -> String: return "You have %d. The Forge prints more." % RCStash.many(_part) if RCStash.many(_part) else "It's yours for good now, but you don't have any yet. The Forge prints them.",
			done = func() -> bool: return _garage._page == "forge" },
		{ title = "PRINT SOME", page = "forge", side = "left", at = _at_forge,
			begin = func() -> void:
				_garage._forge._set_mode("print")
				_garage._forge._choose(_part)
				_had = RCStash.many(_part),
			says = func() -> String:
				if _garage._forge._machine.is_running():
					return "Printing now. Whatever you print can go on any of your robots."
				return "Printing costs bolts, for each one you make. Pick how many with + and -, then hold the button down.\n\nPlain blocks are free, and you never run out of them.",
			next = func() -> String: return "" if RCStash.bolts >= RCStash.bolt_cost(_part) or RCStash.many(_part) > _had else "Next",
			done = func() -> bool: return RCStash.many(_part) > _had and not _garage._forge._machine.is_running() },
		{ title = "BACK TO THE GARAGE", page = "forge", at = tab.call("garage"), side = "below", keys = ["garage"], hints = [[["garage"], "Garage"]],
			says = func() -> String: return ("You have %d now. " % RCStash.many(_part) if RCStash.many(_part) else "") + "%s takes you back to the garage from anywhere in the bay." % RCKeys.says("garage"),
			done = func() -> bool: return _garage._page == "garage" },
		{ title = "GO AND BUILD", page = "garage", side = "left", keys = ["edit"], hints = [[["edit"], "Build"]],
			at = func() -> Dictionary: return { use = [_rect(_garage._build)] },
			says = "This is the robot that's out on the pad. To work on it, go into build mode.",
			done = func() -> bool: return not _garage.is_open() },
		{ title = "THIS IS BUILD MODE", side = "corner", keys = ["inventory"] + FLY,
			hints = [[["fly_ahead", "fly_left", "fly_back", "fly_right"], "Fly"], [["fly_up", "fly_down"], "Up / down"], [["inventory"], "Inventory"]],
			says = func() -> String: return "Here you put parts on your robot. Have a look round: the mouse turns you.\n\nThen press %s to open your inventory, to select a part to build with." % RCKeys.says("inventory"),
			done = func() -> bool: return _builder._hud.inventory.is_open() },
		{ title = "PICK A PART", side = "beside",
			begin = func() -> void: _builder._hud.inventory._shelf.show_part(_to_pick()),
			at = func() -> Dictionary: return { use = [_rect(_builder._hud.inventory._shelf.tiles[_to_pick()])] },
			says = func() -> String: return ("Here's the %s you printed." if _to_pick() == _part and RCStash.many(_part) > _had else "Everything you can build with is in here, like the %s.") % RCGrid.NAMES[_to_pick()].to_lower() + " Click it to pick it up.",
			done = func() -> bool: return not _builder._hud.inventory.is_open() },
		{ title = "READY TO BUILD", side = "corner", leaving = true, keys = ["garage"] + FLY,
			hints = [[["garage"], "Garage"]],
			says = func() -> String: return "The %s is in your hands now, ready to go on. That can wait for later.\n\nPress %s to go back to the garage. Your robot saves itself." % [RCGrid.NAMES[RCTiers.part_of(_builder.part)].to_lower(), RCKeys.says("garage")],
			done = func() -> bool: return _garage.is_open() and _garage._coming >= 1.0 },
		{ title = "THAT'S EVERYTHING", page = "garage", side = "below", keys = ["test_area", "multiplayer"], next = "Finish",
			at = func() -> Dictionary: return { use = [_tab("battle"), _tab("test")] },
			hints = [[["test_area"], "Test area"], [["multiplayer"], "Battle"]],
			says = "Build something, try it out in the test area, then take it into battle.\n\nAll the keys are in the settings, and so is this tutorial.",
			done = func() -> bool: return _lobby.is_open() or _drive.active },
	]

## What they printed, or a cube if there isn't one to spare.
func _to_pick() -> int:
	return RCGrid.Part.CUBE if _builder._hud.inventory._shelf.tiles[_part].disabled else _part

## Whether the mouse is free to click on things. Flying round the bay, it isn't.
static func _has_mouse(one: Dictionary) -> bool:
	return one.has("page") or one.has("at")

func _at_blueprint() -> Dictionary:
	var page := _garage._blueprints
	return { use = [page.get_global_transform_with_canvas() * page._box_of(_part)] + ([_rect(page._hold)] if page._hold.visible else []), look = [_purse()] }

func _at_forge() -> Dictionary:
	var page := _garage._forge
	return { use = [_rect(page._buying)] if page._buying.visible else [], look = [_rect(page._side), _purse()] }

static func _rect(what: Control) -> Rect2:
	return what.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, what.size)

func _tab(which: String) -> Rect2:
	var bar := _garage._bar
	var place := bar._place(which)
	var deep := RCTopBar.WEDGE if which == "battle" else RCTopBar.DEEP
	var from := bar._lean(place.x, deep / 2.0) if which != "battle" else place.x # they're on a slant
	return bar.get_global_transform_with_canvas() * Rect2(from + 10.0, 0, place.y - place.x - 20.0, deep)

func _purse() -> Rect2:
	var bar := _garage._bar
	return bar.get_global_transform_with_canvas() * Rect2(bar.size.x - RCTopBar.PURSE - 6, 0.0 if bar.purse_fits() else RCTopBar.DEEP + 4.0, RCTopBar.PURSE + 6, 47)

## The cheapest one they could unlock and print now. If they've unlocked one and not printed it, that'll do instead, and if there's
## nothing left to unlock, so will anything.
func _pick_part() -> void:
	var parts := RCStash.TREE.keys().filter(func(part: int) -> bool: return RCStash.tech_cost(part) > 0)
	parts.sort_custom(func(a: int, b: int) -> bool: return RCStash.tech_cost(a) < RCStash.tech_cost(b))
	_can_unlock = false
	_part = RCGrid.Part.WHEEL
	for part: int in parts:
		if RCStash.state(part) == RCStash.KNOWN:
			_part = part
			return
	for part: int in parts:
		if RCStash.state(part) == RCStash.OPEN and RCStash.can_pay(part):
			_part = part
			_can_unlock = true
			return

# --- Going through them ---

func is_running() -> bool:
	return _at >= 0

## Somebody's just signed in, or out.
func meet() -> void:
	if RCPlayer.is_nobody():
		if is_running(): # they haven't seen it all, so it's there again next time
			_at = -1
			_builder.locked = false
			hide()
	elif not was_seen() and DisplayServer.get_name() != "headless":
		start.call_deferred()

func start() -> void:
	if _drive.active:
		return
	_garage.open()
	_garage.show_page("garage")
	_pick_part()
	_go_to(0)

func _go_on() -> void:
	if _at + 1 < _steps.size():
		_go_to(_at + 1)
	else:
		_end()

func _go_to(step: int) -> void:
	_at = step
	var one := _steps[step]
	if one.has("page") and _garage._page != one.page:
		_garage.show_page(one.page)
	if one.has("begin"):
		one.begin.call()
	_builder.locked = not one.has("page")
	_where.many = _steps.size()
	_where.at = step
	_title.text = one.title
	_keys.only = [one.hints] if one.has("hints") else []
	_keys._lay_out()
	_fill()
	_card.reset_size()
	_card.arrive()
	_shade.lit.clear()
	_place(INF)

func _end() -> void:
	_at = -1
	_builder.locked = false
	hide()
	_set_seen()

## What it says can change while it's there.
func _fill() -> void:
	var one := _steps[_at]
	var says: String = one.says if one.says is String else one.says.call()
	var next: String = "" if not one.has("next") else one.next if one.next is String else one.next.call()
	_keys.visible = one.has("hints")
	if says != _says.text or next != _next.text:
		_says.text = says
		_next.text = next
		_next.visible = next != ""
		_next.get_parent().visible = _next.visible
		_card.reset_size()

func _process(delta: float) -> void:
	if not is_running():
		return
	var one := _steps[_at]
	if one.has("done") and one.done.call():
		RCSound.menu("set")
		_shade.flash()
		_go_on()
		return
	visible = not (_lobby.is_open() or $".."._settings.is_open() or _drive.active or _builder.bare)
	if not visible:
		return
	if one.has("page") and _garage._open and _garage._page != one.page: # they've been in a match since
		_garage.show_page(one.page)
	elif not one.has("page") and _garage._open and not one.has("leaving"):
		_go_to(_steps.find_custom(func(step: Dictionary) -> bool: return step.title == "GO AND BUILD"))
		return
	_fill()
	_place(delta)

## Lights up what it's about, and puts the card next to it.
func _place(delta: float) -> void:
	var one := _steps[_at]
	var view := _shade.get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0)
	var at: Dictionary = one.at.call() if one.has("at") else {}
	var use: Array = at.get("use", [])
	var all: Array = use + at.get("look", [])
	_shade.show_these(all, use.size(), by, delta, _has_mouse(one))
	_card.scale = Vector2.ONE * by
	var big := _card.size * by
	var to := (view - big) / 2.0
	var by_it: Rect2 = all[0] if all else Rect2()
	match one.get("side", ""):
		"below": to = Vector2(by_it.get_center().x - big.x / 2.0, by_it.end.y + SIDE * by)
		"left": to = Vector2(by_it.position.x - big.x - SIDE * by, by_it.get_center().y - big.y / 2.0)
		"beside": # left, if there's room
			to = Vector2(by_it.position.x - big.x - SIDE * by, by_it.get_center().y - big.y / 2.0)
			if to.x < EDGE * by:
				to.x = by_it.end.x + SIDE * by
		"corner": to = Vector2(EDGE * by, view.y * 0.5 - big.y / 2.0)
	_card.position = to.clamp(Vector2.ONE * EDGE * by, view - big - Vector2.ONE * EDGE * by).round()

func _input(event: InputEvent) -> void:
	if not is_running() or not visible or not event.is_pressed():
		return
	var one := _steps[_at]
	if event is InputEventMouseButton:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if not key:
		return
	for what: String in ["hide", "slim", "fullscreen"] + one.get("keys", []):
		if RCKeys.is_it(key, what):
			if what == "inventory": # the bay won't open it, as it's locked
				_builder.show_inventory(true)
				get_viewport().set_input_as_handled()
			return
	if not key.echo and _next.is_visible_in_tree() and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_go_on()
	if not one.has("page") and key.keycode == KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()

## Darkens everything but what's to be used, and stops clicks anywhere else.
class Shade extends Control:
	const GROW := 8.0
	const DARK := 0.62
	var lit: Array[Rect2] = [] # as they're shown: they close in on what they're round
	var _use: Array[Rect2] = []
	var _by := 1.0
	var _dark := 0.0
	var _time := 0.0
	var _flash := 0.0
	var _flashed: Array[Rect2] = []

	func show_these(all: Array, uses: int, by: float, delta: float, dark: bool) -> void:
		_by = by
		_time += delta if is_finite(delta) else 0.0
		_flash = move_toward(_flash, 0.0, delta / 0.45 if is_finite(delta) else 0.0)
		_dark = move_toward(_dark, DARK if dark else 0.0, delta / 0.35 if is_finite(delta) else 0.0)
		mouse_filter = MOUSE_FILTER_STOP if dark else MOUSE_FILTER_IGNORE
		var fresh := lit.size() != all.size()
		if fresh:
			lit.clear()
		_use.clear()
		for i in all.size():
			var to: Rect2 = all[i].grow(GROW * by)
			if fresh:
				lit.append(to.grow(130.0 * by))
			else:
				var soon := 1.0 - exp(-11.0 * delta)
				lit[i] = Rect2(lit[i].position.lerp(to.position, soon), lit[i].size.lerp(to.size, soon))
			if i < uses:
				_use.append(to)
		queue_redraw()

	func flash() -> void:
		_flash = 1.0
		_flashed = _use.duplicate()

	func _has_point(at: Vector2) -> bool:
		return not _use.any(func(one: Rect2) -> bool: return one.has_point(at))

	func _draw() -> void:
		_draw_dark()
		for i in lit.size():
			if i >= _use.size():
				draw_rect(lit[i], Color(RCUi.CYAN, 0.35), false, 1.5 * _by)
				continue
			var out := 3.0 + 3.0 * sin(_time * 5.0)
			_brackets(lit[i].grow(out * _by), RCUi.AMBER, 4.0 * _by)
			draw_rect(lit[i], Color(RCUi.AMBER, 0.30), false, 1.5 * _by)
		if _flash > 0.0:
			for one in _flashed:
				_brackets(one.grow((1.0 - _flash) * 40.0 * _by), Color(RCUi.CYAN, _flash), 5.0 * _by)

	## Everything but the lit ones, in strips from one of their edges to the next.
	func _draw_dark() -> void:
		var ups := [0.0, size.y]
		for one in lit:
			ups.append_array([clampf(one.position.y, 0.0, size.y), clampf(one.end.y, 0.0, size.y)])
		ups.sort()
		for i in ups.size() - 1:
			if ups[i + 1] - ups[i] < 0.01:
				continue
			var middle: float = (ups[i] + ups[i + 1]) / 2.0
			var across := lit.filter(func(one: Rect2) -> bool: return one.position.y < middle and one.end.y > middle)
			across.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
			var x := 0.0
			for one: Rect2 in across + [Rect2(size.x, 0, 0, 0)]:
				if one.position.x > x:
					draw_rect(Rect2(x, ups[i], one.position.x - x, ups[i + 1] - ups[i]), Color(0.008, 0.012, 0.018, _dark))
				x = maxf(x, one.end.x)

	func _brackets(box: Rect2, color: Color, wide: float) -> void:
		var long := minf(26.0 * _by, minf(box.size.x, box.size.y) * 0.4)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var into := Vector2.ONE - corner * 2.0
			var at := box.position + box.size * corner
			draw_polyline(PackedVector2Array([at + Vector2(into.x * long, 0), at, at + Vector2(0, into.y * long)]), color, wide)

## How far through it is.
class Pips extends Control:
	var many := 1
	var at := 0:
		set(to):
			at = to
			queue_redraw()

	func _init() -> void:
		custom_minimum_size.y = 6

	func _draw() -> void:
		for i in many:
			draw_rect(Rect2(i * 26.0, 0, 21, 5), RCUi.CYAN if i < at else RCUi.AMBER if i == at else RCUi.EDGE)
