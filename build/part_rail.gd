class_name RCPartRail
extends Control
## What sort of part to look at, down the side of the parts (build/part_shelf.gd). It's the bar along the top (build/top_bar.gd) stood on its end:
## one housing with the tabs cut in, and a light in its edge that shines on what's chosen.

signal picked(section: String)

const WIDE := 176.0
const TALL := 74.0 # each tab
const CUT := 26.0 # its corners
const RISE := 12.0 # how much the grooves between tabs lean

var here := ""
var _names: Array = []
var _over := ""
var _down := ""
var _warm := {}
var _light := Vector2.ZERO # where the light starts and ends

func _init(names: Array) -> void:
	_names = names
	for one: String in names:
		_warm[one] = 0.0
	custom_minimum_size = Vector2(WIDE + 14.0, TALL * names.size() + CUT * 2.0)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_exited.connect(func() -> void: _over = "")

func _place(one: String) -> Vector2:
	var from := CUT + TALL * _names.find(one)
	return Vector2(from, from + TALL)

func _tab_at(at: Vector2) -> String:
	if at.x < 0.0 or at.x > WIDE:
		return ""
	for one: String in _names:
		var place := _place(one)
		if at.y >= place.x and at.y < place.y:
			return one
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _tab_at(event.position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if over and over != here else CURSOR_ARROW
			if over and over != here:
				RCSound.menu("point")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var on := _tab_at(event.position)
		if event.pressed:
			_down = on
			if on and on != here:
				RCSound.menu("press")
		else:
			if on and on == _down and on != here:
				picked.emit(on)
			_down = ""
		accept_event()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_over = ""
		return
	var moving := false
	for one: String in _names:
		var to := float(one == _over)
		if _warm[one] != to:
			_warm[one] = move_toward(_warm[one], to, delta / (0.10 if to else 0.22))
			moving = true
	var light := _place(here)
	if _light == Vector2.ZERO:
		_light = light
		moving = true
	if not _light.is_equal_approx(light): # the end that's ahead goes quicker
		var ahead := 1.0 - exp(-24.0 * delta)
		var behind := 1.0 - exp(-13.0 * delta)
		_light = Vector2(lerpf(_light.x, light.x, ahead if light.x < _light.x else behind), lerpf(_light.y, light.y, ahead if light.y > _light.y else behind))
		moving = true
	if moving:
		queue_redraw()

func _draw() -> void:
	var tall := TALL * _names.size() + CUT * 2.0
	RCUi.metal(self, PackedVector2Array([Vector2(0, 0), Vector2(WIDE - CUT, 0), Vector2(WIDE, CUT), Vector2(WIDE, tall - CUT), Vector2(WIDE - CUT, tall), Vector2(0, tall)]))
	RCUi.hazard(self, Rect2(12, 9, 74, 5), 0.0, RCUi.HAZARD.darkened(0.15))
	RCUi.bolt(self, Vector2(18, tall - 13), 3.5)
	for i in _names.size():
		var one: String = _names[i]
		var place := _place(one)
		var chosen := one == here
		var lit := maxf(_warm[one] * 0.6, float(chosen))
		if lit > 0.0:
			var none := Color(RCUi.CYAN, 0.0)
			var some := Color(RCUi.CYAN, 0.24 * lit)
			draw_polygon(PackedVector2Array([Vector2(3, place.x + 3 + (RISE if i else 0.0)), Vector2(WIDE - 2, place.x + 3), Vector2(WIDE - 2, place.y - 2), Vector2(3, place.y - 2 + RISE)]), PackedColorArray([none, some, some, none]))
		if i:
			for groove: Array in [[0.0, RCUi.RECESS, 3.0], [2.0, Color(1, 1, 1, 0.11), 1.0]]:
				draw_line(Vector2(8, place.x + RISE + groove[0]), Vector2(WIDE - 8, place.x + groove[0]), groove[1], groove[2], true)
		var ink := Color(0.60, 0.65, 0.69).lerp(Color.WHITE, lit)
		var middle := (place.x + place.y) / 2.0 + 3.0 + float(_down == one and not chosen)
		_icon(one, Vector2(28, middle), ink.lerp(RCUi.CYAN, lit))
		draw_string(RCUi.spaced(700), Vector2(48, middle + 5.5), one, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
	if _light == Vector2.ZERO: # it hasn't been put anywhere yet
		return
	# The light, shining on the parts.
	var from := _light.x + 7.0
	var to := _light.y - 7.0
	var glow := Color(RCUi.CYAN, 0.26)
	draw_polygon(PackedVector2Array([Vector2(WIDE, from), Vector2(WIDE + 20, from - 14), Vector2(WIDE + 20, to + 14), Vector2(WIDE, to)]), PackedColorArray([glow, Color(glow, 0), Color(glow, 0), glow]))
	draw_line(Vector2(WIDE, from), Vector2(WIDE, to), Color(RCUi.CYAN, 0.35), 7.0, true)
	draw_line(Vector2(WIDE, from), Vector2(WIDE, to), RCUi.CYAN.lightened(0.45), 2.5, true)

## In the same thin line as the bar's.
func _icon(one: String, at: Vector2, color: Color) -> void:
	match one:
		"STRUCTURE": # blocks, stacked
			for block: Vector2 in [Vector2(-9, 1), Vector2(1, 1), Vector2(-4, -8)]:
				draw_rect(Rect2(at + block, Vector2(8, 7)), color, false, 1.6, true)
		"MOVEMENT": # a wheel
			draw_arc(at, 8.5, 0, TAU, 28, color, 2.2, true)
			draw_circle(at, 2.4, color, true, -1.0, true)
			for i in 5:
				var way := Vector2.UP.rotated(i * TAU / 5.0)
				draw_line(at + way * 3.0, at + way * 7.5, color, 1.3, true)
		"WEAPONS": # sights
			draw_arc(at, 6.5, 0, TAU, 24, color, 1.6, true)
			for i in 4:
				var way := Vector2.UP.rotated(i * TAU / 4.0)
				draw_line(at + way * 3.5, at + way * 10.0, color, 1.6, true)
