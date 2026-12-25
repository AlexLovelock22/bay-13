class_name RCQueueBoard
extends Control
## The board on the BATTLE screen: how many are online, and for each tier how many are in its queue and its matches. The tier of the robot
## you're bringing is lit. Click a tier for your robots of it, and one of those to bring it instead.

signal picked(robot: String) ## Its key in the garage.

const WIDE := 430.0
const HEAD := 112.0
const ROW := 66.0
const GAP := 6.0
const QUEUED := 296.0 # the middle of each column
const PLAYING := 382.0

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
var _robots := {} # tier -> your robots of it: [key, name, ranking] each
var _named := RCUi.text(16, RCInventory.QUIET, 700)
var _none := RCUi.text(16, RCInventory.QUIET, 500)
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()

func _init() -> void:
	custom_minimum_size.x = WIDE
	_named.position = Vector2(20, _top(RCTiers.COUNT + 1) + 8)
	add_child(_named)
	_none.position = Vector2(20, _top(RCTiers.COUNT + 1) + 42)
	_none.size.x = WIDE - 40
	_none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_none.text = "You haven't got one yet. Better parts make a better tier of robot."
	add_child(_none)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.position = Vector2(14, _top(RCTiers.COUNT + 1) + 38)
	add_child(_scroll)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	_scroll.add_child(_list)
	resized.connect(func() -> void: _scroll.size = Vector2(WIDE - 28, maxf(size.y - _scroll.position.y - 14, 0.0)))
	mouse_exited.connect(func() -> void:
		_over = 0
		queue_redraw())

static func _top(of_tier: int) -> float:
	return HEAD + (ROW + GAP) * (of_tier - 1)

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
			_robots.get_or_add(RCTiers.of_rank(ranking), []).append([key, RCGarage.name_of(key), ranking])
	show_tier(tier)

func show_tier(which: int) -> void:
	_shown = which
	for one in _list.get_children():
		_list.remove_child(one)
		one.queue_free()
	var robots: Array = _robots.get(which, [])
	_named.text = "YOUR T%d ROBOTS" % which
	_none.visible = robots.is_empty()
	_scroll.visible = not robots.is_empty()
	for robot: Array in robots:
		var button := RCSettings._button(_list, "   " + robot[1], picked.emit.bind(robot[0]))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.custom_minimum_size.y = 38
		RCSettings._paint(button, robot[0] == RCGarage.current())
	_scroll.scroll_vertical = 0
	queue_redraw()

func _tier_at(where: Vector2) -> int:
	for one in range(1, RCTiers.COUNT + 1):
		if Rect2(0, _top(one), size.x, ROW).has_point(where):
			return one
	return 0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _tier_at(event.position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if over else CURSOR_ARROW
			if over:
				RCSound.menu("point")
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var on := _tier_at(event.position)
		if on:
			RCSound.menu("press")
			show_tier(on)

func _draw() -> void:
	RCUi.plate(self, Rect2(Vector2.ZERO, size), Color(RCUi.RECESS, 0.82), RCUi.EDGE, 14)
	if news:
		var many := str(news.online)
		draw_circle(Vector2(30, 40), 6.0, Color(0.45, 0.95, 0.55))
		_write(many, Vector2(48, 54), 40, Color.WHITE, 700)
		_write("PLAYER ONLINE" if news.online == 1 else "PLAYERS ONLINE", Vector2(58 + RCUi.font(700).get_string_size(many, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x, 52), 19, RCInventory.QUIET, 700)
	else:
		draw_circle(Vector2(30, 40), 6.0, RCUi.AMBER if trying else RCUi.RED)
		_write("LOOKING FOR THE SERVER..." if trying else "CAN'T REACH THE SERVER", Vector2(48, 47), 19, RCInventory.QUIET if trying else RCUi.RED, 700)
	_middle("IN QUEUE", QUEUED, HEAD - 12, 14, RCInventory.QUIET)
	_middle("IN MATCH", PLAYING, HEAD - 12, 14, RCInventory.QUIET)
	for one in range(1, RCTiers.COUNT + 1):
		_draw_tier(one)

func _draw_tier(one: int) -> void:
	var y := _top(one)
	var colour := RCTiers.colour(one)
	var yours := one == tier
	var rect := Rect2(12, y, size.x - 24, ROW)
	RCUi.plate(self, rect, Color(colour, 0.20 if yours else 0.11 if one == _over else 0.05), colour if yours else Color(colour, 0.6) if one == _shown else Color(RCUi.EDGE, 0.7), 9)
	draw_rect(Rect2(12, y + 11, 5, ROW - 22), colour)
	_write("T%d" % one, Vector2(30, y + 43), 32, colour, 700)
	_write("YOUR ROBOT" if yours else "", Vector2(84, y + 26), 12, colour, 700)
	_write(news.says(one) if news else "", Vector2(84, y + (46 if yours else 39)), 16, Color(0.84, 0.88, 0.91), 600)
	for column: Array in [[QUEUED, news.queued(one) if news else -1], [PLAYING, news.playing(one) if news else -1]]:
		_middle(str(column[1]) if column[1] >= 0 else "-", column[0], y + 43, 28, Color.WHITE if column[1] > 0 else Color(RCInventory.QUIET, 0.6))

func _write(what: String, at: Vector2, big: int, colour: Color, weight: int) -> void:
	draw_string(RCUi.font(weight), at, what, HORIZONTAL_ALIGNMENT_LEFT, -1, big, colour)

func _middle(what: String, x: float, y: float, big: int, colour: Color) -> void:
	draw_string(RCUi.font(700), Vector2(x - 60, y), what, HORIZONTAL_ALIGNMENT_CENTER, 120, big, colour)
