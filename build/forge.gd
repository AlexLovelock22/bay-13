class_name RCForge
extends Control
## Where parts come from, on the whole screen beside the rail, as the inventory is (build/inventory.gd): the same bays and lockers, with what each part costs, and the machines on
## the right. The printer makes as many as you like of anything whose blueprint's been unlocked, for so many cores each. The press scraps the ones no robot of yours needs,
## and gives half of that back.

signal go(tab: String, part: int)
signal started_over ## They want to: the garage does it (build/garage_menu.gd).
signal scrapped

const Part = RCGrid.Part
const MOST := 999 # at once
const EDGE := RCPartSheet.EDGE
const LONG := RCPartSheet.LONG
const PAPER := Color("eef1f3")
const LAMP := Color("ffc872")

var _shade := ColorRect.new()
var _dark := Control.new() # over that, behind the lockers
var _panel := Control.new() # everything but what's behind it
var _side := Control.new() # the machine, and what works it
var _foot := Bench.new()
var _shelf: RCLockers
var _machine := RCMachine.new()
var _switch := Switch.new()
var _mode := "print"
var _amount := 1
var _steps := 0 # how many it's gone by since the button's been held
var _buying := Control.new() # how many, and the button
var _less: Button
var _more: Button
var _again_in := 0.0
var _held_step := false
var _about := RCUi.text(17, Color("b4bdc3"))
var _hold := Plate.new()
var _other := Way.new("blueprints", "Unlock its blueprint")
var _note := "" # in place of those
var _says := "" # how many they have
var _and := ""
var _bump := 0.0 # that's just changed
var _since := 9.0
var _count_bump := 0.0
var _drawn := []
var _chosen: int = Part.WHEEL # its kind: the part and its tier
var _version := -1
var _icons: Callable

## `icons` gives a part's picture.
func _init(icons: Callable) -> void:
	_icons = icons

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	_shade.material = ShaderMaterial.new()
	_shade.material.shader = preload("res://build/backdrop.gdshader")
	_shade.material.set_shader_parameter("light", RCInventory.LIGHT)
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_dark.mouse_filter = MOUSE_FILTER_IGNORE
	_dark.draw.connect(RCInventory.draw_dark.bind(_dark))
	_shade.add_child(_dark)
	_dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_panel)
	_shelf = RCLockers.new(_icons, true)
	_shelf.picked.connect(func(kind: int) -> void:
		RCSound.menu("press")
		_choose(kind))
	_shelf.looked.connect(func(_kind: int) -> void: RCSound.menu("point"))
	add_tests(_foot, started_over.emit)
	for piece: Control in [_shelf, _side, _foot]:
		_panel.add_child(piece)
	_make_side()
	resized.connect(_place)

func _make_side() -> void:
	RCUi.loosen(_side)
	_side.mouse_filter = MOUSE_FILTER_IGNORE
	_side.draw.connect(_draw_side)
	_machine.position = Vector2((RCPartSheet.WIDE - 500.0) / 2.0, 158)
	_machine.size = Vector2(500, 422)
	_side.add_child(_machine)
	_machine.finished.connect(_on_finished)
	_machine.struck.connect(func() -> void: RCUi.shake(_side, 5.0))
	_switch.position = Vector2(EDGE, 104)
	_switch.size = Vector2(LONG, 48)
	_switch.picked.connect(_set_mode)
	_side.add_child(_switch)
	_about.position = Vector2(EDGE, 696)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.max_lines_visible = 4
	_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_side.add_child(_about)
	_buying.position = Vector2(EDGE, 842)
	_buying.size = Vector2(LONG, 150)
	_buying.mouse_filter = MOUSE_FILTER_PASS
	_buying.gui_input.connect(_on_wheel)
	_side.add_child(_buying)
	_less = _step_button(-1, 0.0)
	_more = _step_button(1, 150.0)
	_buying.draw.connect(_draw_count)
	_hold.kind = RCCoin.BOLTS
	_hold.position = Vector2(0, 70)
	_hold.size = Vector2(LONG, 80)
	_hold.done.connect(_do_it)
	_hold.wheeled.connect(func(by: int) -> void: _add(by))
	_buying.add_child(_hold)
	_other.position = _buying.position + _hold.position
	_other.size = _hold.size
	_other.pressed.connect(func() -> void:
		go.emit("blueprints", _chosen))
	_side.add_child(_other)

