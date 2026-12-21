extends SceneTree
## Builds the canyon the river map is played on, from a World Machine heightmap (raw 16 bit, SOURCE_SIZE across) and its rock
## mask, white where it's rock: how high it is, in RCRiver.HEIGHTS, and what it looks like, in RCRiver.LAND, with the sun's
## light and shade already worked out.
##   godot --headless --path . -s tools/build_canyon.gd -- heights.r16 rockmask.png [metres tall] [water level, 0 to 100] [smoothness, 0 to 20]
## "Update map.bat" runs it, asking for the last three.

const SOURCE_SIZE := 2048
const PIECE := 64 # points across each of the squares it's drawn in
const SIZE := 1024 # points across, a metre apart: the map, and a border past its invisible walls
var tall := 110.0 # metres from the heightmap's black to its white
var waterline := 0.20 # how far up the heightmap the river's surface is
const DEEPEST := 2.0 # the river's bed is never further down than this, so you can drive through
const SOFTEN := 3 # times over that everything's spread a little, cliffs too
const BORDER := 60.0 # over this far from the edge, it straightens out to meet the coarser mountains outside

var smoothness := 10.0 # how much the lumps are taken out of ground that's for driving on. The cliffs keep theirs

var _heights := PackedFloat32Array()
var _loose := PackedFloat32Array() # how freely each point is smoothed, 0 to 1
var _rows: Array[PackedFloat32Array] = []
var _shades := PackedFloat32Array()
var _highest := 0.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 2:
		tall = args[2].to_float()
	if args.size() > 3:
		waterline = args[3].to_float() / 100.0
	if args.size() > 4:
		smoothness = args[4].to_float()
	if smoothness < 0.0 or smoothness > 20.0:
		_stop("The smoothness has to be from 0 to 20.")
		return
	if tall < 10.0 or tall > 400.0 or waterline < 0.0 or waterline > 0.9:
		_stop("The height has to be from 10 to 400, and the water level from 0 to 90.")
		return
	var raw := FileAccess.get_file_as_bytes(args[0])
	var mask := Image.load_from_file(args[1])
	if raw.size() != SOURCE_SIZE * SOURCE_SIZE * 2 or not mask or mask.get_width() != SOURCE_SIZE or mask.get_height() != SOURCE_SIZE:
		_stop("The heightmap and the rock mask both have to be %d x %d, and the heightmap raw 16 bit." % [SOURCE_SIZE, SOURCE_SIZE])
		return
	mask.convert(Image.FORMAT_L8)
	mask.shrink_x2()
	_heights.resize(SIZE * SIZE)
	for j in SIZE:
		for i in SIZE:
			var at := (j * 2 * SOURCE_SIZE + i * 2) * 2
			var under := at + SOURCE_SIZE * 2
			var sum := raw.decode_u16(at) + raw.decode_u16(at + 2) + raw.decode_u16(under) + raw.decode_u16(under + 2)
			var above := (sum / (4.0 * 65535.0) - waterline) * tall
			if above < 0.0:
				above = -DEEPEST * (1.0 - exp(above / DEEPEST))
			_heights[j * SIZE + i] = RCRiver.WATER + above

	_loose.resize(SIZE * SIZE)
	_loose.fill(1.0)
	for i in SOFTEN: # a cliff that drops within one metre has an edge like a saw, so it gets two or three to do it in
		_spread()
	_smooth_ground()
	for j in SIZE: # straighten its edge
		for i in SIZE:
			var x := i - SIZE / 2.0
			var z := j - SIZE / 2.0
			var inside := RCRiver.GROUND_END - maxf(absf(x), absf(z))
			if inside < BORDER:
				_loose[j * SIZE + i] = lerpf(_coarse(x, z), _heights[j * SIZE + i], smoothstep(0.0, BORDER, inside))
			else:
				_loose[j * SIZE + i] = _heights[j * SIZE + i]
	_heights = _loose.duplicate()
	var file := FileAccess.open(RCRiver.HEIGHTS, FileAccess.WRITE)
	file.store_buffer(_heights.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
	file.close()

	var material := _look(mask)
	var land := Node3D.new()
	land.name = "Canyon"
	for j in SIZE / PIECE:
		for i in SIZE / PIECE:
			var piece := MeshInstance3D.new()
			piece.name = "Ground_%d_%d" % [i, j]
			piece.mesh = _piece(i * PIECE, j * PIECE)
			piece.mesh.surface_set_material(0, material)
			piece.position = Vector3(i * PIECE - SIZE / 2.0, 0, j * PIECE - SIZE / 2.0)
			piece.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			land.add_child(piece)
			piece.owner = land
	var scene := PackedScene.new()
	scene.pack(land)
	print("CANYON at the bases ", _heights[(SIZE / 2 - 5) * SIZE + SIZE / 2 - 280], " ", _heights[(SIZE / 2 - 5) * SIZE + SIZE / 2 + 280])
	print("CANYON scene ", error_string(ResourceSaver.save(scene, RCRiver.LAND, ResourceSaver.FLAG_COMPRESS)))
	land.free()
	quit()

## A square of the ground, with coarser versions of itself for further off. Godot changes to one when you couldn't tell by a
## pixel, so flat ground gets simple quickly and cliffs stay as they are. A skirt hangs from its edge to hide the joins.
func _piece(left: int, top: int) -> ArrayMesh:
	var row := PIECE + 1
	var points := PackedVector3Array()
	for j in row:
		for i in row:
			points.append(Vector3(i, _height(left + i, top + j), j))
	var edges: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for k in row:
		edges[0].append(k)
		edges[1].append(PIECE * row + k)
		edges[2].append(k * row)
		edges[3].append(k * row + PIECE)
	var orders := {}
	var full := PackedInt32Array()
	var worst := 0.0
	for step: int in [1, 2, 4, 8, 16]:
		var order := PackedInt32Array()
		for j in range(0, PIECE, step):
			for i in range(0, PIECE, step):
				var k := j * row + i
				var under := k + step * row
				# Cut in half along the cliff, not across it, or its edge comes out as a saw.
				if absf(points[k].y - points[under + step].y) < absf(points[k + step].y - points[under].y):
					order.append_array([k, k + step, under + step, k, under + step, under])
				else:
					order.append_array([k, k + step, under, k + step, under + step, under])
		for edge in 4: # the hanging points come after the others, an edge at a time
			var hung := row * row + edge * row
			for k in range(0, PIECE, step):
				var a := edges[edge][k]
				var b := edges[edge][k + step]
				var c := hung + k
				var d := hung + k + step
				order.append_array([a, b, c, b, d, c, a, c, b, b, c, d]) # seen from both sides
		if step == 1:
			full = order
			continue
		var off := PackedFloat32Array() # how far out it is, point by point
		for j in PIECE:
			for i in PIECE:
				var x := i / step * step
				var z := j / step * step
				var s := float(i - x) / step
				var t := float(j - z) / step
				var near := lerpf(lerpf(points[z * row + x].y, points[z * row + x + step].y, s),
					lerpf(points[(z + step) * row + x].y, points[(z + step) * row + x + step].y, s), t)
				off.append(absf(near - points[j * row + i].y))
		off.sort()
		worst = maxf(off[int(off.size() * 0.995)], worst + 0.01) # they have to go up
		orders[worst] = order
	for edge in edges:
		for k in edge:
			points.append(points[k] + Vector3.DOWN * minf(worst + 0.5, 12.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = full
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], orders)
	return mesh

func _height(i: int, j: int) -> float:
	return _heights[mini(j, SIZE - 1) * SIZE + mini(i, SIZE - 1)]

# --- What it looks like ---

## The ground's material, with the two pictures of the map it goes by: which way the land faces and where the sun gets to,
## and what's where.
func _look(mask: Image) -> ShaderMaterial:
	var real := _heights
	_loose.fill(1.0)
	for i in 2:
		_spread()
	var soft := _heights # for how steep it is, without a jagged edge
	_heights = real
	var kinds := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	for j in SIZE:
		for i in SIZE:
			var patch := noise.get_noise_2d(i - SIZE / 2.0, j - SIZE / 2.0)
			var sand := 1.0 - smoothstep(0.8, 2.2, _heights[j * SIZE + i] - RCRiver.WATER + patch * 1.5)
			var across := soft[j * SIZE + mini(i + 1, SIZE - 1)] - soft[j * SIZE + maxi(i - 1, 0)]
			var along := soft[mini(j + 1, SIZE - 1) * SIZE + i] - soft[maxi(j - 1, 0) * SIZE + i]
			kinds.set_pixel(i, j, Color(mask.get_pixel(i, j).r, sand, clampf(patch + 0.5, 0.0, 1.0), Vector3(across, 2.0, along).normalized().y))
	kinds.generate_mipmaps()

	_shades = _by_rows(_shade_row)
	_loose.fill(1.0)
	for i in 6: # the lie of the land over a couple of metres, so light runs smoothly along a cliff
		_spread()
	var lie := _heights
	for i in 90:
		_spread()
	var around := _heights
	_heights = real
	var baked := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBAF)
	for j in SIZE:
		for i in SIZE:
			var k := j * SIZE + i
			var across := lie[j * SIZE + mini(i + 1, SIZE - 1)] - lie[j * SIZE + maxi(i - 1, 0)]
			var along := lie[mini(j + 1, SIZE - 1) * SIZE + i] - lie[maxi(j - 1, 0) * SIZE + i]
			var facing := Vector3(-across, 2.0, -along).normalized()
			var open := clampf(1.0 - (around[k] - real[k]) * 0.10, 0.35, 1.0) # darker at the foot of something
			baked.set_pixel(i, j, Color(facing.x, facing.z, _shades[k], open))
	baked.convert(Image.FORMAT_RGBAH)
	baked.generate_mipmaps()

	var material := ShaderMaterial.new()
	material.shader = load("res://maps/canyon.gdshader")
	material.set_shader_parameter("grass_look", load("res://maps/textures/grass_look.webp"))
	material.set_shader_parameter("grass_bumps", load("res://maps/textures/grass_bumps.webp"))
	material.set_shader_parameter("rock_look", load("res://maps/textures/rock_look.webp"))
	material.set_shader_parameter("rock_bumps", load("res://maps/textures/rock_bumps.webp"))
	material.set_shader_parameter("noise", load("res://maps/textures/ground_noise.png"))
	for ground: String in ["gravel", "rubble"]:
		material.set_shader_parameter(ground + "_look", load("res://maps/textures/%s_look.webp" % ground))
		material.set_shader_parameter(ground + "_bumps", load("res://maps/textures/%s_bumps.webp" % ground))
	material.set_shader_parameter("cover", ImageTexture.create_from_image(_cover(soft, around)))
	material.set_shader_parameter("baked", ImageTexture.create_from_image(baked))
	material.set_shader_parameter("kinds", ImageTexture.create_from_image(kinds))
	material.set_shader_parameter("middle", Vector2(RCRiver.PLACE.x, RCRiver.PLACE.z))
	material.set_shader_parameter("size", float(SIZE))
	return material

