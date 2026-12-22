class_name RCGrass
## The carpets of grass and loose stones over the yard. It's laid in square tiles that are all the same handful of clumps, turned four ways:
## maps/grass.gdshader stands each clump on the ground, in its colour, and leaves out those where nothing grows. There are four
## carpets, one inside the other: fine blades that bend up close, then fewer and wider ones, then a few big ones out to where
## the ground's own colour does. Only looks: robots drive through it, and servers don't have it.

## For each: metres across a tile, clumps on it, blades to a clump, how wide they are, whether they bend, how far off it comes
## in, and how far off it goes.
const CARPETS := [
	[16.0, 3400, 9, 0.042, true, Vector2(-2, -1), Vector2(24, 34)],
	[16.0, 1300, 7, 0.09, false, Vector2(22, 32), Vector2(66, 84)],
	[16.0, 420, 6, 0.20, false, Vector2(64, 82), Vector2(130, 155)],
	[32.0, 560, 5, 0.34, false, Vector2(128, 152), Vector2(230, 290)],
]
## And of loose stones: metres across a tile, stones on it, how finely they're shaped, how far off it comes in, how far off it
## goes, their smallest and biggest, and a number for where they lie: those with the same one are the same stones, plainer further off.
const STONES := [
	[16.0, 1200, 2, Vector2(-2, -1), Vector2(16, 16.01), Vector2(0.17, 0.85), 21],
	[16.0, 1200, 1, Vector2(16, 16.01), Vector2(42, 42.01), Vector2(0.17, 0.85), 21],
	[16.0, 1200, 0, Vector2(42, 42.01), Vector2(70, 100), Vector2(0.17, 0.85), 21],
	[32.0, 1100, 0, Vector2(70, 100), Vector2(150, 200), Vector2(0.20, 0.90), 22],
	[16.0, 2600, 1, Vector2(-2, -1), Vector2(12, 12.01), Vector2(0.05, 0.16), 23],
	[16.0, 2600, 0, Vector2(12, 12.01), Vector2(28, 44), Vector2(0.05, 0.16), 23],
]
## For the setting: how much of it there is, and how far off it goes, as shares of all that.
const DETAIL := [Vector2(0.45, 0.55), Vector2(0.72, 0.78), Vector2(1, 1)]
const OVER := Vector2(304, 272) # how far it goes either side of the middle: a bit past RCYard.EDGE

static func build(arena: RCArena, ground_look: ShaderMaterial, heights: PackedFloat32Array, across: int) -> void:
	if not ground_look.get_shader_parameter("lush"): # a map built before there was any
		return
	var tops := ImageTexture.create_from_image(Image.create_from_data(across, across, false, Image.FORMAT_RF, heights.to_byte_array()))
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	for carpet: Array in CARPETS:
		var look := _look("res://maps/grass.gdshader", ground_look, tops)
		_lay(arena, dice, heights, across, [look], _clump(dice, carpet[2], carpet[3], carpet[4]), carpet[0], carpet[1], carpet[5], carpet[6])
	for carpet: Array in STONES:
		dice.seed = carpet[6]
		var look := _look("res://maps/stones.gdshader", ground_look, tops)
		look.set_shader_parameter("stone", load("res://rocks/rock_color.png"))
		look.set_shader_parameter("bumps", load("res://rocks/rock_normal.png"))
		look.set_shader_parameter("sizes", carpet[5])
		look.set_shader_parameter("close", carpet[3].x < 30.0)
		var mesh := _stone(carpet[2])
		if carpet[4].x > 60.0 or carpet[5].y < 0.5: # those too far off or too small have no shade
			_lay(arena, dice, heights, across, [look], mesh, carpet[0], carpet[1], carpet[3], carpet[4])
			continue
		_shade(mesh)
		var shade := _look("res://maps/stones_shade.gdshader", ground_look, tops)
		shade.set_shader_parameter("sizes", carpet[5])
		var sun := Basis.from_euler(RCArena.SUN * PI / 180.0).z # towards it
		shade.set_shader_parameter("sunward", Vector2(sun.x, sun.z).normalized())
		_lay(arena, dice, heights, across, [look, shade], mesh, carpet[0], carpet[1], carpet[3], carpet[4])

