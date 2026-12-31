class_name RCLegs
extends RefCounted
## Walks a robot on its legs. The legs hold the body up and push it along; the feet are planted on the ground and stay
## there while the body moves over them, until it's their turn to lift and step ahead. Neighbours take turns.
##
## Everything is worked out from the ground each foot finds under the robot (its own down, not the world's) and that
## ground's slope. The numbers to tune are in build/tuning.gd.

const UP_REACH := 0.9    # metres above its mount a leg looks for ground from
const DOWN_REACH := 1.6  # and below where its sole stands, for tier 4's, as are all these: others go by how long they are
const SPLAY := 30.0      # degrees the first and last legs of a side point away from the middle ones
const STEEPEST := 0.4    # how much of a surface has to face the robot's up for a foot to stand on it
const CROUCH := 0.16      # seconds it winds up before it jumps
const CROUCH_RUN := 0.26 # the same at a full run: its feet have to gather under it
const SETTLED := 1.1     # metres from its usual place a foot is left where it is while the robot stands still
const FOOTING := 0.5     # metres past the area between its feet its weight can be before it starts to tip
const TIPPING := 0.6     # and how much further before nothing holds it level
const BRACE := 55.0      # degrees a leg can turn from straight out to get its foot nearer the robot's weight
const TUCKS: Array[float] = [1.0, 0.75, 0.5] # how far out a foot can stand, as shares of its usual place
const TWIST := 1.3       # radians the body turns over a planted foot before it has to step
const SWIM_FROM := 0.12  # how much of the robot has to be under water for it to swim rather than walk on the bottom
const SWIM_UNTIL := 0.06 # and how little for it to stand again
const STROKE := Vector2(1.3, 0.6) # metres a swimming foot goes, back and forth and up and down
const STRETCH := 1.8     # metres from where it stands at rest that a foot is dragged before it steps out of turn

const YAW_OUT := RCLegSize.YAW_OUT
const ONE: Array[float] = [0.0]

class Leg:
	var block: RCGrid.Block
	var size: RCLegSize
	var root: Transform3D
	var walking: Vector3   # the middle of its stride: nearer its pivot, so it swings well past it both ways
	var home: Vector3      # where its sole stands at rest, on the robot
	var stand: Vector3     # the same, or further in when there's something higher to stand on there
	var tuck := 1.0
	var turn := 0.0        # when in the stride it steps, 0 to 1
	var ground := Vector3.ZERO # under its home
	var normal := Vector3.UP
	var grounded := false
	# The foot, in the world
	var foot := Vector3.ZERO
	var was := Vector3.ZERO # one physics step ago
	var sole := Vector3.UP # which way its sole faces away from
	var heading := Vector3.BACK
	var planted := false
	var pushing := false   # still on the ground as the body leaps away from it
	var stepping := false
	var beat := 0.0        # where it is in its own stride, 0 to 1: it steps at 0
	var fresh := true      # it hasn't stepped since the robot stood still
	var overdue := false   # it has waited a whole stride for its foot to get far enough behind
	var waiting := false   # it's its turn, but a leg beside it is in the air
	var beside: Array[Leg] = [] # next to it going round the robot: they take turns with it
	var due := false
	var gathered := false  # it's had its step for this jump
	var from := Vector3.ZERO
	var from_sole := Vector3.UP
	var from_heading := Vector3.BACK
	var step_time := 0.2
	var along := 0.0       # how far through its step it is, 0 to 1

var legs: Array[Leg] = []
var on_ground := 0
var pace := 0.0            # 0 walking, 1 running
var jumped := false        # since this was last looked at, for the sound
var landings: Array[float] = [] # how hard each foot came down since they were last taken, for the sound

var balance := 1.0         # 1 standing level, 0 nothing to keep it from tipping over

var _robot: RCRobot
var _sole := 0.0          # how far below their mounts its legs stand. With different ones it's in between, so that it's level
var _share := 1.0         # how long the shortest is, next to tier 4's
var _ray := PhysicsRayQueryParameters3D.new()
var _slope := Vector3.UP
var _able := 1.0
var _walk := 0.0           # 0 its feet are spread to stand, 1 closer in to walk
var _ride := 0.0           # how far above its usual height it's held
var _stride := 0.0
var _dip := 0.6           # how far down it can crouch before its belly touches
var _air := 0.0            # seconds since it last touched the ground
var _falling := 0.0        # how fast, m/s
var _crouch := 0.0         # seconds until it jumps
var _push := 0.0           # seconds it has left to push off in
var _rest := 0.0           # seconds on the ground until it can jump again
var _leap := 0.0           # seconds its feet stay off the ground after that
var _wound := CROUCH       # how long this crouch takes altogether
var _slam := 0.0           # how hard it came down from a jump, 0 to 1
var _landing := 0.0        # seconds it's braced for, after touching down
var _driven := false       # someone's steering it
var _space_was := false
var swimming := false
var _swim := 0.0          # where it is in its swimming stroke, 0 to TAU
var _idle := true

