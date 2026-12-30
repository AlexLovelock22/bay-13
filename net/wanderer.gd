class_name RCWanderer
extends RefCounted
## Drives a robot with nobody at the controls. It takes one of the ways across the map towards the other team, by the map of where
## robots can go (net/ways.gd), and keeps clear of anyone in its way. When there's somebody to fight it fights as its guns are meant to
## be used (STYLES): how far off it likes to be, how it pulls the trigger, and whether it ducks out of sight while they reload.
## It isn't a perfect shot: it aims a little off, and takes a moment to follow.

## For each kind of gun, in metres: closer than near and it backs away, far is as far off as it's happy with, and it shoots at
## anyone within reach. Shy ones go behind something while they reload. Aim is how much of SLOPPY it is off by.
const STYLES := {
	RCGrid.Part.LASER: { near = 15.0, far = 32.0, reach = 120.0, shy = false, aim = 1.0 },
	RCGrid.Part.PLASMA: { near = 32.0, far = 62.0, reach = 100.0, shy = true, aim = 0.8 },
	RCGrid.Part.RAIL: { near = 65.0, far = 140.0, reach = 230.0, shy = true, aim = 0.2 },
	RCGrid.Part.NANO: { near = 14.0, far = 30.0, reach = 42.0, shy = false, aim = 1.0 },
	RCGrid.Part.TESLA: { near = 0.0, far = 0.0, reach = 60.0, shy = false, aim = 1.0 },
}
const TAP := 38.0 # metres: an SMG's trigger is held nearer than this, and tapped further off, as its first few shots go straight
const SLOPPY := Vector2(0.045, 0.024) # how far off it aims, for how far away they are: the worst of them, and the best
const EASY := 2.5 # times as far off, and as long between bursts
const GIVE_UP := 6.0 # seconds it goes on with no guns left, or in the river, before it blows itself up, to come back whole
const SEAT := Vector2(0.15, 0.45) # how many of a sniper's shots are for the pilot seat, if it's showing, the same way
const BLAST_SEAT := Vector2(0.05, 0.25) # and of a plasma bot's volleys. Aimed at the middle they do more damage than an SMG, but all over the place, and hardly kill anyone
const REACTION := Vector2(4.0, 6.5) # how quickly its aim follows, the same way
const HURT := 0.45 # with less than this left of it, it keeps further off
const ALONE := 45.0 # metres off by which the nearest of its team's no help to it
const LATE := 6.0 # seconds after which it's done making for a place in a fight, whether it's there or not
const REMEMBER := 5.0 # seconds it goes on after someone it's lost sight of
const HELP := 130.0 # metres it goes to help one of its team from, if they're taking the same way over
const STEER_EVERY := 4 # physics steps
const AHEAD := 2.0 # seconds it looks ahead for robots it would run into
const CLEARANCE := 1.5 # metres it leaves between them and itself
const PATH := 15.0 # metres in front of any of its team that a healer keeps clear
const STOPPED := 2.5 # m/s: any of its team slower than this and in its way, it goes round
const ACROSS := { "middle": ["deck"], "bottom": ["south_bridge"], "top": ["north_bridge"] } # where each way over goes through (RCRiver.paths)

var easy := false # on somebody who's never fought before (build/first_fight.gd): it aims worse and waits longer
var gives_up := true # whether it can blow itself up, for GIVE_UP
var _entry: RCArena.Entry
var _arena: RCArena
var _robot: RCRobot # the one it had last time
var _style: Dictionary = STYLES[RCGrid.Part.LASER]
var _skill := randf() # 0 to 1
var _places := {} # RCRiver.paths()

# Where it's going
var _goal := Vector3.INF
var _way := PackedVector3Array()
var _leg := 0 # the corner of it that it's making for
var _via := PackedVector3Array() # what's left of its way over
var _age := 0.0 # seconds since it worked out the way
var _hold := 0.0 # seconds it's to stay where it's going, in a fight, before it moves on. They only count once it's there
var _left := 0.0 # metres it had to go when it last looked
var _aside := 0.0 # metres to the right it likes to be, so they don't all drive down the same line
var _ticks := 0
var _heading := Vector2.ZERO # which way the way goes from here
var _ahead := 8.0 # how far ahead it's steering for
var _roomy := false # whether there's room for that
var _over := 0.0 # and how far it is just now
var _snug := false # it's going somewhere close to a wall, so to just there, or it'd be in the way
var _passing := 0.0 # the side it's going round somebody on: 1 for right, -1 for left, 0 if it isn't
var _bend := 0.0 # how sharply the way turns just ahead, in radians
var _step := 0.0 # seconds between goes at driving

# Getting unstuck
var _was := Vector3.INF
var _trying := 0.0 # seconds it's been trying to move, and hasn't
var _backing := 0.0 # seconds left of going the other way
var _back_way := -1.0
var _back_steer := 0.0
var _turning_back := false # going backwards: to a place behind it, or to turn round
var _waiting := 0.0 # seconds it's been letting one of its team by, or below 0 of having had enough of that
var _jams := 0.0 # how many times it's been stuck lately

# Fighting
var _enemy: RCRobot
var _in_sight := false
var _lost := 0.0 # seconds since it saw them
var _patient: RCRobot # who it's healing
var _think := 0.0
var _off := Vector3.ZERO
var _mark := Vector3.INF # where it's looking
var _burst := 0.0 # seconds left of shooting, or below 0 of waiting
var _rest := 1.0
var _aim_at: RCGrid.Block # the part of them a rail gun's after
var _checked := 0.0 # seconds since it last looked along its barrels
var _clear := false # what it saw: nothing between them and whoever it's fighting
var _masked := 0.0 # seconds there's been something
var _was_firing := false
var _gun_height := 1.5 # of the lowest of them, over the ground
var _harmless := 0.0 # seconds with no guns left, or in the river, which none of them can find the way out of
var _hiding := false
var _far_off := false # whoever it's seen is
var _circling := 1.0 if randf() < 0.5 else -1.0 # which way round whoever it's fighting it goes, till there's no way on
var _flows := false # it's to go straight on from the place it's making for to another, without stopping
var _drift := Vector3.ZERO # which way it was last going
var _still := 0.0 # seconds since it was
var _back_to := Vector3.INF # where the rest of its team are, if it's outnumbered and falling back to them
var _beset := 0.0 # seconds since there were two of them after it
var _cover := Vector3.INF # what it last hid behind

func _init(entry: RCArena.Entry, arena: RCArena) -> void:
	_entry = entry
	_arena = arena
	_places = RCRiver.paths()
	_ticks = randi() % STEER_EVERY # so they don't all think at once
	_aside = randf_range(-2.5, 2.5)
	RCWays.ready(arena)

