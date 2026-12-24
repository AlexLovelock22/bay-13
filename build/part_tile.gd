class_name RCPartTile
extends Button
## One part in the inventory: a locker with a shutter that rolls up when it's opened. Parts you can't use stay half shut.

const PLATE := 48.0 # how tall the name plate is
const HALF := 0.46

var part := 0 # its kind: the part and its tier
var picture: Texture2D
var count := 0
var held := false
var locked := false
var left := RCStash.MOST # how many more there are to use
var shop := false # the Forge's say what a part costs and how many there are instead
var _back := RCUi.box(RCUi.RECESS, RCUi.EDGE, 0, 14)
var _plate := RCUi.box(RCUi.ARMOUR, Color.TRANSPARENT, 0, 0)
var _shut := 1.0 # how far down the shutter is
var _speed := 0.0
var _wait := 0.0
var _over := 0.0 # pointed at
var _lit := 0.0 # in hand
var _sweep := 2.0 # the glint that runs across, 0 to 1
var _press := 0.0
var _settled := false

func _init(of: int, icon_: Texture2D) -> void:
	part = of
	picture = icon_
	custom_minimum_size = Vector2(176, 150)
	focus_mode = FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_plate.corner_radius_bottom_right = 11
	RCUi.loosen(self)
	mouse_entered.connect(func() -> void:
		_sweep = 0.0
		_settled = false
		if locked:
			_speed += 5.0) # the shutter rattles
	mouse_exited.connect(func() -> void: _settled = false)
	button_down.connect(func() -> void: _press = 1.0)

## Another tier of the same part.
func show_kind(kind: int, icon_: Texture2D) -> void:
	part = kind
	picture = icon_
	_settled = false
	queue_redraw()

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
	offset_transform_scale = Vector2.ONE * (1.0 + 0.035 * _over - 0.06 * _press)
	_settled = _wait <= 0.0 and absf(to - _shut) < 0.001 and absf(_speed) < 0.01 and absf(_over - over) < 0.004 and absf(_lit - float(held)) < 0.004 and _press == 0.0 and _sweep >= 2.0
	queue_redraw()

func _draw() -> void:
	var glow := maxf(_lit, _over * 0.45)
	var floor_ := size.y - PLATE
	_back.bg_color = RCUi.RECESS.lerp(Color(0.05, 0.17, 0.22), glow)
	_back.border_color = RCUi.EDGE.lerp(RCUi.CYAN, maxf(_lit, _over * 0.7))
	draw_style_box(_back, Rect2(Vector2.ZERO, size))
	# Light coming up from behind the name plate.
	var low := Color(RCUi.CYAN, 0.42 * glow)
	var high := Color(RCUi.CYAN, 0.0)
	draw_polygon(PackedVector2Array([Vector2(2, floor_ - 70), Vector2(size.x - 2, floor_ - 70), Vector2(size.x - 2, floor_), Vector2(2, floor_)]), PackedColorArray([high, high, low, low]))
	var side := (floor_ - 6.0) * (1.0 + 0.14 * _over)
	draw_texture_rect(picture, Rect2(Vector2((size.x - side) / 2.0, floor_ - side - 2.0 + 5.0 * _over), Vector2(side, side)), false, Color(1, 1, 1, 0.4) if locked else Color.WHITE)
	if _sweep < 1.0 and not locked:
		var x := lerpf(4.0, size.x - 44.0, _sweep)
		var shine := Color(1, 1, 1, 0.16 * sin(_sweep * PI))
		draw_colored_polygon(PackedVector2Array([Vector2(x + 24, 3), Vector2(x + 40, 3), Vector2(x + 16, floor_), Vector2(x, floor_)]), shine)
	_draw_shutter(floor_)
	RCTierRow.badge(self, Vector2(size.x - 3, 3), RCTiers.tier_of(part), 22.0)

	_plate.bg_color = RCUi.ARMOUR.darkened(0.36) if locked else RCUi.ARMOUR.darkened(0.10).lerp(Color.WHITE, glow * 0.9)
	draw_style_box(_plate, Rect2(3, floor_, size.x - 6, PLATE - 3))
	draw_rect(Rect2(3, floor_, size.x - 6, 3), RCUi.EDGE.lerp(RCUi.CYAN, glow))
	draw_string(RCUi.font(700, 90), Vector2(12, floor_ + 22), RCGrid.NAMES[RCTiers.part_of(part)].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 16, RCUi.INK)
	if shop:
		_draw_price(floor_ + 34)
		return _draw_clamps()
	draw_string(RCUi.font(600), Vector2(12, floor_ + 39), "%d CPU" % RCTiers.cpu(part), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(RCUi.INK, 0.8))
	if left < RCStash.MOST or count:
		draw_string(RCUi.font(700 if left < RCStash.MOST else 600), Vector2(12, floor_ + 39), "%d LEFT" % left if left < RCStash.MOST else "%d FITTED" % count, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 28, 13, Color(RCUi.INK, 0.8))
	_draw_clamps()

func _draw_price(y: float) -> void:
	var own := RCStash.many(part)
	if RCStash.is_endless(part) and RCStash.is_known(part):
		draw_string(RCUi.font(600), Vector2(12, y + 5), "FREE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(RCUi.INK, 0.8))
		return
	if RCStash.is_known(part):
		RCCoin.price(self, RCCoin.BOLTS, RCStash.bolt_cost(part), Vector2(11, y), 15, RCUi.INK if RCStash.bolts >= RCStash.bolt_cost(part) else Color(0.66, 0.12, 0.06))
	else:
		draw_string(RCUi.font(600, 88), Vector2(12, y + 5), "NEEDS BLUEPRINT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(RCUi.INK, 0.75))
	if own:
		draw_string(RCUi.font(700), Vector2(12, y + 5), "%d OWNED" % own if RCStash.is_known(part) else "x%d" % own, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 28, 13, Color(0.0, 0.36, 0.45))

## They close in round whatever's pointed at or in hand.
func _draw_clamps() -> void:
	var hold := maxf(_over, _lit)
	if hold > 0.01:
		var out := lerpf(16.0, 4.0, hold)
		var paint := Color(RCUi.CYAN.lerp(RCUi.AMBER, _lit), hold)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var into := Vector2(1, 1) - corner * 2.0
			var at := size * corner - into * out
			draw_polyline(PackedVector2Array([at + Vector2(into.x * 18, 0), at, at + Vector2(0, into.y * 18)]), paint, 3.0)

func _draw_shutter(floor_: float) -> void:
	var down := (floor_ - 3.0) * minf(_shut, 1.0)
	if down < 5.0:
		return
	var right := size.x - 3.0
	var cut := minf(12.0, down)
	draw_colored_polygon(PackedVector2Array([Vector2(3 + cut, 3), Vector2(right, 3), Vector2(right, 3 + down), Vector2(3, 3 + down), Vector2(3, 3 + cut)]), Color(0.17, 0.19, 0.215))
	var y := 3.0 + down - 18.0
	while y > 8.0:
		var left := 3.0 + maxf(0.0, 15.0 - y)
		draw_line(Vector2(left, y), Vector2(right, y), Color(0.07, 0.08, 0.095), 2.0)
		draw_line(Vector2(left, y + 2), Vector2(right, y + 2), Color(0.29, 0.32, 0.35), 1.0)
		y -= 11.0
	if down > 14.0:
		RCUi.hazard(self, Rect2(3, 3 + down - 8, size.x - 6, 8), 0.0, RCUi.HAZARD if locked else Color(0.45, 0.48, 0.51))
