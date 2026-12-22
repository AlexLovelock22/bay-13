class_name RCState
extends RefCounted
## Where a robot is at one moment and what its player is doing: what's sent to the server and passed on, 60 times a second.

const SIZE := 52 # bytes
const CLOCK := 10000.0 # steps of time a second

var time := 0.0 # seconds, by the sender's own clock
var epoch := 0 # how many times the server has put this player back: anything sent before they knew is ignored
var jumps := 0 # how many times it has been put somewhere else, rather than driven there
var place := Transform3D()
var moving := Vector3.ZERO # how fast its origin is going (not its centre of mass, as a body's own speed is)
var turning := Vector3.ZERO
var throttle := 0.0
var steer := 0.0
var climb := 0.0
var firing := false
var second := false
var reloads := 0 # how many times it has been told to, so a lost message doesn't lose one
var eye := Vector3.ZERO # where they're looking from, next to the robot's origin
var yaw := 0.0
var pitch := 0.0

static func of(robot: RCRobot, controls: RCControls, at_time: float) -> RCState:
	var state := RCState.new()
	var body := robot.body
	state.time = at_time
	state.jumps = robot.jumps
	state.place = body.transform
	state.turning = body.angular_velocity
	state.moving = body.linear_velocity - body.angular_velocity.cross(body.basis * robot.centre())
	state.throttle = controls.throttle
	state.steer = controls.steer
	state.climb = controls.climb
	state.firing = controls.firing
	state.second = controls.second
	state.eye = controls.view.origin - body.position
	var looking := controls.view.basis.get_euler()
	state.yaw = looking.y
	state.pitch = looking.x
	return state

func view() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), place.origin + eye)

func to_bytes() -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_u32(roundi(time * CLOCK))
	out.put_u8(epoch & 255)
	out.put_u8(jumps & 255)
	for i in 3:
		out.put_float(place.origin[i])
	var turn := place.basis.get_rotation_quaternion()
	for part: float in [turn.x, turn.y, turn.z, turn.w]:
		out.put_16(roundi(part * 32767.0))
	for way: Vector3 in [moving, turning]:
		for i in 3:
			out.put_half(way[i])
	for stick: float in [throttle, steer, climb]:
		out.put_8(roundi(clampf(stick, -1.0, 1.0) * 127.0))
	out.put_u8(int(firing) | int(second) << 1 | (reloads & 63) << 2)
	for i in 3:
		out.put_half(eye[i])
	out.put_16(roundi(wrapf(yaw, -PI, PI) / PI * 32767.0))
	out.put_16(roundi(clampf(pitch / PI, -1.0, 1.0) * 32767.0))
	return out.data_array

## Null if it isn't one.
static func from_bytes(bytes: PackedByteArray) -> RCState:
	if bytes.size() != SIZE:
		return null
	var from := StreamPeerBuffer.new()
	from.data_array = bytes
	var state := RCState.new()
	state.time = from.get_u32() / CLOCK
	state.epoch = from.get_u8()
	state.jumps = from.get_u8()
	var where := Vector3(from.get_float(), from.get_float(), from.get_float())
	var turn := Quaternion(from.get_16() / 32767.0, from.get_16() / 32767.0, from.get_16() / 32767.0, from.get_16() / 32767.0)
	state.moving = Vector3(from.get_half(), from.get_half(), from.get_half())
	state.turning = Vector3(from.get_half(), from.get_half(), from.get_half())
	state.throttle = clampf(from.get_8() / 127.0, -1.0, 1.0)
	state.steer = clampf(from.get_8() / 127.0, -1.0, 1.0)
	state.climb = clampf(from.get_8() / 127.0, -1.0, 1.0)
	var buttons := from.get_u8()
	state.firing = (buttons & 1) != 0
	state.second = (buttons & 2) != 0
	state.reloads = buttons >> 2
	state.eye = Vector3(from.get_half(), from.get_half(), from.get_half())
	state.yaw = from.get_16() / 32767.0 * PI
	state.pitch = from.get_16() / 32767.0 * PI
	if not (where.is_finite() and state.moving.is_finite() and state.turning.is_finite() and state.eye.is_finite()) or turn.length_squared() < 0.5:
		return null
	state.place = Transform3D(Basis(turn.normalized()), where)
	return state

## Part of the way from this one to a later one.
func blend(to: RCState, share: float) -> RCState:
	var state := _copy()
	var span := to.time - time
	state.place.origin = _curve(place.origin, moving * span, to.place.origin, to.moving * span, share)
	state.place.basis = Basis(place.basis.get_rotation_quaternion().slerp(to.place.basis.get_rotation_quaternion(), share))
	state.moving = moving.lerp(to.moving, share)
	state.turning = turning.lerp(to.turning, share)
	state.eye = eye.lerp(to.eye, share)
	state.yaw = lerp_angle(yaw, to.yaw, share)
	state.pitch = lerpf(pitch, to.pitch, share)
	return state

## A guess at where it'll be a moment later.
func ahead(seconds: float) -> RCState:
	var state := _copy()
	state.place.origin += moving * seconds
	var turn := turning * seconds
	if turn.length_squared() > 0.000001:
		state.place.basis = Basis(turn.normalized(), turn.length()) * place.basis
	return state

func _copy() -> RCState:
	var state := RCState.new()
	state.time = time
	state.epoch = epoch
	state.jumps = jumps
	state.place = place
	state.moving = moving
	state.turning = turning
	state.throttle = throttle
	state.steer = steer
	state.climb = climb
	state.firing = firing
	state.second = second
	state.reloads = reloads
	state.eye = eye
	state.yaw = yaw
	state.pitch = pitch
	return state

# Through both places, at the speed it was really going in each.
static func _curve(a: Vector3, a_way: Vector3, b: Vector3, b_way: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return a * (2 * t3 - 3 * t2 + 1) + a_way * (t3 - 2 * t2 + t) + b * (3 * t2 - 2 * t3) + b_way * (t3 - t2)
