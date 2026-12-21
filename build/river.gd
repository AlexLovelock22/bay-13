class_name RCRiver
extends RefCounted
## The river: the map team deathmatch is played on, a block-out of the concept the user made with Meshy. A river runs down
## the middle, north to south, with an island fort in it; each team's base is on a raised square either side, with a hill
## to the north and south of it. Three ways across: the bridge at the north end, the two bridges to the fort, and the
## bridge at the south end. The river is deep enough to drown in.
## The ground comes from the Meshy model (tools/river_bake.py, then tools/river_from_meshy.py): how high it is is in
## maps/river.json, what it looks like from above in maps/river_ground.png. The model's left half is used for both sides.
## Everything is in metres: x to the right (the base of the team called YOURS is on the left), y up from the water, z south.
## It's the same for everyone: nothing here may depend on chance or on the computer.

const PLACE := Vector3(0, 0, 2560) # well away from the hangar and the test area
## The ground: the canyon from the user's World Machine heightmap. "Update map.bat" makes both of these from it.
const HEIGHTS := "res://maps/canyon.heights" # how high it is, a metre apart: a compressed list of 32-bit numbers
const LAND := "res://maps/canyon.scn" # what it looks like
const GROUND_SIZE := 1024 # points across. The first is GROUND_SIZE / 2 metres left of the middle
const ROCKS := "res://maps/canyon.rocks" # its boulders: for each, ROCK_NUMBERS numbers: where, how it's turned (round, then tipped along x and z), its size and which boulder
const ROCK_NUMBERS := 8
const ROCK_AREA := 128.0 # they're drawn an area of this many metres at a time
const GROUND_END := 510.0 # how far from the middle the mountains round it take over
## The bridges, fort, domes and crates of the generated block-out. Off: they don't fit the canyon.
const PIECES := false
const EXTENT := 424.0 # how far the ground goes either side of the middle
const BOUNDS := AABB(Vector3(-EXTENT, -25, -EXTENT), Vector3(EXTENT * 2, 500, EXTENT * 2))
const STEP := 4.0 # metres between the ground's points
const WATER := 17.0 # how high the river's surface is: the canyon is built to suit
const SOURCE := "res://maps/river.json"
const LOOK := "res://maps/river_ground.png"
const DOME := Vector3(-321.75, 0, -5) # the middle of the left base's dome
const DOME_SIZE := 22.5
const FORT := Vector3(0, 0, -7.5) # the middle of the fort, on its island
const FORT_WALL := 36.0 # how far its wall is from the middle
const GATES := -11.5 # z where the bridges reach it

const STEEL := Color(0.30, 0.33, 0.36)
const DARK := Color(0.18, 0.19, 0.21)
const COVER := Color(0.55, 0.36, 0.16)
const TEAM_COLORS := [Color(0.15, 0.35, 1.0), Color(1.0, 0.2, 0.12)] # YOURS, on the left, and theirs

## The way bots go: places, and which of them they can drive between. Only the left side's: the right's are the same,
## mirrored. Places with x 0 are in the middle and listed once. How high each is comes from the ground, or a bridge.
const PATHS := {
	"base": [Vector2(-280, 0), ["base_out"]],
	"base_out": [Vector2(-220, 0), ["base", "low"]],
	"low": [Vector2(-165, 0), ["base_out", "mid_end", "north_way", "south_way"]],
	"mid_end": [Vector2(-142.5, -11.25), ["low", "mid_bridge"]],
	"mid_bridge": [Vector2(-82.5, -11.25), ["mid_end", "fort_gate"]],
	"fort_gate": [Vector2(-35, -11.25), ["mid_bridge", "fort"]],
	"fort": [Vector2(0, -7.5), ["fort_gate", "+fort_gate"]],
	"north_way": [Vector2(-105, -90), ["low", "nw_foot"]],
	"nw_foot": [Vector2(-77.5, -167.5), ["north_way", "nw_hill", "north_end"]],
	"nw_hill": [Vector2(-180, -167.5), ["nw_foot"]],
	"north_end": [Vector2(-67.5, -221.25), ["nw_foot", "north_bridge"]],
	"north_bridge": [Vector2(0, -221.25), ["north_end", "+north_end"]],
	"south_way": [Vector2(-120, 100), ["low", "sw_foot"]],
	"sw_foot": [Vector2(-107.5, 205), ["south_way", "sw_hill", "south_end"]],
	"sw_hill": [Vector2(-212.5, 205), ["sw_foot"]],
	"south_end": [Vector2(-72.5, 247.5), ["sw_foot", "south_bridge"]],
	"south_bridge": [Vector2(0, 247.5), ["south_end", "+south_end"]],
}