func step(delta: float) -> void:
	var robot := _entry.robot
	if not robot:
		_mark = Vector3.INF
		_enemy = null
		_entry.foe = null
		return
	if robot != _robot:
		_begin(robot)
	_harmless = 0.0 if (robot.weapons or robot.blades) and (robot.wet < 0.05 or _enemy) else _harmless + delta
	if _harmless > GIVE_UP and gives_up:
		_harmless = 0.0
		robot.hear_destroyed()
		return
	_age += delta
	if _is_there() or _age > LATE:
		_hold -= delta
	_entry.pressed -= delta
	_think -= delta
	if not is_instance_valid(_enemy) or not _enemy.alive:
		_enemy = null
	if not is_instance_valid(_patient) or not _patient.alive:
		_patient = null
	if _style.shy and not _hiding and _enemy and not _is_ready(): # it's just fired: behind something, quick
		_think = 0.0
	if _think <= 0.0:
		_lost += maxf(0.3 - _think, 0.0)
		_think = randf_range(0.25, 0.4)
		_look_round()
		_decide()
	_entry.fights = _enemy != null
	_ticks += 1
	if _ticks % STEER_EVERY == 0:
		_drive(delta * STEER_EVERY)
	_shoot(delta)

# It's new, or back after being destroyed.
func _begin(robot: RCRobot) -> void:
	_robot = robot
	_goal = Vector3.INF
	_way.clear()
	_was = Vector3.INF
	_trying = 0.0
	_backing = 0.0
	_jams = 0.0
	_over = 0.0
	_hiding = false
	_back_to = Vector3.INF
	_cover = Vector3.INF
	_enemy = null
	_patient = null
	_aim_at = null
	_masked = 0.0
	_gun_height = 1.5
	if robot.weapons:
		_gun_height = clampf(robot.weapons.map(func(w: RCRobot.Weapon) -> float: return robot.gun(w).origin.y).min() - robot.lowest(), 0.8, 4.0)
	_style = STYLES.get(robot.weapons[0].block.type if robot.weapons else RCGrid.Part.TESLA, STYLES[RCGrid.Part.LASER])
	_pick_lane()

# --- Where to go ---

# Whichever way over the fewest of its team are taking, so there are two on each. Of ways with as few, rather one where nobody has the same
# guns as it, and any of them otherwise.
func _pick_lane() -> void:
	var going := {}
	for other in _mates():
		var lane := _lane_of(other)
		going[lane] = going.get(lane, 0.0) + 1.0 + (0.3 if _guns_of(other) == _guns_of(_entry) else 0.0)
	var fewest := INF
	for lane: String in ACROSS:
		var there: float = going.get(lane, 0.0) + randf() * 0.2
		if there < fewest:
			fewest = there
			_entry.lane = lane
	_via.clear()
	var here := _robot.middle()
	for named: String in ACROSS[_entry.lane]:
		if _places.has(named):
			_via.append(_place(named))
	var theirs := RCRiver.start_of(1 - _entry.team, 0).origin
	if _via and absf(here.x - theirs.x) < absf(_via[0].x - theirs.x): # it's over already
		_via.clear()
	elif _entry.lane == "middle" and here.distance_to(RCRiver.start_of(_entry.team, 0).origin) < 65.0 * RCRiver.bigger(): # two ways out of the base to there: whichever's on its side
		var out := ("" if _entry.team == RCArena.YOURS else "+") + ("pass_n" if here.z < RCRiver.start_of(_entry.team, 0).origin.z else "pass_s")
		if _places.has(out):
			_via.insert(0, _place(out))
	_via.append(theirs + Vector3(randf_range(-20.0, 20.0), 0, randf_range(-35.0, 35.0)))

# The way over one of its team is taking: for a player, wherever they've gone, or "" if they've not left the base.
func _lane_of(other: RCArena.Entry) -> String:
	if other.lane:
		return other.lane
	var at := (other.robot.middle() - _arena.position) / RCRiver.bigger()
	return "top" if at.z < -110.0 else "bottom" if at.z > 65.0 else "middle" if absf(at.x) < 160.0 else ""

static func _guns_of(entry: RCArena.Entry) -> int:
	return RCTiers.part_of(entry.robot.weapons[0].block.kind) if entry.robot.weapons else -1

func _place(named: String) -> Vector3:
	return _arena.position + (_places[named][0] as Vector3)

func _mates() -> Array[RCArena.Entry]:
	return _arena.entries.filter(func(other: RCArena.Entry) -> bool: return other != _entry and other.robot and other.robot.alive and other.team == _entry.team)

# What it's doing now, and so where to be.
func _decide() -> void:
	var here := _robot.middle()
	if _patient and _robot.guns.has_nano():
		_tend(_patient)
		return
	if _enemy and not _is_far_off():
		if _rams(): # it only has to touch them
			_go(_enemy.middle(), 3.0)
			return
		var ready := _is_ready()
		var away := here.distance_to(_enemy.middle())
		var hide: bool = _style.shy and not ready
		if hide != _hiding:
			_hiding = hide
			_hold = 0.0
		elif hide and not _in_sight: # it's worked
			_hold = maxf(_hold, 0.5)
		var alone := not _back_to.is_finite()
		_back_to = _falls_back()
		if alone and _back_to.is_finite(): # it goes now. Once it's back with them it finishes getting where it was going
			_hold = 0.0
		var there := _is_there() # if it isn't, it finishes what it's doing first, or it'd never get anywhere
		if away < _near() * 0.8 and (there or _age > 1.5 and _goal.distance_to(_enemy.middle()) < _near() * 0.8) and not (hide and _age < 2.0): # they've come too close
			_hold = 0.0
		if ready and not _in_sight and (there or _lost > 2.5 and _age > 2.5):
			_hold = 0.0
		if ready and _masked > (0.6 if there else 1.5): # it can see them, but its guns can't hit them from here
			_hold = 0.0
			_masked = 0.0
		elif ready and _clear and _in_sight and _robot.guns.has_rails() and away > _near() * 0.8 and _entry.pressed <= 0.0: # a good place for a sniper
			_hold = maxf(_hold, 0.5)
		if _flows and not hide and _in_sight and _left < 9.0 and _age > 0.8:
			_hold = 0.0
		if not hide and _in_sight and _left_to_go(here) < 3.0 and (_entry.pressed > 0.0 or _is_behind_mate(here, _enemy.middle())):
			_hold = 0.0
		if _hold <= 0.0:
			_pick_spot(hide)
		return
	if _hiding and not _is_ready() and not _enemy: # nobody's found it: it stays there till its guns are
		return
	_hiding = false
	if _robot.guns.has_nano(): # nobody's hurt: it goes along with one of its team
		var friend := _friend()
		if friend:
			_tend(friend)
			return
	var called := _called_for()
	if called:
		_go(called.middle(), 12.0)
		return
	if not _via:
		_pick_lane()
	if Vector2(_via[0].x - here.x, _via[0].z - here.z).length() < 14.0:
		_via.remove_at(0)
		if not _via:
			_pick_lane()
	_go(_via[0], 5.0)

