extends SceneTree
# Writes down what colour everything in the yard is painted, all over it, for the dust shots knock off it (build/colours.gd). Run it
# after baking new pictures for the wreck or the props, or adding a piece. It takes about a minute. Not needed after only moving things:
#
#     godot --headless --path . --script tools/note_colours.gd

const RUST := Color(0.40, 0.235, 0.145) # sRGB. The wreck's shader adds its rust, so it isn't in its pictures

var _pictures := {}

func _init() -> void:
	run.call_deferred()

func run() -> void:
	var stage := RCStage.new()
	stage.draws = true
	var arena := RCArena.new(RCTuning.new(), stage, "yard")
	root.add_child(arena)
	seed(26)
	var notes := {}
	for node: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		if node.mesh and node.mesh.resource_name and not notes.has(node.mesh.resource_name):
			var noted := _note(node)
			if noted:
				notes[node.mesh.resource_name] = noted
	var file := FileAccess.open(RCColours.NOTES, FileAccess.WRITE)
	file.store_string(JSON.stringify(notes, "", true))
	file.close()
	print("NOTED ", notes.size())
	quit()

func _note(node: MeshInstance3D) -> Array:
	var corners := PackedVector3Array()
	var ways := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var sizes := PackedFloat32Array() # running total of the triangles' areas
	var total := 0.0
	var picture: Image
	var prop := false
	for i in node.mesh.get_surface_count():
		var look := node.get_active_material(i) as ShaderMaterial
		var map: Variant = look.get_shader_parameter("color_map") if look else null
		if not map is Texture2D:
			continue
		picture = _picture(map.resource_path)
		prop = look.get_shader_parameter("paint") is Color
		var a := node.mesh.surface_get_arrays(i)
		var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in order.size() / 3:
			for c in 3:
				var v := order[t * 3 + c]
				corners.append(a[Mesh.ARRAY_VERTEX][v])
				ways.append(a[Mesh.ARRAY_NORMAL][v])
				uvs.append(a[Mesh.ARRAY_TEX_UV][v])
				tints.append(a[Mesh.ARRAY_COLOR][v] if a[Mesh.ARRAY_COLOR] else Color(0.75, 0.75, 0.75))
			var n := corners.size()
			total += (corners[n - 2] - corners[n - 3]).cross(corners[n - 1] - corners[n - 3]).length() / 2.0
			sizes.append(total)
	if not picture or total <= 0.0:
		return []
	var spots := PackedFloat32Array()
	var facing := PackedByteArray()
	var colours := PackedByteArray()
	for i in clampi(int(total * 3.0), 200, 1500):
		var t := mini(sizes.bsearch(randf() * total), sizes.size() - 1) * 3
		var u := randf()
		var v := randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var at := corners[t] + (corners[t + 1] - corners[t]) * u + (corners[t + 2] - corners[t]) * v
		var uv := uvs[t] + (uvs[t + 1] - uvs[t]) * u + (uvs[t + 2] - uvs[t]) * v
		var pixel := Vector2i((uv - uv.floor()) * Vector2(picture.get_size()))
		var colour := picture.get_pixel(mini(pixel.x, picture.get_width() - 1), mini(pixel.y, picture.get_height() - 1))
		var mask := colour.a
		if prop: # some are several colours, like the drums on a pallet
			var line := colour.srgb_to_linear()
			var tint := tints[t]
			colour = line.lerp(Color(line.r * tint.r / 0.75, line.g * tint.g / 0.75, line.b * tint.b / 0.75), mask).linear_to_srgb()
		else:
			colour = colour.lerp(RUST, smoothstep(0.6, 1.0, mask) * 0.6)
			mask = 0.0
		var way := (ways[t] + ways[t + 1] + ways[t + 2]).normalized()
		facing.append_array([int(way.x * 127.0 + 128.0), int(way.y * 127.0 + 128.0), int(way.z * 127.0 + 128.0)])
		spots.append_array([at.x, at.y, at.z])
		colours.append_array([colour.r8, colour.g8, colour.b8, int(clampf(mask, 0.0, 1.0) * 255.0)])
	return [Marshalls.raw_to_base64(spots.to_byte_array()), Marshalls.raw_to_base64(colours), Marshalls.raw_to_base64(facing)]

# Shrunk, so each spot is what's round about rather than one scratch.
func _picture(path: String) -> Image:
	if not _pictures.has(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		image.convert(Image.FORMAT_RGBA8)
		while image.get_width() > 2048:
			image.shrink_x2()
		_pictures[path] = image
	return _pictures[path]
