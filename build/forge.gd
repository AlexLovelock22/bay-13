class_name RCForge
extends Control
## Where parts come from, on the whole screen as the inventory is: a shop on the left with everything there is, and the machines on the right. The printer makes as many as
## you like of anything whose blueprint's been unlocked, for so many bolts each. The press scraps the ones no robot of yours needs,
## and gives half of that back.

signal go(tab: String, part: int)
signal started_over ## They want to: the garage does it (build/garage_menu.gd).
signal scrapped

const Part = RCGrid.Part
const MOST := 999 # at once

var _shade := ColorRect.new()
var _panel := MarginContainer.new() # everything but what's behind it
var _side := RCInventory.Housing.new() # the machine, and what works it
var _foot := HBoxContainer.new()
var _shelf: RCPartShelf
var _machine := RCMachine.new()
var _switch := Switch.new()
var _mode := "print"
var _amount := 1
var _steps := 0 # how many it's gone by since the button's been held
var _buying := HBoxContainer.new() # how many, and the button
var _less: Button
var _more: Button
var _many := RCUi.text(24, Color.WHITE, 700)
var _own := RCUi.text(17, RCUi.CYAN, 700)
var _again_in := 0.0
var _held_step := false
var _chip := RCInventory.Chip.new()
var _name := RCUi.text(30, Color.WHITE, 700)
var _about := RCUi.text(16, RCInventory.QUIET)
var _stats := RCUi.text(15, Color.WHITE, 600)
var _hold := RCHold.new()
var _other: Button
var _note := RCUi.text(18, RCUi.CYAN, 700)
var _test := HBoxContainer.new()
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
	add_child(_panel)
	_panel.add_theme_constant_override("margin_top", 106)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_panel.add_child(rows)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	rows.add_child(body)
	_make_shop(body)
	_make_side(body)
	rows.add_child(_foot)
	_make_foot()
	resized.connect(_place)

func _make_shop(into: Control) -> void:
	_shelf = RCPartShelf.new(_icons, true)
	_shelf.size_flags_horizontal = SIZE_EXPAND_FILL
	into.add_child(_shelf)
	_shelf.picked.connect(func(kind: int) -> void:
		RCSound.menu("press")
		_choose(kind))
	_shelf.looked.connect(func(_kind: int) -> void: RCSound.menu("point"))

func _make_side(into: Control) -> void:
	into.add_child(_side)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_side.add_child(rows)
	_switch.picked.connect(_set_mode)
	rows.add_child(_switch)
	rows.add_child(_machine)
	_machine.finished.connect(_on_finished)
	_machine.struck.connect(func() -> void: RCUi.shake(_side, 5.0))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	rows.add_child(line)
	line.add_child(_chip)
	_name.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(_name)
	line.add_child(_own)
	_about.custom_minimum_size = Vector2(RCMachine.SHAPE.x, 46)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.max_lines_visible = 4
	_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_about.size_flags_vertical = SIZE_EXPAND_FILL
	rows.add_child(_about)
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_stats)
	var foot := MarginContainer.new() # one of these at a time
	foot.custom_minimum_size = Vector2(RCMachine.SHAPE.x, 56)
	rows.add_child(foot)
	foot.add_child(_buying)
	_buying.add_theme_constant_override("separation", 7)
	_buying.mouse_filter = MOUSE_FILTER_PASS
	_less = _step_button("-", -1)
	_many.custom_minimum_size.x = 44
	_many.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_many.size_flags_vertical = SIZE_SHRINK_CENTER
	RCUi.loosen(_many)
	_buying.add_child(_many)
	_more = _step_button("+", 1)
	_hold.kind = RCCoin.BOLTS
	_hold.size_flags_horizontal = SIZE_EXPAND_FILL
	_hold.done.connect(_do_it)
	_buying.add_child(_hold)
	_buying.gui_input.connect(_on_wheel)
	_hold.wheeled.connect(func(by: int) -> void: _add(by))
	_other = RCSettings._button(foot, "", func() -> void: go.emit("blueprints", _chosen))
	_other.add_theme_font_size_override("font_size", 17)
	RCSettings._paint(_other, true)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.size_flags_vertical = SIZE_FILL
	foot.add_child(_note)
	RCUi.loosen(_note)

## The bar along the bottom, as the inventory has.
func _make_foot() -> void:
	make_foot(_foot, _test, func() -> void: go.emit("garage", -1), started_over.emit)

