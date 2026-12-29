class_name RCPadBoard
extends Control
## A picture of the controller for the controls page, in place of the keyboard (build/keyboard.gd), with what each button does beside it:
## in the bay, and under that while driving. Its buttons light up as the real ones are pressed.

signal pointed(code: int) # 0 for none. RCKeys.PAD is added to them, as A is button 0
signal picked(code: int)

const WIDE := 1480.0
const TALL := 354.0
const ROW := 39.0
const FROM_MIDDLE := 262.0 # where the words' buttons are
const LONG := 440.0 # and how long the words can be
const LEFT := [RCGamepad.LT, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_BACK, RCPadIcons.LEFT, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]
const RIGHT := [RCGamepad.RT, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_START, JOY_BUTTON_Y, JOY_BUTTON_B, JOY_BUTTON_A, JOY_BUTTON_X, RCPadIcons.RIGHT, JOY_BUTTON_RIGHT_STICK]
## A photo of an Xbox one, made by tools/make_controller.py, which says where each button is in it and how big. Others have the drawn one,
## as their buttons say something else.
const PHOTO := preload("res://build/controller.png")
const PHOTO_BOX := Rect2(-194.0, 48.0, 389.0, 300.0) # from the middle of the top
const SPOTS := {
	JOY_BUTTON_LEFT_SHOULDER: [Vector2(360, 32), 42.0],
	JOY_BUTTON_RIGHT_SHOULDER: [Vector2(920, 43), 42.0],
	JOY_BUTTON_BACK: [Vector2(606, 245), 31.0],
	JOY_BUTTON_START: [Vector2(777, 247), 31.0],
	JOY_BUTTON_Y: [Vector2(979, 167), 43.0],
	JOY_BUTTON_B: [Vector2(1062, 261), 43.0],
	JOY_BUTTON_A: [Vector2(1000, 339), 43.0],
	JOY_BUTTON_X: [Vector2(912, 251), 43.0],
	RCPadIcons.LEFT: [Vector2(423, 217), 71.0],
	JOY_BUTTON_LEFT_STICK: [Vector2(393, 236), 101.0],
	RCPadIcons.RIGHT: [Vector2(907, 417), 71.0],
	JOY_BUTTON_RIGHT_STICK: [Vector2(879, 437), 101.0],
	JOY_BUTTON_DPAD_UP: [Vector2(551, 387), 29.0],
	JOY_BUTTON_DPAD_RIGHT: [Vector2(626, 451), 29.0],
	JOY_BUTTON_DPAD_DOWN: [Vector2(567, 524), 29.0],
	JOY_BUTTON_DPAD_LEFT: [Vector2(495, 456), 29.0],
}
## The ones that can't be changed: in the bay, and driving.
const FIXED := { RCPadIcons.LEFT: ["Fly round", "Drive"], RCPadIcons.RIGHT: ["Look", "Aim"], JOY_BUTTON_START: ["Settings", "Settings"] }

var marked: Array = []: # codes to light up
	set(to):
		marked = to
		queue_redraw()
var chosen := 0:
	set(to):
		chosen = to
		queue_redraw()
var _says := {} # button -> what it does in the bay, what it does driving, and whether it does two things at once
var _down := {} # button -> how far down it is, 0 to 1
var _glow := {}
var _over := 0
var _body := PackedVector2Array()
var _make := "" # whose controller it was drawn as

func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(WIDE, TALL)
	mouse_exited.connect(_point_at.bind(0))
	for button: int in LEFT + RIGHT:
		_down[button] = 0.0
		_glow[button] = 0.0
	# The body with a grip at each side, as one shape.
	_body = _round(Vector2(0, 150), Vector2(218, 92), 0.0)
	for side: float in [-1.0, 1.0]:
		_body = Geometry2D.merge_polygons(_body, _round(Vector2(side * 168, 222), Vector2(58, 122), side * -0.36))[0]

static func _round(middle: Vector2, half: Vector2, lean: float) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for i in 40: # between an ellipse and a box
		var way := Vector2.from_angle(i * TAU / 40.0)
		shape.append(middle + (Vector2(signf(way.x) * pow(absf(way.x), 0.7), signf(way.y) * pow(absf(way.y), 0.7)) * half).rotated(lean))
	return shape

