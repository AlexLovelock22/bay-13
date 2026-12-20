extends SceneTree
## The test area's rocks (RCArena.ROCKS) -> rocks/rock_*.res. Each has one side at a set slope, facing -Z.
## Run from the project folder: godot --headless --path . -s tools/make_rocks.gd

const BURIED := 0.8

var _rng := RandomNumberGenerator.new()
var _lumps := _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.06, FastNoiseLite.FRACTAL_FBM, 3)
var _ridges := _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.10, FastNoiseLite.FRACTAL_RIDGED, 4)
var _fine := _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.55, FastNoiseLite.FRACTAL_FBM, 3)
var _blocks := _cells(0.11, FastNoiseLite.RETURN_DISTANCE2_SUB)
var _block_out := _cells(0.11, FastNoiseLite.RETURN_CELL_VALUE)
var _chunks := _cells(0.33, FastNoiseLite.RETURN_DISTANCE2_SUB)
var _chunk_out := _cells(0.33, FastNoiseLite.RETURN_CELL_VALUE)
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _corners := PackedInt32Array()

func _initialize() -> void:
	for i in RCArena.ROCKS.size():
		var slope: float = RCArena.ROCKS[i][0]
		var height: float = RCArena.ROCKS[i][2]
		_rng.seed = 40 + i
		for noise: FastNoiseLite in [_lumps, _ridges, _fine, _blocks, _block_out, _chunks, _chunk_out]:
			noise.seed = 100 + i # the cells' edges and how far they stand out have to match
		_points.clear()
		_normals.clear()
		_colors.clear()
		_corners.clear()
		_rock(Vector3.ZERO, height, RCArena.ROCK_TOP, slope, 1.0, 224, 0.7)
		for b in 12:
			var angle := _rng.randf_range(0.1, PI - 0.1) # not in front, where you walk up
			var size := _rng.randf_range(0.6, 2.6)
			var away := RCArena.ROCK_TOP + height / tan(deg_to_rad(62)) + size + _rng.randf_range(-0.5, 2.5)
			_rock(Vector3(cos(angle) * away, 0, sin(angle) * away), size * 1.2, size * 0.5, _rng.randf_range(58, 75), size * 0.16, 48, size * 0.12)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_INDEX] = _corners
		var detailed := ImporterMesh.new()
		detailed.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		detailed.generate_lods(60.0, -1.0, []) # plainer versions, for when it's far away
		var path := "res://rocks/rock_%d.res" % roundi(slope)
		var failed := ResourceSaver.save(detailed.get_mesh(), path, ResourceSaver.FLAG_COMPRESS)
		print(path, " ", _corners.size() / 3, " triangles, ", detailed.get_surface_lod_count(0), " plainer versions", " FAILED" if failed else "")
	quit()

static func _noise(type: int, frequency: float, fractal: int, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = type
	noise.frequency = frequency
	noise.fractal_type = fractal
	noise.fractal_octaves = octaves
	return noise

static func _cells(frequency: float, gives: int) -> FastNoiseLite:
	var noise := _noise(FastNoiseLite.TYPE_CELLULAR, frequency, FastNoiseLite.FRACTAL_NONE, 1)
	noise.cellular_return_type = gives
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 0.5 / frequency
	noise.domain_warp_frequency = frequency * 0.7
	noise.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
	return noise

## Rings of points up the sides and in across the top, then pushed in and out: big bulges, blocks split by cracks, ridges
## and grain. The set slope is kept truer than the rest. Scale is how big the features are.
func _rock(at: Vector3, height: float, top: float, slope: float, scale: float, around: int, step: float) -> void:
	var lean := PackedFloat32Array() # how far each side spreads out per metre down
	var wide := PackedFloat32Array()
	var shares := PackedFloat32Array() # how much each side is part of the slope
	var other := _rng.randf_range(62, 74)
	for i in around:
		var angle := i * TAU / around
		var share := smoothstep(0.55, 0.9, -sin(angle)) if scale == 1.0 else 0.0
		shares.append(share)
		lean.append(lerpf(1.0 / tan(deg_to_rad(other + 8.0 * sin(angle * 3.0 + at.x))), 1.0 / tan(deg_to_rad(slope)), share))
		wide.append(top * lerpf(1.0 + 0.10 * sin(angle * 2.0 + at.z) + 0.07 * sin(angle * 5.0), 1.0, share))
	var rounding := minf(1.0, height * 0.2) # at the top edge
	var up_steps := maxi(ceili(height / sin(deg_to_rad(slope)) / step), 5)
	var in_steps := maxi(ceili(top / step), 4)
	var rings := up_steps + in_steps
	var first := _points.size()
	var base := PackedVector3Array()
	for ring in rings + 1:
		var y := lerpf(-BURIED * minf(scale * 2.0, 1.0), height - rounding, minf(ring / float(up_steps), 1.0))
		var inward := 1.0 - maxi(ring - up_steps, 0) / float(in_steps)
		if ring > up_steps:
			y = height - rounding * pow(inward, 6.0)
		for i in around:
			var angle := i * TAU / around
			var spread := (wide[i] + lean[i] * maxf(height - rounding - y, 0.0)) * inward
			base.append(at + Vector3(cos(angle) * spread, y, sin(angle) * spread))
	var smooth := _normals_of(base, around, rings)
	for p in base.size():
		var share := shares[p % around]
		var ring := p / around
		var flat := smoothstep(0.75, 0.95, smooth[p].y) if ring > up_steps else 0.0
		var where := base[p] / scale
		var tall := where * Vector3(1.0, 1.5, 1.0) # blocks are wider than they're high
		var split := 1.0 - smoothstep(0.0, 0.22, _blocks.get_noise_3dv(tall) + 1.0)
		var split_small := 1.0 - smoothstep(0.0, 0.25, _chunks.get_noise_3dv(tall) + 1.0)
		var rough := lerpf(1.0, 0.42, maxf(share, flat))
		var push := _lumps.get_noise_3dv(where) * 3.0 * lerpf(1.0, 0.2, maxf(share, flat))
		push += _block_out.get_noise_3dv(tall) * 0.9 * rough - split * 0.75 * rough
		push += _chunk_out.get_noise_3dv(tall) * 0.22 * rough - split_small * 0.25 * rough
		push += _ridges.get_noise_3dv(where) * 0.6 * rough + _fine.get_noise_3dv(where) * 0.16
		if ring == rings: # the middle of the top is one point
			push = 0.0
		_points.append(base[p] + smooth[p] * push * scale)
		_colors.append(Color(1.0 - 0.6 * split - 0.3 * split_small, _block_out.get_noise_3dv(tall) * 0.5 + 0.5, 0.0))
	_normals.append_array(_normals_of(_points.slice(first), around, rings))
	for ring in rings:
		for i in around:
			var a := first + ring * around + i
			var b := first + ring * around + (i + 1) % around
			_corners.append_array([a, b, a + around, b, b + around, a + around])

## Each point's normal, from its neighbours along its ring and across rings.
static func _normals_of(points: PackedVector3Array, around: int, rings: int) -> PackedVector3Array:
	var normals := PackedVector3Array()
	for ring in rings + 1:
		for i in around:
			var along := points[ring * around + (i + 1) % around] - points[ring * around + (i - 1 + around) % around]
			var up := points[mini(ring + 1, rings) * around + i] - points[maxi(ring - 1, 0) * around + i]
			var normal := up.cross(along)
			normals.append(normal.normalized() if ring < rings and normal.length_squared() > 1e-10 else Vector3.UP)
	return normals
