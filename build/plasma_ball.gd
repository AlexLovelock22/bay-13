class_name RCPlasmaBall
extends Node3D
## How a plasma shell looks and sounds on its way, with the trail it leaves. build/weapons.gd decides where it goes.

const ACROSS := 2.5 # metres, flames, arcs and all. Its middle's about 0.5. Only its look: it hits what its middle hits
const LASTS := 0.42 # seconds that any bit of the trail does
const APART := 1.8 # metres between the places it goes through, so it's the same at any frame rate
const PLACES := 32 # as in build/plasma_trail.gdshader
const FLECKS := 2.4 # metres it goes for each fleck it sheds

static var _looks := {} # colour -> the ball in it
static var _ribbon: ArrayMesh

var fx: RCEffects
var sound: AudioStreamPlayer3D
var _color: Color
var _ball := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _trail := MeshInstance3D.new()
var _trail_look := ShaderMaterial.new()
var _been: Array[Vector4] = [] # places it's been, newest first, and how far it had come by then
var _when := PackedFloat32Array() # and how long ago, in seconds
var _run := 0.0
var _shed := 0.0
var _done := false

func _init(effects: RCEffects, color: Color) -> void:
	fx = effects
	_color = color
	if not _looks.has(color):
		var look := ShaderMaterial.new()
		look.shader = preload("res://build/plasma_ball.gdshader")
		look.set_shader_parameter("color", Vector3(color.r, color.g, color.b) * RCEffects.GLOW)
		look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * ACROSS
		quad.material = look
		quad.custom_aabb = AABB(Vector3.ONE * -ACROSS * 1.2, Vector3.ONE * ACROSS * 2.4) # it turns to face you
		_looks[color] = quad
	_ball.mesh = _looks[color]
	_ball.set_instance_shader_parameter("own", randf())
	_light.shadow_enabled = false
	_light.light_specular = 0.3
	_light.light_color = color.lerp(Color.WHITE, 0.15).linear_to_srgb()
	_light.omni_range = 11.0
	if not _ribbon:
		_ribbon = _make_ribbon()
	_trail_look.shader = preload("res://build/plasma_trail.gdshader")
	_trail_look.set_shader_parameter("color", Vector3(color.r, color.g, color.b) * RCEffects.GLOW)
	_trail_look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	_trail_look.set_shader_parameter("own", randf())
	_trail.mesh = _ribbon
	_trail.material_override = _trail_look
	_trail.top_level = true # it's placed in the world
	_trail.custom_aabb = RCEffects.EVERYWHERE
	for part: MeshInstance3D in [_ball, _trail]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.layers = RCBuilder.ROBOT_LAYER
		add_child(part)
	add_child(_light)

static func _make_ribbon() -> ArrayMesh:
	var corners := PackedVector3Array()
	var order := PackedInt32Array()
	for i in PLACES:
		corners.append(Vector3(i, -1, 0))
		corners.append(Vector3(i, 1, 0))
		if i:
			var n := i * 2
			order.append_array([n - 2, n - 1, n, n, n - 1, n + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made

func fly(to: Vector3) -> void:
	if not _been:
		_note(global_position, 0.0)
	var from := Vector3(_been[0].x, _been[0].y, _been[0].z)
	var gone := from.distance_to(to)
	var steps := int(gone / APART)
	for i in steps:
		_run += APART
		_note(from.lerp(to, (i + 1) * APART / gone), 0.0)
	_shed += global_position.distance_to(to)
	while _shed > FLECKS:
		_shed -= FLECKS
		fx.fleck(global_position.lerp(to, randf()), (to - global_position).normalized(), _color)
	global_position = to
	if is_instance_valid(sound): # drops in pitch as it flies away
		var distance := to.distance_to(fx.ear())
		var away := clampf((distance - 3.0) / 37.0, 0.0, 1.0)
		sound.pitch_scale = lerpf(1.0, 0.7, 1.0 - (1.0 - away) * (1.0 - away))
		sound.volume_linear = 1.8 * fx.volume * RCEffects.loudness(distance, 15.0, 80.0)

func _note(at: Vector3, ago: float) -> void:
	_been.push_front(Vector4(at.x, at.y, at.z, _run))
	_when.insert(0, ago)
	if _been.size() > PLACES - 1: # one's kept for the ball itself
		_been.pop_back()
		_when.remove_at(_when.size() - 1)

## It's hit something. Its trail stays a moment to fade.
func finish() -> void:
	_done = true
	_ball.hide()
	_light.hide()
	if is_instance_valid(sound):
		sound.queue_free()

func _process(delta: float) -> void:
	for i in _when.size():
		_when[i] += delta
	while _when and _when[-1] > LASTS:
		_when.remove_at(_when.size() - 1)
		_been.pop_back()
	if _done and _been.size() < 2:
		queue_free()
		return
	_light.light_energy = 3.4 * randf_range(0.75, 1.15) # it flickers
	var places := PackedVector4Array()
	var ages := PackedFloat32Array()
	if _been:
		var head := Vector3(_been[0].x, _been[0].y, _been[0].z).distance_to(global_position)
		places.append(Vector4(global_position.x, global_position.y, global_position.z, _been[0].w + head))
		ages.append(minf(_when[0] / LASTS, 1.0) if _done else 0.0)
	for i in _been.size():
		places.append(_been[i])
		ages.append(minf(_when[i] / LASTS, 1.0))
	var count := places.size()
	places.resize(PLACES)
	ages.resize(PLACES)
	_trail.visible = count > 1
	_trail_look.set_shader_parameter("places", places)
	_trail_look.set_shader_parameter("ages", ages)
	_trail_look.set_shader_parameter("count", count)
