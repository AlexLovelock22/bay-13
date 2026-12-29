class_name RCKeysMenu
extends RCPlate
## The controls page, from the Esc menu: a picture of the keyboard and mouse, and every control with its keys. Click a control's
## key and press a new one, or click a key in the picture and then what it should do. The controller has a page of its own, which works the same.

signal left

const TIP := "Click a control and press its new key. Or click a key in the picture, then the control to put on it. Right click takes a key off."
const TIP_PAD := "Click a control and press its new button, or click a button up here first. Right click or X takes one off. In menus they always do the same."
const ELSEWHERE := { edit = "In the garage, A on the robot that's out does that." } # what a controller does another way
const COLUMNS := [["FLYING ROUND THE BAY", "PARTS"], ["YOUR ROBOT", "OPEN"], ["DRIVING", "ANYWHERE"], ["VIEW", "GO TO"]]
const WIDE := 352.0

var _board := RCKeyboard.new()
var _picture := RCPadBoard.new()
var _pad := false # it's showing the controller
var _views := {} # button -> whether it's the controller's
var _for_keys: Array[Control] = [] # what's only for the keyboard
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
	_gap(top, 10)
	for one: Array in [["Keyboard", false], ["Controller", true]]:
		var view := RCSettings._button(top, one[0], _show_view.bind(one[1]))
		view.custom_minimum_size.x = 120
		view.size_flags_vertical = SIZE_SHRINK_CENTER
		_views[view] = one[1]
	_gap(top, 10)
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
		_for_keys.append(button)
	_for_keys.append(_layout)

	_board.size_flags_horizontal = SIZE_SHRINK_CENTER
	rows.add_child(_board)
	_board.pointed.connect(_point_at)
	_board.picked.connect(_pick)
	_picture.size_flags_horizontal = SIZE_SHRINK_CENTER
	rows.add_child(_picture)
	_picture.pointed.connect(_point_at)
	_picture.picked.connect(_pick)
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
				_take_off(what, slot))
		chip.draw.connect(func() -> void:
			var code := _code(what, slot)
			if code & RCKeys.PAD and not (_for == what and _slot == slot):
				var button := code & ~RCKeys.PAD
				RCPadIcons.draw(chip, button, Vector2((chip.size.x - RCPadIcons.wide(button, 20.0)) / 2.0, chip.size.y / 2.0), 20.0, Color.WHITE))
		_chips[what].append(chip)

# What's in one of a control's two places, on the page that's showing.
func _code(what: String, slot: int) -> int:
	return (RCKeys.pad_codes(what) if _pad else RCKeys.keys(what))[slot]

func _take_off(what: String, slot: int) -> void:
	if _pad and slot == 0 and RCKeys.STICK.has(what):
		_say("%s is always on the left stick." % RCKeys.title(what), RCUi.AMBER)
		return
	if _pad:
		RCKeys.put_pad(what, slot, 0)
	else:
		RCKeys.put(what, slot, 0)
	_say("%s: that %s is taken off." % [RCKeys.title(what), "button" if _pad else "key"])
	_refresh()

# --- Coming and going ---

## Whether the next thing pressed goes on a control.
func is_waiting() -> bool:
	return is_visible_in_tree() and _for != ""

func _show_view(pad: bool) -> void:
	_pad = pad
	_asked = 0.0
	_let_go()
	_board.visible = not pad
	_picture.visible = pad
	for one in _for_keys:
		one.visible = not pad
	_board.arrive()
	_refresh()
	reset_size.call_deferred()

func open() -> void:
	_size = RCKeys.look("size", "100%")
	if not RCKeyboard.SIZES.has(_size):
		_size = "100%"
	_tall = RCKeys.look("tall_enter", _has_tall_enter())
	_layout.text = _layout_name().to_upper()
	_board.build(_size, _tall)
	_show_view(RCGamepad.used)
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
	if _pad and (slot == 0 and RCKeys.STICK.has(what) or ELSEWHERE.has(what)):
		_say(ELSEWHERE.get(what, "%s is always on the left stick. You can put it on a button as well, beside that." % RCKeys.title(what)), RCUi.AMBER)
		return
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
	_say(("Press a button for %s, or click one in the picture. " + RCPadIcons.word(JOY_BUTTON_START) + " or Esc to leave it as it is." if _pad else "Press a key or mouse button for %s, or click one in the picture. Esc to leave it as it is.") % RCKeys.title(what).to_upper(), RCUi.AMBER)
	_refresh()

func _pick(key: int) -> void:
	if _for:
		_give(_for, _slot, key)
	elif key & RCKeys.PAD and RCPadBoard.FIXED.has(key & ~RCKeys.PAD):
		_say(_no_change(key), RCUi.AMBER)
	elif key == KEY_ESCAPE:
		_say("Esc always opens and closes menus.", RCUi.AMBER)
	elif key == _key:
		_let_go()
		_refresh()
	else:
		_let_go()
		_key = key
		_board.chosen = key
		_picture.chosen = key
		_say("%s: now click the control to put on it. %s" % [RCKeys.cap(key), _does(key)], RCUi.AMBER)

func _no_change(code: int) -> String:
	return "%s always does that: it can't be changed." % RCKeys.cap(code).capitalize()