## Which way across each place is on. The base and the low ground in front of it are on all three.
const LANES := { "mid_end": "middle", "mid_bridge": "middle", "fort_gate": "middle", "fort": "middle",
	"north_way": "top", "nw_foot": "top", "nw_hill": "top", "north_end": "top", "north_bridge": "top",
	"south_way": "bottom", "sw_foot": "bottom", "sw_hill": "bottom", "south_end": "bottom", "south_bridge": "bottom" }

static var _noise: FastNoiseLite
static var _data := {}
static var _heights := PackedFloat32Array()
static var _count := 0
static var _ground_heights := PackedFloat32Array()
static var _bridges: Array[Dictionary] = [] # each: from and to (x, z of opposite corners), and how high its ends are

static func _source() -> void:
	if _count:
		return
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	_data = read if read is Dictionary else {}
	_count = int(_data.get("count", 0))
	for value: float in _data.get("heights", []):
		_heights.append(value / 100.0)
	if _heights.size() != _count * _count: # it's missing: flat ground, so the game still starts
		_count = int(EXTENT * 2.0 / STEP) + 1
		_heights.resize(_count * _count)
		_heights.fill(5.0)
	for bridge: Dictionary in _data.get("bridges", []):
		var ends: Array = bridge.ends
		var low := Vector2(bridge.from[0], bridge.from[1])
		var high := Vector2(bridge.to[0], bridge.to[1])
		if bridge.middle: # across the middle: the same from either side, and level
			var half := maxf(-low.x, high.x) + 7.5
			var top := maxf(ends[0], ends[1]) + 0.2
			_bridges.append({ "from": Vector2(-half, low.y), "to": Vector2(half, high.y), "ends": [top, top] })
		else: # from the low ground to the fort, and its mirror image
			var span := { "from": Vector2(low.x - 7.5, low.y), "to": Vector2(high.x + 2.5, high.y), "ends": [ends[0] + 0.2, ends[1] + 0.2] }
			_bridges.append(span)
			_bridges.append({ "from": Vector2(-span.to.x, low.y), "to": Vector2(-span.from.x, high.y), "ends": [span.ends[1], span.ends[0]] })

static func _at(i: int, j: int) -> float:
	return _heights[clampi(j, 0, _count - 1) * _count + clampi(i, 0, _count - 1)]

## Reads how high the canyon is, the first time. False if it's missing.
static func _canyon() -> bool:
	if _ground_heights.is_empty() and FileAccess.file_exists(HEIGHTS):
		var points := GROUND_SIZE * GROUND_SIZE
		_ground_heights = FileAccess.get_file_as_bytes(HEIGHTS).decompress(points * 4, FileAccess.COMPRESSION_ZSTD).to_float32_array()
		if _ground_heights.size() != points:
			push_error("%s isn't a map: run \"Update map.bat\"" % HEIGHTS)
			_ground_heights.clear()
	return not _ground_heights.is_empty()

