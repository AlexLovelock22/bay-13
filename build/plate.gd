class_name RCPlate
extends PanelContainer
## The frame round a menu: brushed metal, bolted at the corners, with lamps running along the top.

const LAMPS := 14

var danger := false # red lamps, and tape that runs
var _time := 0.0

func _init() -> void:
	var room := StyleBoxEmpty.new()
	room.set_content_margin_all(30)
	add_theme_stylebox_override("panel", room)
	RCUi.loosen(self)

func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()

func _draw() -> void:
	var shape := RCUi.cut(Rect2(Vector2.ZERO, size), 26.0)
	RCUi.metal(self, shape, RCUi.FRAME.lightened(0.11), RCUi.FRAME.darkened(0.25), 18.0)
	if danger:
		shape.append(shape[0])
		draw_polyline(shape, RCUi.RED.darkened(0.2), 3.0, true)
	for at: Vector2 in [Vector2(size.x - 15, 15), Vector2(15, size.y - 15)]:
		RCUi.bolt(self, at)
	var color := RCUi.RED if danger else RCUi.CYAN
	for i in LAMPS:
		var lit := pow(maxf(0.0, sin(_time * (6.0 if danger else 2.6) - i * 0.42)), 6.0)
		draw_rect(Rect2(size.x - 38 - (LAMPS - i) * 20, 13, 14, 4), Color(color, 0.14 + 0.86 * lit))
	RCUi.hazard(self, Rect2(34, size.y - 18, 150, 7), _time * 26.0 if danger else 0.0)

## Opens like a bay door, from the middle.
func arrive() -> void:
	RCSound.menu("open")
	offset_transform_position = Vector2.ZERO
	offset_transform_scale = Vector2(0.97, 0.03)
	modulate.a = 1.0
	var coming := RCUi.move(self)
	coming.tween_property(self, "offset_transform_scale:y", 1.0, 0.28)
	coming.tween_property(self, "offset_transform_scale:x", 1.0, 0.2).set_delay(0.14)

func leave(then: Callable) -> void:
	RCSound.menu("close")
	var going := RCUi.move(self, Tween.TRANS_CUBIC, Tween.EASE_IN)
	going.tween_property(self, "offset_transform_scale:y", 0.02, 0.13)
	going.tween_property(self, "modulate:a", 0.0, 0.05).set_delay(0.09)
	going.chain().tween_callback(then)