## How thick and how far it's laid: 0 to 2.
static func set_detail(arena: RCArena, level: int) -> void:
	var share: Vector2 = DETAIL[level]
	for node: Node in arena.get_tree().get_nodes_in_group("carpet"):
		if node.get_parent() != arena:
			continue
		var many := (node as MultiMeshInstance3D).multimesh
		var comes: Vector2 = many.get_meta("comes") * (share.y if many.get_meta("comes").x > 0.0 else 1.0)
		var goes: Vector2 = many.get_meta("goes") * share.y
		if many.visible_instance_count != int(many.instance_count * share.x): # once for all its tiles
			many.visible_instance_count = int(many.instance_count * share.x)
			for i in many.mesh.get_surface_count():
				(many.mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("comes", comes)
				(many.mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("goes", goes)
		var reach: float = node.get_meta("reach")
		node.visibility_range_end = goes.y + reach
		node.visibility_range_begin = maxf(comes.x - 12.0 - reach, 0.0)

static func _look(shader: String, ground_look: ShaderMaterial, tops: Texture2D) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = load(shader)
	look.set_shader_parameter("heights", tops)
	for same: String in ["noise", "cover", "baked", "kinds", "patterns", "middle", "size"]:
		look.set_shader_parameter(same, ground_look.get_shader_parameter(same))
	return look

# One carpet: `count` of the mesh to a tile, `wide` metres across.
static func _lay(arena: RCArena, dice: RandomNumberGenerator, heights: PackedFloat32Array, across: int, looks: Array, mesh: ArrayMesh, wide: float, count: int, comes: Vector2, goes: Vector2) -> void:
	for i in looks.size():
		looks[i].set_shader_parameter("comes", comes)
		looks[i].set_shader_parameter("goes", goes)
		mesh.surface_set_material(i, looks[i])
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	many.set_meta("goes", goes)
	many.set_meta("comes", comes)
	var rows := ceili(sqrt(count))
	var order := range(count) # mixed up, so leaving the last ones out thins it evenly
	for i in range(count - 1, 0, -1):
		var other := dice.randi() % (i + 1)
		var was: int = order[i]
		order[i] = order[other]
		order[other] = was
	for i in count: # evenly, but not in rows
		var spot := Vector2(i % rows + dice.randf(), i * rows / count + dice.randf()) / rows - Vector2.ONE * 0.5
		var turned := Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * dice.randf_range(0.85, 1.2))
		many.set_instance_transform(order[i], Transform3D(turned, Vector3(spot.x, 0, spot.y) * wide))
	for j in range(-ceili(OVER.y / wide), ceili(OVER.y / wide)):
		for i in range(-ceili(OVER.x / wide), ceili(OVER.x / wide)):
			var corner := Vector2(i, j) * wide
			var low := INF
			var high := -INF
			for z in range(0, int(wide) + 1, 2):
				for x in range(0, int(wide) + 1, 2):
					var here := heights[(int(corner.y) + z + across / 2) * across + int(corner.x) + x + across / 2]
					low = minf(low, here)
					high = maxf(high, here)
			if high < RCRiver.WATER + 0.5:
				continue
			var node := MultiMeshInstance3D.new()
			node.multimesh = many
			node.transform = Transform3D(Basis(Vector3.UP, (dice.randi() % 4) * PI / 2.0), Vector3(corner.x + wide / 2.0, 0, corner.y + wide / 2.0))
			node.custom_aabb = AABB(Vector3(-wide / 2.0 - 1.0, low - 1.0, -wide / 2.0 - 1.0), Vector3(wide + 2.0, high - low + 4.0, wide + 2.0))
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			# This goes by the middle of the tile, up and down too, and the shader by each clump, on the level.
			node.set_meta("reach", wide * 0.71 + (high - low) / 2.0)
			node.visibility_range_end = goes.y + wide * 0.71 + (high - low) / 2.0
			node.visibility_range_begin = maxf(comes.x - 12.0 - wide * 0.71, 0.0) # the shaders vary it by up to 12 m
			node.add_to_group("carpet")
			arena.add_child(node)

# A stone about 1 m across: a ball with pieces struck off it, its edges worn. Whatever `fine` is, they're the same pieces.
static func _stone(fine: int) -> ArrayMesh:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var points: Array[Vector3] = []
	for p: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		points.append(p.normalized())
	var faces: Array = [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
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
	for f in range(0, faces.size(), 3):
		var n := (shaped[faces[f + 1]] - shaped[faces[f]]).cross(shaped[faces[f + 2]] - shaped[faces[f]])
		if n.dot(shaped[faces[f]]) < 0.0:
			n = -n
		else: # Godot sees a face from the side its corners go round clockwise
			var swap: int = faces[f + 1]
			faces[f + 1] = faces[f + 2]
			faces[f + 2] = swap
		for e in 3:
			normals[faces[f + e]] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shaped
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(faces)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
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
