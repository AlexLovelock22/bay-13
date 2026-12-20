class_name RCDrive
extends Node3D
## Takes the robot that was built to the test area (build/arena.gd) and drives it there: the player's controls, chase camera
## and weapons. T goes and comes back. The numbers to tune are here; build/robot.gd and build/weapons.gd use them.

@export_group("Wheels")
@export var wheel_accel := 12.0 ## m/s² at full throttle.
@export var wheel_max_speed := 22.0 ## m/s.
@export var max_steer_angle := 30.0 ## Degrees, for the frontmost wheels; rear ones counter-steer at half this.
@export var steer_speed := 3.0 ## Full locks per second.
@export var steer_return_speed := 5.0
@export var spot_turn_speed := 0.0 ## Degrees per second, steering while standing still. 0 = no turning on the spot; 45 is a slow tank turn.
@export var skid_steer := 0.5 ## Extra left/right throttle split, so robots with one axle can still turn.
@export var wheel_friction := 1.8 ## Traction limit, as a multiple of the wheel's load.
@export var coast_brake := 2.0 ## Slowing down with no throttle, per second.
@export var slow_brake := 30.0 ## The same at walking pace and below, so it comes to a proper stop.
@export var suspension_travel := 0.4 ## How far a wheel drops below its mount into dips.
@export var suspension_compression := 0.2 ## How far bumps push it up.
@export var suspension_rest_drop := 0.04
@export var suspension_sag := 0.35 ## Share of the travel used per robot-weight of extra load. Lower = stiffer.
@export_group("Drift")
@export var drift_start_speed := 11.0
@export var drift_grip := 0.55 ## Sideways grip left at top speed with full steering (1 = no drift).
@export var rear_drift_bias := 1.2
@export_group("Hover")
@export var start_hover_height := 1.2
@export var min_hover_height := 0.5
@export var max_hover_height := 4.0
@export var hover_climb_rate := 3.5
@export var hover_stiffness := 22.0
@export var hover_damping := 7.5
@export var hover_max_lift := 5.0
@export var hover_accel := 24.0
@export var hover_drag := 1.6
@export var hover_yaw_rate := 2.8 ## Turning speed, rad/s (RC26: 1.8). Damping takes about a sixth off.
@export var hover_upright := 10.0
@export var hover_upright_damping := 4.0
@export var hover_bank := 0.3
@export var hover_max_bank := 18.0 ## Degrees.
@export_group("Legs")
@export var leg_walk_speed := 4.0 ## m/s: how fast it sets off.
@export var leg_run_speed := 8.0 ## m/s: what it works up to.
@export var leg_run_up := 1.5 ## Seconds that takes.
@export var leg_accel := 14.0 ## m/s².
@export var leg_grip := 18.0 ## How hard it resists being pushed sideways, m/s².
@export var leg_stride := 1.7 ## Metres each step covers at a slow walk. It grows with speed, to about 2.4 at a run.
@export var leg_step_height := 0.5 ## Metres a foot is lifted. A little more at a run.
@export var leg_turn_rate := 1.7 ## rad/s.
@export var leg_jump := 10.5 ## m/s upwards by the time its feet leave the ground: this jumps about 6 m.
@export var leg_jump_cooldown := 1.0 ## Seconds back on the ground before it can jump again.
@export var leg_push := 80.0 ## m/s²: how hard its legs push off to get there. Lower is a longer, slower push.
@export var leg_stiffness := 60.0 ## How firmly it's held at its height. Lower is softer.
@export var leg_damping := 0.6 ## 1 = no bounce.
@export var leg_upright := 35.0 ## How firmly it's kept level with the ground.
@export_group("Thrusters")
@export var thruster_force := 9000.0 ## Newtons. One lifts about 900 kg.
@export var thruster_max_speed := 32.0 ## m/s: they push less the nearer it gets to this.
@export var thruster_upright := 7.0 ## How firmly they keep it level in the air.
@export var thruster_turn_rate := 1.8 ## rad/s, in the air.
@export_group("Sound")
@export_range(0.0, 4.0) var sound_volume := 1.0 ## Wheels, hoverblades, thrusters and legs together (1 = as in RC26).
@export_group("Weapons")
@export var laser_damage := 100.0 ## Per shot, to the one part it hits. A cube has 100 health.
@export var laser_refire := 0.8 ## Seconds between shots of one SMG. Up to six take turns, so more fire faster.
@export var laser_spread := 0.8 ## Degrees.
@export var laser_swivel := 720.0 ## Swivel speed: how fast the gun can turn, degrees per second. This keeps up with the mouse.
@export var plasma_damage := 150.0 ## At the middle of the blast, fading to nothing at its edge.
@export var plasma_radius := 3.5
@export var plasma_refire := 4.0 ## Seconds between volleys. The charging sound lasts 4.
@export var plasma_speed := 80.0 ## m/s.
@export var plasma_swivel := 150.0 ## Degrees per second: just over a second to turn right round.
@export var rail_damage := 800.0 ## Per shot. Spent on the part it hits, then the ones just behind it. A cube has 100 health.
@export var rail_depth := 3.0 ## Metres: the furthest in it can do damage.
@export var rail_refire := 0.5 ## Seconds between one gun's shot and the next gun's.
@export var rail_reload := 15.0 ## Seconds, however many shots are missing.
@export var rail_swivel := 45.0 ## Degrees per second: two seconds for a quarter turn.
@export var rail_shake := 4.0 ## How hard firing shakes the screen. An SMG is 0.25, a plasma volley up to 1.
@export var rail_zoom := 6.0 ## Times closer while right click is held.
@export var gun_zoom := 2.5 ## The same for SMGs and plasma cannons. Nano healers can't zoom.
@export var nano_heal := 65.0 ## Health a second from each nano healer's beam. A cube has 100, and growing one back takes all of it.
@export var nano_damage := 40.0 ## Health a second each beam takes off an enemy. Less than it heals.
@export var nano_range := 45.0 ## Metres.
@export var nano_swivel := 360.0 ## Degrees per second.
@export_range(0.0, 4.0) var weapon_volume := 1.0 ## 1 = as in RC26.
@export_group("Camera")
@export var camera_distance := 1.0
@export var camera_height := 0.6

