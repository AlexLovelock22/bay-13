class_name RCRiver
extends RefCounted
## The river: the map team deathmatch is played on, a block-out of the concept the user made with Meshy. A river runs down
## the middle, north to south, with an island fort in it; each team's base is on a raised square either side, with a hill
## to the north and south of it. Three ways across: the bridge at the north end, the two bridges to the fort, and the
## bridge at the south end. Robots float in the river (RCRobot.FLOAT_DEPTH).
## The ground comes from the Meshy model (tools/river_bake.py, then tools/river_from_meshy.py): how high it is is in
## maps/river.json, what it looks like from above in maps/river_ground.png. The model's left half is used for both sides.
## Everything is in metres: x to the right (the base of the team called YOURS is on the left), y up from the water, z south.
## It's the same for everyone: nothing here may depend on chance or on the computer.

## The same code runs more than one map: SITES has what's different about each, and use() goes over to one of them. In
## capitals here are the current one's.
const SITES := {
	"river": { "place": Vector3(0, 0, 2560), "file": "canyon", "extent": 424.0, "base": Vector2(280, -5), "bigger": 1.0 },
	"yard": { "place": Vector3(0, 0, -2560), "file": "yard", "extent": 343.0, "base": Vector2(216, 31), "bigger": 1.21 }, # the wreck: build/yard.gd
}
## How many times bigger each is made than it's drawn. Everything in here, build/yard.gd and what they use is as drawn, and so are the ground, the
## shade and the notes kept in maps/. It all goes into RCArena.scene, which is that much bigger, and what's solid is made to match. The river's
## surface stays as high as it was. From outside, use real(), ground_here() and surface_here(). Only the map grows, not robots.
static var as_drawn := false # for tools that make what's kept: 1.0 whatever the map
static var site := "river"
static var _kept := {} # what's been loaded or made for the others
static var BASE := Vector2(280, -5) # the middle of the right base
static var PLACE := Vector3(0, 0, 2560) # well away from the hangar and the test area
## The ground: the canyon from the user's World Machine heightmap. "Update map.bat" makes both of these from it.
static var HEIGHTS := "res://maps/canyon.heights" # how high it is, a metre apart: a compressed list of 32-bit numbers
static var LAND := "res://maps/canyon.scn" # what it looks like
const GROUND_SIZE := 1024 # points across. The first is GROUND_SIZE / 2 metres left of the middle
static var ROCKS := "res://maps/canyon.rocks" # its boulders: for each, ROCK_NUMBERS numbers: where, how it's turned (round, then tipped along x and z), its size and which boulder
const ROCK_NUMBERS := 8
static var PLANTS := "res://maps/canyon.plants" # what grows there, if anything: for each, PLANT_NUMBERS numbers: where, how it's turned, its size and which of PLANT_KINDS
const PLANT_NUMBERS := 6
const PLANT_KINDS := ["Scrub0", "Scrub1", "Scrub2", "Grass0", "Grass1", "Pine0", "Pine1", "Broad0", "Broad1"] # tools/make_plants.py's
const SOLID_ROCK := 1.0 # the size a boulder has to be for robots to bump into it
const LEDGES := ["ledge_0", "ledge_1", "ledge_2"] # the yard has these after its 6 boulders (tools/make_ledges.py)
const ROCK_AREA := 128.0 # they're drawn an area of this many metres at a time
const GROUND_END := 510.0 # how far from the middle the mountains round it take over
## The bridges, fort, domes and crates of the generated block-out. Off: they don't fit the canyon.
const PIECES := false
static var EXTENT := 424.0 # how far the ground goes either side of the middle
static var BOUNDS := AABB(Vector3(-EXTENT, -25, -EXTENT), Vector3(EXTENT * 2, 500, EXTENT * 2))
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

## The main ways across: places, and which of them robots can drive between. Bots choose a way over by these and find their own way between them
## (net/wanderer.gd), and on the yard no boulders are put on them. Only the left side's: the right's are the same,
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

