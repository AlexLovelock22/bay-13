class_name RCTopBar
extends Control
## The way to everywhere, along the top of home. It's one piece of the bay's equipment: a rail right across, a housing hung from
## the middle of it with the tabs cut in, and BATTLE wedged into that. Every edge leans the same way, in towards the middle.

signal picked(tab: String)

const RAIL := 12.0
const DEEP := 52.0 # how far down the housing comes
const WEDGE := 92.0 # and BATTLE
const WIDE := 172.0 # each tab
const HALF := 146.0 # half of BATTLE, where it leaves the housing
const LEFT := ["garage", "inventory", "forge"] # from the outside in, and then from the middle out
const RIGHT := ["blueprints", "test", "friends"]
const TABS := ["garage", "inventory", "forge", "battle", "blueprints", "test", "friends", "settings"] # settings is only a gear by the game's name
const NAMES := { garage = "GARAGE", inventory = "INVENTORY", forge = "FORGE", blueprints = "BLUEPRINTS", battle = "BATTLE", test = "TEST AREA", friends = "FRIENDS" }
const CONTROLS := { garage = "garage", inventory = "inventory", forge = "forge", blueprints = "blueprints", battle = "multiplayer", test = "test_area", friends = "friends" }
const SWEEP := 7.0 # seconds between one glint across BATTLE and the next

const PURSE := 222.0 # how wide the money's housing is, and the one with your level and CPU in the other corner

var here := "garage" ## The one you're on.
var waiting := false ## In the queue for a match.
var cpu := 0: ## The robot that's out has this much.
	set(to):
		if cpu != to:
			cpu = to
			queue_redraw()
var asks := 0: ## How many people want to be friends.
	set(to):
		if asks != to:
			asks = to
			queue_redraw()
var coming := 1.0: ## 0 is out of sight above the screen.
	set(to):
		if coming != to:
			coming = to
			queue_redraw()
var tier := 1: ## Which tier of tech points it shows.
	set(to):
		if tier != to:
			tier = to
			_purse[0] = float(RCStash.points(to))
			_gain[0] = 0.0
			queue_redraw()
var _keyed := "" # the page its buttons were last worked out for
var _over := ""
var _down := ""
var _warm := {} # tab -> how lit up it is, 0 to 1
var _light := Vector2.ZERO # where the light along the bottom edge starts and ends
var _drop := 0.0 # BATTLE comes down a little when it's pointed at
var _time := 0.0
var _fps := 0
var _purse := [0.0, 0.0] # tech points and bolts as they're shown: they run up and down
var _gain := [0.0, 0.0] # each jumps as it changes
var _level := 0
var _rise := 0.0 # jumps as you go up a level
var _stash := -1
var _keys := {}
var _version := -1
var _wide_font: FontVariation
var _small_font: FontVariation

func _init() -> void:
	custom_minimum_size.y = WEDGE + 20.0
	for tab: String in TABS:
		_warm[tab] = 0.0
	_wide_font = _spaced(700, 1)
	_small_font = _spaced(600, 1)
	mouse_exited.connect(func() -> void: _over = "")

static func _spaced(weight: int, by: int) -> FontVariation:
	var made: FontVariation = RCUi.font(weight).duplicate()
	made.spacing_glyph = by
	return made

## It's been out of sight: everything's where it should be when it comes back, rather than on its way there.
func catch_up() -> void:
	_light = Vector2.ZERO
	_stash = -1
	_level = 0

# --- Where things are ---

## Which way a tab leans, and where it starts and ends along the housing's bottom edge.
func _place(tab: String) -> Vector2:
	var c := size.x / 2.0
	if tab in LEFT:
		var from := c - HALF - WIDE * (LEFT.size() - LEFT.find(tab))
		return Vector2(from, from + WIDE)
	if tab in RIGHT:
		var from := c + HALF + WIDE * RIGHT.find(tab)
		return Vector2(from, from + WIDE)
	return Vector2(c - HALF, c + HALF)

