extends SceneTree
## Builds the canyon the river map is played on, from a World Machine heightmap (raw 16 bit, SOURCE_SIZE across) and its rock
## mask, white where it's rock: how high it is, in RCRiver.HEIGHTS, its boulders, in RCRiver.ROCKS, and what it looks like, in RCRiver.LAND, with the sun's
## light and shade already worked out.
##   godot --headless --path . -s tools/build_canyon.gd -- heights.r16 rockmask.png [metres tall] [water level, 0 to 100] [smoothness, 0 to 20] [which map: river or yard]
## "Update map.bat" runs it, asking for the last three.
## It also works out how high the bridges' roads are (build/bridges.gd) and shapes the ground to meet them. What the rest goes by,
## such as where the boulders and tracks are, is the ground as it was before that, so moving a bridge doesn't move them.

const SOURCE_SIZE := 2048
const PIECE := 64 # points across each of the squares it's drawn in
const SIZE := 1024 # points across, a metre apart: the map, and a border past its invisible walls
var tall := 110.0 # metres from the heightmap's black to its white
var waterline := 0.20 # how far up the heightmap the river's surface is
const DEEPEST := 6.0 # metres: the river's bed is never further down than this. Robots float (RCRobot.FLOAT_DEPTH)
const SOFTEN := 3 # times over that everything's spread a little, cliffs too
const BORDER := 60.0 # over this far from the edge, it straightens out to meet the coarser mountains outside

var smoothness := 10.0 # how much the lumps are taken out of ground that's for driving on. The cliffs keep theirs

var _heights := PackedFloat32Array()
var _loose := PackedFloat32Array() # how freely each point is smoothed, 0 to 1
var _rows: Array[PackedFloat32Array] = []
var _shades := PackedFloat32Array()
var _highest := 0.0
var _bare := PackedFloat32Array() # how high it was before the bridges
var _met := PackedFloat32Array() # how much of each point is their doing, 0 to 1
var _roads: Array[RCBridges.Road] = []

const FINE := 2048 # points across the pictures of the whole ground
const HIDER := 8 # metres between the points of what hides things behind the cliffs

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 5: # which of RCRiver.SITES
		RCRiver.use(args[5])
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
	if RCRiver.site == "yard":
		_dig()
	_meet_bridges()
	var file := FileAccess.open(RCRiver.HEIGHTS, FileAccess.WRITE)
	file.store_buffer(_heights.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
	file.close()

	var material := _look(mask)
	var shaped := _heights
	_heights = _bare
	_strew_rocks()
	_heights = shaped
	_clear_roads()
	if RCRiver.site == "yard":
		_grow()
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
	var hider := OccluderInstance3D.new()
	hider.name = "Hider"
	hider.occluder = _hider()
	hider.position = Vector3(-SIZE / 2.0, 0, -SIZE / 2.0)
	land.add_child(hider) # after the ground: RCRiver looks for that first
	hider.owner = land
	var water := _water(material)
	land.add_child(water)
	water.owner = land
	var scene := PackedScene.new()
	scene.pack(land)
	print("CANYON at the bases ", _ground_at(Vector2(-RCRiver.BASE.x, RCRiver.BASE.y)), " ", _ground_at(RCRiver.BASE))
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

## A coarse copy of the ground, never above it, for working out what's behind the cliffs and needn't be drawn.
func _hider() -> ArrayOccluder3D:
	var row := SIZE / HIDER + 1
	var points := PackedVector3Array()
	var order := PackedInt32Array()
	for j in row:
		for i in row:
			var lowest := INF # of everything in the squares round it
			for z in range(maxi(j - 1, 0) * HIDER, mini((j + 1) * HIDER, SIZE - 1) + 1):
				for x in range(maxi(i - 1, 0) * HIDER, mini((i + 1) * HIDER, SIZE - 1) + 1):
					lowest = minf(lowest, _heights[z * SIZE + x])
			points.append(Vector3(i * HIDER, lowest - 0.5, j * HIDER))
	for j in row - 1:
		for i in row - 1:
			var k := j * row + i
			order.append_array([k, k + 1, k + row, k + 1, k + row + 1, k + row])
	var hider := ArrayOccluder3D.new()
	hider.set_arrays(points, order)
	return hider

func _height(i: int, j: int) -> float:
	return _heights[mini(j, SIZE - 1) * SIZE + mini(i, SIZE - 1)]

# --- The bridges ---

## Works out how high each bridge's road is, and shapes the ground to meet it.
func _meet_bridges() -> void:
	_bare = _heights.duplicate()
	_met.resize(SIZE * SIZE)
	var found := RCBridges.survey(_bare_at)
	var file := FileAccess.open(RCBridges.kept_in(), FileAccess.WRITE)
	file.store_string(JSON.stringify(found))
	file.close()
	_roads = RCBridges.roads(JSON.parse_string(JSON.stringify(found))) # as the game will read them
	for road in _roads:
		var area := Rect2(road.flat(0.0), Vector2.ZERO)
		for k in 21:
			area = area.expand(road.flat(road.long * k / 20.0))
		area = area.grow(48.0)
		for j in range(maxi(int(area.position.y + SIZE / 2.0), 0), mini(int(area.end.y + SIZE / 2.0), SIZE)):
			for i in range(maxi(int(area.position.x + SIZE / 2.0), 0), mini(int(area.end.x + SIZE / 2.0), SIZE)):
				var k := j * SIZE + i
				var now := RCBridges.shaped(road, Vector2(i - SIZE / 2.0, j - SIZE / 2.0), _heights[k])
				_heights[k] = now.x
				_met[k] = maxf(_met[k], now.y)
		print("CANYON bridge %.0f m, ends %.1f and %.1f high, climbing %.2f and %.2f, middle lifted %.1f" % [road.long, road.ends[0], road.ends[1], road.grades[0], road.grades[1], road.lift])

func _bare_at(x: float, z: float) -> float:
	var i := clampf(x + SIZE / 2.0, 0.0, SIZE - 1.001)
	var j := clampf(z + SIZE / 2.0, 0.0, SIZE - 1.001)
	var k := int(j) * SIZE + int(i)
	return lerpf(lerpf(_bare[k], _bare[k + 1], i - int(i)), lerpf(_bare[k + SIZE], _bare[k + SIZE + 1], i - int(i)), j - int(j))

## The tracks up to the ship's ramps, and the bare earth at the foot of them.
func _approaches(cover: Image, tracks: PackedFloat32Array, patches: FastNoiseLite) -> void:
	for one: Array in RCYard.APPROACHES:
		for side: float in [-1, 1]:
			_mark(tracks, _rounded(_on_side(one, side)))
	for j in SIZE:
		for i in SIZE:
			var at := Vector2(absf(i - SIZE / 2.0), j - SIZE / 2.0)
			if at.x < 90.0 or at.x > 229.0 or absf(at.y) > 60.0:
				continue
			var off := at.distance_to(Geometry2D.get_closest_point_to_segment(at, RCYard.RAMP_FEET[0], RCYard.RAMP_FEET[1])) + patches.get_noise_2d(i, j) * 5.0
			var was := cover.get_pixel(i, j)
			was.r = maxf(was.r, 1.0 - smoothstep(6.0, 13.0, off))
			was.b = tracks[j * SIZE + i] / TRACK_REACH
			cover.set_pixel(i, j, was)

func _on_approach(spot: Vector2) -> bool:
	var at := Vector2(absf(spot.x), spot.y)
	for one: Array in RCYard.APPROACHES:
		for k in one.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, one[k], one[k + 1])) < 6.0:
				return true
	return false

