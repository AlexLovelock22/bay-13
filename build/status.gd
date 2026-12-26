class_name RCStatus
extends Control
## How your robot's doing, bottom left while you drive it. The bricks are how whole it is, with what it's just lost in red,
## and under them are its name and tier.

const PLACE := Vector2(70, -68) # the middle of the portrait, from the bottom left corner, on a screen 1080 tall
const ROUND := 44.0 # how big it is
const BAR := Vector2(54, 384) # where the bricks start and end, along the bottom
const BRICKS := 8
const LEAN := 10.0 # how much further along their tops are
const GAP := 5.0 # between them
const BAD := 0.3 # it warns you below this much
const LINGER := 0.45 # seconds what you've lost stays before it drains away
const GAIN := 1.6 # and how long what you've got back is written up for
const WHITE := Color(0.93, 0.94, 0.95)
const INK := Color(0.05, 0.055, 0.065) # on the plate
const MENDED := Color(0.45, 0.95, 0.62)
const LOST := Color(1.0, 0.10, 0.08)

static var _portraits := {} # kind (RCTiers.shape) -> its picture

var drive: RCDrive
var _robot: RCRobot
var _strip := Control.new()
var _face := Control.new()
var _part: int = RCGrid.Part.PILOT # the one in the portrait
var _named := ""
var _tier := 1
var _whole := 1.0
var _was := 1.0 # where the red reaches to
var _wait := 0.0
var _gain := 0.0
var _gained := 0.0 # seconds since the last of it
var _knock := 0.0 # fades from 1 after losing something
var _time := 0.0
var _drawn := []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_strip.draw.connect(_draw_strip)
	_face.draw.connect(_draw_face)
	for part: Control in [_strip, _face]:
		part.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(part)

func _process(delta: float) -> void:
	visible = drive.active and drive.robot != null and not drive.sky and not drive.is_watching()
	if not visible:
		_robot = null
		return
	if drive.robot != _robot:
		_robot = drive.robot
		_whole = _robot.wholeness()
		_was = _whole
		_gain = 0.0
		_knock = 0.0
		_named = drive.robot_name().to_upper()
		_tier = _robot.design.tier()
		var armed := _robot.design.weapon_type()
		_part = RCGrid.Part.PILOT
		for weapon: RCGrid.Block in _robot.design.weapons.values():
			if weapon.type == armed:
				_part = RCTiers.shape(weapon.kind)
				break
		_take_portrait(_part)
	_time += delta
	var now := _robot.wholeness()
	if now < _whole:
		_knock = 1.0
		_wait = LINGER
		_gain = 0.0
		if now < BAD and _whole >= BAD:
			RCSound.play("match_low", RCSound.BAY, 0.6)
	elif now > _whole:
		_gain = now - _whole + (_gain if _gained < GAIN else 0.0)
		_gained = 0.0
	_whole = now
	_gained += delta
	_wait -= delta
	if _wait <= 0.0:
		_was = move_toward(_was, _whole, delta * 0.9)
	_was = maxf(_was, _whole)
	_knock = maxf(_knock - delta * 3.0, 0.0)
	var s := size.y / 1080.0
	for part: Control in [_strip, _face]:
		part.position = Vector2(PLACE.x * s, size.y + PLACE.y * s)
		part.scale = Vector2.ONE * s
	var showing := [_whole, _was, _knock, _gain if _gained < GAIN else 0.0, _gained if _gain and _gained < GAIN else 0.0, _pulse()]
	if showing != _drawn:
		_drawn = showing
		_strip.queue_redraw()
		_face.queue_redraw()

func _pulse() -> float:
	return snappedf(0.5 + 0.5 * sin(_time * 9.0), 0.1) if _whole < BAD else 0.0

