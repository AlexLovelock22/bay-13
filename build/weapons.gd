class_name RCWeapons
extends Node3D
## Aims and fires one robot's weapons, whoever is in charge of it. SMGs and plasma cannons have RC26's rules, numbers and
## sounds (RCRobot.cpp, RCPlasmaProjectile.cpp); rail guns work like Robocraft's. The numbers to tune are in build/tuning.gd.

const CLICKING := 0.15 # seconds between clicks that still count as holding the trigger, or clicking fast would keep an SMG exact
const MAX_LASERS := 6 # fire in turn; more are spares that step in as these are shot off or can't reach the target
const MAX_CANNONS := 6 # fire together; the same goes for more
const AT_ONCE := 2 # of them always go at once. The rest straggle (RCTuning.plasma_ragged)
const MAX_RAILS := 6 # shots in a full load: one a gun
const RAIL_LOAD := 0.2 # seconds each shot takes to go in, one after another once they've charged. It's part of rail_reload
const CHARGE_SOUND := 10.8 # seconds audio/rail_charge.wav lasts
const REACH := 1500.0 # metres: from any corner of the map to any other
const LONGEST := 20.0 # seconds a plasma shell can fly, if it never comes down on anything
const TWIN_GAP := 0.055 # seconds between a twin gun's two barrels
const LASER_PUSH := 25.0 # N s, for a tier 5 SMG. Quicker ones push less with each shot (RCTiers.pace)
const LASER_SHAKE := 0.25 # the same goes for this (RCTiers.shake)
const RAIL_PUSH := 400.0
const TESLA_PUSH := 150.0
const FORGIVE := deg_to_rad(3.0) # a gun this close to on target shoots straight at it
const HEARD := 1.0 / 120.0 # seconds between the physics steps that move others' robots and say where they're looking
const PICK := 1.0 / 120.0 # seconds between picking which rail gun is next
const PLASMA := Color(0.3, 0.45, 1.0)
const RAIL := Color(0.08, 0.65, 1.0)

signal hit(destroyed: bool, shielded: bool) ## Shielded if it was an electroplate's shield that took it.
signal dealt(to: RCRobot, amount: float, place: Vector3) ## Health taken off them, and the part that lost most, on the robot.

class Shell:
	var kind: int # of the cannon it's from
	var position: Vector3
	var velocity: Vector3
	var age := 0.0
	var aside := Vector3.ZERO # how far off its real path it's drawn, at first
	var settle := 1.0 # seconds until it's on it
	var look: RCPlasmaBall # null if nobody is watching
	var shown: Vector3

var tune: RCTuning
var fx: RCStage
var arena: RCArena
var nano: RCNano # the nano healers' beams
var blades: RCBlades # its tesla blades
var shielded := false # whether a shield took the last shot (RCRobot.damage), until it's reported
var healed := 0.0 # health its beams have given since this was last set to 0
var mended := 0.0 # and the same in whole robots
var aim_point := Vector3.ZERO
var target: RCRobot # what's under the crosshair
var _view := Transform3D()
var _robot: RCRobot
var _laser_wait := 0.0
var _held := 0.0 # seconds the trigger has, less however much it has settled since
var _let_go := INF # seconds since the trigger was
var _plasma_wait := 0.0
var _rail_wait := 0.0
var _rail_reload := 0.0 # seconds left
var _rail_missing := 0 # shots there were to load when it began
var _was_firing := false
var _smothered := 0.0 # seconds left to say so, after firing with every gun blocked by the robot itself
var next_gun: RCRobot.Weapon = null # the rail gun that would fire now
var _rail_clicked := false # a click that hasn't been answered yet
var _turns := {} # SMG (its block) -> when its next turn is, in seconds of firing. Whichever's is soonest goes next
var _turn := 0.0 # and when the last one's was
var _second_bolts: Array[Dictionary] = []
var _late: Array[Dictionary] = [] # plasma cannons that have yet to fire their part of the volley
var _volley := 0 # shells that have gone in this one
var _shells: Array[Shell] = []
var _last_impact := -1.0
var _reload_sound := false
var _unaimed := 0.0 # seconds since it last aimed (RCRobot.gap)
var _untraced := INF # and since it last looked what it's aiming at
var _unpicked := 0.0 # and since it last picked which rail gun is next

