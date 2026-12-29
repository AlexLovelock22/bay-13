class_name RCPartTile
extends Button
## One tier of a part, in the inventory or the Forge (build/part_shelf.gd): a bay cut into
## its row's housing, that leans as everything on the bar along the top does, with a light along its foot in its tier's colour. Its shutter rolls up
## when it's opened. Parts you can't use stay half shut.

const PLATE := 25.0 # how tall the strip along the bottom is
const LEAN := 20.0 # how much further over its top is than its foot
const HALF := 0.46

var part := 0 # its kind: the part and its tier
var picture: Texture2D
var count := 0
var held := false
var locked := false
var left := RCStash.MOST # how many more there are to use
var shop := false # the Forge's say what a part costs and how many there are instead
var _shut := 1.0 # how far down the shutter is
var _speed := 0.0
var _wait := 0.0
var _over := 0.0 # pointed at
var _lit := 0.0 # in hand
var _sweep := 2.0 # the glint that runs across, 0 to 1
var _press := 0.0
var _settled := false
# The shutter's drawn once and slid up and down, and the rest is only drawn again when it looks different: a screenful of these open at once.
var _hole := Control.new() # what the shutter's seen through
var _door := Control.new()
var _front := Control.new() # what's in front of the shutter
var _drawn := Vector3.INF # how it was lit when it was last drawn

func _init(of: int, icon_: Texture2D) -> void:
	part = of
	picture = icon_
	focus_mode = FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	RCUi.loosen(self)
	_hole.clip_contents = true
	_hole.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_hole.offset_bottom = -PLATE
	_front.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for layer: Control in [_hole, _door, _front]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_hole)
	_hole.add_child(_door)
	add_child(_front)
	_door.draw.connect(_draw_shutter)
	_front.draw.connect(_draw_front)
	resized.connect(func() -> void:
		_door.queue_redraw()
		_slide_shutter())
	mouse_entered.connect(func() -> void:
		_sweep = 0.0
		_settled = false
		if locked:
			_speed += 5.0) # the shutter rattles
	mouse_exited.connect(func() -> void: _settled = false)
	button_down.connect(func() -> void: _press = 1.0)

func show_picture(icon_: Texture2D) -> void:
	picture = icon_
	refresh()

## Something about it has changed.
func refresh() -> void:
	_settled = false
	_door.queue_redraw()
	_draw_again()

func _draw_again() -> void:
	queue_redraw()
	_front.queue_redraw()

## Shut, and then open after this long.
func roll_up(after: float) -> void:
	_shut = 1.0
	_speed = 0.0
	_wait = after
	_over = 0.0
	_lit = 0.0
	_settled = false

func _process(delta: float) -> void:
	if _settled or not is_visible_in_tree():
		return
	delta = minf(delta, 0.03)
	_wait -= delta
	var to := HALF if locked else 0.0
	if _wait <= 0.0:
		_speed += ((to - _shut) * 420.0 - _speed * 26.0) * delta
		_shut += _speed * delta
		if _shut < 0.0:
			_shut = 0.0
			_speed *= -0.3
	var over := float(is_hovered() and not locked)
	_over = lerpf(_over, over, 1.0 - exp(-18.0 * delta))
	_lit = lerpf(_lit, float(held), 1.0 - exp(-12.0 * delta))
	_press = move_toward(_press, 0.0, delta * 6.0)
	_sweep = minf(_sweep + delta * 2.6, 2.0)
	offset_transform_scale = Vector2.ONE * (1.0 - 0.03 * _press)
	_settled = _wait <= 0.0 and absf(to - _shut) < 0.001 and absf(_speed) < 0.01 and absf(_over - over) < 0.004 and absf(_lit - float(held)) < 0.004 and _press == 0.0 and _sweep >= 2.0
	_slide_shutter()
	var looks := Vector3(_over, _lit, minf(_sweep, 1.0))
	if looks != _drawn:
		_drawn = looks
		_draw_again()