## Bare earth where robots come on and off the bridges, thinning out into the grass.
func _wear_approaches(cover: Image, patches: FastNoiseLite) -> void:
	for road in _roads:
		for e in 2:
			var end := road.flat(0.0 if e == 0 else road.long)
			for j in range(maxi(int(end.y + SIZE / 2.0) - 40, 0), mini(int(end.y + SIZE / 2.0) + 40, SIZE)):
				for i in range(maxi(int(end.x + SIZE / 2.0) - 40, 0), mini(int(end.x + SIZE / 2.0) + 40, SIZE)):
					var near := road.nearest(Vector2(i - SIZE / 2.0, j - SIZE / 2.0))
					var inward := near.x if e == 0 else road.long - near.x
					var patch := patches.get_noise_2d(i * 2.0, j * 2.0) * 7.0
					var worn := smoothstep(-26.0, -3.0, inward + patch) * (1.0 - smoothstep(4.0, 12.0, absf(near.y) + patch)) * (1.0 - smoothstep(BRIDGE_WEAR, BRIDGE_WEAR + 8.0, inward))
					var was := cover.get_pixel(i, j)
					was.r = maxf(was.r, worn * 0.8)
					cover.set_pixel(i, j, was)

const BRIDGE_WEAR := 6.0 # metres in from a bridge's end

# --- The yard's roads and banks ---

func _on_side(points: Array, side: float) -> PackedVector2Array:
	var road := PackedVector2Array()
	for at: Vector2 in points:
		road.append(Vector2(at.x * side, at.y))
	return road

## One of RCYard.roads(), in points of the map, with its corners rounded off.
func _rounded(points: PackedVector2Array) -> PackedVector2Array:
	var road := PackedVector2Array()
	for at in points:
		road.append(at + Vector2.ONE * SIZE / 2.0)
	for i in 3:
		var bent := PackedVector2Array([road[0]])
		for k in road.size() - 1:
			bent.append_array([road[k].lerp(road[k + 1], 0.25), road[k].lerp(road[k + 1], 0.75)])
		bent.append(road[-1])
		road = bent
	return road

const HIGH_END := Rect2(-122, -242, 44, 40) # by the high bridge's left end, where digging would tip the bridge: the road just lies on the ground

## Digs the yard's roads into the ground, with banks in places beside them, and makes the rest roll a little. What stands there
## stands on the level, and so do the bases and the foot of the ship's ramps.
func _dig() -> void:
	var far := PackedFloat32Array()
	far.resize(SIZE * SIZE)
	far.fill(34.0)
	for side: float in [-1, 1]:
		for one in RCYard.roads(side, true):
			_mark(far, _rounded(one), 34)
	_note_roads()
	var hills := FastNoiseLite.new()
	hills.seed = 31
	hills.frequency = 0.022
	hills.fractal_octaves = 2
	var lumps := FastNoiseLite.new()
	lumps.seed = 32
	lumps.frequency = 0.07
	lumps.fractal_octaves = 3
	var still: Array[Rect2] = [RCYard.CLEAR[0].grow_individual(0, 0, 8, 0), Rect2(RCRiver.BASE.x - 13.0, RCRiver.BASE.y - 30.0, 26, 60), Rect2(RCArena.REACTOR.x - 14.0, RCArena.REACTOR.y - 14.0, 28, 28), RCYard.CLEAR[2], Rect2(52, 51, 50, 46), Rect2(78, 138, 40, 40), Rect2(123, -112, 32, 36)] # the last two: the low bridge's ends, and the scrap at the shelf's foot
	for j in range(40, SIZE - 40):
		for i in range(40, SIZE - 40):
			var k := j * SIZE + i
			var spot := Vector2(i, j) - Vector2.ONE * SIZE / 2.0
			var at := Vector2(absf(spot.x), spot.y)
			if at.x > 387.0 or absf(at.y) > 339.0:
				continue
			var off := lerpf(34.0, far[k], smoothstep(0.0, 12.0, spot.distance_to(spot.clamp(HIGH_END.position, HIGH_END.end))))
			var steep := Vector2(_loose[k + 1] - _loose[k - 1], _loose[k + SIZE] - _loose[k - SIZE]).length() / 2.0 # of the ground as it was
			var free := (1.0 - smoothstep(0.35, 0.65, steep)) * smoothstep(1.5, 4.0, _loose[k] - RCRiver.WATER) * (1.0 - smoothstep(347.0, 387.0, at.x)) * (1.0 - smoothstep(304.0, 339.0, absf(at.y)))
			for area in still:
				free *= smoothstep(0.0, 9.0, at.distance_to(at.clamp(area.position, area.end)))
			if free < 0.01:
				continue
			var lump := lumps.get_noise_2dv(spot)
			var edge := off + lump * 3.0
			var by := -0.85 * (1.0 - smoothstep(5.0, 9.0, edge)) - 0.22 * exp(-pow((off - 2.6) / 1.1, 2.0))
			var beside := smoothstep(7.5, 12.5, edge)
			if beside > 0.0:
				var bank := smoothstep(-0.05, 0.30, hills.get_noise_2dv(spot)) * 2.0 * (1.0 - smoothstep(15.0, 32.0, off))
				var roll := hills.get_noise_2dv(spot + Vector2(900, 0)) * 1.6 + lump * 0.7
				if RCYard.in_the_way(spot, 2.0):
					bank *= 0.0
					roll *= 0.0
				elif RCYard.in_the_way(spot, 7.0):
					bank *= 0.4
					roll *= 0.5
				by += (bank + roll * (1.0 - RCYard.worn(spot).x * 0.5)) * beside
			_heights[k] = _loose[k] + by * free
	_loose.fill(1.0)
	for i in 2: # no sharp edges for wheels to catch on
		_spread()

