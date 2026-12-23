class_name RCWanderer
extends RefCounted
## Drives a robot with nobody at the controls: from place to place, shooting in bursts at the nearest enemy it can see.
## It isn't a perfect shot: it aims a little off, and takes a moment to follow.

const ROAM := 38.0 # metres from the middle
const RANGE := 110.0
const SLOPPY := 0.035 # how far off it aims, for how far away they are
const GIVE_UP := 6.0 # seconds it goes on with no guns left before it blows itself up, to come back whole
const REACTION := 5.0 # how quickly its aim follows: higher is quicker

var _entry: RCArena.Entry
var _arena: RCArena
var _goal := Vector3.ZERO
var _stuck := 0.0 # seconds since it last got anywhere
var _was := Vector3.ZERO
var _harmless := 0.0 # seconds with no guns left
var _backing := 0.0 # seconds left of reversing
var _enemy: RCRobot
var _in_sight := false
var _think := 0.0
var _off := Vector3.ZERO
var _mark := Vector3.INF # where it's looking
var _burst := 0.0 # seconds left of shooting, or below 0 of waiting
var _rest := 1.0
var _paths := {} # on the river map: the places it goes between, by name
var _at := "" # the one it's making for
var _from := ""
var _lane := "" # the way across it's taking this time
var _robot: RCRobot # the one it had last time it chose

func _init(entry: RCArena.Entry, arena: RCArena) -> void:
	_entry = entry
	_arena = arena
	if arena.map != "test":
		_paths = RCRiver.paths()
	_choose()

# Somewhere it can get to in a straight line, if one of a few guesses is. After getting stuck, it's behind it.
func _choose(behind := false) -> void:
	var from := _entry.robot.middle() if _entry.robot else _entry.place.origin + Vector3.UP
	if _paths:
		_choose_path(from, behind)
		return
	for i in 12:
		_goal = _arena.position + Vector3(0, 0, ROAM * sqrt(randf())).rotated(Vector3.UP, randf() * TAU)
		if behind and _entry.robot and (_goal - from).dot(_entry.robot.body.basis.z) > 0.0:
			continue
		var low := Vector3(0, 0.4 - from.y, 0)
		if _goal.distance_to(from) > 10.0 and _arena.clear(from, _goal + Vector3.UP) and _arena.clear(from + low, _goal + Vector3.UP * 0.4):
			return

# The next place along, but not back where it came from unless there's nowhere else. After getting stuck or coming back, the
# nearest it can see.
func _choose_path(from: Vector3, lost: bool) -> void:
	if _entry.robot != _robot: # new, or back after being destroyed
		_robot = _entry.robot
		var pick := randf()
		_lane = "middle" if pick < 0.4 else "bottom" if pick < 0.75 else "top"
		lost = true
	if lost or not _at or not _entry.robot or _goal.distance_to(from) > 12.0:
		var nearest := INF
		var closest := INF
		var unseen := "" # the nearest it can't see, if there's none it can
		var was := _at
		for named: String in _paths:
			var there: Vector3 = _arena.position + _paths[named][0] + Vector3.UP
			var away := there.distance_to(from) + maxf(absf(there.y - from.y) - 6.0, 0.0) * 20.0 # one it can't get up to is a last resort
			if named == was:
				continue
			if away < closest:
				closest = away
				unseen = named
			if away < nearest and _arena.clear(from, there):
				nearest = away
				_at = named
		if nearest == INF:
			_at = unseen
		_from = ""
	else:
		var next: Array = _paths[_at][1].filter(func(named: String) -> bool: return named != _from)
		if next.is_empty():
			next = _paths[_at][1]
		var on_lane := next.filter(func(named: String) -> bool: return RCRiver.lanes().get(named.trim_prefix("+"), "") == _lane)
		var anywhere := next.filter(func(named: String) -> bool: return not RCRiver.lanes().has(named.trim_prefix("+"))) # the bases and the ground in front
		if on_lane:
			next = on_lane
		elif anywhere:
			next = anywhere
		_from = _at
		_at = next.pick_random()
		if randf() < 0.7: # mostly onwards, towards the other team's yard
			var theirs := RCRiver.start_of(1 - _entry.team, 0).origin.x - _arena.position.x
			next.sort_custom(func(one: String, other: String) -> bool:
				return absf(_paths[one][0].x - theirs) < absf(_paths[other][0].x - theirs))
			_at = next[0]
	_goal = _arena.position + _paths[_at][0]

