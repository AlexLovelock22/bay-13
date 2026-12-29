extends Camera3D
## The player's view while building: mouse to look, and it flies with the keys in build/keys.gd.
## Esc frees the mouse and a click takes it back. build/drive.gd switches this off and moves the camera itself.

@export var speed := 10.0 ## m/s
@export var acceleration := 40.0
@export var braking := 80.0
@export var sensitivity := 0.15
var look := 1.0 ## How much of that the player wants (build/settings.gd).
var flipped := false ## Mouse forward looks down.
var held := false ## Still, with the mouse free: a menu is open.
var pointing := false ## There's something to click, so a click doesn't take the mouse back (build/drive.gd).
var stick_slow := 1.0 ## How much slower a controller's stick turns it, through sights (build/drive.gd).
var _stick_over := 0.0 # seconds the stick's been held right over
var _yaw := 0.0
var _pitch := 0.0
var _velocity := Vector3.ZERO

func _ready() -> void:
	_yaw = rotation_degrees.y
	_pitch = rotation_degrees.x
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if held:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		_turn(event.relative.x, event.relative.y)
	elif (event is InputEventMouseButton and event.pressed or RCGamepad.is_touch(event)) and not captured and not pointing:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		return
	get_viewport().set_input_as_handled()

func _turn(dx: float, dy: float) -> void:
	_yaw -= dx * sensitivity * look
	_pitch = clampf(_pitch - dy * sensitivity * look * (-1.0 if flipped else 1.0), -89.0, 89.0)
	rotation_degrees = Vector3(_pitch, _yaw, 0.0)

## Turns as far as a controller's right stick says. While driving, build/drive.gd asks for it.
func turn_by_stick(delta: float) -> void:
	if held or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_stick_over = 0.0
		return
	_stick_over = _stick_over + delta if RCGamepad.right().length() > 0.98 else 0.0
	var by: Vector2 = RCGamepad.turn(delta, _stick_over) * RCSettings.value("pad_look") * stick_slow
	if by:
		_yaw -= by.x
		_pitch = clampf(_pitch - by.y * (-1.0 if RCSettings.value("pad_flipped") else 1.0), -89.0, 89.0)
		rotation_degrees = Vector3(_pitch, _yaw, 0.0)

func _process(delta: float) -> void:
	turn_by_stick(delta)
	var want := Vector3.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not RCKeys.chording(): # Ctrl+Z and the like aren't movement
		want = basis.x * RCKeys.axis("fly_right", "fly_left") - basis.z * RCKeys.axis("fly_ahead", "fly_back") + Vector3.UP * RCKeys.axis("fly_up", "fly_down")
		want = want.limit_length() * speed
	_velocity = _velocity.move_toward(want, (acceleration if want else braking) * delta)
	if _velocity:
		position += _velocity * delta
		position.y = maxf(position.y, 0.3)

## Off while driving.
func set_active(on: bool) -> void:
	_velocity = Vector3.ZERO
	set_process(on)
	_yaw = rotation_degrees.y
	_pitch = rotation_degrees.x
