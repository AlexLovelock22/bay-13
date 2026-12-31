class_name RCBattlePlate
extends Button
## BATTLE in the garage: a lit plate in the rail, between its pages and the settings. It warms and its arrows run when it's pointed at.

const TALL := 122.0
const FROM_FOOT := 222.0 # how far up the rail its top is
const WIDER := 7.0 # how far past the rail it comes when it's pointed at

var waiting := false # looking for a match

var _warm := 0.0
var _time := 0.0

func _init() -> void:
	size = Vector2(RCSideRail.WIDE, TALL)
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(func() -> void: RCSound.menu("point"))
	button_down.connect(func() -> void: RCSound.menu("press"))

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_warm = 0.0
		return
	var was := _warm
	_warm = move_toward(_warm, float(is_hovered()), delta / 0.12)
	if waiting or _warm > 0.0:
		_time += delta
	if waiting or _warm > 0.0 or was > 0.0:
		queue_redraw()

func _draw() -> void:
	var wide := size.x + WIDER * _warm
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(wide, 0), Vector2(wide, TALL), Vector2(0, TALL)]),
		RCUi.shade(Color("ffd796").lerp(Color.WHITE, 0.35 * _warm), Color("f0ac48").lerp(RCSideRail.LAMP, 0.6 * _warm)))
	var down := float(button_pressed)
	for i in 3: # these run on, too, while it's looking for a match
		var lit := lerpf(1.0, 0.6 + 0.4 * sin(_time * 6.0 - i * 1.1), 1.0 if waiting else _warm)
		var tip := Vector2(42.0 + i * 22.0 + 4.0 * _warm, 44.0 + down)
		draw_polyline(PackedVector2Array([tip + Vector2(-18, -22), tip, tip + Vector2(-18, 22)]), Color(RCUi.INK, lit), 7.0, true)
	draw_string(RCUi.font(750), Vector2(0, 101 + down), "Queued" if waiting else "Battle", HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, RCUi.INK)
