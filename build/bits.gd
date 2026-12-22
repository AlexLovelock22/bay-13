class_name RCBits
extends RefCounted
## Breaks a part into bits, for the press (build/machine.gd). A model's already many separate pieces, so it comes apart where those
## join, and any that are still big are snapped across, with a raw face where they broke. Little ones stay on whatever they're
## nearest to. It takes a moment, so it's worked out on another thread and kept.

const MOST := 36 # bits
const BIG := 0.36 # how long one can be, next to the whole part, before it's snapped
const RAW := -1 # in place of a material: where it broke

var bits: Array[Dictionary] = [] ## { surfaces: { which material: its triangles }, middle, box, points }, with `middle` where it was

var _places := PackedVector3Array()
var _ways := PackedVector3Array()
var _sides := PackedVector4Array()
var _spots := PackedVector2Array()
var _corners := PackedInt32Array() # three for each triangle
var _made_of := PackedInt32Array()
var _dice := RandomNumberGenerator.new()

## Each surface is [its arrays, where its model goes, which material].
func work_out(surfaces: Array, grow: float, seed_: int) -> void:
	_dice.seed = seed_
	for one: Array in surfaces:
		_take_in(one[0], one[1], one[2], grow)
	var whole := _box(range(_made_of.size()))
	var limit := whole.size[whole.size.max_axis_index()] * BIG
	var pieces := []
	for piece: PackedInt32Array in _separate():
		_snap(piece, limit, 4, pieces)
	_gather(pieces)

func _take_in(arrays: Array, at: Vector3, material: int, grow: float) -> void:
	var first := _places.size()
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sides: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	for i in places.size():
		_places.append((places[i] + at) * grow)
		_sides.append(Vector4(sides[i * 4], sides[i * 4 + 1], sides[i * 4 + 2], sides[i * 4 + 3]))
	_ways.append_array(arrays[Mesh.ARRAY_NORMAL])
	_spots.append_array(arrays[Mesh.ARRAY_TEX_UV])
	for corner: int in arrays[Mesh.ARRAY_INDEX]:
		_corners.append(first + corner)
	while _made_of.size() * 3 < _corners.size():
		_made_of.append(material)

func _box(piece: Array) -> AABB:
	var low := Vector3.INF
	var high := -Vector3.INF
	for t: int in piece:
		for k in 3:
			var p := _places[_corners[t * 3 + k]]
			low = low.min(p)
			high = high.max(p)
	return AABB(low, high - low)

# Triangles that share a corner are one piece.
func _separate() -> Array:
	var ids := {}
	var same := PackedInt32Array() # corner -> the first one in the same place
	for p in _places:
		var key := Vector3i((p * 4000.0).round())
		if not ids.has(key):
			ids[key] = ids.size()
		same.append(ids[key])
	var up := PackedInt32Array(range(ids.size()))
	for t in _made_of.size():
		var a := _top(up, same[_corners[t * 3]])
		for k: int in [1, 2]:
			var b := _top(up, same[_corners[t * 3 + k]])
			up[b] = a
	var found := {}
	for t in _made_of.size():
		var one := _top(up, same[_corners[t * 3]])
		if not found.has(one):
			found[one] = []
		found[one].append(t)
	return found.values().map(func(piece: Array) -> PackedInt32Array: return PackedInt32Array(piece))

static func _top(up: PackedInt32Array, one: int) -> int:
	while up[one] != one:
		up[one] = up[up[one]]
		one = up[one]
	return one

func _snap(piece: PackedInt32Array, limit: float, left: int, into: Array) -> void:
	var box := _box(piece)
	var long := box.size.max_axis_index()
	if left == 0 or box.size[long] <= limit:
		into.append(piece)
		return
	var way := Vector3(_dice.randf_range(-0.4, 0.4), _dice.randf_range(-0.4, 0.4), _dice.randf_range(-0.4, 0.4))
	way[long] = 1.0
	way = way.normalized()
	var off := way.dot(box.get_center()) + _dice.randf_range(-0.1, 0.1) * box.size[long]
	var halves := [PackedInt32Array(), PackedInt32Array()] # this side of the break, and beyond it
	var edge := PackedVector3Array() # the line round it, two ends at a time
	for t in piece:
		var far := PackedFloat32Array()
		for k in 3:
			far.append(_places[_corners[t * 3 + k]].dot(way) - off)
		if far[0] <= 0.0 and far[1] <= 0.0 and far[2] <= 0.0:
			halves[0].append(t)
		elif far[0] >= 0.0 and far[1] >= 0.0 and far[2] >= 0.0:
			halves[1].append(t)
		else:
			_split(t, far, halves, edge)
	if halves[0].is_empty() or halves[1].is_empty():
		into.append(piece)
		return
	var middle := Vector3.ZERO
	for p in edge:
		middle += p / edge.size()
	for i in range(0, edge.size(), 2):
		for side in 2:
			halves[side].append(_raw(middle, edge[i], edge[i + 1], way if side == 0 else -way))
	for half: PackedInt32Array in halves:
		_snap(half, limit, left - 1, into)