## Goes over to another map. Arenas do it when they're made and opened, so there's only ever one in use.
static func use(map: String) -> void:
	if map == site:
		return
	_kept[site] = [_ground_heights, water_look, water_node]
	site = map
	var its: Dictionary = SITES[map]
	PLACE = its.place
	BASE = its.base
	EXTENT = its.extent
	var far := EXTENT * bigger()
	BOUNDS = AABB(Vector3(-far, -25, -far), Vector3(far * 2, 500, far * 2)) # as it really is
	HEIGHTS = "res://maps/%s.heights" % its.file
	LAND = "res://maps/%s.scn" % its.file
	ROCKS = "res://maps/%s.rocks" % its.file
	PLANTS = "res://maps/%s.plants" % its.file
	var was: Array = _kept.get(map, [PackedFloat32Array(), null, null])
	_ground_heights = was[0]
	water_look = was[1]
	water_node = was[2]

static var _noise: FastNoiseLite
static var _massifs: FastNoiseLite # where the mountains are, under their ridges
static var _data := {}
static var _heights := PackedFloat32Array()
static var _count := 0
static var _ground_heights := PackedFloat32Array()
## The waves (maps/waves.gdshaderinc has the same): which way each runs, x and z, how long it is and how high, and where it starts.
const WAVES: Array[Array] = [[0.30, 0.95, 17.0, 0.060, 0.0], [-0.62, 0.78, 8.5, 0.042, 1.7], [0.85, 0.52, 5.2, 0.024, 4.1], [-0.20, -0.98, 3.3, 0.013, 2.6]]
const CALM := 0.55 # and how much slower they go than real ones
const BLASTS := 32 # hoverblades and thrusters blowing on it, that the shader dents it for
const BOATS := 16 # robots in the water that the river's shader draws a wake for (maps/river_water.gdshader)
const RIPPLES := 32 # and places shots have gone in, that it draws ripples from
static var ripples: Array[Dictionary] = []
static var most_ripples := RIPPLES # RCEffects.set_detail
## The river's material, if anyone's watching: RCArena.draw tells it where robots are in the water.
static var water_look: ShaderMaterial
static var water_node: MeshInstance3D # it's a grid round the camera, fine near it and coarse far off, that goes where it goes

## How far above or below its level the river's surface is there, in the world, at that time (clock()).
static func wave(x: float, z: float, time: float) -> float:
	var height := 0.0
	for w: Array in WAVES:
		var k: float = TAU / w[2]
		height += w[3] * sin(k * (w[0] * x + w[1] * z) - sqrt(9.8 * k) * CALM * time + w[4])
	return height

## Something's gone into the river there: ripples spread from it. Shots landing together share one set.
static func ripple(at: Vector3, size: float) -> void:
	var now := clock()
	for r in ripples:
		if now - r.born < 0.25 and r.at.distance_squared_to(at) < 0.5 + size * 0.5:
			r.size = minf(maxf(r.size, size) + minf(r.size, size) * 0.15, 5.0)
			return
	while ripples.size() >= most_ripples:
		ripples.pop_front()
	ripples.append({ at = at, born = now, size = size })

## How many seconds they last: the shader has the same.
static func ripple_life(size: float) -> float:
	return 1.6 + 1.1 * sqrt(size)

## Tells the shader about them, and forgets any that have died away.
static func draw_ripples() -> void:
	var now := clock()
	ripples = ripples.filter(func(r: Dictionary) -> bool: return now - r.born < ripple_life(r.size))
	var sent := PackedVector4Array()
	for r in ripples:
		sent.append(Vector4(r.at.x, r.at.z, now - r.born, r.size))
	water_look.set_shader_parameter("ripple_count", sent.size())
	sent.resize(RIPPLES)
	water_look.set_shader_parameter("ripples", sent)