## Looks again at what each does.
func refresh() -> void:
	for button: int in _down:
		var bay := PackedStringArray()
		var drive := PackedStringArray()
		var clash := false
		if FIXED.has(button):
			bay.append(FIXED[button][0])
			drive.append(FIXED[button][1])
		for use: Array in RCKeys.uses(RCKeys.PAD | button) if button != RCPadIcons.LEFT else []:
			var says := RCKeys.title(use[0]) + (" (hold)" if RCKeys.PADS_HELD.has(use[0]) else "")
			if RCKeys.where(use[0]) != RCKeys.DRIVING:
				bay.append(says)
			if RCKeys.where(use[0]) != RCKeys.BUILDING:
				drive.append(says)
			clash = clash or not RCKeys.clashes(use[0], use[1]).is_empty()
		_says[button] = [", ".join(bay), ", ".join(drive), clash]
	queue_redraw()

func flash(code: int) -> void:
	if _glow.has(code & ~RCKeys.PAD):
		_glow[code & ~RCKeys.PAD] = 1.0

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var moving := chosen != 0 or _make != RCGamepad.make
	for button: int in _down:
		var down := float(RCKeys.is_button_down(button))
		moving = moving or _down[button] != down or _glow[button] > 0.0
		_down[button] = move_toward(_down[button], down, delta * (22.0 if down else 7.0))
		_glow[button] = move_toward(_glow[button], 0.0, delta * 1.4)
	if moving:
		queue_redraw()

# --- Pointing at them ---

func _row_of(side: float, i: int) -> Vector2:
	return Vector2(size.x / 2.0 + side * FROM_MIDDLE, 21.0 + i * ROW)

func _at(point: Vector2) -> int:
	var out := absf(point.x - size.x / 2.0) - FROM_MIDDLE
	var i := floori((point.y - 21.0) / ROW + 0.5)
	if out < -26.0 and RCGamepad.make == "xbox":
		return _on_photo(point - Vector2(size.x / 2.0, 0))
	if out < -26.0 or out > LONG + 30.0 or i < 0 or i >= LEFT.size():
		return 0
	return RCKeys.PAD | (LEFT if point.x < size.x / 2.0 else RIGHT)[i]

func _spot(button: int) -> Vector2:
	return PHOTO_BOX.position + SPOTS[button][0] * _shrink()

static func _shrink() -> float:
	return PHOTO_BOX.size.y / PHOTO.get_height()

# The smallest one there: the stick itself is in the middle of the ring that's its click.
func _on_photo(point: Vector2) -> int:
	var found := 0
	var least := INF
	for button: int in SPOTS:
		if SPOTS[button][1] < least and point.distance_to(_spot(button)) < SPOTS[button][1] * _shrink():
			found = RCKeys.PAD | button
			least = SPOTS[button][1]
	return found

