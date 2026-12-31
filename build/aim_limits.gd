class_name RCAimLimits
## How far a weapon's gun can tilt before it touches the parts round it, for every way it can turn. Worked out from the
## gun's own model and the shapes of the parts, so a wedge costs less aim than a cube.

const BINS := 72 # ways it can turn: every 5 degrees
const STEP := TAU / BINS
const FINE := 0.04 # metres: how finely the gun's underside is measured
const ALONG := 54
const FAR := 4 # cells from a gun that it can touch parts in, however much room it's given: none is longer
const ACROSS := 10
const SAMPLES := 7 # per cell, each way
const SPARE := 0.01 # radians, so they don't quite touch
const LIFT_RATE := 3.0 # how fast a gun lifts over something as it turns, next to how fast it turns

static var _undersides := {} # weapon (RCTiers.shape) -> [front, tail]: the lowest the gun comes, by distance from its hinge and from its middle
static var _parts := {} # a part next to a weapon -> what it stops: [bin, lowest, highest] in a row

## Measures every gun while the game loads, so the first drive doesn't wait for it. They're shared out between the processor's cores.
static func warm_up() -> void:
	RCModels._load_meshes()
	var shapes := []
	for type: int in RCModels.WEAPONS:
		for tier in range(1, RCTiers.COUNT + 1):
			var shape := RCTiers.shape(RCTiers.kind(type, tier)) if RCTiers.exists(RCTiers.kind(type, tier)) else -1
			if shape >= 0 and not shapes.has(shape) and not _undersides.has(shape):
				shapes.append(shape)
	# The models are read first: reading one waits for the thread that draws, and if everything on the pool did that, there'd be nobody left to
	# do what that thread's waiting for, and it'd all stop for good.
	var corners := shapes.map(_corners)
	var found := []
	found.resize(shapes.size())
	var work := WorkerThreadPool.add_group_task(func(i: int) -> void: found[i] = _measure(corners[i]), shapes.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(work)
	for i in shapes.size():
		_undersides[shapes[i]] = found[i]

## Lowest and highest tilt for each way round, in radians. Counted from the weapon's front.
static func of(design: RCDesign, weapon: RCGrid.Block) -> PackedVector2Array:
	var limits := PackedVector2Array()
	limits.resize(BINS)
	limits.fill(Vector2(deg_to_rad(RCGrid.WEAPON_MIN_PITCH), deg_to_rad(RCGrid.WEAPON_MAX_PITCH)))
	var basis := RCGrid.rotation_basis(weapon.rot)
	for level in [0, -1]: # beside its base, and the deck it stands on
		for x in range(-FAR, FAR + 1):
			for y in range(-FAR, FAR + 1):
				if x == 0 and y == 0:
					continue
				var offset := Vector3i((basis * Vector3(x, y, level)).round())
				for part: RCGrid.Block in design.covered.get(weapon.cell + offset, []):
					var stops := _stopped_by(weapon, offset, part, level)
					for i in range(0, stops.size(), 3):
						var bin := int(stops[i])
						limits[bin] = Vector2(maxf(limits[bin].x, stops[i + 1]), minf(limits[bin].y, stops[i + 2]))
	# It starts lifting before it gets there.
	for way in [1, -1]:
		for i in BINS * 2:
			var bin := posmod(i * way, BINS)
			var last := limits[posmod(bin - way, BINS)]
			limits[bin] = Vector2(maxf(limits[bin].x, last.x - STEP * LIFT_RATE), minf(limits[bin].y, last.y + STEP * LIFT_RATE))
	for i in BINS:
		limits[i].y = maxf(limits[i].x, limits[i].y)
	return limits

static func at(limits: PackedVector2Array, yaw: float) -> Vector2:
	var where := fposmod(yaw, TAU) / STEP
	var bin := int(where) % BINS
	return limits[bin].lerp(limits[(bin + 1) % BINS], where - floorf(where))

# What one part in one cell stops.
static func _stopped_by(weapon: RCGrid.Block, offset: Vector3i, part: RCGrid.Block, level: int) -> PackedFloat32Array:
	var key := [RCTiers.shape(weapon.kind), weapon.rot, offset, RCTiers.shape(part.kind), part.rot, weapon.cell + offset - part.cell]
	if _parts.has(key):
		return _parts[key]
	var underside: Array = _underside(RCTiers.shape(weapon.kind))
	var hinge: Vector3 = RCTiers.gun(weapon.kind).hinge + RCModels.FLOOR
	var basis := RCGrid.rotation_basis(weapon.rot)
	var middle := basis.transposed() * Vector3(offset)
	var lowest := {}
	var highest := {}
	for i in SAMPLES:
		for j in SAMPLES:
			# The top of the part here, looking down on it as the weapon stands.
			var x := middle.x + lerpf(-0.49, 0.49, i / (SAMPLES - 1.0))
			var y := middle.y + lerpf(-0.49, 0.49, j / (SAMPLES - 1.0))
			var from := Vector3(x, y, level + 1.5)
			var hit := RCGrid.ray_part(part.kind, part.rot, basis * from + Vector3(weapon.cell - part.cell), basis * Vector3(0, 0, -1))
			if not hit or hit[0] > 1.99:
				continue
			var up := minf(from.z - hit[0], level + 0.5) * RCGrid.CELL - hinge.y
			var away := Vector2(x, y).length() * RCGrid.CELL
			var bearing := atan2(-y, x)
			var spread := asin(minf(ACROSS * FINE / away, 1.0))
			for tail: int in ([0, 1] if level == 0 else [0]):
				var towards := bearing + PI * tail
				for bin in range(ceili((towards - spread) / STEP), floori((towards + spread) / STEP) + 1):
					var turn := bearing - bin * STEP
					var along := away * cos(turn) - hinge.z
					if tail:
						along = -along
					if along <= 0.0:
						continue
					var row := int(Vector2(along, up).length() / FINE)
					var column := int(absf(away * sin(turn)) / FINE)
					if row >= ALONG or column >= ACROSS:
						continue
					var gun: float = underside[tail][row * ACROSS + column]
					if gun == INF:
						continue
					var tilt := atan2(up, along) - gun + SPARE
					var b := posmod(bin, BINS)
					if tail:
						highest[b] = minf(highest.get(b, INF), -tilt)
					else:
						lowest[b] = maxf(lowest.get(b, -INF), tilt)
	var stops := PackedFloat32Array()
	for bin in BINS:
		var low: float = lowest.get(bin, -INF)
		var high: float = highest.get(bin, INF)
		if low > deg_to_rad(RCGrid.WEAPON_MIN_PITCH) or high < deg_to_rad(RCGrid.WEAPON_MAX_PITCH):
			stops.append_array([bin, low, high])
	_parts[key] = stops
	return stops

# The gun held level, seen from its hinge: the lowest angle it fills, in front and behind.
static func _underside(shape: int) -> Array:
	if not _undersides.has(shape):
		RCModels._load_meshes()
		_undersides[shape] = _measure(_corners(shape))
	return _undersides[shape]

static func _corners(shape: int) -> PackedVector3Array:
	return RCModels.full[RCTiers.pieces(shape)[1]].get_faces()

# Only goes by what it's given, as several are done at once.
static func _measure(corners: PackedVector3Array) -> Array:
	var rough: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	for side in rough:
		side.resize(ALONG * ACROSS)
		side.fill(INF)
	for i in range(0, corners.size(), 3):
		var a := corners[i]
		var ab := corners[i + 1] - a
		var ac := corners[i + 2] - a
		var parts := clampi(ceili(sqrt(maxf(ab.length_squared(), maxf(ac.length_squared(), (ac - ab).length_squared()))) / FINE), 1, 40)
		for u in parts + 1:
			for v in parts + 1 - u:
				var p := a + ab * (float(u) / parts) + ac * (float(v) / parts)
				var column := int(absf(p.x) / FINE)
				var row := int(Vector2(p.z, p.y).length() / FINE)
				if column < ACROSS and row < ALONG:
					var side := 0 if p.z > 0.0 else 1
					var slot := row * ACROSS + column
					rough[side][slot] = minf(rough[side][slot], atan2(p.y, absf(p.z)))
	# Each spot counts its neighbours too, since both this and the parts are only sampled.
	var smooth: Array[PackedFloat32Array] = [rough[0].duplicate(), rough[1].duplicate()]
	for side in 2:
		for row in ALONG:
			for column in ACROSS:
				var least := INF
				for r in range(maxi(row - 1, 0), mini(row + 2, ALONG)):
					for c in range(maxi(column - 1, 0), mini(column + 2, ACROSS)):
						least = minf(least, rough[side][r * ACROSS + c])
				smooth[side][row * ACROSS + column] = least
	return smooth
