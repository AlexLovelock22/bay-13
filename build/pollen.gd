class_name RCPollen
extends MultiMeshInstance3D
## What drifts in the air over the breaker's yard: pollen off the grass, and dust over the bare ground. The graphics card moves it
## all (build/pollen.gdshader), and keeps it in front of whoever's looking. It's only looks, and each computer has its own.

const MANY := 3400
const PUSHES := 4 # explosions at once that throw it about: as in build/pollen.gdshader
const SETTLES := 5.0 # seconds until it's all back

var look := ShaderMaterial.new()
var _pushes := PackedVector4Array() # where, and how far it reaches
var _ages := PackedFloat32Array()
var _next := 0
var _moving := false

func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	look.shader = preload("res://build/pollen.gdshader")
	look.render_priority = -10
	material_override = look
	var dice := RandomNumberGenerator.new()
	dice.seed = 26
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.custom_aabb = RCEffects.EVERYWHERE
	multimesh.instance_count = MANY
	for i in MANY: # not where it is: a place in a box 1 across, which the shader sizes and moves
		multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(dice.randf(), dice.randf(), dice.randf())))
		multimesh.set_instance_custom_data(i, Color(dice.randf(), dice.randf(), dice.randf(), dice.randf()))
	_pushes.resize(PUSHES)
	_ages.resize(PUSHES)
	clear()

## The ground it's over: a look that has its heights and what it's made of (maps/grass.gdshader's), and the map's sunlight.
func use(ground: ShaderMaterial, arena: RCArena) -> void:
	for same: String in ["heights", "cover", "noise", "middle", "size", "bigger", "cloud_dark"]:
		look.set_shader_parameter(same, ground.get_shader_parameter(same))
	RCSun.light(look, arena)

## An explosion there throws it outwards, and it settles back.
func push(where: Vector3, reach: float) -> void:
	_pushes[_next] = Vector4(where.x, where.y, where.z, reach)
	_ages[_next] = 0.0
	_next = (_next + 1) % PUSHES
	_moving = true
	look.set_shader_parameter("pushes", _pushes)

func clear() -> void:
	_ages.fill(SETTLES)
	_moving = false
	look.set_shader_parameter("ages", _ages)

func _process(delta: float) -> void:
	if not _moving:
		return
	_moving = false
	for i in PUSHES:
		_ages[i] = minf(_ages[i] + delta, SETTLES)
		_moving = _moving or _ages[i] < SETTLES
	look.set_shader_parameter("ages", _ages)