## The waves' time, the same for the physics and the drawing.
static func clock() -> float:
	return Time.get_ticks_msec() * 0.001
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

static func bigger() -> float:
	return 1.0 if as_drawn else SITES[site].bigger

## Where the drawing goes, from the middle of the map.
static func lie() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * bigger()), Vector3(0, WATER * (1.0 - bigger()), 0))

## Where a place in the drawing really is, from the middle of the map.
static func real(at: Vector3) -> Vector3:
	return lie() * at

## How high the ground really is there, and how high you'd be driving.
static func ground_here(x: float, z: float) -> float:
	return WATER + (ground(x / bigger(), z / bigger()) - WATER) * bigger()

static func surface_here(x: float, z: float) -> float:
	return WATER + (surface(x / bigger(), z / bigger()) - WATER) * bigger()

## How high the ground is there, in the drawing.
static func ground(x: float, z: float) -> float:
	if _canyon():
		var edge := Vector2(clampf(x, -GROUND_END, GROUND_END), clampf(z, -GROUND_END, GROUND_END))
		var past := Vector2(x, z).distance_to(edge) # past its edge, mountains rising from it
		var valley := 1.0 # and none in the way of the yard's river, whose gorge goes on from the edge
		if site == "yard" and z < -GROUND_END:
			var off := x - _course(z)
			valley = maxf(smoothstep(130.0, 520.0 + (-z - GROUND_END) * 0.45, absf(off)), smoothstep(2200.0, 5200.0, -z)) # wider further off
			edge.x = clampf(lerpf(off + _course(-GROUND_END), x, smoothstep(180.0, 480.0, absf(off))), -GROUND_END, GROUND_END)
		var a := edge + Vector2.ONE * GROUND_SIZE / 2.0
		var k := int(a.y) * GROUND_SIZE + int(a.x)
		var over := a - a.floor()
		var here := lerpf(lerpf(_ground_heights[k], _ground_heights[k + 1], over.x),
			lerpf(_ground_heights[k + GROUND_SIZE], _ground_heights[k + GROUND_SIZE + 1], over.x), over.y)
		if site == "yard" and z < -GROUND_END: # the gorge comes to an end before the water does
			here = lerpf(here, maxf(here, 80.0), smoothstep(1700.0, 2500.0, -z))
		return here if past == 0.0 else here + _mountains(x, z, past) * valley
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
		height = maxf(height, 62.5) + _mountains(x, z, beyond)
	return height

## The yard's river, past the north edge of its ground: how far east its middle is, for how far north (tools/shape_yard.py has
## it up to there).
const COURSE: Array[Vector2] = [Vector2(510, 48), Vector2(700, -4), Vector2(1000, -50), Vector2(1500, -90), Vector2(2600, -170)]

static func _course(z: float) -> float:
	for i in range(1, COURSE.size()):
		if -z < COURSE[i].x:
			return lerpf(COURSE[i - 1].y, COURSE[i].y, smoothstep(COURSE[i - 1].x, COURSE[i].x, -z))
	return COURSE[-1].y

