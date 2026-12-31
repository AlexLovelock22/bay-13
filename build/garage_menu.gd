class_name RCGarageMenu
extends CanvasLayer
## Home: where the game starts, and G while building. Your robot in the bay with the camera going round it, every robot you've
## saved (build/garage.gd) on a wheel in the corner, what's known about this one on the left, and everywhere you can go down the side.
## Picking a robot brings it out onto the pad.

const SHADED := ["forge", "friends"] # the pages with the bay out of focus behind them, as it is behind the inventory
const PICTURE := Vector2i(440, 280)
const LENS := 50.0 # how wide the camera sees, up and down
const ROOM := AABB(Vector3(-8.0, 0.5, -15.0), Vector3(16.0, 11.5, 32.0)) # where the camera can be without going into a wall
const ARRIVING := 0.55 # seconds
const LEAVING := 0.32
const SHEET := 640.0 # how wide what's said about the robot is
const EDGE := 52.0 # where it's all lined up to
const PLACES := { name = Rect2(128, 27, 500, 84), rank = Rect2(52, 112, 390, 50), build = Rect2(52, 366, 214, 62), accent = Rect2(284, 371, 52, 52), copy = Rect2(336, 371, 52, 52), delete = Rect2(388, 371, 52, 52) }
const QUIET := Color("a4adb4")

var _root := Control.new()
var _over_parts := RCSideRail.new() # the rail the same again over the inventory, which is in the bay and not in here
var _to_parts := false # on the way from here to the inventory
var _swap := Callable() # between the inventory and a page: what to do once the one that's going has slid off
var _swap_in := 0.0
var _level := 0 # theirs when it last looked, and whose it was
var _leveller := ""
var _rail_stays := false # they came from there, so the rail's out already
var _forge: RCForge
var _blueprints := RCBlueprints.new()
var _people: RCFriendsPage
var _page := "garage" # or "forge", "blueprints" or "friends", over the bay
var _info := Control.new() # the robot that's out
var _over_sheet := { build = 0.0, accent = 0.0, copy = 0.0, delete = 0.0 } # which of its buttons the mouse is over, eased
var _full := 0.0 # how much of its tier's line is drawn, on its way to `_fills()`
var _since := 0.0 # it's been this one that's out
var _told := "" # which robot it was last about
var _far := "" # and how much more robo ranking makes it the next tier
var _drawn := [] # how it looked when it was last drawn
var _here := 1.0 # how far what's on this page has come in, 0 to 1, and the bar for the other pages
var _rail := RCSideRail.new()
var _door := RCBattlePlate.new()
var _wheel := RCBayWheel.new()
var _all := RCAllBays.new()
var _day := RCChallengeCard.new() # today's challenges
var _day_asked := -1 # which of them it's asked for the next day's after
var _is_swapping := false
var _day_tall := 0.0
var _name := LineEdit.new()
var _rank := Control.new()
var _facts := {} # what it's about -> how much, and how much is shown on its way there
var _wrong := "" # what's the matter with it
var _message := RCUi.text(18, RCUi.AMBER, 600)
var _message_left := 0.0
var _copy: Button
var _delete: Button
var _build: Button
var _accent: Button
var _accents: RCAccentStrip
var _shade := ColorRect.new()
var _sure := RCConfirm.new()
var _pictures := {} # key -> [what it was taken of, the picture]
var _to_fill: Array[RCRobotTile] = [] # tiles still to be given their picture, one a frame
var _stale := false # the robots along the bottom aren't what's in the garage any more

var _open := false
var _coming := 0.0 # 0 is the view from where you're standing, 1 is home's
var _then := Callable() # what to do once it's back where you were standing
var _return := false # home was left to drive, so that's where to come back to
var _was_view := Transform3D()
var _yaw := -31.0
var _pitch := -19.0
var _zoom := 1.0
var _view := Vector3(-31.0, -19.0, 1.0) # those three, as they're shown: eased
var _middle := Vector3.ZERO # the robot's, and how far it is from there to its corners
var _reach := 3.0
var _middle_to := Vector3.ZERO
var _reach_to := 3.0
var _time := 0.0

@onready var _builder: RCBuilder = $"../Builder"
@onready var _drive: RCDrive = $"../Drive"
@onready var _lobby: RCLobby = $"../Lobby"
@onready var _camera: Camera3D = $"../Camera"

func _ready() -> void:
	layer = 18 # under the menus that open over it
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.hide()
	_root.gui_input.connect(_look_round)
	_make_info()
	_make_day()
	_make_corners()
	_make_pages()
	_make_over_parts()
	_root.add_child(_all)
	_all.closed.connect(_show_pieces)
	_accents = RCAccentStrip.new(_builder)
	_root.add_child(_accents)
	_accents.chosen.connect(func() -> void:
		_builder.keep()
		_fill_tile(_tile_of(RCGarage.current())))
	_accents.closed.connect(_show_pieces)
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_stylebox_override("normal", RCUi.box(Color(RCUi.FRAME, 0.9), RCUi.AMBER.darkened(0.25), 9, 9))
	_message.hide()
	_root.add_child(_message)
	_shade.color = Color(0, 0, 0, 0.5)
	_shade.hide()
	_root.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_sure)
	_sure.hide()
	_builder._hud.said.connect(func(text: String) -> void:
		_message.text = text
		_message_left = 2.5
		_message.show()
		_message.reset_size()
		_settle())
	get_viewport().size_changed.connect(_settle)

