class_name RCKeysMenu
extends RCPlate
## The controls page, from the Esc menu: a picture of the keyboard and mouse, and every control with its keys. Click a control's
## key and press a new one, or click a key in the picture and then what it should do.

signal left

const TIP := "Click a control and press its new key. Or click a key in the picture, then the control to put on it. Right click takes a key off."
const COLUMNS := [["FLYING ROUND THE BAY", "PARTS"], ["YOUR ROBOT", "OPEN"], ["DRIVING", "ANYWHERE"], ["VIEW", "GO TO"]]
const WIDE := 352.0

var _board := RCKeyboard.new()
var _tip := RCUi.text(17, RCInventory.QUIET)
var _layout := RCUi.text(15, RCInventory.QUIET)
var _names := {} # control -> its label
var _chips := {} # control -> its two buttons
var _sizes := {} # button -> what it stands for
var _shapes := {}
var _reset: Button
var _asked := 0.0 # seconds left to click Reset again
var _for := "" # the control that's waiting for a key
var _slot := 0
var _key := 0 # or the key that's waiting for a control
var _alone := 0 # Shift, Ctrl or Alt went down: it's the key itself if nothing else does before it's let go
var _size := ""
var _tall := true

func _ready() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 9)
	add_child(rows)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	rows.add_child(top)
	top.add_child(RCUi.Title.new("CONTROLS"))
	_layout.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_layout)
	_gap(top, 10)
	for one: String in RCKeyboard.SIZES:
		_sizes[RCSettings._button(top, one, func() -> void: _set_look("size", one))] = one
	_gap(top, 10)
	for one: Array in [["Tall Enter", true], ["Wide Enter", false]]:
		_shapes[RCSettings._button(top, one[0], func() -> void: _set_look("tall_enter", one[1]))] = one[1]
	for button: Button in _sizes.keys() + _shapes.keys():
		button.size_flags_vertical = SIZE_SHRINK_CENTER

	_board.size_flags_horizontal = SIZE_SHRINK_CENTER
	rows.add_child(_board)
	_board.pointed.connect(_point_at)
	_board.picked.connect(_pick)
	var line := HBoxContainer.new()
	rows.add_child(line)
	_tip.size_flags_horizontal = SIZE_EXPAND_FILL
	_tip.clip_text = true
	line.add_child(_tip)
	for one: Array in [["In the bay", RCKeyboard.BLUE], ["Driving", RCKeyboard.ORANGE], ["Does two things at once", RCUi.RED]]:
		_gap(line, 10)
		var spot := ColorRect.new()
		spot.color = one[1]
		spot.custom_minimum_size = Vector2(14, 5)
		spot.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(spot)
		var label := RCUi.text(14, RCInventory.QUIET)
		label.text = one[0]
		line.add_child(label)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	rows.add_child(columns)
	for sections: Array in COLUMNS:
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = WIDE
		column.add_theme_constant_override("separation", 2)
		columns.add_child(column)
		for section: String in sections:
			var heading := RCUi.text(14, RCInventory.ACCENT, 600)
			heading.text = section
			column.add_child(heading)
			for what: String in RCKeys.LIST[section]:
				_add_row(column, what)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(bottom)
	_reset = RCSettings._button(bottom, "Put them all back", _on_reset)
	var done := RCSettings._button(bottom, "Back  (Esc)", _leave)
	for button: Button in [_reset, done]:
		button.custom_minimum_size.x = 210
		RCSettings._paint(button, false)
	resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)
	hide()