# Where the nearest of its team is, if it's up against two or more of them with nobody near: it goes back to them, still shooting, rather than
# fight on alone. INF if it needn't, or there's nobody it could go to without going through them.
func _falls_back() -> Vector3:
	var here := _robot.middle()
	var against := _arena.entries.filter(func(other: RCArena.Entry) -> bool: return other.team != _entry.team and other.robot and other.robot.alive and is_instance_valid(other.foe) and other.foe == _robot)
	_beset = 0.0 if against.size() > 1 else _beset + 0.3
	if _beset > (3.0 if _back_to.is_finite() else 0.0): # it doesn't turn round again the moment one of them looks away
		return Vector3.INF
	var best := Vector3.INF
	var nearest := 220.0
	for other in _mates():
		var there := other.robot.middle()
		var away := there.distance_to(here)
		if away < (ALONE if not _back_to.is_finite() else ALONE * 0.7):
			return Vector3.INF
		if away < nearest and here.direction_to(there).dot(here.direction_to(_enemy.middle())) < 0.5:
			nearest = away
			best = there
	return best

# Whether whoever it can see's too far off to do anything about yet but shoot: it keeps to the way it was going, which has them nearer soon enough.
# Going straight for them, it'd as like as not turn round to take another way over.
func _is_far_off() -> bool:
	var away := _enemy.middle().distance_to(_robot.middle())
	_far_off = away > _style.far + (30.0 if _far_off else 50.0) and (not _style.shy or _is_ready()) and not _back_to.is_finite()
	return _far_off

func _is_there() -> bool:
	return _left < 4.0

# Whether anybody there would be a cork: with no room to get by on either side, as on a bridge.
func _is_pinched(spot: Vector3, them: Vector3) -> bool:
	var side := spot.direction_to(them).cross(Vector3.UP).normalized() * 7.5
	return not RCWays.stand(_arena, spot + side, 3.0, true).is_finite() and not RCWays.stand(_arena, spot - side, 3.0, true).is_finite()

# Whether one of its team's in the way of its shots from there.
func _is_behind_mate(from: Vector3, them: Vector3) -> bool:
	return _mates().any(func(other: RCArena.Entry) -> bool: return _is_between(other.robot.middle(), from, them))

static func _is_between(mate: Vector3, from: Vector3, them: Vector3) -> bool:
	return Geometry3D.get_closest_point_to_segment(mate, from, them).distance_to(mate) < 4.0

# Whether it goes right up to them: with tesla blades, unless it has guns that are better from further off.
func _rams() -> bool:
	return _robot.guns.has_blades() and (not _robot.weapons or _robot.weapons[0].block.type == RCGrid.Part.LASER)

# How near it lets them come: not as near when it's badly hurt.
func _near() -> float:
	return _style.near * (1.0 if _robot.wholeness() > HURT else 1.6)

# Whether it has a rail gun loaded and somebody to shoot, far enough off: it stops where it is to do it, unless something's in the way.
func _is_sniping() -> bool:
	return _in_sight and _enemy != null and _robot.guns.has_rails() and _is_ready() and _masked < 0.3 and _entry.pressed <= 0.0 \
			and _enemy.middle().distance_to(_robot.middle()) > _near() * 0.6 and not _is_pinched(_robot.body.position, _enemy.middle())

# Whether its guns are, or soon will be.
func _is_ready() -> bool:
	var guns := _robot.guns
	if guns.has_rails():
		return not guns.reloading() and guns.shots() > 0
	return not _style.shy or guns.charge() > (0.95 if _hiding else 0.5) # or it'd be in and out after every volley

# Who a healer goes along with: the nearest of its team that isn't one too, and if it can, that's taking the same way over.
func _friend() -> RCRobot:
	var best: RCRobot
	var nearest := 300.0
	for other in _mates():
		var away := other.robot.middle().distance_to(_robot.middle())
		if _lane_of(other) != _entry.lane:
			away += 120.0
		if away < nearest and not other.robot.guns.has_nano():
			nearest = away
			best = other.robot
	return best

# Someone one of its team is fighting not far off.
func _called_for() -> RCRobot:
	var best: RCRobot
	var nearest := HELP
	for other in _mates():
		if is_instance_valid(other.foe) and other.foe.alive and _lane_of(other) == _entry.lane: # or they'd all end up in one place
			var away := other.foe.middle().distance_to(_robot.middle())
			if away < nearest:
				nearest = away
				best = other.foe
	return best