# How high the land round the map rises above its edge, that far past it: low hills, then ranges of mountains from about
# a kilometre out, their ridges and peaks taller further off.
static func _mountains(x: float, z: float, past: float) -> float:
	if not _noise:
		_noise = FastNoiseLite.new()
		_noise.seed = 1313
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.0005
		_noise.fractal_type = FastNoiseLite.FRACTAL_NONE # the layers are added up below
		_noise.domain_warp_enabled = true
		_noise.domain_warp_amplitude = 380.0
		_noise.domain_warp_frequency = 0.0005
		_massifs = FastNoiseLite.new()
		_massifs.seed = 77
		_massifs.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_massifs.frequency = 0.00035
		_massifs.fractal_octaves = 2
	# Ridges: layers of noise folded into crests, rounded off at the top, the finer ones only where the bigger ones are
	# high. The finest fades out far off, where the mesh's points are too far apart to show it without jagged edges.
	var away := Vector2(x, z).length()
	var ridges := 0.0
	var most := 0.0
	var weight := 1.0
	var size := 1.0
	for layer in 3:
		var n := _noise.get_noise_2d(x * pow(2.1, layer), z * pow(2.1, layer))
		var crest := 1.0 - sqrt(n * n + 0.015)
		crest *= crest * weight
		weight = clampf(crest * 1.6, 0.0, 1.0)
		var shown := size * (1.0 - smoothstep(1800.0, 3200.0, away) if layer == 2 else 1.0)
		ridges += crest * shown
		most += shown * 0.78
		size *= 0.45
	ridges = clampf(ridges / most, 0.0, 1.0)
	# Hills first, like the map's own ground: flat-topped, stepping up in cliffs.
	# Some are rounded, grassy hills instead. The steps are at different heights from one hill to the next.
	var rise := minf(past, 600.0) * 0.13 + ridges * minf(past * 0.12, 80.0) + _massifs.get_noise_2d(x * 9.0, z * 9.0) * minf(past * 0.05, 14.0)
	var shift := (_massifs.get_noise_2d(x * 3.0 + 500.0, z * 3.0) * 0.5 + 0.5) * HILL_STEP
	var steps := (rise + shift) / HILL_STEP
	var stepped := HILL_STEP * (floorf(steps) + smoothstep(0.84, 0.97, steps - floorf(steps))) - shift
	var mesas := smoothstep(-0.1, 0.3, _massifs.get_noise_2d(x * 2.0 - 900.0, z * 2.0))
	var hills := lerpf(rise, maxf(stepped, 0.0), mesas * (1.0 - smoothstep(700.0, 1400.0, past))) # into the mountains' slopes
	var massif := clampf(_massifs.get_noise_2d(x, z) * 0.8 + 0.6, 0.0, 1.0)
	if site == "yard": # lower, so the mountains show over them
		hills *= 0.5
	return hills + massif * massif * (0.3 + 0.7 * ridges) * smoothstep(900.0, 2600.0, past) * 1300.0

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

## Where a team's robots start, in a line across their base in front of its dome, facing the other one. The base is only wide enough for seven, so any
## more are in a second line in front of them.
static func start_of(team: int, slot: int) -> Transform3D:
	var side := -1.0 if team == RCArena.YOURS else 1.0
	var line := slot / 7
	slot %= 7
	var out := side * (BASE.x * bigger() - line * 10.0)
	var aside := BASE.y * bigger() + (slot + 1) / 2 * 7.0 * (1 if slot % 2 else -1)
	var facing := Basis(Vector3.UP, -side * PI / 2.0) # robots face +z unturned
	return Transform3D(facing, PLACE + Vector3(out, surface_here(out, aside), aside))

## Every place bots go, as they really are, by name, with which they go on to. The right side's names begin with +.
static func paths() -> Dictionary:
	var all := {}
	var routes: Dictionary = RCYard.PATHS if site == "yard" else PATHS
	for named: String in routes:
		var spot: Vector2 = routes[named][0]
		var place := Vector3(spot.x, surface(spot.x, spot.y), spot.y)
		if site == "yard" and RCYard.STANDS.has(named):
			place.y = RCYard.STANDS[named]
		var next: Array = routes[named][1]
		var mirrored := next.map(func(other: String) -> String: return other.substr(1) if other.begins_with("+") else "+" + other)
		if place.x == 0.0:
			all[named] = [place, next + mirrored.filter(func(other: String) -> bool: return not other in next)]
		else:
			all[named] = [place, next]
			all["+" + named] = [Vector3(-place.x, place.y, place.z), mirrored]
	for named: String in all: # the ones in the middle are only listed once
		all[named][1] = all[named][1].map(func(other: String) -> String:
			return other.substr(1) if other.begins_with("+") and not all.has(other) else other)
		all[named][0] = real(all[named][0])
	return all

