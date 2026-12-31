class_name RCPartTile
extends Button
## One tier of a part on the shelf (build/part_shelf.gd): how its shutter moves, and how it lights up. How it looks is in build/locker.gd. Parts you can't use stay half shut.

const HALF := 0.46

var part := 0 # its kind: the part and its tier
var picture: Texture2D
var count := 0
var held := false
var locked := false
var left := RCStash.MOST # how many more there are to use
var shop := false # the Forge's say what a part costs and how many there are instead
var selling := false # and only how many, for salvaging
var _shut := 1.0 # how far down the shutter is
var _speed := 0.0
var _wait := 0.0
var _over := 0.0 # pointed at
var _lit := 0.0 # in hand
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
		_settled = false
		if locked:
			_speed += 5.0) # the shutter rattles
	mouse_exited.connect(func() -> void: _settled = false)
	button_down.connect(func() -> void: _press = 1.0)

func show_picture(icon_: Texture2D) -> void:
	picture = icon_
	if not picture.changed.is_connected(refresh): # it may not have been taken yet
		picture.changed.connect(refresh)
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
	offset_transform_scale = Vector2.ONE * (1.0 - 0.03 * _press)
	_settled = _wait <= 0.0 and absf(to - _shut) < 0.001 and absf(_speed) < 0.01 and absf(_over - over) < 0.004 and absf(_lit - float(held)) < 0.004 and _press == 0.0
	_slide_shutter()
	var looks := Vector3(_over, _lit, _press)
	if looks != _drawn:
		_drawn = looks
		_draw_again()

func _slide_shutter() -> void:
	pass

func _draw_shutter() -> void:
	pass

func _draw_front() -> void:
	pass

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
