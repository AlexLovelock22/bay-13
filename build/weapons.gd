class_name RCWeapons
extends Node3D
## Aims and fires the player's weapons. SMGs and plasma cannons have RC26's rules, numbers and sounds (RCRobot.cpp,
## RCPlasmaProjectile.cpp); rail guns work like Robocraft's.
## The numbers to tune are on the Drive node.

const MAX_LASERS := 6 # fire in turn; more are spares that step in as these are shot off or can't reach the target
const MAX_CANNONS := 6 # fire together; the same goes for more
const MAX_RAILS := 6 # shots in a full load: one a gun
const REACH := 200.0
const TWIN_GAP := 0.035 # seconds between a twin gun's two barrels
const LASER_PUSH := 25.0 # N s
const RAIL_PUSH := 400.0
const FORGIVE := deg_to_rad(3.0) # a gun this close to on target shoots straight at it
const PLASMA := Color(0.3, 0.45, 1.0)
const RAIL := Color(0.08, 0.65, 1.0)

signal hit(destroyed: bool)

class Shell:
	var position: Vector3
	var velocity: Vector3
	var age := 0.0
	var aside := Vector3.ZERO # how far off its real path it's drawn, at first
	var settle := 1.0 # seconds until it's on it
	var look: MeshInstance3D
	var light: OmniLight3D
	var sound: AudioStreamPlayer3D

var drive: RCDrive
var arena: RCArena
var nano := RCNano.new() # the nano healers' beams
var aim_point := Vector3.ZERO
var target: RCRobot # what's under the crosshair
var _view := Transform3D()
var _robot: RCRobot
var _laser_wait := 0.0
var _plasma_wait := 0.0
var _rail_wait := 0.0
var _rail_reload := 0.0 # seconds left
var _was_firing := false
var next_gun: RCRobot.Weapon = null # the rail gun that would fire now
var _rail_clicked := false # a click that hasn't been answered yet
var _next_laser := 0
var _second_bolts: Array[Dictionary] = []
var _shells: Array[Shell] = []
var _shell_mesh := SphereMesh.new()
var _last_impact := -1.0
var _last := {} # sound -> which version played last
var _playing := {} # sound -> its players, oldest first
var _reload_sound := false

func _ready() -> void:
	nano.drive = drive
	add_child(nano)
	_shell_mesh.radius = 0.15
	_shell_mesh.height = 0.3
	_shell_mesh.radial_segments = 16
	_shell_mesh.rings = 8
	_shell_mesh.material = RCBuilder._light(PLASMA * 1.8)

func begin(robot: RCRobot) -> void:
	_second_bolts.clear()
	_robot = robot
	_laser_wait = 0.0
	_plasma_wait = 0.0
	_reload_sound = false
	_rail_wait = 0.0
	_rail_reload = 0.0
	_rail_clicked = false
	_was_firing = false
	_load_rails()
	nano.arena = arena
	if has_nano():
		nano.begin(robot)

func end() -> void:
	nano.end()
	next_gun = null
	if arena:
		arena.fx.crackle([], RAIL, 0.0)
		arena.fx.hide_sight()
	for shell in _shells:
		_remove(shell)
	_shells.clear()
	for player in get_children():
		if player != nano:
			player.queue_free()
	_playing.clear()
	_robot = null

## Puts a shot in up to six rail guns.
func _load_rails() -> void:
	for i in _robot.weapons.size():
		_robot.weapons[i].loaded = i < MAX_RAILS

func has_rails() -> bool:
	return _robot != null and not _robot.weapons.is_empty() and _robot.weapons[0].block.type == RCGrid.Part.RAIL

func has_nano() -> bool:
	return _robot != null and not _robot.weapons.is_empty() and _robot.weapons[0].block.type == RCGrid.Part.NANO

## How many times closer right click brings things. 1 for guns that can't zoom.
func zoom() -> float:
	if _robot == null or _robot.weapons.is_empty() or has_nano():
		return 1.0
	return drive.rail_zoom if has_rails() else drive.gun_zoom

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
	_rail_reload = drive.rail_reload
	_play_on_robot("rail_reload").pitch_scale = 15.0 / drive.rail_reload # the sound lasts 15 s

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