func _draw_strip() -> void:
	if not _robot:
		return
	_frame()
	# The number, on a plate of armour.
	var white := WHITE.lerp(LOST, maxf(_pulse() * 0.8, _knock * 0.35))
	_shade([Vector2(20, -39), Vector2(128, -39), Vector2(148, -17), Vector2(20, -17)], white, white.darkened(0.18))
	var number := "%d%%" % clampi(floori(_whole * 100.0), 1, 100) # 100 is only for a robot with nothing wrong with it
	_strip.draw_string(RCUi.font(700, 100), Vector2(52, -20), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	_heart(Vector2(52 + RCUi.font(700, 100).get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 15, -28))
	if _gain and _gained < GAIN:
		var seen := clampf((GAIN - _gained) / 0.4, 0.0, 1.0)
		RCUi.say(_strip, "+%d%%" % maxi(roundi(_gain * 100.0), 1), Vector2(156, -22), 16, Color(MENDED, seen), HORIZONTAL_ALIGNMENT_LEFT, 700)
	# The bricks. Whatever's just gone is red, and whatever's just come back is green.
	var back := _gain * clampf((GAIN - _gained) / GAIN, 0.0, 1.0)
	for i in BRICKS:
		_brick(i, 0.0, 1.0, Color(0.62, 0.68, 0.75, 0.15))
		_brick(i, _whole, _was, LOST)
		_brick(i, 0.0, _whole, white)
		if back > 0.0:
			_brick(i, _whole - _gain, _whole, Color(MENDED, clampf((GAIN - _gained) / 0.8, 0.0, 1.0)))

# What's behind it all: a dark channel for the bricks with a steel bracket on its far end, and a tab for the robot's name and tier.
func _frame() -> void:
	var dark := Color(0.035, 0.042, 0.052, 0.92)
	var end := BAR.y + LEAN + 8.0
	_shade([Vector2(0, -17), Vector2(end, -17), Vector2(end + 6, -11), Vector2(end - 9, 17), Vector2(0, 17)], dark, Color(0.012, 0.015, 0.02, 0.92))
	var steel := Color(0.62, 0.66, 0.70)
	var dull := Color(0.30, 0.33, 0.36)
	_strip.draw_polyline_colors([Vector2(168, -17), Vector2(end - 96, -17), Vector2(end - 90, -21), Vector2(end + 2, -21), Vector2(end + 10, -12), Vector2(end - 6, 20), Vector2(end - 70, 20), Vector2(end - 76, 17)],
		[Color(dull, 0.0), dull, steel, steel, steel, dull, dull, Color(dull, 0.4)], 2.0, true)
	# As wide as the name.
	var font := RCUi.font(600, 100)
	var long := 52.0 + font.get_string_size(_named, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 14.0
	var tier := "TIER %d" % _tier
	var last := long + 14.0 + RCUi.font(600, 88).get_string_size(tier, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0
	_shade([Vector2(long, 17), Vector2(last + 9, 17), Vector2(last - 3, 36), Vector2(long - 12, 36)], Color(0.24, 0.27, 0.30, 0.92), Color(0.15, 0.17, 0.19, 0.92))
	_shade([Vector2(20, 17), Vector2(long + 9, 17), Vector2(long - 3, 36), Vector2(20, 36)], Color(0.07, 0.08, 0.095, 0.95), Color(0.035, 0.04, 0.05, 0.95))
	_strip.draw_string(font, Vector2(52, 31), _named, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, WHITE)
	_strip.draw_string(RCUi.font(600, 88), Vector2(long + 13, 31), tier, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RCTiers.colour(_tier))

# As much of a brick as is between two shares of the robot's health.
func _brick(i: int, from: float, to: float, color: Color) -> void:
	from = clampf(from * BRICKS - i, 0.0, 1.0)
	to = clampf(to * BRICKS - i, 0.0, 1.0)
	if to - from < 0.01:
		return
	var step := (BAR.y - BAR.x + GAP) / BRICKS
	var a := BAR.x + i * step + from * (step - GAP)
	var b := BAR.x + i * step + to * (step - GAP)
	_shade([Vector2(a + LEAN, -11), Vector2(b + LEAN, -11), Vector2(b, 11), Vector2(a, 11)], color, Color(color.darkened(0.26), color.a))

func _heart(at: Vector2) -> void:
	var points := PackedVector2Array()
	for i in 28:
		var t := i * TAU / 28.0
		points.append(at + Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) * 0.42)
	_strip.draw_colored_polygon(points, INK)
	points.append(points[0])
	_strip.draw_polyline(points, INK, 1.0, true)

# From one colour at the top to another at the bottom, with a soft line round it: its slanted edges would be jagged without.
func _shade(points: PackedVector2Array, top: Color, bottom: Color) -> void:
	var high := points[0].y
	var low := high
	for point in points:
		high = minf(high, point.y)
		low = maxf(low, point.y)
	points.append(points[0])
	var colors := PackedColorArray()
	for point in points:
		colors.append(top.lerp(bottom, (point.y - high) / (low - high)))
	_strip.draw_polygon(points.slice(0, -1), colors.slice(0, -1))
	if top.a >= 1.0:
		_strip.draw_polyline_colors(points, colors, 1.0, true)

func _draw_face() -> void:
	if not _robot:
		return
	_face.draw_circle(Vector2(0, 2), ROUND + 5.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	var points := PackedVector2Array()
	var places := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 64:
		var way := Vector2.UP.rotated(i * TAU / 64.0)
		points.append(way * ROUND)
		places.append(way * 0.5 + Vector2(0.5, 0.5))
		colors.append(Color(0.34, 0.37, 0.41).lerp(Color(0.06, 0.07, 0.085), way.y * 0.5 + 0.5)) # lit from above
	_face.draw_polygon(points, colors)
	var picture: Texture2D = _portraits.get(_part)
	if picture and picture.get_width() > 0:
		_face.draw_colored_polygon(points, Color.WHITE, places, picture)
	var hot := maxf(_knock, _pulse())
	_face.draw_arc(Vector2.ZERO, ROUND, 0, TAU, 72, Color(0.02, 0.025, 0.03), 5.0, true)
	points.append(points[0])
	var ring := PackedColorArray()
	for i in points.size():
		points[i] *= (ROUND + 1.5) / ROUND
		ring.append(WHITE.lerp(Color(0.42, 0.46, 0.50), clampf(points[i].y / ROUND * 0.5 + 0.5, 0.0, 1.0)).lerp(LOST, hot))
	_face.draw_polyline_colors(points, ring, 2.5, true)
	for from: float in [-2.05, 1.15]: # worn yellow, at the top and bottom
		for i in 3:
			_face.draw_arc(Vector2.ZERO, ROUND + 5.5, from + i * 0.31, from + i * 0.31 + 0.26, 10, RCUi.AMBER.lerp(LOST, hot), 3.0, true)

func _take_portrait(part: int) -> void:
	if _portraits.has(part):
		return
	var picture := ImageTexture.new()
	_portraits[part] = picture
	var models := Node3D.new()
	var bounds := RCInventory.pieces(part, models)
	var studio := RCInventory.studio(Vector2i(256, 256), bounds, Vector3(-1.0, 0.35, 0.75), 2.0) # facing right
	studio.add_child(models)
	add_child(studio)
	await RCInventory.take(studio, picture)
	_face.queue_redraw()