func _init(robot: RCRobot) -> void:
	_robot = robot
	_ray.collision_mask = RCRobot.WORLD_LAYER

func add(block: RCGrid.Block) -> void:
	var leg := Leg.new()
	leg.block = block
	leg.size = RCLegSize.of(block.kind)
	leg.root = RCGrid.model_transform(block)
	legs.append(leg)

## Works out where each foot stands and whose turn is when: needs all the legs, so call it when they change.
func arrange() -> void:
	if not legs:
		return
	var sides := {}
	var middle := Vector3.ZERO
	var lowest := INF
	_sole = 0.0
	_share = INF
	for leg in legs:
		_sole += leg.size.sole / legs.size()
		_share = minf(_share, leg.size.share)
		lowest = minf(lowest, leg.root.origin.y)
		sides.get_or_add(Vector3i(leg.root.basis.z.round()), []).append(leg)
		middle += leg.root.origin / legs.size()
	for side: Array in sides.values():
		var across: Vector3 = side[0].root.basis.x # along the side of the robot
		side.sort_custom(func(a: Leg, b: Leg) -> bool: return a.root.origin.dot(across) < b.root.origin.dot(across))
	# With too few legs, or all at one end, they turn to get their feet nearer its weight: no further than they have to.
	var centre := _robot.centre()
	var best := INF
	var best_turn := 0.0
	for turn: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		_spread(sides.values(), centre, turn)
		var off := _off_balance(legs.map(func(leg: Leg) -> Vector2: return Vector2(leg.home.x - centre.x, leg.home.z - centre.z))).length()
		if off < best - 0.05:
			best = off
			best_turn = turn
		if off < 0.1:
			break
	_spread(sides.values(), centre, best_turn)
	_dip = clampf(_robot._solid_low - (lowest + _sole) - 0.1, 0.05, 0.75)
	# Going round the robot, every other leg steps together: six legs make two tripods, four step in diagonal pairs.
	var round := legs.duplicate()
	round.sort_custom(func(a: Leg, b: Leg) -> bool: return atan2(a.home.x - middle.x, a.home.z - middle.z) < atan2(b.home.x - middle.x, b.home.z - middle.z))
	for i in round.size():
		round[i].turn = 0.5 * (i % 2) + 0.03 * (i / 2) # not quite at once
		round[i].beside.clear()
		for other: int in [posmod(i - 1, round.size()), (i + 1) % round.size()]:
			if other % 2 != i % 2: # with an odd number of legs, the first and last step together
				round[i].beside.append(round[other])

## Where the feet stand at rest. turn is how far each side's legs turn towards the robot's weight, 0 to 1.
func _spread(sides: Array, centre: Vector3, turn: float) -> void:
	for side: Array in sides:
		var out: float = side.map(func(leg: Leg) -> float: return leg.size.ankle_at.x - YAW_OUT).min()
		var offset := 0.0
		for leg: Leg in side:
			offset += (centre - leg.root.origin).dot(leg.root.basis.x) / side.size()
		var towards := asin(clampf(offset / out, -0.95, 0.95)) * turn
		var apart := INF
		for i in range(1, side.size()):
			apart = minf(apart, side[i].root.origin.distance_to(side[i - 1].root.origin))
		var spread := clampf(2.5 - apart, 0.6, sin(deg_to_rad(SPLAY)) * out) # legs close together keep their feet out of each other's way
		for i in side.size():
			var leg: Leg = side[i]
			var angle := deg_to_rad(SPLAY) * (2.0 * i / (side.size() - 1) - 1.0) if side.size() > 1 else 0.0
			var swing := clampf(asin(spread / out) * signf(angle) * (absf(angle) / deg_to_rad(SPLAY)) + towards, -deg_to_rad(BRACE), deg_to_rad(BRACE))
			var far := leg.size.ankle_at.x - YAW_OUT
			leg.walking = leg.root * Vector3(sin(swing) * far, _sole, YAW_OUT + cos(swing) * far)
			angle = clampf(angle + towards, -deg_to_rad(BRACE), deg_to_rad(BRACE))
			leg.home = leg.root * Vector3(sin(angle) * far, _sole, YAW_OUT + cos(angle) * far)
			leg.stand = _tucked(leg, leg.tuck)

## From its weight, at zero, to the nearest of the area between its feet. Zero if it's over that.
static func _off_balance(feet: Array) -> Vector2:
	if feet.is_empty():
		return Vector2.ZERO
	if feet.size() >= 3:
		var hull := Geometry2D.convex_hull(PackedVector2Array(feet))
		if Geometry2D.is_point_in_polygon(Vector2.ZERO, hull):
			return Vector2.ZERO
	var nearest: Vector2 = feet[0]
	for i in feet.size():
		for j in i:
			var point := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, feet[i], feet[j])
			if point.length_squared() < nearest.length_squared():
				nearest = point
	return nearest