static func _gap(into: Container, wide: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.x = wide
	into.add_child(gap)

func _add_row(into: Container, what: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = MOUSE_FILTER_PASS
	row.mouse_entered.connect(_show_control.bind(what))
	row.mouse_exited.connect(_show_control.bind(""))
	into.add_child(row)
	var label := RCUi.text(16, Color.WHITE)
	label.text = RCKeys.title(what) if RCKeys.keys(what) else ""
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	_names[what] = label
	_chips[what] = []
	for slot in 2:
		var chip := RCSettings._button(row, "", _on_chip.bind(what, slot))
		chip.custom_minimum_size = Vector2(96, 25)
		chip.clip_text = true
		chip.add_theme_font_size_override("font_size", 13)
		chip.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not _for:
				RCKeys.put(what, slot, 0)
				_say("%s: that key is taken off." % RCKeys.title(what))
				_refresh())
		_chips[what].append(chip)

# --- Coming and going ---

func open() -> void:
	_size = RCKeys.look("size", "100%")
	if not RCKeyboard.SIZES.has(_size):
		_size = "100%"
	_tall = RCKeys.look("tall_enter", _has_tall_enter())
	_layout.text = _layout_name().to_upper()
	_let_go()
	_board.build(_size, _tall)
	_board.arrive()
	_refresh()
	show()
	reset_size()
	_centre()
	arrive()

func _leave() -> void:
	_let_go()
	hide()
	left.emit()

static func _layout_name() -> String:
	return DisplayServer.keyboard_get_layout_name(DisplayServer.keyboard_get_current_layout())

# The keyboards sold with these layouts have the wide one; nearly everywhere else it's tall. There's no way to ask the keyboard itself.
static func _has_tall_enter() -> bool:
	var language := DisplayServer.keyboard_get_layout_language(DisplayServer.keyboard_get_current_layout()).left(2)
	return not (_layout_name().begins_with("US") or _layout_name().contains("United States") or language in ["zh", "ko", "th", "vi", "hi"])

func _set_look(what: String, to: Variant) -> void:
	RCKeys.set_look(what, to)
	if what == "size":
		_size = to
	else:
		_tall = to
	_board.build(_size, _tall)
	_board.arrive()
	_refresh()
	reset_size.call_deferred()

func _centre() -> void:
	var view := get_viewport_rect().size
	RCSettings.place(self, view)

# --- Changing a key ---

func _on_chip(what: String, slot: int) -> void:
	if _key:
		_give(what, slot, _key)
		return
	if _for == what and _slot == slot:
		_let_go()
		_refresh()
		return
	_for = what
	_slot = slot
	_alone = 0
	_say("Press a key or mouse button for %s, or click one in the picture. Esc to leave it as it is." % RCKeys.title(what).to_upper(), RCUi.AMBER)
	_refresh()

func _pick(key: int) -> void:
	if _for:
		_give(_for, _slot, key)
	elif key == KEY_ESCAPE:
		_say("Esc always opens and closes menus.", RCUi.AMBER)
	elif key == _key:
		_let_go()
		_refresh()
	else:
		_let_go()
		_key = key
		_board.chosen = key
		_say("%s: now click the control to put on it. %s" % [RCKeys.cap(key), _does(key)], RCUi.AMBER)

func _give(what: String, slot: int, code: int) -> void:
	var key := code & ~RCKeys.MASKS
	if key == KEY_ESCAPE:
		_say("Esc always opens and closes menus, so nothing else can go on it.", RCUi.RED)
	elif what in RCKeys.HELD and key in [RCKeys.WHEEL_UP, RCKeys.WHEEL_DOWN]:
		_say("The wheel can't be held down, so %s can't go on it." % RCKeys.title(what), RCUi.RED)
	else:
		RCKeys.put(what, slot, code)
		_let_go()
		var clashes := RCKeys.clashes(what, code)
		if clashes:
			_say("%s is on %s now, but so is %s: both will happen." % [RCKeys.title(what), RCKeys.short(code), ", ".join(clashes.map(RCKeys.title))], RCUi.RED)
		else:
			_say("%s is on %s now." % [RCKeys.title(what), RCKeys.short(code)], RCUi.CYAN)
		_refresh()
		_board.flash(key)
		_pop(_chips[what][slot])
		RCSound.menu("set")
		return
	RCSound.menu("no")
	RCUi.shake(_tip)

static func _pop(what: Control) -> void:
	what.offset_transform_scale = Vector2(0.6, 0.6)
	RCUi.move(what).tween_property(what, "offset_transform_scale", Vector2.ONE, 0.22)

func _let_go() -> void:
	_for = ""
	_key = 0
	_alone = 0
	_board.chosen = 0
	_say(TIP)

func _on_reset() -> void:
	if _asked <= 0.0:
		_asked = 3.0
		_reset.text = "Sure? Click again"
		RCConfirm.redden(_reset, 1.0)
		return
	_asked = 0.0
	RCKeys.reset()
	RCSound.menu("set")
	_let_go()
	_say("Every control is back where it started.", RCUi.CYAN)
	_refresh()
	_board.arrive()

func _process(delta: float) -> void:
	super(delta)
	if _asked > 0.0:
		_asked -= delta
	elif _reset.text != "Put them all back":
		_reset.text = "Put them all back"
		RCSettings._paint(_reset, false)
	if _for and is_visible_in_tree():
		_chips[_for][_slot].modulate = Color.WHITE.lerp(Color(1, 1, 1, 0.45), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.009))