func _make_over_parts() -> void:
	add_child(_over_parts)
	_over_parts.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_over_parts.with_cpu = false
	_over_parts.coming = 0.0
	_over_parts.hide()
	_over_parts.picked.connect(_leave_parts)
	_builder._hud.inventory.wanted.connect(_leave_parts)

func _make_pages() -> void:
	_forge = RCForge.new(_builder._hud.inventory.icon)
	for page: Control in [_forge, _blueprints]:
		_root.add_child(page)
		page.go.connect(show_page)
		page.started_over.connect(_start_over)
	_forge.scrapped.connect(_builder.forget_undone)
	_people = RCFriendsPage.new($"../Friends", $"../Chat", _builder._hud.inventory.icon)
	_people.play = func() -> String: return await _lobby.play_together()
	_root.add_child(_people)
	_root.move_child(_rail, -1) # it's over them all
	_root.move_child(_door, -1) # and this is set into it

func _page_now() -> Control:
	return { forge = _forge, blueprints = _blueprints, friends = _people }.get(_page)

## Goes to the garage, the forge, the blueprints or your friends, and to a part there if one's given.
func show_page(to: String, part := -1, follows := false) -> void:
	if to == _page:
		return
	_name.release_focus()
	_accents.close()
	_all.close()
	_day.slide(false)
	if _page_now():
		_page_now().close()
	follows = follows or _page in SHADED # the bay's out of focus already
	_page = to
	_rail.here = to
	_rail.with_cpu = to == "garage"
	if to == "garage":
		_here = 0.0
	_show_pieces()
	if to in SHADED:
		_page_now().open(part, follows)
	elif _page_now():
		_page_now().open(part)
	_save_drawing()

# What's on the garage's own page, and what makes way for something else on it.
func _show_pieces() -> void:
	var on := _page == "garage"
	_info.visible = on
	_rail.show() # going to the inventory hides it
	for piece: Control in [_door, _wheel]:
		piece.visible = on and not _accents.is_open()

## To somebody on the FRIENDS page, from here or while building.
func show_person(id: int) -> void:
	if not _open:
		open()
	show_page("friends")
	_people.pick(id)

## The bay needn't be drawn while the blueprints cover it.
func _save_drawing() -> void:
	get_viewport().disable_3d = _open and _root.visible and _blueprints.covers()

func _on_tab(tab: String) -> void:
	if _swap:
		return
	match tab:
		"garage", "forge", "blueprints", "friends": show_page(tab)
		"inventory": _go_inventory()
		"battle": _go_battle()
		"test": _go_drive()
		"settings": get_parent()._settings.open()
		"challenges":
			var was_out := _day.is_out()
			show_page("garage") # they're in there
			_day.slide(not was_out)

func _in_parts() -> bool:
	return _builder._hud.inventory.is_open() and not _builder._hud.inventory.is_asking()

## From the inventory straight to somewhere else, and to a part there if one's given.
func _leave_parts(tab: String, part := -1) -> void:
	if not _in_parts() or _builder.locked or _swap:
		return
	match tab:
		"garage":
			_from_parts(tab)
		"challenges": # they're in there
			_from_parts("garage")
			_day.slide(true)
		"forge", "blueprints", "friends":
			_over_parts.here = tab
			_builder._hud.inventory.clear_off()
			_swap_soon(func() -> void:
				if _in_parts(): # nothing's closed it meanwhile
					_from_parts(tab, part))
		"battle":
			_builder.show_inventory(false, true)
			_lobby.open()
		"test":
			if _builder.has_seat():
				_drive.go()
			else:
				RCUi.shake(_builder._hud.inventory._panel)
		"settings":
			_builder.show_inventory(false, true)
			get_parent()._settings.open()

func _from_parts(tab: String, part := -1) -> void:
	_builder.show_inventory(false, true)
	open(tab != "garage") # the pages hide the bay, so there's no flight to see
	_rail_stays = true # it's where this one is
	_rail.take_from(_over_parts)
	_over_parts.coming = 0.0
	_over_parts.hide()
	_settle()
	show_page(tab, part, true)

func _swap_soon(then: Callable) -> void:
	_swap = then
	_swap_in = RCInventory.OUT

func _show_over_parts(delta: float) -> void:
	var on := _to_parts or _in_parts()
	if on:
		if not _over_parts.visible:
			_over_parts.show()
			_over_parts.catch_up()
		if not _swap:
			_over_parts.here = "inventory"
		_over_parts.asks = _people.asks()
		_over_parts.cpu = _builder.design.cpu
		_over_parts.tier = _builder.design.tier()
	_over_parts.coming = move_toward(_over_parts.coming, float(on), delta / (ARRIVING if on else RCInventory.OUT)) # gone by when another page comes in
	_over_parts.visible = _over_parts.coming > 0.0 or on