func reset(at: Transform3D) -> void:
	balance = 1.0
	_slope = at.basis.y
	pace = 0.0
	_leap = 0.0
	_crouch = 0.0
	_push = 0.0
	_rest = 0.0
	for leg in legs:
		leg.foot = at * leg.home
		leg.was = leg.foot
		leg.sole = at.basis.y
		leg.heading = at.basis * leg.root.basis.z
		leg.planted = false
		leg.stepping = false
		leg.pushing = false
		leg.waiting = false
	_air = 0.0

# --- Walking ---

## Its feet stay as they are for a step.
func hold() -> void:
	for leg in legs:
		leg.was = leg.foot

func step(delta: float, throttle: float, climb: float, state: PhysicsDirectBodyState3D) -> void:
	var tune := _robot.tune
	var body := _robot.body
	var space := state.get_space_state()
	var at := body.transform
	var up := at.basis.y
	var centre := at.origin + state.center_of_mass
	var velocity := state.linear_velocity
	var turning := state.angular_velocity
	on_ground = 0
	swimming = _robot.wet > (SWIM_UNTIL if swimming else SWIM_FROM)
	if swimming: # its feet don't look for the bottom: it swims (RCRobot._paddle pushes it along)
		for leg in legs:
			leg.was = leg.foot
		_swim_legs(delta, throttle, at)
		return
	var slope := Vector3.ZERO
	for leg in legs:
		leg.was = leg.foot
		var hit := _find_ground(leg, space, at, up)
		leg.grounded = not hit.is_empty() and _leap <= 0.0
		if leg.grounded:
			leg.ground = hit.position
			leg.normal = hit.normal
			slope += hit.normal
			on_ground += 1
	if _push > 0.0:
		_push_off(delta, at, state)
		return
	_leap = maxf(_leap - delta, 0.0)
	if on_ground == 0:
		_air += delta
		_dangle(delta, at, velocity, state)
		if state.get_contact_count() > 0:
			_scrabble(delta, throttle, climb, at, state)
		return
	if _air > 0.15 and velocity.dot(up) < -2.0: # coming down: it sinks into the landing, then stands back up
		_falling = maxf(_falling, -velocity.dot(up))
	_air = 0.0
	_slope = _towards(_slope, slope.normalized(), 1.0 - exp(-12.0 * delta))

	# Jumping: it crouches, then pushes off. Shift keeps it low.
	var space_now := climb > 0.5
	_rest = maxf(_rest - delta, 0.0)
	if space_now and not _space_was and _crouch <= 0.0 and _rest <= 0.0 and on_ground * 2 >= legs.size():
		_wound = lerpf(CROUCH, CROUCH_RUN, clampf(velocity.slide(_slope).length() / tune.leg_run_speed, 0.0, 1.0))
		_crouch = _wound
		for leg in legs:
			leg.gathered = false
	_space_was = space_now
	var ride := -_dip if _crouch > 0.0 or climb < -0.5 else 0.0
	_ride = lerpf(_ride, ride, 1.0 - exp(-(30.0 if _crouch > 0.0 else 5.5) * delta))
	if _crouch > 0.0:
		_crouch -= delta
		if _crouch <= 0.0:
			_push = 0.45
			_rest = tune.leg_jump_cooldown
			_falling = 0.0
			jumped = true
			for leg in legs:
				leg.pushing = leg.grounded # a foot in the middle of a step is put down to push with
				_robot.fx.stomp(leg.ground if leg.grounded else leg.foot, _slope, 1.4)
			return

	# What its legs can hold up, and whether its weight is over them. If it isn't, it tips over that way.
	var strength := 0.0
	for leg in legs:
		if leg.grounded:
			strength += RCGrid.LEG_CARRY[leg.block.tier] / body.mass
	var along := at.basis.z.slide(_slope).normalized()
	var beside := along.cross(_slope)
	var feet := []
	for leg in legs:
		if leg.grounded:
			var place := at * leg.home - centre
			feet.append(Vector2(place.dot(beside), place.dot(along)))
	var off := _off_balance(feet)
	balance = move_toward(balance, clampf(1.0 - (off.length() - FOOTING) / TIPPING, 0.0, 1.0), delta * 5.0)
	off = off.limit_length(maxf(off.length() - FOOTING, 0.0))
	var able := minf(strength, 1.0) * balance # 1 walking properly, less dragging itself
	_able = able
	var dragging := able < 0.95 and state.get_contact_count() > 0
	body.physics_material_override.friction = 0.2 if dragging and _driven else 0.7

	# How fast: it starts at a walk, and works up to a run while it keeps going.
	var forward := at.basis.z.slide(_slope).normalized()
	var across := forward.cross(_slope)
	var speed := velocity.dot(forward)
	var steer := _robot.steer
	_driven = absf(throttle) > 0.05 or absf(steer) > 0.05
	if absf(throttle) > 0.05: # when it stops, its feet stay as they are
		_walk = move_toward(_walk, 1.0, delta * 3.0)
	var top := 1.0 - 0.45 * absf(steer)
	if absf(throttle) > 0.05 and throttle * speed > tune.leg_walk_speed * 0.5:
		pace = move_toward(pace, top * smoothstep(0.5, 1.0, able), delta / tune.leg_run_up * (3.0 if pace > top else 1.0))
	else:
		pace = move_toward(pace, 0.0, delta * 1.5)
	var wanted := throttle * lerpf(tune.leg_walk_speed, tune.leg_run_speed, pace) * (0.6 if throttle < 0.0 else 1.0) * lerpf(0.4, 1.0, able)
	var authority := lerpf(0.45, 1.0, able)
	var ahead := clampf((wanted - speed) * 5.0, -tune.leg_accel * 1.5, tune.leg_accel)
	var aside := clampf(-velocity.dot(across) * 7.0, -tune.leg_grip, tune.leg_grip)
	var push := forward * ahead + across * aside

	# Each leg is a spring between the body and the ground. Legs in the air carry less, which rocks the body as it walks.
	_landing = maxf(_landing - delta, 0.0)
	var most := (9.0 if _landing > 0.0 or _falling > 0.0 else 4.0) * RCRobot.GRAVITY
	most *= clampf((strength - 1.0) * 5.0, 0.0, 1.0)
	var carrying := 0.0
	var weights := 0.0
	for leg in legs:
		if leg.grounded:
			weights += 0.75 if leg.stepping else 1.0
	var damping := 2.0 * tune.leg_damping * sqrt(tune.leg_stiffness)
	var hold := RCRobot.GRAVITY * minf(strength, 1.0) * lerpf(0.5, 1.0, balance) # tipping over, the ground takes the rest
	var stiffness := tune.leg_stiffness
	var pull := hold
	if _crouch > 0.0: # it pulls itself down, rather than sinking
		stiffness *= 5.0
		damping = 2.0 * sqrt(stiffness)
		pull *= 4.0
	for leg in legs:
		if not leg.grounded:
			continue
		var mount := at * leg.root.origin
		var share := body.mass * (0.75 if leg.stepping else 1.0) / weights
		var height := (mount - leg.ground).dot(_slope)
		var rising := (velocity + turning.cross(mount - centre)).dot(_slope)
		if height > 0.3 - _sole: # out of reach: it carries nothing until it's come down
			body.apply_force(-_slope * hold * share, mount - at.origin)
			continue
		carrying += share / body.mass
		if _falling > 0.0:
			_ride = -minf(_falling * 0.08, _dip)
			_landing = 0.35
			_slam = minf(_falling / 10.0, 1.0)
			_robot.fx.shake(_robot, 0.9 * _slam, 0.3)
			_falling = 0.0
		var lift := clampf(stiffness * (_ride - _sole - height) - damping * rising, -pull, most)
		body.apply_force(_slope * lift * share, mount - at.origin)
	# Its weight, and what drives it. On anything too steep to stand on, its weight slides it back down.
	var held := Vector3.UP * hold if _slope.y > 0.55 else _slope * hold * maxf(_slope.y, 0.0)
	body.apply_central_force((held + push * authority) * body.mass)
	body.apply_torque((beside * off.x + along * off.y).cross(_slope * hold * carrying * body.mass))

	# Kept level with the ground, leaning a little into what it's doing.
	var windup := forward * -0.16 if _crouch > 0.0 else Vector3.ZERO # nose up
	var lean := (_slope + windup + (push * 0.010 + across * steer * absf(speed) * 0.006).limit_length(0.12)).normalized()
	var twist := up.cross(lean) * tune.leg_upright * balance * minf(strength, 1.0) - turning.slide(_slope) * 1.5 * sqrt(tune.leg_upright) * lerpf(0.15, 1.0, balance)
	twist += _slope * (-steer * lerpf(tune.leg_turn_rate, tune.leg_turn_rate * 0.6, pace) - turning.dot(_slope)) * 8.0
	body.apply_torque(state.inverse_inertia_tensor.inverse() * twist * authority)

	_move_feet(delta, space, at, centre, velocity, turning)

