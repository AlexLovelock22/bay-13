class_name RCHold
extends Control
## The button that spends something: it has to be held down while it charges, so nothing's bought by accident.

signal done
signal refused
signal wheeled(by: int)

const TIME := 0.75

var says := "":
	set(to):
		says = to
		queue_redraw()
var kind := RCCoin.TECH
var tier := 0 # which tech points
var amount := 0:
	set(to):
		amount = to
		queue_redraw()
var gain := false: # it pays instead of costing
	set(to):
		gain = to
		queue_redraw()
var enough := true:
	set(to):
		enough = to
		queue_redraw()
var held := false # by a key, or by whatever else stands for this button
var charge := 0.0
var _mouse := false
var _over := 0.0
var _spent := false # it has to be let go before it can go again
var _tick := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(300, 56)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	RCUi.loosen(self)
	mouse_entered.connect(func() -> void: RCSound.menu("point"))
	visibility_changed.connect(let_go)

func let_go() -> void:
	held = false
	_mouse = false
	charge = 0.0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.pressed
		if event.pressed:
			press()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		wheeled.emit(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)

## Someone's begun to hold it. Says no if they can't have it.
func press() -> bool:
	if enough:
		RCSound.menu("press")
		return true
	RCUi.shake(self)
	RCSound.menu("no")
	refused.emit()
	return false

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var was := Vector2(charge, _over)
	var down := held or _mouse
	if not down:
		_spent = false
	if down and enough and not _spent:
		charge = minf(charge + delta / TIME, 1.0)
		_tick -= delta
		if _tick <= 0.0: # quicker and higher as it fills
			_tick = lerpf(0.11, 0.045, charge)
			RCSound.play("menu_point_1", RCSound.BAY, 0.35, 0.8 + 0.9 * charge)
		if charge >= 1.0:
			_spent = true
			charge = 0.0
			done.emit()
	else:
		charge = move_toward(charge, 0.0, delta * 3.0)
	_over = move_toward(_over, float(down or Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())), delta / 0.12)
	offset_transform_scale = Vector2.ONE * (1.0 - 0.025 * charge)
	if was != Vector2(charge, _over):
		queue_redraw()

func _shape(to: float) -> PackedVector2Array: # filled up to there, along a slanted edge
	var cut := 12.0
	var whole := PackedVector2Array([Vector2(cut, 0), Vector2(size.x, 0), Vector2(size.x, size.y - cut), Vector2(size.x - cut, size.y), Vector2(0, size.y), Vector2(0, cut)])
	if to >= 1.0:
		return whole
	var x := to * (size.x + size.y * 0.5)
	var parts := Geometry2D.intersect_polygons(whole, PackedVector2Array([Vector2(-1, -1), Vector2(x, -1), Vector2(x - size.y * 0.5, size.y + 1), Vector2(-1, size.y + 1)]))
	return parts[0] if parts and RCUi.area(parts[0]) > 4.0 else PackedVector2Array()

func _draw() -> void:
	var color := RCUi.RED if gain else (RCUi.CYAN if kind == RCCoin.TECH else RCUi.HAZARD) if enough else Color(0.55, 0.32, 0.29)
	var whole := _shape(1.0)
	RCUi.metal(self, whole, RCUi.RECESS.lerp(color, 0.40 + 0.16 * _over), RCUi.RECESS.lerp(color, 0.17 + 0.12 * _over), 9.0)
	var fill := _shape(charge) if charge > 0.0 else PackedVector2Array()
	if fill:
		draw_colored_polygon(fill, Color(color, 0.85))
	whole.append(whole[0])
	draw_polyline(whole, color, 2.0, true)
	var ink := Color.WHITE.lerp(RCUi.INK, smoothstep(0.25, 0.4, charge)) if enough else Color(1.0, 0.72, 0.68)
	draw_string(RCUi.font(700), Vector2(20, size.y / 2.0 + 6.5), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)
	if gain:
		draw_string(RCUi.font(700), Vector2(size.x - 38 - RCCoin.price_width(amount, 21), size.y / 2.0 + 7.5), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, ink)
	RCCoin.price(self, kind, amount, Vector2(size.x - 20 - RCCoin.price_width(amount, 21), size.y / 2.0), 21, Color.WHITE.lerp(RCUi.INK, smoothstep(0.8, 0.9, charge)) if enough else Color(1.0, 0.72, 0.68), 1.0 if enough else 0.3, tier)
