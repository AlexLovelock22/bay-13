class_name RCLookPanel
extends Control
## The sliders for how the yard's ground, grass, stones and bushes look (build/yard_look.gd), down the left of the screen while things are being
## moved about (build/mover.gd). The mouse is free, and holding its right button looks round and flies.

const WIDE := 470.0
const EDGE := 14.0

var _mover: RCMover
var _box := PanelContainer.new()
var _levers := {} # name -> [its slider, what it says]
var _foot := RCUi.text(14, RCUi.AMBER)
var _fps := RCUi.text(16, RCUi.CYAN, 600)
var _looking := false
var _moved := {} # the sliders that have moved since it was last drawn: the mouse can move more often than that

func _init(mover: RCMover) -> void:
	_mover = mover
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	add_child(_box)
	_box.custom_minimum_size.x = WIDE
	_box.add_theme_stylebox_override("panel", RCUi.box(Color(RCUi.FRAME, 0.94), RCUi.CYAN.darkened(0.3), 16, 14))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	_box.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var title := RCUi.text(24, RCUi.ARMOUR, 700)
	title.text = "GROUND AND PLANTS"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_fps)
	for section: String in RCYardLook.ROWS:
		var heading := RCUi.text(13, Color(RCUi.ARMOUR, 0.7), 600)
		heading.text = section
		heading.custom_minimum_size.y = 25
		heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		column.add_child(heading)
		for row: Array in RCYardLook.ROWS[section]:
			_add(column, row)
	_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot.custom_minimum_size = Vector2(WIDE - 40.0, 44)
	_foot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(_foot)
	var low := HBoxContainer.new()
	column.add_child(low)
	var about := RCUi.text(13, Color(RCUi.ARMOUR, 0.7))
	about.text = "Right click a slider to reset it"
	about.size_flags_horizontal = SIZE_EXPAND_FILL
	low.add_child(about)
	RCSettings._button(low, "Reset all", _reset)

func _add(column: Container, row: Array) -> void:
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_PASS
	column.add_child(line)
	var named := RCUi.text(16, Color.WHITE)
	named.text = row[1]
	named.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(named)
	var slider := RCSlider.new()
	slider.custom_minimum_size.x = 210
	slider.low = row[2]
	slider.high = row[3]
	slider.start = row[4]
	line.add_child(slider)
	var says := RCUi.text(15, RCUi.CYAN, 600)
	says.custom_minimum_size.x = 62
	says.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(says)
	_levers[row[0]] = [slider, says]
	slider.moved.connect(func(to: float) -> void:
		RCYardLook.change(row[0], to)
		_moved[row[0]] = true)
	slider.dropped.connect(_save)

func _save() -> void:
	if not RCYardLook.save():
		_foot.text = "COULDN'T SAVE: maps/yard_look.json can't be written to"

func _reset() -> void:
	RCYardLook.values.clear()
	RCYardLook.show(_mover._drive.arena)
	_mark()
	_save()

func _mark() -> void:
	var waiting := 0
	for row in RCYardLook.rows():
		var value := RCYardLook.value(row[0])
		var waits := RCYardLook.waits(row[0])
		waiting += int(waits)
		_levers[row[0]][0].value = value
		_levers[row[0]][1].text = "%+d%%" % roundi(value * 100.0) if row[2] < 0.0 and value else "%d%%" % roundi(value * 100.0)
		_levers[row[0]][1].add_theme_color_override("font_color", RCUi.AMBER if waits else RCUi.CYAN)
	_foot.text = "Those in amber need a bake to show in full: close the game and run \"Update yard.bat\"" if waiting else ""

func open() -> void:
	show()
	_mark()
	_free(true)
	RCSound.menu("open")

func close() -> void:
	if visible:
		hide()
		_free(false)

# The mouse is for the sliders, or for looking round.
func _free(on: bool) -> void:
	_looking = not on
	_mover._drive._camera.held = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

func _process(_delta: float) -> void:
	if not visible:
		return
	if _mover._drive.get_parent()._settings.is_open(): # that has the mouse now, and gives it back
		hide()
		return
	if _moved:
		RCYardLook.show(_mover._drive.arena, _moved.keys())
		_moved.clear()
		_mark()
	_fps.text = "%d FPS" % Engine.get_frames_per_second()
	var needs := _box.get_combined_minimum_size()
	_box.size = needs
	_box.scale = Vector2.ONE * minf(1.0, (size.y - EDGE * 2.0) / needs.y) # all of it, on a small screen too
	_box.position = Vector2(EDGE, (size.y - needs.y * _box.scale.y) / 2.0)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and _looking: # its click isn't for anything else
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_free(true)
		if not event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo() and RCKeys.code_of(event) in [RCMover.LOOKS, RCMover.START]:
		close()
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void: # beside the panel
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_free(false)
	accept_event()