## Its feet stay where they are and its legs straighten, driving the body up until it's going fast enough to leave.
func _push_off(delta: float, at: Transform3D, state: PhysicsDirectBodyState3D) -> void:
	var body := _robot.body
	var tune := _robot.tune
	var velocity := state.linear_velocity
	_push -= delta
	var missing := tune.leg_jump * lerpf(0.35, 1.0, _able) - velocity.dot(_slope)
	if missing < 0.2 or _push <= 0.0: # as good as there
		_push = 0.0
		_leap = 0.35
	else:
		body.apply_central_force((_slope * minf(tune.leg_push, missing / delta) + Vector3.UP * RCRobot.GRAVITY) * body.mass)
	var lean := (_slope - at.basis.z.slide(_slope).normalized() * 0.08).normalized()
	var twist := at.basis.y.cross(lean) * tune.leg_upright * balance - state.angular_velocity.slide(_slope) * 1.5 * sqrt(tune.leg_upright)
	body.apply_torque(state.inverse_inertia_tensor.inverse() * twist)
	for leg in legs:
		_hang(leg, delta, at, velocity)

## Lying on its belly with its feet in the air: it can still push itself along, turn and jump, to get off whatever it's on.
func _scrabble(delta: float, throttle: float, climb: float, at: Transform3D, state: PhysicsDirectBodyState3D) -> void:
	var body := _robot.body
	var tune := _robot.tune
	var forward := Vector3(at.basis.z.x, 0, at.basis.z.z).normalized()
	var push := forward * clampf((throttle * tune.leg_walk_speed * 0.4 - state.linear_velocity.dot(forward)) * 5.0, -tune.leg_accel, tune.leg_accel) if absf(throttle) > 0.05 else Vector3.ZERO
	var twist := Vector3.UP * (-_robot.steer * tune.leg_turn_rate * 0.6 - state.angular_velocity.y) * 8.0 if absf(_robot.steer) > 0.05 else Vector3.ZERO
	if push or twist: # its legs take most of its weight, or it would be stuck fast
		body.apply_central_force((push + Vector3.UP * RCRobot.GRAVITY * 0.7) * body.mass)
		body.apply_torque(state.inverse_inertia_tensor.inverse() * twist)
	_rest = maxf(_rest - delta, 0.0)
	if climb > 0.5 and not _space_was and _rest <= 0.0:
		_rest = tune.leg_jump_cooldown
		body.apply_central_impulse(Vector3.UP * minf(tune.leg_jump * 0.8, 6.0) * body.mass)
		_leap = 0.25
	_space_was = climb > 0.5