## The robot that's out: what it's called, how far it's got, and what to do with it. It's all drawn at once, with buttons over it that aren't seen.
func _make_info() -> void:
	_root.add_child(_info)
	RCUi.loosen(_info)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.draw.connect(_draw_info)
	_name.max_length = RCGarage.NAME_LENGTH
	_name.tooltip_text = "Click to rename it"
	_name.add_theme_font_override("font", RCUi.font(650))
	_name.add_theme_color_override("font_color", Color.WHITE)
	_name.add_theme_color_override("caret_color", RCUi.CYAN)
	_name.add_theme_color_override("selection_color", Color(RCUi.CYAN, 0.35))
	_name.caret_blink = true
	for state: String in ["normal", "focus"]:
		_name.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_name.text_submitted.connect(func(_text: String) -> void: _name.release_focus())
	_name.text_changed.connect(func(_text: String) -> void: _fit_name())
	_name.focus_exited.connect(_rename)
	_info.add_child(_name)
	_info.add_child(_rank)
	_build = _over("", _go_build)
	_accent = _over("", _choose_accent)
	_copy = _over("Copy it", _on_copy)
	_delete = _over("Delete it", _on_delete)
	var all := { name = _name, rank = _rank, build = _build, accent = _accent, copy = _copy, delete = _delete }
	for what: String in all:
		all[what].position = PLACES[what].position
		all[what].size = PLACES[what].size