func _init(robot: RCRobot, in_arena: RCArena) -> void:
	_robot = robot
	arena = in_arena
	tune = robot.tune
	fx = robot.fx
	nano = RCNano.new(self)
	add_child(nano)
	blades = RCBlades.new(self)
	add_child(blades)
	_load_rails()

func _exit_tree() -> void:
	for shell in _shells:
		_remove(shell)
	_shells.clear()

## Puts a shot in up to six rail guns.
func _load_rails() -> void:
	for i in _robot.weapons.size():
		_robot.weapons[i].loaded = i < MAX_RAILS

func has_rails() -> bool:
	return not _robot.weapons.is_empty() and _robot.weapons[0].block.type == RCGrid.Part.RAIL

func has_nano() -> bool:
	return not _robot.weapons.is_empty() and _robot.weapons[0].block.type == RCGrid.Part.NANO

func has_blades() -> bool:
	return not _robot.blades.is_empty()

## How many times closer right click brings things. 1 for guns that can't zoom.
func zoom() -> float:
	if _robot.weapons.is_empty() or has_nano():
		return 1.0
	return tune.rail_zoom if has_rails() else tune.gun_zoom

## Rail shots left, and how many a full load is.
func shots() -> int:
	return _robot.weapons.filter(func(w: RCRobot.Weapon) -> bool: return w.loaded).size()

func full_load() -> int:
	return mini(_robot.weapons.size(), MAX_RAILS)

func reloading() -> bool:
	return _rail_reload > 0.0

## Reloads every rail gun. It takes as long for one shot as for six, and none can fire meanwhile.
func reload() -> void:
	if not has_rails() or reloading() or shots() >= full_load():
		return
	_rail_reload = tune.rail_reload
	_rail_missing = full_load() - shots()
	_sound_for_driver("rail_charge", CHARGE_SOUND / (tune.rail_reload - _rail_missing * RAIL_LOAD))

## How far the rail guns are through what they're doing while they reload, 0 to 1: charging, and then each shot going in.
func loading() -> float:
	var going_in := _rail_missing * RAIL_LOAD
	if _rail_reload > going_in:
		return 1.0 - (_rail_reload - going_in) / (tune.rail_reload - going_in)
	return 1.0 - fposmod(_rail_reload, RAIL_LOAD) / RAIL_LOAD

# Once they've charged, the shots go in one by one, no two at quite the same pitch. None can fire till they're all in.
func _put_in_rails() -> void:
	var left := ceili(_rail_reload / RAIL_LOAD - 0.001) # still to go in
	var full := full_load()
	for i in full:
		if full - shots() <= left:
			return
		if not _robot.weapons[i].loaded:
			_robot.weapons[i].loaded = true
			_sound_for_driver("rail_load_%d" % (MAX_RAILS - full + shots()), randf_range(0.94, 1.06)) # the last is always number 6

## The rail gun that would fire now: of those with a shot and a clear line, the one nearest to on target. Or null.
## It stays with the one it picked before unless another is clearly better, or the laser line would flicker between them.
func _next_rail() -> RCRobot.Weapon:
	var best: RCRobot.Weapon = null
	var least := INF
	var before := INF
	for weapon in _robot.weapons:
		if not weapon.loaded or not weapon.in_arc:
			continue
		var gun := _robot.at * _robot.gun(weapon)
		var off := gun.basis.z.angle_to(aim_point - gun.origin)
		if off >= least and weapon != next_gun or _muzzle(weapon).blocked:
			continue
		if weapon == next_gun:
			before = off
		if off < least:
			least = off
			best = weapon
	return next_gun if best and before <= least + FORGIVE else best

# Whether it would fire this frame, with the trigger held.
func _shot_due() -> bool:
	match _robot.weapons[0].block.type:
		RCGrid.Part.LASER: return _laser_wait <= 0.0
		RCGrid.Part.PLASMA: return _plasma_wait <= 0.0
		RCGrid.Part.RAIL: return _rail_clicked and _rail_wait <= 0.0
	return true

# Now and then is enough, unless the one it picked can't fire any more or it's needed now: it's slow, with a big robot.
func _pick_rail(delta: float, now: bool) -> void:
	_unpicked += delta
	if reloading():
		next_gun = null
	elif now or _unpicked >= PICK or next_gun and not (next_gun.loaded and next_gun.in_arc):
		_unpicked = 0.0
		next_gun = _next_rail()

