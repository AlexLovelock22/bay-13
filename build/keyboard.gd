class_name RCKeyboard
extends Control
## A picture of the keyboard and mouse for the controls page. What's on the keys comes from the keyboard layout in use, and they
## go down as the real ones do. A key with something on it is armour; the rest are dark.

signal pointed(key: int) # 0 for none
signal picked(key: int)

const UNIT := 52.0 # one key across
const GAP := 4.0
const EDGE := 15.0 # of the case, round the keys
const SIZES := { "60%": 15.0, "75%": 16.0, "TKL": 18.25, "100%": 22.5 } # how many keys across
const BLUE := RCUi.CYAN   # does something in the bay
const ORANGE := RCUi.AMBER # and while driving

class Cap:
	var key: int
	var says: String
	var shape: PackedVector2Array
	var middle: Vector2
	var box: Rect2
	var font_size := 13
	var down := 0.0
	var glow := 0.0 # just given something to do
	var bay := false
	var drive := false
	var clash := false
	func used() -> bool: return bay or drive

var marked: Array = []: # keys to light up
	set(to):
		marked = to
		queue_redraw()
var chosen := 0:
	set(to):
		chosen = to
		queue_redraw()
var _caps: Array[Cap] = []
var _case := Rect2()
var _mouse := Rect2()
var _over := 0
var _age := 0.0

func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_exited.connect(_point_at.bind(0))

## What size it is, and whether Enter is the tall one, with an extra key by the left Shift.
func build(size_: String, tall_enter: bool) -> void:
	_caps.clear()
	var wide: float = SIZES[size_]
	var top := 0.0 if size_ == "60%" else 1.1 if size_ == "75%" else 1.3
	_case = Rect2(0, 0, wide * UNIT + EDGE * 2.0, (top + 5.0) * UNIT + EDGE * 2.0)
	if size_ == "75%":
		_row(0, 0, [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12, KEY_PRINT, KEY_INSERT, KEY_DELETE])
	elif top:
		_row(0, 0, [KEY_ESCAPE])
		_row(2, 0, [KEY_F1, KEY_F2, KEY_F3, KEY_F4])
		_row(6.5, 0, [KEY_F5, KEY_F6, KEY_F7, KEY_F8])
		_row(11, 0, [KEY_F9, KEY_F10, KEY_F11, KEY_F12])
	_row(0, top, [KEY_ESCAPE if size_ == "60%" else KEY_QUOTELEFT, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, [KEY_BACKSPACE, 2.0]])
	_row(0, top + 1, [[KEY_TAB, 1.5], KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P, KEY_BRACKETLEFT, KEY_BRACKETRIGHT])
	_row(0, top + 2, [[KEY_CAPSLOCK, 1.75], KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_H, KEY_J, KEY_K, KEY_L, KEY_SEMICOLON, KEY_APOSTROPHE])
	var letters := [KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B, KEY_N, KEY_M, KEY_COMMA, KEY_PERIOD, KEY_SLASH, [KEY_SHIFT, 1.75 if size_ == "75%" else 2.75]]
	if tall_enter:
		_row(12.75, top + 2, [KEY_BACKSLASH])
		_tall_enter(top + 1)
		_row(0, top + 3, [[KEY_SHIFT, 1.25], KEY_SECTION] + letters)
	else:
		_row(13.5, top + 1, [[KEY_BACKSLASH, 1.5]])
		_row(12.75, top + 2, [[KEY_ENTER, 2.25]])
		_row(0, top + 3, [[KEY_SHIFT, 2.25]] + letters)
	_row(0, top + 4, [[KEY_CTRL, 1.25], [KEY_META, 1.25], [KEY_ALT, 1.25], [KEY_SPACE, 6.25]])
	if size_ == "75%":
		_row(10, top + 4, [KEY_ALT, KEY_MENU, KEY_CTRL, KEY_LEFT, KEY_DOWN, KEY_RIGHT])
		_row(14, top + 3, [KEY_UP, KEY_END])
		for i in 3:
			_row(15, top + i, [[KEY_HOME, KEY_PAGEUP, KEY_PAGEDOWN][i]])
	else:
		_row(10, top + 4, [[KEY_ALT, 1.25], [KEY_META, 1.25], [KEY_MENU, 1.25], [KEY_CTRL, 1.25]])
	if size_ in ["TKL", "100%"]:
		_row(15.25, 0, [KEY_PRINT, KEY_SCROLLLOCK, KEY_PAUSE])
		_row(15.25, top, [KEY_INSERT, KEY_HOME, KEY_PAGEUP])
		_row(15.25, top + 1, [KEY_DELETE, KEY_END, KEY_PAGEDOWN])
		_row(16.25, top + 3, [KEY_UP])
		_row(15.25, top + 4, [KEY_LEFT, KEY_DOWN, KEY_RIGHT])
	if size_ == "100%":
		_row(18.5, top, [KEY_NUMLOCK, KEY_KP_DIVIDE, KEY_KP_MULTIPLY, KEY_KP_SUBTRACT])
		_row(18.5, top + 1, [KEY_KP_7, KEY_KP_8, KEY_KP_9, [KEY_KP_ADD, 1.0, 2.0]])
		_row(18.5, top + 2, [KEY_KP_4, KEY_KP_5, KEY_KP_6])
		_row(18.5, top + 3, [KEY_KP_1, KEY_KP_2, KEY_KP_3, [KEY_KP_ENTER, 1.0, 2.0]])
		_row(18.5, top + 4, [[KEY_KP_0, 2.0], KEY_KP_PERIOD])
	for cap in _caps: # the pad's own block says what it is
		cap.says = cap.says.trim_prefix("NUM ") if cap.says != "NUM" else cap.says

	# The mouse: its two buttons with the wheel between them, and two more at the side.
	_mouse = Rect2(_case.end.x + 58, 0, 172, 308)
	var at := _mouse.position
	_add(RCKeys.LMB, _cut(Rect2(at + Vector2(8, 8), Vector2(58, 112)), 14), "LMB")
	_add(RCKeys.RMB, _cut(Rect2(at + Vector2(106, 8), Vector2(58, 112)), 14), "RMB")
	_add(RCKeys.WHEEL_UP, _cut(Rect2(at + Vector2(70, 14), Vector2(32, 32)), 5), "↑")
	_add(RCKeys.MMB, _cut(Rect2(at + Vector2(70, 50), Vector2(32, 32)), 5), "MMB", 10)
	_add(RCKeys.WHEEL_DOWN, _cut(Rect2(at + Vector2(70, 86), Vector2(32, 32)), 5), "↓")
	_add(RCKeys.MOUSE | MOUSE_BUTTON_XBUTTON2, _cut(Rect2(at + Vector2(-16, 134), Vector2(30, 48)), 5), "5")
	_add(RCKeys.MOUSE | MOUSE_BUTTON_XBUTTON1, _cut(Rect2(at + Vector2(-16, 188), Vector2(30, 48)), 5), "4")
	custom_minimum_size = Vector2(_mouse.end.x, maxf(_case.end.y, _mouse.end.y))
	refresh()