func _over(says: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.tooltip_text = says
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.mouse_entered.connect(func() -> void: RCSound.menu("point"))
	button.pressed.connect(func() -> void:
		RCSound.menu("press")
		pressed.call())
	_info.add_child(button)
	return button

# As big as there's room for.
func _fit_name() -> void:
	var big := 66
	while big > 26 and RCUi.font(650).get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > PLACES.name.size.x - 12.0:
		big -= 1
	_name.add_theme_font_size_override("font_size", big)
	_name.size = PLACES.name.size

# How far one line of it has come in, after a swap: each is a little behind the one above.
func _line(i: int) -> float:
	return 1.0 - pow(1.0 - clampf((_since - i * 0.045) / 0.32, 0.0, 1.0), 3.0)

func _draw_info() -> void:
	var tall := _info.size.y
	for part: Array in [[0.0, 300.0, 0.90, 0.72], [300.0, 580.0, 0.72, 0.0]]: # dark behind it, so it can be read over anything
		var from := Color(0.055, 0.067, 0.075, part[2])
		var to := Color(from, part[3])
		_info.draw_polygon(PackedVector2Array([Vector2(part[0], 0), Vector2(part[1], 0), Vector2(part[1], tall), Vector2(part[0], tall)]), PackedColorArray([from, to, to, from]))
	var tier := _builder.design.tier()
	var color := RCTiers.colour(tier)
	var line := func(i: int) -> float:
		var here := _line(i)
		_info.draw_set_transform(Vector2(-34.0 * (1.0 - here), 0))
		return here
	var here: float = line.call(0)
	_info.draw_colored_polygon(RCUi.cut(Rect2(EDGE, 44, 58, 50), 9.0), Color(color, here))
	_info.draw_string(RCUi.font(750), Vector2(EDGE, 81), str(tier), HORIZONTAL_ALIGNMENT_CENTER, 58, 34, Color(RCUi.INK, here))
	here = line.call(1)
	_info.draw_rect(Rect2(EDGE, 122, 390, 6), Color(1, 1, 1, 0.13 * here))
	_info.draw_rect(Rect2(EDGE, 122, 390 * _full, 6), Color(color, here))
	_info.draw_string(RCUi.font(500), Vector2(EDGE, 159), _far, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(QUIET, here))
	for i in 3:
		here = line.call(2 + i)
		var about: String = ["health", "weight", "parts"][i]
		var y := 229.0 + 48.0 * i
		var says := RCCoin.spaced(roundi(_facts.get(about, [0.0, 0.0])[1]))
		RCIcons.draw(_info, about, Vector2(EDGE + 14, y - 9), 28.0, Color(QUIET, here))
		_info.draw_string(RCUi.font(600), Vector2(EDGE + 44, y), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(1, 1, 1, here))
		if about == "weight":
			var long := RCUi.font(600).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
			_info.draw_string(RCUi.font(500), Vector2(EDGE + 54 + long, y), "kg", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(QUIET, here))
	_info.draw_set_transform(Vector2.ZERO)
	_draw_buttons()
	if _wrong:
		var small := 19
		while small > 12 and RCUi.font(600).get_string_size(_wrong, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x > 480.0:
			small -= 1
		_info.draw_string(RCUi.font(600), Vector2(EDGE, 468), _wrong, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1.0, 0.50, 0.42))

func _draw_buttons() -> void:
	var box: Rect2 = PLACES.build
	box.position.y += 2.0 if _build.button_pressed else 0.0
	box.size.x += 10.0 * _over_sheet.build
	var paper := Color("eef1f3").lerp(Color.WHITE, _over_sheet.build)
	_info.draw_colored_polygon(PackedVector2Array([box.position, box.position + Vector2(box.size.x - 13, 0), box.end, Vector2(box.position.x, box.end.y)]), paper)
	_info.draw_line(box.position + Vector2(box.size.x - 13, 0), box.end, paper, 1.5, true)
	var y := box.get_center().y
	RCIcons.draw(_info, "build", Vector2(box.position.x + 39, y), 27.0, RCUi.INK)
	_info.draw_string(RCUi.font(700), Vector2(box.position.x + 66, y + 10), "Build", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, RCUi.INK)
	RCUi.key_cap(_info, "" if RCGamepad.used else RCKeys.badge("edit"), Vector2(box.position.x + 154, y + 1), Color(RCUi.INK, 0.75))
	for one: Array in [["accent", "paint", _accent], ["copy", "copy", _copy], ["delete", "del", _delete]]:
		var middle: Vector2 = PLACES[one[0]].get_center() + Vector2(0, float(one[2].button_pressed))
		var ink := QUIET.lerp(RCUi.RED.lightened(0.25) if one[0] == "delete" else Color.WHITE, _over_sheet[one[0]])
		RCIcons.draw(_info, one[1], middle, 28.0, Color(ink, 0.3) if one[2].disabled else ink)
		if one[0] == "accent": # with the colour it is now under it
			_info.draw_rect(Rect2(middle.x - 14, middle.y + 20, 28, 5), RCGrid.PALETTE[_builder.design.accent].linear_to_srgb())

# How far through its tier the robot is.
func _fills() -> float:
	var tier := _builder.design.tier()
	return float(_builder.design.rank) / (RCTiers.MARKS[tier - 1] * 10) if tier < RCTiers.COUNT else 1.0

# Whatever's moving in what's said about the robot.
func _run_info(delta: float) -> void:
	if not _info.is_visible_in_tree():
		return
	_since += delta
	_name.position.x = PLACES.name.position.x - 34.0 * (1.0 - _line(0))
	_name.modulate.a = _line(0)
	var soon := 1.0 - exp(-9.0 * delta)
	_full = lerpf(_full, _fills(), soon) if absf(_full - _fills()) > 0.002 else _fills()
	for about: String in _facts: # they run from the last robot's to this one's
		var now: Array = _facts[about]
		now[1] = lerpf(now[1], now[0], soon) if absf(now[1] - now[0]) > 0.6 else now[0]
	for one: Array in [["build", _build], ["accent", _accent], ["copy", _copy], ["delete", _delete]]:
		_over_sheet[one[0]] = move_toward(_over_sheet[one[0]], float(one[1].is_hovered() and not one[1].disabled), delta / 0.12)
	var looks := [minf(_since, 1.0), _full, _facts.values().map(func(one: Array) -> float: return one[1]), _over_sheet.values(), _build.button_pressed, _accent.button_pressed, _copy.button_pressed, _delete.button_pressed,
		_copy.disabled, _builder.design.accent, _builder.design.tier(), _far, _wrong, RCGamepad.used, RCKeys.version, _info.size]
	if looks != _drawn:
		_drawn = looks
		_accent.tooltip_text = "Accent colour (%s)" % RCKeys.says("accent")
		_info.queue_redraw()

func _make_day() -> void:
	_root.add_child(_day)
	_day.can_run = func() -> bool: return _coming >= 1.0 and not RCCurtain.is_up() and not _lobby.has_banner()
	_day.swap.connect(func(slot: int) -> void:
		if _is_swapping:
			return
		_is_swapping = true
		var why: String = await $"../Account".swap_challenge(slot)
		_is_swapping = false
		if why:
			_builder._hud.say(why))

func _look_at_day() -> void:
	_day.visible = _page == "garage" and not RCChallenges.today.is_empty() and not $"../Tutorial".is_running() and not _accents.is_open()
	_rail.is_out = _day.visible and _day.is_out()
	if _day.size.y != _day_tall:
		_settle()
	if RCChallenges.today and RCChallenges.left() <= 0 and _day_asked != RCChallenges.version:
		_day_asked = RCChallenges.version
		$"../Account".look_soon(3.0)

## Swaps what's along the bottom for the colours.
func _choose_accent() -> void:
	if _accents.is_open():
		_accents.close()
		return
	_name.release_focus()
	_day.slide(false)
	_accents.open()
	_show_pieces()

func _make_corners() -> void:
	for piece: Control in [_wheel, _rail, _door]:
		_root.add_child(piece)
	_door.pressed.connect(_go_battle)
	_rail.picked.connect(_on_tab)
	_wheel.picked.connect(_pick)
	_wheel.again.connect(func() -> void: _go_build.call_deferred())
	_wheel.fresh.connect(_on_new)
	_wheel.stepped.connect(_step)
	_wheel.all.connect(func() -> void:
		_name.release_focus()
		_day.slide(false)
		_all.open())

# --- Coming and going ---

## Still so while the camera's on its way back.
func is_open() -> bool:
	return _open or _coming > 0.0

## Whether the keys are going into the robot's name, or there's a question to answer.
func is_busy() -> bool:
	return is_open() and (not _open or _page != "garage" or _name.has_focus() or _sure.visible or _accents.is_open() or _all.is_open())

func open(at_once := false) -> void:
	if _open:
		return
	if _coming == 0.0:
		_was_view = _camera.global_transform
	_open = true
	_return = false
	_root.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_to_parts = false
	_then = Callable()
	_builder.build(RCGarage.current()) # in case the test robot's out
	_builder.keep()
	_builder.set_home(true)
	_take_over()
	_sure.hide()
	_shade.hide()
	_message.hide()
	_message_left = 0.0
	_fill()
	_measure()
	_middle = _middle_to
	_reach = _reach_to
	_here = 1.0
	_since = 0.0
	_rail.catch_up()
	_show_pieces()
	if at_once:
		_coming = 1.0
	_root.show()
	if not at_once:
		RCSound.menu("open")
	_settle()

func _take_over() -> void:
	_camera.held = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## At once, as something else wants the camera: a match has begun, or they're off to drive. It opens again after that.
func close() -> void:
	if not is_open():
		return
	show_page("garage")
	_leave_menu()
	_return = true
	_to_parts = false
	_then = Callable()
	_land()

## The camera flies back to where they were standing, and then they do this.
func _go(then := Callable()) -> void:
	if not _open:
		return
	RCSound.menu("close")
	var home := _page == "garage"
	show_page("garage")
	_leave_menu()
	_root.visible = home and not _is_covered() # what's on it slides off while the camera flies back
	_root.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_then = then

func _leave_menu() -> void:
	_rail_stays = false
	_accents.close()
	_all.close()
	_day.slide(false)
	_rename()
	_name.release_focus()
	_open = false
	_root.hide()
	_save_drawing()

func _land() -> void:
	_coming = 0.0
	_root.hide()
	_camera.global_transform = _was_view
	_camera.fov = RCSettings.lens("bay_view")
	if not _to_parts: # that wants them as they are, and the mouse would jump
		_camera.held = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_to_parts = false
	_builder.set_home(false)
	if _then:
		_then.call()
	_then = Callable()

func _go_build() -> void:
	_go()

func _go_inventory() -> void:
	if not _open or _swap:
		return
	if not _page in SHADED:
		_enter_parts()
		return
	_rail.here = "inventory"
	var from := _page
	_page_now().clear_off()
	_swap_soon(func() -> void:
		if _open and _page == from: # nothing's closed it meanwhile
			_enter_parts())

func _enter_parts() -> void:
	var straight := _page != "garage" # the bay's behind a page, so there's no flight to see
	if straight: # its rail stays too
		_over_parts.take_from(_rail)
		_over_parts.show()
	_builder._hud.inventory.follows = straight
	_to_parts = true
	_go(_builder.show_inventory.bind(true))
	if straight:
		_land()
	else: # the rail stays, and the rest slides off
		_over_parts.here = "garage"
		_over_parts.take_from(_rail)
		_over_parts.show()
		_rail.hide()

func _go_battle() -> void:
	_name.release_focus()
	_lobby.open()

func _go_drive() -> void:
	if not _builder.has_seat():
		RCUi.shake(_info)
		return
	_drive.go(null, close)

## Whether another menu's open over it. Home gets out of the way, but keeps the camera.
func _is_covered() -> bool:
	return _lobby.is_open() or get_parent()._settings.is_open() or RCPlayer.is_nobody()

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if _swap and key and not (RCKeys.is_it(key, "hide") or RCKeys.is_it(key, "slim") or RCKeys.is_it(key, "fullscreen")):
		get_viewport().set_input_as_handled() # it's only a moment
		return
	if not is_open() and _in_parts():
		if not _builder.locked and not _is_covered() and key and key.pressed and not key.echo:
			for tab: String in ["garage", "forge", "blueprints", "friends", "battle"]: # the inventory hears its own key, and the test area its
				if RCKeys.is_it(key, RCSideRail.CONTROLS[tab]):
					_leave_parts(tab)
					get_viewport().set_input_as_handled()
					break
		return
	if not is_open():
		var to := ["garage", "forge", "blueprints", "friends"].find_custom(func(one: String) -> bool: return RCKeys.is_it(event, one))
		if event.is_pressed() and not event.is_echo() and to >= 0 and _builder.active and not _builder.bare and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			open()
			show_page(["garage", "forge", "blueprints", "friends"][to])
			get_viewport().set_input_as_handled()
		return
	if not key or not key.pressed or _is_covered() or RCChatBox.typing:
		return
	if _name.has_focus():
		if key.keycode == KEY_ESCAPE:
			_name.text = RCGarage.name_of(RCGarage.current())
			_name.release_focus()
			get_viewport().set_input_as_handled()
		return
	if _people.is_typing(): # the same goes for a friend's code, or a message to one
		if key.keycode == KEY_ESCAPE:
			_people.stop_typing()
			get_viewport().set_input_as_handled()
		return
	if RCKeys.is_it(key, "hide") or RCKeys.is_it(key, "slim") or RCKeys.is_it(key, "fullscreen"):
		return
	get_viewport().set_input_as_handled() # nothing gets built from here
	if _sure.visible:
		if key.keycode == KEY_ESCAPE and not key.echo:
			_sure._answer(_sure._no)
		return
	if not _open:
		return
	if _accents.is_open():
		if not key.echo and (key.keycode == KEY_ESCAPE or RCKeys.is_it(key, "accent")):
			_accents.close()
		return
	if _all.is_open():
		if not key.echo and (key.keycode == KEY_ESCAPE or RCKeys.is_it(key, "garage")):
			_all.close()
		return
	if _day.is_out() and key.keycode == KEY_ESCAPE:
		_day.slide(false)
		return
	if _page != "garage":
		if key.echo and not key.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			return
		if _page == "friends" and _people.is_reporting():
			if key.keycode == KEY_ESCAPE:
				_people.stop_reporting()
			return
		if RCKeys.is_it(key, "garage") or key.keycode == KEY_ESCAPE or RCKeys.is_it(key, _page):
			show_page("garage")
			return
		if _page_now().key(key):
			return
	if not key.echo:
		for page: String in ["forge", "blueprints", "friends"]:
			if RCKeys.is_it(key, page):
				show_page(page)
				return
	if _page != "garage" and RCKeys.is_it(key, "delete"):
		return
	if RCKeys.is_it(key, "slide_left") or RCKeys.is_it(key, "fly_left"):
		_step(-1)
	elif RCKeys.is_it(key, "slide_right") or RCKeys.is_it(key, "fly_right"):
		_step(1)
	elif key.echo:
		pass
	elif RCKeys.is_it(key, "edit"): # Enter's for chat
		_go_build()
	elif RCKeys.is_it(key, "inventory"):
		_go_inventory()
	elif RCKeys.is_it(key, "accent"):
		if _page == "garage":
			_choose_accent()
	elif RCKeys.is_it(key, "multiplayer"):
		_go_battle()
	elif RCKeys.is_it(key, "delete"):
		_on_delete()
	elif RCKeys.is_it(key, "test_area"):
		_go_drive()

# --- The view ---

func _look_round(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed:
		_name.release_focus()
		if click.button_index == MOUSE_BUTTON_LEFT:
			_day.slide(false)
		if click.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(_zoom * 0.92, 0.45)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom / 0.92, 1.5)
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		_yaw -= event.relative.x * 0.22
		_pitch = clampf(_pitch - event.relative.y * 0.16, -80.0, 4.0)

func _process(delta: float) -> void:
	if _swap:
		_swap_in -= delta
		if _swap_in <= 0.0:
			var swap := _swap
			_swap = Callable()
			swap.call()
			_rail.here = _page
	_show_over_parts(delta)
	if not is_open():
		if _return and not _drive.active:
			open(RCCurtain.is_up()) # already there as it leaves
		return
	if _open:
		var covered := _is_covered()
		_rail.asks = _people.asks()
		_rail.cpu = _builder.design.cpu
		_rail.tier = RCTiers.tier_of(_blueprints._chosen) if _page == "blueprints" else _builder.design.tier()
		_door.waiting = _lobby.waiting()
		_look_at_level()
		_look_at_day()
		_people.set_tier(_builder.design.tier())
		_people.waiting = _lobby.waiting()
		_blueprints.earns = _builder.design.tier()
		_save_drawing()
		var show_it := not covered and not _builder.bare
		if show_it != _root.visible:
			_root.visible = show_it
		if not covered and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: # whatever was over it has just closed
			_take_over()
		if _stale and can_swap():
			_stale = false
			_fill()
		if _to_fill:
			_fill_tile(_to_fill.pop_front())
		if _message_left > 0.0:
			_message_left -= delta
			_message.modulate.a = clampf(_message_left / 0.3, 0.0, 1.0)
			_message.visible = _message_left > 0.0
	var was := [_coming, _here]
	_coming = move_toward(_coming, float(_open), delta / (ARRIVING if _open else LEAVING))
	_here = move_toward(_here, float(_page == "garage"), delta / 0.45)
	if _coming == 1.0:
		_rail_stays = false
	if was != [_coming, _here]:
		if _coming == 0.0:
			_land()
			return
		_settle()
	_move_camera(delta)

func _move_camera(delta: float) -> void:
	_time += delta
	_view = _view.lerp(Vector3(_yaw, _pitch, _zoom), 1.0 - exp(-12.0 * delta))
	var soon := 1.0 - exp(-7.0 * delta)
	_middle = _middle.lerp(_middle_to, soon)
	_reach = lerpf(_reach, _reach_to, soon)
	var turned := Basis.from_euler(Vector3(deg_to_rad(_view.y + 0.8 * sin(_time * 0.31)), deg_to_rad(_view.x + 3.0 * sin(_time * 0.22)), 0.0))
	var half := tan(deg_to_rad(LENS / 2.0))
	var want := maxf(_reach, 1.6) / half * 1.12 * _view.z
	var at := _middle + turned * Vector3(-0.10, -0.04, 0.0) * want # a little up and to the right, clear of what's said about it
	var away := want
	for axis in 3: # no further than the wall
		var wall: float = ROOM.end[axis] if turned.z[axis] > 0.0 else ROOM.position[axis]
		if absf(turned.z[axis]) > 0.001:
			away = minf(away, maxf((wall - at[axis]) / turned.z[axis], 1.0))
	var there := Transform3D(turned, (at + turned.z * away).clamp(ROOM.position, ROOM.end))
	var lens := clampf(rad_to_deg(2.0 * atan(half * want / away)), LENS, 85.0) # and what that loses, a wider view makes up
	var share := smoothstep(0.0, 1.0, _coming)
	_camera.global_transform = _was_view.interpolate_with(there, share)
	_camera.fov = lerpf(RCSettings.lens("bay_view"), lens, share)
	_run_info(delta)

## Finds the robot, to look at it.
func _measure() -> void:
	var bounds := _bounds(_builder.design)
	_middle_to = RCGrid.TO_GODOT * (Vector3(_builder.design.moved()) * RCGrid.CELL) + bounds.get_center()
	_reach_to = bounds.size.length() / 2.0

static func _bounds(design: RCDesign) -> AABB:
	var bounds := AABB()
	for block: RCGrid.Block in design.blocks.values():
		var cells := RCGrid.box_of(block)
		var box := RCRobot.in_metres(AABB(cells.position + Vector3(block.cell), cells.size))
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	return bounds

## Everything comes in from its own edge of the screen, and is the same share of it at any resolution.
func _settle() -> void:
	var view := _root.get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0)
	var share := minf(_coming, _here)
	var out := func(late: float) -> float: # 1 is off the screen
		var left := 1.0 - clampf((share - late) / (1.0 - late), 0.0, 1.0)
		return left * left * left
	for piece: Control in [_over_parts, _info, _day, _door, _wheel, _rail, _all, _message]:
		piece.scale = Vector2.ONE * by
	var all := view / by
	var side := RCSideRail.WIDE
	_rail.size = all
	_over_parts.size = all
	_rail.coming = 1.0 if _rail_stays else _coming
	_info.size = Vector2(SHEET, all.y)
	_info.position = Vector2(side - 640.0 * out.call(0.1), 0) * by
	_door.position = Vector2(-(side + 24.0) * out.call(0.0), all.y - RCBattlePlate.FROM_FOOT) * by
	_day_tall = _day.size.y
	_day.position = Vector2(side, RCSideRail.CHALLENGES + 92.0 - _day_tall) * by # beside its trophy
	_wheel.position = (all - Vector2.ONE * RCBayWheel.BIG * (1.0 - out.call(0.35))) * by
	_all.position = Vector2(side, 0) * by
	_all.size = all - Vector2(side, 0)
	_message.position = Vector2((view.x - _message.size.x * by) / 2.0, 122.0 * by)