# Somewhere to fight from: the right distance off, not far from here, clear of its own team, and in sight of them, or out of it to hide.
# Shy ones keep to one piece of cover: out from beside it to shoot, and back behind it.
func _pick_spot(hide: bool) -> void:
	var here := _robot.middle()
	var them := _enemy.middle()
	var from_them := here - them
	from_them.y = 0.0
	var moving := _drift if _still < 4.0 else Vector3.ZERO
	_flows = not hide and not _robot.guns.has_rails() and not _back_to.is_finite() and randf() < 0.8
	var near := _near()
	var far := maxf(_style.far, near * 1.4)
	var moves_up := _entry.pressed > 0.0 and not hide # to let those behind it in
	if moves_up:
		near = minf(near, maxf(from_them.length() - 15.0, 12.0))
	var round_ := atan2(from_them.x, from_them.z)
	var others: Array[Vector3] = [] # who else might see it
	if _style.shy:
		for other in _arena.entries:
			if other.team != _entry.team and other.robot and other.robot != _enemy and other.robot.alive and others.size() < 3 and other.robot.middle().distance_to(here) < 110.0:
				others.append(other.robot.middle() + Vector3.UP * 2.0)
	var mates := [] # where its team are, and where they're going to be
	for other in _mates():
		mates.append(other.robot.middle())
		if is_instance_valid(other.foe) and other.bound.is_finite():
			mates.append(other.bound)
	var long: bool = hide and _robot.guns.has_rails() # it's a long reload: worth going further for somewhere good
	var by_cover: bool = _style.shy and _cover.is_finite() and _cover.distance_to(here) < 40.0
	var found := [] # [how good, where] each
	for i in 30 if long else 22 if _style.shy else 14:
		var spot: Vector3
		if hide and i == 0 and by_cover:
			spot = _cover
		elif not hide and by_cover and i < 14: # out from beside it
			spot = _cover + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(4.0, 10.0)
		elif _back_to.is_finite() and i % 3:
			spot = here.move_toward(_back_to, randf_range(20.0, 50.0)) + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.0, 10.0)
		elif i < 7 or hide: # round about it
			spot = here + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(4.0, 16.0 if hide and i < 16 else 50.0 if long else 26.0)
		else: # or round about them
			spot = them + Vector3.BACK.rotated(Vector3.UP, round_ + _circling * randf_range(-0.4, 1.1)) * randf_range(near, far)
		spot = RCWays.stand(_arena, spot, 8.0, not hide)
		if not spot.is_finite():
			continue
		var away := spot.distance_to(them)
		var out := maxf(near - away, 0.0) * 1.5 + maxf(away - far, 0.0)
		var going := spot.distance_to(here)
		var good: float = -out * (0.4 if hide else 1.0) - going * (0.35 if long else 0.9 if hide else 0.25) + randf() * 5.0
		if moving: # rather on the way it's going already than back on itself
			good += here.direction_to(spot).dot(moving) * (6.0 if hide else 14.0)
		if not hide and going < (11.0 if _flows else 6.0): # keep moving
			good -= 16.0 if _flows else 8.0
		if _on_wheels(): # which is easiest straight ahead, or straight back
			good -= (1.0 - absf(here.direction_to(spot).dot(_robot.body.basis.z))) * (20.0 if hide else 10.0)
		if not hide and _is_pinched(spot, them): # nobody could get by it to help
			good -= 20.0
		if _back_to.is_finite():
			good += clampf(here.distance_to(_back_to) - spot.distance_to(_back_to), -20.0, 40.0) + out * 0.8 + going * 0.25
		if moves_up:
			good += clampf(from_them.length() - away, -10.0, 15.0)
		var top := spot + Vector3.UP * (1.5 if hide else _gun_height)
		if _arena.clear(them + Vector3.UP * (2.0 if hide else 0.5), top) == hide:
			good -= 60.0
		for other in others:
			if _arena.clear(other, top):
				good -= 20.0 if hide else 6.0
		# Straight through them's no way to get anywhere.
		if Geometry3D.get_closest_point_to_segment(them, here, spot).distance_to(them) < minf(near, 12.0) * 0.7:
			good -= 20.0
		for mate: Vector3 in mates:
			good -= maxf(11.0 - mate.distance_to(spot), 0.0) * 3.0
			if not hide and _is_between(mate, spot, them): # it'd only hit them in the back
				good -= 18.0
		found.append([good, spot])
	found.sort_custom(func(one: Array, other: Array) -> bool: return one[0] > other[0])
	var least := INF
	var best := 0
	for i in mini(found.size(), 3): # the best there's a short way to, that it needn't turn round for: behind a wall can be a long way round
		_go(found[i][1], 1.0)
		var extra := maxf(_left - found[i][1].distance_to(here) * 1.6 - 6.0, 0.0)
		if moving and not hide and _way.size() > 1 and here.direction_to(_along(_way[0], 6.0)).dot(moving) < -0.3:
			extra += 15.0
		if extra < least:
			least = extra
			best = i
		if extra <= 0.0:
			break
	if found and _goal != found[best][1]:
		_go(found[best][1], 0.0)
	var turned := from_them.signed_angle_to(_goal - them, Vector3.UP)
	if absf(turned) > 0.15:
		_circling = signf(turned)
	if hide:
		_cover = _goal if found and found[0][0] > -45.0 else Vector3.INF
	_hold = randf_range(2.0, 4.0) if hide or _robot.guns.has_rails() else randf_range(1.0, 2.4) if _on_wheels() else randf_range(0.4, 1.4)

# A healer keeps behind whoever it's with: the other side of them from who they're fighting, or from where they're going. It keeps out of
# the way of wherever any of its team are off to, too, and doesn't wait to be asked.
func _tend(who: RCRobot) -> void:
	var here := _robot.middle()
	var them := who.middle()
	var paths := [] # [where from, which way] each
	var foe: RCRobot
	var going := Vector3.ZERO
	for other in _mates():
		var way := _heading_of(other)
		if way:
			paths.append([other.robot.middle(), way])
		if other.robot == who:
			going = way
			if is_instance_valid(other.foe) and other.foe.alive:
				foe = other.foe
	if not foe:
		foe = _enemy
	for path: Array in paths: # in front of somebody with no room to let them by, as on a bridge: it goes on ahead of them till there is
		if _is_in_path(here, path[0], path[1], PATH * 3.0) and _is_pinched(here, here + path[1]):
			var on := RCWays.stand(_arena, here + path[1] * 14.0, 6.0, true)
			if on.is_finite():
				_go(on, 4.0)
				_hold = 0.3
				return
	if not foe and going and who.body.linear_velocity.length() > 3.0 and (here - them).dot(going) < 3.0: # they're on their way somewhere: it follows on, if it's behind them
		var after := RCWays.stand(_arena, them - going * 13.0, 6.0, true)
		_go(after if after.is_finite() else them, 5.0)
		_hold = 0.0
		return
	var off := here.distance_to(them)
	var in_way := paths.any(func(path: Array) -> bool: return _is_in_path(here, path[0], path[1]))
	if in_way or _entry.pressed > 0.0:
		_hold = minf(_hold, _goal_age())
	if _hold > 0.0 and off < _style.far and off > 8.0:
		return
	var back := foe.middle().direction_to(them) if foe else -going if going else -who.body.basis.z
	back = Vector3(back.x, 0, back.z).normalized()
	var best := Vector3.INF
	var most := -INF
	for i in 18:
		var way := back.rotated(Vector3.UP, randf_range(-1.1, 1.1) if i < 9 else randf() * TAU)
		var spot := RCWays.stand(_arena, them + way * randf_range(10.0, 24.0), 8.0, true)
		if not spot.is_finite():
			continue
		var top := spot + Vector3.UP * _gun_height
		var good := them.direction_to(spot).dot(back) * 12.0 - spot.distance_to(here) * 0.3 + randf() * 3.0
		for path: Array in paths:
			if _is_in_path(spot, path[0], path[1]):
				good -= 30.0
		for other in _mates():
			good -= maxf(9.0 - other.robot.middle().distance_to(spot), 0.0) * 3.0
		if Geometry3D.get_closest_point_to_segment(them, here, spot).distance_to(them) < 6.5: # it'd have to go through them
			good -= 14.0
		if not _arena.clear(top, them):
			good -= 20.0
		if foe and _arena.clear(foe.middle() + Vector3.UP * 2.0, top):
			good -= 6.0
		if good > most:
			most = good
			best = spot
	_go(best if best.is_finite() else them, 1.0)
	_hold = randf_range(2.0, 4.0)

