class_name RCNano
extends Node3D
## The nano healers' beams: up to six at once. Left click puts them all on one ally; right click shares them out between
## every hurt ally in range, more of them going to whoever needs it most. With no one to heal they just shine thinly where
## you look, except that left click hurts an enemy they land on. The numbers are in build/tuning.gd.

const MAX_BEAMS := 6 # more guns are spares, for when some can't reach
const TICK := 0.2 # seconds between doses: a part that grows back means working the whole robot out again
const THINK := 0.2 # seconds between choosing who gets which beam
const AIM_HELP := deg_to_rad(7.0) # how close to an ally the crosshair has to be
const JOIN := deg_to_rad(6.0) # how near its line a gun has to be turned for its beam to take hold
const STAY := 1.4 # how much worse off another ally has to be before a beam leaves the one it's on
const ROOM := 0.06 # metres a beam has to miss the robot's other guns by to take hold; after that it only has to miss them
const BODY: Array[AABB] = [AABB(Vector3(-0.21, -0.01, -0.46), Vector3(0.42, 0.40, 1.56)), AABB(Vector3(-0.20, 0.39, -0.38), Vector3(0.40, 0.34, 0.50))] # what stops another gun's beam, from the hinge: the gun, and the tank on it
const STACK := Vector3(0.174, 0.469, -0.397) # the end of an exhaust, on tier 5's
const WAVE := 0.80 # seconds between waves of light over the blocks being healed
const WAVE_REACH := 1.7 # metres
const RED := Color(1.0, 0.10, 0.07)
const IDLE := 0.45 # how strong and thick a beam with nothing to do is
const BLUE := Color(0.10, 0.50, 1.0)

## What all the beams on one ally are aimed at: the part being mended.
class Aim:
	var spot := Vector3.ZERO # on the ally
	var wait := 0.0 # until it may move on
	var burst := 0.0 # until the next puff
	var wave := 0.0 # until light next runs out over the blocks round it
	var cloud := Vector3.INF # where the cloud is, on the ally: outside, where the beams land
	var landed := Vector3.INF # where it's going

class Beam:
	var gun: RCRobot.Weapon
	var patient: RCRobot
	var to := Vector3.ZERO # in the world: eases after its ally's Aim
	var on := false
	var power := 0.0
	var loose := false # no patient: it shines where you look
	var foe: RCRobot # the enemy it's hurting
	var foe_part: RCGrid.Block
	var tower: RCCells # or the tower or reactor, and which of its cells
	var cell := -1
	var normal := Vector3.UP # of what it lands on
	var tail := false # it ends in mid-air
	var thick := 0.0
	var harm := 0.0
	var look: MeshInstance3D

static var _beam_mesh: ArrayMesh

var tune: RCTuning
var fx: RCStage
var _guns: RCWeapons
var arena: RCArena
var _robot: RCRobot
var _beams: Array[Beam] = []
var _focus: RCRobot # who left click is on
var _think := 0.0
var _tick := 0.0
var _aims := {} # robot -> Aim
var _doses := {} # robot -> health on its way to it
var _harm := {} # enemy -> { part -> damage on its way to it }
var _tower_harm := {} # tower -> { cell -> the same }
var attacking := false
var _fighting := 0.0 # seconds left of not grabbing an ally because the crosshair slipped off an enemy
var _sting := 0.0 # until the next sparks off an enemy
var _mode := Vector2i.ZERO # which buttons were down
var _hum := AudioStreamPlayer.new()
var _loud := 0.0

func _init(guns: RCWeapons) -> void:
	_guns = guns
	_robot = guns._robot
	arena = guns.arena
	tune = guns.tune
	fx = guns.fx
	if not guns.has_nano():
		return
	if fx.draws:
		_hum.stream = load("res://audio/nano_beam.wav")
		_hum.volume_linear = 0.0
		_hum.bus = RCSound.WEAPONS
		add_child(_hum)
	for i in MAX_BEAMS:
		var beam := Beam.new()
		_beams.append(beam)
		if fx.draws:
			beam.look = _make_look(i)

