class_name RCWreck
## The breaker's yard's freighter, put together from the kit made by tools/make_wreck.py: slices of its hull, 11 m long, that go
## end to end. In the kit x runs along the ship, y 0 is the hold's floor and z 0 its middle. What's hit is plain boxes: the ribs,
## the torn edges and the cables are only looks.

const LONG := 11.0 # as in tools/make_wreck.py, and so are these
const ROOF := 20.5
const BELLY := -6.5
const HALF := 25.0
const SLANT := 4.0
const IN_WALL := 22.5 # the ribs' inner edges
const IN_ROOF := 18.3
const TORN := 5.5 # how much of a torn slice's walls and roof there is to hit; its floor is whole

const KIT := "res://maps/wreck/wreck.glb"
const CLOUDS := "res://maps/textures/ground_noise.png" # as the ground's
const PARTS := "res://maps/wreck/wreck_parts.glb"
const ENGINE := "res://maps/wreck/wreck_engine.glb"
const BOW := "res://maps/wreck/wreck_bow.glb"
const CRANE := "res://maps/wreck/wreck_crane.glb"
const CARGO := "res://maps/wreck/wreck_cargo.glb"
const SCRAP := "res://maps/wreck/wreck_scrap.glb"
const SCRAP_HIT := "res://maps/scrap.json"
const BROKEN_OFF := { "Stern": ENGINE, "Bell": ENGINE, "Bow": BOW, "CraneLeg": CRANE, "CraneTower": CRANE, "CraneSpan": CRANE, "CraneEnd": CRANE, "CraneTrolley": CRANE, "CraneLoad": CRANE, "CraneMend": CRANE,
	"CargoCrate": CARGO, "CargoLong": CARGO, "CargoTank": CARGO, "CargoMachine": CARGO, "CargoStack": CARGO, "CargoBurst": CARGO,
	"ScrapSlab": SCRAP, "ScrapCurl": SCRAP, "ScrapCorner": SCRAP, "ScrapGirder": SCRAP, "ScrapRib": SCRAP, "ScrapDuct": SCRAP, "ScrapMound": SCRAP, "ScrapPlates": SCRAP, "ScrapBits": SCRAP } # what's in those
const HULL := ["Inside", "Mount", "Peel", "Fins", "Torn"] # what's in the first; the rest is in the other
const LAMPS := {
	"RED": { "color": Color(1.0, 0.10, 0.04), "power": 5.0, "beats": 0.6 },
	"LIT": { "color": Color(1.0, 0.90, 0.72), "power": 2.6 },
}
static var _pieces := {}
static var noted := [] # every part put in, for tools/note_wreck.gd, if it's asked for: [piece, where, stretch]
static var noting := false
static var _paints := {}

const SKINS := ["Mount", "Peel", "Fins"] # its outsides: any of them goes on either side of any slice

## These are the whole of a side, inside too: with a hole through the roof, with the roof cut open for a ramp, and that with a door too.
const WHOLE_SIDES := ["Holed", "Open", "Door"]
const OPEN_ROOFS := ["Open", "Door"]
const OPENING := [10.25, 20.2] # out from the middle
const DOOR := [0.8, 10.2, 6.8] # from and to along the slice, and how high
const HOLE := [2.2, 8.8, 6.0, 15.4] # what there's nothing to hit in: along the slice, and out from the middle

## What there is to hit of the smaller parts. Ramps and props have their own ways to be put in.
const BOXES := {
	"Bulkhead": [[Vector3(-0.6, 0, -4.45), Vector3(0.6, 19.1, 22.6)]],
	"Gate": [[Vector3(-0.6, 0, -4.45), Vector3(0.6, 10.0, 22.6)], [Vector3(-0.6, 10.0, -4.45), Vector3(0.6, 19.1, 10.4)]],
	"Lintel": [[Vector3(-0.35, -2.3, -5.0), Vector3(0.35, 0, 5.0)]],
	"Trestle": [[Vector3(-0.5, 0, -4.5), Vector3(0.5, 8, -3.7)], [Vector3(-0.5, 0, 3.7), Vector3(0.5, 8, 4.5)]],
	"Deck": [[Vector3(0, -0.6, -4.75), Vector3(LONG, 0, 4.75)]],
	"SideDeck": [[Vector3(0, -0.6, -4.75), Vector3(LONG, 0, 4.75)]],
	"Rail": [[Vector3(0, 0, -0.1), Vector3(LONG, 1.1, 0.1)]],
	"LegFoot": [[Vector3(-2.3, 0, -2.3), Vector3(2.3, 0.6, 2.3)]],
}