## A button that's drawn by something else.
static func _blank(button: Button) -> void:
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.mouse_entered.connect(func() -> void: RCSound.menu("point"))

func _step_button(by: int, x: float) -> Button:
	var button := Button.new()
	_blank(button)
	button.position = Vector2(x, 0)
	button.size = Vector2(56, 56)
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.pressed.connect(_add.bind(by))
	button.gui_input.connect(_on_wheel)
	button.draw.connect(func() -> void: # a minus or a plus
		var ink := Color(RCSideRail.QUIET, 0.3) if button.disabled else Color.WHITE if button.is_hovered() else Color("c0c8cd")
		button.draw_rect(Rect2(0, 0, 56, 56), Color(1, 1, 1, 0.03 if button.disabled else 0.14 if button.is_hovered() else 0.08))
		button.draw_rect(Rect2(18, 26.5, 20, 3), ink)
		if by > 0:
			button.draw_rect(Rect2(26.5, 18, 3, 20), ink))
	_buying.add_child(button)
	return button

func _on_wheel(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_add(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)

## Until matches pay for things: more to spend, and a way back to the start, which is what over does. On both pages.
static func add_tests(to: Bench, over: Callable) -> void:
	to.add("+ Points and cores", RCStash.give.bind(PackedInt32Array([50, 50, 50, 50, 50]), 5000))
	if OS.is_debug_build(): # not in the game that people have
		to.add("+ 20 of everything", RCStash.stock_up.bind(20))
		to.add("Level up", func() -> void: # as many matches as it takes
			var at := RCLevels.at(RCStash.climbed)
			for i in RCLevels.takes(at.x) - at.y:
				RCStash.give(PackedInt32Array([0, 0, 0, 0, 0]), 0, true))
	to.add("Start over", over)

# --- Coming and going ---

## `follows` is for opening in place of the inventory, when what's behind is out of focus already.
func open(part := -1, follows := false) -> void:
	_version = -1
	RCStash.count_needs()
	_hold.let_go()
	_machine.show_part(_chosen) # if it was left running, that's over: the parts were counted when it began
	show()
	_place()
	RCUi.move(self, Tween.TRANS_LINEAR).tween_property(self, "modulate:a", 1.0, 0.12).from(1.0 if follows else 0.0)
	modulate.a = 1.0 if follows else 0.0
	RCInventory.dim(_shade, RCInventory.DIM if follows else RCInventory.LIGHT, RCInventory.LIGHT, 0.25)
	_choose(part if RCTiers.part_of(part) in RCGrid.BUILD_ORDER else _chosen, true)
	_shelf.roll_up(0.08)
	RCInventory.bring_in(_pieces())

func _pieces() -> Array:
	return [[_shelf._rail, Vector2(0, -130)], [_shelf._scroll, Vector2(0, 46)], [_side, Vector2(660, 0)], [_foot, Vector2(0, 110)]]

## The first half of going from here to the inventory, which then takes over.
func clear_off() -> void:
	_hold.let_go()
	RCInventory.send_out(_pieces())
	RCInventory.dim(_shade, RCInventory.LIGHT, RCInventory.DIM, RCInventory.OUT)

func close() -> void:
	_hold.let_go()
	hide()

# Laid out as the inventory is.
func _place() -> void:
	if size.x < 10.0:
		return
	var by := minf(size.y / 1080.0, size.x / 1500.0)
	var all := size / by
	var wide := all.x - RCSideRail.WIDE - RCPartSheet.WIDE - 34.0
	_panel.scale = Vector2.ONE * by
	_panel.size = all
	_shelf.position = Vector2(RCSideRail.WIDE, 0)
	_shelf.size = Vector2(wide, all.y - Bench.TALL)
	_side.position = Vector2(all.x - RCPartSheet.WIDE, 0)
	_side.size = Vector2(RCPartSheet.WIDE, all.y)
	_foot.position = Vector2(RCSideRail.WIDE, all.y - Bench.TALL)
	_foot.size = Vector2(wide, Bench.TALL)

# --- Using it ---

func _choose(part: int, again := false) -> void:
	if _machine.is_running() or part == _chosen and not again:
		return
	_chosen = part
	_since = 0.0
	_amount = 1
	_dress_tiles()
	_shelf.show_part(part)
	_hold.let_go()
	_machine.show_part(part)
	_tell()

func _dress_tiles() -> void:
	for kind: int in _shelf.tiles:
		_shelf.tiles[kind].selling = _mode == "scrap"
		_shelf.tiles[kind].locked = not RCStash.spare(kind) if _mode == "scrap" else not RCStash.is_known(kind)
	_shelf.hold(_chosen)

func _set_mode(to: String) -> void:
	if _machine.is_running() or to == _mode:
		return
	_mode = to
	_amount = 1
	_hold.let_go()
	_machine.set_mode(to)
	_dress_tiles()
	_tell()

## The most that makes sense: all there are to spare, or as many as could be carried off at once.
func _most() -> int:
	return maxi(mini(RCStash.spare(_chosen), MOST), 1) if _mode == "scrap" else MOST

func _add(by: int) -> void:
	var to := clampi(_amount + by, 1, _most())
	if to == _amount or _machine.is_running():
		return
	_amount = to
	_hold.let_go()
	RCSound.menu("point")
	_count_bump = 1.0
	_tell()

func _tell() -> void:
	var part := _chosen
	var running := _machine.is_running()
	var known := RCStash.is_known(part)
	var spare := RCStash.spare(part)
	var used := RCStash.many(part) - spare
	_switch.here = _mode
	_says = "%d spare" % spare if spare else "None spare" if used else "You don't have any"
	_and = "%d on your robots" % used if used else ""
	_about.text = RCInventory.about(part)
	var small := 17
	while small > 15 and RCUi.font(500).get_multiline_string_size(_about.text, HORIZONTAL_ALIGNMENT_LEFT, LONG, small).y > 92.0:
		small -= 1
	_about.add_theme_font_size_override("font_size", small)
	_about.size = Vector2(LONG, 92)
	_amount = clampi(_amount, 1, _most())
	_hold.gain = _mode == "scrap"
	if _mode == "scrap":
		_hold.amount = RCStash.worth(part, _amount)
		_hold.enough = spare > 0
		_hold.says = "Hold to salvage"
	else:
		_hold.amount = RCStash.bolt_cost(part) * _amount
		_hold.enough = RCStash.bolts >= _hold.amount
		_hold.says = "Hold to print" if _hold.enough else "Not enough cores"
	_less.disabled = _amount <= 1
	_more.disabled = _amount >= _most()
	_other.visible = not running and _mode == "print" and not known
	_buying.visible = not running and (spare > 0 if _mode == "scrap" else known)
	_note = "" if _buying.visible or _other.visible else ("Printing %d" if _mode == "print" else "Salvaging %d") % _amount if running else "Nothing to salvage" if not used else "They're all on your robots"
	_buying.queue_redraw()
	_side.queue_redraw()

# --- Drawing ---

func _draw_side() -> void:
	RCPartSheet.draw_back(_side)
	var tier := RCTiers.tier_of(_chosen)
	RCPartSheet.draw_name(_side, _chosen, 588.0, _since)
	var known := RCStash.is_known(_chosen)
	var x := EDGE
	var bold := RCUi.font(600)
	_side.draw_string(bold, Vector2(x, 676), _says, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE.lerp(LAMP, _bump))
	if _and:
		x += bold.get_string_size(_says, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 16.0
		_side.draw_string(RCUi.font(500), Vector2(x, 676), _and, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, RCPartSheet.QUIET)
	x = EDGE
	for one: Array in [["health", RCCoin.spaced(roundi(RCTiers.health(_chosen))), Color.WHITE], ["weight", "%d kg" % RCTiers.mass(_chosen), Color.WHITE], ["cpu", str(RCTiers.cpu(_chosen)), Color.WHITE],
			["win", "+" + RCTiers.says_rank(RCTiers.rank(_chosen)), RCTiers.colour(tier)]]:
		RCIcons.draw(_side, one[0], Vector2(x + 11, 811), 22.0, RCPartSheet.QUIET)
		_side.draw_string(bold, Vector2(x + 28, 818), one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, one[2])
		x += 112.0
	if _note:
		_side.draw_string(bold, Vector2(EDGE, 960), _note, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, LAMP if _machine.is_running() else RCPartSheet.QUIET)
	elif not known and _mode == "print":
		RCIcons.draw(_side, "lock", Vector2(EDGE + 12, 880), 24.0, LAMP)
		_side.draw_string(bold, Vector2(EDGE + 34, 887), "Unlock it before you can print it", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, LAMP)
	if not RCGamepad.used: # a controller has its own row of them here
		RCPartSheet.draw_way_back(_side, "garage", "Back to the garage")

func _draw_count() -> void:
	var middle := Vector2(103, 28)
	_buying.draw_set_transform(middle, 0.0, Vector2.ONE * (1.0 + 0.2 * _count_bump))
	_buying.draw_string(RCUi.font(650), Vector2(-47, 11), str(_amount), HORIZONTAL_ALIGNMENT_CENTER, 94, 32, Color.WHITE)
	_buying.draw_set_transform(Vector2.ZERO)
	if _amount > 1:
		var each := RCStash.worth(_chosen, 1) if _mode == "scrap" else RCStash.bolt_cost(_chosen)
		var says := "%s each" % RCCoin.spaced(each)
		var long := RCUi.font(500).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		_buying.draw_string(RCUi.font(500), Vector2(LONG - long, 35), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, RCPartSheet.QUIET)
		RCCoin.draw(_buying, RCCoin.BOLTS, Vector2(LONG - long - 20, 28), 11.0)

## A plate that's upright on the left and leans on the right, as Build does in the garage, filled this far with another colour.
static func draw_plate(on: CanvasItem, big: Vector2, color: Color, full: float, and_color: Color) -> void:
	var lean := 18.0
	var whole := PackedVector2Array([Vector2.ZERO, Vector2(big.x - lean, 0), big, Vector2(0, big.y)])
	on.draw_colored_polygon(whole, color)
	on.draw_line(whole[1], whole[2], color, 1.5, true)
	if full > 0.0:
		var x := (big.x - lean) * full
		on.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(x, 0), Vector2(x + lean, big.y), Vector2(0, big.y)]), and_color)

