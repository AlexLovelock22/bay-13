class_name RCBayWheel
extends Control
## Your robots, each in its bay, on a wheel that's mostly off the corner of the screen: the one that's out, and one either side. It goes round and round,
## with an empty bay for a new robot after the last. Its middle opens a page with all of them (build/all_bays.gd).

signal picked(key: String)
signal again ## The one that's out was clicked twice.
signal fresh
signal all
signal stepped(by: int)

const BIG := 400.0
const INNER := 128.0
const OUTER := 322.0
const OUT := 28.0 # how much further the one that's out comes
const MIDDLE := 225.0 # which way it is, in degrees
const STEP := 35.0
const GAP := 0.6
const DARK := Color("101316")
const BEHIND := preload("res://build/bay_behind.png")
const EMPTY := preload("res://build/bay_empty.png")

## The robots in order: { key, name, tier, picture }. The last is the empty bay, with no key, if there's room for more.
var bays: Array[Dictionary] = []
var _at := 0 # which is out
var _pos := 0.0 # where it's turned to. It keeps counting up as it goes round
var _speed := 0.0
var _to := 0.0
var _over := "-" # what's pointed at: a key, or "all"
var _down := "-"
var _warm := {}

func _init() -> void:
	size = Vector2(BIG, BIG)
	mouse_exited.connect(func() -> void: _over = "-")

func fill(with: Array[Dictionary], out: String) -> void:
	bays = with
	_at = maxi(_find(out), 0)
	_pos = _at
	_to = _at
	_speed = 0.0
	queue_redraw()

func _find(key: String) -> int:
	return bays.find_custom(func(one: Dictionary) -> bool: return one.key == key)

func show_robot(key: String, picture: Texture2D, tier: int) -> void:
	var i := _find(key)
	if i < 0:
		return
	bays[i].picture = picture
	bays[i].tier = tier
	if picture and picture.get_width() == 0: # it's still being taken
		picture.changed.connect(queue_redraw, CONNECT_ONE_SHOT)
	queue_redraw()

func rename(key: String, to: String) -> void:
	var i := _find(key)
	if i >= 0:
		bays[i].name = to
		queue_redraw()

## Turns to this one, whichever way's shorter.
func turn_to(key: String) -> void:
	var i := _find(key)
	if i < 0 or i == _at:
		return
	var by := i - _at
	if _goes_round():
		by = posmod(by, bays.size())
		if by > bays.size() / 2.0:
			by -= bays.size()
	_at = i
	_to += by

# With fewer than three the same one would be on both sides.
func _goes_round() -> bool:
	return bays.size() >= 3

func _bay(j: int) -> int:
	return posmod(j, bays.size()) if _goes_round() else j if j >= 0 and j < bays.size() else -1

## What can be got to: the keys of the ones that show, and "all".
func shown() -> Array:
	var list := []
	for j: int in [-1, 0, 1]:
		var i := _bay(roundi(_to) + j)
		if i >= 0:
			list.append(bays[i].key)
	return list + ["all"]

## Where one of those is, once it's stopped turning.
func box_of(key: String) -> Rect2:
	if key == "all":
		return Rect2(BIG - 92, BIG - 96, 84, 84)
	for j: int in [-1, 0, 1]:
		var i := _bay(roundi(_to) + j)
		if i >= 0 and bays[i].key == key:
			var at := size + Vector2.from_angle(deg_to_rad(MIDDLE + j * STEP)) * (INNER + OUTER) / 2.0
			return Rect2(at - Vector2(62, 62), Vector2(124, 124)).intersection(Rect2(Vector2.ZERO, size))
	return Rect2()

func _what_at(at: Vector2) -> String:
	var far := at.distance_to(size)
	if far < INNER - 6.0:
		return "all"
	if far > OUTER + OUT or bays.is_empty():
		return "-"
	var by := roundi(_pos + wrapf(rad_to_deg((at - size).angle()) - MIDDLE, -180.0, 180.0) / STEP)
	if absf(by - _pos) > 1.5 or far > OUTER + 14.0 and by != roundi(_pos):
		return "-"
	var i := _bay(by)
	return bays[i].key if i >= 0 else "-"