## Keeps where they all go for tools/make_yard_roads.py, which presses wheels into them, and says if there's a bridge they miss.
func _note_roads() -> void:
	var all := []
	for some in 2:
		for side: float in [1, -1]:
			for one: Array in RCYard.roads(side) if some == 0 else RCYard.APPROACHES.map(_on_side.bind(side)):
				all.append(Array(_rounded(PackedVector2Array(one))).map(func(at: Vector2) -> Array: return [at.x - SIZE / 2.0, at.y - SIZE / 2.0]))
	var file := FileAccess.open("res://builds/yard_tracks.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(all))
	file.close()
	for line in RCYard.LINES.size():
		for side: float in [-1, 1]:
			var foot := RCYard.bridge_foot(line, side)
			var off := INF
			for one in RCYard.roads(side):
				var road := _rounded(one)
				for k in road.size() - 1:
					var from := road[k] - Vector2.ONE * SIZE / 2.0
					var to := road[k + 1] - Vector2.ONE * SIZE / 2.0
					if (to - from).normalized().dot(-foot[1]) > 0.9: # going the way it does
						off = minf(off, foot[0].distance_to(Geometry2D.get_closest_point_to_segment(foot[0], from, to)))
			print("CANYON bridge end at %s: %s" % [foot[0].round(), "a road meets it, %.1f m off" % off if off < 1.5 else "NO ROAD MEETS IT"])

var _ledges_at: Array[Transform3D] = []

# Where the ledges of rock stand (RCYard.things): nothing grows up through them.
func _find_ledges() -> void:
	for one: Dictionary in RCYard.things.values():
		if one.what == "Ledge":
			for side: float in RCYard.SIDES[one.side]:
				_ledges_at.append(Transform3D(Basis(Vector3.UP, one.turn * side).scaled(Vector3.ONE * one.size), Vector3(one.at.x * side, 0, one.at.y)))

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
	for j in SIZE: # its blue is where grass can stand up: _keep_off()
		for i in SIZE:
			var patch := noise.get_noise_2d(i - SIZE / 2.0, j - SIZE / 2.0)
			var sand := 1.0 - smoothstep(0.8, 2.2, _heights[j * SIZE + i] - RCRiver.WATER + patch * 1.5)
			var across := soft[j * SIZE + mini(i + 1, SIZE - 1)] - soft[j * SIZE + maxi(i - 1, 0)]
			var along := soft[mini(j + 1, SIZE - 1) * SIZE + i] - soft[maxi(j - 1, 0) * SIZE + i]
			kinds.set_pixel(i, j, Color(mask.get_pixel(i, j).r * (1.0 - _met[j * SIZE + i]), sand, 1.0, Vector3(across, 2.0, along).normalized().y))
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
	_heights = _bare # where the grass is worn goes by the bare ground
	_loose.fill(1.0)
	for i in 2:
		_spread()
	var bare_soft := _heights
	for i in 94:
		_spread()
	var bare_around := _heights
	_heights = _bare
	var cover := _cover(bare_soft, bare_around)
	_heights = real
	if RCRiver.site == "yard":
		_keep_off(kinds)
	material.set_shader_parameter("cover", ImageTexture.create_from_image(cover))
	var pictures := _paint(cover, kinds)
	material.set_shader_parameter("patterns", ImageTexture.create_from_image(pictures[0]))
	material.set_shader_parameter("whole", ImageTexture.create_from_image(pictures[1]))
	material.set_shader_parameter("baked", ImageTexture.create_from_image(baked))
	material.set_shader_parameter("kinds", ImageTexture.create_from_image(kinds))
	material.set_shader_parameter("middle", Vector2(RCRiver.PLACE.x, RCRiver.PLACE.z))
	material.set_shader_parameter("size", float(SIZE))
	if RCRiver.site == "yard":
		material.set_shader_parameter("pale", 1.0)
		material.set_shader_parameter("lush", 1.0)
		material.set_shader_parameter("roads", load("res://maps/textures/yard_roads.png"))
	return material

## No blades (build/grass.gd) under what stands in the yard, or up through the bridges: the blue of `kinds` is 0 there.
func _keep_off(kinds: Image) -> void:
	var none := func(spot: Vector2) -> void:
		var i := clampi(roundi(spot.x + SIZE / 2.0), 0, SIZE - 1)
		var j := clampi(roundi(spot.y + SIZE / 2.0), 0, SIZE - 1)
		var was := kinds.get_pixel(i, j)
		was.b = 0.0
		kinds.set_pixel(i, j, was)
	var things: Array[Vector3] = [] # where, and how far round to look
	for one: Array in RCYard.blocks():
		if not one[0].what in ["Rock", "Crag"]:
			things.append(Vector3(one[0].at.x, one[0].at.y, (one[1] as Vector2).length() + one[2] + 1.0))
	var ship: Rect2 = RCYard.CLEAR[0].grow(-3.0)
	for side: float in [-1, 1]:
		for thing in things:
			var reach := ceili(thing.z)
			for y in range(-reach, reach + 1):
				for x in range(-reach, reach + 1):
					var spot := Vector2((roundf(thing.x) + x) * side, roundf(thing.y) + y)
					if RCYard.in_the_way(spot, 0.4):
						none.call(spot)
		for y in range(int(ship.position.y), int(ship.end.y) + 1):
			for x in range(0, int(ship.end.x) + 1):
				none.call(Vector2(x * side, y))
	for road in _roads:
		for k in int(road.long / 0.7) + 7:
			var s := (k - 3) * 0.7
			var middle := road.flat(s)
			var beside := road.way(clampf(s, 0.0, road.long)).orthogonal()
			for w in range(-16, 17):
				var spot := middle + beside * w * 0.7
				if _ground_at(spot) > road.height(s) - 4.0:
					none.call(spot)
	kinds.generate_mipmaps()

## Where the grass is worn away: bare dirt, rubble, how far it is to the nearest track, up to TRACK_REACH, and how worn that is.
func _cover(soft: PackedFloat32Array, around: PackedFloat32Array) -> Image:
	var tracks := PackedFloat32Array()
	tracks.resize(SIZE * SIZE)
	tracks.fill(TRACK_REACH)
	var worn := {}
	if RCRiver.site == "yard": # it has roads of its own, the same on both sides
		for side: float in [-1, 1]:
			for one in RCYard.roads(side):
				var road := _rounded(one)
				_mark(tracks, road)
				for k in range(0, road.size() - 1, 4):
					if RCYard.in_the_way(road[k] - Vector2.ONE * SIZE / 2.0, 3.0):
						print("CANYON a road runs into something at ", road[k] - Vector2.ONE * SIZE / 2.0)
				print("CANYON road %.0f m, steepest %.1f degrees" % [_length(road), _steepest(road)])
	else:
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
			var rubble := foot * (0.62 + patch * 0.6)
			if RCRiver.site == "yard":
				var used := RCYard.worn(Vector2(i, j) - Vector2.ONE * SIZE / 2.0, patch * 16.0)
				dirt = maxf(dirt, used.x * (0.92 + patch * 0.5))
				rubble = maxf(rubble, used.y * (0.8 + patch))
				dirt = maxf(dirt, smoothstep(0.05, 0.30, patches.get_noise_2d(i * 2.6 + 700.0, j * 2.6)) * 0.42) # soil shows between the grass
			cover.set_pixel(i, j, Color(dirt, rubble, tracks[k] / TRACK_REACH, smoothstep(-0.35, 0.25, patches.get_noise_2d(i * 0.8 + 3000.0, j * 0.8)) * 0.3 + 0.7))
	_worn = cover.duplicate()
	if RCRiver.site == "yard":
		_approaches(cover, tracks, patches)
	_wear_approaches(cover, patches)
	cover.generate_mipmaps()
	return cover

# --- The river ---

const RIVER_DEPTHS := 8.0 # the river's picture has depths from -1 m to this less 1 (maps/river_water.gdshader)
const FLOW := 8 # metres between the points its flow is worked out over
const FLOW_ROUNDS := 700

## The river's surface, with what its shader goes by: how deep it is, where rocks stand in it, which way it runs, and how high
## the land is that it mirrors.
func _water(ground: ShaderMaterial) -> MeshInstance3D:
	var near_rock := PackedFloat32Array()
	near_rock.resize(SIZE * SIZE)
	for r in range(0, _rocks.size(), RCRiver.ROCK_NUMBERS):
		var big := _rocks[r + 6]
		var at := Vector2(_rocks[r], _rocks[r + 2])
		if big < 0.4 or _rocks[r + 1] + big * 0.9 < RCRiver.WATER or _rocks[r + 1] - big * 0.9 > RCRiver.WATER:
			continue
		var reach := big * 1.1 + 2.2
		var middle := at + Vector2.ONE * SIZE / 2.0
		for y in range(maxi(int(middle.y - reach), 0), mini(int(middle.y + reach) + 2, SIZE)):
			for x in range(maxi(int(middle.x - reach), 0), mini(int(middle.x + reach) + 2, SIZE)):
				var near := 1.0 - smoothstep(big * 0.9, reach, middle.distance_to(Vector2(x, y)))
				near_rock[y * SIZE + x] = maxf(near_rock[y * SIZE + x], near)

	var flow := _flow()
	var across := SIZE / FLOW
	var river := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for j in SIZE:
		for i in SIZE:
			var x := clampf((i + 0.5) / FLOW - 0.5, 0.0, across - 1.001)
			var y := clampf((j + 0.5) / FLOW - 0.5, 0.0, across - 1.001)
			var k := int(y) * across + int(x)
			var run := flow[k].lerp(flow[k + 1], x - int(x)).lerp(flow[k + across].lerp(flow[k + across + 1], x - int(x)), y - int(y))
			river.set_pixel(i, j, Color((RCRiver.WATER - _heights[j * SIZE + i] + 1.0) / RIVER_DEPTHS, near_rock[j * SIZE + i], run.x * 0.5 + 0.5, run.y * 0.5 + 0.5))
	river.generate_mipmaps()

	var tops := Image.create_empty(SIZE / 4, SIZE / 4, false, Image.FORMAT_RGF)
	for j in SIZE / 4:
		for i in SIZE / 4:
			var top := 0.0
			var lit := 0.0
			for y in 4:
				for x in 4:
					var k := (j * 4 + y) * SIZE + i * 4 + x
					top = maxf(top, _heights[k])
					lit += smoothstep(-1.2, 1.2, _heights[k] + 0.4 - _shades[k]) / 16.0
			tops.set_pixel(i, j, Color(top, lit, 0))
	tops.convert(Image.FORMAT_RGH)
	tops.generate_mipmaps()

	var material := ShaderMaterial.new()
	material.shader = load("res://maps/river_water.gdshader")
	material.render_priority = -20 # before flames and shots, which would vanish behind it
	material.set_shader_parameter("noise", load("res://maps/textures/ground_noise.png"))
	material.set_shader_parameter("waves", load("res://maps/textures/waves.png"))
	material.set_shader_parameter("photo", load("res://maps/textures/sky_painted.webp"))
	material.set_shader_parameter("river", ImageTexture.create_from_image(river))
	material.set_shader_parameter("tops", ImageTexture.create_from_image(tops))
	for same: String in ["baked", "middle", "size"]:
		material.set_shader_parameter(same, ground.get_shader_parameter(same))
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(SIZE, SIZE)
	mesh.material = material
	var node := MeshInstance3D.new()
	node.name = "Water"
	node.mesh = mesh
	node.position = Vector3(0, RCRiver.WATER, 0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node

## Which way the river runs at each point, FLOW apart, and how fast, up to 1. It comes in at the north edge and leaves at the
## south, finding its way like electricity through a wire: faster where it's narrow, and not at all in a pool off to the side.
func _flow() -> PackedVector2Array:
	var across := SIZE / FLOW
	var wide := PackedFloat32Array() # how much of each square is water
	for j in across:
		for i in across:
			var wet := 0
			for y in FLOW:
				for x in FLOW:
					if _heights[(j * FLOW + y) * SIZE + i * FLOW + x] < RCRiver.WATER:
						wet += 1
			wide.append(float(wet) / (FLOW * FLOW))
	var push := PackedFloat32Array() # how hard it's pushed, 1 at the north edge to 0 at the south
	var wet_ones := PackedInt32Array()
	for j in across:
		for i in across:
			push.append(1.0 - float(j) / (across - 1))
			if wide[j * across + i] > 0.0 and i > 0 and i < across - 1 and j > 0 and j < across - 1:
				wet_ones.append(j * across + i)
	var ways: Array[int] = [-1, 1, -across, across]
	for turn in FLOW_ROUNDS:
		for k in wet_ones:
			var sum := 0.0
			var weights := 0.0
			for way in ways:
				var ease_ := minf(wide[k], wide[k + way])
				sum += push[k + way] * ease_
				weights += ease_
			if weights > 0.0:
				push[k] += (sum / weights - push[k]) * 1.85
	var runs := PackedVector2Array()
	runs.resize(across * across)
	var speeds: Array[float] = []
	for k in wet_ones:
		var run := Vector2(minf(wide[k], wide[k - 1]) * (push[k - 1] - push[k]) + minf(wide[k], wide[k + 1]) * (push[k] - push[k + 1]),
			minf(wide[k], wide[k - across]) * (push[k - across] - push[k]) + minf(wide[k], wide[k + across]) * (push[k] - push[k + across])) / (2.0 * wide[k])
		runs[k] = run
		if run.length() > 1e-6:
			speeds.append(run.length())
	speeds.sort()
	var usual := speeds[speeds.size() / 2] if speeds else 1.0
	for k in wet_ones:
		runs[k] = runs[k].normalized() * minf(sqrt(runs[k].length() / usual) * 0.5, 1.0)
	print("CANYON river: ", speeds.size(), " of ", wet_ones.size(), " wet squares run")
	return runs

# --- The whole ground, from above ---

var _grain: PackedByteArray # the noise picture, with its smaller copies
var _grain_at := PackedInt64Array() # where each of those starts
var _cover_bytes: PackedByteArray
var _kinds_bytes: PackedByteArray
var _means := {} # the average colour of a picture of ground, as light
var _painted: Array[PackedByteArray] = [] # a row of each picture

## The two pictures the ground's shader uses in place of working it out: the widest of its noise, and what the ground, all
## but its rock, looks like from far off. They follow maps/canyon.gdshader, so what changes there has to change here.
func _paint(cover: Image, kinds: Image) -> Array[Image]:
	var noise := _picture("ground_noise.png")
	noise.generate_mipmaps()
	_grain = noise.get_data()
	for level in 6:
		_grain_at.append(noise.get_mipmap_offset(level))
	_cover_bytes = cover.get_data()
	_kinds_bytes = kinds.get_data()
	for ground: String in ["gravel", "rubble"]:
		var look := _picture(ground + "_look.webp")
		look.generate_mipmaps()
		var last := look.get_mipmap_offset(look.get_mipmap_count())
		var bytes := look.get_data()
		_means[ground] = Color8(bytes[last], bytes[last + 1], bytes[last + 2], bytes[last + 3]).srgb_to_linear()
	_painted.resize(FINE)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_paint_row, FINE, -1, true))
	var patterns := PackedByteArray()
	var whole := PackedByteArray()
	for row in _painted:
		patterns.append_array(row.slice(0, FINE * 4))
		whole.append_array(row.slice(FINE * 4))
	var pictures: Array[Image] = []
	for bytes: PackedByteArray in [patterns, whole]:
		var picture := Image.create_from_data(FINE, FINE, false, Image.FORMAT_RGBA8, bytes)
		picture.generate_mipmaps()
		pictures.append(picture)
	return pictures

