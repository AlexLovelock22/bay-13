class_name RCShield
extends Node3D
## The dome over a base. While it's up the other team's shots stop at it, but anyone can drive in and out. Its own team shoots through it as if
## it weren't there, and is healed inside it. The arena says when it's up (build/arena.gd).

const ROUND := 66.8 # metres from its middle, on the ground: round the starting places and the fuel, and up over the cliff behind
const HITS := 8 # as in build/shield.gdshader
const LIFE := 0.6 # seconds a hit shows
const FADE := 1.2 # and it takes to go up or down
const HEAL := 0.05 # how much of a whole robot a second, whatever its size
const TICK := 0.2 # seconds between doses, as RCNano's

var team := 0
var up := true
var _fx: RCStage
var _look: ShaderMaterial
var _dome: MeshInstance3D
var _shown := 1.0
var _hits: Array[Dictionary] = []
var _wait := TICK

func _init(stage: RCStage, whose: int) -> void:
	_fx = stage
	team = whose
	if not stage.draws:
		return
	_look = ShaderMaterial.new()
	_look.shader = preload("res://build/shield.gdshader")
	var fine := SphereMesh.new()
	fine.radius = ROUND
	fine.height = ROUND * 2.0
	fine.radial_segments = 96
	fine.rings = 48
	_dome = MeshInstance3D.new()
	_dome.mesh = fine
	_dome.material_override = _look
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dome)

func set_up(on: bool) -> void:
	if on == up:
		return
	up = on
	_fx.sound("nano_start" if up else "field_slam", 0, global_position + Vector3.UP * 10.0, 1.5, 100.0, 300.0, 0.0, 0, null, 0.5)

func has(where: Vector3) -> bool:
	return where.distance_squared_to(global_position) < ROUND * ROUND

## Every physics step, where what shots do is decided: mends its own team's robots that are in it, while it's up.
func heal(entries: Array[RCArena.Entry], delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait += TICK
	if not up:
		return
	for entry in entries:
		var robot := entry.robot
		if robot and robot.alive and robot.team == team and has(robot.middle()) and robot.soundness() < 1.0:
			RCNano.show_mended(robot, robot.heal(robot.sound_health() * HEAL * TICK))

## Whether it's between a place and whoever's shooting at it from another.
func covers(where: Vector3, from: Vector3, by: RCRobot) -> bool:
	return up and by and by.team != team and has(where) and not has(from)

## Where a shot from outside meets it, as RCArena.trace() has it, or {}. Its own team's, and ones from inside, go on through.
func raycast(from: Vector3, dir: Vector3, reach: float, by: RCRobot) -> Dictionary:
	if not up or not by or by.team == team or has(from):
		return {}
	var off := from - global_position
	var near := -off.dot(dir)
	var inside := ROUND * ROUND - (off + dir * near).length_squared()
	if near < 0.0 or inside < 0.0:
		return {}
	var distance := near - sqrt(inside)
	if distance > reach:
		return {}
	var where := from + dir * distance
	return { position = where, normal = (where - global_position).normalized(), distance = distance, field = true, shield = self }

## Something hit it there. Size is how far that spreads, in metres.
func hit(where: Vector3, size: float) -> void:
	if _hits.size() >= HITS:
		_hits.pop_front()
	_hits.append({ at = where, size = size, age = 0.0 })

func colour() -> Color:
	return RCCells.THEIRS if _fx.is_theirs(team) else RCCells.OURS

## Every frame.
func draw(delta: float) -> void:
	if not _look:
		return
	_shown = move_toward(_shown, 1.0 if up else 0.0, delta / FADE)
	_dome.visible = _shown > 0.0
	if not _dome.visible:
		return
	var hits := PackedVector4Array()
	var sizes := PackedFloat32Array()
	for one in _hits:
		one.age += delta / LIFE
		hits.append(Vector4(one.at.x, one.at.y, one.at.z, one.age))
		sizes.append(one.size)
	_hits = _hits.filter(func(one: Dictionary) -> bool: return one.age < 1.0)
	hits.resize(HITS)
	sizes.resize(HITS)
	_look.set_shader_parameter("hit_count", mini(_hits.size(), HITS))
	_look.set_shader_parameter("hits", hits)
	_look.set_shader_parameter("sizes", sizes)
	_look.set_shader_parameter("tint", colour())
	_look.set_shader_parameter("strength", 1.0 if _fx.is_theirs(team) else 0.55)
	_look.set_shader_parameter("shown", _shown)