## Slices end to end from `where`, along its x, with a torn one last. Each slice's is [the skin on its z > 0 side, the one on the
## other]. `named`: the line of maps/wreck/name.png painted along it, or -1, and where along it that starts. `framed`: with the
## clean end frame on its first.
static func run(arena: RCArena, where: Transform3D, skins: Array, named := Vector2(-1, 0), framed := false) -> void:
	var slices := skins.size()
	var whole := slices * LONG
	var end := whole + TORN
	if arena.fx.draws:
		_look(arena, where, skins, named, false)
		if framed:
			_place(arena, where, "Frame", 0.0, false, Vector2(-1, 0), false)
		for half in 2:
			var doors := []
			for i in slices:
				if skins[i][half] == "Door":
					doors.append((i + 0.5) * LONG)
			_bank(arena, where, end, 1.0 if half == 0 else -1.0, doors)
	_solid(arena, where, Vector3(-0.62 if framed else 0.0, BELLY, -HALF), Vector3(whole + LONG, 0, HALF)) # the end frame's as thick as that
	var holed := skins.any(func(slice: Array) -> bool: return slice.any(func(skin: String) -> bool: return skin in WHOLE_SIDES))
	if not holed:
		_solid(arena, where, Vector3(0, IN_ROOF, -HALF + SLANT), Vector3(end, ROOF, HALF - SLANT))
	for half in 2:
		var s := 1.0 if half == 0 else -1.0
		var wall := 0.0 # where the length of wall, and of roof, that's being put together starts
		var roof := 0.0
		var slant := 0.0
		for i in slices:
			var x := i * LONG
			if skins[i][half] == "Door":
				_solid(arena, where, Vector3(wall, 0, IN_WALL * s), Vector3(x + DOOR[0], ROOF - SLANT, HALF * s))
				_solid(arena, where, Vector3(x + DOOR[0], DOOR[2], IN_WALL * s), Vector3(x + DOOR[1], ROOF - SLANT, HALF * s))
				wall = x + DOOR[1]
			if skins[i][half] in OPEN_ROOFS:
				if x > roof:
					_solid(arena, where, Vector3(roof, IN_ROOF, 0), Vector3(x, ROOF, (HALF - SLANT) * s))
				_solid(arena, where, Vector3(x, IN_ROOF, 0), Vector3(x + LONG, ROOF, OPENING[0] * s))
				roof = x + LONG
				_slanting(arena, where, slant, x, s, false)
				_slanting(arena, where, x, roof, s, true)
				slant = roof
			elif skins[i][half] == "Holed":
				_solid(arena, where, Vector3(roof, IN_ROOF, 0), Vector3(x + HOLE[0], ROOF, (HALF - SLANT) * s))
				_solid(arena, where, Vector3(x + HOLE[0], IN_ROOF, 0), Vector3(x + HOLE[1], ROOF, HOLE[2] * s))
				_solid(arena, where, Vector3(x + HOLE[0], IN_ROOF, HOLE[3] * s), Vector3(x + HOLE[1], ROOF, (HALF - SLANT) * s))
				roof = x + HOLE[1]
		_solid(arena, where, Vector3(wall, 0, IN_WALL * s), Vector3(end, ROOF - SLANT, HALF * s))
		if holed:
			_solid(arena, where, Vector3(roof, IN_ROOF, 0), Vector3(end, ROOF, (HALF - SLANT) * s))
		_slanting(arena, where, slant, end, s, false)

# The slanting plates between roof and wall. Next to an open roof they're thinner, and end where it starts.
static func _slanting(arena: RCArena, where: Transform3D, from: float, to: float, s: float, open: bool) -> void:
	if to - from < 0.01:
		return
	var deep := 1.2 if open else 1.8
	var slab := BoxShape3D.new()
	slab.size = Vector3(to - from, deep, SLANT * sqrt(2.0) + (0.0 if open else 1.0))
	var middle := Vector3((from + to) / 2.0, ROOF - SLANT / 2.0, (HALF - SLANT / 2.0) * s) - Vector3(0, 1, s).normalized() * deep / 2.0
	RCRobot.add_shape(arena._solid, slab, where * Transform3D(Basis(Vector3.RIGHT, PI / 4.0 * s), middle))

## One of the smaller parts, made by tools/make_wreck_parts.py: where its own 0 goes, and how much it's stretched each way.
static func part(arena: RCArena, piece: String, at: Transform3D, stretch := Vector3.ONE) -> void:
	if noting:
		noted.append([piece, at, stretch])
	if arena.fx.draws:
		_mesh(arena, piece, at * Transform3D(Basis.from_scale(stretch), Vector3.ZERO), false)
	for box: Array in BOXES.get(piece, []):
		_solid(arena, at, box[0] * stretch, box[1] * stretch)

## Something from its hold, made by tools/make_cargo.py, whose sizes these are: its middle's at x 0, z 0, and it stands on y 0.
const CARGO_BOXES := {
	"CargoCrate": [[Vector3(-2, 0, -1.5), Vector3(2, 3, 1.5)]],
	"CargoLong": [[Vector3(-4.5, 0, -2), Vector3(4.5, 3.4, 2)]],
	"CargoTank": [[Vector3(-2.95, 0, -1.6), Vector3(2.95, 0.4, 1.6)], [Vector3(-1.75, 0.4, -1.68), Vector3(1.75, 2.1, 1.68)]],
	"CargoMachine": [[Vector3(-2.5, 0, -1.32), Vector3(2.5, 0.42, 1.32)], [Vector3(-2.35, 0.42, -1.15), Vector3(1.9, 2.75, 1.15)]],
	"CargoStack": [[Vector3(-1.5, 0, -1.5), Vector3(1.5, 1.18, 1.5)]],
	"CargoBurst": [[Vector3(-2, 0, -1.5), Vector3(2, 3, 1.5)], [Vector3(0.1, 0.1, 1.5), Vector3(1.2, 1.2, 2.1)]],
}
static func cargo(arena: RCArena, piece: String, at: Transform3D, outside := false) -> void:
	if noting and not outside:
		noted.append([piece, at, Vector3.ONE])
	if arena.fx.draws:
		var node := _mesh(arena, piece, at, false)
		if outside:
			node.set_instance_shader_parameter("along", Vector2(-1000, 1)) # as the end frame: it gets muddy
	for box: Array in CARGO_BOXES[piece]:
		_solid(arena, at, box[0], box[1])
	if piece == "CargoTank":
		var round := []
		for i in 8:
			round.append(Vector2(1.88, 0) + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * 1.68)
		_wrapped(arena, at, round, -2.5, 2.5, false)