func _has_point(at: Vector2) -> bool:
	return _what_at(at) != "-"

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _what_at(event.position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if bays and over != bays[_at].key else CURSOR_ARROW
			RCSound.menu("point")
		return
	var click := event as InputEventMouseButton
	if not click:
		return
	if click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if click.pressed:
			stepped.emit(1 if click.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	elif click.button_index == MOUSE_BUTTON_LEFT:
		var on := _what_at(click.position)
		if click.double_click and bays and on == bays[_at].key:
			again.emit()
		elif click.pressed:
			_down = on
		else:
			if on == _down:
				_choose(on)
			_down = "-"
	else:
		return
	accept_event()

func _choose(what: String) -> void:
	if what == "all":
		RCSound.menu("press")
		all.emit()
	elif what == "":
		RCSound.menu("press")
		fresh.emit()
	elif what != "-":
		picked.emit(what)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_over = "-"
		return
	var moving := false
	if _pos != _to or _speed:
		# It's heavy: it takes a moment to get going, and goes a little too far.
		var left := minf(delta, 0.1)
		while left > 0.0:
			var step := minf(left, 1.0 / 120.0)
			_speed += ((_to - _pos) * 95.0 - _speed * 15.0) * step
			_pos += _speed * step
			left -= step
		if absf(_to - _pos) < 0.001 and absf(_speed) < 0.01:
			_pos = _to
			_speed = 0.0
		moving = true
	for key: String in _warm.keys() + [_over]:
		var to := float(key == _over)
		var now: float = _warm.get(key, 0.0)
		if now != to:
			_warm[key] = move_toward(now, to, delta / 0.12)
			moving = true
		if _warm.get(key, 0.0) == 0.0:
			_warm.erase(key)
	if moving:
		queue_redraw()

func _draw() -> void:
	var c := size
	for soft: Array in [[OUTER + 36.0, 0.10], [OUTER + 28.0, 0.16], [OUTER + 20.0, 0.22]]:
		draw_circle(c, soft[0], Color(0, 0, 0, soft[1]), true, -1.0, true)
	draw_circle(c, OUTER + 14.0, Color(DARK, 0.94), true, -1.0, true)
	# Marks round the rim, that go round with it.
	var every := STEP / 8.0
	var run := fposmod(_pos * STEP, every * 4.0)
	for i in range(-14, 19):
		var way := Vector2.from_angle(deg_to_rad(MIDDLE + i * every - run))
		var major := posmod(i, 4) == 0
		draw_line(c + way * (OUTER + 12.0), c + way * (OUTER + (3.0 if major else 7.0)), Color(1, 1, 1, 0.45 if major else 0.2), 1.5, true)
	if bays:
		var near := range(floori(_pos) - 1, floori(_pos) + 3)
		near.sort_custom(func(a: int, b: int) -> bool: return absf(a - _pos) > absf(b - _pos)) # the one that's out is over the others
		for j: int in near:
			if _bay(j) >= 0:
				_draw_bay(j, bays[_bay(j)])
	var warm: float = _warm.get("all", 0.0)
	draw_circle(c, INNER - 5.0, DARK.lightened(0.06 * warm), true, -1.0, true)
	var ink := Color("b4bdc3").lerp(Color.WHITE, warm)
	RCIcons.draw(self, "all", c - Vector2(47, 62), 42.0 + 3.0 * warm, ink)
	draw_string(RCUi.font(600), c - Vector2(97, 20), "All", HORIZONTAL_ALIGNMENT_CENTER, 100, 17, ink)

func _draw_bay(j: int, bay: Dictionary) -> void:
	var c := size
	var off := j - _pos
	var near := clampf(1.0 - absf(off), 0.0, 1.0)
	var seen := clampf((1.75 - absf(off)) * 3.0, 0.0, 1.0)
	if seen <= 0.0:
		return
	var warm: float = _warm.get(bay.key, 0.0)
	var middle := deg_to_rad(MIDDLE + off * STEP)
	var half := deg_to_rad(STEP / 2.0 - GAP)
	var outer := OUTER + OUT * near
	var shape := PackedVector2Array()
	for i in 17:
		shape.append(c + Vector2.from_angle(middle - half + half * i / 8.0) * outer)
	for i in 11:
		shape.append(c + Vector2.from_angle(middle + half - half * i / 5.0) * INNER)
	var at := c + Vector2.from_angle(middle) * (INNER + outer) / 2.0
	var big := 1.0 + 0.06 * near + 0.05 * warm
	var lit := lerpf(lerpf(0.50, 0.85, warm), 1.0, near)
	var color := Color(lit, lit, lit, seen)
	if bay.key:
		_lay(BEHIND, at, Vector2(500, 312) * big, shape, color)
		if bay.get("picture") and bay.picture.get_width():
			_lay(bay.picture, at + Vector2(0, 6), Vector2(RCGarageMenu.PICTURE) * 0.50 * big, shape, color)
	else:
		_lay(EMPTY, at, Vector2(500, 312) * big, shape, color)
		for way: Vector2 in [Vector2(15, 0), Vector2(0, 15)]:
			draw_line(at - way, at + way, Color(1, 1, 1, seen), 3.5, true)
	shape.append(shape[0])
	draw_polyline(shape, Color(DARK, seen), 2.5, true) # smooths its edge
	draw_arc(c, outer - 2.5, middle - half, middle + half, 24, Color(RCTiers.colour(bay.tier) if bay.key else Color("8b959c"), seen * lerpf(0.45, 1.0, near)), 2.5 + 3.0 * near, true)
	var told := warm * (1.0 - near)
	if told > 0.0: # the one that's out has its name across the screen
		var says: String = bay.name
		var plain := RCUi.font(650)
		var letters := 19
		while letters > 12 and plain.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > 176.0:
			letters -= 1
		var spot := at + Vector2(-100, 48)
		spot.x = minf(spot.x, c.x - 192.0)
		draw_string_outline(plain, spot, says, HORIZONTAL_ALIGNMENT_CENTER, 200, letters, 8, Color(0, 0, 0, 0.75 * told))
		draw_string(plain, spot, says, HORIZONTAL_ALIGNMENT_CENTER, 200, letters, Color(1, 1, 1, told))

func _lay(what: Texture2D, at: Vector2, big: Vector2, shape: PackedVector2Array, color: Color) -> void:
	var from := PackedVector2Array()
	for one in shape:
		from.append((one - at) / big + Vector2(0.5, 0.5))
	draw_polygon(shape, PackedColorArray([color]), from, what)
