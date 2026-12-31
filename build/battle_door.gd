class_name RCBattleDoor
extends Button
## A bay door with light coming through its middle, that slides open on a fight when it's pointed at.

const BIG := Vector2(600, 168)
const LEAN := 36.0 # how much further its right side is at the foot
const SPLIT := [Vector2(0.458, 0.0), Vector2(0.507, 0.56), Vector2(0.444, 1.0)] # where the door parts, as a share of its size
const DOOR := preload("res://build/battle_door.png")
const VIEW := preload("res://build/battle_view.png")
const LAMP := Color("ffc872")

var waiting := false ## In the queue for a match.
var dead := false ## There's nothing behind it to open on.
var _open := 0.0
var _time := 0.0
var _shape := PackedVector2Array([Vector2.ZERO, Vector2(BIG.x - LEAN, 0), BIG, Vector2(0, BIG.y)])

func _init() -> void:
	size = BIG
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(func() -> void: RCSound.menu("point"))
	button_down.connect(func() -> void: RCSound.menu("press"))

func _has_point(at: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(at, _shape)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_open = 0.0
		return
	_time += delta
	_open = lerpf(_open, 1.0 if is_hovered() and not dead else 0.10 if waiting else 0.0, 1.0 - exp(-6.0 * delta))
	queue_redraw() # the light's never still

# A picture stretched over this much, in as much of the shape as there is of it.
func _lay(what: Texture2D, over: Rect2, shape: PackedVector2Array, lit: float) -> void:
	for piece in Geometry2D.intersect_polygons(shape, _shape):
		if RCUi.area(piece) < 1.0:
			continue
		var from := PackedVector2Array()
		for at in piece:
			from.append((at - over.position) / over.size)
		draw_polygon(piece, PackedColorArray([Color(lit, lit, lit)]), from, what)

func _draw() -> void:
	draw_polygon(PackedVector2Array([_shape[0] - Vector2(0, 26), _shape[1] - Vector2(0, 26), _shape[1], _shape[0]]), PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.4), Color(0, 0, 0, 0.4)]))
	var wide := BIG.x * (1.16 - 0.10 * _open)
	var tall := wide * VIEW.get_height() / VIEW.get_width()
	_lay(VIEW, Rect2((BIG.x - wide) / 2.0, (BIG.y - tall) * 0.66, wide, tall), _shape, 0.95)
	if _open > 0.02:
		_draw_shots()
	# The two halves, which jam a little on the way.
	var gap := 4.0 + 1.5 * sin(_time * 1.7) + _open * BIG.x * 0.41
	var jam := sin(_time * 55.0) * 3.0 * _open * (1.0 - _open)
	for side: float in [-1.0, 1.0]:
		var off := Vector2(side * gap, -side * jam)
		var half := PackedVector2Array()
		for at: Vector2 in SPLIT:
			half.append(at * BIG + off + Vector2(0, -6.0 if at.y == 0.0 else 6.0 if at.y == 1.0 else 0.0))
		half.append(Vector2(side * BIG.x * 2.0, BIG.y + 6.0))
		half.append(Vector2(side * BIG.x * 2.0, -6.0))
		_lay(DOOR, Rect2(off, BIG), half, 0.42 if dead else 0.74 + 0.08 * _open)
		for i in 2: # an edge to it, once it's open
			if _open > 0.02:
				draw_line((half[i] - Vector2(side, 0)).clamp(Vector2.ZERO, BIG), (half[i + 1] - Vector2(side, 0)).clamp(Vector2.ZERO, BIG), Color(0, 0, 0, 0.7 * _open), 3.0, true)
	if not dead:
		_draw_leak()
	draw_rect(Rect2(0, 0, _shape[1].x, 4), RCSideRail.QUIET if dead else LAMP)
	for side: Array in [[_shape[1], _shape[2]], [_shape[0], _shape[3]]]: # whichever leans
		draw_line(side[0] + Vector2(0, 4), side[1], Color(0.05, 0.06, 0.07), 3.0, true)
	_draw_name()

# The light behind it, down the join.
func _draw_leak() -> void:
	var lit := (1.0 - _open) * (0.44 + 0.12 * sin(_time * 1.7) + (0.12 * sin(_time * 5.0) if waiting else 0.0))
	if lit <= 0.01:
		return
	var warm := Color(1.0, 0.76, 0.38, lit)
	for i in 2:
		var a: Vector2 = SPLIT[i] * BIG
		var b: Vector2 = SPLIT[i + 1] * BIG
		for look: Array in [[96.0, 0.75], [16.0, 0.9]]: # wide and soft, and then the slit itself
			for side: float in [-1.0, 1.0]:
				var out := Vector2(side * look[0], 0)
				var on := Color(warm, lit * look[1])
				draw_polygon(PackedVector2Array([a, a + out, b + out, b]), PackedColorArray([on, Color(on, 0), Color(on, 0), on]))

# Shots going across, both ways.
func _draw_shots() -> void:
	for i in 5:
		var ours := i % 2 == 0
		var along := fmod(_time * (0.9 + 0.17 * i) + i * 0.37, 1.0)
		var way := Vector2(1.0, -0.16 + 0.03 * i) if ours else Vector2(-1.0, 0.07 * i - 0.12)
		var from := Vector2(-160.0 if ours else BIG.x + 160.0, 62.0 + 21.0 * i) + way * along * (BIG.x + 320.0)
		var color := Color(0.62, 0.86, 1.0) if ours else Color(1.0, 0.42, 0.32)
		for line in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([from, from + way * 130.0]), _shape):
			draw_polyline(line, Color(color, 0.30 * _open), 9.0, true)
			draw_polyline(line, Color(color.lightened(0.55), 0.95 * _open), 2.5, true)

func _draw_name() -> void:
	_write("In the queue" if waiting else "Battle", 56 if waiting else 86, RCKeys.badge("multiplayer") if not RCGamepad.used else "")

func _write(says: String, big: int, key: String) -> void:
	var bold := RCUi.font(750)
	var long := bold.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var at := Vector2((BIG.x - 24.0 - long - 84.0) / 2.0, BIG.y / 2.0 + big * 0.34 + (2.0 if button_pressed else 0.0))
	for soft: Array in [[12, 0.16], [6, 0.24]]:
		draw_string_outline(bold, at + Vector2(0, 3), says, HORIZONTAL_ALIGNMENT_LEFT, -1, big, soft[0], Color(0, 0, 0, soft[1]))
	draw_string(bold, at, says, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color.WHITE)
	for i in 0 if dead else 3: # these run on when it's pointed at
		var lit := 0.55 + 0.45 * sin(_time * 6.0 - i * 1.1) if _open > 0.3 or waiting else 0.85
		var tip := Vector2(at.x + long + 38.0 + i * 20.0 + 6.0 * _open, BIG.y / 2.0 + 4.0)
		draw_polyline(PackedVector2Array([tip + Vector2(-10, -11), tip, tip + Vector2(-10, 11)]), Color(LAMP, lit), 4.0, true)
	RCUi.key_cap(self, key, Vector2(at.x + long + 94.0 + 6.0 * _open, BIG.y / 2.0 + 4.0), Color(1, 1, 1, 0.85))