# --- Building it ---

## Makes it in the arena: what robots bump into, and, if anyone is watching, what it looks like.
static func build(arena: RCArena, solid: StaticBody3D, looks: bool) -> void:
	_source()
	# Out of the world while it's put together: in it, everything it's made of is worked out again for each shape that's added.
	PhysicsServer3D.body_set_space(solid.get_rid(), RID())
	arena.scene.transform = lie()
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
		arena.scene.add_child(node)

	_grow(solid)
	PhysicsServer3D.body_set_space(solid.get_rid(), solid.get_world_3d().space)
	var round_it := PackedVector2Array()
	for corner in RCYard.outline():
		round_it.append(corner * bigger())
	arena.edge.enclose(round_it if arena.map == "yard" else RCField.box(BOUNDS), looks, arena.position.y + WATER)

# Makes what's solid as big as what's drawn. (Not by being in RCArena.scene: physics bodies can't be bigger themselves, only their shapes.)
static func _grow(body: StaticBody3D) -> void:
	for node in body.get_children():
		if node is CollisionShape3D:
			node.transform = lie() * node.transform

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
			arena.scene.add_child(node)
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
		water_look = null
		if looks:
			var land: Node3D = load(LAND).instantiate()
			arena.scene.add_child(land)
			var water := land.get_node_or_null("Water") as MeshInstance3D
			water_node = water
			if water:
				water_look = water.mesh.material as ShaderMaterial
				water.mesh = _water_grid()
				water.mesh.surface_set_material(0, water_look)
				water.scale = Vector3.ONE / bigger() # its waves are as high as robots think
			_far(arena, GROUND_END)
			_rocks(arena, solid, land.get_child(0).mesh.surface_get_material(0))
			_plants(arena, land.get_child(0).mesh.surface_get_material(0))
			if site == "yard":
				RCGrass.build(arena, land.get_child(0).mesh.surface_get_material(0), _ground_heights, GROUND_SIZE)
		else:
			_rocks(arena, solid, null)
		RCBridges.build(arena, solid, looks)
		if site == "yard":
			RCYard.build(arena)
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
	arena.scene.add_child(node)
	_far(arena, EXTENT)

## The boulders. Only big ones, about 2.4 m across and up, are solid: robots drive through smaller ones.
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
		if size >= SOLID_ROCK:
			var which := Vector2(kind, size)
			if not shapes.has(which):
				var shape := ConvexPolygonShape3D.new()
				shape.points = Transform3D(Basis().scaled(Vector3.ONE * size), Vector3.ZERO) * arena.boulder_points(kind)
				shapes[which] = shape
			RCRobot.add_shape(body, shapes[which], at)
		if ground_look:
			var grade := 2 if kind > 5 else 0 if size < 0.5 else 1 if size < 1.5 else 2
			if grade == 0:
				kind %= 3 # stones needn't be so different
			var batch := Vector4i(floori(at.origin.x / ROCK_AREA), floori(at.origin.z / ROCK_AREA), kind, grade)
			if not batches.has(batch):
				batches[batch] = []
			batches[batch].append(at.scaled_local(Vector3.ONE * size))
	_grow(body)
	arena.add_child(body)
	if not ground_look:
		return
	for kind in 6 + (LEDGES.size() if site == "yard" else 0):
		arena.stones.append(arena.boulder(kind).duplicate())
		var look := ShaderMaterial.new()
		look.shader = load("res://maps/canyon_rock.gdshader")
		if kind < 6:
			look.set_shader_parameter("shape", load("res://rocks/boulder_%d_shape.png" % kind))
		look.set_shader_parameter("hewn", kind >= 6)
		look.set_shader_parameter("stone", load("res://rocks/rock_color.png" if kind < 6 else "res://maps/textures/rock_look.webp"))
		look.set_shader_parameter("bumps", load("res://rocks/rock_normal.png"))
		for same: String in ["noise", "baked", "middle", "size"]:
			look.set_shader_parameter(same, ground_look.get_shader_parameter(same))
		arena.stones[kind].surface_set_material(0, look)
	for batch: Vector4i in batches:
		var all: Array = batches[batch]
		var middle := Vector3((batch.x + 0.5) * ROCK_AREA, 0, (batch.y + 0.5) * ROCK_AREA)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = arena.stones[batch.z]
		many.instance_count = all.size()
		many.buffer = _placed(all, middle)
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.position = middle
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if batch.w < 2: # too small to see from far off
			node.visibility_range_end = [150.0, 420.0][batch.w] + ROCK_AREA * 0.5
		if batch.w == 0:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.scene.add_child(node)