func _picture(named: String) -> Image:
	var picture := Image.load_from_file(ProjectSettings.globalize_path("res://maps/textures/" + named))
	picture.convert(Image.FORMAT_RGBA8)
	return picture

## One number of the noise: from its copy that's 1024 >> level across.
func _noise_at(level: int, u: float, v: float, channel: int) -> float:
	var across := 1024 >> level
	var x := u * across - 0.5
	var y := v * across - 0.5
	var i := floori(x)
	var j := floori(y)
	var row := _grain_at[level] + (j & (across - 1)) * across * 4 + channel
	var under := _grain_at[level] + ((j + 1) & (across - 1)) * across * 4 + channel
	var left := (i & (across - 1)) * 4
	var right := ((i + 1) & (across - 1)) * 4
	return lerpf(lerpf(_grain[row + left], _grain[row + right], x - i), lerpf(_grain[under + left], _grain[under + right], x - i), y - j) / 255.0

## One of the map's own pictures, SIZE across, there.
func _map_at(bytes: PackedByteArray, u: float, v: float) -> Color:
	var x := clampf(u * SIZE - 0.5, 0.0, SIZE - 1.001)
	var y := clampf(v * SIZE - 0.5, 0.0, SIZE - 1.001)
	var k := (int(y) * SIZE + int(x)) * 4
	var under := k + SIZE * 4
	var s := x - int(x)
	var top := Color8(bytes[k], bytes[k + 1], bytes[k + 2], bytes[k + 3]).lerp(Color8(bytes[k + 4], bytes[k + 5], bytes[k + 6], bytes[k + 7]), s)
	var low := Color8(bytes[under], bytes[under + 1], bytes[under + 2], bytes[under + 3]).lerp(Color8(bytes[under + 4], bytes[under + 5], bytes[under + 6], bytes[under + 7]), s)
	return top.lerp(low, y - int(y))

