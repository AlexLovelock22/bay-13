class_name RCGrass
## The carpets of grass and loose stones over the yard. Where each clump and stone goes is worked out once, by tools/scatter.gd, which "Update
## yard.bat" runs, and kept in maps/yard.loose: nothing's drawn where there are none. There are four carpets of grass, one inside the
## other: fine blades that bend up close, then fewer and wider ones, then a few big ones out to where the ground's own colour does. Only
## looks: robots drive through it, and servers don't have it.

const KEPT := "res://maps/yard.loose"
## For each: metres across a tile, clumps on it, blades to a clump, how wide they are, whether they bend, how far off it comes
## in, and how far off it goes.
const CARPETS := [
	[16.0, 3400, 9, 0.042, true, Vector2(-2, -1), Vector2(24, 34)],
	[16.0, 1300, 7, 0.09, false, Vector2(22, 32), Vector2(66, 84)],
	[16.0, 420, 6, 0.20, false, Vector2(64, 82), Vector2(130, 155)],
	[32.0, 560, 5, 0.34, false, Vector2(128, 152), Vector2(230, 290)],
]
## And of loose stones: metres across a tile, how many there's room for on it, how finely they're shaped up close, how far off they get
## plainer, each time, how far off they come in, how far off they go, their smallest and biggest, and a number for where they lie.
const STONES := [
	[16.0, 1200, 2, [16.0, 42.0], Vector2(-2, -1), Vector2(70, 100), Vector2(0.17, 0.85), 21],
	[32.0, 1100, 0, [], Vector2(70, 100), Vector2(150, 200), Vector2(0.20, 0.90), 22],
	[16.0, 2600, 1, [12.0], Vector2(-2, -1), Vector2(28, 44), Vector2(0.05, 0.16), 23],
]
const SHADED := Vector2(38, 46) # how far off the shade under them goes
## For the setting: how much of it there is, and how far off it goes, as shares of all that.
const DETAIL := [Vector2(0.45, 0.55), Vector2(0.72, 0.78), Vector2(1, 1)]
const OVER := Vector2(304, 272) # how far it goes either side of the middle: a bit past RCYard.EDGE
const WASHED := 60.0 # metres off you'd see it blown about by hoverblades
const WASHERS := 6 # robots at once that blow it about, the nearest
static var most_washers := WASHERS # RCEffects.set_detail
const WASHES := 32 # and places they do, all together: maps/wash.gdshaderinc
const FLOATS := 12 # to a clump or stone, in what's kept

static func build(arena: RCArena, ground_look: ShaderMaterial, heights: PackedFloat32Array, across: int) -> void:
	if not ground_look.get_shader_parameter("lush"): # a map built before there was any
		return
	if not FileAccess.file_exists(KEPT):
		push_warning("The yard has no grass or stones: run tools/scatter.gd")
		return
	var laid: Array = bytes_to_var(FileAccess.get_file_as_bytes(KEPT).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP))
	var tops := ImageTexture.create_from_image(Image.create_from_data(across, across, false, Image.FORMAT_RF, heights.to_byte_array()))
	var dice := RandomNumberGenerator.new()
	for k in CARPETS.size():
		var carpet: Array = CARPETS[k]
		dice.seed = 8 + k
		var look := _look("res://maps/grass.gdshader", ground_look, tops)
		if carpet[5].x < WASHED: # the rest's too far off to see it move
			arena.grows.append(look)
		_lay(arena, laid[k], [look], _clump(dice, carpet[2], carpet[3], carpet[4]), carpet[0], carpet[5], [carpet[6]])
	for k in STONES.size():
		var carpet: Array = STONES[k]
		var look := _look("res://maps/stones.gdshader", ground_look, tops)
		look.set_shader_parameter("stone", load("res://rocks/rock_color.png"))
		look.set_shader_parameter("bumps", load("res://rocks/rock_normal.png"))
		var mesh := _stone(carpet[2], carpet[3])
		if carpet[4].x > 0.0 or carpet[6].y < 0.5: # those too far off or too small have no shade
			_lay(arena, laid[CARPETS.size() + k], [look], mesh, carpet[0], carpet[4], [carpet[5]])
			continue
		_shade(mesh)
		var shade := _look("res://maps/stones_shade.gdshader", ground_look, tops)
		var sun := Basis.from_euler(RCArena.SUN * PI / 180.0).z # towards it
		shade.set_shader_parameter("sunward", Vector2(sun.x, sun.z).normalized())
		_lay(arena, laid[CARPETS.size() + k], [look, shade], mesh, carpet[0], carpet[4], [carpet[5], SHADED])