## Where the grass is worn away: bare dirt, rubble, how far it is to the nearest track, up to TRACK_REACH, and how worn that is.
func _cover(soft: PackedFloat32Array, around: PackedFloat32Array) -> Image:
	var tracks := PackedFloat32Array()
	tracks.resize(SIZE * SIZE)
	tracks.fill(TRACK_REACH)
	var worn := {}
	for route in 2: # the second keeps well away from the first
		_track(soft, tracks, worn)
	var patches := FastNoiseLite.new()
	patches.frequency = 0.018
	patches.fractal_octaves = 5
	var cover := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for j in SIZE:
		for i in SIZE:
			var k := j * SIZE + i
			var across := soft[j * SIZE + mini(i + 1, SIZE - 1)] - soft[j * SIZE + maxi(i - 1, 0)]
			var along := soft[mini(j + 1, SIZE - 1) * SIZE + i] - soft[maxi(j - 1, 0) * SIZE + i]
			var steep := Vector2(across, along).length() / 2.0
			var patch := patches.get_noise_2d(i, j)
			var foot := smoothstep(0.35, 2.2, around[k] - _heights[k] + patch * 1.2) # something tall stands over it
			var shore := 1.0 - smoothstep(1.0, 4.0, _heights[k] - RCRiver.WATER + patch * 3.0)
			var dirt := maxf(smoothstep(0.0, 0.60, patch + smoothstep(0.2, 0.6, steep) * 0.35) * 0.85, maxf(foot * 0.85, shore * 0.8))
			cover.set_pixel(i, j, Color(dirt, foot * (0.62 + patch * 0.6), tracks[k] / TRACK_REACH, smoothstep(-0.35, 0.25, patches.get_noise_2d(i * 0.8 + 3000.0, j * 0.8)) * 0.3 + 0.7))
	cover.generate_mipmaps()
	return cover