func _paint_row(j: int) -> void:
	var row := PackedByteArray()
	row.resize(FINE * 8)
	var gravel: Color = _means.gravel
	var rubble: Color = _means.rubble
	var bareness := RCYardLook.value("bare_lots") if RCRiver.site == "yard" else 1.0
	var v := (j + 0.5) / FINE
	var z := v * SIZE - SIZE / 2.0 - 0.5 + RCRiver.PLACE.z
	for i in FINE:
		var u := (i + 0.5) / FINE
		var x := u * SIZE - SIZE / 2.0 - 0.5 + RCRiver.PLACE.x
		# Noise over about 100 m, 30 m and 6 m, each lying a different way, the last shuffled so it doesn't repeat.
		var blob := _noise_at(1, x * 0.0037, z * 0.0037, 1)
		var clump := _noise_at(2, (0.80 * x - 0.60 * z) * 0.0113, (0.60 * x + 0.80 * z) * 0.0113, 0)
		var su := (0.28 * x - 0.96 * z) * 0.041
		var sv := (0.96 * x + 0.28 * z) * 0.041
		var number := floorf(blob * 5.0)
		var mixed := smoothstep(0.38, 0.62, blob * 5.0 - number)
		var small := 0.0
		var speckle := 0.0
		for which in 2:
			var part := mixed if which else 1.0 - mixed
			if part > 0.0:
				var a := su + fposmod(sin((number + which) * 12.99) * 437.58, 1.0)
				var b := sv + fposmod(sin((number + which) * 78.23) * 437.58, 1.0)
				small += _noise_at(4, a, b, 0) * part
				speckle += _noise_at(4, a, b, 3) * part
		var dryness := (_noise_at(1, x * 0.0037, z * 0.0037, 0) * 0.50 + clump * 0.28 + speckle * 0.06) / 0.84
		var k := i * 4
		row[k] = roundi(blob * 255.0)
		row[k + 1] = roundi(clampf(dryness, 0.0, 1.0) * 255.0)
		row[k + 2] = roundi(clump * 255.0)
		row[k + 3] = roundi(clampf(small, 0.0, 1.0) * 255.0)

		# And the ground, step by step as the shader does it, with each picture's average for its grain.
		small = lerpf(small, 0.5, 0.5)
		var kind := _map_at(_kinds_bytes, u, v)
		var worn := _map_at(_cover_bytes, u, v)
		worn.r = minf(worn.r * bareness, 1.0)
		var tufts := (clump - 0.5) * 0.55 + (small - 0.5) * 0.25
		var light := 0.26
		var lush := RCRiver.site == "yard"
		var dry := smoothstep(0.10, 1.0, 0.02 + dryness * 0.84)
		var color := Color(0.344, 0.320, 0.117).lerp(Color(light, light, light), 0.5 if lush else 0.3)
		color *= Color(0.250, 0.270, 0.205).lerp(Color(0.355, 0.330, 0.270), dry) if lush else Color(0.225, 0.262, 0.23).lerp(Color(0.325, 0.268, 0.25), dry)
		color *= 0.87 + clump * 0.14 + small * 0.12
		var height := 0.52
		var off := worn.b * 12.0 + tufts * 3.6
		var track := (1.0 - smoothstep(3.0, 7.5, off)) * worn.a
		var rut := 0.0 if lush else (1.0 - smoothstep(0.3, 1.5, absf(off - 2.3))) * track
		var bare := maxf(worn.r, track * (0.80 + 0.35 * smoothstep(0.0, 1.8, off)))
		bare = clampf(bare + tufts * (1.6 - track) * bare * (1.5 - bare), 0.0, 1.0)
		var grey := (gravel.r + gravel.g + gravel.b) * 0.33
		var dust := gravel.lerp(Color(grey, grey, grey), 0.4) * Color(0.80, 0.62, 0.45).lerp(Color(0.96, 0.68, 0.45), clump) * ((0.84 + small * 0.20 + clump * 0.10) * lerpf(1.0, 0.78, rut))
		if RCRiver.site == "yard": # as the shader's `pale`
			grey = (dust.r + dust.g + dust.b) * 0.33
			dust = dust.lerp(Color(grey * 1.22, grey * 0.97, grey * 0.70), 0.6) * (1.10 + 0.16 * track) * lerpf(1.0, 0.90, track)
		var is_bare := smoothstep(0.22, 0.82, bare + (gravel.a - height) * 2.2 * bare * (1.0 - bare))
		color = color.lerp(dust, is_bare)
		height = lerpf(height, gravel.a, is_bare)
		var stony := clampf(maxf(worn.g, bare * 0.42) * (1.0 - rut) + (small - 0.5) * 0.35 * worn.g, 0.0, 1.0)
		grey = (rubble.r + rubble.g + rubble.b) * 0.33
		var stones := rubble.lerp(Color(grey, grey, grey), 0.35) * Color(1.02, 0.82, 0.64) * (0.75 + small * 0.5)
		color = color.lerp(stones, smoothstep(0.40, 0.62, stony + (rubble.a - 0.35) * 2.2 * stony * (1.0 - stony)))
		var sand := smoothstep(0.3, 0.7, kind.g + (light - 0.12) * 1.2 * kind.g)
		color = color.lerp(Color(0.21, 0.165, 0.115) * (1.25 * (0.8 + small * 0.4)), sand).linear_to_srgb()
		var much := maxf(kind.r, 1.0 - smoothstep(0.62, 0.84, kind.a))
		much = clampf(much + tufts * 1.4 * much * (1.0 - much), 0.0, 1.0)
		k += FINE * 4
		row[k] = roundi(clampf(color.r, 0.0, 1.0) * 255.0)
		row[k + 1] = roundi(clampf(color.g, 0.0, 1.0) * 255.0)
		row[k + 2] = roundi(clampf(color.b, 0.0, 1.0) * 255.0)
		row[k + 3] = roundi(much * 255.0)
	_painted[j] = row

