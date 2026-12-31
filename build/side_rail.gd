class_name RCSideRail
extends Control
## The way to everywhere from home, down the left side of all its pages: your level, the pages, today's challenges and the settings. What you've got to spend, and the
## CPU the robot that's out has, are in the other corner.

signal picked(tab: String)

const WIDE := 104.0
const DARK := Color("1c2024")
const LAMP := Color("ffc872")
const QUIET := Color("98a2a9")
const PAGES := ["garage", "inventory", "forge", "blueprints", "test", "friends"]
const NAMES := { garage = "Garage", inventory = "Inventory", forge = "Forge", blueprints = "Blueprints", test = "Test area", friends = "Friends", challenges = "Challenges", settings = "Settings" }
const CONTROLS := { garage = "garage", inventory = "inventory", forge = "forge", blueprints = "blueprints", battle = "multiplayer", test = "test_area", friends = "friends" }
const TOP := 178.0
const TALL := 78.0
const APART := 92.0
const CHALLENGES := 756.0

var here := "garage" ## The page it's over.
var with_cpu := true ## Only the garage needs it here.
var asks := 0 ## How many people want to be friends.
var cpu := 0 ## The robot that's out has this much.
var tier := 1: ## Which tier of tech points it shows.
	set(to):
		if tier != to:
			tier = to
			_purse[0] = float(RCStash.points(to))
var coming := 1.0 ## 0 is out of sight.
var is_out := false ## The challenges are.
var _over := ""
var _down := ""
var _warm := {} # tab -> how lit up it is
var _purse := [0.0, 0.0] # tech points and cores as they're shown: they run up and down
var _gain := [0.0, 0.0] # each jumps as it changes
var _stash := -1
var _level := 0
var _rise := 0.0 # jumps as you go up a level
var _keys := {}
var _version := -1
var _keyed := "" # the page those are from
var _lamp := -1.0 # how far down the light is that shows where you are
var _cpu_in := 1.0
var _drawn := []

func _init() -> void:
	for tab in tabs():
		_warm[tab] = 0.0
	mouse_exited.connect(func() -> void: _over = "")

static func tabs() -> Array:
	return PAGES + ["challenges", "settings"]

## Everything's where it should be when it comes back, rather than on its way there.
func catch_up() -> void:
	_stash = -1
	_level = 0

## Takes over from another without anyone seeing.
func take_from(other: RCSideRail) -> void:
	_purse = other._purse.duplicate()
	_gain = other._gain.duplicate()
	_stash = other._stash
	_level = other._level
	_lamp = other._lamp
	_cpu_in = other._cpu_in
	_warm = other._warm.duplicate()
	asks = other.asks
	cpu = other.cpu
	tier = other.tier
	coming = 1.0

func place(tab: String) -> Rect2:
	match tab:
		"challenges": return Rect2(0, CHALLENGES, WIDE, 92)
		"settings": return Rect2(0, size.y - 100.0, WIDE, 78)
	return Rect2(0, TOP + APART * PAGES.find(tab), WIDE, TALL)

func purse() -> Rect2:
	return Rect2(size.x - 440.0, 30, 416, 56)

func _tab_at(at: Vector2) -> String:
	for tab: String in tabs():
		if place(tab).has_point(at) and (tab != "challenges" or RCChallenges.today):
			return tab
	return ""