## The same for the blueprints.
static func make_foot(foot: HBoxContainer, test: HBoxContainer, leave: Callable, over: Callable) -> void:
	foot.custom_minimum_size.y = RCInventory.Foot.TALL
	foot.add_theme_constant_override("separation", 6)
	var edge := MarginContainer.new() # clear of the edge of the screen
	for side: Array in [["left", 18], ["right", 18], ["top", 8], ["bottom", 14]]:
		edge.add_theme_constant_override("margin_" + side[0], side[1])
	foot.add_child(edge)
	var back := RCSettings._button(edge, "Back to garage", leave)
	back.custom_minimum_size.x = 156
	RCSettings._paint(back, false)
	var housing := RCInventory.Foot.new()
	housing.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(housing)
	test.alignment = BoxContainer.ALIGNMENT_CENTER
	test.size_flags_vertical = SIZE_SHRINK_CENTER
	make_test_row(housing, test, over)

func _step_button(says: String, by: int) -> Button:
	var button := RCSettings._button(_buying, says, _add.bind(by))
	button.custom_minimum_size = Vector2(46, 56)
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.add_theme_font_size_override("font_size", 26)
	button.gui_input.connect(_on_wheel)
	RCSettings._paint(button, false)
	return button

func _on_wheel(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_add(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)

## Until matches pay for things: more to spend, and a way back to the start, which is what over does. On both pages.
static func make_test_row(page: Control, row: HBoxContainer, over: Callable) -> void:
	page.add_child(row)
	row.add_theme_constant_override("separation", 7)
	var label := RCUi.text(14, RCInventory.QUIET, 600)
	label.text = "TESTING"
	row.add_child(label)
	var buttons := [["+ Points and cores", RCStash.give.bind(PackedInt32Array([50, 50, 50, 50, 50]), 5000)], ["Start over", over]]
	if OS.is_debug_build(): # not in the game that people have
		buttons.insert(1, ["+ 20 of everything", RCStash.stock_up.bind(20)])
		buttons.insert(2, ["Level up", func() -> void: # as many matches as it takes
			var at := RCLevels.at(RCStash.climbed)
			for i in RCLevels.takes(at.x) - at.y:
				RCStash.give(PackedInt32Array([0, 0, 0, 0, 0]), 0, true)])
	for one: Array in buttons:
		var button := RCSettings._button(row, one[0], one[1])
		button.custom_minimum_size = Vector2(120, 28)
		button.add_theme_font_size_override("font_size", 13)
		RCSettings._paint(button, false)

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
	return [[_shelf._rail, Vector2(-240, 0)], [_shelf._scroll, Vector2(0, 46)], [_side, Vector2(760, 0)], [_foot, Vector2(0, 110)]]

## The first half of going from here to the inventory, which then takes over.
func clear_off() -> void:
	_hold.let_go()
	RCInventory.send_out(_pieces())
	RCInventory.dim(_shade, RCInventory.LIGHT, RCInventory.DIM, RCInventory.OUT)

func close() -> void:
	_hold.let_go()
	hide()

func _place() -> void:
	if size.x < 10.0:
		return
	var by := minf(size.y / 1080.0, size.x / 1600.0)
	_panel.scale = Vector2.ONE * by
	_panel.size = size / by

# --- Using it ---

func _choose(part: int, again := false) -> void:
	if _machine.is_running() or part == _chosen and not again:
		return
	_chosen = part
	_amount = 1
	_dress_tiles()
	_shelf.show_part(part)
	_hold.let_go()
	_machine.show_part(part)
	_tell()

func _dress_tiles() -> void:
	for kind: int in _shelf.tiles:
		_shelf.tiles[kind].locked = not RCStash.is_known(kind)
	_shelf.hold(_chosen)

func _set_mode(to: String) -> void:
	if _machine.is_running() or to == _mode:
		return
	_mode = to
	_amount = 1
	_hold.let_go()
	_machine.set_mode(to)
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
	_many.offset_transform_scale = Vector2(1.25, 1.25)
	RCUi.move(_many).tween_property(_many, "offset_transform_scale", Vector2.ONE, 0.18)
	_tell()

func _tell() -> void:
	var part := _chosen
	var state := RCStash.state(part)
	var running := _machine.is_running()
	var known := RCStash.is_known(part)
	var endless := RCStash.is_endless(part)
	_switch.here = _mode
	_chip.tier = RCTiers.tier_of(part)
	_chip.queue_redraw()
	_name.text = RCGrid.NAMES[RCTiers.part_of(part)].to_upper()
	_stats.text = "%d CPU     +%s RANKING     %d HEALTH     %d KG" % [RCTiers.cpu(part), RCTiers.says_rank(RCTiers.rank(part)), roundi(RCTiers.health(part)), RCTiers.mass(part)]
	_own.text = "NO LIMIT" if endless and known else "%d SPARE" % RCStash.spare(part) + ("   %d ON YOUR ROBOTS" % (RCStash.many(part) - RCStash.spare(part)) if RCStash.many(part) > RCStash.spare(part) else "")
	_about.text = RCInventory.about(part)
	_amount = clampi(_amount, 1, _most())
	_many.text = str(_amount)
	_hold.gain = _mode == "scrap"
	if _mode == "scrap":
		_hold.amount = RCStash.worth(part, _amount)
		_hold.enough = RCStash.spare(part) > 0
		_hold.says = "HOLD TO SALVAGE"
	else:
		_hold.amount = RCStash.bolt_cost(part) * _amount
		_hold.enough = RCStash.bolts >= _hold.amount
		_hold.says = "HOLD TO PRINT" if _hold.enough else "NOT ENOUGH CORES"
	for button: Array in [[_less, _amount > 1], [_more, _amount < _most()]]:
		button[0].disabled = not button[1]
		button[0].modulate.a = 1.0 if button[1] else 0.35
	_other.visible = not running and _mode == "print" and not known
	_other.text = "UNLOCK ITS BLUEPRINT FIRST"
	_buying.visible = not running and not endless and (RCStash.spare(part) > 0 if _mode == "scrap" else known)
	_note.visible = not _buying.visible and not _other.visible
	_note.text = ("PRINTING %d" if _mode == "print" else "SALVAGING %d") % _amount if running else "THESE ARE FREE, AND NEVER RUN OUT" if endless else "YOU DON'T HAVE ANY" if not RCStash.many(part) else "ALL OF THESE ARE ON YOUR ROBOTS"

func _do_it() -> void:
	if RCStash.scrap(_chosen, _amount) if _mode == "scrap" else RCStash.buy(_chosen, _amount):
		_machine.run()
		_tell()
		if _mode == "scrap":
			scrapped.emit()

func _on_finished() -> void:
	_tell()
	RCSound.menu("set")
	_own.pivot_offset = _own.size / 2.0
	_own.scale = Vector2(1.4, 1.4)
	_own.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(_own, "scale", Vector2.ONE, 0.35)
	var tile: RCPartTile = _shelf.tiles[_chosen]
	tile._sweep = 0.0
	tile.refresh()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_machine.charge = _hold.charge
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

## Print or salvage: a housing with the two cut into it, and a light under the one it's on.
class Switch extends Control:
	signal picked(mode: String)

	const MODES := ["print", "scrap"]
	const SAYS := { print = "PRINT", scrap = "SALVAGE" }
	const LEAN := 20.0

	var here := "print":
		set(to):
			here = to
			queue_redraw()
	var _over := ""
	var _warm := { print = 0.0, scrap = 0.0 }
	var _light := 0.0 # which it's under, or how far between

	func _init() -> void:
		custom_minimum_size.y = 46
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
		var tall := size.y - 6.0
		var middle := size.x / 2.0
		RCUi.metal(self, PackedVector2Array([Vector2(LEAN, 0), Vector2(size.x, 0), Vector2(size.x - LEAN, tall), Vector2(0, tall)]), RCUi.FRAME.lightened(0.20), RCUi.FRAME.darkened(0.05), 6.0)
		for i in 2:
			var one: String = MODES[i]
			var lit := maxf(_warm[one] * 0.55, float(one == here))
			var color := _color(one)
			var from := middle * i
			draw_polygon(PackedVector2Array([Vector2(from + LEAN, 3), Vector2(from + middle + (0.0 if i else LEAN), 3), Vector2(from + middle - (LEAN if i else 0.0), tall - 1), Vector2(from, tall - 1)]), RCTopBar._shade(Color(color, 0.0), Color(color, 0.26 * lit)))
			draw_string(RCUi.spaced(700), Vector2(from, tall / 2.0 + 6.0), SAYS[one], HORIZONTAL_ALIGNMENT_CENTER, middle, 16, Color(0.60, 0.65, 0.69).lerp(Color.WHITE, lit))
		for groove: Array in [[0.0, RCUi.RECESS, 3.0], [2.0, Color(1, 1, 1, 0.11), 1.0]]:
			draw_line(Vector2(middle + LEAN + groove[0] - 2.0, 5), Vector2(middle + groove[0] + 2.0, tall - 4), groove[1], groove[2], true)
		var glow := _color("print").lerp(_color("scrap"), _light)
		var start := lerpf(8.0, middle + 8.0, _light)
		var end := lerpf(middle - 8.0, size.x - LEAN - 8.0, _light)
		draw_line(Vector2(start, tall), Vector2(end, tall), Color(glow, 0.35), 7.0, true)
		draw_line(Vector2(start, tall), Vector2(end, tall), glow.lightened(0.35), 2.5, true)

	static func _color(mode: String) -> Color:
		return RCUi.RED if mode == "scrap" else RCUi.CYAN
