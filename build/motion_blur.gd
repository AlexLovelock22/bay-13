class_name RCMotionBlur
extends CompositorEffect
## Smears whatever moves across the screen, as a camera would, while you drive. It goes by how far each spot has moved since the last
## frame, so the robot you're following stays sharp while the ground rushes past. It's off unless it's turned on in the settings.

const LONGEST := 0.05 # how far a smear can go, next to the screen's width
const SLOWEST := 1.0 / 20.0 # seconds a frame can seem to take, so a stutter isn't one long smear

const CODE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D seen;
layout(set = 0, binding = 1) uniform sampler2D moved;
layout(set = 0, binding = 2) uniform sampler2D depths;
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2D made;
layout(push_constant, std430) uniform Given {
	mat4 was; // from where something is on the screen now to where it was
	vec2 size;
	float share; // of a frame's movement that's smeared
	float longest;
	float copying;
	float pad0, pad1, pad2;
} given;

// How far that spot's smear goes. Nothing's kept for the sky, so that's worked out from how the camera moved.
vec2 smear(vec2 at) {
	vec2 way = textureLod(moved, at, 0.0).xy;
	if (textureLod(depths, at, 0.0).r <= 0.0) {
		vec4 before = given.was * vec4(at.x * 2.0 - 1.0, 1.0 - at.y * 2.0, 1.0, 1.0);
		way = before.w > 0.0 ? vec2(before.x, -before.y) / before.w * 0.5 + 0.5 - at : vec2(0.0);
	}
	way *= given.share;
	float far = length(way * vec2(1.0, given.size.y / given.size.x));
	return far > given.longest ? way * given.longest / far : way;
}

void main() {
	ivec2 spot = ivec2(gl_GlobalInvocationID.xy);
	if (spot.x >= int(given.size.x) || spot.y >= int(given.size.y)) return;
	vec2 at = (vec2(spot) + 0.5) / given.size;
	vec4 here = textureLod(seen, at, 0.0);
	if (given.copying > 0.5) {
		imageStore(made, spot, here);
		return;
	}
	vec2 way = smear(at);
	float far = length(way * given.size);
	if (far < 1.0) { // pixels
		imageStore(made, spot, here);
		return;
	}
	int steps = clamp(int(far * 0.5), 4, 14);
	float depth = textureLod(depths, at, 0.0).r;
	float jitter = fract(52.9829189 * fract(dot(vec2(spot), vec2(0.06711056, 0.00583715)))) - 0.5; // grain rather than ghosts
	vec4 sum = here;
	float all = 1.0;
	for (int i = 0; i < steps; i++) {
		float along = (float(i) + 0.5 + jitter) / float(steps) - 0.5;
		vec2 there = at + way * along;
		if (any(lessThan(there, vec2(0.0))) || any(greaterThan(there, vec2(1.0)))) continue;
		// Something nearer that isn't moving as far, such as your own robot, doesn't smear over what's behind it. Nearer is a bigger number
		float nearer = textureLod(depths, there, 0.0).r;
		float reaches = length(smear(there) * given.size) * 0.5;
		float counts = nearer <= depth * 1.05 + 0.000001 ? 1.0 : clamp(reaches - abs(along) * far + 1.0, 0.0, 1.0);
		sum += textureLod(seen, there, 0.0) * counts;
		all += counts;
	}
	imageStore(made, spot, sum / all);
}
"""

var time := 0.0 ## Seconds the camera's shutter is open.
var _device: RenderingDevice
var _shader := RID()
var _pipeline := RID()
var _smooth := RID()
var _sharp := RID()
var _was := Projection()
var _from := Transform3D()
var _began := false
var _last := 0

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	access_resolved_color = true
	access_resolved_depth = true
	RenderingServer.call_on_render_thread(_start)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _device:
		RenderingServer.call_on_render_thread(RCMotionBlur._let_go.bind(_device, [_shader, _smooth, _sharp])) # the pipeline goes with its shader

# Only the thread that draws can do this, and by then the effect's gone.
static func _let_go(device: RenderingDevice, all: Array) -> void:
	for one: RID in all:
		if one.is_valid():
			device.free_rid(one)

## Puts it on a camera, or takes it off. Taking it right off saves what it costs to know how everything's moved.
static func use(camera: Camera3D, seconds: float) -> void:
	if seconds <= 0.0 or not RenderingServer.get_rendering_device():
		camera.compositor = null
		return
	if not camera.compositor:
		camera.compositor = Compositor.new()
		camera.compositor.compositor_effects = [RCMotionBlur.new()] as Array[CompositorEffect]
	camera.compositor.compositor_effects[0].time = seconds

func _start() -> void:
	_device = RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_compute = CODE
	var made := _device.shader_compile_spirv_from_source(source)
	if made.compile_error_compute:
		push_error("Motion blur: " + made.compile_error_compute)
		return
	_shader = _device.shader_create_from_spirv(made)
	_pipeline = _device.compute_pipeline_create(_shader)
	var how := RDSamplerState.new()
	_sharp = _device.sampler_create(how)
	how.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	how.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_smooth = _device.sampler_create(how)

func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if not _pipeline.is_valid() or not buffers or not scene:
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var now := Time.get_ticks_usec()
	var frame := clampf((now - _last) / 1e6, 0.001, SLOWEST)
	_last = now
	# From where it is now, as the maps are so far out that the numbers would be too rough
	var from := scene.get_cam_transform()
	var lens := scene.get_cam_projection()
	var was := _was * Projection(_from.affine_inverse() * from) * lens.inverse()
	_was = lens
	_from = from
	if not _began: # there's nothing to go by yet
		_began = true
		return
	if not buffers.has_texture(&"RCMotionBlur", &"made"):
		buffers.create_texture(&"RCMotionBlur", &"made", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
			RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var colour := buffers.get_color_layer(0)
	var made := buffers.get_texture(&"RCMotionBlur", &"made")
	var given := PackedFloat32Array()
	for column in 4:
		var one: Vector4 = was[column]
		given.append_array([one.x, one.y, one.z, one.w])
	given.append_array([size.x, size.y, minf(time / frame, 2.0), LONGEST, 0.0, 0.0, 0.0, 0.0])
	_run(colour, made, buffers, given, size)
	given[20] = 1.0 # and back again
	_run(made, colour, buffers, given, size)

func _run(from: RID, to: RID, buffers: RenderSceneBuffersRD, given: PackedFloat32Array, size: Vector2i) -> void:
	var uses: Array[RDUniform] = []
	for one: Array in [[_smooth, from], [_sharp, buffers.get_velocity_layer(0)], [_sharp, buffers.get_depth_layer(0)], [to]]:
		var use := RDUniform.new()
		use.binding = uses.size()
		use.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE if one.size() == 2 else RenderingDevice.UNIFORM_TYPE_IMAGE
		for id: RID in one:
			use.add_id(id)
		uses.append(use)
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, uses), 0)
	var bytes := given.to_byte_array()
	_device.compute_list_set_push_constant(list, bytes, bytes.size())
	_device.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_device.compute_list_end()
