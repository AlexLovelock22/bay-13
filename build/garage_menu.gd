class_name RCGarageMenu
extends CanvasLayer
## Home: where the game starts, and G while building. Your robot in the bay with the camera going round it, every robot you've
## saved (build/garage.gd) along the bottom, what's known about this one on the right, and everywhere you can go along the top.
## Picking a robot brings it out onto the pad.

const PICTURE := Vector2i(440, 280)
const LENS := 50.0 # how wide the camera sees, up and down
const ROOM := AABB(Vector3(-8.0, 0.5, -15.0), Vector3(16.0, 11.5, 32.0)) # where the camera can be without going into a wall
const ARRIVING := 0.55 # seconds
const LEAVING := 0.32
const MOVES := { RCGrid.Part.WHEEL: "Wheels", RCGrid.Part.HOVER: "Hoverblades", RCGrid.Part.LEG: "Walker legs", RCGrid.Part.THRUSTER: "Thrusters", RCGrid.Part.MINI_THRUSTER: "Thrusters" }

var _root := Control.new()
var _bar := RCTopBar.new()
var _over_parts := RCTopBar.new() # the same again over the inventory, which is in the bay and not in here
var _to_parts := false # on the way from here to the inventory
var _swap := Callable() # between the inventory and a page: what to do once the one that's going has slid off
var _swap_in := 0.0
var _level := 0 # theirs when it last looked, and whose it was
var _leveller := ""
var _bar_stays := false # they came from there, so the bar's up already
var _forge: RCForge
var _blueprints := RCBlueprints.new()
var _people: RCFriendsPage
var _page := "garage" # or "forge", "blueprints" or "friends", over the bay
var _info := RCPlate.new()
var _low := VBoxContainer.new() # what's along the bottom
var _strip := RCBayStrip.new()
var _rack := RCPartShelf.Rack.new("YOUR ROBOTS") # the housing they're in
var _name := LineEdit.new()
var _cpu := RCGauge.new(30, 12.0)
var _facts := {} # what it's about -> the label that says it
var _wrong := RCUi.text(15, RCUi.RED, 600)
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
var _version := -1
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
	_make_strip()
	_make_pages()
	_make_bar()
	_accents = RCAccentStrip.new(_builder)
	_root.add_child(_accents)
	_accents.chosen.connect(func() -> void:
		_builder.keep()
		_fill_tile(_tile_of(RCGarage.current())))
	_accents.closed.connect(func() -> void:
		_low.visible = _page == "garage"
		_accent.queue_redraw())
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
	for piece: Control in [_info, _low]:
		piece.resized.connect(_settle)
	get_viewport().size_changed.connect(_settle)

func _make_bar() -> void:
	_root.add_child(_bar)
	_bar.picked.connect(_on_tab)
	add_child(_over_parts)
	_over_parts.here = "inventory"
	_over_parts.coming = 0.0
	_over_parts.hide()
	_over_parts.picked.connect(_leave_parts)

func _make_pages() -> void:
	_forge = RCForge.new(_builder._hud.inventory.icon)
	for page: Control in [_forge, _blueprints]:
		_root.add_child(page)
		page.go.connect(show_page)
		page.started_over.connect(_start_over)
	_forge.scrapped.connect(_builder.forget_undone)
	_people = RCFriendsPage.new($"../Friends", $"../Chat")
	_people.play = func() -> String: return await _lobby.play_together()
	_root.add_child(_people)

func _page_now() -> Control:
	return { forge = _forge, blueprints = _blueprints, friends = _people }.get(_page)

## Goes to the garage, the forge, the blueprints or your friends, and to a part there if one's given.
func show_page(to: String, part := -1, follows := false) -> void:
	if to == _page:
		return
	_name.release_focus()
	_accents.close()
	if _page_now():
		_page_now().close()
	_page = to
	_bar.here = to
	for piece: Control in [_info, _low]:
		piece.visible = to == "garage"
	if to == "forge":
		_forge.open(part, follows)
	elif _page_now():
		_page_now().open(part)
	_save_drawing()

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

func _in_parts() -> bool:
	return _builder._hud.inventory.is_open() and not _builder._hud.inventory.is_asking()

## From the inventory straight to somewhere else.
func _leave_parts(tab: String) -> void:
	if not _in_parts() or _builder.locked or _swap:
		return
	match tab:
		"garage":
			_from_parts(tab)
		"forge", "blueprints", "friends":
			_over_parts.here = tab
			_builder._hud.inventory.clear_off()
			_swap_soon(func() -> void:
				if _in_parts(): # nothing's closed it meanwhile
					_from_parts(tab))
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