# Seconds more it gives the place it's just picked, if it finds it's in somebody's way: it could be on its way out of it.
func _goal_age() -> float:
	return 1.0 - _age

# Which way one of its team's trying to go. A player says so with their controls.
static func _heading_of(other: RCArena.Entry) -> Vector3:
	if other.lane:
		return Vector3(other.heading.x, 0, other.heading.y)
	if other.controls and absf(other.controls.throttle) > 0.1:
		var way := other.robot.body.basis.z * signf(other.controls.throttle)
		return Vector3(way.x, 0, way.z).normalized()
	return Vector3.ZERO

static func _is_in_path(spot: Vector3, from: Vector3, way: Vector3, far := PATH) -> bool:
	var off := Vector3(spot.x - from.x, 0, spot.z - from.z)
	var on := off.dot(way)
	return on > 0.0 and on < far and (off - way * on).length() < 7.0

# Makes for a place, working out the way if it's not the one it's on already, or it's been a while.
func _go(to: Vector3, near_enough: float) -> void:
	if _goal.is_finite() and _goal.distance_to(to) < near_enough and _age < 4.0 and _way:
		return
	_goal = to
	_entry.bound = to
	_find_way()
	_left = _left_to_go(_robot.body.position)

func _find_way() -> void:
	_age = 0.0
	_leg = 1
	_way = RCWays.way(_arena, _robot.body.position, _goal)
	_snug = not RCWays.stand(_arena, _goal).is_finite()
	if _way: # the last bit, if it's going to be up close to a wall
		var last := _way[-1].distance_to(_goal)
		if last > 0.5 and last < 5.0 and RCWays.stand(_arena, _goal, 2.0, true).is_finite():
			_way.append(_goal)

# --- Driving ---

func _drive(delta: float) -> void:
	var controls := _entry.controls
	var body := _robot.body
	var here := body.position
	_step = delta
	_jams = maxf(_jams - delta * 0.1, 0.0)
	if _ticks % (STEER_EVERY * 5) == 0:
		_entry.to_go = _whole_way(here) if not _robot.guns.has_nano() else INF # healers let everybody by
	_backing -= delta
	if _backing > 0.0:
		controls.throttle = _back_way
		controls.steer = _back_steer
		_was = here
		return
	var ahead := Vector2(body.basis.z.x, body.basis.z.z).normalized()
	var moving := Vector2(body.linear_velocity.x, body.linear_velocity.z)
	var rolling := moving.dot(ahead)
	_still += delta
	if moving.length() > 3.0:
		_drift = Vector3(moving.x, 0, moving.y).normalized()
		_still = 0.0
	var to := _next_spot(here, absf(rolling))
	var left := _left_to_go(here)
	_left = left
	to = _round(here, to, left)
	var ramming := _enemy != null and _in_sight and _rams() and _enemy.middle().distance_to(here) < 45.0
	if ramming:
		to = _enemy.middle() + _enemy.body.linear_velocity * 0.3
		left = INF
	var wanted := Vector2(to.x - here.x, to.z - here.z)
	var arrived := left < (1.5 if _hiding or _snug else 3.0) or wanted.length() < 0.5 or _is_sniping()
	_entry.heading = Vector2.ZERO if arrived else wanted.normalized()
	var pace := 1.0
	if arrived:
		wanted = ahead
		if _enemy and _in_sight and not _robot.guns.can_reach() and _robot.weapons: # so the guns will turn that far
			wanted = Vector2(_enemy.middle().x - here.x, _enemy.middle().z - here.z)
	var dodged := _dodge(wanted.normalized(), moving, ramming)
	wanted = Vector2(dodged.x, dodged.y)
	pace = dodged.z
	var bearing := ahead.angle_to(wanted) # to the right, as x is and z is towards you
	var on_wheels := _on_wheels()
	controls.steer = clampf(bearing * 1.7 + body.angular_velocity.y * 0.22, -1.0, 1.0)
	if arrived:
		controls.throttle = clampf(-rolling * 0.3, -1.0, 1.0) if absf(rolling) > 1.0 else 0.0
		if on_wheels or absf(bearing) < 0.25:
			controls.steer = 0.0
		_trying = 0.0
		_was = here
		return
	var turn := absf(bearing)
	# In a fight it backs away, with its front and its guns to them. Otherwise only what's on wheels goes backwards, to turn round.
	var facing := _enemy != null and left < 35.0 and not ramming
	var was_back := _turning_back
	if facing:
		_turning_back = turn > (1.3 if _turning_back else 1.9)
	else:
		_turning_back = on_wheels and turn > (0.9 if _turning_back else 2.1)
	if _turning_back and not was_back and _room(_robot.box_middle(), -body.basis.z) < 3.0:
		_turning_back = false
	if _turning_back != was_back:
		_trying = 0.0
	var way := -1.0 if _turning_back else 1.0
	var off := bearing
	if _turning_back and facing:
		off = (-ahead).angle_to(wanted)
		controls.steer = clampf((-off if on_wheels else off) * 1.7 + body.angular_velocity.y * (-0.22 if on_wheels else 0.22), -1.0, 1.0)
	elif _turning_back:
		off = 0.0
		controls.steer = -signf(bearing)
	# As fast as it can still stop from: wheels brake hard, but hoverblades glide.
	var most := minf(sqrt(14.0 * left) if on_wheels else 1.0 + 1.6 * left, 24.0) * pace
	if on_wheels:
		most = minf(most, lerpf(22.0, 7.0, clampf(absf(off), 0.0, 1.0)))
	most = minf(most, lerpf(24.0, 7.0, clampf((_bend - 0.3) / 1.2, 0.0, 1.0)))
	var push := clampf((most - rolling * way) * 0.35, -1.0, 1.0)
	if not on_wheels: # they turn on the spot
		push *= clampf(cos(minf(absf(off) * 1.25, PI / 2.0)), 0.0, 1.0)
	controls.throttle = way * push
	if _waiting > 0.0:
		_trying = 0.0
		if on_wheels:
			controls.throttle = clampf(-rolling * 0.4, -1.0, 1.0) if absf(rolling) > 0.5 else 0.0
	_mind_jams(delta, here, bearing)

func _on_wheels() -> bool:
	return not _robot.wheels.is_empty() and _robot.hovers.is_empty() and _robot.legs.legs.is_empty()