## A piece of scrap, made by tools/make_scrap.py, which says what there is to hit of each. `size`: how much bigger it is, scaled point by
## point as the bow is.
static var _hits := {}
static func scrap(arena: RCArena, piece: String, at: Transform3D, size := 1.0) -> void:
	if arena.fx.draws:
		var node := _mesh(arena, piece, at.scaled_local(Vector3.ONE * size), false)
		node.set_instance_shader_parameter("along", Vector2(-2000, 1)) # further off than the end frame: it gets a bit muddy
	if _hits.is_empty():
		_hits = JSON.parse_string(FileAccess.get_file_as_string(SCRAP_HIT))
	for numbers: Array in _hits[piece]:
		var points := PackedVector3Array()
		for k in range(0, numbers.size(), 3):
			points.append(Vector3(numbers[k], numbers[k + 1], numbers[k + 2]) * size)
		_hull(arena, at, points, false)

## Heaps of it. Each piece: which, where its foot is (x, z) and how high, which way it goes from there (0 is east, 90 south) and how steeply
## up, in degrees, how far it's rolled over, and how big. They lean on the mounds, and on each other.
const HEAPS := {
	"high": [["ScrapMound", Vector3(0, 0, 0), 0, 0, 0, 1.0], ["ScrapSlab", Vector3(-6.6, 0.3, 1.2), 8, 27, 6, 1.0], ["ScrapCurl", Vector3(4.4, 0.7, 2.2), 200, 14, -8, 1.0],
		["ScrapGirder", Vector3(3.0, 0.2, -5.4), 118, 24, 10, 1.0], ["ScrapRib", Vector3(1.8, 1.2, -1.6), 160, 6, 12, 0.85], ["ScrapDuct", Vector3(5.8, -0.1, -4.6), 58, 6, 0, 0.8]],
	"low": [["ScrapMound", Vector3(0, 0, 0), 20, 0, 0, 0.9], ["ScrapCorner", Vector3(3.9, 0.3, -0.6), 168, 10, -7, 0.85], ["ScrapSlab", Vector3(-0.6, 0.0, 6.2), -72, 24, -5, 0.8],
		["ScrapGirder", Vector3(-6.4, 0.1, -2.2), 20, 17, 0, 0.95], ["ScrapCurl", Vector3(-1.4, 0.6, -3.4), 95, 8, 10, 0.75]],
	"flat": [["ScrapMound", Vector3(0, 0, 0), 60, 0, 0, 0.75], ["ScrapSlab", Vector3(-4.6, 0.3, -1.6), 20, 20, 4, 0.8], ["ScrapDuct", Vector3(4.6, -0.1, 0.8), 105, 3, 0, 0.75],
		["ScrapGirder", Vector3(3.4, 0.1, 3.4), -150, 16, 0, 0.8]],
}
static func heap(arena: RCArena, kind: String, at: Transform3D, size := 1.0) -> void:
	for one: Array in HEAPS[kind]:
		var turned := Basis(Vector3.UP, -deg_to_rad(one[2])) * Basis(Vector3.BACK, deg_to_rad(one[3])) * Basis(Vector3.RIGHT, deg_to_rad(one[4]))
		scrap(arena, one[0], at * Transform3D(turned, one[1] * size), one[5] * size)

## Trestles, one on another, from the ground (or `floor`) up to `top`, holding up something that goes along x.
static func trestle(arena: RCArena, top: Vector3, wide := 1.0, floor := -INF) -> void:
	var foot := floor if floor > -INF else minf(RCRiver.ground(top.x, top.z - 4.0 * wide), RCRiver.ground(top.x, top.z + 4.0 * wide)) - 0.3
	var n := maxi(1, roundi((top.y - foot) / 8.0))
	part(arena, "Soles", Transform3D(Basis(), Vector3(top.x, foot + (0.0 if floor > -INF else 0.3), top.z)), Vector3(1, 1, wide))
	for i in n:
		part(arena, "Trestle", Transform3D(Basis(), Vector3(top.x, lerpf(foot, top.y, float(i) / n), top.z)), Vector3(1, (top.y - foot) / n / 8.0, wide))

## A ramp between two points in the middle of its top, of as many lengths as it takes.
static func ramp(arena: RCArena, from: Vector3, to: Vector3, wide := 10.0) -> void:
	var along := to - from
	var x := along.normalized()
	var z := x.cross(Vector3.UP).normalized()
	var turned := Basis(x, z.cross(x), z)
	var box := BoxShape3D.new()
	box.size = Vector3(along.length(), 0.8, wide)
	RCRobot.add_shape(arena._solid, box, Transform3D(turned, (from + to) / 2.0 - turned.y * 0.4))
	if noting:
		noted.append(["Ramp", Transform3D(turned, from), Vector3(along.length() / LONG, 1, wide / 10.0)])
	if arena.fx.draws:
		var n := maxi(1, roundi(along.length() / LONG))
		for i in n:
			_mesh(arena, "Ramp", Transform3D(turned * Basis.from_scale(Vector3(along.length() / n / LONG, 1, wide / 10.0)), from + along * i / n), false)

