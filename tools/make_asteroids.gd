extends SceneTree
## The asteroids outside the hangar's window -> rocks/asteroid_*.res, plainer asteroid_mid_*.res and
## asteroid_far_*.res of the same shapes, and rocks/pebble.res, each about 1 m from its middle
## to its furthest corner. Run from the project folder: godot --headless --path . -s tools/make_asteroids.gd
##
## Broken stone, not mounds: a block cut out by flat planes, its corners chipped by smaller cuts, then split and roughened.

const SIDES: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]

var _rng := RandomNumberGenerator.new()

func _initialize() -> void:
	for i in RCAsteroids.SHAPES:
		_save(_asteroid(700 + i, 56), "res://rocks/asteroid_%d.res" % i)
		_save(_asteroid(700 + i, 24), "res://rocks/asteroid_mid_%d.res" % i)
		_save(_asteroid(700 + i, 11), "res://rocks/asteroid_far_%d.res" % i)
	_save(_asteroid(760, 7), "res://rocks/pebble.res")
	quit()

func _save(arrays: Array, path: String) -> void:
	var detailed := ImporterMesh.new()
	detailed.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	detailed.generate_lods(60.0, -1.0, [])
	var failed := ResourceSaver.save(detailed.get_mesh(), path, ResourceSaver.FLAG_COMPRESS)
	print(path, " ", arrays[Mesh.ARRAY_INDEX].size() / 3, " triangles", " FAILED" if failed else "")

func _direction() -> Vector3:
	return Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()

static func _noise(seed_is: int, type: int, frequency: float, fractal: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_is
	noise.noise_type = type
	noise.frequency = frequency
	noise.fractal_type = fractal
	noise.fractal_octaves = 4
	return noise

func _asteroid(seed_is: int, cuts: int) -> Array:
	_rng.seed = seed_is
	var squash := Vector3(1.0, _rng.randf_range(0.55, 0.85), _rng.randf_range(0.65, 0.95))
	var planes: Array[Plane] = []
	for i in 13: # spread evenly, then knocked about
		var y := 1.0 - 2.0 * (i + 0.5) / 13.0
		var round_by := i * 2.39996
		var way := Vector3(cos(round_by) * sqrt(1.0 - y * y), y, sin(round_by) * sqrt(1.0 - y * y))
		planes.append(Plane((way + _direction() * 0.45).normalized(), _rng.randf_range(0.66, 1.0)))
	var directions := PackedVector3Array()
	var corners := PackedInt32Array()
	for side in SIDES:
		var u := side.cross(Vector3(side.y, side.z, side.x)).normalized()
		var v := side.cross(u)
		var first := directions.size()
		for j in cuts + 1:
			for i in cuts + 1:
				var a := tan((2.0 * i / cuts - 1.0) * PI / 4.0) # evenly spaced once it's round
				var b := tan((2.0 * j / cuts - 1.0) * PI / 4.0)
				directions.append((side + u * a + v * b).normalized())
		for j in cuts:
			for i in cuts:
				var p := first + j * (cuts + 1) + i
				corners.append_array([p, p + cuts + 1, p + 1, p + 1, p + cuts + 1, p + cuts + 2])
	for chip in 45: # take a little off whatever sticks out furthest that way
		var way := _direction()
		var furthest := 0.0
		for k in range(0, directions.size(), maxi(directions.size() / 900, 1)):
			furthest = maxf(furthest, (directions[k] * _reach(planes, directions[k])).dot(way))
		planes.append(Plane(way, furthest * _rng.randf_range(0.86, 0.97)))

	var blocks := _noise(seed_is, FastNoiseLite.TYPE_CELLULAR, 1.5, FastNoiseLite.FRACTAL_NONE)
	blocks.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var stands_out := _noise(seed_is, FastNoiseLite.TYPE_CELLULAR, 1.5, FastNoiseLite.FRACTAL_NONE)
	stands_out.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	for cells: FastNoiseLite in [blocks, stands_out]:
		cells.domain_warp_enabled = true
		cells.domain_warp_amplitude = 0.3
		cells.domain_warp_frequency = 1.2
	var ridges := _noise(seed_is + 1, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.7, FastNoiseLite.FRACTAL_RIDGED)
	var grain := _noise(seed_is + 2, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 6.0, FastNoiseLite.FRACTAL_FBM)
	var detail := smoothstep(6.0, 32.0, cuts) # roughness finer than its triangles would only look jagged
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for way in directions:
		var far := _reach(planes, way)
		var at := way * far
		var split := 1.0 - smoothstep(0.0, 0.16, blocks.get_noise_3dv(at) + 1.0)
		far += stands_out.get_noise_3dv(at) * 0.035 - split * 0.035 * detail + ridges.get_noise_3dv(at) * 0.03 * detail + grain.get_noise_3dv(at) * 0.014 * detail
		points.append(way * far * squash)
		colors.append(Color(1.0 - 0.6 * split * detail, stands_out.get_noise_3dv(at) * 0.5 + 0.5, 0.0))

	# Normals are shared across the seams between the six sides.
	var sums := {}
	for t in range(0, corners.size(), 3):
		var across := (points[corners[t + 2]] - points[corners[t]]).cross(points[corners[t + 1]] - points[corners[t]])
		for k in 3:
			var key := Vector3i((directions[corners[t + k]] * 20000.0).round())
			sums[key] = sums.get(key, Vector3.ZERO) + across
	var normals := PackedVector3Array()
	for way in directions:
		normals.append((sums[Vector3i((way * 20000.0).round())] as Vector3).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = corners
	return arrays

## How far out the surface is, that way from the middle.
static func _reach(planes: Array[Plane], way: Vector3) -> float:
	var far := 1.25
	for plane in planes:
		var facing := plane.normal.dot(way)
		if facing > 0.01:
			far = minf(far, plane.d / facing)
	return far
