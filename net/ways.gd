class_name RCWays
extends RefCounted
## Everywhere robots can drive on a map, and the way from one place to another: bots go by it (net/wanderer.gd). It's worked out from
## what they'd really bump into, the first time anybody asks, so it's always right however the map's changed. That takes about
## a second, once, however many matches there are: all of them are on the same map, in the same place.

const ROOM := 6.0 # metres the middle of a robot keeps from walls, railings and edges: any more and there is no way through the ship
const TIGHT := 3.75 # and what it can do with to get past somebody. It has to be so many FINEs too
const TALL := 4.0 # and what it needs over its head
const STEEP := 32.0 # degrees
const CLIMB := 0.75 # metres it can go up at once
const CELL := 1.5 # metres across each square of what stand() looks in
const FINE := 0.75 # how closely it looks. ROOM has to be so many of these

const BESIDE: Array[Vector3] = [Vector3(CELL, 0, 0), Vector3(-CELL, 0, 0), Vector3(0, 0, CELL), Vector3(0, 0, -CELL)]

static var _maps := {} # map -> [NavigationServer's map, its region, what's in it, its floors, and its floors right up to TIGHT]

## Works it out, if it hasn't been.
static func ready(arena: RCArena, room := ROOM) -> void:
	if _maps.has(arena.map):
		return
	var ways := NavigationMesh.new()
	ways.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	ways.geometry_collision_mask = RCRobot.WORLD_LAYER
	ways.cell_size = FINE
	ways.cell_height = 0.25
	ways.agent_radius = room
	ways.agent_height = TALL
	ways.agent_max_climb = CLIMB
	ways.agent_max_slope = STEEP
	ways.region_min_size = 40.0
	ways.filter_baking_aabb = RCRiver.BOUNDS
	var solid := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(ways, solid, arena)
	NavigationServer3D.bake_from_source_geometry_data(ways, solid)
	_keep_joined(ways, RCRiver.start_of(0, 0).origin - arena.position)
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, FINE)
	NavigationServer3D.map_set_cell_height(map, 0.25)
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_transform(region, Transform3D(Basis(), arena.position))
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, ways)
	NavigationServer3D.map_force_update(map)
	var tight: NavigationMesh = ways.duplicate()
	tight.agent_radius = TIGHT
	NavigationServer3D.bake_from_source_geometry_data(tight, solid)
	_keep_joined(tight, RCRiver.start_of(0, 0).origin - arena.position)
	_maps[arena.map] = [map, region, ways, _floors(ways), _floors(tight)]

# Drops the riverbed, and everything there's no way to from there, such as the tops of containers, so nobody's ever sent to one.
static func _keep_joined(ways: NavigationMesh, start: Vector3) -> void:
	var points := ways.get_vertices()
	var beside := {} # edge -> the areas on it
	var nearest_ := -1
	var away := INF
	for i in ways.get_polygon_count():
		var area := ways.get_polygon(i)
		if _is_under(area, points):
			continue
		for k in area.size():
			var a := area[k]
			var b := area[(k + 1) % area.size()]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			if not beside.has(edge):
				beside[edge] = []
			beside[edge].append(i)
			if points[a].distance_squared_to(start) < away:
				away = points[a].distance_squared_to(start)
				nearest_ = i
	var joined := {}
	var next := [nearest_] if nearest_ >= 0 else []
	while next:
		var i: int = next.pop_back()
		if joined.has(i):
			continue
		joined[i] = true
		var area := ways.get_polygon(i)
		for k in area.size():
			for other: int in beside[Vector2i(mini(area[k], area[(k + 1) % area.size()]), maxi(area[k], area[(k + 1) % area.size()]))]:
				if not joined.has(other):
					next.append(other)
	var kept := joined.keys().map(func(i: int) -> PackedInt32Array: return ways.get_polygon(i))
	ways.clear_polygons()
	for area: PackedInt32Array in kept:
		ways.add_polygon(area)

static func _is_under(area: PackedInt32Array, points: PackedVector3Array) -> bool:
	var height := 0.0
	for i in area:
		height += points[i].y
	return height / area.size() < RCRiver.WATER + 0.3

# How high the floors are in each square: asking the navigation server's slow, and bots ask all the time.
static func _floors(ways: NavigationMesh) -> Dictionary:
	var floors := {}
	var points := ways.get_vertices()
	for i in ways.get_polygon_count():
		var area := ways.get_polygon(i)
		for k in range(1, area.size() - 1):
			var a := points[area[0]]
			var b := points[area[k]]
			var c := points[area[k + 1]]
			var flat := [Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)]
			var whole: float = (flat[1] - flat[0]).cross(flat[2] - flat[0])
			if absf(whole) < 0.001:
				continue
			for x in range(ceili(minf(a.x, minf(b.x, c.x)) / CELL), floori(maxf(a.x, maxf(b.x, c.x)) / CELL) + 1):
				for z in range(ceili(minf(a.z, minf(b.z, c.z)) / CELL), floori(maxf(a.z, maxf(b.z, c.z)) / CELL) + 1):
					var at: Vector2 = Vector2(x, z) * CELL
					var by_b: float = (at - flat[0]).cross(flat[2] - flat[0]) / whole
					var by_c: float = (flat[1] - flat[0]).cross(at - flat[0]) / whole
					if by_b < -0.001 or by_c < -0.001 or by_b + by_c > 1.001:
						continue
					var square := Vector2i(x, z)
					if not floors.has(square):
						floors[square] = PackedFloat32Array()
					var height := a.y + (b.y - a.y) * by_b + (c.y - a.y) * by_c
					if height > RCRiver.WATER + 0.3:
						floors[square].append(height)
	return floors

## The way there, corner by corner, both ends included. It ends as near as it can get.
static func way(arena: RCArena, from: Vector3, to: Vector3) -> PackedVector3Array:
	ready(arena)
	return NavigationServer3D.map_get_path(_maps[arena.map][0], from, to, true)

## Whether a robot could drive straight there. It can come a bit nearer to walls and edges than ROOM, but not much, or it'd go over one at speed.
static func is_open(arena: RCArena, from: Vector3, to: Vector3) -> bool:
	var steps := maxi(ceili(from.distance_to(to) / (CELL * 2.0)), 1) # bots ask this all the time, and nothing they could fall off's any narrower
	var height := from.y
	for i in range(1, steps + 1):
		var at := from.lerp(to, float(i) / steps)
		at.y = height
		var on := stand(arena, at, 1.5)
		for k in 4:
			if on.is_finite():
				break
			on = stand(arena, at + BESIDE[k], 1.5)
		if not on.is_finite():
			return false
		height = on.y
	return true

## Where a robot can stand there, on a floor no further than so many metres above or below, or INF if it can't.
## Tight is with only just room.
static func stand(arena: RCArena, at: Vector3, within := 3.0, tight := false) -> Vector3:
	ready(arena)
	var from := at - arena.position
	var floors: Dictionary = _maps[arena.map][4 if tight else 3]
	var best := Vector3.INF
	for height: float in floors.get(Vector2i(roundi(from.x / CELL), roundi(from.z / CELL)), PackedFloat32Array()):
		if absf(height - from.y) < within:
			within = absf(height - from.y)
			best = Vector3(at.x, height + arena.position.y, at.z)
	return best