# Before the menu behind it (build/settings.gd), so nothing pressed here does anything else.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var code := RCKeys.code_of(event)
	if event is InputEventMouseButton and code:
		if code in [RCKeys.WHEEL_UP, RCKeys.WHEEL_DOWN]:
			_board.tap(code)
		if not _for or not event.pressed or code == RCKeys.LMB: # that's for clicking on things here, and the picture has one
			return
		_give(_for, _slot, RCKeys.whole_code_of(event))
	elif not event is InputEventKey:
		return
	elif event.pressed and event.keycode == KEY_ESCAPE:
		if _for or _key:
			_let_go()
			_refresh()
		else:
			_leave()
	elif event.echo or not code:
		pass
	elif not _for:
		if event.pressed:
			_say("%s: %s" % [RCKeys.cap(code), _does(code)])
	elif RCKeys.MODIFIERS.has(code):
		if event.pressed:
			_alone = code
		elif _alone == code:
			_give(_for, _slot, code)
	elif event.pressed:
		_alone = 0
		_give(_for, _slot, RCKeys.whole_code_of(event))
	get_viewport().set_input_as_handled()

# --- Showing them ---

func _say(text: String, color := RCInventory.QUIET) -> void:
	_tip.text = text
	_tip.add_theme_color_override("font_color", color)

## What a key does, in words.
func _does(key: int) -> String:
	if key == KEY_ESCAPE:
		return "opens and closes menus."
	var said := PackedStringArray()
	for use: Array in RCKeys.uses(key):
		var with := RCKeys.short(use[1]) + " " if use[1] & RCKeys.MASKS else ""
		said.append("%s%s (%s)" % [with, RCKeys.title(use[0]), ["bay", "driving", "anywhere"][RCKeys.where(use[0])]])
	return ", ".join(said) if said else "nothing on it yet."

func _point_at(key: int) -> void:
	var on := RCKeys.uses(key).map(func(use: Array) -> String: return use[0]) if key else []
	for what: String in _names:
		_names[what].add_theme_color_override("font_color", RCUi.CYAN if what in on else Color.WHITE)
	if not _for and not _key:
		_say("%s: %s" % [RCKeys.cap(key), _does(key)] if key else TIP)

func _show_control(what: String) -> void:
	_board.marked = []
	if what:
		for code: int in RCKeys.keys(what):
			_board.marked += RCKeys.caps(code)

func _refresh() -> void:
	_board.refresh()
	for button: Button in _sizes:
		RCSettings._paint(button, _sizes[button] == _size)
	for button: Button in _shapes:
		RCSettings._paint(button, _shapes[button] == _tall)
	for what: String in _chips:
		for slot in 2:
			var chip: Button = _chips[what][slot]
			var code: int = RCKeys.keys(what)[slot]
			var waiting := _for == what and _slot == slot
			chip.modulate = Color.WHITE
			chip.text = "PRESS A KEY" if waiting else RCKeys.short(code) if code else "+"
			RCSettings._paint(chip, waiting)
			if code and RCKeys.clashes(what, code):
				RCConfirm.redden(chip, 0.8)
			for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
				chip.add_theme_color_override(state, Color.WHITE if code or waiting else Color(RCInventory.QUIET, 0.4))
			for state: String in ["normal", "hover", "pressed"]: # a small one
				var box: StyleBoxFlat = chip.get_theme_stylebox(state).duplicate()
				box.set_content_margin_all(2)
				chip.add_theme_stylebox_override(state, box)