# What shows which rail guns have their shot, and where the next one would land.
func _show_rails(delta: float) -> void:
	_pick_rail(0.0, false)
	var muzzles := _robot.weapons.map(func(w: RCRobot.Weapon) -> Variant:
		return (_robot.at * _robot.gun(w)).translated_local(w.info.muzzle + Vector3(0, 0, 0.03)) if w.loaded and not _robot.unseen else null)
	fx.crackle(muzzles, _tint(RAIL), delta)
	if not next_gun or _robot.unseen or fx.me != _robot: # the scope does the job
		return
	var muzzle := _muzzle(next_gun)
	var struck := arena.trace(muzzle.from, muzzle.dir, REACH, _robot)
	fx.sight(muzzle.from, struck.position if struck else muzzle.from + muzzle.dir * REACH, RAIL * 0.14)

## How ready the weapons are, 0 to 1.
func charge() -> float:
	if has_rails():
		return 1.0 - _rail_reload / tune.rail_reload
	return 1.0 - clampf(_plasma_wait / tune.plasma_refire, 0.0, 1.0)

## Degrees an SMG's shots can go astray by just now.
func spread() -> float:
	return tune.laser_spread * clampf((_held - tune.laser_steady) / tune.laser_unsteady, 0.0, 1.0)

func can_reach() -> bool:
	return _smothered <= 0.0 and _robot.weapons.any(func(w: RCRobot.Weapon) -> bool: return w.in_arc)

## Every frame, once the robot and camera have moved. Aims where the middle of the view points.
func update(delta: float, controls: RCControls) -> void:
	var view := controls.view
	var firing := controls.firing
	if controls.reload:
		controls.reload = false
		reload()
	_fly(delta)
	var longest := tune.laser_steady + tune.laser_unsteady
	_let_go = 0.0 if firing else _let_go + delta
	_held = minf(_held + delta, longest) if _let_go < CLICKING and (_was_firing or _held > 0.0) else maxf(_held - delta * longest / tune.laser_settle, 0.0)
	_laser_wait = maxf(_laser_wait - delta, -delta if firing else 0.0)
	_plasma_wait = maxf(_plasma_wait - delta, 0.0)
	_smothered = maxf(_smothered - delta, 0.0)
	if _reload_sound and _plasma_wait <= 0.0:
		_reload_sound = false
		_sound_for_driver("plasma_reloaded")
	_rail_wait = maxf(_rail_wait - delta, 0.0)
	_rail_clicked = firing and (_rail_clicked or not _was_firing)
	_was_firing = firing
	if reloading():
		_rail_reload = maxf(_rail_reload - delta, 0.0)
		_put_in_rails()
	if not (arena.hurts and _robot.led): # they bite whatever they touch, wherever anyone's looking. On the server, players' own computers say when
		blades.update(delta)
	if not _robot.weapons:
		nano.end()
		next_gun = null
		if has_blades() and fx.me == _robot:
			_view = view
			var ahead := arena.trace(view.origin, -view.basis.z, REACH, _robot)
			target = ahead.get("robot")
			aim_point = ahead.position if ahead else view.origin - view.basis.z * REACH
		return
	_unaimed += delta
	_untraced += delta
	var due := firing and _shot_due()
	# A healer out of view still can't wait as long: its beams reach robots that aren't.
	var wait := _robot.gap if not has_nano() else 0.0 if arena.hurts else minf(_robot.gap, RCRobot.FAR_GAP)
	if _robot.led and not due and _unaimed < wait: # too far off, or out of view, to tell
		_fire_second_barrels(delta)
		_fire_late_cannons(delta)
		if has_rails():
			_show_rails(delta)
		return
	var since := _unaimed
	_unaimed = 0.0
	var looking := -view.basis.z
	_view = view
	var seen := {}
	if not _robot.led or due or has_nano() or _untraced >= HEARD: # where others look only changes that often
		_untraced = 0.0
		seen = arena.trace(view.origin, looking, REACH, _robot)
		target = seen.get("robot")
		aim_point = seen.position if seen else view.origin + looking * REACH
	if has_nano():
		nano.update(since, seen, view, aim_point, firing, controls.second)
		_robot._draw_weapons()
		return
	_robot.aim_all(_robot.weapons, aim_point, since)
	_robot._draw_weapons()
	if has_rails():
		_pick_rail(delta, _rail_clicked)
	_fire_second_barrels(delta)
	_fire_late_cannons(delta)
	if firing:
		if _robot.weapons[0].block.type == RCGrid.Part.LASER:
			_fire_laser()
		elif has_rails():
			_fire_rail()
		elif _plasma_wait <= 0.0:
			_fire_cannons()
	if has_rails():
		_show_rails(delta)