# --- The robots ---

func _tile_of(key: String) -> RCRobotTile:
	for tile: RCRobotTile in _all.tiles():
		if tile.key == key:
			return tile
	return null

func _fill() -> void:
	_all.clear()
	_to_fill.clear()
	var robots := RCGarage.keys()
	var bays: Array[Dictionary] = []
	for key in robots:
		var tile := RCRobotTile.new(key, RCGarage.name_of(key))
		tile.pressed.connect(func() -> void:
			_all.close()
			_pick(key))
		_all.add(tile)
		_to_fill.append(tile)
		bays.append({ key = key, name = tile.named, tier = 1, picture = null })
	if not RCGarage.is_full():
		var more := RCRobotTile.new("", "New robot")
		more.pressed.connect(_on_new)
		_all.add(more)
		bays.append({ key = "", name = "New robot", tier = 1 })
	_all.say(robots.size())
	_wheel.fill(bays, RCGarage.current())
	# The ones that show first.
	_to_fill.sort_custom(func(a: RCRobotTile, b: RCRobotTile) -> bool: return _wheel.shown().has(a.key) and not _wheel.shown().has(b.key))
	_copy.disabled = RCGarage.is_full()
	_mark()
	_tell()
	_settle()

func _fill_tile(tile: RCRobotTile) -> void:
	if not is_instance_valid(tile):
		return
	var parts := RCGarage.parts_of(tile.key)
	var design := RCDesign.new()
	design.from_data(parts)
	var picture := _picture(tile.key, design, parts)
	tile.show_robot(picture, design.tier())
	_wheel.show_robot(tile.key, picture, design.tier())