# The place on the way to steer for: a little ahead, but not round a corner.
func _next_spot(here: Vector3, speed: float) -> Vector3:
	_bend = 0.0
	if _way.size() < 2:
		return _goal if _goal.is_finite() else here
	while _leg < _way.size() - 1:
		var corner := _way[_leg]
		var run := corner - _way[_leg - 1]
		var past := Vector2(here.x - corner.x, here.z - corner.z).dot(Vector2(run.x, run.z)) > 0.0
		if not past and Vector2(here.x - corner.x, here.z - corner.z).length() > 2.5:
			break
		_leg += 1
	var from := Geometry3D.get_closest_point_to_segment(here, _way[_leg - 1], _way[_leg])
	if Vector2(from.x - here.x, from.z - here.z).length() > 9.0 and _age > 1.0: # it's been pushed off it
		_find_way()
		return _way[mini(1, _way.size() - 1)] if _way else _goal
	var on := _along(from, 7.0)
	var further := _along(from, 18.0)
	_heading = Vector2(on.x - from.x, on.z - from.z).normalized()
	if on.distance_to(further) > 2.0 and from.distance_to(on) > 2.0:
		_bend = absf(Vector2(on.x - from.x, on.z - from.z).angle_to(Vector2(further.x - on.x, further.z - on.z)))
	# As far along as it could go straight to. The way has lots of little corners, and making for one after another it'd weave all the way over.
	var at := on
	var reach := minf(clampf(speed, 8.0, 18.0), _ahead + 2.0) # it can't suddenly be much further, so there's little to look through
	while reach > 4.0:
		var there := _along(from, reach)
		if RCWays.is_open(_arena, here, there):
			at = there
			break
		reach -= 2.0
	_ahead = maxf(reach, 4.0)
	# Its own side of the road, where there's room. It eases over to it, and back.
	var over := Vector3(-_heading.y, 0, _heading.x)
	if _ticks % (STEER_EVERY * 4) == 0:
		_roomy = _left > 25.0 and reach > 7.0 and RCWays.is_open(_arena, here, at + over * _aside)
	_over = move_toward(_over, _aside if _roomy else 0.0, _step * 1.5)
	at += over * _over
	return at

# So many metres further along the way.
func _along(from: Vector3, far: float) -> Vector3:
	for i in range(_leg, _way.size()):
		var run := from.distance_to(_way[i])
		if run >= far:
			return from.move_toward(_way[i], far)
		far -= run
		from = _way[i]
	return from

# How far it is to the end of it.
func _whole_way(here: Vector3) -> float:
	var left := 0.0
	for i in range(_leg, _way.size()):
		left += here.distance_to(_way[i])
		here = _way[i]
	return left

func _left_to_go(here: Vector3) -> float:
	if _way.size() < 2 or _leg >= _way.size():
		return Vector2(_goal.x - here.x, _goal.z - here.z).length() if _goal.is_finite() else 0.0
	var left := Vector2(_way[_leg].x - here.x, _way[_leg].z - here.z).length()
	for i in range(_leg + 1, _way.size()):
		left += _way[i].distance_to(_way[i - 1])
		if left > 60.0:
			break
	return left

# Whether it's stopped to fight, or it's a player who's stopped for whatever reason. A bot that's only slow, as they all are leaving the
# base, soon won't be: they take turns instead.
static func _has_stopped(other: RCArena.Entry) -> bool:
	return other.robot.body.linear_velocity.length() < STOPPED and (other.fights or not other.lane or other.robot.guns != null and other.robot.guns.has_nano())

# Where to steer for instead, if any of its team have stopped in its way: beside them, on whichever side there's room for it.
func _round(here: Vector3, to: Vector3, left: float) -> Vector3:
	var was := _passing
	_passing = 0.0
	if _heading.length() < 0.5:
		return to
	var side := Vector2(-_heading.y, _heading.x)
	var wide := _robot.reach(Vector3(side.x, 0, side.y))
	var in_way := [] # [how far on, how far to the right, how much room it needs] each
	for other in _arena.entries:
		if other == _entry or other.team != _entry.team or not other.robot or not other.robot.alive or not _has_stopped(other):
			continue
		var off := other.robot.box_middle() - here
		var on := Vector2(off.x, off.z).dot(_heading)
		var long := other.robot.reach(Vector3(_heading.x, 0, _heading.y)) + _robot.reach(Vector3(_heading.x, 0, _heading.y))
		if absf(off.y) < 6.0 and on > -long and on < minf(24.0, left + 2.0):
			in_way.append([on, Vector2(off.x, off.z).dot(side), other.robot.reach(Vector3(side.x, 0, side.y)) + wide + 0.5])
	var line := Vector2(to.x - here.x, to.z - here.z).dot(side)
	if not in_way.any(func(one: Array) -> bool: return absf(one[1] - line) < one[2] and absf(one[1]) < one[2] + 4.0):
		return to
	var best := INF
	var least := INF
	for way: float in [-1.0, 1.0]:
		var across := line
		for i in in_way.size(): # past the first might be into the next
			for one: Array in in_way:
				if absf(one[1] - across) < one[2]:
					across = one[1] + way * one[2]
		var fits := true
		for one: Array in in_way:
			for more: float in [0.0, 6.0]:
				var beside := _heading * maxf(one[0] + more, 0.0) + side * across
				fits = fits and RCWays.stand(_arena, here + Vector3(beside.x, 0, beside.y), 3.0, true).is_finite()
		var cost := absf(across) - (4.0 if way == was else 0.0) # it doesn't change its mind halfway
		if fits and cost < least:
			least = cost
			best = across
			_passing = way
	if not best < INF:
		return to
	var on := 9.0
	for one: Array in in_way:
		if one[0] > 0.0:
			on = clampf(one[0] * 0.7, 5.0, on)
	var steer := _heading * on + side * best
	return here + Vector3(steer.x, 0, steer.y)