var active := false
var robot: RCRobot
var weapons := RCWeapons.new()
var arena: RCArena

@onready var _builder: RCBuilder = $"../Builder"
@onready var _camera: Camera3D = $"../Camera"
var _crosshair := RCCrosshair.new()
var sights := CanvasLayer.new()
var _probe := PhysicsShapeQueryParameters3D.new()
var _firing := false
var _second := false # right click held
var _zoom := 1.0
var _zoom_wanted := 1.0
var _height := 0.6
var _height_wanted := 0.6
var _pivot := Vector3.ZERO
var _shake := 0.0
var _shake_age := 1.0
var _shake_phase := Vector3.ZERO
var _was_view := Transform3D()
var _was_fov := 75.0
var _was_sensitivity := 0.15
var _scoped := false
var _scope := 0.0 # eases from 0 to 1
var _scope_power := 1.0 # the zoom of the guns it was last for
var _hidden: Array[Node3D] = [] # the hangar, while in the test area

func _ready() -> void:
	process_priority = 50 # after the camera, before the pad's reflection
	Engine.physics_ticks_per_second = 120
	var ball := SphereShape3D.new()
	ball.radius = 0.15
	_probe.shape = ball
	_probe.collision_mask = RCRobot.WORLD_LAYER
	var sound := RCDriveAudio.new()
	sound.drive = self
	add_child(sound)
	weapons.drive = self
	add_child(weapons)
	weapons.hit.connect(_crosshair.show_hit)
	add_child(sights)
	_crosshair.drive = self
	_crosshair.hide()
	sights.add_child(_crosshair)
	# Several guns and hits at once add up to more than full volume.
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	_set_running(false)

# --- Coming and going ---

