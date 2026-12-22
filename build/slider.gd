class_name RCSlider
extends Control
## A lever in a slot, for the settings: drag it or click anywhere along it, and right click puts it back where it started.
## With a sound group, a meter under it shows how loud that is right now.

signal moved(to: float) ## All the while it's being dragged.
signal dropped ## And once it's let go.

const GRIP := 9.0 # half as wide as the lever
const SLOT := 7.0
const NOTCHES := 20

var low := 0.0
var high := 1.0
var step := 0.05
var start := 1.0
var value := 1.0:
	set(to):
		value = clampf(low + roundf((to - low) / step) * step, low, high)
		queue_redraw()
var group := &"" ## Whose level the meter shows.
var _shown := 0.0 # catches up with the value, so it slides there when it's clicked
var _level := 0.0
var _drag := false
var _over := 0.0
var _pointed := false

func _init() -> void:
	custom_minimum_size = Vector2(330, 28)
	mouse_filter = MOUSE_FILTER_PASS
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void:
		_pointed = true
		RCSound.menu("point"))
	mouse_exited.connect(func() -> void: _pointed = false)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag = true
			_go_to(event.position.x)
		elif _drag:
			_drag = false
			dropped.emit()
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and not _drag:
		_set_to(start)
		dropped.emit()
		accept_event()
	elif event is InputEventMouseMotion and _drag:
		_go_to(event.position.x)
		accept_event()

func _go_to(x: float) -> void:
	_set_to(lerpf(low, high, (x - GRIP) / (size.x - GRIP * 2.0)))

func _set_to(to: float) -> void:
	var was := value
	value = to
	if is_equal_approx(value, was):
		return
	if floori(_along(was) * NOTCHES + 0.001) != floori(_along(value) * NOTCHES + 0.001):
		RCSound.menu("slide")
	moved.emit(value)

func _along(of: float) -> float:
	return (of - low) / (high - low)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_drag = false
		return
	var to := _along(value)
	var over := float(_pointed or _drag)
	var loud := RCSound.level(group) if group else 0.0
	loud = maxf(loud, _level - delta * 1.6)
	if absf(_shown - to) > 0.0005 or _over != over or absf(loud - _level) > 0.0005:
		_shown = lerpf(_shown, to, 1.0 - exp(-30.0 * delta)) if absf(_shown - to) > 0.001 else to
		_over = move_toward(_over, over, delta / 0.1)
		_level = loud
		queue_redraw()

func _draw() -> void:
	var middle := size.y / 2.0 - (3.0 if group else 0.0)
	var from := GRIP
	var wide := size.x - GRIP * 2.0
	var slot := Rect2(from - 3.0, middle - SLOT / 2.0, wide + 6.0, SLOT)
	draw_rect(slot.grow(2.0), RCUi.EDGE)
	draw_rect(slot, RCUi.RECESS)
	var x := from + wide * _shown
	draw_rect(Rect2(slot.position, Vector2(x - slot.position.x, SLOT)), RCUi.CYAN.darkened(0.35 - 0.2 * _over))
	if group:
		for i in 40: # the meter, in little lamps
			var lit := _level * 40.0 > i
			var color := RCUi.RED if i > 36 else RCUi.AMBER if i > 29 else RCUi.CYAN
			draw_rect(Rect2(from + wide * i / 40.0, middle + 11.0, wide / 40.0 - 2.0, 3.0), Color(color, 0.95 if lit else 0.13))
	else:
		for i in 11:
			draw_rect(Rect2(from + wide * i / 10.0 - 0.5, middle + 9.0, 1.0, 4.0 if i % 5 else 6.0), RCUi.EDGE)
	var tall := 10.0 + 1.5 * _over - (1.0 if _drag else 0.0)
	var lever := PackedVector2Array([Vector2(-GRIP + 4, -tall), Vector2(GRIP, -tall), Vector2(GRIP, tall - 4), Vector2(GRIP - 4, tall), Vector2(-GRIP, tall), Vector2(-GRIP, -tall + 4)])
	var place := Transform2D(0.0, Vector2(x, middle))
	draw_colored_polygon(place.translated(Vector2(0, 2)) * lever, Color(0, 0, 0, 0.5))
	draw_colored_polygon(place * lever, RCUi.ARMOUR.lightened(0.5 * _over))
	draw_rect(Rect2(x - 1.0, middle - tall + 4.0, 2.0, tall * 2.0 - 8.0), RCUi.CYAN.darkened(0.3) if _drag else RCUi.INK)