func _from_parts(tab: String) -> void:
	_builder.show_inventory(false, true)
	_bar_stays = true
	_pass_bar(_over_parts, _bar)
	open(tab != "garage") # the pages hide the bay, so there's no flight to see
	show_page(tab, -1, true)

func _swap_soon(then: Callable) -> void:
	_swap = then
	_swap_in = RCInventory.OUT

## One bar takes over from the other without anyone seeing: it's down already, with its light where the other's was.
func _pass_bar(from: RCTopBar, to: RCTopBar) -> void:
	to.catch_up()
	to._light = from._light
	to._time = from._time
	to._warm = from._warm.duplicate()
	to._drop = from._drop
	to.coming = 1.0
	to.show()

func _show_over_parts(delta: float) -> void:
	var on := _in_parts() or _to_parts
	if on and not _over_parts.visible:
		_over_parts.show()
		_over_parts.catch_up()
	if on:
		_over_parts.waiting = _lobby.waiting()
		_over_parts.asks = _people.asks()
		_over_parts.cpu = _builder.design.cpu
		_over_parts.tier = _builder.design.tier()
	if _to_parts: # it was here already
		_over_parts.coming = 1.0
	elif _open: # and it still is
		_over_parts.coming = 0.0
	else:
		_over_parts.coming = move_toward(_over_parts.coming, float(on), delta / (ARRIVING if on else LEAVING))
	_over_parts.visible = _over_parts.coming > 0.0 or on

func _make_info() -> void:
	_root.add_child(_info)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 300
	rows.add_theme_constant_override("separation", 7)
	_info.add_child(rows)
	_name.max_length = RCGarage.NAME_LENGTH
	_name.tooltip_text = "Click to rename it"
	_name.add_theme_font_override("font", RCUi.font(700, 88))
	_name.add_theme_font_size_override("font_size", 24)
	for color: String in ["font_color", "caret_color", "font_selected_color"]:
		_name.add_theme_color_override(color, RCUi.INK)
	_name.add_theme_color_override("selection_color", Color(RCUi.CYAN, 0.6))
	var plate := RCUi.box(RCUi.ARMOUR, RCUi.ARMOUR.darkened(0.25), 6, 12)
	plate.content_margin_left = 16
	_name.add_theme_stylebox_override("normal", plate)
	_name.add_theme_stylebox_override("focus", RCUi.box(Color.TRANSPARENT, RCUi.CYAN, 6, 12))
	_name.text_submitted.connect(func(_text: String) -> void: _name.release_focus())
	_name.focus_exited.connect(_rename)
	rows.add_child(_name)
	_cpu.custom_minimum_size.x = 300
	rows.add_child(_cpu)
	for about: String in ["CPU", "Robo ranking", "Parts", "Health", "Weight", "Weapons", "Moves on"]:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_child(row)
		var label := RCUi.text(16, RCInventory.QUIET)
		label.text = about
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(label)
		var says := RCUi.text(16, Color.WHITE, 600)
		says.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(says)
		_facts[about] = says
	_wrong.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wrong.custom_minimum_size.x = 300
	rows.add_child(_wrong)
	_build = RCSettings._button(rows, "BUILD", _go_build)
	_build.draw.connect(func() -> void: # its key, after the name
		RCUi.key_cap(_build, RCKeys.badge("edit"), Vector2(_build.size.x / 2.0 + 40.0, _build.size.y / 2.0), Color(1, 1, 1, 0.75)))
	_build.custom_minimum_size.y = 46
	_build.add_theme_font_size_override("font_size", 19)
	RCSettings._paint(_build, true)
	_accent = RCSettings._button(rows, "Accent colour", _choose_accent)
	_accent.custom_minimum_size.y = 38
	RCSettings._paint(_accent, false)
	_accent.draw.connect(func() -> void: # the one it has, before the name, and its key after
		_accent.draw_style_box(RCUi.box(RCGrid.PALETTE[_builder.design.accent].linear_to_srgb(), RCUi.ARMOUR, 0, 5), Rect2(12, 8, 34, _accent.size.y - 16))
		RCUi.key_cap(_accent, RCPadIcons.of(JOY_BUTTON_X) if RCGamepad.used else RCKeys.badge("accent"), Vector2(_accent.size.x / 2.0 + 62.0, _accent.size.y / 2.0), Color(1, 1, 1, 0.75)))
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 7)
	rows.add_child(pair)
	_copy = RCSettings._button(pair, "Copy", _on_copy)
	_delete = RCSettings._button(pair, "Delete", _on_delete)
	for button: Button in [_copy, _delete]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RCSettings._paint(button, false)
	RCConfirm.redden(_delete, 0.45)

## Swaps the robots along the bottom for the colours.
func _choose_accent() -> void:
	if _accents.is_open():
		_accents.close()
		return
	_name.release_focus()
	_low.hide()
	_accents.open()

