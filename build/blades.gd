class_name RCBlades
extends Node3D
## One robot's tesla blades. They're always live: whatever an enemy has inside the arcs, or up against the arms, is bitten for a
## fixed amount however fast either robot's going, and then that blade needs a moment before it can bite again. Up to six work at
## once; more are spares, whose arcs stay dim until one's needed. The numbers are in build/tuning.gd.

const MOST := 6
const PAST := 0.08 # metres outside the arc that still counts
const HUB := Vector3(0, 1.03, 0) # just in front of the coil. All these are from the middle of the base's back: Y is out from the block
const ELBOW := Vector3(1.24, 0.72, 0)
const TIP := Vector3(2.44, 2.40, 0) # tier 5's
const SPOKES := 15 # less than a block apart, even at the outermost arc
const LEVELS: Array[float] = [0.0, 0.18, -0.18] # it looks at one of these heights each frame
const REACH := 4.0 # metres: longer than any of its probes
const FLARE := 0.35 # seconds one lasts
const BLUE := Color(0.10, 0.55, 1.0)
const WARM := Color(1.0, 0.60, 0.20) # burning metal

static var _probes := {} # a blade's kind -> an Array[PackedVector3Array]: each from and to

var tune: RCTuning
var fx: RCStage
var arena: RCArena
var _guns: RCWeapons
var _robot: RCRobot
var _level := 0
var _hum: AudioStreamPlayer
var _light: OmniLight3D

func _init(guns: RCWeapons) -> void:
	_guns = guns
	_robot = guns._robot
	arena = guns.arena
	tune = guns.tune
	fx = guns.fx
	if not guns.has_blades() or not fx.draws:
		return
	_hum = AudioStreamPlayer.new()
	_hum.stream = load("res://audio/tesla_hum.wav")
	_hum.volume_linear = 0.0
	_hum.bus = RCSound.WEAPONS
	add_child(_hum)
	_light = OmniLight3D.new()
	_light.top_level = true
	_light.shadow_enabled = false
	_light.light_specular = 0.3
	_light.omni_range = 7.5
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 50.0
	_light.distance_fade_length = 20.0
	_light.hide()
	add_child(_light)

# From in front of the coil out to all along the outermost arc, and up the outside of both arms.
static func _find_probes(kind: int) -> Array[PackedVector3Array]:
	if _probes.has(kind):
		return _probes[kind]
	var blade := RCTiers.blade(kind)
	var tip: Vector3 = TIP - Vector3(sin(RCGrid.TESLA_SPLAY), cos(RCGrid.TESLA_SPLAY), 0) * blade.less
	var list: Array[PackedVector3Array] = []
	var outer: Vector3 = blade.arcs[-1]
	var radius := outer.x / sin(RCModels.ARC_HALF)
	var middle := outer.y - radius * cos(RCModels.ARC_HALF)
	for i in SPOKES:
		var angle := RCModels.ARC_HALF * (2.0 * i / (SPOKES - 1) - 1.0)
		list.append(PackedVector3Array([HUB, Vector3(sin(angle), cos(angle), 0) * (radius + outer.z + PAST) + Vector3(0, middle, 0)]))
	for side: float in [1.0, -1.0]:
		list.append(PackedVector3Array([ELBOW * Vector3(side, 1, 1), tip * Vector3(side, 1, 1)]))
	_probes[kind] = list
	return list

func end() -> void:
	if _hum and _hum.playing:
		_hum.stop()
	if _light:
		_light.hide()

## Where a blade is in the world.
func _place(weapon: RCRobot.Weapon) -> Transform3D:
	return _robot.at * weapon.root.translated_local(RCModels.FLOOR)

## Every frame.
func update(delta: float) -> void:
	if not _robot.blades:
		end()
		return
	_level = (_level + 1) % LEVELS.size()
	for i in _robot.blades.size():
		var weapon := _robot.blades[i]
		weapon.wait = maxf(weapon.wait - delta, 0.0)
		weapon.flare = maxf(weapon.flare - delta / FLARE, 0.0)
		if i < MOST and weapon.wait <= 0.0:
			var touched := _touch(_place(weapon), _find_probes(weapon.block.kind))
			if touched:
				_bite(weapon, touched)
	if fx.draws:
		_show(delta)