func _do_it() -> void:
	if RCStash.scrap(_chosen, _amount) if _mode == "scrap" else RCStash.buy(_chosen, _amount):
		_machine.run()
		_tell()
		if _mode == "scrap":
			scrapped.emit()

func _on_finished() -> void:
	_tell()
	RCSound.menu("set")
	_bump = 1.0
	var tile: RCPartTile = _shelf.tiles[_chosen]
	tile._press = 1.0
	tile.refresh()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_machine.charge = _hold.charge
	_since += delta
	_bump = move_toward(_bump, 0.0, delta / 0.8)
	if _count_bump > 0.0:
		_count_bump = move_toward(_count_bump, 0.0, delta / 0.18)
		_buying.queue_redraw()
	var looks := [minf(_since, 0.4), _bump, _side.size, RCGamepad.used, RCKeys.version]
	if looks != _drawn:
		_drawn = looks
		_side.queue_redraw()
	_again_in -= delta
	for one: Array in [[_less, -1], [_more, 1]]: # held down, it keeps going
		if one[0].button_pressed and _again_in <= 0.0:
			_again_in = 0.06
			if _held_step:
				_steps += 1
				_add(one[1] * (10 if _steps > 15 else 1)) # blocks are printed by the hundred
			else:
				_held_step = true
				_again_in = 0.40
	if not _less.button_pressed and not _more.button_pressed:
		_held_step = false
		_steps = 0
		_again_in = 0.0
	if _version != RCStash.version:
		_version = RCStash.version
		_dress_tiles()
		if not _machine.is_running():
			_machine.show_part(_chosen)
			_tell()