## Taken again only if the robot's changed.
## What's been taken of one of them, if it has been.
func picture_of(key: String) -> Texture2D:
	return _pictures[key][1] if _pictures.has(key) else null

func _picture(key: String, design: RCDesign, parts: Array) -> Texture2D:
	if _pictures.has(key) and _pictures[key][0] == parts:
		return _pictures[key][1]
	if design.blocks.is_empty():
		return null
	var studio := RCInventory.studio(PICTURE, _bounds(design), Vector3(-0.85, 0.6, 1.0), 1.75)
	_frame(studio.get_child(-1), design)
	var robot := Node3D.new()
	studio.add_child(robot)
	var models := RCModels.new(robot)
	models.draw(design, false)
	add_child(studio)
	var picture := ImageTexture.new()
	_pictures[key] = [parts, picture]
	RCInventory.take(studio, picture)
	return picture

## Moves the camera so the robot fills its picture, whatever shape it is.
static func _frame(camera: Camera3D, design: RCDesign) -> void:
	var points := PackedVector3Array()
	for block: RCGrid.Block in design.blocks.values():
		var cells := RCGrid.box_of(block)
		var box := RCRobot.in_metres(AABB(cells.position + Vector3(block.cell), cells.size))
		for i in 8:
			points.append(box.get_endpoint(i))
		if RCGrid.WEAPON_REACH.has(block.type): # its barrel sticks out of its cells
			points.append(box.get_center() + RCGrid.TO_GODOT * (RCGrid.rotation_basis(block.rot) * Vector3(1, 0, 0)) * RCTiers.gun(block.kind).muzzle.z)
	var high := tan(deg_to_rad(camera.fov / 2.0)) * 0.94
	var wide := high * PICTURE.x / PICTURE.y
	for turn in 4: # moving it changes what looks biggest, a little
		var seen := Rect2()
		for i in points.size():
			var at := camera.transform.affine_inverse() * points[i]
			var spot := Vector2(at.x, at.y) / -at.z
			seen = Rect2(spot, Vector2.ZERO) if i == 0 else seen.expand(spot)
		var away := -(camera.transform.affine_inverse() * points[0]).z
		var middle := seen.get_center() * away
		camera.position += camera.basis * Vector3(middle.x, middle.y, away * (maxf(seen.size.x / 2.0 / wide, seen.size.y / 2.0 / high) - 1.0))