# --- Boulders ---

var _worn: Image # _cover's picture, before it's made into a texture
var _rocks := PackedFloat32Array()
var _dice := RandomNumberGenerator.new()

## Puts boulders at the feet of cliffs, with smaller ones round them, some out in the open for cover, and stones about. It
## goes by the ground, so they move with it.
func _strew_rocks() -> void:
	_dice.seed = 4
	var heaps := FastNoiseLite.new() # they come in heaps, with gaps between
	heaps.frequency = 0.02
	var reach := RCRiver.EXTENT - 4.0
	var yard := RCRiver.site == "yard"
	var lots := RCYardLook.value("boulder_lots") if yard else 1.0
	var grown := RCYardLook.value("boulder_size") if yard else 1.0
	for spot in _spots(9.0, reach):
		var foot := _foot(spot)
		if foot > 0.22 and _slope(spot) < 0.95 and heaps.get_noise_2dv(spot) > -0.2 and _dice.randf() < 0.85 * lots:
			_heap(spot, (1.0 + 2.4 * pow(_dice.randf(), 1.8)) * grown, roundi(_dice.randi_range(2, 6) * lots), 10.0)
	for spot in _spots(62.0, reach): # out in the open
		if _slope(spot) < 0.35 and _above_water(spot) > 1.0 and _dice.randf() < 0.55 * lots:
			_heap(spot, _dice.randf_range(1.8, 3.4) * grown, roundi(_dice.randi_range(3, 7) * lots), 15.0)
	for spot in _spots(3.2, reach): # stones
		var likely := _foot(spot) * 0.55 + _pixel(spot).r * 0.05 + (0.06 if absf(_above_water(spot) - 0.6) < 1.0 else 0.0)
		if _slope(spot) < 0.9 and _dice.randf() < likely:
			_rock(spot, 0.12 * pow(3.6, _dice.randf()), 2.0)
	if RCRiver.site == "yard": # and along the roads' edges, small enough to drive over
		for spot in _spots(3.0, 337.0):
			var off := _pixel(spot).b * TRACK_REACH
			if off > 7.0 and off < 11.8 and heaps.get_noise_2dv(spot * 1.6) > -0.1 and _dice.randf() < 0.42:
				_rock(spot, 0.16 * pow(5.0, _dice.randf()), 7.0)