# What's furthest into a blade: { struck, from, dir }, or {}.
func _touch(place: Transform3D, probes: Array[PackedVector3Array]) -> Dictionary:
	var best := {}
	var deepest := 1.0
	var middle := place * Vector3(0, 1.6, 0)
	for entry in arena.entries:
		var foe := entry.robot
		if not foe or not foe.alive or foe == _robot or foe.same_side(_robot) or foe.box_middle().distance_to(middle) > foe.extent + 3.2:
			continue
		for probe in probes:
			var from := place * (probe[0] + Vector3(0, 0, LEVELS[_level]))
			var way := place.basis * (probe[1] - probe[0])
			var long := way.length()
			var struck := foe.raycast(from, way / long, long * deepest)
			if struck and arena.clear(from, struck.position - way / long * minf(0.1, struck.distance)):
				deepest = struck.distance / long
				best = { struck = struck, from = from, dir = way / long }
	for tower in arena.cells:
		if tower.team == _robot.team or not tower.is_by(middle, 3.2):
			continue
		for probe in probes:
			var from := place * (probe[0] + Vector3(0, 0, LEVELS[_level]))
			var way := place.basis * (probe[1] - probe[0])
			var long := way.length()
			var struck := tower.raycast(from, way / long, long * deepest)
			if struck:
				deepest = struck.distance / long
				best = { struck = struck, from = from, dir = way / long }
	return best

func _bite(weapon: RCRobot.Weapon, touched: Dictionary) -> void:
	weapon.wait = tune.tesla_gap
	weapon.flare = 1.0
	var struck: Dictionary = touched.struck
	var where: Vector3 = struck.position
	var tint := RCEffects.HOSTILE if fx.hostile(_robot) else BLUE
	var pale := tint.lerp(Color.WHITE, 0.55)
	fx.sparks(where, struck.normal, tint, 18, 13.0, 75.0)
	fx.sparks(where, struck.normal, pale, 12, 8.0, 90.0)
	fx.sparks(where, struck.normal, WARM, 16, 10.0, 70.0)
	fx.flash(where + struck.normal * 0.3, pale, 5.0, 7.0, 0.22)
	fx.vapour(where, struck.normal * 1.5, fx.hostile(_robot))
	fx.sound("tesla_hit", 4, where, 0.9, 8.0, 80.0, 0.06, 6)
	fx.shake(_robot, 0.7, 0.2)
	if struck.has("robot"):
		fx.shake(struck.robot, 1.0, 0.25)
		(struck.robot as RCRobot).show_surge(struck.block, tune.tesla_spread, fx.hostile(_robot))
	_guns.report(arena.land(weapon.block.kind, _robot, touched.from, touched.dir, struck))

func _show(delta: float) -> void:
	var shown := {} # each kind of arcs -> how many so far
	var hottest := 0.0
	var middle := Vector3.ZERO
	var live := mini(_robot.blades.size(), MOST)
	for i in _robot.blades.size():
		var weapon := _robot.blades[i]
		var bright := weapon.flare * weapon.flare
		var arcs: String = RCTiers.pieces(weapon.block.kind)[1]
		var at: int = shown.get(arcs, 0)
		shown[arcs] = at + 1
		RenderingServer.multimesh_instance_set_custom_data(_robot.models.multi(arcs).get_rid(), at, Color(0.0 if i < live else 1.0, fposmod(i * 0.618, 1.0), bright, 0))
		if i < live:
			hottest = maxf(hottest, bright)
			middle += _place(weapon) * Vector3(0, 2.0, 0) / live
	_robot.models.tesla_glow.emission_energy_multiplier = RCModels.TESLA_GLOW * RCModels.LIGHTS * (1.0 + 1.5 * hottest)
	_light.visible = not _robot.unseen
	_light.global_position = middle
	_light.light_color = Color(1.0, 0.25, 0.15) if fx.hostile(_robot) else Color(0.30, 0.75, 1.0)
	_light.light_energy = (1.3 + 3.5 * hottest) * randf_range(0.88, 1.0)
	if randf() < delta * 3.0 * live and not _robot.unseen: # now and then one spits
		var blade := _robot.blades[randi() % live]
		var probe := _find_probes(blade.block.kind)[randi() % SPOKES]
		var place := _place(blade)
		fx.sparks(place * probe[1], place.basis * (probe[1] - probe[0]).normalized(), RCEffects.HOSTILE if fx.hostile(_robot) else BLUE, 2, 4.0, 80.0)
	if not _hum.playing:
		_hum.play()
	_hum.volume_linear = fx.nearness(_robot) * (0.16 + 0.03 * live + 0.25 * hottest)
	_hum.pitch_scale = 1.0 + 0.25 * hottest