func _tucked(leg: Leg, tuck: float) -> Vector3:
	return (leg.root * Vector3(0, _sole, YAW_OUT)).lerp(leg.home.lerp(leg.walking, _walk), tuck)

## Where a leg should stand. Usually its usual place, but further in if the ground there is higher or there's none further
## out: so it steps up onto things narrower than the robot, instead of straddling them.
func _find_ground(leg: Leg, space: PhysicsDirectSpaceState3D, at: Transform3D, up: Vector3) -> Dictionary:
	var best := {}
	var best_tuck := leg.tuck
	var best_height := 0.0
	for tuck in TUCKS:
		var hit := _look(space, at * _tucked(leg, tuck), up)
		if not hit:
			continue
		# Staying as it is needs less of a reason than changing.
		var height: float = hit.position.dot(up) + (0.15 if tuck == leg.tuck else 0.0)
		if not best or height > best_height + 0.3:
			best = hit
			best_tuck = tuck
			best_height = height
	leg.tuck = best_tuck
	leg.stand = _tucked(leg, best_tuck)
	return best

## What a foot over that spot would stand on.
func _look(space: PhysicsDirectSpaceState3D, sole: Vector3, up: Vector3) -> Dictionary:
	_ray.from = sole + up * (UP_REACH - _sole)
	_ray.to = sole - up * DOWN_REACH * _share
	var hit := space.intersect_ray(_ray)
	return hit if hit and hit.normal.dot(up) > STEEPEST else {}