## Takes away the boulders the roads run into, and sets the rest on the ground as it is now.
func _clear_roads() -> void:
	var kept := PackedFloat32Array()
	for r in range(0, _rocks.size(), RCRiver.ROCK_NUMBERS):
		var one := _rocks.slice(r, r + RCRiver.ROCK_NUMBERS)
		var spot := Vector2(one[0], one[2])
		var size := one[6]
		var clear := not (RCRiver.site == "yard" and not RCYard.room_for(spot, size))
		for road in _roads:
			if spot.distance_to(road.flat(road.long / 2.0)) > road.long / 2.0 + 40.0:
				continue
			var near := road.nearest(spot)
			if near.x > -16.0 and near.x < road.long + 16.0 and absf(near.y) < RCBridges.WIDTH + 0.7 + size * 1.3 and one[1] + size * 1.2 > road.height(near.x) - 5.0:
				clear = false
		if clear:
			one[1] += _ground_at(spot) - _bare[clampi(int(spot.y + SIZE / 2.0), 0, SIZE - 1) * SIZE + clampi(int(spot.x + SIZE / 2.0), 0, SIZE - 1)]
			kept.append_array(one)
	print("CANYON rocks ", kept.size() / RCRiver.ROCK_NUMBERS, ", and ", (_rocks.size() - kept.size()) / RCRiver.ROCK_NUMBERS, " taken off the bridges")
	if RCRiver.site == "yard":
		_find_ledges()
	_rocks = kept
	var file := FileAccess.open(RCRiver.ROCKS, FileAccess.WRITE)
	file.store_buffer(_rocks.to_byte_array())
	file.close()

## What grows there, in RCRiver.PLANTS: scrub where nobody drives, thick at the foot of cliffs and along the roads' edges, grass
## in between and round whatever stands about, and trees, a few by hand (RCYard.TREES) and copses past the edge of the map.
func _grow() -> void:
	var all := PackedFloat32Array()
	var dice := RandomNumberGenerator.new()
	dice.seed = 21
	var clumps := FastNoiseLite.new()
	clumps.seed = 5
	clumps.frequency = 0.03
	var lots := RCYardLook.to_build("bush_lots")
	var put := func(spot: Vector2, size: float, kind: int, lean := false) -> void: # pines all lean the wind's way
		var one := [spot.x, _ground_at(spot) - size * 0.03, spot.y, dice.randf_range(-0.5, 0.5) if lean else dice.randf() * TAU, size, kind]
		if not _on_approach(spot): # after the dice, so the rest stay where they were
			all.append_array(one)
	var counts := [0, 0, 0]
	var edge := PackedVector2Array(RCYard.EDGE)
	for j in 113: # scrub
		for i in 113:
			var middle := Vector2(i - 56 + dice.randf(), j - 56 + dice.randf()) * 7.0
			var ground := _pixel(middle)
			var likely := 0.06 + smoothstep(-0.05, 0.25, clumps.get_noise_2dv(middle)) * 0.75 + ground.g * 0.9 + (0.25 if ground.b < 0.97 else 0.0)
			if dice.randf() > likely * lots:
				continue
			for n in dice.randi_range(2, 6) + int(ground.g * 4.0):
				var spot := middle + Vector2.from_angle(dice.randf() * TAU) * dice.randf() * 6.0
				var size := dice.randf_range(1.6, 3.0) * (1.6 if n == 0 else 1.0)
				if _room_to_grow(spot, true):
					put.call(spot, size, dice.randi() % 3)
					counts[0] += 1
	for j in 346: # grass
		for i in 346:
			var spot := Vector2(i - 173 + dice.randf(), j - 173 + dice.randf()) * 2.1
			var by := RCYard.in_the_way(spot, 0.9) and not RCYard.in_the_way(spot, 0.15) # up against something
			if dice.randf() < (0.75 if by else 0.07 + smoothstep(-0.15, 0.4, clumps.get_noise_2dv(spot * 1.7)) * 0.6) * lots and _room_to_grow(spot, false, by):
				put.call(spot, dice.randf_range(1.3, 2.4), 3 + dice.randi() % 2)
				counts[1] += 1
	for tree: Vector3 in RCYard.TREES:
		for side: float in [-1, 1]:
			put.call(Vector2(tree.x * side, tree.y), tree.z, (7 if tree.y > 0.0 else 5) + int(tree.x) % 2, true)
	for j in 70: # copses
		for i in 70:
			var spot := Vector2(i - 35 + dice.randf(), j - 35 + dice.randf()) * 14.0
			var at := Vector2(absf(spot.x), spot.y)
			if clumps.get_noise_2dv(spot * 0.45 + Vector2.ONE * 700.0) < 0.12 or dice.randf() < 1.0 - 0.65 * RCYardLook.value("tree_lots") or Geometry2D.is_point_in_polygon(at, edge) or _slope(spot) > 0.5 or _above_water(spot) < 6.0:
				continue
			var near := INF
			for k in edge.size() - 1:
				near = minf(near, at.distance_to(Geometry2D.get_closest_point_to_segment(at, edge[k], edge[k + 1])))
			if near > 9.0: # broad trees and pines, each in their own woods
				var broad := clumps.get_noise_2dv(spot * 0.3 + Vector2.ONE * 90.0) > 0.0
				put.call(spot, dice.randf_range(11.0, 21.0) * (0.85 if broad else 1.0), (7 if broad else 5) + dice.randi() % 2, true)
				counts[2] += 1
	RCYardLook.note_built(["bush_lots", "boulder_lots", "boulder_size", "tree_lots"])
	print("CANYON grows %d bushes, %d tufts and %d trees" % counts)
	var file := FileAccess.open(RCRiver.PLANTS, FileAccess.WRITE)
	file.store_buffer(all.to_byte_array())
	file.close()