func _point_at(code: int) -> void:
	if code != _over:
		_over = code
		queue_redraw()
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if code else CURSOR_ARROW
		pointed.emit(code)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point_at(_at(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _at(event.position):
		picked.emit(_at(event.position))
		accept_event()

# --- Drawing ---

func _lit(button: int) -> float:
	var code := RCKeys.PAD | button
	var on := 0.0
	if code == chosen:
		on = 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.008)
	elif code in marked or code == _over:
		on = 0.8
	return maxf(on, maxf(_down[button], _glow[button]))

func _draw() -> void:
	_make = RCGamepad.make
	draw_set_transform(Vector2(size.x / 2.0, 0))
	if _make == "xbox":
		_draw_photo()
	else:
		_draw_body()
	draw_set_transform(Vector2.ZERO)
	for i in LEFT.size():
		_words(LEFT[i], -1.0, i)
		_words(RIGHT[i], 1.0, i)

func _draw_photo() -> void:
	draw_texture_rect(PHOTO, PHOTO_BOX, false)
	for button: int in SPOTS:
		var lit := _lit(button)
		if lit > 0.0:
			var wide: float = SPOTS[button][1] * _shrink()
			if not button in [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK]: # clicking it is the ring round it
				draw_circle(_spot(button), wide, Color(RCUi.CYAN, 0.45 * lit), true, -1.0, true)
			draw_arc(_spot(button), wide + 1.0, 0.0, TAU, 40, Color(RCUi.CYAN, lit), 2.5, true)
	# You can't see the triggers from here.
	for side: float in [-1.0, 1.0]:
		_button(RCGamepad.LT if side < 0.0 else RCGamepad.RT, Vector2(side * 118.0, 22), 32.0)

func _draw_body() -> void:
	draw_colored_polygon(_body, RCUi.RECESS)
	var edge := _body.duplicate()
	edge.append(edge[0])
	draw_polyline(edge, RCUi.EDGE, 2.0, true)
	RCUi.hazard(self, Rect2(-30, 84, 60, 7))
	for side: float in [-1.0, 1.0]:
		var left := side < 0.0
		_button(RCGamepad.LT if left else RCGamepad.RT, Vector2(side * 140, 22), 34.0)
		_button(JOY_BUTTON_LEFT_SHOULDER if left else JOY_BUTTON_RIGHT_SHOULDER, Vector2(side * 140, 54), 28.0)
		_button(JOY_BUTTON_BACK if left else JOY_BUTTON_START, Vector2(side * 34, 132), 26.0)
	_stick(RCPadIcons.LEFT, JOY_BUTTON_LEFT_STICK, Vector2(-138, 134))
	_stick(RCPadIcons.RIGHT, JOY_BUTTON_RIGHT_STICK, Vector2(66, 200))
	_button(RCPadIcons.DPAD, Vector2(-66, 200), 62.0)
	for button: int in RCPadIcons.WAYS:
		if _lit(button) > 0.0:
			draw_circle(Vector2(-66, 200) + RCPadIcons.WAYS[button] * 21.0, 8.0, Color(RCUi.CYAN, _lit(button)), true, -1.0, true)
	for one: Array in [[JOY_BUTTON_Y, Vector2.UP], [JOY_BUTTON_B, Vector2.RIGHT], [JOY_BUTTON_A, Vector2.DOWN], [JOY_BUTTON_X, Vector2.LEFT]]:
		_button(one[0], Vector2(138, 134) + one[1] * 29.0, 30.0)

func _button(button: int, middle: Vector2, tall: float) -> void:
	RCPadIcons.draw(self, button, middle - Vector2(RCPadIcons.wide(button, tall) / 2.0, 0), tall, RCUi.ARMOUR, _lit(button) if _down.has(button) else 0.0)

# Clicking it is the ring round it.
func _stick(button: int, click: int, middle: Vector2) -> void:
	draw_arc(middle, 35.0, 0.0, TAU, 40, RCUi.EDGE.lerp(RCUi.CYAN, _lit(click)), 3.0, true)
	_button(button, middle, 58.0)

func _words(button: int, side: float, i: int) -> void:
	var at := _row_of(side, i)
	var lit := _lit(button)
	var says: Array = _says.get(button, ["", "", false])
	if lit > 0.0:
		draw_rect(Rect2(at.x - 22.0 if side > 0.0 else at.x + 22.0 - LONG - 48.0, at.y - ROW / 2.0 + 1.0, LONG + 48.0, ROW - 2.0), Color(RCUi.CYAN, 0.13 * lit))
	var tall := 25.0
	RCPadIcons.draw(self, button, at - Vector2(RCPadIcons.wide(button, tall) / 2.0, 0), tall, RCUi.ARMOUR, lit)
	var lines := []
	for one: Array in [[says[0], RCKeyboard.BLUE], [says[1], RCKeyboard.ORANGE]]:
		if one[0]:
			lines.append(one)
	if not lines:
		lines.append(["nothing yet", Color(RCInventory.QUIET, 0.5)])
	for j in lines.size():
		var y := at.y + 5.0 + (j - (lines.size() - 1) / 2.0) * 17.0
		var from := at.x + 26.0 if side > 0.0 else at.x - 26.0 - LONG
		draw_string(RCUi.font(600), Vector2(from, y), lines[j][0], HORIZONTAL_ALIGNMENT_LEFT if side > 0.0 else HORIZONTAL_ALIGNMENT_RIGHT, LONG, 14, RCUi.RED if says[2] else lines[j][1])