func step(delta: float) -> void:
	if not _entry.robot:
		_mark = Vector3.INF
		_enemy = null
		return
	_harmless = 0.0 if _entry.robot.weapons else _harmless + delta
	if _harmless > GIVE_UP:
		_harmless = 0.0
		_entry.robot.hear_destroyed()
		return
	_drive(delta)
	_shoot(delta)

func _drive(delta: float) -> void:
	var controls := _entry.controls
	var body := _entry.robot.body
	var to_goal := body.basis.inverse() * (_goal - body.position)
	if Vector2(to_goal.x, to_goal.z).length() < 5.0:
		_choose()
	var bearing := atan2(-to_goal.x, to_goal.z) # to the right
	_backing -= delta
	if _backing > 0.0:
		controls.throttle = -1.0
		controls.steer = -signf(bearing) * 0.6
		return
	controls.throttle = 0.8 if absf(bearing) < 1.0 else 0.35
	controls.steer = clampf(bearing * 1.5, -1.0, 1.0)
	_stuck += delta
	if body.position.distance_to(_was) > 2.0:
		_was = body.position
		_stuck = 0.0
	if _stuck > 2.0:
		_stuck = 0.0
		_backing = 1.6
		_choose(true)
		if body.basis.y.y < 0.4:
			controls.flip = true

func _shoot(delta: float) -> void:
	var robot := _entry.robot
	var controls := _entry.controls
	var eye := robot.middle() + Vector3.UP * (robot.extent * 0.5 + 1.0)
	if not is_instance_valid(_enemy) or not _enemy.alive:
		_enemy = null
	_think -= delta
	if _think <= 0.0:
		_think = randf_range(0.25, 0.45)
		_look_round(eye)
	var wanted := eye + robot.body.basis.z * 20.0
	if _enemy:
		var away := eye.distance_to(_enemy.middle())
		wanted = _enemy.middle() + _off * away * SLOPPY
		if robot.weapons and robot.weapons[0].block.type == RCGrid.Part.PLASMA: # shells take time to get there, and drop
			var flight := away / _arena.tune.plasma_speed
			wanted += _enemy.body.linear_velocity * flight + Vector3.UP * 3.0 * flight * flight
	_mark = _mark.lerp(wanted, 1.0 - exp(-REACTION * delta)) if _mark.is_finite() else wanted
	if eye.distance_squared_to(_mark) < 0.01:
		return
	controls.view = Transform3D(Basis(), eye).looking_at(_mark, Vector3.UP if absf(eye.direction_to(_mark).y) < 0.99 else Vector3.BACK)
	var ready := _enemy != null and _in_sight and eye.distance_to(_enemy.middle()) < RANGE and _mark.distance_to(wanted) < _enemy.extent
	if _burst > 0.0:
		_burst -= delta
		if _burst <= 0.0:
			_rest = randf_range(0.8, 1.8)
	else:
		_rest -= delta
		if _rest <= 0.0 and ready:
			_burst = randf_range(0.7, 1.6)
	controls.firing = _burst > 0.0 and ready

# The nearest enemy, but any it can see before one it can't.
func _look_round(eye: Vector3) -> void:
	_off = RCStage.scatter(1.0)
	_enemy = null
	_in_sight = false
	var nearest := INF
	for other in _arena.entries:
		if not other.robot or not other.robot.alive or other == _entry or _entry.robot.same_side(other.robot):
			continue
		var sight := _arena.clear(eye, other.robot.middle())
		var away := other.robot.middle().distance_to(eye)
		if sight and not _in_sight or sight == _in_sight and away < nearest:
			nearest = away
			_in_sight = sight
			_enemy = other.robot