## Whether there's room for the purse beside the tabs, or it has to hang under them.
func purse_fits() -> bool:
	return has_room(size.x)

static func has_room(wide: float) -> bool:
	return wide / 2.0 - HALF - WIDE * 3.0 - DEEP > PURSE + 20.0

## Along an edge that's at x at the bottom of the housing: where it is at this height.
func _lean(x: float, y: float) -> float:
	return x + (y - DEEP) * (1.0 if x < size.x / 2.0 else -1.0)

# Where the game's name starts, under your level, or beside it if that's hung under the tabs.
func _named_at() -> float:
	return 26.0 if purse_fits() else PURSE + 66.0

## The gear's, by the game's name.
func gear() -> Rect2:
	return Rect2(_named_at() + 66.0, DEEP + 6.0, 82.0, 36.0)

func _shape(from: float, to: float, top: float, bottom: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(_lean(from, top), top), Vector2(_lean(to, top), top), Vector2(_lean(to, bottom), bottom), Vector2(_lean(from, bottom), bottom)])

func _tab_at(at: Vector2) -> String:
	if gear().has_point(at):
		return "settings"
	for tab: String in ["battle"] + LEFT + RIGHT:
		var place := _place(tab)
		if at.y >= 0.0 and at.y <= (WEDGE + 4.0 if tab == "battle" else DEEP) and at.x >= _lean(place.x, at.y) and at.x <= _lean(place.y, at.y):
			return tab
	return ""