const TRACK_REACH := 12.0 # metres
const STRIDE := 4 # metres between the points a track is planned over

## Finds the easiest way from one base to the other, and marks how far everything is from it.
func _track(soft: PackedFloat32Array, tracks: PackedFloat32Array, worn: Dictionary) -> void:
	var across := SIZE / STRIDE
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, across, across)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	var edge := int((SIZE / 2.0 - RCRiver.EXTENT + 30.0) / STRIDE) # inside the invisible walls
	grid.fill_solid_region(grid.region)
	for j in range(edge, across - edge):
		for i in range(edge, across - edge):
			grid.set_point_solid(Vector2i(i, j), false)
			var k := (j * SIZE + i) * STRIDE
			var steep := 0.0
			for step: int in [1, SIZE, SIZE + 1, SIZE - 1]: # the worst of the ground round it
				steep = maxf(steep, absf(soft[k + step * STRIDE] - soft[k - step * STRIDE]) / (STRIDE * 2.0))
			var weight := 1.0 + pow(steep / 0.16, 2.0) * 1.5
			if _heights[k] < RCRiver.WATER + 0.3:
				weight += 1.5
			grid.set_point_weight_scale(Vector2i(i, j), minf(weight, 200.0) + worn.get(Vector2i(i, j), 0.0))
	var middle := SIZE / 2.0
	var ends: Array[Vector2i] = []
	for side in 2:
		ends.append(Vector2i(((Vector2([-280.0, 280.0][side], -5.0) + Vector2.ONE * middle) / STRIDE).round()))
	var path := PackedVector2Array(Array(grid.get_id_path(ends[0], ends[1])).map(func(id: Vector2i) -> Vector2: return Vector2(id * STRIDE)))
	if path.is_empty():
		print("CANYON has no way for a track")
		return
	for at in path:
		var id := Vector2i(at) / STRIDE
		if at.distance_to(Vector2(ends[0] * STRIDE)) < 60.0 or at.distance_to(Vector2(ends[1] * STRIDE)) < 60.0:
			continue
		for y in range(-20, 21):
			for x in range(-20, 21):
				worn[id + Vector2i(x, y)] = 25.0
	for i in 12: # round its corners off
		var was := path.duplicate()
		for k in range(1, path.size() - 1):
			path[k] = (was[k - 1] + was[k] * 2.0 + was[k + 1]) / 4.0
	var bends := FastNoiseLite.new() # and have it wander, where there's room to
	bends.frequency = 0.022
	bends.fractal_octaves = 2
	var straight := path.duplicate()
	for k in range(2, path.size() - 2):
		var side := (straight[k + 2] - straight[k - 2]).normalized().orthogonal()
		var ending := minf(minf(k, path.size() - 1 - k) / 8.0, 1.0)
		var aside := bends.get_noise_2dv(straight[k]) * 22.0 * ending
		while absf(aside) > 0.5 and _roughest(soft, straight[k], straight[k] + side * aside * 1.4) > 0.30:
			aside *= 0.7
		path[k] = straight[k] + side * aside
	for i in 3:
		var was := path.duplicate()
		for k in range(1, path.size() - 1):
			path[k] = (was[k - 1] + was[k] * 2.0 + was[k + 1]) / 4.0
	var reach := int(TRACK_REACH)
	for k in path.size() - 1:
		var from := path[k]
		var to := path[k + 1]
		for y in range(int(minf(from.y, to.y)) - reach, int(maxf(from.y, to.y)) + reach + 1):
			for x in range(int(minf(from.x, to.x)) - reach, int(maxf(from.x, to.x)) + reach + 1):
				if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
					var at := Vector2(x, y)
					var far := at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to))
					tracks[y * SIZE + x] = minf(tracks[y * SIZE + x], far)
	print("CANYON track %.0f m, steepest %.1f degrees" % [_length(path), _steepest(path)])