func _move_feet(delta: float, space: PhysicsDirectSpaceState3D, at: Transform3D, centre: Vector3, velocity: Vector3, turning: Vector3) -> void:
	if _crouch > 0.0:
		_gather(delta, space, at, velocity)
		return
	# The fastest any foot's place is moving over the ground, going along or turning, sets the rhythm.
	var fastest := 0.0
	var restless := false
	for leg in legs:
		fastest = maxf(fastest, _drift(leg, at, centre, velocity, turning).length())
		restless = restless or leg.stepping or not leg.planted or leg.foot.distance_to(leg.ground) > SETTLED
	# Each footfall rocks the body a little. That mustn't count as moving, or standing still it would tap its feet for ever.
	var moving := fastest > (0.15 if _driven else 0.6)
	var quick := clampf(fastest / _robot.tune.leg_run_speed, 0.0, 1.0)
	var standing := lerpf(0.66, 0.5, minf(quick * 1.6, 1.0)) # share of the stride a foot is on the ground
	var length := minf(_robot.tune.leg_stride + fastest * 0.09, 2.5) * _share # metres it's carried back meanwhile
	var rate := clampf(fastest * standing / length, 0.9, 4.0) # strides a second
	var swing := (1.0 - standing) / rate # seconds a foot is in the air
	var spin := absf(turning.dot(_slope))
	if not moving and not restless:
		_idle = true
	else:
		if _idle:
			_stride = 0.0
			for leg in legs:
				leg.beat = fposmod(-leg.turn, 1.0)
				leg.fresh = true
				leg.overdue = false
				leg.due = false
				leg.waiting = false
		_idle = false
		_stride = fposmod(_stride + rate * delta, 1.0)
	for leg in legs:
		if not leg.grounded:
			_hang(leg, delta, at, velocity)
			continue
		var away := leg.foot.distance_to(leg.ground)
		var drift := _drift(leg, at, centre, velocity, turning)
		# Feet that move less, like the ones on the inside of a turn, step less often instead of taking small steps. The
		# rest keep to the common rhythm.
		var cycle := 1.0 / rate
		if moving:
			cycle = maxf(cycle, minf(minf(length / maxf(drift.length(), 0.01), TWIST / maxf(spin, 0.01)) + swing, 1.6))
		var own := cycle * rate > 1.2
		if not _idle:
			var behind := 0.0 if own else fposmod(_stride - leg.turn - leg.beat + 0.5, 1.0) - 0.5
			leg.beat = fposmod(leg.beat + (1.0 / cycle + behind * 1.5) * delta, 1.0)
		var due := not _idle and leg.beat < 0.5
		var needed := moving and (_driven or away > 0.3) or away > SETTLED
		leg.overdue = needed and (leg.overdue or leg.waiting and due and not leg.due)
		leg.waiting = needed and (leg.waiting or due and not leg.due)
		# Its turn or not, it doesn't lift until its foot has gone most of the way back: no short steps as the rhythm changes.
		var behind_it := (at * leg.stand - leg.foot).dot(drift.normalized())
		var ready := leg.fresh or leg.overdue or not moving or behind_it > 0.6 * drift.length() * (cycle - swing) * 0.5
		# Stretched too far, it steps anyway, unless its foot is ahead and the body is on its way to it.
		var strained := away > (STRETCH + 0.6 if moving and behind_it < -0.7 * away else STRETCH) * leg.size.share
		if not leg.planted and not leg.stepping: # coming down to land
			_lift(leg, 0.13)
		elif leg.planted and ((leg.waiting and ready or strained) and not _beside_is_up(leg) or away > (STRETCH + 1.0) * leg.size.share):
			_lift(leg, swing)
		leg.due = due
		if not leg.stepping:
			continue
		# It aims ahead of where it stands at rest, by half of how far the body will carry it back.
		var home := at * leg.stand + drift * (1.0 - leg.along) * leg.step_time
		var hit := _look(space, home + (drift * (cycle - swing) * 0.5).limit_length(1.4 * leg.size.share), at.basis.y)
		var target: Vector3 = hit.position if hit else leg.ground
		var normal: Vector3 = hit.normal if hit else leg.normal
		var facing := (at.basis * leg.root.basis.z).rotated(_slope, turning.dot(_slope) * (cycle - swing) * 0.5)
		if _swing(leg, delta, target, normal, facing, _robot.tune.leg_step_height + 0.15 * quick) and moving:
			_robot.body.apply_central_impulse(-_slope * _robot.body.mass * 0.35 / legs.size()) # its weight comes down on it

## Winding up to jump: each foot takes one quick, low step, half of them and then the other half, to where the body will
## be as it pushes off. Standing still they're mostly there already, and stay put.
func _gather(delta: float, space: PhysicsDirectSpaceState3D, at: Transform3D, velocity: Vector3) -> void:
	var ahead := velocity.slide(_slope) * (_crouch + 0.1)
	for leg in legs:
		if not leg.grounded:
			_hang(leg, delta, at, velocity)
			continue
		var hit := _look(space, at * leg.stand + ahead, at.basis.y)
		var target: Vector3 = hit.position if hit else leg.ground
		var normal: Vector3 = hit.normal if hit else leg.normal
		if not leg.gathered:
			if not leg.planted: # already in the air: it comes straight down there
				leg.gathered = true
				_lift(leg, _crouch * 0.6)
			elif leg.turn < 0.5 or _crouch < _wound * 0.5:
				leg.gathered = true
				if leg.foot.distance_to(target) > 0.35:
					_lift(leg, _crouch * (0.5 if leg.turn < 0.5 else 0.95))
		if leg.stepping:
			_swing(leg, delta, target, normal, at.basis * leg.root.basis.z, 0.25)

## Carries a foot on through its step. True as it lands.
func _swing(leg: Leg, delta: float, target: Vector3, normal: Vector3, facing: Vector3, height: float) -> bool:
	leg.along = minf(leg.along + delta / leg.step_time, 1.0)
	var t := smoothstep(0.0, 1.0, leg.along)
	var rise := maxf((target - leg.from).dot(_slope), 0.0)
	leg.foot = leg.from.lerp(target, t) + _slope * (height + rise * 0.5) * sin(leg.along * PI)
	leg.sole = _towards(leg.from_sole, normal, t)
	leg.heading = _towards(leg.from_heading, facing.slide(leg.sole).normalized(), t)
	if leg.along < 1.0:
		return false
	leg.stepping = false
	leg.planted = true
	leg.foot = target
	var slam := minf(_falling / 10.0, 1.0) if _falling > 0.0 else _slam if _landing > 0.0 else 0.0
	landings.append(0.55 + 0.45 * pace + 0.7 * slam)
	_robot.fx.stomp(target, normal, 0.5 + 0.5 * pace + 2.0 * slam)
	return true

