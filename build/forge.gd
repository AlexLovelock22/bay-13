class_name RCForge
extends Control
## Where parts come from: a shop on the left with everything there is, and the machines on the right. The printer makes as many as
## you like of anything whose blueprint's been unlocked, for so many bolts each. The press scraps the ones no robot of yours needs,
## and gives half of that back.

signal go(tab: String, part: int)
signal scrapped

const Part = RCGrid.Part
const SECTIONS := {
	"ALL": RCGrid.BUILD_ORDER, "BLOCKS": [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER, Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW],
	"MOVEMENT": [Part.WHEEL, Part.HOVER, Part.LEG, Part.THRUSTER, Part.MINI_THRUSTER], "WEAPONS": [Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA],
}
const ACROSS := 5
const MOST := 99 # at once

var _shade := ColorRect.new()
var _shop := RCPlate.new()
var _side := RCPlate.new()
var _grid := GridContainer.new()
var _tabs := {} # section -> its button
var _tiles := {} # part -> RCPartTile, showing the tier that's chosen
var _tiers := RCTierRow.new(46.0)
var _tier := 1
var _machine := RCMachine.new()
var _modes := {} # "print" or "scrap" -> its button
var _mode := "print"
var _amount := 1
var _buying := HBoxContainer.new() # how many, and the button
var _less: Button
var _more: Button
var _many := RCUi.text(24, Color.WHITE, 700)
var _own := RCUi.text(17, RCUi.CYAN, 700)
var _again_in := 0.0
var _held_step := false
var _name := RCUi.text(28, Color.WHITE, 700)
var _about := RCUi.text(16, RCInventory.QUIET)
var _stats := RCUi.text(16, Color.WHITE, 600)
var _hold := RCHold.new()
var _other: Button
var _note := RCUi.text(18, RCUi.CYAN, 700)
var _test := HBoxContainer.new()
var _section := "ALL"
var _chosen: int = Part.WHEEL # its kind: the part and its tier
var _version := -1
var _icons: Callable

## `icons` gives a part's picture.
func _init(icons: Callable) -> void:
	_icons = icons

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	_shade.color = Color(0.008, 0.014, 0.020, 0.72)
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_make_shop()
	_make_side()
	make_test_row(self, _test)
	resized.connect(_place)
	for piece: Control in [_shop, _side]:
		piece.resized.connect(_place)

func _make_shop() -> void:
	add_child(_shop)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 16)
	_shop.add_child(rows)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	rows.add_child(top)
	top.add_child(RCUi.Title.new("FORGE"))
	for section: String in SECTIONS:
		var button := RCSettings._button(top, section, _show_section.bind(section))
		button.custom_minimum_size = Vector2(104, 36)
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		_tabs[section] = button
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(gap)
	top.add_child(_tiers)
	_tiers.picked.connect(func(tier: int) -> void:
		var kind := RCTiers.at(RCTiers.part_of(_chosen), tier)
		_choose(kind if kind >= 0 else RCTiers.kind(SECTIONS[_section][0], tier)))
	_grid.columns = ACROSS
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.custom_minimum_size = Vector2(ACROSS * 176 + (ACROSS - 1) * 12, 4 * 158 + 3 * 12)
	rows.add_child(_grid)
	for part: int in RCGrid.BUILD_ORDER:
		var tile := RCPartTile.new(part, _icons.call(part))
		tile.shop = true
		tile.custom_minimum_size.y = 158
		tile.pressed.connect(func() -> void:
			RCSound.menu("press")
			_choose(tile.part))
		tile.mouse_entered.connect(RCSound.menu.bind("point"))
		_grid.add_child(tile)
		_tiles[part] = tile

func _make_side() -> void:
	add_child(_side)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 9)
	_side.add_child(rows)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	rows.add_child(top)
	for one: Array in [["print", "PRINT"], ["scrap", "SALVAGE"]]:
		_modes[one[0]] = RCSettings._button(top, one[1], _set_mode.bind(one[0]))
		_modes[one[0]].custom_minimum_size = Vector2(116, 34)
	_stats.size_flags_horizontal = SIZE_EXPAND_FILL
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_stats)
	rows.add_child(_machine)
	_machine.finished.connect(_on_finished)
	_machine.struck.connect(func() -> void: RCUi.shake(_side, 5.0))
	var line := HBoxContainer.new()
	rows.add_child(line)
	_name.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(_name)
	line.add_child(_own)
	_about.custom_minimum_size = Vector2(RCMachine.SHAPE.x, 46)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.max_lines_visible = 2
	_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rows.add_child(_about)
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

## Until matches pay for things: more to spend, and a way back to the start. On both pages.
static func make_test_row(page: Control, row: HBoxContainer) -> void:
	page.add_child(row)
	row.add_theme_constant_override("separation", 7)
	var label := RCUi.text(14, RCInventory.QUIET, 600)
	label.text = "TESTING"
	row.add_child(label)
	for one: Array in [["+ Points and bolts", RCStash.give.bind(PackedInt32Array([50, 50, 50, 50, 50]), 5000)], ["Start over", RCStash.start_over]]:
		var button := RCSettings._button(row, one[0], one[1])
		button.custom_minimum_size = Vector2(120, 28)
		button.add_theme_font_size_override("font_size", 13)
		RCSettings._paint(button, false)

# --- Coming and going ---

