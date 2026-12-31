class_name RCRobotTile
extends Button
## One robot in its bay, on the garage's page with all of them (build/all_bays.gd). One that's fresh is where a new robot goes.

const SIZE := Vector2(290, 232)
const DOWN := 182.0 # how tall its picture is

var key := "" ## Which robot, as the garage knows it. "" if it's fresh.
var named := ""
var tier := 1
var picture: Texture2D
var held := false ## It's the one that's out.
var _over := 0.0
var _age := 0.0 # since the page opened, less how long it waits for the ones before it

func _init(of: String, called: String) -> void:
	key = of
	named = called
	custom_minimum_size = SIZE
	focus_mode = FOCUS_NONE
	mouse_filter = MOUSE_FILTER_PASS # the wheel's for the page
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(func() -> void: RCSound.menu("point"))
	pressed.connect(func() -> void: RCSound.menu("press"))

func show_robot(picture_: Texture2D, tier_: int) -> void:
	picture = picture_
	tier = tier_
	if picture and picture.get_width() == 0: # it's still being taken
		picture.changed.connect(queue_redraw, CONNECT_ONE_SHOT)
	queue_redraw()

func come_in(after: float) -> void:
	_age = -after
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var to := float(is_hovered())
	if _age < 1.0 or _over != to:
		_age = minf(_age + delta, 1.0)
		_over = move_toward(_over, to, delta / 0.12)
		queue_redraw()

func _draw() -> void:
	var here := 1.0 - pow(1.0 - clampf(_age / 0.3, 0.0, 1.0), 3.0)
	draw_set_transform(Vector2(0, 22.0 * (1.0 - here)))
	var wide := size.x
	var lit := maxf(_over, float(held))
	var shade := lerpf(0.55, 1.0, lit)
	var color := Color(shade, shade, shade, here)
	var box := Rect2(0, 0, wide, DOWN)
	# In a little closer when it's pointed at.
	var share := 0.94 - 0.05 * _over
	var behind: Texture2D = RCBayWheel.BEHIND if key else RCBayWheel.EMPTY
	var big := behind.get_size()
	var part := Vector2(big.x, big.x * DOWN / wide) * share
	draw_texture_rect_region(behind, box, Rect2((big - part) / 2.0, part), color)
	if picture and picture.get_width():
		var scale_ := (DOWN - 14.0) / RCGarageMenu.PICTURE.y * (1.0 + 0.05 * _over)
		var robot := Vector2(RCGarageMenu.PICTURE) * scale_
		draw_texture_rect(picture, Rect2((box.size - robot) / 2.0 + Vector2(0, 3), robot), false, color)
	elif not key:
		var middle := box.get_center()
		for way: Vector2 in [Vector2(18, 0), Vector2(0, 18)]:
			draw_line(middle - way, middle + way, Color(1, 1, 1, here), 3.5, true)
	var paint := RCTiers.colour(tier) if key else Color("8b959c")
	draw_rect(Rect2(0, 0, wide, 3.0 + 3.0 * lit), Color(paint, here * lerpf(0.55, 1.0, lit)))
	var x := 0.0
	if key:
		draw_colored_polygon(RCUi.cut(Rect2(0, DOWN + 12, 28, 25), 5.0), Color(paint, here))
		draw_string(RCUi.font(750), Vector2(0, DOWN + 31), str(tier), HORIZONTAL_ALIGNMENT_CENTER, 28, 18, Color(RCUi.INK, here))
		x = 40.0
	var said := TextLine.new()
	said.add_string(named, RCUi.font(600), 20)
	said.width = wide - x
	said.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	said.draw(get_canvas_item(), Vector2(x, DOWN + 12.5), Color("b4bdc3").lerp(Color.WHITE, lit) * Color(1, 1, 1, here))