func _row(x: float, y: float, keys: Array) -> void:
	for one: Variant in keys:
		var key: int = one[0] if one is Array else one
		var wide: float = one[1] if one is Array else 1.0
		var tall: float = one[2] if one is Array and one.size() > 2 else 1.0
		_add(key, _cut(Rect2(EDGE + x * UNIT + GAP / 2.0, EDGE + y * UNIT + GAP / 2.0, wide * UNIT - GAP, tall * UNIT - GAP)), RCKeys.cap(key))
		x += wide

func _tall_enter(y: float) -> void:
	var a := Vector2(EDGE + 13.5 * UNIT + GAP / 2.0, EDGE + y * UNIT + GAP / 2.0)
	var b := Vector2(EDGE + 15.0 * UNIT - GAP / 2.0, EDGE + (y + 2.0) * UNIT - GAP / 2.0)
	var step := a + Vector2(0.25 * UNIT, UNIT - GAP)
	_add(KEY_ENTER, PackedVector2Array([a + Vector2(6, 0), Vector2(b.x, a.y), b - Vector2(0, 6), b - Vector2(6, 0), Vector2(step.x, b.y), step, Vector2(a.x, step.y), a + Vector2(0, 6)]), "ENTER")

func _add(key: int, shape: PackedVector2Array, says: String, font_size := 0) -> void:
	var cap := Cap.new()
	cap.key = key
	cap.shape = shape
	cap.says = says
	cap.box = Rect2(shape[0], Vector2.ZERO)
	for point in shape:
		cap.box = cap.box.expand(point)
	cap.middle = cap.box.get_center()
	cap.font_size = font_size if font_size else 16 if says.length() == 1 else 12
	_caps.append(cap)

static func _cut(box: Rect2, by := 6.0) -> PackedVector2Array:
	return PackedVector2Array([box.position + Vector2(by, 0), Vector2(box.end.x, box.position.y), box.end - Vector2(0, by), box.end - Vector2(by, 0), Vector2(box.position.x, box.end.y), box.position + Vector2(0, by)])

## Looks again at what each key does.
func refresh() -> void:
	for cap in _caps:
		cap.bay = cap.key == KEY_ESCAPE
		cap.drive = cap.bay
		cap.clash = false
		for use: Array in RCKeys.uses(cap.key):
			var where := RCKeys.where(use[0])
			cap.bay = cap.bay or where != RCKeys.DRIVING
			cap.drive = cap.drive or where != RCKeys.BUILDING
			if use[1] & ~RCKeys.MASKS == cap.key and RCKeys.clashes(use[0], use[1]):
				cap.clash = true
	queue_redraw()

## A key has just been given something to do.
func flash(key: int) -> void:
	for cap in _caps:
		if cap.key == key:
			cap.glow = 1.0

