extends Node
## The build pad's glass: a real mirror image of the room and robot, and grid lines that light up where you look.

@export_range(0.0, 1.0) var mirror_scale := 0.5 ## Sharpness of the reflection, as a share of the window's resolution.

const HALF := 6.25 # the pad is 12.5 m square, centred on the origin, its top at y = 0
const FLOOR_LAYER := 1 << 11 # things the mirror camera must look through (it sits under the floor)
const ROOM := "../Hangar/SM_H4FULL_"
const FLOOR := ["BuildArea_Floor_Grid", "BuildArea_Floor_Frame"]
const SETTLED := 10 # frames after starting that the room's reflections are taken again
const TAKEN := 25 # and by when that's done: it's a side at a time

@onready var _camera: Camera3D = $"../Camera"
@onready var _grid: MeshInstance3D = get_node(ROOM + FLOOR[0])
var _material: ShaderMaterial
var _floor: ShaderMaterial # the room's floor mirrors it too
var _floor_box := AABB()
var _view := SubViewport.new()
var _mirror := Camera3D.new()
var _taken := false # the mirror image, last frame
var _since := 0.0 # seconds since it was
var _frames := 0 # since starting, up to TAKEN
var _drawn := false # there's been a mirror image at all
var look := 0.0
var look_at := Vector3.ZERO

func _ready() -> void:
	process_priority = 100 # after the camera has moved
	for part: String in FLOOR: # the room's own floor is already on it
		(get_node(ROOM + part) as VisualInstance3D).layers = FLOOR_LAYER
	_material = _grid.material_override

	_view.use_hdr_2d = true
	_view.positional_shadow_atlas_size = 0
	_view.msaa_3d = Viewport.MSAA_2X # glowing edges are jagged without it
	_view.mesh_lod_threshold = 4.0
	add_child(_view)
	_view.add_child(_mirror)
	_mirror.cull_mask = _camera.cull_mask & ~(FLOOR_LAYER | RCBuilder.HELPER_LAYER | RCBuildGun.LAYER | RCShapeView.LAYER)
	var env: Environment = $"../Environment".environment.duplicate()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR # the pad itself gets tonemapped
	env.tonemap_exposure = 1.0
	env.ssao_enabled = false
	env.glow_enabled = false
	env.adjustment_enabled = false
	_mirror.environment = env
	if has_node("../Hangar/Floor"):
		var floor_: MeshInstance3D = $"../Hangar/Floor"
		_floor = floor_.get_active_material(0)
		_floor_box = floor_.global_transform * floor_.get_aabb()
	get_viewport().size_changed.connect(_resize)
	set_quality(RCSettings.value("reflections"))
	_resize()

## How sharp the reflection is, as a share of the window's resolution. 0 is none at all.
func set_quality(share: float) -> void:
	mirror_scale = share
	_show_mirror()
	if share > 0.0:
		_resize()

# Not until it's been drawn: before that it's whatever was in the graphics card's memory. The room's reflections (the probe in bay13.tscn)
# are taken once, as the game starts, and they see the floor. One bad number in them turns everything that's lit black till it's closed.
func _show_mirror() -> void:
	var image: Texture2D = _view.get_texture() if mirror_scale > 0.0 and _drawn and _frames >= TAKEN else null
	_material.set_shader_parameter("mirror", image)
	if _floor:
		_floor.set_shader_parameter("mirror", image)

## Off while the robot is in the test area.
func set_active(on: bool) -> void:
	set_process(on)
	if not on:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _exit_tree() -> void:
	_material.set_shader_parameter("mirror", null)
	if _floor:
		_floor.set_shader_parameter("mirror", null)

func _resize() -> void:
	if mirror_scale <= 0.0:
		return
	_view.size = (Vector2(get_viewport().get_visible_rect().size) * mirror_scale).max(Vector2(16, 16))

func _process(delta: float) -> void:
	if _frames < TAKEN or _taken and not _drawn:
		_frames = mini(_frames + 1, TAKEN)
		_drawn = _drawn or _taken # by last frame
		if _frames == SETTLED:
			var room: ReflectionProbe = $"../Reflections"
			room.max_distance += 0.01 # any change has it taken again
		_show_mirror()
	var from := _camera.global_position
	var dir := -_camera.global_basis.z
	var looking := false
	if from.y > 0.0 and dir.y < -0.01 and not $"../Builder".bare:
		var p := from - dir * (from.y / dir.y)
		if absf(p.x) <= HALF and absf(p.z) <= HALF and $"../Builder".aim_distance > from.distance_to(p):
			looking = true
			look_at = p
	look = lerpf(look, float(looking), 1.0 - exp(-(8.0 if looking else 3.0) * delta))
	_material.set_shader_parameter("look_amount", look)
	_material.set_shader_parameter("look_at", look_at)

	var seen := mirror_scale > 0.0 and from.y > 0.0 and (_on_screen(Vector2.ZERO, Vector2(HALF, HALF)) or _floor != null and _on_screen(Vector2(_floor_box.get_center().x, _floor_box.get_center().z), Vector2(_floor_box.size.x, _floor_box.size.z) * 0.5))
	# At a high frame rate, every other frame is plenty, or every third: the shaders look the image up from where it was taken.
	_since += delta
	_taken = seen and not (delta < 0.01 and (_taken or _since < 0.007))
	if _taken:
		_since = 0.0
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE if _taken else SubViewport.UPDATE_DISABLED
	if _taken:
		# The camera mirrored through the floor. A mirrored view would be inside out, so it's also flipped
		# upside down, and the shader flips it back.
		var s := Basis.from_scale(Vector3(1, -1, 1))
		_mirror.global_transform = Transform3D(s * _camera.global_basis * s, from * Vector3(1, -1, 1))
		_mirror.fov = _camera.fov
		_mirror.near = _camera.near
		_mirror.far = _camera.far
		var taken_from := _camera.get_camera_projection() * Projection(_camera.global_transform.affine_inverse())
		_material.set_shader_parameter("mirror_from", taken_from)
		if _floor:
			_floor.set_shader_parameter("mirror_from", taken_from)

func _on_screen(middle: Vector2, half: Vector2) -> bool:
	for plane in _camera.get_frustum():
		var n := plane.normal # points out of the view
		if n.dot(Vector3(middle.x - half.x * signf(n.x), 0, middle.y - half.y * signf(n.z))) > plane.d:
			return false
	return true
