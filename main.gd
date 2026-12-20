extends Node3D
## Shows the frame rate and handles fullscreen. The game starts maximised (project.godot); F11 goes to fullscreen and back.
## F4 swaps between the two hangars.
## Esc opens the graphics settings (build/settings.gd). F1 hides everything that isn't the world itself.

const HANGARS := ["res://main.tscn", "res://bay13.tscn"]
static var _view := Transform3D() # where you were looking from, kept when changing hangars
static var _changed := false
var _asteroids: RCAsteroids
var _settings := RCSettings.new()

func _ready() -> void:
	# Cheaper contact shading: looks the same here, and it's the slowest effect in the room.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	if _changed:
		_changed = false
		$Camera.global_transform = _view
		$Camera.set_active(true) # it takes up the new direction
	if scene_file_path == "res://bay13.tscn":
		_asteroids = RCAsteroids.new()
		add_child(_asteroids)
		add_child(RCAtmosphere.new())
	if has_node("WindowGlow"):
		$WindowGlow.show() # only the reflection probe sees it (layer 11): puts the window's shine on the pad
	add_child(_settings) # last, so it hears the keys first

func _exit_tree() -> void:
	get_tree().paused = false

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_F1 and has_node("Builder"):
		var bare: bool = not $Builder.bare
		$UI.visible = not bare
		$Builder.set_bare(bare)
		$Drive.sights.visible = not bare
	elif key == KEY_F4 and scene_file_path in HANGARS and not $Drive.active:
		_view = $Camera.global_transform
		_changed = true
		get_tree().change_scene_to_file.call_deferred(HANGARS[1 - HANGARS.find(scene_file_path)])
	elif key == KEY_F11:
		_settings.change("fullscreen", not RCSettings.value("fullscreen"))

func _process(_delta: float) -> void:
	if _asteroids and has_node("Drive"): # no need for them in the test area
		_asteroids.visible = not $Drive.active and RCSettings.value("asteroids")
		_asteroids.set_process(_asteroids.visible)
	var size := get_window().size
	var text := "%d FPS at %d x %d    F1: hide all this    F11: fullscreen    F4: other hangar    " % [Engine.get_frames_per_second(), size.x, size.y]
	text += "Esc: settings" if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else "Click to carry on"
	if not has_node("Builder"):
		text += "\nmain_realtime has no building: run main.tscn"
	elif $Drive.active:
		text += "\n%d km/h" % $Drive.speed_kmh()
		var robot: RCRobot = $Drive.robot
		if robot.hovers:
			text += "    Hover height %.1f m" % robot.target_height
		elif not robot.wheels and not robot.legs.legs and not robot.thrusters:
			text += "    This robot has no wheels, hoverblades, legs or thrusters: press T and build some on"
		text += "\nWASD: drive    %s%sF: flip upright    Wheel: camera distance    T: back to building" % [
			"Space / Shift: higher / lower    " if robot.hovers or robot.thrusters.any(func(t: RCRobot.Thruster) -> bool: return absf(t.push.y) > 0.5) else "", "Left click: fire    Right click: zoom    R: reload    " if $Drive.weapons.has_rails() else "Left click: fire    " if robot.weapons else ""]
	$UI/Info.text = text