func _slide_shutter() -> void:
	var up := (size.y - PLATE) * (1.0 - minf(_shut, 1.0))
	_door.position = Vector2(LEAN * up / maxf(size.y, 1.0), -up) # along the way it leans
	_door.visible = size.y - PLATE - up >= 4.0

## A place on it, by how far along and down it is: it leans.
func _spot(x: float, y: float) -> Vector2:
	return Vector2(x + LEAN * (1.0 - y / size.y), y)

func _strip(from: float, to: float, top: float, bottom: float) -> PackedVector2Array:
	return PackedVector2Array([_spot(from, top), _spot(to, top), _spot(to, bottom), _spot(from, bottom)])

func _has_point(at: Vector2) -> bool: # they overlap by as much as they lean
	var x := at.x - LEAN * (1.0 - at.y / size.y)
	return at.y >= 0.0 and at.y <= size.y and x >= 0.0 and x <= size.x - LEAN

static var _glow: GradientTexture2D

static func glow() -> GradientTexture2D:
	if not _glow:
		_glow = GradientTexture2D.new()
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.gradient = Gradient.new()
		_glow.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		_glow.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	return _glow

## The bay, whatever's in it, and the strip along its foot, in this colour. The picture's this big.
func _draw_bay(tier: Color, big: Vector2) -> void:
	var wide := size.x - LEAN
	var floor_ := size.y - PLATE
	var lit := maxf(_lit, _over * 0.55)
	var paint := tier.lerp(RCUi.CYAN, _lit)
	var dim := 0.45 if locked else 1.0
	# The bay it's in: dark at the top, with its tier's light coming up from its foot.
	draw_polygon(_strip(0, wide, 0, size.y), RCTopBar._shade(RCUi.RECESS.darkened(0.35), RCUi.RECESS.lerp(paint, (0.13 + 0.22 * lit) * dim)))
	draw_polygon(_strip(0, wide, 0, 16), RCTopBar._shade(Color(0, 0, 0, 0.7), Color(0, 0, 0, 0))) # the housing's shadow
	var middle := _spot(wide / 2.0, floor_ / 2.0 + 4.0)
	var round_ := Vector2(minf(wide, floor_ * 1.9), floor_ - 2.0)
	draw_texture_rect(glow(), Rect2(middle - round_ / 2.0, round_), false, Color(paint, (0.20 + 0.28 * lit) * dim))
	big *= 1.0 + 0.12 * _over
	if picture:
		draw_texture_rect(picture, Rect2(middle - big / 2.0 - Vector2(0, 2.0 + 3.0 * _over), big), false, Color(1, 1, 1, 0.4) if locked else Color.WHITE)
	if _sweep < 1.0 and not locked:
		var x := lerpf(0.0, wide - 34.0, _sweep)
		draw_colored_polygon(_strip(x, x + 34.0, 2, floor_), Color(1, 1, 1, 0.13 * sin(_sweep * PI)))

## The strip along its foot, for what there is to know about it.
func _draw_foot(tier: Color) -> void:
	var lit := maxf(_lit, _over * 0.55)
	var paint := tier.lerp(RCUi.CYAN, _lit)
	_front.draw_polygon(_strip(0, size.x - LEAN, size.y - PLATE, size.y), RCTopBar._shade(Color(0.02, 0.026, 0.033, 0.92), Color(0.045, 0.055, 0.066, 0.92).lerp(paint, 0.12 + 0.15 * lit)))

func _draw() -> void:
	_draw_bay(RCTiers.colour(RCTiers.tier_of(part)), Vector2.ONE * (size.y - PLATE - 4.0))

