class_name RCBuildCrosshair
extends Control
## The crosshair while building: a dot in a small open cross. It jumps when a part goes on or comes off, and turns into a red X
## when the part won't go there.

const BAD := Color(1.0, 0.35, 0.28)
var blocked := false
var _turn := 0.0  # 0 a cross, 1 an X
var _speed := 0.0
var _out := 0.0   # how far it's jumped

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func kick() -> void:
	_out = 1.0

func _process(delta: float) -> void:
	var to := float(blocked)
	if _out == 0.0 and _speed == 0.0 and _turn == to:
		return
	delta = minf(delta, 0.03)
	_out = move_toward(_out, 0.0, delta * 5.0)
	_speed += ((to - _turn) * 700.0 - _speed * 32.0) * delta
	_turn += _speed * delta
	if absf(to - _turn) < 0.002 and absf(_speed) < 0.05:
		_turn = to
		_speed = 0.0
	queue_redraw()

func _draw() -> void:
	var c := (size / 2.0).round()
	var color := Color.WHITE.lerp(BAD, clampf(_turn, 0.0, 1.0))
	if _out > 0.0:
		color = color.lerp(RCUi.CYAN, _out)
	var gap := 7.0 * _out * _out
	for layer: Array in [[4.0, Color(0, 0, 0, 0.45), 1.0], [2.0, color, 0.0]]: # a dark edge, so it shows on white blocks
		for i in 4:
			var dir := Vector2.UP.rotated((i * 0.5 + _turn * 0.25) * PI)
			draw_line(c + dir * (6.0 + gap - layer[2]), c + dir * (14.0 + gap + layer[2]), layer[1], layer[0], true)
		draw_circle(c, layer[0] * 0.5 + 0.6, layer[1], true, -1.0, true)