func _mark() -> void:
	for tile: RCRobotTile in _all.tiles():
		tile.held = tile.key == RCGarage.current()
		tile.queue_redraw()
	_wheel.turn_to(RCGarage.current())

func _pick(key: String) -> void:
	_name.release_focus()
	if key == RCGarage.current():
		return
	_builder.build(key)
	_message_left = 0.0
	_message.hide()
	_mark()
	_tell()
	_measure()
	RCSound.menu("set")
	# It's set down on the pad.
	var robot := _builder.robot
	robot.position.y = 0.55
	var fall := robot.create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	fall.tween_property(robot, "position:y", 0.0, 0.42)

## The same from a menu that's open over this one, or with this shut. What's here has to know, or it'd give the robot the last one's name.
func bring(key: String) -> void:
	if _open:
		_pick(key)
	else:
		_builder.build(key)

## What's in the garage was changed by something else (build/account.gd).
func was_swapped() -> void:
	_builder.was_swapped()
	_pictures.clear() # they may be somebody else's
	_stale = false
	if _open:
		_fill()
		_measure()

## The same, but it's only others that have changed.
func was_added_to() -> void:
	_stale = true

## Whether the robot that's out can be swapped for another without getting in their way.
func can_swap() -> bool:
	return _open and not is_busy() and not _lobby.is_open()