## The steepest it gets on the way from one point to another.
func _roughest(soft: PackedFloat32Array, from: Vector2, to: Vector2) -> float:
	var worst := 0.0
	var steps := int(from.distance_to(to)) + 1
	for s in steps + 1:
		var at := from.lerp(to, float(s) / steps)
		var k := clampi(int(at.y), 1, SIZE - 2) * SIZE + clampi(int(at.x), 1, SIZE - 2)
		worst = maxf(worst, Vector2(soft[k + 1] - soft[k - 1], soft[k + SIZE] - soft[k - SIZE]).length() / 2.0)
	return worst

func _length(path: PackedVector2Array) -> float:
	var all := 0.0
	for k in path.size() - 1:
		all += path[k].distance_to(path[k + 1])
	return all

func _steepest(path: PackedVector2Array) -> float:
	var worst := 0.0
	for k in path.size() - 3:
		var a := _heights[int(path[k].y) * SIZE + int(path[k].x)]
		var b := _heights[int(path[k + 3].y) * SIZE + int(path[k + 3].x)]
		worst = maxf(worst, absf(a - b) / maxf(path[k].distance_to(path[k + 3]), 1.0))
	return rad_to_deg(atan(worst))

## How high up the shade reaches at each point: anything above that is in the sun. It works for a sheer cliff too, all the way
## up it, and for anything in the air.
func _shade_row(j: int) -> void:
	var sun := Basis.from_euler(RCArena.SUN * PI / 180.0).z # towards it
	var level := Vector2(sun.x, sun.z)
	var rise := sun.y / level.length()
	level = level.normalized()
	var row := PackedFloat32Array()
	row.resize(SIZE)
	for i in SIZE:
		var shade := -100.0
		var far := 1.0
		while far * rise < _highest - shade and far < 400.0:
			var x := i + level.x * far
			var z := j + level.y * far
			if x < 0.0 or z < 0.0 or x >= SIZE - 1 or z >= SIZE - 1:
				break
			var a := int(z) * SIZE + int(x)
			var s := x - int(x)
			var height := lerpf(lerpf(_heights[a], _heights[a + 1], s), lerpf(_heights[a + SIZE], _heights[a + SIZE + 1], s), z - int(z))
			shade = maxf(shade, height - far * rise)
			far += 1.0 if far < 30.0 else 2.0
		row[i] = shade
	_rows[j] = row

