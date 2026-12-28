class_name RCQueueBoard
extends Control
## The board on the BATTLE screen: how many are online, and for each tier how many are in its queue and its matches. The tier of the robot
## you're bringing is lit. Click a tier for your robots of it, and one of those to bring it instead. It leans like the cards beside it
## (build/mode_cards.gd), and so does everything on it. Its right side, and its rows', are off the screen.

signal picked(robot: String) ## Its key in the garage.

const LEAN := RCModeCards.LEAN
const WIDE := 430.0 + LEAN
const EDGE := 14.0 # between its left side and what's on it
const HEAD := 112.0
const ROW := 66.0
const GAP := 6.0
const QUEUED := 296.0 # the middle of each column, from the left edge
const PLAYING := 380.0
const ROBOT := 40.0 # how tall each of your robots is in the list

var news: RCNews:
	set(to):
		news = to
		queue_redraw()
var trying := true
var tier := 1: ## Your robot's.
	set(to):
		if to != tier:
			tier = to
			show_tier(to)
var _shown := 0 # whose robots are listed
var _over := 0 # the tier that's pointed at
var _over_robot := -1 # or which of the robots
var _first := 0 # the one at the top of the list
var _robots := {} # tier -> your robots of it: [key, name] each

func _init() -> void:
	custom_minimum_size.x = WIDE
	mouse_exited.connect(_point.bind(Vector2(-1, -1)))

static func _top(of_tier: int) -> float:
	return HEAD + (ROW + GAP) * (of_tier - 1)

func _robot_top(row: int) -> float:
	return _top(RCTiers.COUNT + 1) + 38.0 + (ROBOT + GAP) * row

## How many of your robots there's room for at once.
func _room() -> int:
	return maxi(floori((size.y - EDGE + GAP - _robot_top(0)) / (ROBOT + GAP)), 1)

## Its left edge, this far down.
func _left(y: float) -> float:
	return LEAN * (1.0 - y / maxf(size.y, 1.0))

func _listed() -> Array:
	return _robots.get(_shown, [])

## Has another look in the garage.
func look() -> void:
	_robots.clear()
	for key in RCGarage.keys():
		var ranking := 0
		var seat := false
		for row: Variant in RCGarage.parts_of(key):
			if row is Array and row.size() == 6 and RCTiers.is_kind(int(row[3])):
				var kind := RCTiers.settled(int(row[3]))
				ranking += RCTiers.rank(kind)
				seat = seat or RCTiers.part_of(kind) == RCGrid.Part.PILOT
		if seat:
			_robots.get_or_add(RCTiers.of_rank(ranking), []).append([key, RCGarage.name_of(key)])
	show_tier(tier)

func show_tier(which: int) -> void:
	_shown = which
	_first = 0
	var out := _listed().find_custom(func(robot: Array) -> bool: return robot[0] == RCGarage.current())
	if out >= _room():
		_first = out - _room() + 1
	queue_redraw()

# Whether that's on a row this far down, and this tall.
func _is_on(where: Vector2, y: float, tall: float) -> bool:
	var x := where.x - _left(where.y)
	return where.y >= y and where.y < y + tall and x >= EDGE

func _tier_at(where: Vector2) -> int:
	for one in range(1, RCTiers.COUNT + 1):
		if _is_on(where, _top(one), ROW):
			return one
	return 0

func _robot_at(where: Vector2) -> int:
	for row in mini(_room(), _listed().size() - _first):
		if _is_on(where, _robot_top(row), ROBOT):
			return _first + row
	return -1

func _point(at: Vector2) -> void:
	var over := _tier_at(at)
	var robot := _robot_at(at)
	if over == _over and robot == _over_robot:
		return
	_over = over
	_over_robot = robot
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if over or robot >= 0 else CURSOR_ARROW
	if over or robot >= 0:
		RCSound.menu("point")
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point(event.position)
		return
	var click := event as InputEventMouseButton
	if not click or not click.pressed:
		return
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			var on := _tier_at(click.position)
			var robot := _robot_at(click.position)
			if on:
				RCSound.menu("press")
				show_tier(on)
			elif robot >= 0:
				RCSound.menu("press")
				picked.emit(_listed()[robot][0])
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var by := -1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			_first = clampi(_first + by, 0, maxi(_listed().size() - _room(), 0))
			_point(click.position)
			queue_redraw()

# --- Drawing ---

## A strip of it, this far down and this tall, from this far in from its left side to off the screen.
func _strip(y: float, tall: float, inset: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(_left(y) + inset, y), Vector2(size.x, y), Vector2(size.x, y + tall), Vector2(_left(y + tall) + inset, y + tall)])