func _step(by: int) -> void:
	var robots := RCGarage.keys()
	_pick(robots[posmod(robots.find(RCGarage.current()) + by, robots.size())])

# How much CPU they can have goes by it. build/level_up.gd says when they've gone up.
func _look_at_level() -> void:
	var now := RCLevels.level()
	if now == _level and _leveller == RCPlayer.id():
		return
	_level = now
	_leveller = RCPlayer.id()
	_tell()

## What there is to know about the one that's out.
func _tell() -> void:
	var design := _builder.design
	_name.text = RCGarage.name_of(RCGarage.current())
	_fit_name()
	var health := 0.0
	var weight := 0.0
	for block: RCGrid.Block in design.blocks.values():
		health += block.health if block != design.seat else RCTiers.seat_health(design.rank)
		weight += block.mass
	_rank.tooltip_text = "Robo ranking " + RCTiers.says_far(design.rank)
	_far = "%s ranking to tier %d" % [RCCoin.spaced(ceili((RCTiers.MARKS[design.tier() - 1] * 10 - design.rank) / 10.0)), design.tier() + 1] if design.tier() < RCTiers.COUNT else "Robo ranking " + RCTiers.says_far(design.rank)
	for now: Array in [["health", health], ["weight", weight], ["parts", float(design.blocks.size())]]:
		_facts[now[0]] = [now[1], _facts.get(now[0], [0.0, 0.0])[1]]
	if _told != RCGarage.current():
		_told = RCGarage.current()
		_since = 0.0
	var loose := design.disconnected().size() if design.seat else 0
	_wrong = "No pilot seat: it can't be driven" if not design.seat else "%d parts aren't connected to the pilot seat" % loose if loose > 1 else "1 part isn't connected to the pilot seat" if loose else "Needs level %d: it's %d CPU, and you have %d" % [RCLevels.needed(design.cpu), design.cpu, RCLevels.budget()] if RCLevels.too_big(design.cpu) else ""

func _rename() -> void:
	var key := RCGarage.current()
	if not _open or _name.text.strip_edges() == RCGarage.name_of(key):
		return
	_builder.keep()
	RCGarage.rename(key, _name.text)
	_name.text = RCGarage.name_of(key)
	_fit_name()
	_wheel.rename(key, _name.text)
	_builder.refresh_name()
	var tile := _tile_of(key)
	if tile:
		tile.named = _name.text
		tile.queue_redraw()

func _on_new() -> void:
	_rename()
	var made := RCGarage.add_empty()
	if made:
		_builder.build(made)
		_name.text = RCGarage.name_of(made) # or it'd be given the name of the one before
		_go_build()

func _on_copy() -> void:
	_rename()
	var made := RCGarage.copy(RCGarage.current())
	if made:
		_builder.build(made)
		_fill()
		_measure()

# For testing: as if they'd never played, from the tutorial on. The settings stay.
func _start_over() -> void:
	_rename()
	_shade.show()
	var many := RCGarage.keys().size()
	_sure.ask("Start over?", "%s, and all your parts, cores, tech points and blueprints. You'll be a new player again, from the tutorial on." % ("Your robot goes" if many == 1 else "All %d of your robots go" % many), func() -> void:
		_shade.hide()
		_builder.keep()
		RCGarage.start_over()
		RCStash.start_over() # it counts what's on the robots, so they go first
		_builder.part = RCGrid.Part.LIGHT
		_builder.was_swapped()
		_pictures.clear()
		_fill()
		_measure()
		RCTutorial.set_unseen()
		$"../Tutorial".start(), _shade.hide, ["Not now", "Yes, start over"])

## Whether there's nothing in the way of a question.
func can_ask() -> bool:
	return _open and _coming == 1.0 and _page == "garage" and not is_busy() and not _is_covered() and not RCCurtain.is_up()

func ask(title: String, about: String, yes: Callable, no: Callable, answers: Array) -> void:
	_rename()
	_shade.show()
	_sure.ask(title, about, func() -> void:
		_shade.hide()
		yes.call(), func() -> void:
		_shade.hide()
		no.call(), answers)

func _on_delete() -> void:
	_rename()
	_shade.show()
	_sure.ask("Delete %s?" % RCGarage.name_of(RCGarage.current()), RCKeys.fill("The whole robot goes from your garage. This can't be undone with {undo}."), func() -> void:
		_shade.hide()
		_pictures.erase(RCGarage.current())
		RCGarage.remove(RCGarage.current())
		_builder.was_deleted()
		_fill()
		_measure(), _shade.hide)