## Where a shot leaves from and which way it goes, and whether the robot's own blocks are in its way.
func _muzzle(weapon: RCRobot.Weapon) -> Dictionary:
	var gun := _robot.at * _robot.gun(weapon)
	var tip: Vector3 = weapon.info.muzzle
	var from := gun * tip
	# Shots go where the gun points, which is behind the crosshair while it's still swivelling.
	var at_target := aim_point - gun.origin
	var pointing := gun.basis.z.normalized()
	var off := pointing.angle_to(at_target)
	if off > 0.0001:
		pointing = pointing.slerp(at_target.normalized(), minf(FORGIVE / off, 1.0))
	var dir := (gun.origin + pointing * at_target.length() - from).normalized()
	if dir.dot(gun.basis.z) < 0.5: # aiming at something closer than the barrel's end
		dir = gun.basis.z
	var blocked := _robot.raycast(gun * Vector3(tip.x, tip.y, 0), gun.basis.z, tip.z, true)
	if not blocked:
		blocked = _robot.raycast(from, dir, _robot.extent * 4.0 + RCGrid.CELL, true)
	return { from = from, dir = dir, blocked = blocked }

## Where a shot is drawn as coming from. Through the sights you are in among the guns with the robot out of sight, so it comes
## in from the bottom corner of the view on that gun's side. It only looks that way: shots still leave the real muzzle.
func _seen_from(weapon: RCRobot.Weapon, muzzle: Vector3) -> Vector3:
	if not _robot.unseen:
		return muzzle
	const AHEAD := 5.0
	var camera := get_viewport().get_camera_3d()
	var half := tan(deg_to_rad(camera.fov) / 2.0) * AHEAD
	var side := 1.0 if (muzzle - _robot.middle()).dot(_view.basis.x) >= 0.0 else -1.0
	var lower := 1.0 + 0.12 * (_robot.weapons.find(weapon) % 3) # so a volley isn't all on top of itself
	return _view * Vector3(side * half * 1.5 * lower, -half * 1.5 * lower, -AHEAD)

## Seconds between the shots of one SMG.
func refire(gun: RCRobot.Weapon) -> float:
	return tune.laser_refire * RCTiers.pace(gun.block.kind)

func _fire_laser() -> void:
	if _laser_wait > 0.0:
		return
	var ready := [] # [gun, its muzzle] each
	var boxed_in := [] # the same, for those with the robot itself in the way: they sit it out if any others can fire
	for weapon in _robot.weapons:
		if weapon.in_arc and ready.size() < MAX_LASERS:
			var its_muzzle := _muzzle(weapon)
			(boxed_in if its_muzzle.blocked else ready).append([weapon, its_muzzle])
	if not ready:
		ready = boxed_in.slice(0, MAX_LASERS)
		_smothered = tune.laser_refire
	var active := ready.size()
	if active == 0:
		return
	# They take turns, each as often as its own tier fires, so a quick one doesn't hurry a slow one along.
	var next: Array = ready[0]
	var soonest := INF
	var rate := 0.0 # shots a second between them
	for one: Array in ready:
		rate += 1.0 / refire(one[0])
		var turn := maxf(_turns.get(one[0].block, 0.0), _turn) # one that's sat out doesn't get to catch up
		if turn < soonest:
			soonest = turn
			next = one
	var gun: RCRobot.Weapon = next[0]
	var muzzle: Dictionary = next[1]
	_turn = soonest
	_turns[gun.block] = soonest + refire(gun)
	_laser_wait += 1.0 / rate # carries the remainder over, so the rate doesn't depend on the frame rate
	var dir := RCStage.cone(muzzle.dir, spread())
	var struck := arena.trace(muzzle.from, dir, REACH, _robot)
	if muzzle.blocked and (not struck or muzzle.blocked.distance <= struck.distance):
		struck = { position = muzzle.blocked.position, normal = muzzle.blocked.normal, block = muzzle.blocked.block } # no robot, so it does nothing
	var to: Vector3 = struck.position if struck else muzzle.from + dir * REACH
	fx.bolt(muzzle.from if muzzle.blocked else _seen_from(gun, muzzle.from), to, struck, fx.hostile(_robot))
	if gun.info.get("twin", false) and not muzzle.blocked:
		_second_bolts.append({ gun = gun, to = to, wait = TWIN_GAP })
	fx.shake(_robot, LASER_SHAKE * RCTiers.shake(gun.block.kind))
	fx.sound("laser_fire", 5, muzzle.from, 0.45, 4.0, 40.0, 0.04, 6)
	if not struck:
		return
	report(arena.land(gun.block.kind, _robot, muzzle.from, dir, struck))