## Tells it where hoverblades and thrusters are blowing on it. Was: whether any were last time. Returns whether any are.
static func blow(arena: RCArena, was: bool) -> bool:
	var camera := arena.get_viewport().get_camera_3d()
	if not camera:
		return was
	var near := []
	for entry in arena.entries:
		if entry.robot and entry.robot.washes:
			var away := 0.0 if entry.robot == arena.fx.me else entry.robot.middle().distance_to(camera.global_position) # yours always counts
			if away < WASHED + 25.0:
				near.append([away, entry.robot])
	if not near and not was:
		return false
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near.resize(mini(near.size(), most_washers))
	var washers := PackedVector4Array()
	var washes := PackedVector4Array()
	for one: Array in near:
		var its := _fewer(one[1].washes, WASHES / near.size())
		var box := Rect2(its[0].x, its[0].y, 0, 0)
		var wide := 0.0
		for wash in its:
			box = box.expand(Vector2(wash.x, wash.y))
			wide = maxf(wide, wash.w)
		washers.append(Vector4(box.get_center().x, box.get_center().y, box.size.length() / 2.0 + wide * 4.5, washes.size() * 64 + its.size()))
		washes.append_array(its)
	var count := washers.size()
	washers.resize(WASHERS)
	washes.resize(WASHES)
	for look in arena.grows:
		look.set_shader_parameter("washer_count", count)
		if count:
			look.set_shader_parameter("washers", washers)
			look.set_shader_parameter("washes", washes)
	return count > 0

# At most so many of them, by running those near each other into one.
static func _fewer(washes: PackedVector4Array, most: int) -> PackedVector4Array:
	var cell := 1.0
	while washes.size() > most:
		var kept := {}
		for wash in washes:
			var key := Vector2i(floori(wash.x / cell), floori(wash.y / cell))
			var with: Array = kept.get_or_add(key, [Vector4.ZERO, 0])
			with[0] += wash
			with[1] += 1
		washes = PackedVector4Array()
		for with: Array in kept.values():
			washes.append(with[0] / with[1])
		cell *= 1.5
	return washes