## How high the ground is there.
static func ground(x: float, z: float) -> float:
	if _canyon():
		var edge := Vector2(clampf(x, -GROUND_END, GROUND_END), clampf(z, -GROUND_END, GROUND_END))
		var a := edge + Vector2.ONE * GROUND_SIZE / 2.0
		var k := int(a.y) * GROUND_SIZE + int(a.x)
		var over := a - a.floor()
		var here := lerpf(lerpf(_ground_heights[k], _ground_heights[k + 1], over.x),
			lerpf(_ground_heights[k + GROUND_SIZE], _ground_heights[k + GROUND_SIZE + 1], over.x), over.y)
		var past := Vector2(x, z).distance_to(edge) # past its edge, mountains rising from it
		return here if past == 0.0 else here + minf(past, 750.0) * 0.45 + _mountains(x, z) * past * 0.15
	_source()
	var u := (x + EXTENT) / STEP
	var v := (z + EXTENT) / STEP
	var i := clampi(floori(u), 0, _count - 2)
	var j := clampi(floori(v), 0, _count - 2)
	var s := clampf(u - i, 0.0, 1.0)
	var t := clampf(v - j, 0.0, 1.0)
	var height := lerpf(lerpf(_at(i, j), _at(i + 1, j), s), lerpf(_at(i, j + 1), _at(i + 1, j + 1), s), t)
	var beyond := Vector2(maxf(absf(x) - EXTENT, 0.0), maxf(absf(z) - EXTENT, 0.0)).length()
	if beyond > 0.0: # mountains all round, that you can't get to
		height = maxf(height, 62.5) + minf(beyond, 750.0) * 0.45 + _mountains(x, z) * beyond * 0.15
	return height

static func _mountains(x: float, z: float) -> float:
	if not _noise:
		_noise = FastNoiseLite.new()
		_noise.seed = 1313
		_noise.frequency = 0.004
		_noise.fractal_octaves = 3
	return _noise.get_noise_2d(x, z)

## How high you'd be driving there: on a bridge, or the ground.
static func surface(x: float, z: float) -> float:
	_source()
	var height := ground(x, z)
	if not PIECES:
		return height
	for bridge in _bridges:
		var from: Vector2 = bridge.from
		var to: Vector2 = bridge.to
		if x >= from.x and x <= to.x and z >= from.y and z <= to.y:
			height = maxf(height, lerpf(bridge.ends[0], bridge.ends[1], (x - from.x) / (to.x - from.x)))
	return height

## Whether a robot there has gone into the river, where it's too deep. Not on a bridge over it.
static func drowned(at: Vector3) -> bool:
	return at.y < WATER - 2.0 and ground(at.x, at.z) < WATER - 2.5

## Where a team's robots start, in a line across their base in front of its dome, facing the other one.
static func start_of(team: int, slot: int) -> Transform3D:
	var side := -1.0 if team == RCArena.YOURS else 1.0
	var aside := DOME.z + (slot + 1) / 2 * 7.0 * (1 if slot % 2 else -1)
	var facing := Basis(Vector3.UP, -side * PI / 2.0) # robots face +z unturned
	return Transform3D(facing, PLACE + Vector3(side * 280.0, surface(side * 280.0, aside), aside))

## Every place bots go, by name, with which they go on to. The right side's names begin with +.
static func paths() -> Dictionary:
	var all := {}
	for named: String in PATHS:
		var spot: Vector2 = PATHS[named][0]
		var place := Vector3(spot.x, surface(spot.x, spot.y), spot.y)
		var next: Array = PATHS[named][1]
		var mirrored := next.map(func(other: String) -> String: return other.substr(1) if other.begins_with("+") else "+" + other)
		if place.x == 0.0:
			all[named] = [place, next + mirrored.filter(func(other: String) -> bool: return not other in next)]
		else:
			all[named] = [place, next]
			all["+" + named] = [Vector3(-place.x, place.y, place.z), mirrored]
	for named: String in all: # the ones in the middle are only listed once
		all[named][1] = all[named][1].map(func(other: String) -> String:
			return other.substr(1) if other.begins_with("+") and not all.has(other) else other)
	return all