# A twin gun's other barrel goes off just after the first, to the same spot. It's only for show: the shot has already counted.
func _fire_second_barrels(delta: float) -> void:
	for i in range(_second_bolts.size() - 1, -1, -1):
		var bolt := _second_bolts[i]
		bolt.wait -= delta
		if bolt.wait > 0.0:
			continue
		_second_bolts.remove_at(i)
		if bolt.gun in _robot.weapons: # not shot off in the meantime
			fx.bolt(_seen_from(bolt.gun, _robot.at * _robot.gun(bolt.gun) * (bolt.gun.info.muzzle * Vector3(-1, 1, 1))), bolt.to, {}, fx.hostile(_robot))

# One click, one shot.
func _fire_rail() -> void:
	if not _rail_clicked or _rail_wait > 0.0:
		return
	_rail_clicked = false
	var gun := next_gun
	if not gun:
		_sound_for_driver("rail_empty")
		return
	gun.loaded = false
	_rail_wait = tune.rail_refire
	var muzzle := _muzzle(gun)
	var struck := arena.trace(muzzle.from, muzzle.dir, REACH, _robot)
	fx.rail(_seen_from(gun, muzzle.from), struck.position if struck else muzzle.from + muzzle.dir * REACH, struck, _tint(RAIL))
	_robot.body.apply_impulse(-muzzle.dir * _robot.body.mass * 0.6, muzzle.from - _robot.body.global_position)
	fx.shake(_robot, tune.rail_shake, 0.45)
	fx.sound("rail_fire", 3, muzzle.from, 1.0, 10.0, 120.0, 0.02)
	if not struck:
		return
	fx.sound("plasma_impact", 6, struck.position, 0.8, 12.0, 120.0, 0.03)
	report(arena.land(gun.block.kind, _robot, muzzle.from, muzzle.dir, struck))

func _fire_cannons() -> void:
	var ready: Array[RCRobot.Weapon] = []
	for weapon in _robot.weapons:
		if ready.size() >= MAX_CANNONS:
			break
		if not weapon.in_arc:
			continue
		_plasma_wait = tune.plasma_refire
		var muzzle := _muzzle(weapon)
		if muzzle.blocked:
			_fizzle(muzzle.blocked)
		else:
			ready.append(weapon)
	ready.shuffle() # so it isn't always the same ones that go first
	_volley = 0
	_late.clear()
	for i in ready.size():
		if i < AT_ONCE:
			_launch(ready[i])
		else:
			_late.append({ gun = ready[i], wait = randf_range(0.0, tune.plasma_ragged) })
	if _plasma_wait > 0.0:
		_sound_on_robot("plasma_charge")
		_reload_sound = true

# The rest of a volley, each from wherever its gun is and points by then.
func _fire_late_cannons(delta: float) -> void:
	for i in range(_late.size() - 1, -1, -1):
		var next := _late[i]
		next.wait -= delta
		if next.wait > 0.0:
			continue
		_late.remove_at(i)
		if next.gun in _robot.weapons: # not shot off in the meantime
			_launch(next.gun)