func _has_point(at: Vector2) -> bool: # the rest of it lets you look round the bay
	return at.x <= WIDE

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _tab_at(event.position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if over and over != here else CURSOR_ARROW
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
		accept_event()

# On a controller LB and RB go to the pages either side, and some have a button of their own (build/pad_menus.gd).
func _button_for(tab: String) -> String:
	var pages: Array = RCPadMenus.PAGES
	var at := pages.find(here)
	return { pages[posmod(at + 1, pages.size())]: RCPadIcons.of(JOY_BUTTON_RIGHT_SHOULDER), pages[posmod(at - 1, pages.size())]: RCPadIcons.of(JOY_BUTTON_LEFT_SHOULDER),
		"test": RCPadIcons.of(JOY_BUTTON_BACK), "settings": RCPadIcons.of(JOY_BUTTON_START) }.get(tab, "")

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_over = ""
		return
	if _version != RCKeys.version or _keyed != here:
		_version = RCKeys.version
		_keyed = here
		for tab: String in tabs():
			_keys[tab] = _button_for(tab) if RCGamepad.used else "ESC" if tab == "settings" else RCKeys.badge(CONTROLS[tab]) if CONTROLS.has(tab) else ""
	for tab: String in tabs():
		_warm[tab] = move_toward(_warm[tab], float(tab == _over), delta / (0.13 if tab == _over else 0.2))
	var lamp := place(here).position.y
	_lamp = lamp if _lamp < 0.0 or absf(_lamp - lamp) < 0.5 else lerpf(_lamp, lamp, 1.0 - exp(-15.0 * delta))
	_cpu_in = move_toward(_cpu_in, float(with_cpu), delta / 0.2)
	if _stash != RCStash.version:
		RCStash.load_it()
		var now := [RCStash.points(tier), RCStash.bolts]
		for i in 2:
			if _stash < 0:
				_purse[i] = float(now[i])
			else:
				_gain[i] = maxf(_gain[i], float(roundi(_purse[i]) != now[i]))
		_stash = RCStash.version
		if _level and RCLevels.level() > _level:
			_rise = 1.0
		_level = RCLevels.level()
	_rise = move_toward(_rise, 0.0, delta * 0.7)
	for i in 2:
		var amount: float = [RCStash.points(tier), RCStash.bolts][i]
		_purse[i] = lerpf(_purse[i], amount, 1.0 - exp(-7.0 * delta)) if absf(_purse[i] - amount) > 0.6 else amount
		_gain[i] = move_toward(_gain[i], 0.0, delta * 2.0)
	# Only drawn again when it'd look different.
	var looks := [size, here, _lamp, _cpu_in, coming, _down, asks, cpu, tier, is_out, _rise, _version, RCStash.climbed, RCChallenges.version, roundi(Engine.get_frames_per_second()) if RCSettings.value("fps") else -1] + _warm.values() + _purse + _gain
	if looks != _drawn:
		_drawn = looks
		queue_redraw()

func _draw() -> void:
	var late := 1.0 - coming
	draw_set_transform(Vector2(-(WIDE + 24.0) * late * late * late, 0))
	draw_polygon(PackedVector2Array([Vector2(WIDE, 0), Vector2(WIDE + 24, 0), Vector2(WIDE + 24, size.y), Vector2(WIDE, size.y)]), PackedColorArray([Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.45)]))
	draw_polygon(PackedVector2Array([Vector2(-60, 0), Vector2(WIDE, 0), Vector2(WIDE, size.y), Vector2(-60, size.y)]), PackedColorArray([Color("14171a"), DARK, DARK, Color("14171a")]))
	_draw_level()
	draw_rect(Rect2(0, _lamp + 12, 5, TALL - 24), LAMP)
	for tab: String in PAGES:
		_draw_tab(tab)
	if RCChallenges.today:
		_draw_challenges()
	_draw_tab("settings")
	if RCSettings.value("fps"):
		draw_string(RCUi.font(600), Vector2(0, size.y - 12), "%d FPS" % roundi(Engine.get_frames_per_second()), HORIZONTAL_ALIGNMENT_CENTER, WIDE, 13, QUIET)
	draw_set_transform(Vector2(0, -110.0 * late * late * late))
	_draw_purse()
	draw_set_transform(Vector2.ZERO)

func _draw_level() -> void:
	var now := RCLevels.at(RCStash.climbed)
	var takes := RCLevels.takes(now.x)
	var at := Vector2(WIDE / 2.0, 66)
	RCIcons.ring(self, at, 31.0 + 3.0 * _rise, float(now.y) / takes if takes else 1.0, Color("8fdcff").lerp(LAMP, _rise), 3.5)
	draw_string(RCUi.font(650), at + Vector2(-40, 9), str(now.x), HORIZONTAL_ALIGNMENT_CENTER, 80, 26, Color.WHITE.lerp(LAMP, _rise))