# What shows which rail guns have their shot, and where the next one would land.
func _show_rails(delta: float) -> void:
	next_gun = null if reloading() else _next_rail()
	var muzzles := _robot.weapons.map(func(w: RCRobot.Weapon) -> Variant:
		return (_robot.at * _robot.gun(w)).translated_local(w.info.muzzle + Vector3(0, 0, 0.03)) if w.loaded and not reloading() and not _robot.unseen else null)
	arena.fx.crackle(muzzles, RAIL, delta)
	if not next_gun or _robot.unseen: # the scope does the job
		arena.fx.hide_sight()
		return
	var muzzle := _muzzle(next_gun)
	var struck := arena.trace(muzzle.from, muzzle.dir, REACH, _robot)
	arena.fx.sight(muzzle.from, struck.position if struck else muzzle.from + muzzle.dir * REACH, RAIL * 0.14)

## How ready the weapons are, 0 to 1.
func charge() -> float:
	if has_rails():
		return 1.0 - _rail_reload / drive.rail_reload
	return 1.0 - clampf(_plasma_wait / drive.plasma_refire, 0.0, 1.0)

func can_reach() -> bool:
	return _robot.weapons.any(func(w: RCRobot.Weapon) -> bool: return w.in_arc)

## Every frame, once the robot and camera have moved. Aims where the middle of the view points.
func update(delta: float, view: Transform3D, firing: bool, second := false) -> void:
	_fly(delta)
	_laser_wait = maxf(_laser_wait - delta, -delta if firing else 0.0)
	_plasma_wait = maxf(_plasma_wait - delta, 0.0)
	if _reload_sound and _plasma_wait <= 0.0:
		_reload_sound = false
		_play_on_robot("plasma_reloaded")
	_rail_wait = maxf(_rail_wait - delta, 0.0)
	_rail_clicked = firing and (_rail_clicked or not _was_firing)
	_was_firing = firing
	if reloading():
		_rail_reload = maxf(_rail_reload - delta, 0.0)
		if not reloading():
			_load_rails()
			_play_on_robot("plasma_reloaded")
	if not _robot.weapons:
		nano.end()
		next_gun = null
		arena.fx.crackle([], RAIL, 0.0)
		arena.fx.hide_sight()
		return
	var looking := -view.basis.z
	var seen := arena.trace(view.origin, looking, REACH, _robot)
	_view = view
	target = seen.get("robot")
	aim_point = seen.position if seen else view.origin + looking * REACH
	if has_nano():
		nano.update(delta, seen, view, aim_point, firing, second)
		_robot._draw_weapons()
		return
	for weapon in _robot.weapons:
		_robot.aim(weapon, aim_point, delta)
	_robot._draw_weapons()
	if has_rails():
		next_gun = null if reloading() else _next_rail()
	_fire_second_barrels(delta)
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

func _fire_laser() -> void:
	if _laser_wait > 0.0:
		return
	var ready := _robot.weapons.filter(func(w: RCRobot.Weapon) -> bool: return w.in_arc)
	var active := mini(ready.size(), MAX_LASERS)
	if active == 0:
		return
	var gun: RCRobot.Weapon = ready[_next_laser % active]
	var muzzle := _muzzle(gun)
	_next_laser = (_next_laser + 1) % active
	_laser_wait += drive.laser_refire / active # carries the remainder over, so the rate doesn't depend on the frame rate
	var dir := RCEffects.cone(muzzle.dir, drive.laser_spread)
	var struck := arena.trace(muzzle.from, dir, REACH, _robot)
	if muzzle.blocked and (not struck or muzzle.blocked.distance <= struck.distance):
		struck = { position = muzzle.blocked.position, normal = muzzle.blocked.normal }
	var to: Vector3 = struck.position if struck else muzzle.from + dir * REACH
	arena.fx.bolt(_seen_from(gun, muzzle.from), to, struck)
	if gun.info.get("twin", false):
		_second_bolts.append({ gun = gun, to = to, wait = TWIN_GAP })
	drive.shake(0.25)
	_play("laser_fire", 5, muzzle.from, 0.45, 4.0, 40.0, 0.04, 6)
	if not struck:
		return
	_play("laser_hit", 4, struck.position, 0.45, 12.0, 120.0, 0.05, 4)
	if struck.get("robot"):
		var target: RCRobot = struck.robot
		_report(target.damage({ struck.block: drive.laser_damage }))
		if target.alive:
			target.body.apply_impulse(dir * LASER_PUSH, struck.position - target.body.global_position)
	elif struck.get("crate"):
		struck.crate.apply_impulse(dir * LASER_PUSH, struck.position - struck.crate.global_position)