func _launch(weapon: RCRobot.Weapon) -> void:
	var muzzle := _muzzle(weapon)
	if muzzle.blocked:
		_fizzle(muzzle.blocked)
		return
	var shell := Shell.new()
	shell.kind = weapon.block.kind
	shell.position = muzzle.from
	shell.velocity = muzzle.dir * tune.plasma_speed
	var drawn_from := _seen_from(weapon, muzzle.from)
	shell.aside = drawn_from - shell.position
	shell.settle = maxf(muzzle.from.distance_to(aim_point) / tune.plasma_speed, 0.05) # when it gets there, so it looks dead straight
	shell.shown = drawn_from
	shell.look = fx.plasma_ball(drawn_from, _tint(PLASMA), _volley == 0) # one whoosh for the whole volley
	_shells.append(shell)
	fx.plasma_muzzle(drawn_from, muzzle.dir, _tint(PLASMA))
	_robot.body.apply_impulse(-muzzle.dir * _robot.body.mass * 0.25, muzzle.from - _robot.body.global_position)
	if _volley == 0:
		_sound_on_robot("plasma_fire", 6)
	elif _volley >= AT_ONCE: # quieter, or six of them would be deafening
		fx.sound("plasma_fire", 6, muzzle.from, 0.4, 4.0, 60.0, 0.06, 5)
	fx.shake(_robot, minf(0.5 + 0.08 * _volley, 1.0))
	_volley += 1

# Boxed in by the robot's own blocks: the shot goes no further than them.
func _fizzle(blocked: Dictionary) -> void:
	fx.sparks(blocked.position, blocked.normal, _tint(PLASMA), 8, 4.0, 30.0)

# Shells fly nearly straight at first, then gravity eases in, so long shots need lobbing.
func _fly(delta: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var shell := _shells[i]
		shell.age += delta
		shell.velocity.y -= 9.8 * lerpf(0.5, 1.0, minf(shell.age / 0.6, 1.0)) * delta
		var dir := shell.velocity.normalized()
		var step := shell.velocity.length() * delta
		var struck := arena.trace(shell.position - dir * 0.1, dir, step + 0.1, _robot)
		if struck or shell.age > LONGEST or not arena.contains(shell.position):
			_shells.remove_at(i)
			if struck:
				_explode(shell.kind, shell.position - dir * 0.1, dir, struck)
			_remove(shell)
			continue
		if not shell.look:
			shell.position += dir * step
			continue
		var drawn := shell.position + dir * step + shell.aside * maxf(1.0 - shell.age / shell.settle, 0.0)
		shell.position += dir * step
		shell.shown = drawn
		shell.look.fly(drawn)

## An enemy's shots are red.
func _tint(color: Color) -> Color:
	return RCEffects.HOSTILE if fx.hostile(_robot) else color

func _remove(shell: Shell) -> void:
	if is_instance_valid(shell.look):
		shell.look.finish()

func _explode(kind: int, from: Vector3, dir: Vector3, struck: Dictionary) -> void:
	var where: Vector3 = struck.position
	if struck.has("field"):
		fx.spasm(where, struck.normal, 11.0, true)
	fx.plasma_burst(where, struck.get("normal", -dir), tune.plasma_radius, _tint(PLASMA), fx.colour_of(struck))
	fx.scorch(RCScorch.BURN, struck)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_impact > 0.12: # a volley lands almost together: one sound rather than a pile-up
		_last_impact = now
		fx.sound("plasma_impact", 6, where, 1.0, 12.0, 120.0, 0.03)
	report(arena.land(kind, _robot, from, dir, struck))

## What a shot did: -1 nothing, or how many parts it destroyed.
func report(destroyed: int) -> void:
	if destroyed >= 0:
		hit.emit(destroyed > 0, shielded)
	shielded = false

# Reloading and the like: whoever's driving hears it just as well with the camera a long way back. To anyone else it's on the robot.
func _sound_for_driver(sound: String, pitch := 1.0) -> void:
	if fx.is_close(_robot):
		fx.sound_flat(sound, 0.7, _robot.body, pitch) # 0.7 is what Godot turns a sound on a robot down to, in each ear
	else:
		_sound_on_robot(sound, 0, pitch)

func _sound_on_robot(sound: String, versions := 0, pitch := 1.0) -> void:
	fx.sound(sound, versions, _robot.middle(), 1.0, 4.0, 40.0, 0.03 if versions else 0.0, 0, _robot.body, pitch)