## The keys that are for this page. False if it's for something else.
func key(event: InputEventKey) -> bool:
	for way: Array in [["fly_left", KEY_LEFT, Vector2i.LEFT], ["fly_right", KEY_RIGHT, Vector2i.RIGHT], ["fly_ahead", KEY_UP, Vector2i.UP], ["fly_back", KEY_DOWN, Vector2i.DOWN]]:
		if event.keycode == way[1] or RCKeys.is_it(event, way[0]):
			var to := _shelf.beside(_chosen, way[2])
			if to >= 0:
				RCSound.menu("point")
				_choose(to)
			return true
	if event.keycode in [KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
		_add(1 if event.keycode in [KEY_EQUAL, KEY_KP_ADD] else -1)
		return true
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if not event.echo:
			if _buying.visible:
				_hold.held = _hold.press()
			elif _other.visible:
				go.emit("blueprints", _chosen)
		return true
	return false

func _input(event: InputEvent) -> void: # a key that was holding the button's been let go
	if event is InputEventKey and not event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_hold.held = false

## Print or salvage: two plates that lean as the lockers do, with a light along the foot of the one it's on.
class Switch extends Control:
	signal picked(mode: String)

	const MODES := ["print", "scrap"]
	const SAYS := { print = "Print", scrap = "Salvage" }
	const LEAN := 11.0
	const APART := 5.0

	var here := "print":
		set(to):
			here = to
			queue_redraw()
	var _over := ""
	var _warm := { print = 0.0, scrap = 0.0 }
	var _light := 0.0 # which it's under, or how far between

	func _init() -> void:
		mouse_exited.connect(func() -> void: _over = "")

	func _at(x: float) -> String:
		return MODES[int(x > size.x / 2.0)]

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var over := _at(event.position.x)
			if over != _over:
				_over = over
				mouse_default_cursor_shape = CURSOR_ARROW if over == here else CURSOR_POINTING_HAND
				if over != here:
					RCSound.menu("point")
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _at(event.position.x) != here:
				RCSound.menu("press")
				picked.emit(_at(event.position.x))
			accept_event()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var to := float(MODES.find(here))
		if absf(_light - to) > 0.001:
			_light = lerpf(_light, to, 1.0 - exp(-16.0 * delta)) if absf(_light - to) > 0.004 else to
			queue_redraw()
		for one: String in MODES:
			var warm := float(one == _over)
			if _warm[one] != warm:
				_warm[one] = move_toward(_warm[one], warm, delta / 0.14)
				queue_redraw()

	func _draw() -> void:
		var tall := size.y
		var middle := size.x / 2.0
		for i in 2:
			var one: String = MODES[i]
			var lit := maxf(_warm[one] * 0.5, 1.0 - absf(_light - i))
			var a := middle * i + (APART / 2.0 - LEAN / 2.0 if i else 0.0)
			var b := size.x - LEAN if i else middle - APART / 2.0 - LEAN / 2.0
			draw_colored_polygon(PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b + LEAN, tall), Vector2(a + (LEAN if i else 0.0), tall)]), Color(1, 1, 1, lerpf(0.045, 0.15, lit)))
			draw_string(RCUi.font(650), Vector2(a + LEAN / 2.0, tall / 2.0 + 8.0), SAYS[one], HORIZONTAL_ALIGNMENT_CENTER, b - a, 23, Color("98a2a9").lerp(Color.WHITE, lit))
		var from := lerpf(0.0, middle + APART / 2.0 + LEAN / 2.0, _light)
		draw_rect(Rect2(from, tall - 4.0, middle - APART / 2.0 - LEAN / 2.0 + LEAN * 0.5, 4), LAMP.lerp(Color(1.0, 0.45, 0.36), _light))