static func _ribbon() -> ArrayMesh:
	const STEPS := 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in STEPS:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			st.set_uv(Vector2(corner.x, float(step + corner.y) / STEPS))
			st.add_vertex(Vector3(corner.x, 0, step + corner.y))
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/nano_beam.gdshader")
	look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	st.set_material(look)
	return st.commit()

func _make_look(i: int) -> MeshInstance3D:
	if not _beam_mesh:
		_beam_mesh = _ribbon()
	var look := MeshInstance3D.new()
	look.mesh = _beam_mesh
	look.top_level = true
	look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	look.layers = RCBuilder.ROBOT_LAYER
	look.hide()
	add_child(look)
	look.set_instance_shader_parameter("own", i / float(MAX_BEAMS))
	return look

func end() -> void:
	for beam in _beams:
		if beam.look:
			beam.look.queue_free()
	_beams.clear()
	_doses.clear()
	_harm.clear()
	attacking = false
	_aims.clear()
	_focus = null
	_loud = 0.0
	_hum.stop()
	if _robot.models:
		_robot.models.nano_glow.emission_energy_multiplier = _rest_glow()

## Allies near enough to heal, however healthy.
func in_range() -> Array[RCRobot]:
	var near: Array[RCRobot] = []
	for ally in arena.allies_of(_robot):
		if ally.middle().distance_to(_robot.middle()) <= tune.nano_range:
			near.append(ally)
	return near

## How many beams are on an ally.
func beams_on(ally: RCRobot) -> int:
	return _beams.filter(func(b: Beam) -> bool: return b.on and b.patient == ally).size()

