class_name RCAimLimits
## How far a weapon's gun can tilt before it touches the parts round it, for every way it can turn. Worked out from the
## gun's own model and the shapes of the parts, so a wedge costs less aim than a cube.

const BINS := 72 # ways it can turn: every 5 degrees
const STEP := TAU / BINS
const FINE := 0.04 # metres: how finely the gun's underside is measured
const ALONG := 48
const ACROSS := 10
const SAMPLES := 7 # per cell, each way
const RING := 0.025 # metres
const SPARE := 0.01 # radians, so they don't quite touch
const BESIDE_LOWEST := 8.0 # degrees: a shape right beside the base has to leave the gun at least this much of its tilt
const BESIDE_HIGHEST := 45.0
const LIFT_RATE := 3.0 # how fast a gun lifts over something as it turns, next to how fast it turns

static var _undersides := {} # weapon (RCTiers.shape) -> [front, tail]: the lowest the gun comes, by distance from its hinge and from its middle
static var _sweeps := {} # the same -> [where its stand is, where any of it can ever be]: rings round it, by radius and height
static var _fits := {}
static var _parts := {} # a part next to a weapon -> what it stops: [bin, lowest, highest] in a row

## Measures every gun while the game loads, so the first drive doesn't wait for it.
static func warm_up() -> void:
	for type: int in RCModels.WEAPONS:
		for tier in range(1, RCTiers.COUNT + 1):
			if RCTiers.exists(RCTiers.kind(type, tier)):
				_underside(RCTiers.shape(RCTiers.kind(type, tier)))
				_sweep(RCTiers.shape(RCTiers.kind(type, tier)))

## Whether a block fits round a weapon by its shape, where a whole cube might not: above the base it has to miss
## everywhere the gun can ever be. Beside the base the gun lifts over it, so it only has to leave enough aim.
static func fits(weapon: RCGrid.Block, block: RCGrid.Block) -> bool:
	if not RCGrid.is_structural(block.type) or block.type == RCGrid.Part.PILOT:
		return false
	var offset := block.cell - weapon.cell
	var key := [RCTiers.shape(weapon.kind), weapon.rot, offset, block.type, block.rot]
	if not _fits.has(key):
		_fits[key] = _has_room(weapon, block, offset)
	return _fits[key]

static func _has_room(weapon: RCGrid.Block, block: RCGrid.Block, offset: Vector3i) -> bool:
	var to_weapon := RCGrid.rotation_basis(weapon.rot).transposed()
	var level := roundi((to_weapon * Vector3(offset)).z)
	var keep_out: Dictionary = _sweep(RCTiers.shape(weapon.kind))[1 if level > 0 else 0]
	var to_block := RCGrid.rotation_basis(block.rot).transposed()
	var touching := 0
	for x in 11:
		for y in 11:
			for z in 11:
				var p := Vector3(x, y, z) * 0.094 - Vector3(0.47, 0.47, 0.47) # just inside the cell
				var l := to_block * p
				var full := l.x + l.y + l.z
				match block.type: # and just inside the slope
					RCGrid.Part.WEDGE: if l.x + l.z > -0.04: continue
					RCGrid.Part.CORNER: if full > -0.54: continue
					RCGrid.Part.INNER_CORNER: if full > 0.46: continue
				var at := to_weapon * (Vector3(offset) + p) * RCGrid.CELL
				if keep_out.has(_ring(at.x, at.y, at.z)):
					touching += 1
	if touching > 0:
		return false
	if level > 0:
		return true
	var stops := _stopped_by(weapon, offset, block, level)
	for i in range(0, stops.size(), 3):
		if stops[i + 1] > deg_to_rad(BESIDE_LOWEST) or stops[i + 2] < deg_to_rad(BESIDE_HIGHEST):
			return false
	return true

static func _ring(x: float, y: float, up: float) -> Vector2i:
	return Vector2i(int(Vector2(x, y).length() / RING), floori(up / RING))

static func _sweep(shape: int) -> Array:
	if not _sweeps.has(shape):
		RCModels._load_meshes()
		var stand := {}
		for p in RCModels.full[RCTiers.pieces(shape)[0]].get_faces():
			stand[_ring(p.x, p.z, p.y + RCModels.FLOOR.y)] = true
		var points := {}
		for p in RCModels.full[RCTiers.pieces(shape)[1]].get_faces():
			points[Vector3i((Vector3(absf(p.x), p.y, p.z) / 0.03).round())] = p
		var all := stand.duplicate()
		var hinge: Vector3 = RCTiers.gun(shape).hinge + RCModels.FLOOR
		for degrees in range(int(RCGrid.WEAPON_MIN_PITCH), int(RCGrid.WEAPON_MAX_PITCH) + 1, 2):
			var tilt := Basis(Vector3.RIGHT, -deg_to_rad(degrees))
			for p: Vector3 in points.values():
				var at := tilt * p + hinge
				all[_ring(at.x, at.z, at.y)] = true
		_sweeps[shape] = [stand, all]
	return _sweeps[shape]

## Lowest and highest tilt for each way round, in radians. Counted from the weapon's front.
static func of(design: RCDesign, weapon: RCGrid.Block) -> PackedVector2Array:
	var limits := PackedVector2Array()
	limits.resize(BINS)
	limits.fill(Vector2(deg_to_rad(RCGrid.WEAPON_MIN_PITCH), deg_to_rad(RCGrid.WEAPON_MAX_PITCH)))
	var basis := RCGrid.rotation_basis(weapon.rot)
	var far := ceili(RCGrid.WEAPON_REACH[weapon.type])
	for level in [0, -1]: # beside its base, and the deck it stands on
		for x in range(-far, far + 1):
			for y in range(-far, far + 1):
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
	if _undersides.has(shape):
		return _undersides[shape]
	RCModels._load_meshes()
	var rough: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	for side in rough:
		side.resize(ALONG * ACROSS)
		side.fill(INF)
	var corners: PackedVector3Array = RCModels.full[RCTiers.pieces(shape)[1]].get_faces()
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
	_undersides[shape] = smooth
	return smooth