func has(key: int) -> bool:
	return _caps.any(func(cap: Cap) -> bool: return cap.key == key)

## The keys drop into place, from left to right.
func arrive() -> void:
	_age = 0.0

func tap(key: int) -> void:
	for cap in _caps:
		if cap.key == key:
			cap.down = 1.0

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var moving := _age < 1.0 or chosen != 0 # it's only drawn again if something is, as there's a lot of it
	_age += delta
	for cap in _caps:
		var down := RCKeys._is_down(cap.key)
		moving = moving or cap.down != float(down) or cap.glow > 0.0
		cap.down = move_toward(cap.down, float(down), delta * (22.0 if down else 7.0))
		cap.glow = move_toward(cap.glow, 0.0, delta * 1.4)
	if moving:
		queue_redraw()

func _at(point: Vector2) -> int:
	for cap in _caps:
		if Geometry2D.is_point_in_polygon(point, cap.shape):
			return cap.key
	return 0

func _point_at(key: int) -> void:
	if key != _over:
		_over = key
		queue_redraw()
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if key else CURSOR_ARROW
		pointed.emit(key)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point_at(_at(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var key := _at(event.position)
		if key:
			picked.emit(key)
			accept_event()

func _draw() -> void:
	draw_style_box(RCUi.box(RCUi.RECESS, RCUi.EDGE, 0, 16), _case)
	for corner: Vector2 in [Vector2(_case.end.x - 8, 8), Vector2(8, _case.end.y - 8)]:
		RCUi.bolt(self, corner, 3.0)
	# The mouse's body and the end of its cable.
	var top := _mouse.position + Vector2(_mouse.size.x / 2.0, 0)
	draw_line(top + Vector2(0, -7), top, RCUi.EDGE, 5.0)
	var body := RCUi.box(RCUi.RECESS, RCUi.EDGE, 0, 30)
	body.corner_radius_bottom_left = 46
	body.corner_radius_bottom_right = 46
	body.corner_radius_top_right = 30
	body.corner_detail = 5
	draw_style_box(body, _mouse)
	RCUi.hazard(self, Rect2(_mouse.position + Vector2(56, 262), Vector2(60, 8)))
	for cap in _caps:
		_draw_cap(cap)

func _draw_cap(cap: Cap) -> void:
	var come := clampf((_age - cap.middle.x * 0.00022) / 0.16, 0.0, 1.0)
	if come <= 0.0:
		return
	come = 1.0 - pow(1.0 - come, 3.0)
	var lit := cap.key in marked or cap.key == chosen or cap.key == _over
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	var face := RCUi.ARMOUR.darkened(0.10) if cap.used() else RCUi.FRAME.lightened(0.07)
	if cap.clash:
		face = face.lerp(RCUi.RED, 0.75)
	if lit:
		face = face.lerp(RCUi.CYAN, 0.55 + (0.35 * pulse if cap.key == chosen else 0.0))
	face = face.lerp(RCUi.CYAN, maxf(cap.down, cap.glow * 0.8))
	var sink := 4.0 * cap.down - 22.0 * (1.0 - come)
	draw_set_transform(Vector2(0, 5.0))
	draw_colored_polygon(cap.shape, Color(face.darkened(0.62), come))
	draw_set_transform(Vector2(0, sink))
	draw_colored_polygon(cap.shape, Color(face, come))
	var ring := cap.shape.duplicate()
	ring.append(ring[0])
	draw_polyline(ring, Color(RCUi.CYAN if lit else face.lightened(0.25), come), 2.5 if lit else 1.2, true)
	var ink := RCUi.INK if cap.used() or lit or cap.down > 0.5 else Color(0.55, 0.60, 0.64)
	var font := RCUi.font(700)
	var wide := font.get_string_size(cap.says, HORIZONTAL_ALIGNMENT_LEFT, -1, cap.font_size).x
	var fits := minf(1.0, (cap.box.size.x - 8.0) / wide) # some layouts have long names
	draw_string(font, Vector2(cap.middle.x - wide * fits / 2.0, cap.middle.y + cap.font_size * 0.36 - (3.0 if cap.used() else 0.0)), cap.says, HORIZONTAL_ALIGNMENT_LEFT, -1, int(cap.font_size * fits), Color(ink, come))
	# Little lights along the bottom: where it does something.
	var lights: Array[Color] = []
	if cap.bay:
		lights.append(BLUE.darkened(0.35))
	if cap.drive:
		lights.append(ORANGE.darkened(0.2))
	for i in lights.size():
		var long := minf(14.0, cap.box.size.x / 2.0 - 8.0)
		draw_rect(Rect2(cap.middle.x - (long + 2.0) * lights.size() / 2.0 + 1.0 + i * (long + 2.0), cap.box.end.y - 10.0, long, 4.0), Color(lights[i], come))
	draw_set_transform(Vector2.ZERO)
