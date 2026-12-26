extends Node3D
## Shows the frame rate and handles fullscreen. The game starts maximised (project.godot); F11 goes to fullscreen and back, and any of these keys can be changed (build/keys.gd).
## Esc opens the graphics settings (build/settings.gd). F3 swaps between the full part models and the slim ones, as the setting does. F1 hides everything that isn't the world itself.

var _asteroids: RCAsteroids
var _settings := RCSettings.new()
var _account := RCAccount.new()
var _triangles := ""
var _count_in := 0.0 # seconds till they're counted again

func _ready() -> void:
	# Cheaper contact shading: looks the same here, and it's the slowest effect in the room.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	# The smoother way of reading the lightmap costs more, and this one is too fine for it to show.
	RenderingServer.lightmaps_set_bicubic_filter(false)
	_asteroids = RCAsteroids.new()
	add_child(_asteroids)
	add_child(RCAtmosphere.new())
	$WindowGlow.show() # only the reflection probe sees it (layer 11): puts the window's shine on the pad
	var lobby := RCLobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	var garage := RCGarageMenu.new()
	garage.name = "Garage"
	add_child(garage)
	var report := RCReport.new()
	report.name = "Report"
	add_child(report)
	var tutorial := RCTutorial.new()
	tutorial.name = "Tutorial"
	garage.open(true)
	add_child(tutorial) # it hears the keys before the garage and the bay do
	_account.name = "Account"
	_account.can_swap = func() -> bool: return not $Drive.active
	_account.can_change = garage.can_swap
	_account.leaving.connect($Builder.keep)
	_account.arrived.connect(garage.was_swapped)
	_account.swapped.connect(garage.was_swapped)
	_account.refused.connect(func(why: String) -> void: $Builder._hud.say("The server wouldn't do that: %s" % why))
	_account.fetched.connect(func(both: String) -> void:
		garage.was_added_to()
		if both:
			$Builder._hud.say("%s was changed on another computer too, so you've got both" % both))
	add_child(_account)
	add_child(_settings) # last, so it hears the keys first

func _exit_tree() -> void:
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or event is InputEventMouse and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if RCKeys.is_it(event, "hide"):
		var bare: bool = not $Builder.bare
		$UI.visible = not bare
		$Builder.set_bare(bare)
		$Drive.sights.visible = not bare
	elif RCKeys.is_it(event, "slim"):
		_settings.change("slim", not RCSettings.value("slim"))
	elif RCKeys.is_it(event, "fullscreen"):
		_settings.change("fullscreen", not RCSettings.value("fullscreen"))

func _process(delta: float) -> void:
	_asteroids.visible = not $Drive.active and RCSettings.value("asteroids") # no need for them in the test area
	_asteroids.set_process(_asteroids.visible)
	_count_in -= delta
	if _count_in <= 0.0:
		_count_in = 0.5
		_triangles = "Triangles: %.2fM drawn, shadows included    %.2fM in robots at full detail" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, RCModels.triangles() / 1e6]
	var size := get_window().size
	var text := "%d FPS at %d x %d    %s: hide all this    %s: %s models    %s: fullscreen    " % [Engine.get_frames_per_second(), size.x, size.y, RCKeys.says("hide"), RCKeys.says("slim"), "slim" if RCModels.slim else "full", RCKeys.says("fullscreen")]
	text += "Esc: settings and controls" if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else "Click to carry on"
	text += "\n" + _triangles
	if $Garage.is_open(): # it has its own frame rate, and says where everything is
		text = ""
	if $Drive.active:
		if $Drive.client:
			$UI/Info.text = "" # net/match_hud.gd says all that's needed
			return
		text += "\n"
		var robot: RCRobot = $Drive.robot
		if $Drive.sky:
			$UI/Info.text = text + "\nLooking from the sky    %s: fly    %s / %s: up / down    %s / %s: fly faster / slower (%d m/s)    %s: back to your robot" % [
				RCKeys.say_all(["fly_ahead", "fly_left", "fly_back", "fly_right"]), RCKeys.says("fly_up"), RCKeys.says("fly_down"), RCKeys.says("closer"), RCKeys.says("further"), roundi($Drive.sky_speed), RCKeys.says("sky")]
			return
		if not robot:
			$UI/Info.text = text + "    Destroyed: back in a moment"
			return
		if robot.hovers:
			text += "    Hover height %.1f m" % robot.target_height
		elif not robot.wheels and not robot.legs.legs and not robot.thrusters:
			text += "    This robot has no wheels, hoverblades, legs or thrusters: press %s and build some on" % RCKeys.says("leave")
		var climbs: bool = robot.hovers or robot.thrusters.any(func(t: RCRobot.Thruster) -> bool: return absf(t.push.y) > 0.5)
		text += RCKeys.fill("\n%s: drive    " % RCKeys.say_all(["ahead", "left", "back", "right"]) + ("{^higher} / {lower_down}: higher / lower    " if climbs else "")
			+ ("{^fire}: fire    {^second}: zoom    {^reload}: reload    " if $Drive.weapons.has_rails() else "{^fire}: heal one ally or hurt an enemy    {^second}: heal all in range    " if $Drive.weapons.has_nano() else "{^fire}: fire    {^second}: zoom    " if robot.weapons else "")
			+ ("Ram enemies with your blades    " if $Drive.weapons.has_blades() else "")
			+ "\n{^flip}: flip upright    {^closer} / {further}: camera distance\n{^sky}: look from the sky    {^leave}: back to building")
	$UI/Info.text = text