# A twin gun's other barrel goes off just after the first, to the same spot. It's only for show: the shot has already counted.
func _fire_second_barrels(delta: float) -> void:
	for i in range(_second_bolts.size() - 1, -1, -1):
		var bolt := _second_bolts[i]
		bolt.wait -= delta
		if bolt.wait > 0.0:
			continue
		_second_bolts.remove_at(i)
		if bolt.gun in _robot.weapons: # not shot off in the meantime
			arena.fx.bolt(_seen_from(bolt.gun, _robot.at * _robot.gun(bolt.gun) * (bolt.gun.info.muzzle * Vector3(-1, 1, 1))), bolt.to, {})

# One click, one shot.
func _fire_rail() -> void:
	if not _rail_clicked or _rail_wait > 0.0:
		return
	_rail_clicked = false
	var gun := next_gun
	if not gun:
		_play_on_robot("rail_empty")
		return
	gun.loaded = false
	_rail_wait = drive.rail_refire
	var muzzle := _muzzle(gun)
	var struck := arena.trace(muzzle.from, muzzle.dir, REACH, _robot)
	arena.fx.rail(_seen_from(gun, muzzle.from), struck.position if struck else muzzle.from + muzzle.dir * REACH, struck, RAIL)
	_robot.body.apply_impulse(-muzzle.dir * _robot.body.mass * 0.6, muzzle.from - _robot.body.global_position)
	drive.shake(drive.rail_shake, 0.45)
	_play("rail_fire", 3, muzzle.from, 1.0, 10.0, 120.0, 0.02)
	if not struck:
		return
	_play("plasma_impact", 6, struck.position, 0.8, 12.0, 120.0, 0.03)
	if struck.get("robot"):
		var target: RCRobot = struck.robot
		_report(target.pierce(struck.block, struck.position, muzzle.dir, drive.rail_damage, drive.rail_depth))
		if target.alive:
			target.body.apply_impulse(muzzle.dir * RAIL_PUSH, struck.position - target.body.global_position)
	elif struck.get("crate"):
		struck.crate.apply_impulse(muzzle.dir * RAIL_PUSH, struck.position - struck.crate.global_position)

func _fire_cannons() -> void:
	var fired := 0
	for weapon in _robot.weapons:
		if fired >= MAX_CANNONS:
			break
		if not weapon.in_arc:
			continue
		var muzzle := _muzzle(weapon)
		_plasma_wait = drive.plasma_refire
		if muzzle.blocked: # boxed in by the robot's own blocks: the shot fizzles against them
			arena.fx.sparks(muzzle.blocked.position, muzzle.blocked.normal, PLASMA, 8, 4.0, 30.0)
			continue
		var shell := Shell.new()
		shell.position = muzzle.from
		shell.velocity = muzzle.dir * drive.plasma_speed
		var drawn_from := _seen_from(weapon, muzzle.from)
		shell.aside = drawn_from - shell.position
		shell.settle = maxf(muzzle.from.distance_to(aim_point) / drive.plasma_speed, 0.05) # when it gets there, so it looks dead straight
		shell.look = MeshInstance3D.new()
		shell.look.mesh = _shell_mesh
		shell.look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.look.layers = RCBuilder.ROBOT_LAYER
		add_child(shell.look)
		shell.look.global_position = drawn_from
		shell.light = arena.fx.make_light()
		shell.light.light_color = PLASMA.linear_to_srgb()
		shell.light.light_energy = 2.0
		shell.light.omni_range = 7.0
		shell.light.global_position = drawn_from
		shell.light.show()
		if fired == 0: # one whoosh for the whole volley
			shell.sound = _play("plasma_trail", 0, shell.position, 1.8, 15.0, 80.0)
		_shells.append(shell)
		arena.fx.sparks(drawn_from, muzzle.dir, PLASMA, 10, 6.0, 30.0)
		arena.fx.flash(drawn_from, PLASMA, 3.0, 5.0, 0.12)
		_robot.body.apply_impulse(-muzzle.dir * _robot.body.mass * 0.25, muzzle.from - _robot.body.global_position)
		fired += 1
	if fired:
		_play_on_robot("plasma_fire", 6)
		drive.shake(minf(0.5 + 0.08 * (fired - 1), 1.0))
	if _plasma_wait > 0.0:
		_play_on_robot("plasma_charge")
		_reload_sound = true