const CRAG := 9 # kinds of stone from here on are RCArena.crag()'s
## One more stone, by itself: a boulder, or from 6 on a ledge.
static func stone(arena: RCArena, kind: int, at: Transform3D, size: float) -> void:
	if arena.fx.draws:
		var node := MeshInstance3D.new()
		node.mesh = arena.crag(kind - CRAG)[0] if kind >= CRAG else arena.stones[kind]
		node.transform = at.scaled_local(Vector3.ONE * size)
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if kind < 6 and size < 1.5: # as those strewn about: too small to see from far off
			node.visibility_range_end = 150.0 if size < 0.5 else 420.0
			if size < 0.5:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.scene.add_child(node)
	if size >= SOLID_ROCK or kind >= CRAG:
		var shape := ConvexPolygonShape3D.new()
		shape.points = Transform3D(Basis().scaled(Vector3.ONE * size), Vector3.ZERO) * (arena.crag(kind - CRAG)[1] as PackedVector3Array if kind >= CRAG else arena.boulder_points(kind))
		RCRobot.add_shape(arena._solid, shape, at)

# Where they all are, from the middle, as a MultiMesh keeps it. Handing it over all at once is far quicker than one at a time.
static func _placed(all: Array, middle: Vector3) -> PackedFloat32Array:
	var made := PackedFloat32Array()
	made.resize(all.size() * 12)
	var k := 0
	for one: Transform3D in all:
		var at := one.origin - middle
		for row in 3:
			made[k] = one.basis.x[row]
			made[k + 1] = one.basis.y[row]
			made[k + 2] = one.basis.z[row]
			made[k + 3] = at[row]
			k += 4
	return made

## What grows there. Only looks: robots drive through it.
static func _plants(arena: RCArena, ground_look: ShaderMaterial) -> void:
	if not FileAccess.file_exists(PLANTS):
		return
	var numbers := FileAccess.get_file_as_bytes(PLANTS).to_float32_array()
	var kit: Node = load("res://maps/plants/plants.glb").instantiate()
	var meshes: Array[Mesh] = []
	for named: String in PLANT_KINDS:
		var mesh: Mesh = (kit.find_child(named, true, false) as MeshInstance3D).mesh.duplicate()
		var look := ShaderMaterial.new()
		look.shader = load("res://maps/plants.gdshader")
		look.set_shader_parameter("look", load("res://maps/plants/plants.png"))
		look.set_shader_parameter("sun_slack", 0.8) # the sun gets a way in among its leaves
		for same: String in ["noise", "baked", "middle", "size"]:
			look.set_shader_parameter(same, ground_look.get_shader_parameter(same))
		if named.begins_with("Pine") or named.begins_with("Broad"):
			look.set_shader_parameter("bends", 0.018)
			look.set_shader_parameter("dries", 0.35)
			look.set_shader_parameter("shut", 0.7)
		else:
			look.set_shader_parameter("low", true)
			arena.grows.append(look)
		mesh.surface_set_material(0, look)
		meshes.append(mesh)
	kit.free()
	var batches := {}
	for k in range(0, numbers.size(), PLANT_NUMBERS):
		var kind := int(numbers[k + 5])
		var area := 64.0 if kind < 3 else 32.0 if kind < 5 else 256.0
		var batch := Vector3i(floori(numbers[k] / area), floori(numbers[k + 2] / area), kind)
		if not batches.has(batch):
			batches[batch] = []
		batches[batch].append(Transform3D(Basis(Vector3.UP, numbers[k + 3]).scaled(Vector3.ONE * numbers[k + 4]), Vector3(numbers[k], numbers[k + 1], numbers[k + 2])))
	for batch: Vector3i in batches:
		var all: Array = batches[batch]
		var area := 64.0 if batch.z < 3 else 32.0 if batch.z < 5 else 256.0
		var middle := Vector3((batch.x + 0.5) * area, (all[0] as Transform3D).origin.y, (batch.y + 0.5) * area)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = meshes[batch.z]
		many.instance_count = all.size()
		many.buffer = _placed(all, middle)
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.position = middle
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if batch.z < 5: # too small to see from far off
			node.extra_cull_margin = 3.0 # a slider can make them bigger
			node.visibility_range_end = (340.0 if batch.z < 3 else 150.0) + area * 0.5
		if batch.z in [3, 4]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.scene.add_child(node)

