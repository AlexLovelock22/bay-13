class_name RCPlayButton
extends Control
## The big amber one, from the same mould as BATTLE along the top of home. Tape runs across it while it's looking for a match.

signal pressed

const LEAN := 26.0

var says := "PLAY":
	set(to):
		says = to
		queue_redraw()
var under := ""
var ready_ := true: ## Whether there's anything to play. It can still be clicked, to be told why not.
	set(to):
		ready_ = to
		queue_redraw()
var busy := false
var _warm := 0.0
var _down := false
var _time := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(430, 118)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	RCUi.loosen(self)
	mouse_entered.connect(RCSound.menu.bind("point"))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var was := _down
		_down = event.pressed
		if _down:
			RCSound.menu("press")
		elif was and Rect2(Vector2.ZERO, size).has_point(event.position):
			pressed.emit()
		accept_event()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_warm = move_toward(_warm, float(Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())), delta / 0.12)
	offset_transform_scale = Vector2.ONE * (1.0 + 0.025 * _warm - 0.04 * float(_down))
	queue_redraw()

func _slanted(grow: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(LEAN - grow, -grow), Vector2(size.x + grow, -grow), Vector2(size.x - LEAN + grow, size.y + grow), Vector2(-grow, size.y + grow)])

func _draw() -> void:
	var live := ready_ and not busy
	draw_polygon(PackedVector2Array([Vector2(0, size.y), Vector2(size.x - LEAN, size.y), Vector2(size.x - LEAN - 12, size.y + 20), Vector2(12, size.y + 20)]), RCTopBar._down_to(Color(0, 0, 0, 0.5)))
	RCUi.metal(self, _slanted(0.0), RCUi.FRAME.lightened(0.24), RCUi.FRAME.darkened(0.05), 0.0)
	var frame := _slanted(0.0)
	frame.append(frame[0])
	draw_polyline(frame, RCUi.EDGE.lightened(0.12), 2.0, true)
	var inset := _slanted(-9.0)
	var top := Color(1.0, 0.78, 0.26).lerp(Color(1.0, 0.86, 0.45), _warm) if live else Color(0.20, 0.23, 0.26).lightened(0.06 * _warm)
	var bottom := Color(0.86, 0.52, 0.06).lerp(Color(1.0, 0.64, 0.12), _warm) if live else Color(0.12, 0.14, 0.16)
	draw_polygon(inset, RCTopBar._shade(top, bottom))
	draw_polyline(inset + PackedVector2Array([inset[0]]), Color(0.45, 0.25, 0.02) if live else RCUi.RECESS, 1.5, true)
	draw_line(inset[0] + Vector2(4, 1.5), inset[1] + Vector2(-4, 1.5), Color(1, 0.96, 0.8, 0.75) if live else Color(1, 1, 1, 0.14), 1.5, true)
	if busy:
		RCUi.hazard(self, Rect2(24, size.y - 25, size.x - LEAN * 2.0, 10), _time * 46.0)
	if live:
		for side: float in [-1.0, 1.0]: # arrows either side, that run in when it's pointed at
			for i in 3:
				var run := fmod(i + _time * 3.2 * float(_warm > 0.0), 3.0)
				var tip := Vector2(size.x / 2.0 + side * (176.0 - run * 14.0), size.y / 2.0)
				var strong := (0.13 + 0.40 * _warm) * sin(PI * (run + 0.5) / 3.5)
				draw_polyline(PackedVector2Array([tip + Vector2(side * 11, -14), tip, tip + Vector2(side * 11, 14)]), Color(RCUi.INK, strong), 5.0, true)
		var glint := fmod(_time, 5.0) / 0.8
		if glint < 1.0:
			var x := lerpf(-60.0, size.x + 100.0, glint)
			for part in Geometry2D.intersect_polygons(PackedVector2Array([Vector2(x + 18, 0), Vector2(x + 58, 0), Vector2(x - 2, size.y), Vector2(x - 42, size.y)]), inset):
				if RCUi.area(part) > 1.0:
					draw_colored_polygon(part, Color(1, 1, 1, 0.30))
	var ink := RCUi.INK if live else Color(0.86, 0.90, 0.92) if busy else Color(0.58, 0.63, 0.67)
	var big := 46 if live else 28
	var low := size.y / 2.0 + big * 0.36 - (10.0 if under else 0.0)
	draw_string(RCUi.font(700), Vector2(20, low), says, HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, big, ink)
	if under and RCGamepad.used: # A does the same as Enter
		RCPadIcons.draw(self, JOY_BUTTON_A, Vector2(size.x / 2.0 - 12.0, low + 21.0), 24.0, ink)
	elif under:
		draw_string(RCUi.font(600), Vector2(20, low + 24), under, HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, 14, Color(ink, 0.8))