func _has_point(at: Vector2) -> bool: # the rest of it lets you look round the bay
	return _tab_at(at) != ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _tab_at(event.position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = CURSOR_ARROW if over == here else CURSOR_POINTING_HAND
			if over and over != here:
				RCSound.menu("point")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var on := _tab_at(event.position)
		if event.pressed:
			_down = on
			if on and on != here:
				RCSound.menu("press")
		else:
			if on and on == _down and on != here:
				picked.emit(on)
			_down = ""
		queue_redraw()
		accept_event()

# On a controller LB and RB go to the pages either side of this one, and some have a button of their own (build/pad_menus.gd).
func _button_for(tab: String) -> String:
	var pages := RCPadMenus.PAGES
	var at := pages.find(here)
	if tab == here or at < 0:
		return ""
	for way: Array in [[1, JOY_BUTTON_RIGHT_SHOULDER], [-1, JOY_BUTTON_LEFT_SHOULDER]]:
		if tab == pages[posmod(at + way[0], pages.size())]:
			return RCPadIcons.of(way[1])
	return { inventory = RCPadIcons.of(JOY_BUTTON_Y), test = RCPadIcons.of(JOY_BUTTON_BACK), settings = RCPadIcons.of(JOY_BUTTON_START) }.get(tab, "")

# --- Moving ---

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_over = ""
		return
	_time += delta
	var moving: bool = fmod(_time, SWEEP) < 1.0 or _warm.battle > 0.0
	if _version != RCKeys.version or RCGamepad.used and _keyed != here:
		_version = RCKeys.version
		_keyed = here
		for tab: String in TABS:
			_keys[tab] = _button_for(tab) if RCGamepad.used else "ESC" if tab == "settings" else RCKeys.badge(CONTROLS[tab]) if CONTROLS.has(tab) else ""
		moving = true
	for tab: String in TABS:
		var to := float(tab == _over)
		if _warm[tab] != to:
			_warm[tab] = move_toward(_warm[tab], to, delta / (0.10 if to else 0.22))
			moving = true
	var drop := (6.0 if _over == "battle" else 0.0) - (4.0 if _down == "battle" else 0.0)
	if absf(_drop - drop) > 0.02:
		_drop = lerpf(_drop, drop, 1.0 - exp(-22.0 * delta))
		moving = true
	# The light runs along the edge to whatever's pointed at, and back to where you are.
	var light := _place(_over if _over and not _over in ["battle", "settings"] else here)
	if _light == Vector2.ZERO:
		_light = light
	if not _light.is_equal_approx(light):
		var ahead := 1.0 - exp(-24.0 * delta)
		var behind := 1.0 - exp(-13.0 * delta)
		_light = Vector2(lerpf(_light.x, light.x, ahead if light.x < _light.x else behind), lerpf(_light.y, light.y, ahead if light.y > _light.y else behind))
		moving = true
	if _stash != RCStash.version:
		RCStash.load_it()
		if _stash >= 0:
			for i in 2:
				_gain[i] = maxf(_gain[i], float(roundi(_purse[i]) != [RCStash.points(tier), RCStash.bolts][i]))
		else:
			_purse = [float(RCStash.points(tier)), float(RCStash.bolts)]
		_stash = RCStash.version
		if _level and RCLevels.level() > _level:
			_rise = 1.0
		_level = RCLevels.level()
		moving = true
	if _rise > 0.0:
		_rise = move_toward(_rise, 0.0, delta * 0.7)
		moving = true
	for i in 2:
		var amount: float = [RCStash.points(tier), RCStash.bolts][i]
		if _purse[i] != amount or _gain[i] > 0.0:
			_purse[i] = lerpf(_purse[i], amount, 1.0 - exp(-7.0 * delta)) if absf(_purse[i] - amount) > 0.6 else amount
			_gain[i] = move_toward(_gain[i], 0.0, delta * 2.0)
			moving = true
	if roundi(Engine.get_frames_per_second()) != _fps:
		_fps = roundi(Engine.get_frames_per_second())
		moving = true
	if moving:
		queue_redraw()

# --- Drawing ---

func _draw() -> void:
	if size.x < 1000.0: # it hasn't been laid out yet
		return
	if _light == Vector2.ZERO:
		_light = _place(here)
	var c := size.x / 2.0
	var end := HALF + WIDE * 3.0
	var arrived := 1.0 - pow(1.0 - clampf(coming / 0.7, 0.0, 1.0), 3.0)
	draw_set_transform(Vector2(0, -(DEEP + 20.0) * (1.0 - arrived)))
	# Shadows first, so it all hangs off the wall a little.
	draw_polygon(PackedVector2Array([Vector2(0, RAIL), Vector2(size.x, RAIL), Vector2(size.x, RAIL + 12), Vector2(0, RAIL + 12)]), _down_to(Color(0, 0, 0, 0.4)))
	draw_polygon(PackedVector2Array([Vector2(c - end, DEEP), Vector2(c + end, DEEP), Vector2(c + end - 14, DEEP + 16), Vector2(c - end + 14, DEEP + 16)]), _down_to(Color(0, 0, 0, 0.5)))
	# The rail.
	draw_rect(Rect2(0, 0, size.x, RAIL), RCUi.FRAME)
	draw_rect(Rect2(0, 0, size.x, 3), RCUi.FRAME.lightened(0.10))
	for side: float in [-1.0, 1.0]:
		var foot := c + side * (end + DEEP - RAIL)
		RCUi.hazard(self, Rect2(foot + (22.0 if side > 0.0 else -122.0), 4, 100, 4), 0.0, RCUi.HAZARD.darkened(0.15))
		for i in 5: # slots
			draw_rect(Rect2(foot + side * (150.0 + i * 13.0) - 4.0, 4, 8, 4), RCUi.RECESS)
	# The housing.
	var housing := _shape(c - end, c + end, 0.0, DEEP)
	housing[0] = Vector2(c - end - DEEP, 0)
	housing[1] = Vector2(c + end + DEEP, 0)
	RCUi.metal(self, housing, RCUi.FRAME.lightened(0.13), RCUi.FRAME.darkened(0.2), 0.0)
	for tab: String in LEFT + RIGHT:
		_draw_tab(tab)
	for x: float in [c - HALF - WIDE, c - HALF - WIDE * 2.0, c + HALF + WIDE, c + HALF + WIDE * 2.0]: # a groove between two tabs: a dark side and a lit one
		draw_line(Vector2(_lean(x, 9), 9), Vector2(_lean(x, DEEP - 6), DEEP - 6), RCUi.RECESS, 3.0, true)
		draw_line(Vector2(_lean(x, 9) + 2, 9), Vector2(_lean(x, DEEP - 6) + 2, DEEP - 6), Color(1, 1, 1, 0.10), 1.0, true)
	draw_polyline(PackedVector2Array([Vector2(0, RAIL), Vector2(c - end - DEEP + RAIL, RAIL), Vector2(c - end, DEEP), Vector2(c + end, DEEP), Vector2(c + end + DEEP - RAIL, RAIL), Vector2(size.x, RAIL)]), RCUi.EDGE, 2.0, true)
	_draw_light()
	_draw_ends()
	_draw_purse()
	_draw_level()
	_draw_battle(c)

static func _down_to(color: Color) -> PackedColorArray:
	return PackedColorArray([color, color, Color(color, 0), Color(color, 0)])

static func _shade(top: Color, bottom: Color) -> PackedColorArray:
	return PackedColorArray([top, top, bottom, bottom])

func _draw_tab(tab: String) -> void:
	var place := _place(tab)
	var warm: float = _warm[tab]
	var chosen := tab == here
	var lit := maxf(warm * 0.7, 1.0 if chosen else 0.0)
	if lit > 0.0:
		draw_polygon(_shape(place.x + 2, place.y - 2, 6.0, DEEP - 1.0), _shade(Color(RCUi.CYAN, 0.0), Color(RCUi.CYAN, 0.20 * lit)))
	var ink := Color(0.60, 0.65, 0.69).lerp(Color.WHITE, maxf(warm, 1.0 if chosen else 0.0))
	var says: String = NAMES[tab]
	var key: String = _keys.get(tab, "")
	var long := _wide_font.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var cap := RCUi.cap_width(key)
	var all := 27.0 + long + (cap + 9.0 if key else 0.0)
	var x := _lean((place.x + place.y) / 2.0, 31.0) - all / 2.0 - (3.0 if place.x < size.x / 2.0 else -3.0)
	var y := 31.0 + (1.0 if _down == tab and not chosen else 0.0)
	_icon(tab, Vector2(x + 9, y), ink.lerp(RCUi.CYAN, lit))
	draw_string(_wide_font, Vector2(x + 27, y + 5.5), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
	if key:
		RCUi.key_cap(self, key, Vector2(x + 27 + long + 9, y), Color(ink, 0.65))
	if tab == "friends" and asks:
		var at := Vector2(_lean(place.y, 14.0) - 14.0, 15.0)
		draw_circle(at, 9.5, RCUi.AMBER, true, -1.0, true)
		draw_string(RCUi.font(700), at + Vector2(-9, 5), str(asks) if asks < 10 else "9+", HORIZONTAL_ALIGNMENT_CENTER, 18, 13, RCUi.INK)

## Small ones, all in the same thin line.
func _icon(tab: String, at: Vector2, color: Color) -> void:
	match tab:
		"garage": # the bay's door
			draw_polyline(PackedVector2Array([at + Vector2(-8, 7), at + Vector2(-8, -3), at + Vector2(-4, -7), at + Vector2(4, -7), at + Vector2(8, -3), at + Vector2(8, 7)]), color, 1.6, true)
			for i in 3:
				draw_line(at + Vector2(-4.5, -1.5 + i * 4), at + Vector2(4.5, -1.5 + i * 4), color, 1.5, true)
		"inventory": # a cube
			var ring := PackedVector2Array()
			for i in 7:
				ring.append(at + Vector2.UP.rotated(i * TAU / 6.0) * 8.5)
			draw_polyline(ring, color, 1.6, true)
			for i: int in [1, 3, 5]:
				draw_line(at, ring[i], color, 1.5, true)
		"forge": # the press
			draw_polyline(PackedVector2Array([at + Vector2(-8, 7), at + Vector2(-8, -7), at + Vector2(8, -7), at + Vector2(8, 7)]), color, 1.6, true)
			draw_line(at + Vector2(0, -7), at + Vector2(0, -2), color, 2.4, true)
			draw_rect(Rect2(at.x - 5, at.y - 2.5, 10, 3.6), color)
			draw_line(at + Vector2(-10, 7), at + Vector2(10, 7), color, 1.8, true)
		"blueprints": # things wired together
			for to: Vector2 in [Vector2(6, -6), Vector2(6, 6)]:
				draw_line(at + Vector2(-5, 0), at + to, color, 1.4, true)
				draw_circle(at + to, 2.9, color, true, -1.0, true)
			draw_arc(at + Vector2(-5, 0), 3.4, 0, TAU, 16, color, 1.7, true)
		"test": # a flag on a slope
			draw_line(at + Vector2(-4, 6), at + Vector2(-4, -8), color, 1.6, true)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-3, -8), at + Vector2(7, -4.5), at + Vector2(-3, -1)]), color)
			draw_polyline(PackedVector2Array([at + Vector2(-9, 7), at + Vector2(1, 7), at + Vector2(8, 2.5)]), color, 1.6, true)
		"friends": # two people, one behind the other
			for one: Array in [[Vector2(4, -1), 0.6], [Vector2(-3, 0), 1.0]]:
				var ink := Color(color, color.a * one[1])
				draw_circle(at + one[0] + Vector2(0, -4), 3.0, ink, true, -1.0, true)
				draw_arc(at + one[0] + Vector2(0, 7), 5.2, PI, TAU, 14, ink, 1.8, true)
		"settings": # a gear
			draw_arc(at, 5.2, 0, TAU, 24, color, 2.4, true)
			for i in 8:
				var way := Vector2.UP.rotated(i * TAU / 8.0)
				draw_line(at + way * 6.0, at + way * 9.0, color, 2.6, true)