func _by_rows(what: Callable) -> PackedFloat32Array:
	_rows.resize(SIZE)
	_highest = Array(_heights).max()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(what, SIZE, -1, true))
	var all := PackedFloat32Array()
	for row in _rows:
		all.append_array(row)
	return all

func _stop(why: String) -> void:
	print("CANYON not changed. ", why)
	quit(1)

const GENTLE := 22.0 # degrees: ground up to this steep is smoothed all the way
const CLIFF := 38.0 # and from this steep on not at all

## Takes the lumps out of the ground robots drive on. Height spreads between neighbours, which wears bumps down but leaves
## an even slope as it is. Steep ground stays put, and what's next to it runs up to meet it, so there's no ledge at its foot.
func _smooth_ground() -> void:
	if smoothness <= 0.0:
		return
	var rough := _heights
	_loose.resize(SIZE * SIZE)
	_loose.fill(1.0)
	for i in 19: # how steep it is overall, whatever the lumps: over about 3 m
		_spread()
	var loose := PackedFloat32Array()
	loose.resize(SIZE * SIZE)
	for j in SIZE:
		for i in SIZE:
			var across := _heights[j * SIZE + mini(i + 1, SIZE - 1)] - _heights[j * SIZE + maxi(i - 1, 0)]
			var along := _heights[mini(j + 1, SIZE - 1) * SIZE + i] - _heights[maxi(j - 1, 0) * SIZE + i]
			loose[j * SIZE + i] = 1.0 - smoothstep(GENTLE, CLIFF, rad_to_deg(atan(Vector2(across, along).length() / 2.0)))
	_loose = loose
	_heights = rough
	for i in int(smoothness * 10.0):
		_spread()

func _spread() -> void:
	_heights = _by_rows(_spread_row)

func _spread_row(j: int) -> void:
	var row := PackedFloat32Array()
	row.resize(SIZE)
	var at := j * SIZE
	var up := at - SIZE if j > 0 else at
	var down := at + SIZE if j < SIZE - 1 else at
	for i in SIZE:
		var here := _heights[at + i]
		var free := _loose[at + i]
		var left := at + i - 1 if i > 0 else at + i
		var right := at + i + 1 if i < SIZE - 1 else at + i
		row[i] = here + 0.24 * free * (_heights[left] + _heights[right] + _heights[up + i] + _heights[down + i] - here * 4.0)
	_rows[j] = row

## The ground as the mountains outside see it: straight lines between points as far apart as theirs (RCRiver._far).
func _coarse(x: float, z: float) -> float:
	var far := RCRiver.GROUND_END / 8.0
	var i := floorf(x / far)
	var j := floorf(z / far)
	var s := x / far - i
	var t := z / far - j
	return lerpf(lerpf(_corner(i, j, far), _corner(i + 1, j, far), s), lerpf(_corner(i, j + 1, far), _corner(i + 1, j + 1, far), s), t)

func _corner(i: float, j: float, far: float) -> float:
	var x := clampi(int(i * far + SIZE / 2.0), 0, SIZE - 1)
	var z := clampi(int(j * far + SIZE / 2.0), 0, SIZE - 1)
	return _heights[z * SIZE + x]
