@tool
extends EditorScenePostImport
## The import script of the maps' models. Godot makes simpler versions of each for further off, but reckons them metres out when they're
## a few centimetres out, so they'd only be used from kilometres away. This measures how far out each really is, both its shape and
## where its paint is on it, and it's used from where that's about a pixel.

const POINTS := 400 # on the whole one, that are looked for on the simpler one
const BACK := 150 # and the other way
const LEAST := 0.012 # metres
const BENT := Vector2(0.0064, 0.0077) # bridges are modelled straight and bent by their shader (maps/bridge/bend.gdshaderinc), so they're measured bent, up and sideways, as sharply as any on the maps

var _jobs: Array[Dictionary] = []

func _post_import(scene: Node) -> Object:
	var meshes := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		meshes[node.mesh] = true
	_jobs.clear()
	var bends := get_source_file().get_file() == "bridge.glb"
	var made := {}
	for mesh: ArrayMesh in meshes:
		var surfaces: Array = mesh.get("_surfaces")
		made[mesh] = surfaces
		for s in surfaces.size():
			var lods: Array = surfaces[s].get("lods", [])
			if lods.is_empty():
				continue
			var arrays := mesh.surface_get_arrays(s)
			var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if bends:
				for i in places.size():
					places[i] += Vector3(0, BENT.x, BENT.y) * places[i].x * places[i].x
			for k in range(0, lods.size(), 2):
				_jobs.append({ lods = lods, k = k, places = places, paint = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] else PackedVector2Array(), whole = arrays[Mesh.ARRAY_INDEX], plain = _order(lods[k + 1], places.size()), out = 0.0 })
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_measure, _jobs.size()))
	for job in _jobs:
		job.lods[job.k] = maxf(job.out, LEAST if job.k == 0 else job.lods[job.k - 2] * 1.01) # each further out than the last
	for mesh: ArrayMesh in made:
		mesh.set("_surfaces", made[mesh])
	print("LODS measured: ", _jobs.size(), " in ", get_source_file().get_file())
	return scene

static func _order(raw: PackedByteArray, corners: int) -> PackedInt32Array:
	if corners > 65536:
		return raw.to_int32_array()
	var order := PackedInt32Array()
	order.resize(raw.size() / 2)
	for i in order.size():
		order[i] = raw.decode_u16(i * 2)
	return order

func _measure(which: int) -> void:
	var job := _jobs[which]
	var out := _strays(job.places, job.paint, job.whole, job.plain, POINTS)
	job.out = maxf(out, _strays(job.places, job.paint, job.plain, job.whole, BACK))

# How far points on one are from the other: all but the furthest 1 in 100. And how far they are from where the same bit of paint is on it:
# all but 1 in 20, as little bits can lose theirs without showing.
static func _strays(places: PackedVector3Array, paint: PackedVector2Array, from: PackedInt32Array, to: PackedInt32Array, points: int) -> float:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var upto := PackedFloat32Array() # the area of the faces so far, so they're picked by their size
	var area := 0.0
	var painted := 0.0
	for i in range(0, from.size(), 3):
		area += (places[from[i + 1]] - places[from[i]]).cross(places[from[i + 2]] - places[from[i]]).length()
		upto.append(area)
		if paint:
			painted += absf((paint[from[i + 1]] - paint[from[i]]).cross(paint[from[i + 2]] - paint[from[i]]))
	var spread := sqrt(area / painted) if painted > 1e-6 else 0.0 # metres to the whole width of its paint
	var middles := PackedVector3Array()
	var reaches := PackedFloat32Array()
	for i in range(0, to.size(), 3):
		var middle := (places[to[i]] + places[to[i + 1]] + places[to[i + 2]]) / 3.0
		middles.append(middle)
		reaches.append(sqrt(maxf(middle.distance_squared_to(places[to[i]]), maxf(middle.distance_squared_to(places[to[i + 1]]), middle.distance_squared_to(places[to[i + 2]])))))
	var found := PackedFloat32Array()
	var matched := PackedFloat32Array()
	for n in points:
		var i := mini(upto.bsearch(dice.randf() * area), upto.size() - 1) * 3
		var u := dice.randf()
		var v := dice.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var at := places[from[i]] + (places[from[i + 1]] - places[from[i]]) * u + (places[from[i + 2]] - places[from[i]]) * v
		var there := paint[from[i]] + (paint[from[i + 1]] - paint[from[i]]) * u + (paint[from[i + 2]] - paint[from[i]]) * v if spread else Vector2.ZERO
		var best := INF
		var match_ := INF
		for f in middles.size():
			if at.distance_to(middles[f]) - reaches[f] < match_:
				var a := to[f * 3]
				var b := to[f * 3 + 1]
				var c := to[f * 3 + 2]
				var near := _nearest(at, places[a], places[b], places[c])
				var away := at.distance_to(places[a] * near.x + places[b] * near.y + places[c] * near.z)
				best = minf(best, away)
				if spread and away < match_:
					away = maxf(away, there.distance_to(paint[a] * near.x + paint[b] * near.y + paint[c] * near.z) * spread)
				match_ = minf(match_, away)
				if match_ < 0.001:
					break
		found.append(best)
		matched.append(match_)
	found.sort()
	matched.sort()
	return maxf(found[points * 99 / 100], matched[points * 95 / 100])

# Where on a triangle is nearest a point: how much of each corner.
static func _nearest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var n := (b - a).cross(c - a)
	var size := n.length_squared()
	if size > 1e-14:
		var u := (p - a).cross(c - a).dot(n) / size
		var v := (b - a).cross(p - a).dot(n) / size
		if u >= 0.0 and v >= 0.0 and u + v <= 1.0:
			return Vector3(1.0 - u - v, u, v)
	var ab := _along(p, a, b)
	var bc := _along(p, b, c)
	var ca := _along(p, c, a)
	var one := p.distance_squared_to(a.lerp(b, ab))
	var two := p.distance_squared_to(b.lerp(c, bc))
	var three := p.distance_squared_to(c.lerp(a, ca))
	if one <= two and one <= three:
		return Vector3(1.0 - ab, ab, 0.0)
	return Vector3(0.0, 1.0 - bc, bc) if two <= three else Vector3(ca, 0.0, 1.0 - ca)

static func _along(p: Vector3, a: Vector3, b: Vector3) -> float:
	return clampf((p - a).dot(b - a) / maxf(a.distance_squared_to(b), 1e-12), 0.0, 1.0)