# Turns aside for any robot it'd run into, going by where they'll both be. The way to go, and how fast: 0 to 1.
func _dodge(wanted: Vector2, moving: Vector2, ramming: bool) -> Vector3:
	var pace := 1.0
	var push := Vector2.ZERO
	var side := Vector2(-wanted.y, wanted.x) # to its right
	var here := _robot.box_middle()
	var waits := false
	for other in _arena.entries:
		if other == _entry or not other.robot or not other.robot.alive or ramming and other.robot == _enemy:
			continue
		var there := other.robot.box_middle()
		var off := Vector2(there.x - here.x, there.z - here.z)
		var far := off.length()
		if far > 32.0 or absf(there.y - here.y) > 6.0 or far < 0.01:
			continue
		var line := Vector3(off.x, 0, off.y) / far
		var room := _robot.reach(line) + other.robot.reach(line) + CLEARANCE + (3.0 if other.team != _entry.team else 0.0)
		var theirs := Vector2(other.robot.body.linear_velocity.x, other.robot.body.linear_velocity.z)
		var stopped := other.team == _entry.team and _has_stopped(other)
		if stopped and _passing and far >= room - CLEARANCE: # it's on its way round them
			continue
		var going := wanted * maxf(moving.length(), 5.0)
		var closing := theirs - going
		var when := clampf(-off.dot(closing) / maxf(closing.length_squared(), 0.01), 0.0, AHEAD)
		var then := off + closing * when
		var miss := then.length()
		if miss >= room and far >= room:
			continue
		var near := clampf(1.0 - miss / room, 0.0, 1.0) * (1.0 - 0.5 * when / AHEAD)
		if far < room: # too close already
			near = maxf(near, clampf(1.3 - far / room, 0.0, 1.0))
		var aside := then.dot(side)
		if absf(aside) < 0.6: # dead ahead: everyone keeps right, so two meeting go different ways
			aside = -1.0
		push -= side * signf(aside) * near * 1.6
		if far < room:
			push -= off / far * near
		var in_front := off.normalized().dot(wanted)
		if other.team == _entry.team and not (stopped and _passing) and other.to_go < _entry.to_go and far < room + 1.5 and _waiting >= 0.0: # whoever has least far to go has right of way
			if stopped and in_front > 0.6:
				other.pressed = 0.6
			if _robot.guns.has_nano() and _is_in_path(here, there, _heading_of(other)): # waiting here's no help to them
				pass
			elif in_front > -0.2 and moving.length() < 9.0: # it lets them by
				waits = true
			else: # they're behind it: it gets out of their way, straight on
				push = Vector2.ZERO
				continue
		if in_front > 0.6 and far < room + 8.0: # it'd be into the back of them
			var along := maxf(theirs.dot(wanted), 0.0)
			if stopped and far < room + 4.0:
				other.pressed = 0.6
			pace = minf(pace, clampf((far - room) / 8.0 + along / 16.0, 0.15 if other.team == _entry.team else 0.0, 1.0))
	if waits:
		_waiting += _step
		if _waiting > 2.0: # they aren't going anywhere either
			_waiting = -2.5
		return Vector3(wanted.x, wanted.y, 0.0)
	_waiting = minf(_waiting + _step, 0.0)
	var way := wanted + push
	if way.length() > 0.1: # never so far aside that it'd turn round
		way = wanted.rotated(clampf(wanted.angle_to(way), -1.1, 1.1))
	if push.length() > 0.2 and way.length() > 0.1: # but not into a wall, or off a bridge
		if not _is_open(way):
			way = wanted.rotated(-clampf(wanted.angle_to(wanted + push), -1.1, 1.1))
			if way.length() < 0.1 or not _is_open(way): # nor the other side of them. There's no room for both: it waits
				way = wanted
				pace = minf(pace, 0.3)
	return Vector3(way.x, way.y, pace) if way.length() > 0.1 else Vector3(side.x, side.y, pace)

func _is_open(way: Vector2) -> bool:
	return RCWays.stand(_arena, _robot.body.position + Vector3(way.x, 0, way.y).normalized() * 6.0, 3.0, true).is_finite()

# Not getting anywhere: back off, whichever way there's room, and find another way.
func _mind_jams(delta: float, here: Vector3, bearing: float) -> void:
	if not _was.is_finite() or here.distance_to(_was) > 1.2:
		_was = here
		_trying = 0.0
		return
	_trying += delta if absf(_entry.controls.throttle) > 0.1 or absf(bearing) < 0.5 else delta * 0.3
	if _robot.body.basis.y.y < 0.4 and _trying > 0.8:
		_entry.controls.flip = true
		_trying = 0.0
		return
	if _trying < 1.8:
		return
	_trying = 0.0
	_jams += 1.0
	if _jams > 2.5: # it's hooked on something: as a player would, it uses the key that puts it back on its wheels
		_entry.controls.flip = true
		_jams = 1.0
		_was = Vector3.INF
		_find_way()
		return
	var forward := _robot.body.basis.z
	var from := _robot.box_middle()
	var room := _room(from, forward)
	var behind := _room(from, -forward)
	if _jams > 1.4: # the last way didn't do it: there's something it can't see from there, like the end of a railing
		_back_way = -_back_way
	else:
		_back_way = -1.0 if behind > 2.0 or behind >= room else 1.0
	_back_steer = (-signf(bearing) if bearing else 1.0) * 0.7
	if not _on_wheels(): # these turn the same way whichever way they're going
		_back_steer = -_back_steer
	_backing = randf_range(0.6, 0.9) + _jams * 0.2
	_hold = 0.0
	_aside = randf_range(-2.5, 2.5)
	_way.clear()
	_goal = Vector3.INF

# Metres there are that way before it bumps into something.
func _room(from: Vector3, way: Vector3) -> float:
	var struck := _arena.trace(from, way, 14.0, _robot)
	return (struck.distance if struck else 14.0) - _robot.reach(way)

# --- Fighting ---

func _shoot(delta: float) -> void:
	var controls := _entry.controls
	var guns := _robot.guns
	var eye := _eye()
	if guns.has_rails() and guns.next_gun and guns.next_gun in _robot.weapons: # along the barrel: from above it, a near miss would have the gun aiming at whatever's far behind them
		eye = _robot.at * _robot.gun(guns.next_gun).origin
	var wanted := eye + _robot.body.basis.z * 20.0
	var aim := wanted # without leading them
	var healing := _patient != null and guns.has_nano()
	var target := _patient if healing else _enemy
	if target:
		var away := eye.distance_to(target.middle())
		wanted = target.middle()
		if not healing:
			if guns.has_rails() or _lobs():
				wanted = _part_of(target, eye)
			wanted += _off * away * lerpf(SLOPPY.x, SLOPPY.y, _skill) * _style.aim * (EASY if easy else 1.0)
			aim = wanted
			wanted += (target.body.linear_velocity - _robot.body.linear_velocity) * 0.8 / lerpf(REACTION.x, REACTION.y, _skill) # or it'd always be behind them
		if _lobs(): # shells take time to get there, and drop
			var flight := away / _arena.tune.plasma_speed
			wanted += target.body.linear_velocity * flight + Vector3.UP * 3.0 * flight * flight
	_mark = _mark.lerp(wanted, 1.0 - exp(-lerpf(REACTION.x, REACTION.y, _skill) * delta)) if _mark.is_finite() else wanted
	if eye.distance_squared_to(_mark) < 0.01:
		return
	controls.view = Transform3D(Basis(), eye).looking_at(_mark, Vector3.UP if absf(eye.direction_to(_mark).y) < 0.99 else Vector3.BACK)
	controls.second = false
	if healing:
		controls.firing = eye.distance_to(target.middle()) < _arena.tune.nano_range
		return
	if guns.has_rails() and not guns.reloading() and (guns.shots() == 0 or not _enemy and guns.shots() < guns.full_load()):
		controls.reload = true
	var away_now := eye.distance_to(_enemy.middle()) if _enemy else INF
	var on: bool = _enemy != null and _in_sight and away_now < _style.reach and _mark.distance_to(aim) < (1.0 if guns.has_rails() else 1.5 if _lobs() else _enemy.extent)
	if guns.has_rails() and _robot.body.linear_velocity.length() > 6.0 and away_now > _style.near * 0.6: # not till it's stopped
		on = false
	_look_along(delta, on)
	on = on and _clear
	if _burst > 0.0:
		_burst -= delta
		if _burst <= 0.0:
			_rest = _pause(away_now) * (EASY if easy else 1.0)
	else:
		_rest -= delta
		if _rest <= 0.0 and on:
			_burst = _squeeze(away_now)
	controls.firing = _burst > 0.0 and on
	if _was_firing and not controls.firing and (guns.has_rails() or _lobs()): # the next one's aimed afresh
		_aim_at = null
		_aim_off()
	_was_firing = controls.firing