## A prop: from `top`, fixed to something that's that way from it, to the ground at `foot`. Its hinges need 9 to 15 m between them.
static func prop(arena: RCArena, top: Vector3, onto: Vector3, foot: Vector3) -> void:
	var lean := foot - top
	var hinge := lean.cross(onto).normalized() if lean.cross(onto).length() > 0.1 else Vector3.BACK
	var upper := Transform3D(Basis(onto.cross(hinge), onto, hinge), top)
	var lower := Transform3D(Basis(Vector3.UP.cross(hinge), Vector3.UP, hinge), foot)
	var a := upper * Vector3(0, -1.5, 0)
	var b := lower * Vector3(0, 1.75, 0)
	var up := (a - b).normalized()
	var between := Basis(up.cross(hinge), up, hinge)
	part(arena, "LegTop", upper)
	part(arena, "LegFoot", lower)
	part(arena, "LegSleeve", Transform3D(between, a))
	part(arena, "LegRod", Transform3D(between, b))
	_solid(arena, Transform3D(between, b), Vector3(-1.1, 0, -1.1), Vector3(1.1, a.distance_to(b), 1.1))

## Its engines, broken off and propped up: made by tools/make_engine.py, whose sizes these are. Their mouths are at x 38 or so.
const BELLS := [[10.2, 0.0, 1.0, 24.5], [10.2, -12.6, 0.8, 26.2], [10.2, 12.6, 0.8, 26.2], [5.2, -6.6, 0.64, 27.36], [5.2, 6.6, 0.64, 27.36], [15.2, -6.6, 0.64, 27.36], [15.2, 6.6, 0.64, 27.36]] # up, across, size, along
static func engines(arena: RCArena, where: Transform3D) -> void:
	if arena.fx.draws:
		_mesh(arena, "Stern", where, false).set_instance_shader_parameter("along", Vector2(-1000, 1)) # all outside, as the end frame
		for i in BELLS.size():
			var bell: Array = BELLS[i]
			var turned := Basis(Vector3.RIGHT, i * 1.9).scaled(Vector3.ONE * bell[2]) # so their stains differ
			_mesh(arena, "Bell", where * Transform3D(turned, Vector3(bell[3], bell[0], bell[1])), false).set_instance_shader_parameter("along", Vector2(-1000, 1))
		var faults := RCFaults.new(arena.position.y + RCRiver.real(where.origin + Vector3.DOWN * 2.6).y)
		faults.transform = where
		arena.scene.add_child(faults)
	const SIDE := [Vector2(19.2, 15.6), Vector2(14.6, 20.2), Vector2(4.7, 20.2), Vector2(1.2, 16.7)] # y, z round its hull
	const BAND := [Vector2(20.1, 15.97), Vector2(14.97, 21.1), Vector2(4.49, 21.1), Vector2(0.75, 17.36)] # and round its thick middle
	_wrapped(arena, where, SIDE, 4.0, 28.2, true)
	_wrapped(arena, where, BAND, 9.5, 18.5, true)
	# Its torn end sticks out past the bulkhead: floor, walls, and what's left of the roof.
	_solid(arena, where, Vector3(1.0, 1.2, -16.7), Vector3(4, 2.36, 16.7))
	for s: float in [-1, 1]:
		_solid(arena, where, Vector3(1.0, 4.7, 19.0 * s), Vector3(4, 14.6, 20.2 * s))
		_solid(arena, where, Vector3(1.0, 18.0, 7.3 * s), Vector3(4, 19.2, 15.6 * s))
		for corner: Array in [[Vector2(19.2, 15.6), Vector2(14.6, 20.2), Vector2(18.0, 15.1), Vector2(14.1, 19.0)], [Vector2(4.7, 20.2), Vector2(1.2, 16.7), Vector2(5.2, 19.0), Vector2(2.4, 16.2)]]:
			_wrapped(arena, where, corner.map(func(at: Vector2) -> Vector2: return Vector2(at.x, at.y * s)), 1.0, 4.0, false)
	# What it stands on.
	for leg: Array in [[6.2, 0.12], [25.9, -0.32]]:
		var foot: float = leg[1]
		_solid(arena, where, Vector3(leg[0] - 0.7, foot - 1.2, -15.9), Vector3(leg[0] + 0.7, 1.2, 15.9))
		for s: float in [-1, 1]:
			_solid(arena, where, Vector3(leg[0] - 1.9, foot - 1.4, 15.6 * s), Vector3(leg[0] + 1.9, foot, 25.4 * s))
			var leaning := [Vector2(foot, 20.2 * s), Vector2(foot, 25.0 * s), Vector2(foot + 0.55, 25.0 * s), Vector2(9.0, 22.0 * s), Vector2(9.0, 20.2 * s)]
			_wrapped(arena, where, leaning, leg[0] - 1.0, leg[0] + 1.0, false)
			_wrapped(arena, where, [Vector2(foot, 15.9 * s), Vector2(foot, 20.3 * s), Vector2(4.7, 20.2 * s), Vector2(1.2, 16.4 * s)], leg[0] - 0.8, leg[0] + 0.8, false)
	for x: float in [10.6, 16.6]: # the scaffold
		for z: float in [21.75, 24.75]:
			_solid(arena, where, Vector3(x - 0.15, -1, z - 0.15), Vector3(x + 0.15, 13.9, z + 0.15))
	for y: float in [4.3, 8.5, 12.7]:
		_solid(arena, where, Vector3(10.3, y - 0.2, 21.75), Vector3(16.9, y, 24.75))
	for bell: Array in BELLS:
		RCRobot.add_shape(arena._solid, _funnel(bell[2]), where * Transform3D(Basis(), Vector3(bell[3], bell[0], bell[1])))