# A triangle the break goes through.
func _split(t: int, far: PackedFloat32Array, halves: Array, edge: PackedVector3Array) -> void:
	var shapes := [PackedInt32Array(), PackedInt32Array()]
	for k in 3:
		var a := _corners[t * 3 + k]
		var b := _corners[t * 3 + (k + 1) % 3]
		var next := far[(k + 1) % 3]
		if far[k] <= 0.0:
			shapes[0].append(a)
		if far[k] >= 0.0:
			shapes[1].append(a)
		if far[k] * next < 0.0:
			var along := far[k] / (far[k] - next)
			_places.append(_places[a].lerp(_places[b], along))
			_ways.append(_ways[a].lerp(_ways[b], along).normalized())
			_sides.append(_sides[a])
			_spots.append(_spots[a].lerp(_spots[b], along))
			shapes[0].append(_places.size() - 1)
			shapes[1].append(_places.size() - 1)
			edge.append(_places[-1])
		elif far[k] == 0.0:
			edge.append(_places[a])
	if edge.size() % 2 == 1:
		edge.resize(edge.size() - 1)
	for side in 2:
		var shape: PackedInt32Array = shapes[side]
		for i in range(1, shape.size() - 1):
			halves[side].append(_made_of.size())
			_corners.append_array([shape[0], shape[i], shape[i + 1]])
			_made_of.append(_made_of[t])

func _raw(a: Vector3, b: Vector3, c: Vector3, way: Vector3) -> int:
	if (c - a).cross(b - a).dot(way) < 0.0: # it only shows from one side
		var was := b
		b = c
		c = was
	for p: Vector3 in [a, b, c]:
		_corners.append(_places.size())
		_places.append(p)
		_ways.append(way)
		_sides.append(Vector4(1, 0, 0, 1))
		_spots.append(Vector2.ZERO)
	_made_of.append(RAW)
	return _made_of.size() - 1

func _gather(pieces: Array) -> void:
	var boxes := {}
	for i in pieces.size():
		boxes[i] = _box(pieces[i])
	var order := range(pieces.size())
	order.sort_custom(func(a: int, b: int) -> bool: return boxes[a].size.length() > boxes[b].size.length())
	var kept := order.slice(0, MOST)
	for i: int in order.slice(MOST):
		var at: Vector3 = boxes[i].get_center()
		var best := 0
		var least := INF
		for k: int in kept:
			var box: AABB = boxes[k]
			var gap := at.distance_to(at.clamp(box.position, box.end)) + 0.15 * at.distance_to(box.get_center())
			if gap < least:
				least = gap
				best = k
		pieces[best].append_array(pieces[i])
	for k: int in kept:
		bits.append(_finish(pieces[k]))

func _finish(piece: PackedInt32Array) -> Dictionary:
	var box := _box(piece)
	var middle := box.get_center()
	var surfaces := {}
	var points := []
	for i in 26: # the furthest it reaches each way, for how it lands
		points.append([-INF, Vector3.ZERO])
	var ways := []
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for z: int in [-1, 0, 1]:
				if x or y or z:
					ways.append(Vector3(x, y, z).normalized())
	var seen := {}
	for t in piece:
		var material := _made_of[t]
		if not surfaces.has(material):
			surfaces[material] = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedVector2Array()]
		var into: Array = surfaces[material]
		for k in 3:
			var c := _corners[t * 3 + k]
			var p := _places[c] - middle
			into[0].append(p)
			into[1].append(_ways[c])
			var s := _sides[c]
			into[2].append_array([s.x, s.y, s.z, s.w])
			into[3].append(_spots[c])
			if not seen.has(c):
				seen[c] = true
				for i in 26:
					var reach := p.dot(ways[i])
					if reach > points[i][0]:
						points[i] = [reach, p]
	return { surfaces = surfaces, middle = middle, box = AABB(-box.size / 2.0, box.size), points = PackedVector3Array(points.map(func(one: Array) -> Vector3: return one[1])) }