# Shells fly nearly straight at first, then gravity eases in, so long shots need lobbing.
func _fly(delta: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var shell := _shells[i]
		shell.age += delta
		shell.velocity.y -= 9.8 * lerpf(0.5, 1.0, minf(shell.age / 0.6, 1.0)) * delta
		var dir := shell.velocity.normalized()
		var step := shell.velocity.length() * delta
		var struck := arena.trace(shell.position - dir * 0.1, dir, step + 0.1, _robot)
		if struck or shell.age > 4.0:
			_shells.remove_at(i)
			if struck:
				_explode(struck.position)
			_remove(shell)
			continue
		var before: Vector3 = shell.look.global_position
		var drawn := shell.position + dir * step + shell.aside * maxf(1.0 - shell.age / shell.settle, 0.0)
		var mote := 0.035 if shell.aside else 0.12 # close by, through the sights, big ones are just squares
		arena.fx.trail(before.lerp(drawn, randf()), PLASMA, mote)
		arena.fx.trail(before.lerp(drawn, randf()), PLASMA, mote)
		shell.position += dir * step
		shell.look.global_position = drawn
		shell.light.global_position = drawn
		if is_instance_valid(shell.sound): # drops in pitch as it flies away
			var distance := shell.position.distance_to(_ear())
			var away := clampf((distance - 3.0) / 37.0, 0.0, 1.0)
			shell.sound.global_position = shell.position
			shell.sound.pitch_scale = lerpf(1.0, 0.7, 1.0 - (1.0 - away) * (1.0 - away))
			shell.sound.volume_linear = 1.8 * drive.weapon_volume * _loudness(distance, 15.0, 80.0)

func _remove(shell: Shell) -> void:
	shell.look.queue_free()
	shell.light.queue_free()
	if is_instance_valid(shell.sound):
		shell.sound.queue_free()

func _explode(where: Vector3) -> void:
	arena.fx.explosion(where, drive.plasma_radius, PLASMA)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_impact > 0.12: # a volley lands almost together: one sound rather than a pile-up
		_last_impact = now
		_play("plasma_impact", 6, where, 1.0, 12.0, 120.0, 0.03)
	_report(arena.blast(where, _robot))

func _report(destroyed: int) -> void:
	if destroyed >= 0:
		hit.emit(destroyed > 0)

# --- Sounds ---

func _ear() -> Vector3:
	return get_viewport().get_camera_3d().global_position

# Full volume this close, then fading evenly to nothing over a distance, as RC26's do.
static func _loudness(distance: float, full_within: float, fade_over: float) -> float:
	return clampf(1.0 - (distance - full_within) / fade_over, 0.0, 1.0)

## Plays one of a sound's versions at random, never the same one twice running. With a limit, a new one cuts the oldest off.
func _play(sound: String, versions: int, where: Vector3, volume: float, full_within: float, fade_over: float, pitch_spread := 0.0, limit := 0, on: Node3D = self) -> AudioStreamPlayer3D:
	var file := sound
	if versions:
		var pick := randi_range(1, versions)
		if pick == _last.get(sound, 0):
			pick = pick % versions + 1
		_last[sound] = pick
		file += "_%d" % pick
	var player := AudioStreamPlayer3D.new()
	player.stream = load("res://audio/%s.wav" % file)
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.attenuation_filter_cutoff_hz = 20500 # off: Godot otherwise muffles anything that isn't at full volume
	player.volume_linear = volume * drive.weapon_volume * _loudness(where.distance_to(_ear()), full_within, fade_over)
	player.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	on.add_child(player)
	player.global_position = where
	player.finished.connect(player.queue_free)
	player.play()
	if limit:
		var playing: Array = _playing.get_or_add(sound, []).filter(func(p: Variant) -> bool: return is_instance_valid(p))
		playing.append(player)
		while playing.size() > limit:
			playing.pop_front().queue_free()
		_playing[sound] = playing
	return player

func _play_on_robot(sound: String, versions := 0) -> AudioStreamPlayer3D:
	return _play(sound, versions, _robot.middle(), 1.0, 4.0, 40.0, 0.03 if versions else 0.0, 0, _robot.body)