# How far off it aims: a bit different each time, and now and then hardly at all.
func _aim_off() -> void:
	_off = RCStage.scatter(randf_range(0.2, 1.3))

# Whether it has plasma cannons.
func _lobs() -> bool:
	return not _robot.weapons.is_empty() and _robot.weapons[0].block.type == RCGrid.Part.PLASMA

# Where a rail gun or a plasma cannon's aimed: at one of their guns, what they get about on, or now and then their seat, whichever it can see. If it can't see any,
# the middle.
func _part_of(them: RCRobot, from := Vector3.INF) -> Vector3:
	if from.is_finite() and (not _aim_at or not them.health.has(_aim_at)) and (_robot.guns.shots() > 0 or _lobs()):
		var parts := them.health.keys().filter(func(b: RCGrid.Block) -> bool: return not RCGrid.is_structural(b.type) and not RCGrid.is_rod(b.type) and not b.type in [RCGrid.Part.PILOT, RCGrid.Part.PLATE])
		parts.shuffle()
		if them.design.seat and randf() < (lerpf(BLAST_SEAT.x, BLAST_SEAT.y, _skill) if _lobs() else lerpf(SEAT.x, SEAT.y, _skill)):
			parts.push_front(them.health.keys().filter(func(b: RCGrid.Block) -> bool: return b.type == RCGrid.Part.PILOT).front())
		_aim_at = null
		for part: RCGrid.Block in parts.slice(0, 5):
			var way := from.direction_to(_place_on(them, part))
			if them.raycast(from, way, 400.0).get("block") == part:
				_aim_at = part
				break
		if not _aim_at: # the middle: it still has to be one of theirs, so as not to look again every step
			var struck := them.raycast(from, from.direction_to(them.middle()), 400.0)
			_aim_at = struck.get("block")
	return _place_on(them, _aim_at) if _aim_at else them.middle()

static func _place_on(them: RCRobot, part: RCGrid.Block) -> Vector3:
	var tall := Vector3(0.5, 0, 1) if part.type == RCGrid.Part.PILOT else Vector3.ZERO # its own cell's at the bottom of its back
	return them.at * RCGrid.cell_to_godot(Vector3(part.cell) + tall)

# Whether a shot now would get to them: a gun's turned that way, and nothing's in front of its barrel, one of its own team included.
func _look_along(delta: float, on: bool) -> void:
	_checked += delta
	if not on:
		_clear = false
		_masked = maxf(_masked - delta, 0.0)
		return
	if _clear:
		_masked = 0.0
	if _checked < (0.1 if _robot.guns.has_rails() else 0.25):
		return
	var since := minf(_checked, 0.3)
	_checked = 0.0
	_clear = not _robot.weapons
	var best: RCRobot.Weapon
	var least := INF
	for weapon in _robot.weapons:
		if weapon.in_arc and (weapon.loaded or not _robot.guns.has_rails()):
			var gun := _robot.at * _robot.gun(weapon)
			var off := gun.basis.z.angle_to(_mark - gun.origin)
			if off < least:
				least = off
				best = weapon
	if not best:
		_masked += since
		return
	var from: Vector3 = _robot.at * _robot.gun(best) * best.info.muzzle
	var far := from.distance_to(_mark)
	if least > maxf(RCWeapons.FORGIVE, minf(1.0 / far, 0.1) if _robot.guns.has_rails() else 0.1): # it's still turning
		return
	var struck := _arena.trace(from, from.direction_to(_mark), far + 4.0, _robot)
	var who: RCRobot = struck.get("robot")
	_clear = not struck or who and who.team != _entry.team or not who and struck.distance > far - 1.5
	if not _clear:
		_masked += since

# How long it holds the trigger for, and how long it lets go for after.
func _squeeze(away: float) -> float:
	if _robot.guns.has_rails() or not _robot.weapons or _lobs():
		return 0.15 # one click, one shot
	return randf_range(1.2, 2.4) if away < TAP else randf_range(0.25, 0.4)

func _pause(away: float) -> float:
	if _robot.guns.has_rails():
		return randf_range(0.7, 1.4)
	if _lobs():
		return randf_range(0.1, 0.4)
	return randf_range(0.5, 1.1) if away < TAP else randf_range(0.45, 0.8)

func _eye() -> Vector3:
	return _robot.middle() + Vector3.UP * (_robot.extent * 0.5 + 1.0)

# The nearest enemy, but any it can see before one it can't, and rather the one it's on already. It forgets one it hasn't seen for a while.
func _look_round() -> void:
	var eye := _eye()
	if not _robot.guns.has_rails(): # they wait till they've had their shot
		_aim_off()
	var best: RCRobot
	var nearest := INF
	var healer := _robot.guns.has_nano()
	var was := _patient
	_patient = null
	var worst := 0.97
	for other in _arena.entries:
		if not other.robot or not other.robot.alive or other == _entry:
			continue
		var away := other.robot.middle().distance_to(eye)
		if _robot.same_side(other.robot):
			if healer and away < 140.0:
				var need := other.robot.soundness() + away / 200.0
				# With a fight on, a scratch isn't worth going to, but it finishes anyone it's started on.
				var enough := 1.0 if other.robot == was or not _enemy else 0.97
				if other.robot.soundness() < enough and need < worst + 0.45:
					worst = need - 0.45
					_patient = other.robot
			continue
		if other.robot == _enemy:
			away *= 0.6
		if away < nearest and away < _style.reach * 1.6 and _arena.clear(eye, other.robot.middle()):
			nearest = away
			best = other.robot
	if best:
		if best != _enemy and (not _enemy or _is_there()):
			_hold = 0.0
		_enemy = best
		_in_sight = true
		_lost = 0.0
	else:
		_in_sight = false
		if _lost > REMEMBER:
			_enemy = null
	_entry.foe = _enemy if _in_sight else null
