class_name RCBuildCrosshair
extends Control
## The crosshair while building: a dot in a small open cross, red when the part won't go there.

const BAD := Color(1.0, 0.35, 0.28)
var blocked := false:
	set(to):
		if to != blocked:
			blocked = to
			queue_redraw()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var c := (size / 2.0).round()
	var color := BAD if blocked else Color.WHITE
	for layer: Array in [[4.0, Color(0, 0, 0, 0.45), 1.0], [2.0, color, 0.0]]: # a dark edge, so it shows on white blocks
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + dir * (6.0 - layer[2]), c + dir * (14.0 + layer[2]), layer[1], layer[0], true)
		draw_circle(c, layer[0] * 0.5 + 0.6, layer[1], true, -1.0, true)
