extends SceneTree
## Bakes the sun's shadows on the maps (build/sun.gd) -> maps/<map>_sun.res. "Bake shadows.bat" runs it. It needs a window, as it draws them:
##     godot --path . -s tools/bake_sun.gd [-- yard]
const DEPTH := "shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, cull_disabled, blend_mix;
uniform sampler2D depths : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D land : repeat_disable, filter_linear;
uniform bool under = false; // looking up from below, for how close over the ground things are
uniform bool buried = false; // looking down from above, for where they're all under it, like the ends of ramps: they can't shade it
uniform vec2 half_way;
uniform float bottom;
uniform float tall;
uniform float land_size;
void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}
void fragment() {
	ALPHA = 1.0; // so it's drawn after all the rest
	float z = textureLod(depths, SCREEN_UV, 0.0).r; // 1 nearest
	if (under) {
		vec2 at = (vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) * 2.0 - 1.0) * half_way; // x and z
		float over = bottom + (1.0 - z) * tall - texture(land, (at + land_size * 0.5 + 0.5) / land_size).r;
		ALBEDO = vec3(z <= 0.0 ? 0.0 : exp(-max(over, 0.0) / 0.9));
	} else if (buried) {
		vec2 at = (SCREEN_UV * 2.0 - 1.0) * half_way;
		float over = bottom + z * tall - texture(land, (at + land_size * 0.5 + 0.5) / land_size).r;
		ALBEDO = vec3(step(0.0, over));
	} else { // in two halves, low one first
		float n = floor(z * 65535.0 + 0.5);
		ALBEDO = vec3(mod(n, 256.0), floor(n / 256.0), 0.0) / 255.0;
	}
}"

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	RCRiver.as_drawn = true
	var maps := OS.get_cmdline_user_args()
	for map: String in maps if maps else PackedStringArray(["yard", "river"]):
		await _bake(map)
	quit()

func _bake(map: String) -> void:
	var arena := RCArena.new(RCTuning.new(), RCEffects.new(), map)
	arena.baking = true
	root.add_child(arena)
	var number := RCSun.sum(arena)
	var view := SubViewport.new()
	view.own_world_3d = false
	view.use_hdr_2d = true
	view.positional_shadow_atlas_size = 0
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.environment = Environment.new() # so nothing changes its colours
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = 0.05
	view.add_child(camera)
	var quad := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	quad.mesh = sheet
	quad.extra_cull_margin = 16000.0
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = DEPTH
	quad.material_override = look
	camera.add_child(quad)
	quad.position.z = -1.0

	var way := RCSun.facing()
	var size := RCSun.size(map)
	arena.sun.shadow_enabled = false
	for node in RCSun.standing(arena):
		node.visibility_range_begin = 0.0
		node.visibility_range_end = 0.0
		node.lod_bias = 100.0
		var land := RCSun.looks_of(node).any(func(l: ShaderMaterial) -> bool: return l.shader.resource_path.get_file() == "canyon.gdshader")
		node.visible = node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not land # its own shade's in maps/<map>.scn
	view.size = Vector2i(RCSun.ACROSS, ceili(RCSun.ACROSS * size.y / size.x))
	camera.size = size.x
	camera.far = RCSun.DEEP[map] + 0.05
	camera.global_transform = Transform3D(way, arena.position + RCSun.MIDDLE + way.z * (RCSun.DEEP[map] / 2.0 + 0.05))
	var tops := await _picture(view)
	tops.convert(Image.FORMAT_RG8)
	tops = Image.create_from_data(tops.get_width(), tops.get_height(), false, Image.FORMAT_R16, tops.get_data())

	# And from below.
	for node in RCSun.standing(arena):
		var by := RCSun.looks_of(node).map(func(l: ShaderMaterial) -> String: return l.shader.resource_path.get_file())
		node.visible = node.visible or "canyon_rock.gdshader" in by
	var half: Vector2 = RCSun.HALF[map]
	const TALL := 200.0
	var heights := PackedFloat32Array()
	heights.resize(RCRiver.GROUND_SIZE * RCRiver.GROUND_SIZE)
	for j in RCRiver.GROUND_SIZE:
		for i in RCRiver.GROUND_SIZE:
			heights[j * RCRiver.GROUND_SIZE + i] = RCRiver._ground_heights[j * RCRiver.GROUND_SIZE + i]
	look.set_shader_parameter("land", ImageTexture.create_from_image(Image.create_from_data(RCRiver.GROUND_SIZE, RCRiver.GROUND_SIZE, false, Image.FORMAT_RF, heights.to_byte_array())))
	look.set_shader_parameter("under", true)
	look.set_shader_parameter("half_way", half)
	look.set_shader_parameter("bottom", -50.0)
	look.set_shader_parameter("tall", TALL)
	look.set_shader_parameter("land_size", float(RCRiver.GROUND_SIZE))
	view.size = Vector2i(2048, ceili(2048 * half.y / half.x))
	camera.size = half.x * 2.0
	camera.far = TALL + 0.05
	camera.global_transform = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), arena.position + Vector3(0, -50.05, 0))
	var near := await _picture(view)
	near.convert(Image.FORMAT_R8)
	near.flip_y()
	look.set_shader_parameter("under", false)
	look.set_shader_parameter("buried", true)
	camera.global_transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), arena.position + Vector3(0, TALL - 50.0 + 0.05, 0))
	var shows := await _picture(view)
	shows.convert(Image.FORMAT_R8)
	var shades := near.get_data()
	var seen := shows.get_data()
	for i in shades.size():
		if seen[i] == 0:
			shades[i] = 0
	near.set_data(near.get_width(), near.get_height(), false, Image.FORMAT_R8, shades)
	for i in 2: # soft
		near.resize(near.get_width() / 2, near.get_height() / 2, Image.INTERPOLATE_BILINEAR)
		if i == 0:
			near.resize(2048, near.get_height() * 2, Image.INTERPOLATE_CUBIC)
	var made := ImageTexture.create_from_image(tops)
	made.set_meta("near", ImageTexture.create_from_image(near))
	made.set_meta("sum", number)
	var error := ResourceSaver.save(made, RCSun.file(map), ResourceSaver.FLAG_COMPRESS)
	print("SUN ", map, " ", "OK" if error == OK else error_string(error), " ", tops.get_size(), " ", snappedf(size.x / tops.get_width(), 0.001), " m to a pixel, ", FileAccess.get_file_as_bytes(RCSun.file(map)).size() / 1048576, " MB")
	view.queue_free()
	arena.queue_free()
	await process_frame

func _picture(view: SubViewport) -> Image:
	for i in 6:
		await process_frame
	return view.get_texture().get_image()