# --- Building it ---

## Makes it in the arena: what robots bump into, and, if anyone is watching, what it looks like.
static func build(arena: RCArena, solid: StaticBody3D, looks: bool) -> void:
	_source()
	_ground(arena, solid, looks)
	if PIECES:
		_pieces(arena, solid, looks)

	# The water, everywhere: the ground's above it but in the river. The canyon comes with its own.
	if looks and not _canyon():
		var water := StandardMaterial3D.new()
		water.albedo_color = Color(0.06, 0.15, 0.16)
		water.roughness = 0.08
		water.metallic_specular = 0.7
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(GROUND_SIZE, GROUND_SIZE)
		mesh.material = water
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.position = Vector3(0, WATER, 0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		arena.add_child(node)

	# Invisible walls round the edge.
	var walls := BOUNDS.grow(1.0)
	walls.size.y = RCArena.WALL_HEIGHT
	for axis in [0, 2]:
		for end in 2:
			var wall := walls
			wall.size[axis] = 1.0
			if end:
				wall.position[axis] = walls.end[axis] - 1.0
			RCRobot.add_box(solid, wall)

# The bridges, the fort, the domes and the crates.
static func _pieces(arena: RCArena, solid: StaticBody3D, looks: bool) -> void:
	var steel := RCModels.lit(STEEL, 0.4, 0.6)
	var dark := RCModels.lit(DARK, 0.2, 0.7)
	var cover := RCModels.lit(COVER, 0.0, 0.8)

	# The bridges, sloping where their ends are at different heights, with railings.
	for bridge in _bridges:
		var from: Vector2 = bridge.from
		var to: Vector2 = bridge.to
		var low := Vector3(from.x, bridge.ends[0], (from.y + to.y) / 2.0)
		var high := Vector3(to.x, bridge.ends[1], low.z)
		var length := Vector2(high.x - low.x, high.y - low.y).length()
		var slope := atan2(high.y - low.y, high.x - low.x)
		var width := to.y - from.y
		var down := Vector3(sin(slope), -cos(slope), 0) * 0.5 # the deck's middle is half its thickness below the top
		arena.block((low + high) / 2.0 + down, Vector3(length, 1, width), steel, true, 0.0, slope)
		for edge: float in [-1, 1]:
			arena.block((low + high) / 2.0 + Vector3(-sin(slope), cos(slope), 0) * 0.5 + Vector3(0, 0, edge * (width / 2.0 - 0.2)),
				Vector3(length, 1.0, 0.4), dark, true, 0.0, slope)
		for x: float in [lerpf(low.x, high.x, 0.33), lerpf(low.x, high.x, 0.67)]: # pillars down into the water
			var top := lerpf(low.y, high.y, (x - low.x) / (high.x - low.x)) - 1.0
			arena.block(Vector3(x, (top - 15.0) / 2.0, low.z), Vector3(7, top + 15.0, 7), dark)

	# The domes in the bases, in each team's colour, with somewhere to hide either side of where robots start.
	for team in 2:
		var side := -1.0 if team == RCArena.YOURS else 1.0
		var middle := Vector3(side * -DOME.x, surface(side * -DOME.x, DOME.z), DOME.z)
		var shape := SphereShape3D.new()
		shape.radius = DOME_SIZE
		RCRobot.add_shape(solid, shape, Transform3D(Basis(), middle))
		if looks:
			var mesh := SphereMesh.new() # half of it under the ground
			mesh.radius = DOME_SIZE
			mesh.height = DOME_SIZE * 2.0
			var glass := RCModels.lit(TEAM_COLORS[team], 0.3, 0.3)
			glass.emission_enabled = true
			glass.emission = TEAM_COLORS[team] * 0.5
			mesh.material = glass
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.position = middle
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			arena.add_child(node)
		for spot: Vector2 in [Vector2(250, -22), Vector2(250, 14), Vector2(275, -34), Vector2(275, 24)]:
			var x := side * spot.x
			arena.block(Vector3(x, surface(x, spot.y) + 1.5, spot.y), Vector3(3, 3, 8), cover)

	# The fort: a low wall round its top, open where the bridges come in, a tower in the middle, and cover.
	for i in 44:
		var angle := (i + 0.5) * TAU / 44.0
		var at := FORT + Vector3(cos(angle), 0, sin(angle)) * FORT_WALL
		if absf(at.z - GATES) < 14.0:
			continue
		arena.block(at + Vector3(0, ground(at.x, at.z) + 0.9, 0), Vector3(5.6, 1.8, 1.2), dark, true, -angle - PI / 2.0)
	var top := ground(FORT.x, FORT.z)
	arena.block(FORT + Vector3(0, top + 4.0, 0), Vector3(9, 10, 9), dark)
	for spot: Vector2 in [Vector2(-15, -30), Vector2(15, -30), Vector2(-15, 18), Vector2(15, 18)]:
		arena.block(Vector3(spot.x, ground(spot.x, spot.y) + 1.5, spot.y), Vector3(4, 3, 2), cover)
	for side: float in [-1, 1]:
		for spot: Vector2 in [Vector2(200, -150), Vector2(165, -185), Vector2(237.5, 190), Vector2(195, 225)]:
			var x := side * spot.x
			arena.block(Vector3(x, ground(x, spot.y) + 1.5, spot.y), Vector3(3, 3, 3), cover)

static func _ground(arena: RCArena, solid: StaticBody3D, looks: bool) -> void:
	if _canyon():
		var canyon := HeightMapShape3D.new()
		canyon.map_width = GROUND_SIZE
		canyon.map_depth = GROUND_SIZE
		canyon.map_data = _ground_heights
		RCRobot.add_shape(solid, canyon, Transform3D(Basis(), Vector3(-0.5, 0, -0.5))) # its middle is between points
		if looks:
			var land: Node3D = load(LAND).instantiate()
			arena.add_child(land)
			_far(arena, GROUND_END)
			_rocks(arena, solid, land.get_child(0).mesh.surface_get_material(0))
		else:
			_rocks(arena, solid, null)
		return
	var shape := HeightMapShape3D.new()
	shape.map_width = _count
	shape.map_depth = _count
	var scaled := _heights.duplicate()
	for k in scaled.size():
		scaled[k] /= STEP # the shape's points are 1 apart, so it's scaled up by STEP all round
	shape.map_data = scaled
	RCRobot.add_shape(solid, shape, Transform3D(Basis().scaled(Vector3.ONE * STEP), Vector3.ZERO))
	if not looks:
		return
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	points.resize(_count * _count)
	normals.resize(_count * _count)
	uvs.resize(_count * _count)
	for j in _count:
		for i in _count:
			var k := j * _count + i
			var dx := _at(i + 1, j) - _at(i - 1, j)
			var dz := _at(i, j + 1) - _at(i, j - 1)
			points[k] = Vector3(-EXTENT + i * STEP, _heights[k], -EXTENT + j * STEP)
			normals[k] = Vector3(-dx, 2.0 * STEP, -dz).normalized()
			uvs[k] = Vector2(float(i) / (_count - 1), float(j) / (_count - 1))
	var order := PackedInt32Array()
	for j in _count - 1:
		for i in _count - 1:
			var k := j * _count + i
			order.append_array([k, k + 1, k + _count, k + 1, k + _count + 1, k + _count])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var look := StandardMaterial3D.new()
	look.albedo_texture = load(LOOK)
	look.roughness = 0.95
	mesh.surface_set_material(0, look)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	arena.add_child(node)
	_far(arena, EXTENT)

## The boulders. Anything over about a metre is solid.
static func _rocks(arena: RCArena, solid: StaticBody3D, ground_look: ShaderMaterial) -> void:
	var numbers := FileAccess.get_file_as_bytes(ROCKS).to_float32_array()
	var body := StaticBody3D.new()
	body.collision_layer = solid.collision_layer
	body.collision_mask = solid.collision_mask
	body.physics_material_override = solid.physics_material_override
	var shapes := {}
	var batches := {}
	for k in range(0, numbers.size(), ROCK_NUMBERS):
		var size := numbers[k + 6]
		var kind := int(numbers[k + 7])
		var at := Transform3D(Basis.from_euler(Vector3(numbers[k + 4], 0, numbers[k + 5])) * Basis(Vector3.UP, numbers[k + 3]), Vector3(numbers[k], numbers[k + 1], numbers[k + 2]))
		if size >= 0.5:
			var which := Vector2(kind, size)
			if not shapes.has(which):
				var shape := ConvexPolygonShape3D.new()
				shape.points = Transform3D(Basis().scaled(Vector3.ONE * size), Vector3.ZERO) * arena.boulder_points(kind)
				shapes[which] = shape
			RCRobot.add_shape(body, shapes[which], at)
		if ground_look:
			var grade := 0 if size < 0.5 else 1 if size < 1.5 else 2
			if grade == 0:
				kind %= 3 # stones needn't be so different
			var batch := Vector4i(floori(at.origin.x / ROCK_AREA), floori(at.origin.z / ROCK_AREA), kind, grade)
			if not batches.has(batch):
				batches[batch] = []
			batches[batch].append(at.scaled_local(Vector3.ONE * size))
	arena.add_child(body)
	if not ground_look:
		return
	var meshes: Array[Mesh] = []
	for kind in 6:
		meshes.append(arena.boulder(kind).duplicate())
		var look := ShaderMaterial.new()
		look.shader = load("res://maps/canyon_rock.gdshader")
		look.set_shader_parameter("shape", load("res://rocks/boulder_%d_shape.png" % kind))
		look.set_shader_parameter("stone", load("res://rocks/rock_color.png"))
		look.set_shader_parameter("bumps", load("res://rocks/rock_normal.png"))
		for same: String in ["noise", "baked", "middle", "size"]:
			look.set_shader_parameter(same, ground_look.get_shader_parameter(same))
		meshes[kind].surface_set_material(0, look)
	for batch: Vector4i in batches:
		var all: Array = batches[batch]
		var middle := Vector3((batch.x + 0.5) * ROCK_AREA, 0, (batch.y + 0.5) * ROCK_AREA)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = meshes[batch.z]
		many.instance_count = all.size()
		for i in all.size():
			many.set_instance_transform(i, Transform3D(all[i].basis, all[i].origin - middle))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.position = middle
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if batch.w < 2: # too small to see from far off
			node.visibility_range_end = [150.0, 420.0][batch.w] + ROCK_AREA * 0.5
		if batch.w == 0:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.add_child(node)

# The mountains round the edge, out to the horizon, coarser than the ground inside, which goes inside either side.
static func _far(arena: RCArena, inside: float) -> void:
	var far := inside / 8.0 # metres between points: the edge of the ground is on one of them
	var reach := far * roundf(2048.0 / far)
	var count := int(reach * 2.0 / far) + 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point := func(i: int, j: int) -> Vector3:
		var x := -reach + i * far
		var z := -reach + j * far
		var under := 30.0 if absf(x) < inside and absf(z) < inside else 0.0 # tucked under the ground's edge, so no gap shows
		return Vector3(x, ground(x, z) - under, z)
	for j in count - 1:
		for i in count - 1:
			var x := -reach + (i + 0.5) * far
			var z := -reach + (j + 0.5) * far
			if absf(x) < inside - far and absf(z) < inside - far:
				continue
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				tool.add_vertex(point.call(i + k.x, j + k.y))
	tool.generate_normals()
	var look := ShaderMaterial.new()
	look.shader = load("res://maps/far_hills.gdshader")
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	arena.add_child(node)