func _make_strip() -> void:
	_root.add_child(_low)
	_low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rack.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_low.add_child(_rack)
	_rack.add_child(_strip)

# --- Coming and going ---

## Still so while the camera's on its way back.
func is_open() -> bool:
	return _open or _coming > 0.0

## Whether the keys are going into the robot's name, or there's a question to answer.
func is_busy() -> bool:
	return is_open() and (not _open or _page != "garage" or _name.has_focus() or _sure.visible or _accents.is_open())

func open(at_once := false) -> void:
	if _open:
		return
	if _coming == 0.0:
		_was_view = _camera.global_transform
	_open = true
	_return = false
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
	if at_once:
		_coming = 1.0
	_root.show()
	_cpu.empty()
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
	show_page("garage")
	_leave_menu()
	_then = then

func _leave_menu() -> void:
	_bar_stays = false
	_accents.close()
	_rename()
	_name.release_focus()
	_open = false
	_root.hide()
	_save_drawing()

func _land() -> void:
	_coming = 0.0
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
	if _page != "forge":
		_enter_parts()
		return
	_bar.here = "inventory"
	_forge.clear_off()
	_swap_soon(func() -> void:
		if _open and _page == "forge": # nothing's closed it meanwhile
			_enter_parts())

func _enter_parts() -> void:
	var straight := _page != "garage" # the bay's behind a page, so there's no flight to see
	_builder._hud.inventory.follows = straight
	_to_parts = true
	_pass_bar(_bar, _over_parts)
	_go(_builder.show_inventory.bind(true))
	if straight:
		_land()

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
				if RCKeys.is_it(key, RCTopBar.CONTROLS[tab]):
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
			_over_parts.here = "inventory"
			_bar.here = _page
	_show_over_parts(delta)
	if not is_open():
		if _return and not _drive.active:
			open(RCCurtain.is_up()) # already there as it leaves
		return
	if _version != RCKeys.version:
		_version = RCKeys.version
		_build.queue_redraw()
		_accent.queue_redraw()
	if _open:
		var covered := _is_covered()
		_bar.waiting = _lobby.waiting()
		_bar.asks = _people.asks()
		_bar.cpu = _builder.design.cpu
		_look_at_level()
		_people.set_tier(_builder.design.tier())
		_people.waiting = _lobby.waiting()
		_blueprints.earns = _builder.design.tier()
		_bar.tier = RCTiers.tier_of(_blueprints._chosen) if _page == "blueprints" else _blueprints.earns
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
	var was := _coming
	_coming = move_toward(_coming, float(_open), delta / (ARRIVING if _open else LEAVING))
	if was != _coming:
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
	var at := _middle + turned * Vector3(0.13, -0.10, 0.0) * want # up and to the left, clear of what's along the bottom and right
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
	var out := func(late: float) -> float: # 1 is off the screen
		var left := 1.0 - clampf((_coming - late) / (1.0 - late), 0.0, 1.0)
		return left * left * left
	for piece: Control in [_bar, _over_parts, _info, _low, _message]:
		piece.scale = Vector2.ONE * by
	for bar: RCTopBar in [_bar, _over_parts]:
		bar.size = Vector2(view.x / by, bar.custom_minimum_size.y)
	_bar.coming = 1.0 if _bar_stays else _coming
	_strip.fit(view.x / by - 90.0)
	_low.size = Vector2(view.x / by, 0.0) # and as tall as it has to be
	_low.position = Vector2(0, view.y - (_low.size.y + 16.0) * by + 260.0 * by * out.call(0.25))
	_info.position = Vector2(view.x - (_info.size.x + 22.0) * by + 460.0 * by * out.call(0.4), (78.0 if _bar.purse_fits() else 112.0) * by)
	_message.position = Vector2((view.x - _message.size.x * by) / 2.0, 122.0 * by)

# --- The robots ---

func _tile_of(key: String) -> RCRobotTile:
	for tile: RCRobotTile in _strip.row.get_children():
		if tile.key == key:
			return tile
	return null

func _fill() -> void:
	_strip.clear()
	_to_fill.clear()
	var robots := RCGarage.keys()
	for i in robots.size():
		var tile := _tile(robots[i], i + 1)
		_strip.row.add_child(tile)
		_to_fill.append(tile)
	if not RCGarage.is_full():
		var more := RCRobotTile.new("", 0, "")
		more.pressed.connect(_on_new)
		_strip.row.add_child(more)
	_rack.beside = "%d / %d" % [robots.size(), RCGarage.SLOTS]
	_copy.disabled = RCGarage.is_full()
	_copy.modulate.a = 0.35 if _copy.disabled else 1.0
	_mark()
	_tell()
	_settle()
	_find_tile.call_deferred(true)