## The button to hold: pale, and filling up as it's held.
class Plate extends RCHold:
	func _draw() -> void:
		var fill := Color(1.0, 0.50, 0.40) if gain else LAMP
		RCForge.draw_plate(self, size, (PAPER.lerp(Color.WHITE, _over) if enough else Color("2a2f34")), charge, fill)
		var ink := RCUi.INK if enough else Color("ff9a8c")
		var y := size.y / 2.0
		var long := RCCoin.price_width(amount, 25)
		var big := 28
		while big > 15 and RCUi.font(700).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > size.x - 80.0 - long:
			big -= 1
		draw_string(RCUi.font(700), Vector2(24, y + big * 0.36), says, HORIZONTAL_ALIGNMENT_LEFT, -1, big, ink)
		if gain:
			draw_string(RCUi.font(700), Vector2(size.x - 58 - long, y + 9), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, ink)
		RCCoin.price(self, kind, amount, Vector2(size.x - 34 - long, y), 25, ink, 1.0 if enough else 0.3, tier)

## And one the same that goes to another page.
class Way extends Button:
	var _icon := ""
	var _says := ""
	var _warm := 0.0

	func _init(icon_: String, says: String) -> void:
		_icon = icon_
		_says = says
		RCForge._blank(self)
		button_down.connect(func() -> void: RCSound.menu("press"))

	func _process(delta: float) -> void:
		var warm := move_toward(_warm, float(is_hovered()), delta / 0.12)
		if warm != _warm:
			_warm = warm
			queue_redraw()

	func _draw() -> void:
		RCForge.draw_plate(self, size, PAPER.lerp(Color.WHITE, _warm), 0.0, PAPER)
		var y := size.y / 2.0 + float(button_pressed)
		RCIcons.draw(self, _icon, Vector2(38, y), 32.0, RCUi.INK)
		draw_string(RCUi.font(700), Vector2(68, y + 9), _says, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, RCUi.INK)

## Along the bottom, where the inventory has the robot's CPU: more to spend, for testing.
class Bench extends Control:
	const TALL := 64.0
	const LEAN := 14.0

	var row := HBoxContainer.new()

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		row.position = Vector2(140, 12)
		row.size.y = 40
		row.add_theme_constant_override("separation", 34)
		add_child(row)

	func add(says: String, pressed: Callable) -> void:
		var button := Button.new()
		RCForge._blank(button)
		button.text = says
		button.add_theme_font_override("font", RCUi.font(550))
		button.add_theme_font_size_override("font_size", 18)
		for look: Array in [["font_color", RCSideRail.QUIET], ["font_hover_color", Color.WHITE], ["font_pressed_color", LAMP], ["font_hover_pressed_color", LAMP]]:
			button.add_theme_color_override(look[0], look[1])
		button.pressed.connect(func() -> void:
			RCSound.menu("press")
			pressed.call())
		row.add_child(button)

	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x - LEAN, 0), size, Vector2(0, TALL)]), Color("191d21"))
		draw_line(Vector2(size.x - LEAN, 0), size, Color("191d21"), 1.5, true)
		draw_string(RCUi.font(550), Vector2(52, 38), "Testing", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(RCSideRail.QUIET, 0.55))
