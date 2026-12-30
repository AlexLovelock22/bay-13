class_name RCSettings
extends CanvasLayer
## The settings, on Esc: graphics, audio, mouse and view, and the controls page (build/keys_menu.gd). Changes show at once behind the menu and are kept in user://settings.cfg.
## Anything that needs one can ask RCSettings.value("shadows"); what's made later than this menu asks as it's made.

const FILE := "user://settings.cfg"
const OFF_ON := [["Off", false], ["On", true]]
const LOUD := { low = 0.0, high = 1.0, step = 0.05, says = "%d%%", times = 100.0 }
const TURN := { low = 0.1, high = 3.0, step = 0.05, says = "%.2f", times = 1.0 }
const DEAD := { low = 0.02, high = 0.4, step = 0.01, says = "%d%%", times = 100.0 }
const WIDE := { low = 70.0, high = 120.0, step = 1.0, says = "%d°", times = 1.0 }
## Tab -> its sections. Controls is a page of its own.
const TABS := {
	"Graphics": ["DISPLAY", "ROBOTS", "LIGHTING", "ATMOSPHERE"],
	"Audio": ["VOLUME", "WHEN YOU'RE AWAY"],
	"Mouse and view": ["MOUSE", "VIEW"],
	"Controller": ["AIMING", "STICKS"],
	"Player": ["WHO YOU ARE"],
	"Controls": [],
}
## Section -> rows of: key, name, choices (name, value) or a slider's range, what it starts as, what it does.
const ROWS := {
	"WHO YOU ARE": [], # your name, which isn't kept with these: _add_name()
	"DISPLAY": [
		["fullscreen", "Fullscreen", OFF_ON, false, "Fills the whole screen, and runs a good deal faster than a window. {^fullscreen} does the same."],
		["vsync", "VSync", OFF_ON, false, "Stops the picture tearing, but holds the frame rate to your monitor's."],
		["fps_limit", "FPS limit", [["60", 60], ["120", 120], ["144", 144], ["240", 240], ["None", 0]], 0, "Keeps the graphics card cooler and quieter."],
		["thread", "Draw on its own thread", OFF_ON, true, "Much faster in big fights. It's new, so turn it off if the game crashes or draws things wrong. It changes the next time you start the game."],
		["fps", "Show FPS", OFF_ON, false, "How many frames a second the game's drawing, in the top left corner."],
		["scale", "Render resolution", [["50%", 0.5], ["67%", 0.67], ["75%", 0.75], ["85%", 0.85], ["100%", 1.0]], 1.0, "Draws the world smaller and enlarges it. Lower is much faster, and softer. Menus stay sharp."],
		["ground", "Grass and stones", [["Low", 0], ["Medium", 1], ["High", 2]], 2, "How thick they are on the breaker's yard's ground, and how far off you see them."],
		["effects", "Fight effects", [["Low", 0], ["Medium", 1], ["High", 2]], 2, "How many sparks, scorch marks, tyre tracks and ripples there are at once, and how much of the grass hoverblades blow about. Lower helps most in big fights."],
		["smoothing", "Anti-aliasing", [["Off", 0], ["FXAA", 1], ["MSAA 2x", 2], ["MSAA 4x", 4]], 2, "Smooths jagged edges. Both MSAA choices use FXAA as well."],
	],
	"ROBOTS": [
		["slim", "Slim models", OFF_ON, false, "Robot parts with far fewer triangles. Faster, and hard to tell apart unless you're right up close."],
	],
	"LIGHTING": [
		["contact", "Contact shading", OFF_ON, true, "Soft darkening where surfaces meet. The river map has its own, which is always on."],
		["glow", "Glow", OFF_ON, true, "Bright lights bleed a little into what's round them."],
		["blur", "Motion blur", [["Off", 0.0], ["A little", 0.008], ["More", 0.016]], 0.0, "Smears whatever rushes past while you drive. Your own robot stays sharp, and building never has it."],
		["shadows", "Shadows", [["Off", 0], ["Low", 1], ["High", 2]], 2, "Robots' shadows, and how sharp and far-reaching the map's are."],
		["reflections", "Floor reflections", [["Off", 0.0], ["Low", 0.25], ["Medium", 0.5], ["High", 1.0]], 0.5, "The hangar mirrored in the build pad and the floor. It draws the room twice, so this is a costly one."],
	],
	"ATMOSPHERE": [
		["shafts", "Light shafts", OFF_ON, true, "Beams through Bay 13's window and under its lamps."],
		["mist", "Floor mist", OFF_ON, true, "Drifting mist by Bay 13's window and blast door."],
		["dust", "Dust in the bay", OFF_ON, true, "Specks floating in Bay 13's air."],
		["pollen", "Pollen and dust", OFF_ON, true, "Specks drifting over the breaker's yard that catch the sun."],
		["space", "Space clouds and ships", OFF_ON, true, "Clouds among the asteroids, and a freighter now and then."],
		["asteroids", "Asteroids", OFF_ON, true, "The ones outside Bay 13's window."],
	],
	"VOLUME": [
		["volume", "Everything", LOUD, 1.0, "The whole game. Let go of a slider to hear how loud it is now."],
		["volume_weapons", "Weapons", LOUD, 1.0, "Guns, hits, explosions and healing."],
		["volume_engines", "Engines", LOUD, 1.0, "Wheels, hoverblades, thrusters and footsteps."],
		["volume_bay", "Building and menus", LOUD, 1.0, "The build gun, and the menus' own clicks and clunks."],
	],
	"WHEN YOU'RE AWAY": [
		["mute_away", "Mute in the background", OFF_ON, false, "Goes silent while you're in another window."],
	],
	"MOUSE": [
		["mouse", "Sensitivity", TURN, 1.0, "How far you turn as the mouse moves, building and driving."],
		["zoomed", "Zoomed in", TURN, 1.0, "On top of the one above, through a gun's sights. At 1.00 things cross the screen just as fast as they do unzoomed."],
		["flipped", "Invert up and down", OFF_ON, false, "Push the mouse forward to look down."],
	],
	"AIMING": [
		["pad_look", "Look speed", TURN, 1.0, "How fast the right stick turns you, building and driving."],
		["pad_zoomed", "Zoomed in", TURN, 1.0, "On top of the one above, through a gun's sights. At 1.00 things cross the screen just as fast as they do unzoomed."],
		["pad_flipped", "Invert up and down", OFF_ON, false, "Push the right stick up to look down."],
	],
	"STICKS": [
		["pad_dead_left", "Left dead zone", DEAD, 0.15, "How far the left stick moves before it does anything. Turn it up if your robot creeps by itself."],
		["pad_dead_right", "Right dead zone", DEAD, 0.1, "The same for the right stick. Turn it up if your view drifts by itself."],
		["pad_buzz", "Vibration", OFF_ON, true, "A light buzz as you shoot and when you're hit."],
	],
	"VIEW": [
		["view", "Field of view, driving", WIDE, 90.0, "How much you see from side to side, on a widescreen monitor. Sights always zoom in just as far."],
		["bay_view", "Field of view, building", WIDE, 107.0, "The same, in the bay."],
		["tree", "Tech tree", [["Compact", "compact"], ["Every tier", "full"]], "full", "Every tier has a box of its own, or each part has one box with its five tiers inside."],
		["hints", "Key hints, building", [["Off", "off"], ["A few", "few"], ["All", "all"]], "few", "The keys along the bottom of the screen in the bay. They're always all on the Controls tab."],
	],
}
## What each preset sets. The display settings other than anti-aliasing, the grass and fight effects are left alone.
const PRESETS := {
	"Low": { ground = 0, effects = 0, slim = true, smoothing = 1, contact = false, glow = true, shadows = 1, reflections = 0.0, shafts = false, mist = false, dust = false, pollen = false, space = false, asteroids = true },
	"Medium": { ground = 1, effects = 1, slim = false, smoothing = 1, contact = false, glow = true, shadows = 1, reflections = 0.25, shafts = true, mist = false, dust = true, pollen = true, space = false, asteroids = true },
	"High": { ground = 2, effects = 2, slim = false, smoothing = 2, contact = true, glow = true, shadows = 2, reflections = 0.5, shafts = true, mist = true, dust = true, pollen = true, space = true, asteroids = true },
}
const TIP := "Point at a setting to see what it does."
const SLIDER_TIP := "Right click a slider to put it back where it started."
const VOLUMES := { volume = &"Master", volume_weapons = RCSound.WEAPONS, volume_engines = RCSound.ENGINES, volume_bay = RCSound.BAY }
const TOP := 84.0 # how far down the pages start, under the tabs, on a screen 1080 high

