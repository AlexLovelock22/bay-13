class_name RCDriveAudio
extends Node3D
## The sound of the robot being driven: RC26's loops and mix, from RCRobot.cpp (UpdateHoverAudio, UpdateWheelAudio).
## One set per robot, not per part, crossfaded all the time:
##   hovers: idle holds it up, power fades in over it with effort, momentum is the rush of air by speed
##   wheels: rolling by speed, crossfading into skidding when sliding or turning hard

const FADE_OUT := 0.3 # seconds, when driving stops
const MIX_SPEED := 6.0
const SLOWING := 3.0 # how fast the sound follows the robot slowing down: lower = a longer wind-down after a crash

var drive: RCDrive
var mix := {} # loop -> its level before sound_volume, 0..1
var _players := {}
var _hover_speed := 0.0 # 0..1, as heard: eased, so hitting a wall winds the sound down instead of cutting it
var _wheel_speed := 0.0
var _rolling := 0.0
var _skidding := 0.0
var _fade := 0.0
var _thrust := 0.0
var _light := AudioStreamPlayer3D.new() # the thump as thrusters light
var _steps: Array[AudioStreamPlayer3D] = []
var _next_step := 0
var _jump := AudioStreamPlayer3D.new()
var _step_wait := 0.0

func _ready() -> void:
	process_priority = 60 # after the robot has moved
	for loop: String in ["hover_idle", "hover_power", "hover_momentum", "wheel_roll", "wheel_skid", "thruster"]:
		var player := AudioStreamPlayer3D.new()
		player.stream = load("res://audio/%s.wav" % loop)
		# RC26 plays these at full volume within 15 m, and the camera never gets further away than that.
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		player.bus = RCSound.ENGINES
		player.volume_linear = 0.0
		add_child(player)
		_players[loop] = player
		mix[loop] = 0.0

func _process(delta: float) -> void:
	if drive.robot:
		_fade = 1.0
		global_position = drive.robot.middle()
		for loop: String in mix:
			mix[loop] = 0.0
		if drive.robot.hovers:
			_mix_hovers(delta)
		if drive.robot.wheels:
			_mix_wheels(delta)
		if drive.robot.thrusters:
			_mix_thrusters(delta)
		_play_steps(delta)
	elif _fade > 0.0:
		_fade = maxf(_fade - delta / FADE_OUT, 0.0)
		_hover_speed = 0.0
		_wheel_speed = 0.0
		_thrust = 0.0
		_rolling = 0.0
		_skidding = 0.0
	else:
		return
	for loop: String in _players:
		var player: AudioStreamPlayer3D = _players[loop]
		var wanted: bool = _fade > 0.0 and mix[loop] > 0.0 or (player.playing and drive.robot != null)
		player.volume_linear = mix[loop] * _fade * drive.sound_volume
		if wanted != player.playing:
			if wanted:
				player.play()
			else:
				player.stop()

## A footstep for each foot that comes down, or one louder one for several at once.
func _play_steps(delta: float) -> void:
	_step_wait = maxf(_step_wait - delta, 0.0)
	if drive.robot.legs.jumped:
		drive.robot.legs.jumped = false
		_jump.stream = load("res://audio/leg_jump.wav")
		_jump.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		_jump.bus = RCSound.ENGINES
		_jump.volume_linear = 0.3 * drive.sound_volume
		if not _jump.is_inside_tree():
			add_child(_jump)
		_jump.play()
	var landings := drive.robot.legs.landings
	if not landings or _step_wait > 0.0:
		return
	if not _steps:
		for i in 8:
			var made := AudioStreamPlayer3D.new()
			made.stream = load("res://audio/leg_step_%d.wav" % (i % 4 + 1))
			made.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			made.bus = RCSound.ENGINES
			add_child(made)
			_steps.append(made)
	var player := _steps[_next_step]
	_next_step = (_next_step + 1) % _steps.size()
	player.volume_linear = 0.22 * landings.max() * minf(sqrt(landings.size()), 1.6) * drive.sound_volume
	player.pitch_scale = randf_range(0.93, 1.07)
	player.play()
	landings.clear()
	_step_wait = 0.045

func _mix_hovers(delta: float) -> void:
	var velocity := drive.robot.body.linear_velocity
	var effort := drive.robot.hover_effort
	_hover_speed = _follow(_hover_speed, clampf(Vector2(velocity.x, velocity.z).length() / 15.0, 0.0, 1.0), delta)
	var speed := _hover_speed
	var level := 0.3 * 0.2 * clampf(0.75 + 0.05 * drive.robot.hovers.size(), 0.8, 1.15) # a few more blades sound a little bigger
	var pitch := 1.0 + 0.12 * effort + 0.05 * speed
	_play("hover_idle", level * (1.0 - 0.75 * effort), pitch)
	_play("hover_power", level * effort, pitch)
	_play("hover_momentum", level * 2.0 * pow(speed, 1.5), 0.85 + 0.3 * speed) # its recording is much quieter

func _mix_wheels(delta: float) -> void:
	var velocity := drive.robot.body.linear_velocity
	var forward := absf(velocity.dot(drive.robot.body.basis.z))
	var sideways := absf(velocity.dot(drive.robot.body.basis.x))
	_wheel_speed = _follow(_wheel_speed, clampf(forward / drive.tune.wheel_max_speed, 0.0, 1.0), delta)
	var speed := _wheel_speed
	var grounded := float(drive.robot.wheels_on_ground) / drive.robot.wheels.size()
	var turning := clampf(sideways / 5.0 + absf(drive.robot.steer) * speed * 0.8, 0.0, 1.0) * grounded
	var blend := minf(delta * MIX_SPEED, 1.0)
	_rolling = lerpf(_rolling, pow(speed, 0.7) * grounded * (1.0 - 0.4 * turning), blend)
	_skidding = lerpf(_skidding, turning, blend)
	_play("wheel_roll", 0.25 * _rolling, 0.8 + 0.4 * speed)
	_play("wheel_skid", 0.2 * _skidding, 0.9 + 0.2 * speed)

func _mix_thrusters(delta: float) -> void:
	_thrust = lerpf(_thrust, drive.robot.thrust_effort, 1.0 - exp(-9.0 * delta))
	var hard := clampf(_thrust, 0.0, 1.0)
	if drive.robot.thruster_lit:
		drive.robot.thruster_lit = false
		if not _light.is_inside_tree():
			_light.stream = load("res://audio/thruster_light.wav")
			_light.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			_light.bus = RCSound.ENGINES
			add_child(_light)
		_light.volume_linear = 0.16 * sqrt(drive.robot.thrust_size) * drive.sound_volume
		_light.pitch_scale = randf_range(0.94, 1.06) * lerpf(1.4, 1.0, drive.robot.thrust_size)
		_light.play()
	_play("thruster", 0.11 * minf(sqrt(_thrust), 1.8) if _thrust > 0.01 else 0.0, (0.75 + 0.35 * hard) * lerpf(1.35, 1.0, drive.robot.thrust_size))

## Speeding up is heard as it happens; slowing down, however sudden, is smooth.
func _follow(heard: float, speed: float, delta: float) -> float:
	return speed if speed > heard else lerpf(heard, speed, 1.0 - exp(-SLOWING * delta))

func _play(loop: String, level: float, pitch: float) -> void:
	mix[loop] = level
	_players[loop].pitch_scale = pitch