func open(part := -1) -> void:
	_version = -1
	RCStash.count_needs()
	_hold.let_go()
	_machine.show_part(_chosen) # if it was left running, that's over: the parts were counted when it began
	show()
	_place()
	modulate.a = 0.0
	RCUi.move(self, Tween.TRANS_LINEAR).tween_property(self, "modulate:a", 1.0, 0.12)
	if part >= 0 and not RCTiers.part_of(part) in SECTIONS[_section]:
		_section = "ALL"
	_show_section(_section)
	_choose(part if RCTiers.part_of(part) in RCGrid.BUILD_ORDER else _chosen, true)
	_shop.arrive()
	_side.arrive()

func close() -> void:
	_hold.let_go()
	hide()

func _place() -> void:
	if size.x < 10.0:
		return
	var by := minf(minf(size.y / 1080.0, size.y / (_side.size.y + 146.0)), size.x / (_shop.size.x + _side.size.x + 66.0))
	var wide := (_shop.size.x + _side.size.x + 22.0) * by
	for piece: Control in [_shop, _side, _test]:
		piece.scale = Vector2.ONE * by
	var top := 122.0 * size.y / 1080.0
	_shop.position = Vector2((size.x - wide) / 2.0, top)
	_side.position = Vector2(_shop.position.x + (_shop.size.x + 22.0) * by, top)
	_test.position = Vector2(_shop.position.x, _shop.position.y + (_shop.size.y + 14.0) * by)

# --- Using it ---

func _show_section(section: String) -> void:
	_section = section
	for one: String in _tabs:
		RCSettings._paint(_tabs[one], one == section)
	var along := 0
	for part: int in _tiles:
		var tile: RCPartTile = _tiles[part]
		tile.visible = part in SECTIONS[section] and RCTiers.exists(RCTiers.kind(part, _tier))
		if tile.visible:
			tile.roll_up(0.08 + 0.025 * along)
			along += 1

func _choose(part: int, again := false) -> void:
	if _machine.is_running() or part == _chosen and not again:
		return
	_chosen = part
	_amount = 1
	_tier = RCTiers.tier_of(part)
	_dress_tiles()
	for one: int in _tiles:
		_tiles[one].held = _tiles[one].part == part
		_tiles[one]._settled = false
	_hold.let_go()
	_machine.show_part(part)
	_tell()

func _dress_tiles() -> void:
	_tiers.show_tier(_tier, func(tier: int) -> bool: return RCGrid.BUILD_ORDER.any(func(part: int) -> bool: return RCStash.is_known(RCTiers.kind(part, tier))))
	for part: int in _tiles:
		var kind := RCTiers.kind(part, _tier)
		_tiles[part].visible = part in SECTIONS[_section] and RCTiers.exists(kind)
		_tiles[part].show_kind(kind, _icons.call(kind))
		_tiles[part].locked = not RCStash.is_known(kind)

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
	for one: String in _modes:
		RCSettings._paint(_modes[one], one == _mode)
	_name.text = RCTiers.named(part).to_upper()
	_stats.text = "%d CPU    +%s ranking    %d health    %d kg" % [RCTiers.cpu(part), RCTiers.says_rank(RCTiers.rank(part)), roundi(RCTiers.health(part)), RCTiers.mass(part)]
	_own.text = "NO LIMIT" if endless and known else "%d OWNED" % RCStash.many(part) + ("   %d SPARE" % RCStash.spare(part) if _mode == "scrap" else "")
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
		_hold.says = "HOLD TO PRINT" if _hold.enough else "NOT ENOUGH BOLTS"
	for button: Array in [[_less, _amount > 1], [_more, _amount < _most()]]:
		button[0].disabled = not button[1]
		button[0].modulate.a = 1.0 if button[1] else 0.35
	_other.visible = not running and _mode == "print" and not known
	_other.text = "UNLOCK ITS BLUEPRINT FIRST"
	_buying.visible = not running and not endless and (RCStash.spare(part) > 0 if _mode == "scrap" else known)
	_note.visible = not _buying.visible and not _other.visible
	_note.text = ("PRINTING %d" if _mode == "print" else "SALVAGING %d") % _amount if running else "PLAIN BLOCKS ARE FREE, AND NEVER RUN OUT" if endless else "YOU DON'T HAVE ANY" if not RCStash.many(part) else "ALL OF THESE ARE ON YOUR ROBOTS"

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
	var tile: RCPartTile = _tiles[RCTiers.part_of(_chosen)]
	tile._sweep = 0.0
	tile._settled = false

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_machine.charge = _hold.charge
	_again_in -= delta
	for one: Array in [[_less, -1], [_more, 1]]: # held down, it keeps going
		if one[0].button_pressed and _again_in <= 0.0:
			_again_in = 0.06
			if _held_step:
				_add(one[1])
			else:
				_held_step = true
				_again_in = 0.40
	if not _less.button_pressed and not _more.button_pressed:
		_held_step = false
		_again_in = 0.0
	if _version != RCStash.version:
		_version = RCStash.version
		_dress_tiles()
		if not _machine.is_running():
			_machine.show_part(_chosen)
			_tell()

## The keys that are for this page. False if it's for something else.
func key(event: InputEventKey) -> bool:
	var list: Array = SECTIONS[_section].filter(func(part: int) -> bool: return RCTiers.exists(RCTiers.kind(part, _tier)))
	for way: Array in [["fly_left", KEY_LEFT, -1], ["fly_right", KEY_RIGHT, 1], ["fly_ahead", KEY_UP, -ACROSS], ["fly_back", KEY_DOWN, ACROSS]]:
		if event.keycode == way[1] or RCKeys.is_it(event, way[0]):
			var to: int = list.find(RCTiers.part_of(_chosen)) + way[2]
			if to >= 0 and to < list.size():
				RCSound.menu("point")
				_choose(RCTiers.kind(list[to], _tier))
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