static var _values := {}

var _root := Control.new()
var _panel := RCPlate.new()
var _about := RCInventory._text(16, RCInventory.QUIET)
var _fps := RCInventory._text(18, RCInventory.ACCENT)
var _keys := RCKeysMenu.new()
var _complaint := RCComplaint.new()
var _report: Button
var _buttons := {} # key -> its buttons, in order
var _preset_buttons := {}
var _sliders := {} # key -> its slider and the label that says what it's at
var _title := RCUi.Title.new()
var _tabs := HBoxContainer.new()
var _tab_buttons := {}
var _pages := {} # tab -> what's on it
var _tab := "Graphics"
var _away := false
var _named := LineEdit.new()
var back: Button ## What Esc does as well. build/pad_menus.gd puts the key on it.
var _account_shown := Callable() # puts what it says about signing in right

static func value(key: String) -> Variant:
	if not _values:
		_load()
	return _values[key]

static func _load() -> void:
	var file := ConfigFile.new()
	file.load(FILE) # if there isn't one yet, everything starts as it's set above
	for rows: Array in ROWS.values():
		for row: Array in rows:
			var kept: Variant = file.get_value("graphics", row[0], row[3])
			if row[2] is Dictionary:
				_values[row[0]] = clampf(kept, row[2].low, row[2].high) if kept is float else row[3]
				continue
			var known: bool = row[2].any(func(choice: Array) -> bool: return typeof(choice[1]) == typeof(kept) and choice[1] == kept)
			_values[row[0]] = kept if known else row[3]

