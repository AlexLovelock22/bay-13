class_name RCTracks
extends MultiMeshInstance3D
## The tracks wheels leave in the ground: short strips, end to end, that fade away. They're all drawn at once, and once laid the
## shader does the rest. When there's no more room the oldest go. They're only looks, and each computer has its own.

const MOST := 6000 # strips
const LONGEST := 1.2 # metres to a strip, less round bends
const REPEAT := 0.55 # metres before the tread repeats: as in build/tracks.gdshader
const WRAPS := 64.0 # seconds: what's kept with each strip can't hold a big number exactly
const SEEN := 130.0 # metres off the camera that any are laid

## One wheel's, as it goes.
class Line:
	var going := false
	var from: Vector3
	var side: Vector3 # half its width, to its right
	var phase := 0.0 # how far through the tread it starts
	var slot := -1
	var serial := -1

var life := 40.0 # seconds
var _room := MOST
var _next := 0
var _oldest := 0
var _count := 0
var _used := 0 # the most there've been since it was last empty
var _now := 0.0
var _laid := 0 # ever
var _born := PackedFloat64Array()
var _serials := PackedInt64Array()
var _look := ShaderMaterial.new()

func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_look.shader = preload("res://build/tracks.gdshader")
	_look.render_priority = -50 # under everything else you can see through
	_look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	var sun := Basis.from_euler(RCArena.SUN * PI / 180.0).z # towards it
	_look.set_shader_parameter("sunward", Vector2(sun.x, sun.z).normalized())
	material_override = _look
	var strip := PlaneMesh.new() # the shader puts its corners where they go, by its UVs
	strip.subdivide_depth = 2
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = strip
	multimesh.custom_aabb = RCEffects.EVERYWHERE
	_make_room()

## The ground they go on: a look that has its heights and what it's made of (maps/grass.gdshader's).
func use(ground: ShaderMaterial) -> void:
	for same: String in ["heights", "kinds", "cover", "middle", "size", "bigger"]:
		_look.set_shader_parameter(same, ground.get_shader_parameter(same))

## How many there can be, as a share of the most, and how long they last.
func set_detail(share: float, lasts: float) -> void:
	life = lasts
	if _room != ceili(MOST * share):
		_room = ceili(MOST * share)
		_make_room()

func _make_room() -> void:
	multimesh.instance_count = 0
	multimesh.instance_count = _room
	_born.resize(_room)
	_serials.resize(_room)
	_look.set_shader_parameter("room", _room)
	clear()

func clear() -> void:
	_next = 0
	_oldest = 0
	_count = 0
	_used = 0
	_serials.fill(-1) # so no wheel goes on with one that's gone
	multimesh.visible_instance_count = 0

## A wheel's on the ground there. Side is half its width, to its right. Hard: how deep it presses, and skid: how much it's sliding, both 0 to 1.
func roll(line: Line, at: Vector3, side: Vector3, hard: float, skid: float) -> void:
	var way := at - line.from
	var long := way.length()
	if not line.going or long > LONGEST * 4.0:
		line.going = true
		line.from = at
		line.side = side
		line.slot = -1
		return
	if long < 0.12:
		return
	if line.slot < 0 or line.slot >= _room or _serials[line.slot] != line.serial:
		_take(line)
	multimesh.set_instance_transform(line.slot, Transform3D(Basis(line.side, side, way), line.from))
	multimesh.set_instance_custom_data(line.slot, Color(fmod(_now, WRAPS), line.phase, long / REPEAT, roundf(clampf(hard, 0.0, 1.0) * 16.0) + clampf(skid, 0.0, 1.0) * 0.9))
	if long > LONGEST or long > 0.3 and line.side.normalized().dot(side.normalized()) < 0.992:
		line.phase = fmod(line.phase + long / REPEAT, 1.0)
		line.from = at
		line.side = side
		line.slot = -1

func _take(line: Line) -> void:
	if _count == _room:
		_oldest = (_oldest + 1) % _room
		_count -= 1
	_laid += 1
	line.slot = _next
	line.serial = _laid
	_born[_next] = _now
	_serials[_next] = _laid
	_next = (_next + 1) % _room
	_count += 1
	_used = maxi(_used, line.slot + 1)

func _process(delta: float) -> void:
	_now += delta
	if not _count:
		return
	while _count and _now - _born[_oldest] > life:
		multimesh.set_instance_transform(_oldest, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_serials[_oldest] = -1
		_oldest = (_oldest + 1) % _room
		_count -= 1
	if not _count:
		clear()
		return
	multimesh.visible_instance_count = _used
	_look.set_shader_parameter("now", fmod(_now, WRAPS))
	_look.set_shader_parameter("life", life)
	_look.set_shader_parameter("oldest", _oldest)
	_look.set_shader_parameter("full", float(_count) / _room)