func _room_to_grow(spot: Vector2, big: bool, by := false) -> bool:
	for ledge in _ledges_at: # it would come up through the rock
		var on := ledge.affine_inverse() * Vector3(spot.x, 0, spot.y)
		if absf(on.x) < (8.6 if big else 7.8) and absf(on.z) < (5.8 if big else 4.8):
			return false
	var ground := _pixel(spot)
	if (ground.r > (0.5 if big else 0.6) and not by) or ground.b * TRACK_REACH < (7.0 if big else 5.5) or _slope(spot) > 0.75 or _above_water(spot) < 1.2:
		return false
	var at := Vector2(absf(spot.x), spot.y)
	for k in RCYard.CLEAR.size() if big else 1:
		if (RCYard.CLEAR[k] as Rect2).has_point(at):
			return false
	if big and RCYard.in_the_way(spot, 0.8):
		return false
	for road in _roads:
		var near := road.nearest(spot)
		if near.x > -9.0 and near.x < road.long + 9.0 and absf(near.y) < RCBridges.WIDTH + 1.5 and _ground_at(spot) > road.height(clampf(near.x, 0.0, road.long)) - 2.5:
			return false
	return true

## Points about this far apart, all over.
func _spots(apart: float, reach: float) -> PackedVector2Array:
	var all := PackedVector2Array()
	var count := int(reach * 2.0 / apart)
	for j in count:
		for i in count:
			all.append(Vector2(-reach + (i + _dice.randf()) * apart, -reach + (j + _dice.randf()) * apart))
	return all

func _heap(middle: Vector2, big: float, others: int, spread: float) -> void:
	if not _rock(middle, big, 9.0):
		return
	for i in others:
		var size := big * _dice.randf_range(0.22, 0.62)
		_rock(middle + Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(big * 1.0 + size, spread * 0.55), size, 7.0)

## One boulder, about 2.4 m across for each 1 of size, unless it'd be in the way.
func _rock(spot: Vector2, size: float, clear: float) -> bool:
	if maxf(absf(spot.x), absf(spot.y)) > RCRiver.EXTENT - 3.0 or _slope(spot) > 1.0:
		return false
	if _pixel(spot).b * TRACK_REACH < minf(clear + size, TRACK_REACH - 0.5) and size > 0.3: # off the tracks
		return false
	if size > 0.3 and Rect2(178, -45, 114, 122).has_point(Vector2(absf(spot.x), spot.y)): # and round the bases
		return false
	if size > 0.3:
		size = snappedf(size, 0.25) if size > 0.5 else 0.5 # so that few different shapes are needed
	var lowest := INF
	for angle in 6:
		lowest = minf(lowest, _ground_at(spot + Vector2.from_angle(angle * TAU / 6.0) * size * 0.8))
	var lean := Vector2(_ground_at(spot + Vector2.RIGHT) - _ground_at(spot + Vector2.LEFT), _ground_at(spot + Vector2.DOWN) - _ground_at(spot + Vector2.UP)) / 2.0
	var height := lerpf(lowest, _ground_at(spot), 0.35) + size * _dice.randf_range(0.25, 0.6)
	_rocks.append_array([spot.x, height, spot.y, _dice.randf() * TAU, lean.y * 0.5 + _dice.randf_range(-0.2, 0.2), -lean.x * 0.5 + _dice.randf_range(-0.2, 0.2), size, _dice.randi() % 6])
	return true

func _pixel(spot: Vector2) -> Color:
	return _worn.get_pixel(clampi(int(spot.x + SIZE / 2.0), 0, SIZE - 1), clampi(int(spot.y + SIZE / 2.0), 0, SIZE - 1))

func _foot(spot: Vector2) -> float:
	return _pixel(spot).g

func _ground_at(spot: Vector2) -> float:
	return _height(maxi(int(spot.x + SIZE / 2.0), 0), maxi(int(spot.y + SIZE / 2.0), 0))

func _above_water(spot: Vector2) -> float:
	return _ground_at(spot) - RCRiver.WATER

func _slope(spot: Vector2) -> float:
	return Vector2(_ground_at(spot + Vector2.RIGHT * 2.0) - _ground_at(spot + Vector2.LEFT * 2.0), _ground_at(spot + Vector2.DOWN * 2.0) - _ground_at(spot + Vector2.UP * 2.0)).length() / 4.0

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
				steep = maxf(steep, absf(maxf(soft[k + step * STRIDE], RCRiver.WATER) - maxf(soft[k - step * STRIDE], RCRiver.WATER)) / (STRIDE * 2.0)) # robots float across the water
			var weight := 1.0 + pow(steep / 0.16, 2.0) * 1.5
			if _heights[k] < RCRiver.WATER + 0.3:
				weight += 1.5
			grid.set_point_weight_scale(Vector2i(i, j), minf(weight, 200.0) + worn.get(Vector2i(i, j), 0.0))
	var middle := SIZE / 2.0
	var ends: Array[Vector2i] = []
	for side in 2:
		ends.append(Vector2i(((Vector2([-1.0, 1.0][side] * RCRiver.BASE.x, RCRiver.BASE.y) + Vector2.ONE * middle) / STRIDE).round()))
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
	_mark(tracks, path)
	print("CANYON track %.0f m, steepest %.1f degrees" % [_length(path), _steepest(path)])

## Marks how far everything near a track is from it.
func _mark(tracks: PackedFloat32Array, path: PackedVector2Array, reach := int(TRACK_REACH)) -> void:
	for k in path.size() - 1:
		var from := path[k]
		var to := path[k + 1]
		for y in range(int(minf(from.y, to.y)) - reach, int(maxf(from.y, to.y)) + reach + 1):
			for x in range(int(minf(from.x, to.x)) - reach, int(maxf(from.x, to.x)) + reach + 1):
				if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
					var at := Vector2(x, y)
					var far := at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to))
					tracks[y * SIZE + x] = minf(tracks[y * SIZE + x], far)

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
		var a := maxf(_heights[int(path[k].y) * SIZE + int(path[k].x)], RCRiver.WATER)
		var b := maxf(_heights[int(path[k + 3].y) * SIZE + int(path[k + 3].x)], RCRiver.WATER)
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