## How big the picture for lamps' shadows is. There are none out on the maps, and it's big.
static func lamp_shadows(outdoors: bool) -> int:
	return 0 if outdoors else 8192 if value("shadows") == 2 else 4096

## What a setting's at, in the words the menu uses.
static func said(row: Array) -> String:
	if row[2] is Dictionary:
		return row[2].says % snappedf(value(row[0]) * row[2].times, 0.01)
	for choice: Array in row[2]:
		if choice[1] == value(row[0]):
			return choice[0]
	return ""

## A field of view setting, as the up and down angle that cameras go by.
static func lens(key: String) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(value(key)) / 2.0) * 9.0 / 16.0))

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		AudioServer.set_bus_mute(0, _away and value("mute_away"))

func _ready() -> void:
	layer = 20
	process_mode = PROCESS_MODE_ALWAYS # the test area stops while it's open
	_build()
	apply()

func change(key: String, to: Variant) -> void:
	value(key)
	_values[key] = to
	_changed()

func _changed() -> void:
	_save()
	apply()
	_mark()

func _save() -> void:
	var file := ConfigFile.new()
	for key: String in _values:
		file.set_value("graphics", key, _values[key])
	file.save(FILE)
	_keep_thread()

# Godot has to know this as it starts, before any of the game runs, so it's kept where project.godot says to look.
func _keep_thread() -> void:
	var file := ConfigFile.new()
	file.set_value("rendering", "driver/threads/thread_model", 2 if value("thread") else 1) # separate, or safe
	file.save("user://drawing.cfg")

# --- What they do ---

## The ones on sliders. They change many times a second while one's dragged, so nothing slow goes in here.
func _apply_sliders() -> void:
	for key: String in VOLUMES:
		RCSound.set_volume(VOLUMES[key], value(key))
	AudioServer.set_bus_mute(0, _away and value("mute_away"))
	var camera := $"../Camera"
	camera.look = value("mouse")
	camera.flipped = value("flipped")
	var drive := get_node_or_null("../Drive") as RCDrive
	if not (drive and drive.active):
		camera.fov = lens("bay_view")
	elif not drive.sky:
		drive.aim_lens()