func _find_tile(at_once := false) -> void:
	var tile := _tile_of(RCGarage.current())
	if tile:
		_strip.show_tile(tile, at_once)

func _tile(key: String, number: int) -> RCRobotTile:
	var tile := RCRobotTile.new(key, number, RCGarage.name_of(key))
	tile.pressed.connect(_pick.bind(key))
	tile.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
			_go_build.call_deferred())
	return tile

func _fill_tile(tile: RCRobotTile) -> void:
	if not is_instance_valid(tile):
		return
	var parts := RCGarage.parts_of(tile.key)
	var design := RCDesign.new()
	design.from_data(parts)
	tile.show_robot(_picture(tile.key, design, parts), design.tier(), RCMatchHud.CLASSES.get(design.weapon_type()), _coming < 1.0)

## Taken again only if the robot's changed.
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
	for tile: RCRobotTile in _strip.row.get_children():
		tile.held = tile.key == RCGarage.current()
		tile.refresh()

func _pick(key: String) -> void:
	_name.release_focus()
	if key == RCGarage.current():
		return
	_builder.build(key)
	_message_left = 0.0
	_message.hide()
	_mark()
	_tell()
	_find_tile()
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
	var to := clampi(robots.find(RCGarage.current()) + by, 0, robots.size() - 1)
	_pick(robots[to])

# Says so when they've gone up.
func _look_at_level() -> void:
	var now := RCLevels.level()
	if now == _level and _leveller == RCPlayer.id():
		return
	if _level and now > _level and _leveller == RCPlayer.id():
		_builder._hud.say("LEVEL %d: robots of up to %d CPU" % [now, RCLevels.cpu(now)])
	_level = now
	_leveller = RCPlayer.id()
	_tell()

## What there is to know about the one that's out.
func _tell() -> void:
	var design := _builder.design
	_accent.queue_redraw()
	_name.text = RCGarage.name_of(RCGarage.current())
	var health := 0.0
	var weight := 0.0
	var many := {}
	for block: RCGrid.Block in design.blocks.values():
		health += block.health if block != design.seat else RCTiers.seat_health(design.rank)
		weight += block.mass
		many[block.kind] = many.get(block.kind, 0) + 1
	var most := RCLevels.budget()
	_cpu.most = most
	_cpu.value = design.cpu
	_cpu.color = RCUi.RED if design.cpu > most else RCUi.AMBER if design.cpu > most * 0.9 else RCUi.CYAN
	_facts["CPU"].text = "%d / %d" % [design.cpu, most]
	_facts["Robo ranking"].text = "T%d   %s" % [design.tier(), RCTiers.says_far(design.rank)]
	_facts["Robo ranking"].add_theme_color_override("font_color", RCTiers.colour(design.tier()))
	_facts["Parts"].text = str(design.blocks.size())
	_facts["Health"].text = _spaced(roundi(health))
	_facts["Weight"].text = _spaced(roundi(weight)) + " kg"
	var guns := PackedStringArray()
	var moves := PackedStringArray()
	var kinds := many.keys()
	kinds.sort()
	for kind: int in kinds:
		var type := RCTiers.part_of(kind)
		var tier := " T%d" % RCTiers.tier_of(kind)
		if RCGrid.is_weapon(type):
			guns.append("%d x %s" % [many[kind], RCTiers.named(kind)])
		elif MOVES.has(type):
			moves.append("%d x %s" % [many[kind], (MOVES[type] if many[kind] > 1 else RCGrid.NAMES[type]) + tier])
	_facts["Weapons"].text = "\n".join(guns) if guns else "None"
	_facts["Moves on"].text = "\n".join(moves) if moves else "Nothing"
	var loose := design.disconnected().size() if design.seat else 0
	_wrong.text = "No pilot seat: it can't be driven" if not design.seat else "%d parts aren't connected to the pilot seat" % loose if loose > 1 else "1 part isn't connected to the pilot seat" if loose else RCLevels.too_big(design.cpu)
	_wrong.visible = _wrong.text != ""
	_info.reset_size()

static func _spaced(number: int) -> String:
	var said := str(number)
	return said if number < 1000 else said.left(-3) + " " + said.right(3) if number < 1000000 else said

func _rename() -> void:
	var key := RCGarage.current()
	if not _open or _name.text.strip_edges() == RCGarage.name_of(key):
		return
	_builder.keep()
	RCGarage.rename(key, _name.text)
	_name.text = RCGarage.name_of(key)
	_builder.refresh_name()
	var tile := _tile_of(key)
	if tile:
		tile.named = _name.text
		tile.refresh()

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
		_builder.part = RCGrid.Part.CUBE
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