func _beside_is_up(leg: Leg) -> bool:
	for other in leg.beside:
		if other.stepping and other.along < 0.8:
			return true
	return false

## How fast a foot's place moves over the ground.
func _drift(leg: Leg, at: Transform3D, centre: Vector3, velocity: Vector3, turning: Vector3) -> Vector3:
	return (velocity + turning.cross(at * leg.stand - centre)).slide(_slope)

func _lift(leg: Leg, seconds: float) -> void:
	leg.stepping = true
	leg.planted = false
	leg.waiting = false
	leg.overdue = false
	leg.fresh = false
	leg.along = 0.0
	leg.step_time = maxf(seconds, 0.09)
	leg.from = leg.foot
	leg.from_sole = leg.sole
	leg.from_heading = leg.heading

func _dangle(delta: float, at: Transform3D, velocity: Vector3, state: PhysicsDirectBodyState3D) -> void:
	pace = move_toward(pace, 0.0, delta * 0.3)
	_walk = move_toward(_walk, 0.0, delta * 3.0)
	_slope = _towards(_slope, Vector3.UP, 1.0 - exp(-3.0 * delta))
	for leg in legs:
		_hang(leg, delta, at, velocity)

	# Its nose comes up as it rises and dips as it falls, and it straightens out on the way.
	if state.get_contact_count() == 0:
		var nose := at.basis.z.slide(Vector3.UP).normalized() * -clampf(velocity.y * 0.022, -0.16, 0.16)
		var twist := at.basis.y.cross((Vector3.UP + nose).normalized()) * 26.0 - Vector3(state.angular_velocity.x, 0, state.angular_velocity.z) * 7.0
		_robot.body.apply_torque(state.inverse_inertia_tensor.inverse() * twist)

## Swimming: each foot goes round and round, back low through the water and forward high, sole first on the way back. Opposite
## legs take turns, as in walking. It strokes faster with the throttle, the outside legs harder in a turn, and slowly treads water
## otherwise.
func _swim_legs(delta: float, throttle: float, at: Transform3D) -> void:
	pace = move_toward(pace, 0.0, delta * 1.5)
	_walk = move_toward(_walk, 0.0, delta * 3.0)
	_slope = _towards(_slope, Vector3.UP, 1.0 - exp(-3.0 * delta))
	_air = 0.0
	_crouch = 0.0
	_push = 0.0
	var effort := clampf(absf(throttle) + absf(_robot.steer) * 0.6, 0.0, 1.0)
	var way := -1.0 if throttle < -0.05 else 1.0
	_swim = fposmod(_swim + way * lerpf(0.4, 1.3, effort) * TAU * delta, TAU)
	var middle := _robot.centre()
	for leg in legs:
		leg.planted = false
		leg.stepping = false
		leg.pushing = false
		var side := signf(leg.root.origin.x - middle.x) # -x is the robot's right
		var stroke := lerpf(0.4, 1.0, effort) * clampf(1.0 + _robot.steer * side * 0.6, 0.4, 1.4)
		var phase := _swim + leg.turn * TAU
		var place := _tucked(leg, 0.8) + Vector3.UP * 0.55 * leg.size.share
		place += (Vector3.BACK * cos(phase) * STROKE.x * stroke - Vector3.UP * sin(phase) * STROKE.y * stroke) * leg.size.share # forward (+z), down, back, up: back while low
		var quick := 10.0 + 4.0 * fposmod(leg.turn * 3.7, 1.0)
		leg.foot = leg.foot.lerp(at * place, 1.0 - exp(-quick * delta))
		var pulling := maxf(sin(phase), 0.0) * way # low and going back: its sole faces back, pushing the water
		leg.sole = _towards(leg.sole, at.basis * (Vector3.UP + Vector3.BACK * 0.9 * pulling).normalized(), 1.0 - exp(-10.0 * delta))
		leg.heading = (at.basis * leg.root.basis.z).slide(leg.sole).normalized()