func apply() -> void:
	_apply_sliders()
	var main := get_parent()
	var window := get_window()
	var full := window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if value("fullscreen") != full:
		window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN if value("fullscreen") else Window.MODE_MAXIMIZED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value("vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = value("fps_limit")
	var view := get_viewport()
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if value("scale") < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = value("scale")
	view.msaa_3d = { 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X }.get(value("smoothing"), Viewport.MSAA_DISABLED)
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if value("smoothing") else Viewport.SCREEN_SPACE_AA_DISABLED

	if RCModels.slim != value("slim"):
		RCModels.use_slim(value("slim"))
	var environment: Environment = main.get_node("Environment").environment
	var drive := main.get_node_or_null("Drive") as RCDrive
	environment.ssao_enabled = value("contact") and not (drive and drive.active) # it has its own (RCDrive._set_sky)
	environment.glow_enabled = value("glow")
	if drive and drive.active: # it puts it on and takes it off itself (RCDrive._set_sky)
		RCMotionBlur.use($"../Camera", value("blur"))
	if main.has_node("RobotLight"):
		main.get_node("RobotLight").shadow_enabled = value("shadows") > 0
	view.positional_shadow_atlas_size = lamp_shadows(drive and drive.active)
	# A lamp's shadow takes two places side by side. In a quarter with only one it doesn't fit, and it's drawn again every frame.
	view.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
	view.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
	RenderingServer.directional_shadow_atlas_set_size(4096 if value("shadows") == 2 else 2048, true)
	if main.has_node("Drive") and main.get_node("Drive").arena:
		main.get_node("Drive").arena.set_shadows()
		main.get_node("Drive").arena.fx.set_detail(value("effects"))
		if main.get_node("Drive").arena.fx.pollen:
			main.get_node("Drive").arena.fx.pollen.visible = value("pollen")
		if main.get_node("Drive").active:
			RCGrass.set_detail(main.get_node("Drive").arena, value("ground"))
	if main.has_node("Pad"):
		main.get_node("Pad").set_quality(value("reflections"))
	for child in main.get_children():
		if child is RCAtmosphere:
			child.refresh()

# --- The menu ---

func is_open() -> bool:
	return _root.visible

func open() -> void:
	_root.show()
	_named.text = RCPlayer.named()
	if _account_shown:
		_account_shown.call()
	_mark()
	_report.visible = has_node("../Drive") and RCComplaint.can($"../Drive".client)
	_show_tab(_tab)
	$"../Camera".held = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = has_node("../Drive") and $"../Drive".active and not $"../Drive".client

func close() -> void:
	_named.release_focus()
	_save() # in case a slider's still being dragged
	_root.hide()
	_keys.hide()
	_complaint.hide()
	RCSound.menu("close")
	$"../Camera".held = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false

func _show_tutorial() -> void:
	if $"../Drive".active:
		_about.text = "Go back to the bay first: the tutorial starts from the garage."
		return
	if RCPlayer.is_nobody():
		_about.text = "Sign in first: the tutorial's in your garage."
		return
	close()
	$"../Tutorial".start()

func _show_tab(tab: String) -> void:
	_named.release_focus()
	_tab = tab
	for one: String in _tab_buttons:
		_paint(_tab_buttons[one], one == tab)
	_panel.visible = tab != "Controls"
	if tab == "Controls":
		_centre()
		_keys.open()
		return
	_keys.hide()
	for one: String in _pages:
		_pages[one].visible = one == tab
	_title.text = tab.to_upper()
	_tip()
	_panel.reset_size()
	_centre()
	_panel.arrive()

func _tip() -> void:
	_about.text = TIP if _tab in ["Graphics", "Player"] else TIP + " " + SLIDER_TIP

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var pad := RCGamepad.is_press(event, [JOY_BUTTON_START, JOY_BUTTON_B] if is_open() else [JOY_BUTTON_START]) # as Esc
	if not key and not pad: # build/pad_menus.gd has the rest of the controller's
		return
	if pad or key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		if is_open() and _complaint.visible:
			_complaint.hide()
		elif is_open():
			close()
		elif has_node("../Builder") and ($"../Builder"._hud.inventory.is_open() or $"../Builder"._hud.accents.is_open()):
			return # closes that instead
		elif RCChatBox.typing and not pad or has_node("../Lobby") and ($"../Lobby".is_open() or $"../Garage".is_busy()):
			return
		else:
			open()
	elif is_typing() or not is_open() or RCKeys.is_it(key, "fullscreen") or not key.pressed:
		return
	get_viewport().set_input_as_handled() # nothing gets built or driven from behind the menu

func _process(_delta: float) -> void:
	if is_open():
		_fps.text = "%d FPS" % Engine.get_frames_per_second()

func _build() -> void:
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.hide()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.2) # light, so you can see what a setting does
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_root.add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	_panel.add_child(rows)
	var top := HBoxContainer.new()
	rows.add_child(top)
	top.add_child(_title)
	top.add_child(_fps)

	for tab: String in TABS:
		var button := _button(_tabs, tab, _show_tab.bind(tab))
		button.custom_minimum_size = Vector2(172, 40)
		button.add_theme_font_size_override("font_size", 18)
		_tab_buttons[tab] = button
		if TABS[tab]:
			_pages[tab] = VBoxContainer.new()
			_pages[tab].add_theme_constant_override("separation", 7)
			rows.add_child(_pages[tab])
	_tabs.add_theme_constant_override("separation", 8)
	var presets := _row(_pages["Graphics"], "Preset", "Sets everything below Display at once, and anti-aliasing, grass and fight effects. High is how the game starts.")
	for preset: String in PRESETS:
		_preset_buttons[preset] = _button(presets, preset, func() -> void:
			value("glow") # loads them, if nothing has yet
			_values.merge(PRESETS[preset], true)
			_changed())
	for tab: String in _pages:
		for section: String in TABS[tab]:
			_add_section(_pages[tab], section)
	_add_name(_pages["Player"])
	rows.add_child(HSeparator.new())
	_about.custom_minimum_size = Vector2(760, 46)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_about)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(bottom)
	var reports := "Shows a file of how the game has run here: your hardware, settings, frame rates and any errors. It isn't sent anywhere."
	for button: Button in [_button(bottom, "Tutorial", _show_tutorial), _button(bottom, "Reports", func() -> void: $"../Report".show_file()), _button(bottom, "Quit game", func() -> void: get_tree().quit()), _button(bottom, "Back  (Esc)", close)]:
		button.custom_minimum_size.x = 184
		_paint(button, false)
	back = bottom.get_child(-1)
	_report = _button(bottom, "Report or mute", func() -> void: _complaint.open($"../Drive".client))
	_report.custom_minimum_size.x = 184
	bottom.move_child(_report, 0)
	RCConfirm.redden(_report, 0.4)
	_report.mouse_entered.connect(func() -> void: _about.text = "Tells the game's staff about somebody you've met in this match, so they can have a look, or hides what they say in chat.")
	bottom.get_child(1).mouse_entered.connect(func() -> void: _about.text = "Shows you round the garage again: unlocking parts, printing them, and getting in and out of build mode.")
	bottom.get_child(2).mouse_entered.connect(func() -> void: _about.text = reports)
	_root.add_child(_keys)
	_keys.left.connect(close)
	_root.add_child(_tabs) # over the pages
	_root.add_child(_complaint)
	_panel.resized.connect(_centre)
	_tabs.resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)

