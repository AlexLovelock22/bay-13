class_name RCGauge
extends Control
## A row of lamps that fills up. What's about to be added blinks in amber.

var segments := 24
var most := 100.0
var value := 0.0
var extra := 0.0
var color := RCUi.CYAN
var _shown := 0.0
var _drawn := Vector3(-1, 0, 0)
var _time := 0.0

func _init(count := 24, tall := 14.0) -> void:
	segments = count
	custom_minimum_size = Vector2(count * 9.0, tall)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE

func empty() -> void:
	_shown = 0.0

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_shown = lerpf(_shown, value, 1.0 - exp(-11.0 * delta))
	if absf(_shown - value) < most * 0.001:
		_shown = value
	var now := Vector3(_shown, extra * (1.0 + float(fmod(_time, 0.6) < 0.36)), color.to_rgba32())
	if now != _drawn:
		_drawn = now
		queue_redraw()

func _draw() -> void:
	var step := size.x / segments
	var lean := size.y * 0.35
	var full := clampf(_shown / most, 0.0, 1.0) * segments
	var after := clampf((_shown + extra) / most, 0.0, 1.0) * segments
	var over := value + extra > most
	var blink := fmod(_time, 0.6) < 0.36
	for i in segments:
		var lit := clampf(full - i, 0.0, 1.0)
		var paint := Color(0.14, 0.165, 0.19).lerp(color, lit)
		if i < after and lit < 1.0 and blink and extra > 0.0:
			paint = paint.lerp(RCUi.RED if over else RCUi.AMBER, minf(after - i, 1.0) if after - i > 0.15 else 0.6)
		var x := i * step
		var wide := step - 3.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + lean, 0), Vector2(x + lean + wide, 0), Vector2(x + wide, size.y), Vector2(x, size.y)]), paint)