## Its bow, cut off and propped up, its nose at x 0: made by tools/make_bow.py, whose sizes these are. There's no way in, under or up it.
## `size`: how much bigger than that it is. What there is to hit is scaled point by point: the physics doesn't like stretched shapes.
static func bow(arena: RCArena, where: Transform3D, size := 1.0) -> void:
	if arena.fx.draws:
		var node := _mesh(arena, "Bow", where * Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO), false)
		node.set_instance_shader_parameter("along", Vector2(-1000, 1))
		node.set_instance_shader_parameter("lettered", Vector4(16.0, 6.75, 10.2, 10.6))
	var hull := func(points: PackedVector3Array, both := true) -> void:
		_hull(arena, where, Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO) * points, both)
	const BODY := [Vector2(14.6, 5.8), Vector2(11.2, 10.6), Vector2(6.0, 10.6), Vector2(2.6, 7.4)] # y, z round it
	const POD := [Vector2(14.1, 5.9), Vector2(16.75, 6.35), Vector2(16.35, 8.35), Vector2(12.2, 9.15)] # and round each shoulder
	_wrapped(arena, where, BODY.map(func(at: Vector2) -> Vector2: return at * size), 15.0 * size, 33.5 * size, true)
	hull.call([Vector3(-0.15, 8.6, 4.4), Vector3(-0.1, 7.4, 5.0), Vector3(0.3, 6.98, 5.13), Vector3(8, 9.35, 8.6), Vector3(8, 6.47, 8.6), Vector3(15, 14.6, 5.8), Vector3(15, 11.2, 10.6), Vector3(15, 6.0, 10.6)])
	hull.call([Vector3(8.6, 11.8, 3.6), Vector3(8.6, 13.4, 0), Vector3(9.4, 14.05, 3.7), Vector3(9.5, 14.9, 0), Vector3(15.4, 15.5, 5.0), Vector3(15.2, 13.5, 6.0), Vector3(23, 14.7, 4.3), Vector3(23, 13.9, 5.2)])
	hull.call([Vector3(7.6, 6.5, 8.48), Vector3(15, 6.5, 10.6), Vector3(10, 2.6, 5.97), Vector3(15, 2.6, 7.4), Vector3(15, 6, 10.6)])
	for s: float in [-1, 1]:
		var pod := PackedVector3Array()
		for at: Vector2 in POD:
			pod.append_array([Vector3(15.0 + (at.x - 12.0) * 0.85, at.x, at.y * s), Vector3(31, at.x, at.y * s)])
		hull.call(pod, false)
		# The jaw, that far back that nothing gets in behind it.
		hull.call([Vector3(1.0, 5.6, 1.0 * s), Vector3(1.0, 4.7, 1.0 * s), Vector3(2.1, 2.9, 1.9 * s), Vector3(1.45, 4.7, 5.2 * s), Vector3(2.5, 2.9, 4.6 * s), Vector3(6.9, 5.7, 8.2 * s), Vector3(6.6, 3.3, 7.3 * s), Vector3(8.5, 5.7, 1.0 * s), Vector3(9.8, 2.9, 1.9 * s)], false)
		hull.call([Vector3(26, 5.55, 10.5 * s), Vector3(32.4, 5.55, 10.5 * s), Vector3(26.4, 6.75, 10.5 * s), Vector3(32.4, 6.75, 10.5 * s), Vector3(28.7, 5.85, 12.5 * s), Vector3(32.6, 6.5, 12.5 * s)], false)
		for x: float in [17.0, 23.2, 29.4]: # its legs
			_solid(arena, where, Vector3(x - 1.5, -1.2, 7.2 * s) * size, Vector3(x + 1.5, 0.3, 14.2 * s) * size)
			_wrapped(arena, where, [Vector2(0.3, 7.9 * s), Vector2(0.3, 13.9 * s), Vector2(0.8, 13.9 * s), Vector2(6.3, 11.7 * s), Vector2(6.3, 10.7 * s), Vector2(3.9, 8.7 * s)].map(func(at: Vector2) -> Vector2: return at * size), (x - 0.85) * size, (x + 0.85) * size, false)
	_solid(arena, where, Vector3(9.9, -1.0, -5.35) * size, Vector3(31.2, 2.7, 5.35) * size) # the girders under it
	_solid(arena, where, Vector3(23.6, 14.5, -1.7) * size, Vector3(27.6, 15.6, 1.7) * size)