## Other players see it.
func _add_name(into: Container) -> void:
	_named.max_length = RCLink.NAME_LENGTH
	RCLobby.style_field(_named)
	_row(into, "Your name", "What everyone else in a match sees. It changes the next time you join one.").add_child(_named)
	_named.focus_exited.connect(_keep_name)
	_named.text_submitted.connect(func(_text: String) -> void: _named.release_focus())
	if RCAccount.is_offered():
		_add_account(into)

func _add_account(into: Container) -> void:
	var account: RCAccount = $"../Account"
	var row := _row(into, "Steam account", "Keeps your robots, points, cores and parts on the server as well as on this computer, so they're there on any other you sign in on. Your name becomes your Steam one each time you sign in. Signing in is done on Steam's own page, in your web browser.")
	var says := RCUi.text(16, RCInventory.QUIET, 600)
	row.add_child(says)
	var stop := _button(row, "Sign out", account.sign_out)
	var go := _button(row, "Sign in", func() -> void:
		if account.state in [RCAccount.ASKING, RCAccount.WAITING]:
			account.cancel()
		else:
			account.start())
	for button: Button in [stop, go]:
		button.custom_minimum_size.x = 150
		_paint(button, button == go)
	var more := RCInventory._text(15, RCInventory.QUIET)
	more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	more.custom_minimum_size.x = 760
	into.add_child(more)
	var show_it := func() -> void:
		var state := account.state
		says.text = { RCAccount.ASKING: "One moment", RCAccount.WAITING: "Code  %s" % account.code, RCAccount.ARRIVING: "Getting what's yours" }.get(state,
			"" if state != RCAccount.IN else "Not saved to the server yet" if account.behind else "Signed in, all saved")
		says.add_theme_color_override("font_color", RCUi.AMBER if state == RCAccount.WAITING or account.behind and state == RCAccount.IN else RCInventory.QUIET)
		go.visible = not state in [RCAccount.IN, RCAccount.ARRIVING]
		go.text = "Cancel" if state in [RCAccount.ASKING, RCAccount.WAITING] else "Sign in again" if state == RCAccount.LAPSED else "Sign in with Steam"
		stop.visible = state in [RCAccount.IN, RCAccount.LAPSED]
		more.text = "Sign in on the page that's opened in your web browser. It should show the same code as here." if state == RCAccount.WAITING else account.trouble
		more.visible = more.text != ""
		_named.text = RCPlayer.named() if not _named.has_focus() else _named.text
		_panel.reset_size()
	account.changed.connect(show_it)
	_account_shown = func() -> void: # nobody's swapped for somebody else in the middle of a match
		for button: Button in [stop, go]:
			button.disabled = $"../Drive".active
			button.modulate.a = 0.35 if button.disabled else 1.0
		show_it.call()
	_account_shown.call_deferred()

