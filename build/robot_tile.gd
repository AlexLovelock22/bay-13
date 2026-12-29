class_name RCRobotTile
extends RCPartTile
## One robot along the bottom at home (build/garage_menu.gd): the same bay as a part has in the Forge, with the light of the robot's tier. Its shutter
## stays down till its picture's been taken. One that's fresh is where a new robot goes.

const SIZE := Vector2(196, 150)
const WAITING := 99.0

var key := "" ## Which robot, as the garage knows it. "" if it's fresh.
var number := 0
var named := ""
var tier := 1
var does: Texture2D ## The sign of the weapon it has.
var fresh := false

func _init(of: String, place: int, called: String) -> void:
	super(0, null)
	key = of
	number = place
	named = called
	fresh = of == ""
	custom_minimum_size = SIZE
	mouse_filter = MOUSE_FILTER_PASS # the wheel's for the strip
	_wait = WAITING
	if fresh:
		_shut = 0.0
		_wait = 0.0
	mouse_entered.connect(func() -> void:
		if not held:
			RCSound.menu("point"))

## Its picture's ready, and what goes with it.
func show_robot(picture_: Texture2D, tier_: int, does_: Texture2D, roll: bool) -> void:
	picture = picture_
	tier = tier_
	does = does_
	refresh()
	if picture and picture.get_width() == 0: # it's still being taken
		picture.changed.connect(_open_up.bind(roll), CONNECT_ONE_SHOT)
	else:
		_open_up(roll)

func _open_up(roll: bool) -> void:
	if _wait > 1.0: # it's not been open yet
		_wait = 0.0
		if not roll:
			_shut = 0.0
	refresh()

func _draw() -> void:
	var wide := size.x - LEAN
	var floor_ := size.y - PLATE
	if fresh:
		_draw_fresh(wide)
		return
	var color := RCTiers.colour(tier)
	_draw_bay(color, Vector2(RCGarageMenu.PICTURE) * (floor_ - 8.0) / RCGarageMenu.PICTURE.y)

func _draw_front() -> void:
	if fresh:
		return
	var wide := size.x - LEAN
	var floor_ := size.y - PLATE
	var color := RCTiers.colour(tier)
	_draw_foot(color)
	_front.draw_string(RCUi.spaced(700), _spot(11, 24), "T%d" % tier if picture else "", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color.lightened(0.15))
	if does:
		_front.draw_texture_rect(does, Rect2(_spot(wide - 31, 9), Vector2(20, 20)), false, RCUi.CYAN)
	var said := TextLine.new()
	said.add_string(named, RCUi.font(700), 15)
	said.width = wide - 48.0
	said.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	said.draw(_front.get_canvas_item(), Vector2(14, floor_ + (PLATE - said.get_size().y) / 2.0 - 0.5), Color(0.80, 0.84, 0.87).lerp(Color.WHITE, maxf(_lit, _over)))
	_front.draw_string(RCUi.font(700), Vector2(12, floor_ + 17), "%02d" % number, HORIZONTAL_ALIGNMENT_RIGHT, wide - 18.0, 13, Color(0.68, 0.73, 0.77, 0.75))
	_draw_edge(color)

## An empty bay.
func _draw_fresh(wide: float) -> void:
	draw_polygon(_strip(0, wide, 0, size.y), RCTopBar._shade(RCUi.RECESS.darkened(0.2), RCUi.RECESS.lerp(RCUi.CYAN, 0.05 + 0.20 * _over)))
	RCPartShelf._draw_blank(self)
	var ink := Color(0.60, 0.65, 0.69).lerp(RCUi.CYAN.lightened(0.3), _over)
	var middle := _spot(wide / 2.0, size.y / 2.0 - 12.0)
	for way: Vector2 in [Vector2(13, 0), Vector2(0, 13)]:
		draw_line(middle - way, middle + way, ink, 3.0, true)
	draw_string(RCUi.spaced(700), _spot(0, size.y / 2.0 + 28.0), "NEW ROBOT", HORIZONTAL_ALIGNMENT_CENTER, wide, 14, ink)