## The breakers' crane, over its middle: `where`'s x goes along its beam, with the river's surface at y 0. Made by tools/make_crane.py,
## whose sizes these are. Every girder in it can be hit, and shots go between them; the ropes are only looks. There's no way up it but to fly.
static func crane(arena: RCArena, where: Transform3D) -> void:
	const TOWER := 45.0 # how far each is from its middle
	const NODES := [5.6, 17.4, 28.0, 37.4, 45.6, 52.0] # how high a tower's cross-beams are
	const SIDE := 4.4 # how far out the beam's chords are
	var out := func(y: float) -> float: return lerpf(10.5, 4.0, (y - 4.5) / 49.5) # and a leg's middle, up at y
	var slab := Vector3(0.045, 1, -0.055).normalized() # the way its top faces
	if arena.fx.draws:
		for x: float in [-TOWER, TOWER]:
			for turn: float in [0, PI]:
				_crane_part(arena, "CraneLeg", where * Transform3D(Basis(Vector3.UP, turn), Vector3(x, 0, 0)))
			_crane_part(arena, "CraneTower", where * Transform3D(Basis(), Vector3(x, 0, 0)))
			_crane_part(arena, "CraneEnd", where * Transform3D(Basis(Vector3.UP, 0.0 if x > 0.0 else PI), Vector3(x, 0, 0)))
		for i in 9:
			_crane_part(arena, "CraneSpan", where * Transform3D(Basis(), Vector3(-TOWER + 10.0 * i, 0, 0)))
		_crane_part(arena, "CraneMend", where * Transform3D(Basis(), Vector3(-25, 0, 0)))
		_crane_part(arena, "CraneTrolley", where)
		var hung := Node3D.new() # it sways a little, only to look at: by less than 15 cm
		hung.transform = where * Transform3D(Basis(), Vector3(0, 62, 0))
		arena.scene.add_child(hung)
		var load_ := _crane_part(hung, "CraneLoad", Transform3D(Basis(), Vector3(0, -62, 0)))
		load_.ready.connect(func() -> void:
			var still := hung.basis
			var sway := hung.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			for way: float in [1, -1]:
				sway.tween_method(func(turn: float) -> void: hung.basis = still * Basis(Vector3(0.35, 0, 1).normalized(), turn), -0.006 * way, 0.006 * way, 4.6))
	for x: float in [-TOWER, TOWER]:
		for s: float in [-1, 1]:
			_solid(arena, where, Vector3(x - 2.9, -9, 10.5 * s - 2.9), Vector3(x + 2.9, 4.6, 10.5 * s + 2.9))
			_strut(arena, where, Vector3(x, 4.5, 10.5 * s), Vector3(x, 54, 4.0 * s), 3.2, 2.6)
			_strut(arena, where, Vector3(x, 54, SIDE * s), Vector3(x, 62, SIDE * s), 1.7, 1.7)
			for i in NODES.size() - 1:
				var low: float = NODES[i] + 0.75
				var high: float = NODES[i + 1] - 0.75
				_strut(arena, where, Vector3(x, low, -s * (out.call(low) - 1.6)), Vector3(x, high, s * (out.call(high) - 1.6)), 0.85, 0.95)
		for y: float in NODES:
			_strut(arena, where, Vector3(x, y, -out.call(y)), Vector3(x, y, out.call(y)), 1.0, 1.15)
		_solid(arena, where, Vector3(x - 2, 52.5, -5.9), Vector3(x + 2, 54, 5.9))
	for s: float in [-1, 1]:
		for y: float in [54.6, 61.4]:
			_solid(arena, where, Vector3(-52, y - 0.6, SIDE * s - 0.6), Vector3(52, y + 0.6, SIDE * s + 0.6))
		var joints: Array = [-52.0] + range(10).map(func(i: int) -> float: return -TOWER + 10.0 * i) + [52.0]
		for i in joints.size() - 1:
			var from: float = joints[i]
			var to: float = joints[i + 1]
			for j: float in [-1, 1]:
				_strut(arena, where, Vector3(from + 0.55, 58 - 3 * j, SIDE * s), Vector3(to - 0.55, 58 + 3 * j, SIDE * s), 0.75, 0.92)
			if absf(from) < 44.0:
				_solid(arena, where, Vector3(from - 0.48, 55, SIDE * s - 0.45), Vector3(from + 0.48, 61, SIDE * s + 0.45))
	for i in 19: # between its sides
		if i < 18 and i % 2 == 1 or i % 2 == 0:
			for y: float in ([61.4] if i % 2 else [54.6, 61.4]):
				_solid(arena, where, Vector3(-TOWER + 5.0 * i - 0.4, y - 0.47, -SIDE), Vector3(-TOWER + 5.0 * i + 0.4, y + 0.47, SIDE))
	for s: float in [-1, 1]:
		for y: float in [54.6, 61.4]:
			_solid(arena, where, Vector3(51.45 * s - 0.5, y - 0.47, -SIDE), Vector3(51.45 * s + 0.5, y + 0.47, SIDE))
		_solid(arena, where, Vector3(51.45 * s - 0.5, 55, -SIDE - 0.5), Vector3(51.45 * s + 0.5, 61, -SIDE + 0.5))
		_solid(arena, where, Vector3(51.45 * s - 0.5, 55, SIDE - 0.5), Vector3(51.45 * s + 0.5, 61, SIDE + 0.5))
		_strut(arena, where, Vector3(51.45 * s, 55, -SIDE), Vector3(51.45 * s, 61, SIDE), 0.62, 0.8)
		_strut(arena, where, Vector3(51.45 * s, 61, -SIDE), Vector3(51.45 * s, 55, SIDE), 0.62, 0.8)
	# The winch, its cabin, and what hangs from it.
	_solid(arena, where, Vector3(-7.3, 62.4, -4.9), Vector3(7.3, 64.25, 4.9))
	for s: float in [-1, 1]:
		var drum := []
		for i in 8:
			drum.append(Vector2(66.45, 2.45 * s) + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * 2.2)
		_wrapped(arena, where, drum, -5.4, 5.4, false)
		_solid(arena, where, Vector3(-8.4, 64.2, 2.45 * s - 1), Vector3(-5.4, 66.6, 2.45 * s + 1))
	_solid(arena, where, Vector3(3.1, 57.6, 5.8), Vector3(6.7, 61.8, 9.2))
	var turned := Basis((Vector3.RIGHT - slab * slab.x).normalized(), slab, (Vector3.RIGHT - slab * slab.x).normalized().cross(slab))
	_solid(arena, where * Transform3D(turned, Vector3(0.6, 41.6, 0.4)), Vector3(-15, -1.8, -10), Vector3(15, 0, 10))
	for s: float in [-1, 1]:
		_solid(arena, where, Vector3(-9.2, 45.8, 3.5 * s - 0.45), Vector3(9.2, 46.8, 3.5 * s + 0.45))
		_solid(arena, where, Vector3(3.4 * s - 1, 48.6, -0.55), Vector3(3.4 * s + 1, 51.1, 0.55))
		for x: float in [3.4, 8.6]:
			_solid(arena, where, Vector3(x * s - 0.4, 45.85, -3.5), Vector3(x * s + 0.4, 46.75, 3.5))