func _draw_front() -> void:
	var wide := size.x - LEAN
	var floor_ := size.y - PLATE
	var tier := RCTiers.colour(RCTiers.tier_of(part))
	var dim := 0.45 if locked else 1.0
	_draw_foot(tier)
	_front.draw_string(RCUi.spaced(700), _spot(11, 24), "T%d" % RCTiers.tier_of(part), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tier.lightened(0.15) if not locked else tier.darkened(0.25))
	if shop:
		_draw_price(floor_ + 11.0, wide)
	else:
		_front.draw_string(RCUi.font(600), Vector2(14, floor_ + 16), "%d CPU" % RCTiers.cpu(part), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.68, 0.73, 0.77, 0.6 + 0.4 * dim))
		if left < RCStash.MOST or count:
			_front.draw_string(RCUi.font(700), Vector2(12, floor_ + 16), "%d LEFT" % left if left < RCStash.MOST else "%d FITTED" % count, HORIZONTAL_ALIGNMENT_RIGHT, wide - 18.0, 13, Color(1, 1, 1, 0.35 + 0.6 * dim))
	_draw_edge(tier)

## Its light, as along the bar's, and its edge.
func _draw_edge(tier: Color) -> void:
	var wide := size.x - LEAN
	var lit := maxf(_lit, _over * 0.55)
	var paint := tier.lerp(RCUi.CYAN, _lit)
	var shine := (0.45 + 0.55 * lit) * (0.5 if locked else 1.0)
	_front.draw_line(_spot(3, size.y - 1.5), _spot(wide - 3, size.y - 1.5), Color(paint, 0.35 * shine), 7.0, true)
	_front.draw_line(_spot(3, size.y - 1.5), _spot(wide - 3, size.y - 1.5), Color(paint.lightened(0.3 * lit), shine), 2.5, true)
	# Its edge: dark where it's cut in, and lit up once it's chosen.
	var edge := _strip(0, wide, 0, size.y)
	edge.append(edge[0])
	_front.draw_polyline(edge, Color(0, 0, 0, 0.8).lerp(paint, clampf(lit * 1.2, 0.0, 1.0)), 2.0 + _lit, true)

func _draw_price(y: float, wide: float) -> void:
	var spare := RCStash.spare(part) # what's on a robot isn't on the shelf
	var quiet := Color(0.68, 0.73, 0.77)
	if RCStash.is_endless(part) and RCStash.is_known(part):
		_front.draw_string(RCUi.font(600), Vector2(14, y + 5), "FREE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, quiet)
		return
	if RCStash.is_known(part):
		RCCoin.price(_front, RCCoin.BOLTS, RCStash.bolt_cost(part), Vector2(12, y), 15, Color.WHITE if RCStash.bolts >= RCStash.bolt_cost(part) else RCUi.RED)
	else:
		_front.draw_string(RCUi.font(600, 88), Vector2(13, y + 5), "LOCKED" if RCStash.many(part) else "NEEDS BLUEPRINT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(quiet, 0.8))
	if spare:
		_front.draw_string(RCUi.font(700), Vector2(12, y + 5), "x%d" % spare, HORIZONTAL_ALIGNMENT_RIGHT, wide - 18.0, 13, RCUi.CYAN)

## All of it, as it is when it's right down.
func _draw_shutter() -> void:
	var wide := size.x - LEAN
	var down := size.y - PLATE
	_door.draw_polygon(_strip(1, wide - 1, 0, down), RCTopBar._shade(Color(0.075, 0.086, 0.10), Color(0.155, 0.172, 0.195)))
	var y := down - 13.0
	while y > 3.0: # its slats
		_door.draw_line(_spot(2, y), _spot(wide - 2, y), Color(0.02, 0.025, 0.03), 2.0, true)
		_door.draw_line(_spot(2, y + 2), _spot(wide - 2, y + 2), Color(1, 1, 1, 0.09), 1.0, true)
		y -= 10.0
	_door.draw_polygon(_strip(1, wide - 1, down, down + 9.0), RCTopBar._shade(Color(0, 0, 0, 0.6), Color(0, 0, 0, 0)))
	_door.draw_line(_spot(2, down - 1.5), _spot(wide - 2, down - 1.5), RCUi.HAZARD.darkened(0.25) if locked else Color(0.42, 0.46, 0.50), 2.5, true)