## A leg with nothing under it. As the body leaps away its foot stays down until the leg is nearly straight, rolling onto
## its toes; then it trails below for a moment, tucks up under the body on the way up, spreads at the top, and reaches down for the landing.
func _hang(leg: Leg, delta: float, at: Transform3D, velocity: Vector3) -> void:
	if leg.pushing and (_push > 0.0 or _leap > 0.0):
		var far := leg.foot.distance_to(at * leg.root.origin)
		var reach := leg.size.reach
		if far < reach:
			var above := maxf((leg.foot - leg.ground).dot(_slope), 0.0)
			leg.foot -= _slope * above * (1.0 - exp(-40.0 * delta))
			leg.sole = _towards(leg.sole, (_slope + leg.heading * 0.45 * smoothstep(reach - 0.9, reach, far)).normalized(), 1.0 - exp(-25.0 * delta))
			return
	leg.pushing = false
	leg.planted = false
	leg.stepping = false
	var rising := clampf(velocity.dot(at.basis.y) / _robot.tune.leg_jump, -1.0, 1.0)
	var out := leg.root.basis.z
	var long := leg.size.share
	var place: Vector3
	if rising > 0.0:
		place = _tucked(leg, lerpf(1.0, 0.62, rising)) + (Vector3.UP * lerpf(0.25, 0.75, rising) + Vector3.BACK * -0.35 * rising) * long # trailing behind
		place = place.lerp(_tucked(leg, 0.85) + Vector3.DOWN * 1.1 * long, smoothstep(0.65, 0.95, rising)) # still straight from the push
	else:
		place = _tucked(leg, lerpf(1.0, 0.88, -rising)) + Vector3.UP * lerpf(0.25, -0.75, -rising) * long
	# Not all at once, or it looks stiff.
	var quick := 9.0 + 5.0 * fposmod(leg.turn * 3.7, 1.0)
	leg.foot = (leg.foot + velocity * delta).lerp(at * place, 1.0 - exp(-quick * delta))
	leg.sole = _towards(leg.sole, at.basis * (Vector3.UP - out * 0.55 * maxf(rising, 0.0)).normalized(), 1.0 - exp(-9.0 * delta)) # toes droop
	leg.heading = (at.basis * leg.root.basis.z).slide(leg.sole).normalized()

# --- Drawing: the joints are bent so the ankle reaches its foot ---

func draw(models: RCModels, at: Transform3D, fraction: float) -> void:
	var done := {} # a piece -> how many there have been of it: they're in the order their legs are
	for leg in legs:
		var places := bend(leg.size, (at * leg.root).affine_inverse(), leg.was.lerp(leg.foot, fraction), leg.sole, leg.heading)
		for i in places.size():
			var piece := leg.size.pieces[i]
			var drawn := models.multi(piece).get_rid()
			for side: float in leg.size.struts if leg.size.many(piece) > 1 else ONE:
				var which: int = done.get(piece, 0)
				RenderingServer.multimesh_instance_set_transform(drawn, which, leg.root * places[i].translated_local(Vector3(side, 0, 0)))
				done[piece] = which + 1

## Where each of a leg's pieces goes, from its mount, for its sole to be at a point in the world. In the order they're in RCLegSize.pieces.
static func bend(size: RCLegSize, to_leg: Transform3D, foot: Vector3, sole: Vector3, heading: Vector3) -> Array[Transform3D]:
	var ankle := to_leg * (foot + sole * size.ankle)
	# Joint 0 swings it round to face the ankle.
	var swing := clampf(atan2(ankle.x, ankle.z - YAW_OUT), -1.2, 1.2)
	var yaw := Transform3D(Basis(Vector3.UP, swing), Vector3(0, 0, YAW_OUT))
	# Joints 1 and 2 are then a triangle: the thigh, the shin, and the line from hip to ankle, with the knee on top.
	var flat := yaw.affine_inverse() * ankle
	var reach := Vector2(flat.z - size.hip, flat.y)
	var far := clampf(reach.length(), 0.5, size.thigh + size.shin - 0.01)
	var thigh := reach.angle() + acos(clampf((size.thigh * size.thigh + far * far - size.shin * size.shin) / (2.0 * size.thigh * far), -1.0, 1.0))
	var hip := Vector2(size.hip, 0)
	var knee := hip + Vector2.from_angle(thigh) * size.thigh
	var end := hip + reach.normalized() * far
	var shin := (end - knee).angle() + PI / 2.0 # 0 is straight down
	var front := knee + size.strut_front.rotated(shin)
	var lean := (front - size.strut_back).angle()
	# Joint 3 keeps the foot flat on the ground, and the foot stays facing the way it landed as the leg turns over it.
	var inward := to_leg.basis.orthonormalized()
	var ankle_at := yaw * Vector3(0, end.y, end.x)
	var flat_up := (inward * sole).normalized()
	return [Transform3D(), yaw, yaw * _pitched(hip, thigh), yaw * _pitched(knee, shin), Transform3D(_facing(flat_up, yaw.basis.z), ankle_at),
		Transform3D(_facing(flat_up, inward * heading), ankle_at), yaw * _pitched(size.strut_back, lean), yaw * _pitched(front, lean)]

## Part of the way from one direction to another.
static func _towards(from: Vector3, to: Vector3, share: float) -> Vector3:
	var way := from.lerp(to, share)
	return way.normalized() if way.length_squared() > 0.0001 else to

static func _pitched(where: Vector2, angle: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -angle), Vector3(0, where.y, where.x))

static func _facing(up: Vector3, way: Vector3) -> Basis:
	var ahead := way.slide(up).normalized()
	return Basis(up.cross(ahead), up, ahead)