## Every frame, with what's under the crosshair. Aims every gun too: at its patient, or else where you're looking.
func update(delta: float, seen: Dictionary, view: Transform3D, aim_point: Vector3, focusing: bool, sharing: bool) -> void:
	_think -= delta
	for beam in _beams: # shot off, or gone
		if beam.gun and not beam.gun in _robot.weapons:
			beam.gun = null
		if not is_instance_valid(beam.patient) or not beam.patient.alive:
			beam.patient = null
	if not is_instance_valid(_focus) or not _focus.alive:
		_focus = null
	var mode := Vector2i(int(focusing), int(sharing))
	if mode != _mode:
		_mode = mode
		_think = 0.0
	var ahead: RCRobot = seen.get("robot")
	_fighting -= delta
	if focusing:
		var before := _focus
		if ahead and not _robot.same_side(ahead) and ahead.middle().distance_to(_robot.middle()) <= tune.nano_range + ahead.extent:
			_fighting = 0.5
		if _fighting > 0.0 and not (ahead and _robot.same_side(ahead)):
			_focus = null
		else:
			_focus = _looked_at(view, ahead)
		if _focus != before:
			_think = 0.0
	else:
		_focus = null
		_fighting = 0.0
	if not focusing and not sharing:
		for beam in _beams:
			beam.patient = null
		_think = 0.0
	elif _think <= 0.0:
		_think = THINK
		var patients: Array[RCRobot] = []
		if not focusing:
			patients = in_range().filter(func(a: RCRobot) -> bool: return a.soundness() < 1.0)
		elif _focus:
			patients.append(_focus)
		_hand_out(patients)

	_pick_spots(delta)
	var loose := (focusing or sharing) and not _beams.any(func(b: Beam) -> bool: return b.patient != null)
	for beam in _beams:
		beam.loose = loose
		beam.foe = null
		beam.tower = null
	if loose:
		_share_guns()
	var busy := {}
	var on := 0.0 # how many are hard at work; idle ones count for less
	attacking = false
	for beam in _beams:
		if beam.patient and beam.gun:
			busy[beam.gun] = beam
	for weapon in _robot.weapons:
		var beam: Beam = busy.get(weapon)
		if beam:
			_steer(beam, delta)
		_robot.aim(weapon, beam.to if beam else aim_point, delta)
	for beam in _beams:
		var was := beam.on
		if loose:
			beam.on = beam.gun != null and _shine(beam, focusing)
			if beam.on:
				on += 1.0 if beam.foe or beam.tower else 0.12
			if beam.tower:
				attacking = true
				var cells: Dictionary = _tower_harm.get_or_add(beam.tower, {})
				cells[beam.cell] = cells.get(beam.cell, 0.0) + tune.nano_damage * RCTiers.strength(beam.gun.block.kind) * delta
			if beam.foe:
				attacking = true
				var hurt: Dictionary = _harm.get_or_add(beam.foe, {})
				hurt[beam.foe_part] = hurt.get(beam.foe_part, 0.0) + tune.nano_damage * RCTiers.strength(beam.gun.block.kind) / RCElectroplate.toughness(beam.foe_part, beam.gun.block.tier) * delta
		else:
			beam.tail = beam.tail and not beam.patient
			beam.on = beam.patient != null and beam.gun != null and _lined_up(beam)
		if beam.on and beam.patient:
			on += 1.0
			if beam.patient.soundness() < 1.0:
				_doses[beam.patient] = _doses.get(beam.patient, 0.0) + tune.nano_heal * RCTiers.strength(beam.gun.block.kind) * delta
			if not was:
				fx.sound("nano_start", 0, _robot.middle(), 0.35, 4.0, 40.0, 0.06, 3)
		_show(beam, delta)
	_burst(delta)
	_burn(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_give()
		_hurt()
	_sing(on, delta)
	_robot.turbine = fposmod(_robot.turbine + (1.5 + 24.0 * _loud) * delta, TAU)
	if _robot.models:
		_robot.models.nano_glow.emission_energy_multiplier = _rest_glow() * (1.0 + 0.8 * _loud)

static func _rest_glow() -> float:
	return RCModels.WEAPONS[RCGrid.Part.NANO].glow_strength * RCModels.LIGHTS

## The ally left click is for: the one under the crosshair, or else the nearest to it. It stays with the one it has until
## you look straight at another.
func _looked_at(view: Transform3D, struck: RCRobot) -> RCRobot:
	var near := in_range()
	var looking := -view.basis.z
	if struck and struck in near:
		return struck
	if _focus and _focus in near:
		return _focus
	var best: RCRobot = null
	var least := AIM_HELP
	for ally in near:
		var to := ally.middle() - view.origin
		var off := looking.angle_to(to) - atan(ally.extent * 0.6 / to.length())
		if off < least:
			least = off
			best = ally
	return best

## Shares the beams between some allies: each gun in turn goes to whoever needs it most for how many they have already.
func _hand_out(patients: Array[RCRobot]) -> void:
	var before := {}
	for beam in _beams:
		if beam.gun and beam.patient:
			before[beam.gun] = beam.patient
	var given := {}
	var chosen := {} # gun -> patient
	for weapon in _robot.weapons:
		if chosen.size() >= MAX_BEAMS:
			break
		var best: RCRobot = null
		var most := 0.0
		for patient in patients:
			var need: float = (1.1 - patient.soundness()) / (given.get(patient, 0) + 1) * (STAY if before.get(weapon) == patient else 1.0)
			if need > most and _reaches(weapon, patient, before.get(weapon) == patient):
				most = need
				best = patient
		if best:
			chosen[weapon] = best
			given[best] = given.get(best, 0) + 1
	# Guns that carry on keep the beam they have, so it doesn't jump.
	for beam in _beams:
		if beam.gun and chosen.has(beam.gun):
			if beam.patient != chosen[beam.gun]:
				beam.patient = chosen[beam.gun]
			chosen.erase(beam.gun)
		else:
			beam.patient = null
	for beam in _beams:
		if chosen.is_empty():
			break
		if not beam.patient:
			beam.gun = chosen.keys()[0]
			beam.patient = chosen[beam.gun]
			beam.to = beam.patient.middle()
			beam.power = 0.0
			beam.on = false
			chosen.erase(beam.gun)

## Whether a gun can turn to an ally, is near enough, and has nothing in the way: not the robot's blocks, nor its other guns.
func _reaches(weapon: RCRobot.Weapon, patient: RCRobot, already: bool) -> bool:
	var from := (_robot.at * _robot.gun(weapon)).origin
	var to := patient.middle()
	if from.distance_to(to) > tune.nano_range + patient.extent or not _robot.can_aim(weapon, to):
		return false
	var dir := from.direction_to(to)
	var up := (_robot.at.basis * weapon.root.basis).y
	var mouth: Vector3 = from + dir * weapon.info.muzzle.z + (up - dir * up.dot(dir)).normalized() * weapon.info.muzzle.y
	if _gun_in_way(weapon, mouth, to, 0.0 if already else ROOM):
		return false
	return not _robot.raycast(mouth, mouth.direction_to(to), _robot.extent * 2.0, true) and arena.clear(from, to)

## Whether a beam would go through another of the robot's guns, the way they're all pointing now.
func _gun_in_way(weapon: RCRobot.Weapon, from: Vector3, to: Vector3, room: float) -> bool:
	for other in _robot.weapons:
		if other != weapon:
			var into := (_robot.at * _robot.gun(other)).affine_inverse()
			for box in BODY:
				if box.grow(room).intersects_segment(into * from, into * to):
					return true
	return false

## Gives each beam a gun of its own that can reach where you're looking, keeping the ones they have.
func _share_guns() -> void:
	var free := _robot.weapons.filter(func(w: RCRobot.Weapon) -> bool: return w.in_arc)
	for beam in _beams:
		if beam.gun in free:
			free.erase(beam.gun)
		else:
			beam.gun = null
	for beam in _beams:
		if not beam.gun and free:
			beam.gun = free.pop_front()
			beam.power = 0.0
			beam.on = false

## Runs a beam with no patient out to whatever is in front of it. Returns whether it can shine at all.
func _shine(beam: Beam, hurting: bool) -> bool:
	var muzzle: Dictionary = _guns._muzzle(beam.gun)
	if muzzle.blocked:
		return false
	var from: Vector3 = muzzle.from
	var dir: Vector3 = muzzle.dir
	var struck := arena.trace(from, dir, tune.nano_range, _robot)
	beam.to = struck.position if struck else from + dir * tune.nano_range
	beam.tail = struck.is_empty()
	if _gun_in_way(beam.gun, from, beam.to, 0.0 if beam.on else ROOM * 0.5):
		return false
	var other: RCRobot = struck.get("robot")
	if hurting and other and other.alive and not _robot.same_side(other):
		beam.foe = other
		beam.foe_part = struck.block
		beam.normal = struck.normal
	var tower: RCCells = struck.get("tower")
	if hurting and tower and tower.team != _robot.team:
		beam.tower = tower
		beam.cell = struck.cell
		beam.normal = struck.normal
	return true

## Moves a beam's end to the part its ally is having mended. Every beam on that ally goes to the same one.
func _steer(beam: Beam, delta: float) -> void:
	beam.to = beam.to.lerp(beam.patient.at * _aims[beam.patient].spot, 1.0 - exp(-9.0 * delta))

## Picks the part being mended on each ally, and keeps to it long enough to see.
func _pick_spots(delta: float) -> void:
	var patients := {}
	for beam in _beams:
		if beam.patient and beam.gun:
			patients[beam.patient] = true
	for old: Variant in _aims.keys():
		if not patients.has(old):
			_aims.erase(old)
	for patient: RCRobot in patients:
		if not _aims.has(patient):
			_aims[patient] = Aim.new()
		var aim: Aim = _aims[patient]
		aim.wait -= delta
		if aim.wait <= 0.0:
			aim.wait = 0.6 if patient.soundness() < 1.0 else 1.5
			aim.spot = patient.sore_spot()

## Flashes and puffs where the beams land: on the outside of the ally, even if what they're mending is deep inside.
func _burst(delta: float) -> void:
	if not fx.draws:
		return
	for patient: RCRobot in _aims:
		var aim: Aim = _aims[patient]
		var landing := _beams.filter(func(b: Beam) -> bool: return b.on and b.patient == patient)
		if landing.is_empty() or patient.soundness() >= 1.0:
			continue
		var power := landing.size() / float(MAX_BEAMS)
		if aim.landed.is_finite():
			aim.cloud = aim.cloud.lerp(aim.landed, 1.0 - exp(-8.0 * delta)) if aim.cloud.is_finite() else aim.landed
			fx.cloud(patient, patient.at * aim.cloud, 0.45 + 0.55 * power)
			aim.wave -= delta
			if aim.wave <= 0.0:
				aim.wave = WAVE
				for part in patient.parts_near(aim.cloud, WAVE_REACH):
					var far := part.distance_to(aim.cloud) / WAVE_REACH
					fx.shell(patient, part, (1.0 - 0.75 * far) * (0.6 + 0.4 * power), false, far * 0.50)
		aim.burst -= delta
		if aim.burst > 0.0:
			continue
		aim.burst = randf_range(0.08, 0.20) / (0.7 + 0.6 * power)
		var beam: Beam = landing.pick_random()
		var from: Vector3 = _robot.at * _robot.gun(beam.gun) * beam.gun.info.muzzle
		var dir := from.direction_to(beam.to)
		var hit := patient.raycast(from, dir, from.distance_to(beam.to) + 0.3)
		var where: Vector3 = hit.position if hit else beam.to
		aim.landed = patient.at.affine_inverse() * where
		fx.mend(where, -dir, power, fx.hostile(_robot))
		fx.sparks(where, -dir, RED if fx.hostile(_robot) else BLUE, 4, 6.5, 75.0)

## Sparks and molten bits off an enemy where the beams burn it.
func _burn(delta: float) -> void:
	_sting -= delta
	if not attacking or _sting > 0.0:
		return
	var landing := _beams.filter(func(b: Beam) -> bool: return b.foe != null or b.tower != null)
	_sting = randf_range(0.05, 0.11) / (0.6 + 0.6 * landing.size() / float(MAX_BEAMS))
	var beam: Beam = landing.pick_random()
	var color := RED if fx.hostile(_robot) else BLUE
	fx.sparks(beam.to, beam.normal, Color(1.0, 0.45, 0.15), 5, 7.0, 70.0)
	fx.sparks(beam.to, beam.normal, color, 3, 5.0, 80.0)
	fx.dust(beam.to, beam.normal * 0.8, 0.09)
	if randf() < 0.5:
		fx.flash(beam.to + beam.normal * 0.3, color, 1.8, 3.5, 0.12)

func _hurt() -> void:
	for foe: Variant in _harm:
		if not is_instance_valid(foe) or not foe.alive:
			continue
		var hurt := {}
		for part: RCGrid.Block in _harm[foe]:
			if foe.health.has(part): # not gone already
				hurt[part] = _harm[foe][part]
		_guns.report(foe.damage(hurt, _robot))
	_harm.clear()
	for tower: Variant in _tower_harm:
		if is_instance_valid(tower):
			_guns.report(tower.strike(_tower_harm[tower], _robot))
	_tower_harm.clear()

func _lined_up(beam: Beam) -> bool:
	var gun := _robot.at * _robot.gun(beam.gun)
	if gun.basis.z.angle_to(beam.to - gun.origin) >= (JOIN * 2.0 if beam.on else JOIN):
		return false
	return not _gun_in_way(beam.gun, gun * beam.gun.info.muzzle, beam.to, 0.0 if beam.on else ROOM * 0.5)

func _show(beam: Beam, delta: float) -> void:
	var wanted := 0.0
	if beam.on:
		wanted = 1.0 if beam.foe or beam.tower or beam.patient and beam.patient.soundness() < 1.0 else IDLE # nothing to do
		beam.thick = lerpf(beam.thick, 1.0 if wanted == 1.0 else 0.40, 1.0 - exp(-14.0 * delta))
		beam.harm = move_toward(beam.harm, float(fx.hostile(_robot)), delta * 8.0)
	beam.power = move_toward(beam.power, wanted, delta * (6.0 if beam.on else 14.0))
	if not beam.look:
		return
	beam.look.visible = beam.power > 0.0 and beam.gun != null
	if not beam.look.visible:
		return
	var gun := _robot.at * _robot.gun(beam.gun)
	var from: Vector3 = gun * beam.gun.info.muzzle
	beam.look.set_instance_shader_parameter("start", from)
	beam.look.set_instance_shader_parameter("finish", beam.to)
	beam.look.set_instance_shader_parameter("thick", beam.thick)
	beam.look.set_instance_shader_parameter("harm", beam.harm)
	beam.look.set_instance_shader_parameter("tail", float(beam.tail))
	beam.look.set_instance_shader_parameter("power", beam.power * randf_range(0.82, 1.0))
	beam.look.custom_aabb = AABB(from, Vector3.ZERO).expand(beam.to).grow(0.5)
	if wanted == 1.0 and randf() < delta * 22.0: # the exhausts puff
		var stack: Vector3 = STACK * beam.gun.info.size * Vector3(1.0 if randf() < 0.5 else -1.0, 1, 1)
		fx.vapour(gun * stack, gun.basis * Vector3(signf(stack.x) * 0.30, 0.86, -0.40) * 0.9, fx.hostile(_robot))

func _give() -> void:
	for patient: Variant in _doses:
		if not is_instance_valid(patient) or not patient.alive:
			continue
		var before: float = patient.wholeness()
		show_mended(patient, patient.heal(_doses[patient]))
		var gained := maxf(patient.wholeness() - before, 0.0)
		_guns.healed += gained * patient.full_health()
		_guns.mended += gained
	_doses.clear()

## Lights up the parts that were just made good (patient.mended), and those that grew back.
static func show_mended(patient: RCRobot, grown: Array[Vector3]) -> void:
	var stage := patient.fx
	var hostile := stage.hostile(patient)
	for part in patient.mended.slice(0, 8):
		stage.shell(patient, part, 0.8, true)
	if patient.mended and not grown:
		stage.sound("nano_mend", 3, patient.at * patient.mended[0], 0.40, 12.0, 60.0, 0.08, 2)
	if grown:
		stage.flash(grown[0], RED if hostile else BLUE, 3.5, 6.0, 0.35)
		for where in grown.slice(0, 8):
			stage.shell(patient, patient.at.affine_inverse() * where, 1.0, true)
		for where in grown.slice(0, 3):
			stage.mended(where, hostile)
		stage.sound("nano_grow", 3, grown[0], 0.75, 14.0, 70.0, 0.07, 4)

func _sing(on: float, delta: float) -> void:
	_loud = lerpf(_loud, sqrt(on / float(MAX_BEAMS)), 1.0 - exp(-10.0 * delta))
	if not fx.draws:
		return
	if on > 0.0 and not _hum.playing:
		_hum.play()
	elif on == 0.0 and _loud < 0.005 and _hum.playing:
		_hum.stop()
	_hum.volume_linear = 0.11 * _loud * fx.volume * fx.nearness(_robot)
	_hum.pitch_scale = 0.94 + 0.12 * _loud