func _give(what: String, slot: int, code: int) -> void:
	var key := code & ~RCKeys.MASKS
	if code & RCKeys.PAD and RCPadBoard.FIXED.has(code & ~RCKeys.PAD):
		_say(_no_change(code), RCUi.RED)
	elif code & RCKeys.PAD and not RCKeys.cap(code):
		_say("That button can't be used.", RCUi.RED)
	elif key == KEY_ESCAPE:
		_say("Esc always opens and closes menus, so nothing else can go on it.", RCUi.RED)
	elif what in RCKeys.HELD and key in [RCKeys.WHEEL_UP, RCKeys.WHEEL_DOWN]:
		_say("The wheel can't be held down, so %s can't go on it." % RCKeys.title(what), RCUi.RED)
	else:
		if _pad:
			RCKeys.put_pad(what, slot, code)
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
		_picture.flash(key)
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
	_picture.chosen = 0
	_say(TIP_PAD if _pad else TIP)

func _on_reset() -> void:
	if _asked <= 0.0:
		_asked = 3.0
		_reset.text = "Sure? Click again"
		RCConfirm.redden(_reset, 1.0)
		return
	_asked = 0.0
	if _pad:
		RCKeys.reset_pads()
	else:
		RCKeys.reset()
	RCSound.menu("set")
	_let_go()
	_say("Every %s is back where it started. The %s's are as they were." % (["button", "keyboard"] if _pad else ["key", "controller"]), RCUi.CYAN)
	_refresh()
	_board.arrive()

func _process(delta: float) -> void:
	super(delta)
	if _asked > 0.0:
		_asked -= delta
	elif _reset.text != ("Put the buttons back" if _pad else "Put the keys back"):
		_reset.text = "Put the buttons back" if _pad else "Put the keys back"
		RCSettings._paint(_reset, false)
	if _for and is_visible_in_tree():
		_chips[_for][_slot].modulate = Color.WHITE.lerp(Color(1, 1, 1, 0.45), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.009))

# Before the menu behind it (build/settings.gd), so nothing pressed here does anything else.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadButton:
		_hear_button(event)
		return
	var code := RCKeys.code_of(event)
	if _pad and event is InputEventMouseButton: # only for clicking on things
		return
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
	elif event.echo or not code or _pad:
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

# The rest of what a controller does here is in build/pad_menus.gd, as in any menu.
func _hear_button(event: InputEventJoypadButton) -> void:
	if not event.pressed or RCGamepad.is_away():
		return
	if _for:
		if _pad and event.button_index != JOY_BUTTON_START:
			_give(_for, _slot, RCKeys.PAD | event.button_index)
		else:
			_let_go()
			_refresh()
	elif event.button_index == JOY_BUTTON_X:
		for what: String in _chips:
			for slot in 2:
				if _chips[what][slot].is_hovered() and _code(what, slot):
					_take_off(what, slot)
	else:
		return
	get_viewport().set_input_as_handled()

# --- Showing them ---

func _say(text: String, color := RCInventory.QUIET) -> void:
	_tip.text = text
	_tip.add_theme_color_override("font_color", color)

## What a key does, in words.
func _does(key: int) -> String:
	if key == KEY_ESCAPE:
		return "opens and closes menus."
	if key & RCKeys.PAD and RCPadBoard.FIXED.has(key & ~RCKeys.PAD):
		var fixed: Array = RCPadBoard.FIXED[key & ~RCKeys.PAD]
		return "%s (bay), %s (driving). It can't be changed." % [fixed[0], fixed[1]]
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
		_say("%s: %s" % [RCKeys.cap(key), _does(key)] if key else TIP_PAD if _pad else TIP)

func _show_control(what: String) -> void:
	_board.marked = []
	_picture.marked = RCKeys.pad_codes(what) if what and _pad else []
	if what and not _pad:
		for code: int in RCKeys.keys(what):
			_board.marked += RCKeys.caps(code)

func _refresh() -> void:
	_board.refresh()
	_picture.refresh()
	for button: Button in _views:
		RCSettings._paint(button, _views[button] == _pad)
	for button: Button in _sizes:
		RCSettings._paint(button, _sizes[button] == _size)
	for button: Button in _shapes:
		RCSettings._paint(button, _shapes[button] == _tall)
	for what: String in _chips:
		for slot in 2:
			var chip: Button = _chips[what][slot]
			var code := _code(what, slot)
			var waiting := _for == what and _slot == slot
			chip.modulate = Color.WHITE
			chip.text = ("PRESS ONE" if _pad else "PRESS A KEY") if waiting else "" if code & RCKeys.PAD else RCKeys.short(code) if code else "+"
			chip.queue_redraw()
			RCSettings._paint(chip, waiting)
			if code and RCKeys.clashes(what, code):
				RCConfirm.redden(chip, 0.8)
			for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
				chip.add_theme_color_override(state, Color.WHITE if code or waiting else Color(RCInventory.QUIET, 0.4))
			for state: String in ["normal", "hover", "pressed"]: # a small one
				var box: StyleBoxFlat = chip.get_theme_stylebox(state).duplicate()
				box.set_content_margin_all(2)
				chip.add_theme_stylebox_override(state, box)
