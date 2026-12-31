class_name RCSectionBays
extends Control
## What sort of part to look at, along the top of the inventory: a small bay for each, with a couple of its parts in. The one you're in is open and lit, and
## the others wait with their shutters half down, as the lockers under them do.

signal picked(section: String)

const TALL := 104.0
const CUT := 23.0 # as they lean
const OPEN := 440.0 # how wide the one you're in is, and the others at most
const SHUT := 262.0
const LAP := 18.0
const LAMP := Color("ffc872")
const BEHIND := preload("res://build/bay_empty.png")
const Part = RCGrid.Part
const SHOWS := { "STRUCTURE": [Part.CUBE, Part.PLATE], "MOVEMENT": [Part.WHEEL, Part.HOVER], "WEAPONS": [Part.LASER, Part.PLASMA] }

var here := ""
var names: Array = []
var icons: Callable ## Gives a part's picture.
var _open := {} # name -> how far open it is
var _warm := {} # and how much it's pointed at
var _over := ""
var _down := ""
var _drawn := []
var _fresh := true

func _init(names_: Array) -> void:
	names = names_
	custom_minimum_size.y = TALL
	for one: String in names:
		_open[one] = 0.0
		_warm[one] = 0.0
	mouse_exited.connect(func() -> void: _over = "")

func _wide(one: String) -> float:
	var all := minf(size.x, OPEN + (SHUT - LAP) * (names.size() - 1))
	var shut := (all - OPEN) / (names.size() - 1) + LAP
	return lerpf(shut, OPEN, _open[one])

## The room it has, from corner to corner.
func place(one: String) -> Rect2:
	var x := 0.0
	for other: String in names:
		if other == one:
			break
		x += _wide(other) - LAP
	return Rect2(x, 0, _wide(one), TALL)

func _tab_at(at: Vector2) -> String:
	for one: String in names:
		var room := place(one)
		var lean := CUT * at.y / TALL
		if at.y >= 0.0 and at.y <= TALL and at.x >= room.position.x + (lean if one != names[0] else 0.0) and at.x <= room.end.x - CUT + lean:
			return one
	return ""

func _has_point(at: Vector2) -> bool:
	return _tab_at(at) != ""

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
		_fresh = true
		return
	for one: String in names:
		var to := float(one == here)
		_open[one] = to if _fresh or absf(_open[one] - to) < 0.002 else lerpf(_open[one], to, 1.0 - exp(-13.0 * delta))
		_warm[one] = move_toward(_warm[one], float(one == _over and one != here), delta / 0.14)
	_fresh = false
	var ready_ := 0 # the pictures that have been taken
	if icons:
		for one: String in names:
			for part: int in SHOWS[one]:
				ready_ += int(icons.call(part).get_width() > 0)
	var looks := [size, _down, ready_] + _open.values() + _warm.values()
	if looks != _drawn:
		_drawn = looks
		queue_redraw()

func _draw() -> void:
	for one: String in names:
		_draw_bay(one)

func _draw_bay(one: String) -> void:
	var room := place(one)
	var open: float = _open[one]
	var warm: float = _warm[one]
	var upright: bool = one == names[0]
	var band := func(top: float, bottom: float) -> PackedVector2Array:
		var a := CUT * top / TALL
		var b := CUT * bottom / TALL
		var x := room.position.x
		return PackedVector2Array([Vector2(x + (0.0 if upright else a), top), Vector2(room.end.x - CUT + a, top), Vector2(room.end.x - CUT + b, bottom), Vector2(x + (0.0 if upright else b), bottom)])
	# The bay behind it, dark on the side its name's on.
	var all: PackedVector2Array = band.call(0.0, TALL)
	var wide := room.size.x * 1.18
	var tall := wide * BEHIND.get_height() / BEHIND.get_width()
	var over := Rect2(room.position.x + (room.size.x - wide) / 2.0, (TALL - tall) * 0.72, wide, tall)
	var from := PackedVector2Array()
	for at in all:
		from.append((at - over.position) / over.size)
	var lit := lerpf(0.30, 0.66, maxf(open, warm * 0.4))
	draw_polygon(all, PackedColorArray([Color(lit, lit, lit)]), from, BEHIND)
	var dark := Color("0d1013")
	for part: Array in [[0.0, 0.14, 1.0, 1.0], [0.14, 0.5, 1.0, 0.55], [0.5, 0.88, 0.55, 0.0]]:
		var quad := PackedVector2Array()
		for corner: Array in [[part[0], 0], [part[1], 1], [part[1], 2], [part[0], 3]]:
			var row := [all[0].lerp(all[1], corner[0]), all[3].lerp(all[2], corner[0])]
			quad.append(row[0] if corner[1] < 2 else row[1])
		draw_polygon(quad, PackedColorArray([Color(dark, part[2]), Color(dark, part[3]), Color(dark, part[3]), Color(dark, part[2])]))
	if icons:
		RenderingServer.canvas_item_set_default_texture_filter(get_canvas_item(), RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
		var end := room.end.x
		draw_texture_rect(icons.call(SHOWS[one][0]), Rect2(end - lerpf(116.0, 228.0, open), 3, 98, 98), false, Color(1, 1, 1, lerpf(0.6, 1.0, open)))
		if open > 0.05:
			draw_texture_rect(icons.call(SHOWS[one][1]), Rect2(end - lerpf(82.0, 132.0, open), 3, 98, 98), false, Color(1, 1, 1, open))
	var down := TALL * (0.48 - 0.13 * warm) * (1.0 - open)
	if down > 3.0:
		RCLocker.slats(self, band, down)
	if open > 0.01:
		var foot: PackedVector2Array = band.call(TALL - 4.0, TALL)
		draw_colored_polygon(PackedVector2Array([foot[0], foot[0].lerp(foot[1], open), foot[3].lerp(foot[2], open), foot[3]]), LAMP)
	var big := lerpf(22.0, 36.0, open) / 36.0 # drawn the one size, or there'd be a set of letters made for each on the way
	var at := Vector2(room.position.x + (52.0 if upright else 38.0), TALL - lerpf(20.0, 21.0, open) + float(_down == one and one != here))
	draw_set_transform(at, 0.0, Vector2.ONE * big)
	draw_string_outline(RCUi.font(650), Vector2.ZERO, one.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 8, Color(0, 0, 0, 0.35))
	draw_string(RCUi.font(650), Vector2.ZERO, one.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("a4adb4").lerp(Color.WHITE, maxf(open, warm)))
	draw_set_transform(Vector2.ZERO)