func _keep_name() -> void:
	var to := _named.text.strip_edges()
	if to:
		RCPlayer.set_named(to)
	_named.text = RCPlayer.named()

## Their name is being typed, so the keys are letters.
func is_typing() -> bool:
	return is_open() and _named.has_focus()

func _add_section(into: Container, section: String) -> void:
	var heading := RCInventory._text(15, RCInventory.ACCENT)
	heading.text = section
	into.add_child(heading)
	for row: Array in ROWS[section]:
		var right := _row(into, row[1], row[4])
		if row[2] is Dictionary:
			_add_slider(right, row)
			continue
		_buttons[row[0]] = []
		for choice: Array in row[2]:
			_buttons[row[0]].append(_button(right, choice[0], change.bind(row[0], choice[1])))

func _add_slider(into: Container, row: Array) -> void:
	var key: String = row[0]
	var slider := RCSlider.new()
	slider.low = row[2].low
	slider.high = row[2].high
	slider.step = row[2].step
	slider.start = row[3]
	slider.group = VOLUMES.get(key, &"")
	into.add_child(slider)
	var at := RCUi.text(17, RCInventory.ACCENT, 600)
	at.custom_minimum_size.x = 58
	at.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	into.add_child(at)
	_sliders[key] = [slider, at]
	slider.moved.connect(func(to: float) -> void:
		_values[key] = to
		at.text = said(row)
		_apply_sliders())
	slider.dropped.connect(func() -> void:
		_save()
		if slider.group:
			RCSound.sample(slider.group))

## A setting's name, with room on the right for its choices.
func _row(into: Container, named: String, about: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.mouse_entered.connect(func() -> void: _about.text = RCKeys.fill(about))
	into.add_child(row)
	var label := RCInventory._text(17, Color.WHITE)
	label.text = named
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row

static func _button(into: Control, named: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = named
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.custom_minimum_size = Vector2(88, 0)
	button.add_theme_font_override("font", RCUi.font(600))
	button.add_theme_font_size_override("font_size", 15)
	RCUi.enliven(button)
	button.pressed.connect(pressed)
	into.add_child(button)
	return button

static func _paint(button: Button, chosen: bool) -> void:
	var back := Color(0.07, 0.30, 0.37, 0.95) if chosen else RCUi.FRAME.lightened(0.06)
	var border := RCInventory.ACCENT if chosen else RCUi.EDGE
	button.add_theme_stylebox_override("normal", RCInventory._box(back, border, 5))
	button.add_theme_stylebox_override("hover", RCInventory._box(back.lightened(0.12), border if chosen else Color(RCInventory.ACCENT, 0.5), 5))
	button.add_theme_stylebox_override("pressed", RCInventory._box(back.lightened(0.2), RCInventory.ACCENT, 5))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE if chosen else RCInventory.QUIET)

## Lights up what's chosen.
func _mark() -> void:
	for rows: Array in ROWS.values():
		for row: Array in rows:
			if row[2] is Dictionary:
				_sliders[row[0]][0].value = value(row[0])
				_sliders[row[0]][1].text = said(row)
				continue
			for i in row[2].size():
				_paint(_buttons[row[0]][i], row[2][i][1] == value(row[0]))
	for preset: String in PRESETS:
		_paint(_preset_buttons[preset], PRESETS[preset].keys().all(func(key: String) -> bool: return value(key) == PRESETS[preset][key]))

func _centre() -> void:
	var view := _root.get_viewport_rect().size
	place(_panel, view)
	_tabs.scale = Vector2.ONE * minf(view.y / 1080.0, view.x / (_tabs.size.x + 40.0))
	_tabs.position = Vector2((view.x - _tabs.size.x * _tabs.scale.x) / 2.0, 30.0 * view.y / 1080.0)

## Puts a page under the tabs, the same share of the screen at any resolution.
static func place(page: Control, view: Vector2) -> void:
	page.scale = Vector2.ONE * minf(minf(view.y / 1080.0, view.y / (page.size.y + TOP + 12.0)), view.x / (page.size.x + 24.0))
	page.position = Vector2((view.x - page.size.x * page.scale.x) / 2.0, TOP * view.y / 1080.0)