# The mountains round the edge, out to the horizon, coarser than the ground inside, which goes inside either side.
## Rings round the middle, closer together near it, out past the edge of the map. The waves move it up and down.
static func _water_grid() -> ArrayMesh:
	var around := 192
	var points := PackedVector3Array([Vector3.ZERO])
	var order := PackedInt32Array()
	var radius := 0.25
	var rings := 0
	while radius < 2600.0:
		for i in around:
			var angle := TAU * i / around
			points.append(Vector3(cos(angle), 0, sin(angle)) * radius)
		rings += 1
		radius *= 1.045
	for i in around:
		order.append_array([0, 1 + i, 1 + (i + 1) % around]) # facing up
	for ring in rings - 1:
		var inner := 1 + ring * around
		var outer := inner + around
		for i in around:
			var next := (i + 1) % around
			order.append_array([inner + i, outer + i, inner + next, inner + next, outer + i, outer + next])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-2600, -2, -2600), Vector3(5200, 4, 5200))
	return mesh

const MOUNTAINS_AROUND := 2560 # points round the mountains' mesh
const MOUNTAINS_OUT := 256 # and out from the map's edge
const MOUNTAINS_VERSION := 10 # change it when their shape changes, so the copy kept on disk is made again
const SHAPED := 768 # points across the mountains' shape, as tools/make_mountains.py left it
const HILL_STEP := 34.0 # metres from one flat top to the next one up, round the map
const MOUNTAINS_REACH := 6000.0 # metres from the middle

# The mountains round the map: a ring from just under the ground's square edge out to MOUNTAINS_REACH, its points close
# together near the map and further apart away from it.
# It takes a few seconds to work out, so it's kept in user:// for next time.
static func _far(arena: RCArena, inside: float) -> void:
	var shaped := "res://maps/%s.mountains" % site # tools/make_mountains.py
	var check := [MOUNTAINS_VERSION, MOUNTAINS_AROUND, MOUNTAINS_OUT, inside, FileAccess.get_md5(shaped)]
	for i in 64: # the ground's edge, in case the map's been made again
		var turn := TAU * i / 64.0
		check.append(snappedf(ground(cos(turn) * inside, sin(turn) * inside), 0.01))
	var kept := "user://mountains_%x.res" % hash(check)
	var mesh: ArrayMesh = load(kept) if ResourceLoader.exists(kept) else null
	if not mesh:
		mesh = _mountain_mesh(inside, FileAccess.get_file_as_bytes(shaped).decompress(SHAPED * SHAPED * 2, FileAccess.COMPRESSION_DEFLATE) if FileAccess.file_exists(shaped) else PackedByteArray())
		ResourceSaver.save(mesh, kept)
	var look := ShaderMaterial.new()
	look.shader = load("res://maps/far_hills.gdshader")
	look.set_shader_parameter("noise", load("res://maps/textures/ground_noise.png"))
	look.set_shader_parameter("shaped", load("res://maps/textures/%s_mountains.png" % site))
	look.set_shader_parameter("rock_look", load("res://maps/textures/rock_look.webp"))
	look.set_shader_parameter("grass_look", load("res://maps/textures/grass_look.webp"))
	look.set_shader_parameter("lush", 1.0 if site == "yard" else 0.0)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	arena.scene.add_child(node)