func start() -> void:
	if active or not _builder.has_seat():
		return
	_builder.set_active(false)
	$"../Pad".set_active(false)
	for node in get_parent().get_children():
		if node is Node3D and node.visible and not node in [self, _builder, _camera, $"../Lightmap"]:
			node.hide()
			_hidden.append(node)
	if not arena:
		arena = RCArena.new()
		arena.drive = self
		add_child(arena)
	arena.open()
	robot = RCRobot.new(_builder.design.connected(), self, arena.fx)
	add_child(robot)
	robot.teleport(spawn().translated(Vector3.UP * maxf(-robot.lowest(), 0.0)))
	weapons.arena = arena
	weapons.begin(robot)
	_was_view = _camera.global_transform
	_was_fov = _camera.fov
	_camera.set_active(false)
	_was_sensitivity = _camera.sensitivity
	_scoped = false
	_scope = 0.0
	_camera.fov = FOV
	_camera._yaw = 180.0
	_camera._pitch = -10.0
	_camera._turn(0, 0)
	_shake = 0.0
	_pivot = _seat()
	_firing = false
	_second = false
	active = true
	_crosshair.show()
	_set_running(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func stop() -> void:
	if not active:
		return
	active = false
	_set_running(false)
	_crosshair.hide()
	weapons.end()
	robot.free()
	robot = null
	arena.close()
	for node in _hidden:
		node.show()
	_hidden.clear()
	$"../Pad".set_active(true)
	_camera.fov = _was_fov
	_camera.sensitivity = _was_sensitivity
	_camera.global_transform = _was_view
	_camera.set_active(true)
	_builder.set_active(true)

func _set_running(on: bool) -> void:
	set_process(on)
	set_physics_process(on)

func spawn() -> Transform3D:
	return Transform3D(Basis(), RCArena.PLACE)

# --- Controls ---

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key:
		if not key.pressed or key.echo or key.alt_pressed or key.ctrl_pressed:
			return
		var code := key.physical_keycode if key.physical_keycode else key.keycode
		if not active:
			if code != KEY_T:
				return
			start()
		else:
			match code:
				KEY_T: stop()
				KEY_R when weapons.has_rails(): weapons.reload()
				KEY_R, KEY_F: robot.flip_upright()
				_: return
	elif not active:
		return
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_firing = false
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_scoped = false
			_second = false
			return
		if not event.pressed or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: # the click that brings the mouse back doesn't shoot
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_firing = true
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_scoped = weapons.zoom() > 1.0
			_second = true
		var notch: int = { MOUSE_BUTTON_WHEEL_UP: 1, MOUSE_BUTTON_WHEEL_DOWN: -1 }.get(event.button_index, 0)
		if event.alt_pressed:
			_height_wanted = clampf(_height_wanted + notch * 0.1, 0.0, 2.0)
		else:
			_zoom_wanted = clampf(_zoom_wanted - notch * 0.1, 0.6, 2.0)
	else:
		return
	get_viewport().set_input_as_handled()

static func _axis(plus: Key, minus: Key) -> float:
	return float(Input.is_physical_key_pressed(plus)) - float(Input.is_physical_key_pressed(minus))

func _physics_process(delta: float) -> void:
	if not arena.contains(robot.body.position):
		robot.teleport(spawn()) # got out somehow
	robot.step(delta, _axis(KEY_W, KEY_S), _axis(KEY_D, KEY_A), _axis(KEY_SPACE, KEY_SHIFT))
	arena.step(delta, robot)

func speed_kmh() -> float:
	return robot.body.linear_velocity.length() * 3.6 if active else 0.0

func _process(delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_firing = false
		_scoped = false
		_second = false
	robot.draw(delta)
	arena.draw(delta)
	_move_camera(delta)
	weapons.update(delta, _camera.global_transform, _firing, _second)
	_shake_camera(delta)

# --- Camera ---

const FOV := 58.7 # RC26's 90 degrees across, at 16:9

func _seat() -> Vector3:
	return robot.at * RCGrid.cell_to_godot(Vector3(robot.design.seat.cell))

## RC26's chase camera: further back and higher for bigger robots, and it looks over the robot rather than at it.
func _move_camera(delta: float) -> void:
	var power := weapons.zoom()
	if power > 1.0:
		_scope_power = power
	_scope = move_toward(_scope, float(_scoped and power > 1.0), delta / 0.18)
	var closer := zoom()
	robot.set_unseen(scoped() > 0.5)
	_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(FOV) / 2.0) / closer))
	_camera.sensitivity = _was_sensitivity / closer # so aiming feels the same zoomed in
	_camera._turn(0, 0) # without the last frame's shake
	_zoom = lerpf(_zoom, _zoom_wanted, minf(delta * 10.0, 1.0))
	_height = lerpf(_height, _height_wanted * camera_height / 0.6, minf(delta * 10.0, 1.0))
	_pivot = _pivot.lerp(_seat(), 1.0 - exp(-lerpf(8.0, 20.0, _scope) * delta))
	var from := _pivot + Vector3.UP * (1.5 + robot.extent * 0.4)
	var back := _camera.global_basis.z * (6.0 + robot.extent * 1.6) * camera_distance * _zoom
	var lift := _camera.global_basis.y * (0.8 + robot.extent * 0.35) * _height * camera_distance * _zoom
	# Pull in front of anything in the way.
	_probe.transform = Transform3D(Basis(), from)
	_probe.motion = back + lift
	var clear := get_world_3d().direct_space_state.cast_motion(_probe)
	var behind := from + (back + lift) * (clear[0] if clear else 1.0)
	_camera.global_position = behind.lerp(_pivot + robot.at.basis * robot.lookout(), scoped())

## How far into the sights you are, 0 to 1.
func scoped() -> float:
	return smoothstep(0.0, 1.0, _scope)

## How many times closer things look now.
func zoom() -> float:
	return pow(_scope_power, scoped())

const SHAKE_TIME := 0.25
var _shake_time := SHAKE_TIME

## A quick wobble of this many degrees that dies away, with a small kick up like recoil.
func shake(strength: float, time := SHAKE_TIME) -> void:
	var left := _shake * pow(clampf(1.0 - _shake_age / _shake_time, 0.0, 1.0), 2.0)
	_shake = maxf(strength, left)
	_shake_time = time
	_shake_age = 0.0
	_shake_phase = Vector3(randf(), randf(), randf()) * TAU

func _shake_camera(delta: float) -> void:
	_shake_age += delta
	var left := clampf(1.0 - _shake_age / _shake_time, 0.0, 1.0)
	if left <= 0.0:
		return
	var amount := _shake * left * left * _camera.fov / FOV
	var phase := TAU * 16.0 * _shake_age
	_camera.rotation_degrees += Vector3(0.6 * sin(phase + _shake_phase.x) + 0.5 * left, 0.5 * sin(phase * 1.3 + _shake_phase.y), 0.35 * sin(phase * 0.8 + _shake_phase.z)) * amount
