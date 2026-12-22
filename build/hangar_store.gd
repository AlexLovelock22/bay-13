class_name RCHangarStore
## Puts the hangar's textures away while you're out on a map, about half a gigabyte of the graphics card's memory, and fetches them when
## you come back.

static var _away: Array[Array] = [] # material, parameter, file

static func put_away(hangar: Node) -> void:
	if _away or not hangar:
		return
	for node: MeshInstance3D in hangar.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count() if node.mesh else 0:
			var look := node.get_active_material(i) as ShaderMaterial
			if not look or not look.shader:
				continue
			for uniform: Dictionary in look.shader.get_shader_uniform_list():
				var kept: Variant = look.get_shader_parameter(uniform.name)
				if kept is Texture2D and (kept as Texture2D).resource_path.begins_with("res://hangar/"): # the rest are shared
					_away.append([look, uniform.name, (kept as Texture2D).resource_path])
					look.set_shader_parameter(uniform.name, null)

static func fetch() -> void:
	for one: Array in _away: # all at once, on other threads
		if not ResourceLoader.has_cached(one[2]):
			ResourceLoader.load_threaded_request(one[2])
	for one: Array in _away:
		var back: Texture2D = ResourceLoader.load_threaded_get(one[2]) if ResourceLoader.load_threaded_get_status(one[2]) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else load(one[2])
		(one[0] as ShaderMaterial).set_shader_parameter(one[1], back)
	_away.clear()