# How much higher or lower the slopes there are than ground() has them, once they've stood and been rained on: `shaped` is whole
# metres, SHAPED x SHAPED of them out to MOUNTAINS_REACH.
static func _worn_by(shaped: PackedByteArray, x: float, z: float) -> float:
	if shaped.size() != SHAPED * SHAPED * 2:
		return 0.0
	var u := clampf((x / MOUNTAINS_REACH + 1.0) * SHAPED / 2.0 - 0.5, 0.0, SHAPED - 1.001)
	var v := clampf((z / MOUNTAINS_REACH + 1.0) * SHAPED / 2.0 - 0.5, 0.0, SHAPED - 1.001)
	var k := (int(v) * SHAPED + int(u)) * 2
	return lerpf(lerpf(shaped.decode_s16(k), shaped.decode_s16(k + 2), u - int(u)),
		lerpf(shaped.decode_s16(k + SHAPED * 2), shaped.decode_s16(k + SHAPED * 2 + 2), u - int(u)), v - int(v))

static func _mountain_mesh(inside: float, shaped: PackedByteArray) -> ArrayMesh:
	var points := PackedVector3Array()
	points.resize(MOUNTAINS_AROUND * MOUNTAINS_OUT)
	for a in MOUNTAINS_AROUND:
		var turn := TAU * a / MOUNTAINS_AROUND
		var way := Vector2(cos(turn), sin(turn))
		var edge := inside / maxf(absf(way.x), absf(way.y)) - 20.0
		for k in MOUNTAINS_OUT:
			var out := (exp(2.4 * k / (MOUNTAINS_OUT - 1.0)) - 1.0) / (exp(2.4) - 1.0)
			var p := way * lerpf(edge, MOUNTAINS_REACH, out)
			points[k * MOUNTAINS_AROUND + a] = Vector3(p.x, ground(p.x, p.y) + _worn_by(shaped, p.x, p.y) - (30.0 if k == 0 else 0.0), p.y) # tucked under the ground's edge
	var order := PackedInt32Array()
	for k in MOUNTAINS_OUT - 1:
		for a in MOUNTAINS_AROUND:
			var i := k * MOUNTAINS_AROUND + a
			var next := k * MOUNTAINS_AROUND + (a + 1) % MOUNTAINS_AROUND
			order.append_array([i, i + MOUNTAINS_AROUND, next, next, i + MOUNTAINS_AROUND, next + MOUNTAINS_AROUND])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for k in MOUNTAINS_OUT:
		var inner := maxi(k - 1, 0) * MOUNTAINS_AROUND
		var outer := mini(k + 1, MOUNTAINS_OUT - 1) * MOUNTAINS_AROUND
		for a in MOUNTAINS_AROUND:
			var round_way := points[k * MOUNTAINS_AROUND + (a + 1) % MOUNTAINS_AROUND] - points[k * MOUNTAINS_AROUND + (a + MOUNTAINS_AROUND - 1) % MOUNTAINS_AROUND]
			var out_way := points[outer + a] - points[inner + a]
			var n := round_way.cross(out_way).normalized()
			normals[k * MOUNTAINS_AROUND + a] = n if n.y > 0.0 else -n
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