func _draw_tab(tab: String) -> void:
	var on := place(tab)
	var warm: float = _warm[tab]
	var chosen := tab == here
	var ink := QUIET.lerp(Color.WHITE, 1.0 if chosen else warm)
	var middle := on.get_center() + Vector2(0, float(_down == tab and not chosen))
	RCIcons.draw(self, "gear" if tab == "settings" else tab, middle, 36.0, ink)
	if RCGamepad.used and _keys.get(tab):
		RCUi.key_cap(self, _keys[tab], middle + Vector2(-RCUi.cap_width(_keys[tab]) / 2.0, 31), Color(ink, 0.75))
	if tab == "friends" and asks:
		var spot := middle + Vector2(22, -18)
		draw_circle(spot, 11.0, LAMP, true, -1.0, true)
		draw_string(RCUi.font(700), spot + Vector2(-11, 5), str(asks) if asks < 10 else "9+", HORIZONTAL_ALIGNMENT_CENTER, 22, 14, RCUi.INK)
	_draw_name(tab, middle.y)

# What it's called slides out from under it when it's pointed at.
func _draw_name(tab: String, y: float) -> void:
	var warm: float = _warm[tab]
	if warm <= 0.0 or tab == "challenges" and is_out:
		return
	var says: String = NAMES[tab]
	var key: String = "" if RCGamepad.used else _keys.get(tab, "")
	var long := RCUi.font(600).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var cap := RCUi.cap_width(key) + 12.0 if key else 0.0
	var off := WIDE - 24.0 * (1.0 - warm) * (1.0 - warm)
	var wide := long + cap + 40.0
	draw_colored_polygon(PackedVector2Array([Vector2(WIDE, y - 23), Vector2(off + wide, y - 23), Vector2(off + wide + 10, y + 23), Vector2(WIDE, y + 23)]), Color(DARK, warm))
	draw_string(RCUi.font(600), Vector2(off + 18, y + 7), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, warm))
	if key:
		RCUi.key_cap(self, key, Vector2(off + 30 + long, y), Color(1, 1, 1, 0.65 * warm))

func _draw_challenges() -> void:
	var on := place("challenges")
	var all := RCChallenges.today
	var done := all.filter(func(one: Dictionary) -> bool: return one.paid).size()
	var ink := QUIET.lerp(Color.WHITE, 1.0 if is_out else _warm.challenges)
	var middle := Vector2(WIDE / 2.0, on.position.y + 34 + float(_down == "challenges"))
	RCIcons.ring(self, middle, 27.0, float(done) / all.size(), Color("7fd89b"))
	RCIcons.draw(self, "win", middle, 29.0, ink)
	draw_string(RCUi.font(600), Vector2(0, on.end.y - 6), "%d/%d" % [done, all.size()], HORIZONTAL_ALIGNMENT_CENTER, WIDE, 16, ink)
	_draw_name("challenges", middle.y)

## From the right: cores, tech points, and the CPU.
func _draw_purse() -> void:
	var deep := 150.0
	var none := Color(0, 0, 0, 0)
	var dark := Color(0, 0, 0, 0.72 * _cpu_in) # so it can be read over a pale wall
	draw_polygon(PackedVector2Array([Vector2(size.x - 440, 0), Vector2(size.x, 0), Vector2(size.x, deep), Vector2(size.x - 440, deep)]), PackedColorArray([dark, dark, none, none]))
	draw_polygon(PackedVector2Array([Vector2(size.x - 800, 0), Vector2(size.x - 440, 0), Vector2(size.x - 440, deep)]), PackedColorArray([none, dark, none]))
	var right := size.x - 52.0
	var y := 58.0
	var bold := RCUi.font(650)
	for i: int in [1, 0]:
		var says := RCCoin.spaced(roundi(_purse[i]))
		var long := bold.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		draw_string(bold, Vector2(right - long, y + 9), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color.WHITE)
		RCCoin.draw(self, i, Vector2(right - long - 26, y), 15.0 + 3.0 * _gain[i], 1.0 + _gain[i], tier)
		right -= long + 74.0
	if _cpu_in <= 0.0:
		return
	var most := RCLevels.cpu(RCLevels.at(RCStash.climbed).x)
	var over := cpu > most
	var under := "/ %d" % most
	var small := RCUi.font(500).get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var says := str(cpu)
	var long := bold.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
	draw_string(RCUi.font(500), Vector2(right - small, y + 9), under, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("a4adb4", _cpu_in))
	draw_string(bold, Vector2(right - small - long - 8, y + 9), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(RCUi.RED.lightened(0.2) if over else Color.WHITE, _cpu_in))
	RCIcons.draw(self, "cpu", Vector2(right - small - long - 30, y), 27.0, Color(RCUi.RED.lightened(0.2) if over else Color("a4adb4"), _cpu_in))