func _draw() -> void:
	RCUi.metal(self, _strip(0.0, size.y, 0.0), RCUi.FRAME.lightened(0.11), RCUi.FRAME.darkened(0.25))
	RCUi.lamp(self, Vector2(LEAN + 4, 0), Vector2(size.x, 0), RCUi.CYAN)
	var x := _left(40.0) + 30.0
	if news:
		var many := str(news.online)
		draw_circle(Vector2(x, 40), 6.0, Color(0.45, 0.95, 0.55))
		_write(many, Vector2(x + 18, 54), 40, Color.WHITE, 700)
		_write("PLAYER ONLINE" if news.online == 1 else "PLAYERS ONLINE", Vector2(x + 28 + RCUi.font(700).get_string_size(many, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x, 52), 19, RCInventory.QUIET, 700)
	else:
		draw_circle(Vector2(x, 40), 6.0, RCUi.AMBER if trying else RCUi.RED)
		_write("LOOKING FOR THE SERVER..." if trying else "CAN'T REACH THE SERVER", Vector2(x + 18, 47), 19, RCInventory.QUIET if trying else RCUi.RED, 700)
	x = _left(HEAD - 12)
	_middle("IN QUEUE", x + QUEUED, HEAD - 12, 14, RCInventory.QUIET)
	_middle("IN MATCH", x + PLAYING, HEAD - 12, 14, RCInventory.QUIET)
	for one in range(1, RCTiers.COUNT + 1):
		_draw_tier(one)
	_draw_robots()

func _draw_tier(one: int) -> void:
	var y := _top(one)
	var x := _left(y + ROW / 2.0)
	var colour := RCTiers.colour(one)
	var yours := one == tier
	var row := _strip(y, ROW, EDGE)
	draw_polygon(row, RCTopBar._shade(RCUi.RECESS.darkened(0.35), RCUi.RECESS)) # set into the metal
	var lit := Color(colour, 0.40 if yours else 0.22 if one == _over else 0.10)
	draw_polygon(row, PackedColorArray([lit, Color(colour, 0.03), Color(colour, 0.03), lit]))
	draw_line(row[0], row[1], Color(0, 0, 0, 0.7), 2.0, true)
	draw_line(row[3], row[2], Color(1, 1, 1, 0.12), 1.5, true)
	if yours or one == _shown:
		draw_polyline(row + PackedVector2Array([row[0]]), Color(colour, 1.0 if yours else 0.55), 2.0, true)
	var chip := _strip(y + 14, ROW - 28, 0.0) # as the inventory has
	for i in 4:
		chip[i].x = _left(chip[i].y) + (30.0 if i in [0, 3] else 78.0)
	draw_polygon(chip, RCTopBar._shade(colour.lightened(0.2), colour.darkened(0.18)))
	_middle("T%d" % one, x + 54, y + 41, 22, RCUi.INK)
	if yours:
		_write("YOUR ROBOT", Vector2(x + 96, y + 26), 12, colour, 700)
	if news:
		_write(news.says(one), Vector2(x + 96, y + (46 if yours else 39)), 16, Color(0.84, 0.88, 0.91), 600)
	for column: Array in [[QUEUED, news.queued(one) if news else -1], [PLAYING, news.playing(one) if news else -1]]:
		_middle(str(column[1]) if column[1] >= 0 else "-", x + column[0], y + 43, 28, Color.WHITE if column[1] > 0 else Color(RCInventory.QUIET, 0.6))

func _draw_robots() -> void:
	var robots := _listed()
	var y := _robot_top(0) - 14.0
	_write("YOUR T%d ROBOTS" % _shown, Vector2(_left(y) + EDGE + 6, y), 16, RCInventory.QUIET, 700)
	if not robots:
		draw_multiline_string(RCUi.font(500), Vector2(_left(y + 34) + EDGE + 6, y + 34), "You haven't got one yet. Better parts make a better tier of robot.", HORIZONTAL_ALIGNMENT_LEFT, WIDE - LEAN - 60, 16, 2, RCInventory.QUIET)
		return
	var shown := mini(_room(), robots.size() - _first)
	if robots.size() > _room(): # the wheel goes through them
		draw_string(RCUi.font(600), Vector2(_left(y) + WIDE - LEAN - EDGE - 126, y), "%d - %d of %d" % [_first + 1, _first + shown, robots.size()], HORIZONTAL_ALIGNMENT_RIGHT, 120, 14, RCInventory.QUIET)
	for row in shown:
		var robot: Array = robots[_first + row]
		var out: bool = robot[0] == RCGarage.current()
		var over := _first + row == _over_robot
		y = _robot_top(row)
		var strip := _strip(y, ROBOT, EDGE)
		var tint := 0.34 if out else 0.12 if over else 0.0
		RCUi.metal(self, strip, RCUi.FRAME.lightened(0.15).lerp(RCUi.CYAN, tint), RCUi.FRAME.darkened(0.1).lerp(RCUi.CYAN, tint * 0.6), 0.0)
		if out:
			RCUi.lamp(self, strip[0], strip[3], RCUi.CYAN)
		_write(robot[1], Vector2(_left(y + ROBOT / 2.0) + EDGE + 18, y + 26), 17, Color.WHITE if out or over else Color(0.80, 0.84, 0.87), 600)

func _write(what: String, at: Vector2, big: int, colour: Color, weight: int) -> void:
	draw_string(RCUi.font(weight), at, what, HORIZONTAL_ALIGNMENT_LEFT, -1, big, colour)

func _middle(what: String, x: float, y: float, big: int, colour: Color) -> void:
	draw_string(RCUi.font(700), Vector2(x - 60, y), what, HORIZONTAL_ALIGNMENT_CENTER, 120, big, colour)