static func _crane_part(into: Node3D, piece: String, at: Transform3D) -> MeshInstance3D:
	var node := _mesh(into, piece, at, false)
	node.set_instance_shader_parameter("along", Vector2(-1000, 1)) # it's all outside
	return node

# A straight girder between two points, so wide across and so high.
static func _strut(arena: RCArena, where: Transform3D, from: Vector3, to: Vector3, wide: float, high: float) -> void:
	var way := (to - from).normalized()
	var side := way.cross(Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT).normalized()
	var box := BoxShape3D.new()
	box.size = Vector3(from.distance_to(to), high, wide)
	RCRobot.add_shape(arena._solid, box, where * Transform3D(Basis(way, side.cross(way), side), (from + to) / 2.0))

# The solid wrapped round some points, and the same ones on the other side.
static func _hull(arena: RCArena, where: Transform3D, points: PackedVector3Array, both := true) -> void:
	var shape := ConvexPolygonShape3D.new()
	var all := points.duplicate()
	if both:
		for at in points:
			all.append(at * Vector3(1, 1, -1))
	shape.points = all
	RCRobot.add_shape(arena._solid, shape, where)

# What's between two ends along x, wrapped round some points (y, z), on both sides or as they are.
static func _wrapped(arena: RCArena, where: Transform3D, round: Array, from: float, to: float, both: bool) -> void:
	var points := PackedVector3Array()
	for at: Vector2 in round:
		for x: float in [from, to]:
			points.append(Vector3(x, at.x, at.y))
			if both:
				points.append(Vector3(x, at.x, -at.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	RCRobot.add_shape(arena._solid, shape, where)

# An engine's bell, that shots can go into: its outside, and back in from its mouth.
static func _funnel(size: float) -> ConcavePolygonShape3D:
	const OUTLINE := [Vector2(0, 2.9), Vector2(4.1, 2.8), Vector2(5.0, 2.2), Vector2(6.4, 2.75), Vector2(10.0, 4.1), Vector2(13.5, 4.5), Vector2(13.5, 4.2), Vector2(10.0, 3.7), Vector2(6.5, 2.4), Vector2(4.6, 0.0)] # along, and out
	const SIDES := 16
	var faces := PackedVector3Array()
	for i in OUTLINE.size() - 1:
		for j in SIDES:
			var a := Vector2.from_angle(TAU * j / SIDES)
			var b := Vector2.from_angle(TAU * (j + 1) / SIDES)
			var p: Vector2 = OUTLINE[i] * size
			var q: Vector2 = OUTLINE[i + 1] * size
			faces.append_array([Vector3(p.x, a.x * p.y, a.y * p.y), Vector3(q.x, a.x * q.y, a.y * q.y), Vector3(q.x, b.x * q.y, b.y * q.y)])
			faces.append_array([Vector3(p.x, a.x * p.y, a.y * p.y), Vector3(q.x, b.x * q.y, b.y * q.y), Vector3(p.x, b.x * p.y, b.y * p.y)])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	return shape

## The same adrift in space, only to be seen: under one node, with its middle at that node's.
static func adrift(skins: Array, named := Vector2(-1, 0)) -> Node3D:
	var node := Node3D.new()
	_look(node, Transform3D(Basis(), -Vector3((skins.size() * LONG + TORN) / 2.0, (ROOF + BELLY) / 2.0, 0)), skins, named, true)
	return node

static func _look(into: Node3D, where: Transform3D, skins: Array, named: Vector2, space: bool) -> void:
	for i in skins.size():
		for half in 2:
			if not skins[i][half] in WHOLE_SIDES:
				_place(into, where, "Inside", i * LONG, half == 1, named, space)
			_place(into, where, skins[i][half], i * LONG, half == 1, named, space)
	_place(into, where, "Torn", skins.size() * LONG, false, named, space)

# Earth thrown up along the foot of a side, where it came down: only looks, and low enough to drive over.
static func _bank(arena: RCArena, where: Transform3D, long: float, side: float, doors: Array) -> void:
	var lumps := FastNoiseLite.new()
	lumps.seed = 7 + int(side)
	lumps.frequency = 0.11
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ACROSS := 9
	var rows := ceili(long / 0.6)
	for i in rows + 1:
		var x := long * i / rows
		var ends := minf(1.0, minf(x, long - x) / 3.0) # it tails off
		for door: float in doors: # and it's cleared away in front of a door
				ends = minf(ends, clampf((absf(x - door) - 5.0) / 2.0, 0.0, 1.0))
		var foot := where * Vector3(x, 0, HALF * side) # and there's none where it hangs over the river
		ends *= smoothstep(-5.0, -3.5, RCRiver.ground(foot.x, foot.z) - foot.y)
		var high := (0.62 + lumps.get_noise_2d(x, 0) * 0.75) * ends
		var wide := 2.6 + lumps.get_noise_2d(x, 90) * 3.0
		for j in ACROSS + 1:
			var out := float(j) / ACROSS
			var at := where * Vector3(x, 0, (HALF - 0.25 + wide * out) * side)
			var rough := lumps.get_noise_2d(at.x * 7.0, at.z * 7.0) * 0.22 * (1.0 - out)
			at.y = RCRiver.ground(at.x, at.z) + maxf(high, 0.0) * pow(1.0 - out, 1.6) + rough * ends - 0.10 * out - 0.03
			made.set_color(Color(out, 0, 0))
			made.add_vertex(at)
	var turned := side < 0.0
	for i in rows:
		for j in ACROSS:
			var a := i * (ACROSS + 1) + j
			var b := a + ACROSS + 1
			for k: int in ([a, a + 1, b, b, a + 1, b + 1] if turned else [a, b, a + 1, b, b + 1, a + 1]):
				made.add_index(k)
	made.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = made.commit()
	var look := ShaderMaterial.new()
	look.shader = load("res://maps/wreck/bank.gdshader")
	look.set_shader_parameter("noise", load(CLOUDS))
	for map: String in ["gravel_look", "gravel_bumps", "grass_look"]:
		look.set_shader_parameter(map, load("res://maps/textures/%s.webp" % map))
	node.mesh.surface_set_material(0, look)
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	arena.scene.add_child(node)

# A piece, `at` along the ship. The kit's are for the z > 0 side: turned half round, they do the other.
static func _place(into: Node3D, where: Transform3D, piece: String, at: float, turned: bool, named: Vector2, space: bool) -> void:
	var node := _mesh(into, piece, where * (Transform3D(Basis(Vector3.UP, PI), Vector3(at + LONG, 0, 0)) if turned else Transform3D(Basis(), Vector3(at, 0, 0))), space)
	if piece == "Frame":
		node.set_instance_shader_parameter("along", Vector2(-1000, 1)) # so the shader knows it's all outside
	elif piece != "Inside" or space:
		node.set_instance_shader_parameter("along", Vector2(at + LONG, -1) if turned else Vector2(at, 1))
		node.set_instance_shader_parameter("named", named)

static func _mesh(into: Node3D, piece: String, at: Transform3D, space: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _load_piece(piece, space)
	node.transform = at
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if space:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	((into as RCArena).scene if into is RCArena else into).add_child(node)
	return node

static func _solid(arena: RCArena, where: Transform3D, from: Vector3, to: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = (to - from).abs()
	RCRobot.add_shape(arena._solid, box, where * Transform3D(Basis(), (from + to) / 2.0))

# A piece's mesh, each of its surfaces given its look: baked maps for what's painted, the plain dark, and the lamps.
static func _load_piece(piece: String, space: bool) -> ArrayMesh:
	var key := piece + " adrift" if space else piece
	if _pieces.has(key):
		return _pieces[key]
	var kit: Node = load(KIT if piece in HULL else BROKEN_OFF.get(piece, PARTS)).instantiate()
	var mesh: ArrayMesh = (kit.find_child(piece, true, false) as MeshInstance3D).mesh.duplicate()
	kit.free()
	var painted: String = "crane" if BROKEN_OFF.get(piece) == CRANE else "cargo" if BROKEN_OFF.get(piece) == CARGO else "scrap" if BROKEN_OFF.get(piece) == SCRAP else piece.to_lower() if piece in HULL or piece in WHOLE_SIDES or piece in BROKEN_OFF or piece == "Frame" else "parts"
	for i in mesh.get_surface_count():
		var was := mesh.surface_get_material(i)
		var kind := was.resource_name.to_upper() if was else ""
		var look := ShaderMaterial.new()
		if kind in LAMPS:
			look.shader = load("res://maps/wreck/lamp.gdshader")
			for named: String in LAMPS[kind]:
				look.set_shader_parameter(named, LAMPS[kind][named])
		elif kind == "VOID":
			look.shader = load("res://maps/wreck/%s.gdshader" % ("adrift" if space else "dark"))
			if space:
				look.set_shader_parameter("dark", 1.0)
		else:
			look = _painted(painted, space)
		mesh.surface_set_material(i, look)
	_pieces[key] = mesh
	return mesh

static func _painted(maps: String, space: bool) -> ShaderMaterial:
	var key := maps + (" adrift" if space else "")
	if _paints.has(key):
		return _paints[key]
	var look := ShaderMaterial.new()
	look.shader = load("res://maps/wreck/%s.gdshader" % ("adrift" if space else "hull"))
	for map: String in ["color", "orm", "normal"]:
		look.set_shader_parameter(map + "_map", load("res://maps/wreck/%s_%s.png" % [maps, map]))
	if maps == "bell":
		look.set_shader_parameter("rusty", 0.42) # it's better steel
	look.set_shader_parameter("wear_map", load("res://maps/wreck/wear.png"))
	look.set_shader_parameter("noise", load(CLOUDS))
	if RCRiver.water_look and not space: # it knows how high the land is
		for same: String in ["tops", "middle", "size"]:
			look.set_shader_parameter(same, RCRiver.water_look.get_shader_parameter(same))
		look.set_shader_parameter("nooks", load("res://maps/wreck/nooks.png"))
		look.set_shader_parameter("part", 1.0 if maps in ["parts", "cargo"] else 0.0)
	look.set_shader_parameter("name_map", load("res://maps/wreck/name.png"))
	look.set_shader_parameter("detail_map", load("res://hangar/detail.png"))
	_paints[key] = look
	return look