## A strip of light in the housing's bottom edge, shining on what's below.
func _draw_light() -> void:
	var from := _light.x + 9.0
	var to := _light.y - 9.0
	draw_polygon(PackedVector2Array([Vector2(from, DEEP), Vector2(to, DEEP), Vector2(to + 16, DEEP + 20), Vector2(from - 16, DEEP + 20)]), _down_to(Color(RCUi.CYAN, 0.24)))
	draw_line(Vector2(from, DEEP), Vector2(to, DEEP), Color(RCUi.CYAN, 0.35), 7.0, true)
	draw_line(Vector2(from, DEEP), Vector2(to, DEEP), RCUi.CYAN.lightened(0.45), 2.5, true)

## What you've got to spend, in a housing of its own in the corner.
func _draw_purse() -> void:
	var y := 0.0 if purse_fits() else DEEP + 4.0
	var x := size.x - PURSE
	var low := y + 45.0
	var shape := PackedVector2Array([Vector2(x - 45, y), Vector2(size.x, y), Vector2(size.x, low), Vector2(x, low)])
	draw_polygon(PackedVector2Array([Vector2(x, low), Vector2(size.x, low), Vector2(size.x, low + 13), Vector2(x + 12, low + 13)]), _down_to(Color(0, 0, 0, 0.5)))
	RCUi.metal(self, shape, RCUi.FRAME.lightened(0.13), RCUi.FRAME.darkened(0.2), 0.0)
	draw_polyline(PackedVector2Array([shape[0], shape[3], shape[2]]), RCUi.EDGE, 2.0, true)
	for i in 2:
		var at := Vector2(x + [10.0, 116.0][i], y + 23.0)
		RCCoin.draw(self, i, at, 13.0 + 3.0 * _gain[i], 1.0 + _gain[i], tier)
		draw_string(RCUi.font(700), at + Vector2(20, 2), RCCoin.spaced(roundi(_purse[i])), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		draw_string(RCUi.font(600), at + Vector2(20, 14), ["T%d POINTS" % tier, "CORES"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.62, 0.68, 0.72))

## Your level and how far it is to the next, and how much of the CPU it gives you is on the robot that's out. The purse's twin, in the other corner.
func _draw_level() -> void:
	var y := 0.0 if purse_fits() else DEEP + 4.0
	var low := y + 45.0
	var shape := PackedVector2Array([Vector2(0, y), Vector2(PURSE + 45, y), Vector2(PURSE, low), Vector2(0, low)])
	draw_polygon(PackedVector2Array([Vector2(0, low), Vector2(PURSE, low), Vector2(PURSE - 12, low + 13), Vector2(0, low + 13)]), _down_to(Color(0, 0, 0, 0.5)))
	RCUi.metal(self, shape, RCUi.FRAME.lightened(0.13), RCUi.FRAME.darkened(0.2), 0.0)
	draw_polyline(PackedVector2Array([shape[1], shape[2], shape[3]]), RCUi.EDGE, 2.0, true)
	var now := RCLevels.at(RCStash.climbed)
	var most := RCLevels.cpu(now.x)
	var takes := RCLevels.takes(now.x)
	for one: Array in [[str(now.x), "LEVEL", 22.0, 54.0, float(now.y) / takes if takes else 1.0, RCUi.AMBER, Color.WHITE.lerp(RCUi.AMBER, _rise)],
		["%d / %d" % [cpu, most], "CPU", 98.0, 112.0, minf(float(cpu) / most, 1.0), RCUi.RED if cpu > most else RCUi.AMBER if cpu > most * 0.9 else RCUi.CYAN, RCUi.RED if cpu > most else Color.WHITE]]:
		var x: float = one[2]
		draw_string(RCUi.font(700), Vector2(x, y + 21), one[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, one[6])
		draw_string(RCUi.font(600), Vector2(x, y + 32), one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.62, 0.68, 0.72))
		draw_rect(Rect2(x, y + 36, one[3], 3), RCUi.RECESS)
		draw_rect(Rect2(x, y + 36, one[3] * one[4], 3), one[5])

## The game's name painted under one end of the rail, and how fast it's running if they want to know.
func _draw_ends() -> void:
	for one: Array in [["BAY 13", _named_at(), HORIZONTAL_ALIGNMENT_LEFT, Color(0.90, 0.92, 0.93), 17], ["%d FPS" % _fps, _named_at() + 158.0, HORIZONTAL_ALIGNMENT_LEFT, Color(0.70, 0.76, 0.80), 13]]:
		if one[0].ends_with("FPS") and not RCSettings.value("fps"):
			continue
		var at := Vector2(one[1], DEEP + 28.0)
		draw_string_outline(_wide_font, at, one[0], one[2], 200, one[4], 5, Color(0, 0, 0, 0.55))
		draw_string(_wide_font, at, one[0], one[2], 200, one[4], one[3])
	var box := gear()
	var ink := Color(0.70, 0.76, 0.80).lerp(Color.WHITE, _warm.settings)
	var middle := Vector2(box.position.x + 18.0, box.get_center().y + float(_down == "settings"))
	draw_circle(middle, 13.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	_icon("settings", middle, ink.lerp(RCUi.CYAN, _warm.settings * 0.7))
	RCUi.key_cap(self, _keys.get("settings", ""), middle + Vector2(20, 0), Color(ink, 0.75))

func _draw_battle(c: float) -> void:
	# It comes in after the rest, a little too far, and settles.
	var late := clampf((coming - 0.45) / 0.55, 0.0, 1.0) - 1.0
	var landed := 1.0 + late * late * (2.6 * late + 1.6)
	var warm: float = _warm.battle
	draw_set_transform(Vector2(0, _drop - (WEDGE + 30.0) * (1.0 - landed)))
	var frame := _shape(c - HALF, c + HALF, -30.0, WEDGE)
	draw_polygon(PackedVector2Array([frame[3], frame[2], frame[2] + Vector2(-14, 16), frame[3] + Vector2(14, 16)]), _down_to(Color(0, 0, 0, 0.55)))
	RCUi.metal(self, frame, RCUi.FRAME.lightened(0.24), RCUi.FRAME.darkened(0.05), 0.0)
	draw_polyline(PackedVector2Array([frame[0], frame[3], frame[2], frame[1]]), RCUi.EDGE.lightened(0.12), 2.0, true)
	# What's set into it.
	var inset := _shape(c - HALF + 14.0, c + HALF - 14.0, 9.0, WEDGE - 10.0)
	var top := Color(1.0, 0.78, 0.26).lerp(Color(1.0, 0.86, 0.45), warm)
	var bottom := Color(0.86, 0.52, 0.06).lerp(Color(1.0, 0.64, 0.12), warm)
	draw_polygon(inset, _shade(top, bottom))
	for side: float in [-1.0, 1.0]: # stripes at each end, fading out towards the name
		for i in 7:
			var x := c + side * (HALF - 26.0 - i * 9.0)
			draw_line(Vector2(_lean(x, 10.0), 10.0), Vector2(_lean(x, WEDGE - 11.0), WEDGE - 11.0), Color(RCUi.INK, 0.15 * (1.0 - i / 7.0)), 3.0, true)
	draw_polyline(PackedVector2Array([inset[0], inset[1], inset[2], inset[3], inset[0]]), Color(0.45, 0.25, 0.02), 1.5, true)
	draw_line(inset[0] + Vector2(4, 1.5), inset[1] + Vector2(-4, 1.5), Color(1, 0.96, 0.8, 0.75), 1.5, true)
	for side: float in [-1.0, 1.0]: # arrows either side, that run in when it's pointed at
		for i in 3:
			var run := fmod(i + _time * 3.2 * float(warm > 0.0), 3.0)
			var tip := Vector2(c + side * (116.0 - run * 12.0), 40.0)
			var strong := (0.13 + 0.40 * warm) * sin(PI * (run + 0.5) / 3.5)
			draw_polyline(PackedVector2Array([tip + Vector2(side * 9, -11), tip, tip + Vector2(side * 9, 11)]), Color(RCUi.INK, strong), 4.5, true)
	var glint := fmod(_time, SWEEP) / 0.8
	if glint < 1.0:
		var x := lerpf(c - HALF - 60.0, c + HALF + 60.0, glint)
		var strip := PackedVector2Array([Vector2(x + 18, 0), Vector2(x + 58, 0), Vector2(x - 38, WEDGE), Vector2(x - 78, WEDGE)])
		for part in Geometry2D.intersect_polygons(strip, inset):
			if RCUi.area(part) > 1.0:
				draw_colored_polygon(part, Color(1, 1, 1, 0.30))
	draw_line(inset[3] + Vector2(3, -2), inset[2] + Vector2(-3, -2), Color(1, 0.93, 0.7, 0.65), 1.5, true)
	draw_line(frame[3] + Vector2(8, -3.5), frame[2] + Vector2(-8, -3.5), Color(RCUi.AMBER, 0.35 + 0.65 * warm), 3.0, true)
	var says := "IN THE QUEUE" if waiting else "BATTLE"
	var big := 22 if waiting else 32
	draw_string(_wide_font, Vector2(c - 120, 49 if not waiting else 45), says, HORIZONTAL_ALIGNMENT_CENTER, 241, big, RCUi.INK)
	var under := "6 V 6"
	var key: String = _keys.get("battle", "")
	var cap := RCUi.cap_width(key)
	var long := _small_font.get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var from := c - (long + cap + (9.0 if key else 0.0)) / 2.0
	draw_string(_small_font, Vector2(from, 70), under, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(RCUi.INK, 0.8))
	if key:
		RCUi.key_cap(self, key, Vector2(from + long + 9, 65.5), Color(RCUi.INK, 0.85))
	draw_set_transform(Vector2.ZERO)