## How thick and how far it's laid: 0 to 2.
static func set_detail(arena: RCArena, level: int) -> void:
	var share: Vector2 = DETAIL[level]
	var done := {}
	for node: Node in arena.get_tree().get_nodes_in_group("carpet"):
		if node.get_parent() != arena.scene:
			continue
		var many := (node as MultiMeshInstance3D).multimesh
		var mesh := many.mesh
		var comes: Vector2 = mesh.get_meta("comes") * (share.y if mesh.get_meta("comes").x > 0.0 else 1.0)
		var goes: Array = mesh.get_meta("goes")
		if not done.has(mesh): # once for all its tiles
			done[mesh] = true
			for i in mesh.get_surface_count():
				(mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("comes", comes)
				(mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("goes", goes[i] * share.y)
		many.visible_instance_count = ceili(many.instance_count * share.x * RCYardLook.share(mesh.get_meta("lots")))
		var reach: float = node.get_meta("reach")
		node.visibility_range_end = goes[0].y * share.y + reach
		node.visibility_range_begin = maxf(comes.x - 12.0 - reach, 0.0)

## Only how much of it there is, after a slider's moved (build/yard_look.gd): far quicker than all of that.
static func thin(arena: RCArena, lots: String, level: int) -> void:
	var share: float = DETAIL[level].x * RCYardLook.share(lots)
	for many: MultiMesh in arena.get_meta(lots, []):
		many.visible_instance_count = ceili(many.instance_count * share)

static func _look(shader: String, ground_look: ShaderMaterial, tops: Texture2D) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = load(shader)
	look.set_shader_parameter("heights", tops)
	for same: String in ["noise", "cover", "baked", "kinds", "patterns", "middle", "size"]:
		look.set_shader_parameter(same, ground_look.get_shader_parameter(same))
	return look

# One carpet, from what tools/scatter.gd kept of it: lists of where things are on a square, and which squares have which. `goes`: for each look.
static func _lay(arena: RCArena, kept: Array, looks: Array, mesh: ArrayMesh, wide: float, comes: Vector2, goes: Array) -> void:
	mesh.set_meta("comes", comes)
	mesh.set_meta("goes", goes)
	mesh.set_meta("lots", "grass_lots" if looks[0].shader.resource_path.ends_with("grass.gdshader") else "stone_lots") # the slider for how many
	for i in looks.size():
		looks[i].set_shader_parameter("comes", comes)
		looks[i].set_shader_parameter("goes", goes[i])
		mesh.surface_set_material(i, looks[i])
	var lists: Array[MultiMesh] = []
	for list: PackedFloat32Array in kept[0]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = list.size() / FLOATS
		many.buffer = list
		lists.append(many)
	arena.set_meta(mesh.get_meta("lots"), arena.get_meta(mesh.get_meta("lots"), []) + lists)
	for square: Array in kept[1]: # which list, how it's turned, the middle of its tile, what part of that it's on, and the lowest and highest ground there
		var node := MultiMeshInstance3D.new()
		node.multimesh = lists[square[0]]
		var tile: Vector2 = square[2]
		var on: Rect2 = square[3]
		var low: float = square[4]
		var high: float = square[5]
		node.transform = Transform3D(Basis(Vector3.UP, square[1] * PI / 2.0), Vector3(tile.x, 0, tile.y))
		node.custom_aabb = AABB(Vector3(on.position.x - 1.0, low - 1.0, on.position.y - 1.0), Vector3(on.size.x + 2.0, high - low + 4.0, on.size.y + 2.0))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.set_meta("reach", (on.size.x * 0.71 + (high - low) / 2.0) * RCRiver.bigger()) # this goes by the middle of it, up and down too, and the shader by each clump, on the level
		node.add_to_group("carpet")
		arena.scene.add_child(node)

# A stone about 1 m across: a ball with pieces struck off it, its edges worn. It has plainer versions for further off, from `plainer` metres on a
# screen 2560 across: nearer on a smaller one.
static func _stone(fine: int, plainer: Array) -> ArrayMesh:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var points: Array[Vector3] = []
	for p: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		points.append(p.normalized())
	var faces: Array = [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var levels := [faces]
	for k in fine: # each face into four
		var halves := {}
		var finer := []
		for f in range(0, faces.size(), 3):
			var mids := []
			for e in 3:
				var one: int = faces[f + e]
				var two: int = faces[f + (e + 1) % 3]
				var edge := Vector2i(mini(one, two), maxi(one, two))
				if not halves.has(edge):
					halves[edge] = points.size()
					points.append((points[one] + points[two]).normalized())
				mids.append(halves[edge])
			finer += [faces[f], mids[0], mids[2], faces[f + 1], mids[1], mids[0], faces[f + 2], mids[2], mids[1], mids[0], mids[1], mids[2]]
		faces = finer
		levels.push_front(faces)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var cuts: Array[Plane] = []
	for k in 11: # all round it, but not evenly
		var y := 1.0 - (k + 0.5) / 5.5
		var way := (Vector3(sqrt(1.0 - y * y), y, 0).rotated(Vector3.UP, k * 2.4) + Vector3(dice.randf_range(-0.35, 0.35), dice.randf_range(-0.35, 0.35), dice.randf_range(-0.35, 0.35))).normalized()
		cuts.append(Plane(way, dice.randf_range(0.31, 0.44)))
	var shaped := PackedVector3Array()
	for p in points:
		var q := p * 0.54
		for cut in cuts:
			q -= cut.normal * maxf(cut.distance_to(q), 0.0) * 0.94
		shaped.append(q)
	var normals := PackedVector3Array()
	normals.resize(shaped.size())
	for level: Array in levels:
		for f in range(0, level.size(), 3):
			var n := (shaped[level[f + 1]] - shaped[level[f]]).cross(shaped[level[f + 2]] - shaped[level[f]])
			if n.dot(shaped[level[f]]) < 0.0:
				n = -n
			else: # Godot sees a face from the side its corners go round clockwise
				var swap: int = level[f + 1]
				level[f + 1] = level[f + 2]
				level[f + 2] = swap
			if is_same(level, levels[0]):
				for e in 3:
					normals[level[f + e]] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shaped
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(levels[0])
	var lods := {} # Godot takes one once this many metres of it is under a pixel
	for k in plainer.size():
		lods[plainer[k] * 2.0 / 2560.0] = PackedInt32Array(levels[k + 1])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return mesh

# And the patch of shade under it: a disc, whose UV.x is how far out it is.
static func _shade(mesh: ArrayMesh) -> void:
	var points := PackedVector3Array([Vector3.ZERO])
	var uvs := PackedVector2Array([Vector2.ZERO])
	var corners := PackedInt32Array()
	for k in 10:
		points.append(Vector3(0.5, 0, 0).rotated(Vector3.UP, k * TAU / 10))
		uvs.append(Vector2(1, 0))
		corners.append_array([0, 1 + (k + 1) % 10, 1 + k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = corners
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

# A few blades round a middle, 1 m high, leaning outwards. Across a blade nothing changes: UV.x is its own number, and UV.y how
# far up it is.
static func _clump(dice: RandomNumberGenerator, blades: int, width: float, bends: bool) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var corners := PackedInt32Array()
	for k in blades:
		var way := Vector3(1, 0, 0).rotated(Vector3.UP, (k + dice.randf()) * TAU / blades)
		var across := way.cross(Vector3.UP).rotated(Vector3.UP, dice.randf_range(-0.7, 0.7)) * width / 2.0
		var foot := way * sqrt(dice.randf()) * (0.20 + width)
		var lean := dice.randf_range(0.12, 0.55)
		var tall := dice.randf_range(0.6, 1.1)
		var own := dice.randf()
		var spine := func(t: float) -> Vector3: return foot + way * lean * t * t + Vector3.UP * tall * t * (1.0 - 0.2 * lean * t)
		var rows: Array = [[0.0, 1.0], [0.55, 0.8], [1.0, 0.0]] if bends else [[0.0, 1.0], [1.0, 0.0]]
		for r in rows.size():
			var t: float = rows[r][0]
			for hand: float in ([-1.0, 1.0] if rows[r][1] > 0.0 else [0.0]):
				if r > 0 and hand <= 0.0: # what joins it to the last two
					var last := points.size() - 2
					corners.append_array([last, last + 1, last + 2] if hand == 0.0 else [last, last + 1, last + 3, last, last + 3, last + 2])
				points.append(spine.call(t) + across * hand * rows[r][1])
				normals.append((way * (1.0 - t * 0.5) + Vector3.UP * (0.3 + t)).normalized())
				uvs.append(Vector2(own, t))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
