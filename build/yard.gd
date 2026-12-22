class_name RCYard
## The breaker's yard: a dead space freighter lying across the river, being cut up, under a gantry crane. The wreck's
## made of build/wreck.gd's pieces, and so are the crane and the cargo; the containers and scrap are still a block-out, in plain boxes. Three ways from base to base: the north bridge between the clifftops, through the wreck's
## hold (or over its roof, or along the river under it), and the low south bridge. Under the north cliff there's a ledge,
## with a gangway from it to the wreck's roof. South of each base is a hill,
## sloping up from the outer corner. A long road goes from behind each base, up between the cliffs and round onto the clifftop. The ground's from tools/shape_yard.py, which has to agree with where things are
## here. Everything is in metres, x east, y up, z south, and the same on both sides, but for what it's dressed up as. Only the
## right side's listed: x is mirrored for the left.

const FLOOR := 29.5 # the hold's
const DECK := 37.5 # the side decks in it
const ROOF := 50.0
const BELLY := 23.0 # its underside, over the river
const LEDGE := 43.0
const CLIFFTOP := 74.0
const CUT := 17.0 # how far from the middle each half of the wreck starts
const MOUTH := 105.0 # and ends
const HALF := 25.0 # half its width

const LINES := [ # as RCBridges.LINES
	[Vector2(-80, -185), Vector2(134, -185), -6.0], # north, high up
	[Vector2(-80, 132), Vector2(80, 132), 9.0], # south, low down
]

## The invisible walls, from the north round to the south: just behind the cliffs round the edge, whose corners are round.
const EDGE := [Vector2(0, -238), Vector2(190, -238), Vector2(232, -226), Vector2(262, -206), Vector2(279, -180), Vector2(283, -150), Vector2(283, -108), Vector2(272, -78), Vector2(259, -56),
	Vector2(259, 90), Vector2(250, 136), Vector2(224, 174), Vector2(186, 200), Vector2(140, 210), Vector2(112, 212), Vector2(78, 245), Vector2(0, 245)]

## The road from behind each base, up between the cliffs and round onto the clifftop: tools/shape_yard.py's, with a dirt track on it.
const ROAD := [Vector2(204, -30), Vector2(214, -52), Vector2(228, -64), Vector2(250, -84), Vector2(268, -114), Vector2(269, -150), Vector2(250, -180), Vector2(214, -190),
	Vector2(170, -174), Vector2(146, -185), Vector2(134, -185)]

## No boulders here. The right side's.
const CLEAR := [
	Rect2(0, -38, 132, 76), # the wreck
	Rect2(30, 44, 80, 78), # the engines
	Rect2(122, -238, 66, 52), # the bow
	Rect2(101, -96, 18, 50), # the way up to the shelf
	Rect2(136, 82, 70, 70), # the hill
	Rect2(24, -72, 62, 24), Rect2(24, 166, 62, 28), # the ways out of the river
	Rect2(70, -103, 34, 19), # the gangway's end
]

const PATHS := { # as RCRiver.PATHS
	"base": [Vector2(-212, 0), ["yard_n", "yard_s", "climb"]],
	"yard_n": [Vector2(-168, -30), ["base", "pass_n"]],
	"yard_s": [Vector2(-168, 31), ["base", "pass_s", "round"]],
	"pass_n": [Vector2(-139, -36), ["yard_n", "mouth"]],
	"pass_s": [Vector2(-139, 35), ["yard_s", "mouth"]],
	"mouth": [Vector2(-125, 0), ["pass_n", "pass_s", "hold_door"]],
	"hold_door": [Vector2(-100, 13), ["mouth", "hold"]],
	"hold": [Vector2(-68, 4), ["hold_door", "hold_gap"]],
	"hold_gap": [Vector2(-49, -10), ["hold", "deck_end"]],
	"deck_end": [Vector2(-25, 0), ["hold_gap", "deck"]],
	"deck": [Vector2(0, -3), ["deck_end", "+deck_end"]],
	"climb": [Vector2(-211, -48), ["base", "gap"]],
	"gap": [Vector2(-241, -76), ["climb", "bend"]],
	"bend": [Vector2(-263, -110), ["gap", "half_way"]],
	"half_way": [Vector2(-266, -147), ["bend", "bend_too"]],
	"bend_too": [Vector2(-248, -177), ["half_way", "climbed"]],
	"climbed": [Vector2(-214, -188), ["bend_too", "top"]],
	"top": [Vector2(-168, -172), ["climbed", "north_end"]],
	"north_end": [Vector2(-145, -185), ["top", "north_bridge"]],
	"north_bridge": [Vector2(0, -191), ["north_end", "+north_end"]],
	"round": [Vector2(-140, 60), ["yard_s", "bank"]],
	"bank": [Vector2(-115, 92), ["round", "south_end"]],
	"south_end": [Vector2(-98, 130), ["bank", "south_bridge"]],
	"south_bridge": [Vector2(0, 141), ["south_end", "+south_end"]],
}
const LANES := { "pass_n": "middle", "pass_s": "middle", "mouth": "middle", "hold_door": "middle", "hold": "middle", "hold_gap": "middle", "deck_end": "middle", "deck": "middle",
	"climb": "top", "gap": "top", "bend": "top", "half_way": "top", "bend_too": "top", "climbed": "top", "top": "top", "north_end": "top", "north_bridge": "top",
	"round": "bottom", "bank": "bottom", "south_end": "bottom", "south_bridge": "bottom" }
## How high the places that aren't on the ground are.
const STANDS := { "hold_door": FLOOR, "hold": FLOOR, "hold_gap": FLOOR, "deck_end": FLOOR, "deck": FLOOR, "north_bridge": 76.2, "south_bridge": 28.3 }

## Whether a boulder of that size can be there: not in the way of what's built, or of where bots drive.
static func room_for(spot: Vector2, size: float) -> bool:
	var at := Vector2(-absf(spot.x), spot.y)
	for area: Rect2 in CLEAR:
		if area.grow(size * 1.2).has_point(Vector2(-at.x, at.y)):
			return false
	for named: String in PATHS:
		for next: String in PATHS[named][1]:
			if PATHS.has(next) and at.distance_to(Geometry2D.get_closest_point_to_segment(at, PATHS[named][0], PATHS[next][0])) < 6.0 + size * 1.2:
				return false
	return true

static func build(arena: RCArena) -> void:
	var hull := RCModels.lit(Color(0.42, 0.33, 0.17), 0.1, 0.8)
	var scrap := RCModels.lit(Color(0.33, 0.31, 0.29), 0.1, 0.85)
	for side: float in [-1, 1]:
		_wreck(arena, side)
		_cover(arena, side, hull, scrap)
		for i in EDGE.size() - 1:
			var from := Vector3(EDGE[i].x * side, 0, EDGE[i].y)
			var to := Vector3(EDGE[i + 1].x * side, 0, EDGE[i + 1].y)
			var wall := BoxShape3D.new()
			wall.size = Vector3(from.distance_to(to) + 1.0, RCArena.WALL_HEIGHT, 1.0)
			RCRobot.add_shape(arena._solid, wall, Transform3D(Basis(Vector3.UP, atan2(from.z - to.z, to.x - from.x)), (from + to) / 2.0))

	# The gap between the halves: open to both bridges, with a little cover.
	for i in 3:
		for j in 5:
			RCWreck.part(arena, "Deck", Transform3D(Basis(), Vector3(-CUT + CUT * 2.0 * i / 3.0, FLOOR, -HALF + HALF * 2.0 * (j + 0.5) / 5.0)), Vector3(CUT * 2.0 / 33.0, 1, HALF * 2.0 / 47.5))
		for z: float in [-20, 0, 20]:
			RCWreck.part(arena, "Girder", Transform3D(Basis(), Vector3(-CUT + CUT * 2.0 * i / 3.0, FLOOR - 1.35, z)), Vector3(CUT * 2.0 / 33.0, 1, 1))
	# And over it, a bridge between the side decks, on the north side only. It's railed on the river's side, and open on the other.
	for i in 3:
		var from := Vector3(-CUT + CUT * 2.0 * i / 3.0, DECK, -17.7)
		RCWreck.part(arena, "Deck", Transform3D(Basis(), from), Vector3(CUT * 2.0 / 33.0, 1, 1))
		RCWreck.part(arena, "Rail", Transform3D(Basis(), from + Vector3(0, 0, -4.6)), Vector3(CUT * 2.0 / 33.0, 1, 1))
	RCWreck.trestle(arena, Vector3(0, DECK - 1.39, -17.7), 1.1, FLOOR)
	RCWreck.cargo(arena, "CargoLong", Transform3D(Basis(), Vector3(0, FLOOR, 10)))
	for side: float in [-1, 1]:
		_cargo(arena, side)

	# The crane, standing in the river with its beam along it, and a slab of the roof hanging from it.
	RCWreck.crane(arena, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, RCRiver.WATER, 0)))

# Half of the wreck, of the pieces build/wreck.gd puts together: seven slices from its mouth in, and a torn end over the river. In
# the hold two walls stop it being seen or shot straight through, and there's a way up: a ramp along the north side to the side
# decks, a gangway across, and another ramp along the south side, out through the roof.
static func _wreck(arena: RCArena, side: float) -> void:
	var where := Transform3D(Basis(Vector3.UP, PI if side > 0.0 else 0.0), Vector3(MOUTH * side, FLOOR, 0))
	var sides := [["Fins", "Mount"], ["Peel", "Fins"], ["Open", "Peel"], ["Door", "Holed"], ["Open", "Mount"], ["Mount", "Fins"], ["Fins", "Mount"]] # south, north
	if side > 0.0: # a slice's first is its z > 0 side, which is north once it's turned round
		for slice: Array in sides:
			slice.reverse()
	RCWreck.run(arena, where, sides, Vector2(0 if side < 0.0 else 1, 42.0), true)
	# The hold's walls. A Bulkhead's reaches to its z > 0 side.
	var north := Basis(Vector3.UP, PI)
	RCWreck.part(arena, "Bulkhead", Transform3D(north, Vector3(99.5 * side, FLOOR, 0)))
	RCWreck.part(arena, "Gate", Transform3D(Basis(), Vector3(50 * side, FLOOR, 0)))
	for one: Array in [["Louvre", 5.3], ["Cover", 11.1], ["Pipes", 16.9]]: # facing whoever comes in
		RCWreck.part(arena, one[0], Transform3D(Basis(Vector3.UP, PI / 2.0 * side), Vector3(100.0 * side - 0.2 * side, FLOOR + 9.4, -one[1])))
	# The side decks, from the torn end in, and the gangway between them.
	for x: float in [39, 28, 17]:
		var from := x if side > 0.0 else -x - 11.0
		var sort := "SideDeck" if x > 17.0 else "Deck"
		RCWreck.part(arena, sort, Transform3D(north, Vector3(from + 11.0, DECK, -17.7)))
		if x < 39.0:
			# The south one's in line with the ramp up from it, which has to clear the hull's slanting edge, with a strip along the wall.
			RCWreck.part(arena, "Deck", Transform3D(Basis(), Vector3(from, DECK, 15.1)), Vector3(1, 1, 9.0 / 9.5))
			RCWreck.part(arena, sort, Transform3D(Basis(), Vector3(from, DECK, 21.025)), Vector3(1, 1, 0.3))
	for i in 2:
		RCWreck.part(arena, "Deck", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(27.5 * side, DECK, -12.95 + 11.775 * i)), Vector3(11.775 / 11.0, 1, 1))
		RCWreck.part(arena, "Rail", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(32.1 * side, DECK, -12.95 + 11.775 * i)), Vector3(11.775 / 11.0, 1, 1))
	RCWreck.part(arena, "Rail", Transform3D(Basis(), Vector3(39 if side > 0.0 else -50, DECK, -13.1)))
	RCWreck.ramp(arena, Vector3(83 * side, FLOOR, -17.7), Vector3(50 * side, DECK, -17.7), 9.5)
	RCWreck.ramp(arena, Vector3(39 * side, DECK, 15.1), Vector3(83 * side, ROOF, 15.1), 9.0)
	RCWreck.trestle(arena, Vector3(60.2 * side, lerpf(DECK, ROOF, (60.2 - 39.0) / 44.0) - 0.7, 15.1), 0.9, FLOOR) # only this side of the door: bots cut the corner on the other
	# A wall under the first one's low end, so nothing that swings wide round the Gate gets wedged there.
	RCWreck.part(arena, "Lintel", Transform3D(Basis(), Vector3(66 * side, FLOOR + 3.3, -17.7)), Vector3(1, 3.3 / 2.3, 0.94))
	for x: float in [50, 83]:
		RCWreck.part(arena, "Lintel", Transform3D(Basis(), Vector3(x * side, ROOF, 15.2)))
	# In at the mouth, four ramps side by side, and at the door, with its lamps.
	for z: float in [-15, -5, 5, 15]:
		RCWreck.ramp(arena, Vector3(121 * side, 27.7, z), Vector3((MOUTH + 0.6) * side, FLOOR, z), 10.1) # with no crack between them
	RCWreck.ramp(arena, Vector3(66.5 * side, 27.7, HALF + 12.0), Vector3(66.5 * side, FLOOR, HALF - 0.1), 9.6)
	RCWreck.part(arena, "Flood", Transform3D(Basis(), Vector3(66.5 * side, FLOOR + 7.12, HALF + 0.42)))
	for x: float in [61.4, 71.6]:
		RCWreck.part(arena, "Beacon", Transform3D(Basis(), Vector3(x * side, FLOOR + 8.3, HALF + 0.15)))
	# Up the outside, on trestles, to a landing against the roof's edge.
	RCWreck.ramp(arena, Vector3(121 * side, 27.7, -30), Vector3(42 * side, ROOF, -30))
	for x: float in [44, 64, 88]:
		RCWreck.trestle(arena, Vector3(x * side, lerpf(27.7, ROOF, (121.0 - x) / 79.0) - 0.75, -30))
	RCWreck.trestle(arena, Vector3(22 * side, ROOF - 0.75, -30))
	for i in 2:
		RCWreck.part(arena, "Deck", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3((25.5 + 11.0 * i) * side, ROOF, -35)), Vector3(14.3 / 11.0, 1, 11.0 / 9.5))
		RCWreck.part(arena, "Rail", Transform3D(Basis(), Vector3((20.0 + 11.0 * i) * side - (11.0 if side < 0.0 else 0.0), ROOF, -34.9)))
	RCWreck.part(arena, "Rail", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(20.1 * side, ROOF, -35)), Vector3(14.0 / 11.0, 1, 1))
	# The gangway from the ledge to the roof, high over the yard, and where it lands.
	var from := Vector3(80 * side, LEDGE + 0.1, -93)
	var to := Vector3(80 * side, ROOF, -HALF + 4.2)
	RCWreck.ramp(arena, from, to)
	for i in 3:
		RCWreck.part(arena, "Deck", Transform3D(Basis(), Vector3(87.5 * side - 13.5 + 9.0 * i, LEDGE + 0.1, -92.5)), Vector3(9.0 / 11.0, 1, 13.0 / 9.5))
	for z: float in [-44, -74]:
		var top := from.lerp(to, (z - from.z) / (to.z - from.z)) - Vector3(0, 0.75, 0)
		RCWreck.trestle(arena, top)
	var slope := (to - from).normalized()
	for x: float in [75.2, 84.8]: # rails, from where there's been room to turn onto it
		for i in 6:
			RCWreck.part(arena, "Rail", Transform3D(Basis(slope, Vector3.RIGHT.cross(slope) * -1.0, Vector3.LEFT), from.lerp(to, 0.11 + i * 0.145) + Vector3((x - 80.0) * side, 0, 0)), Vector3(from.distance_to(to) * 0.145 / 11.0, 1, 1))
	# What it's propped up on, out over the river.
	for z: float in [-15, 15]:
		RCWreck.prop(arena, Vector3(33 * side, BELLY, z), Vector3.UP, Vector3(24 * side, RCRiver.ground(24 * side, z) - 0.1, z))

# What's left of its cargo, and what the breakers have got as far as carrying out: where, turned how much, and how far up. It's all
# well clear of PATHS. Run tools/note_wreck.gd after moving any that's in the ship, for the shade round it.
const CARGO := {
	"CargoCrate": [[Vector2(45, 17), 1.57, 0.0], [Vector2(45, 12.7), 1.60, 0.0], [Vector2(45.1, 15.1), 1.50, 3.0], [Vector2(24, 10.5), 0.35, 0.0],
		[Vector2(54, 16.6), 1.54, 0.0], [Vector2(95.6, -14.6), 1.57, 0.0], [Vector2(95.4, -14.4), 1.66, 3.0], [Vector2(84.7, 20.4), 0.05, 0.0]],
	"CargoLong": [[Vector2(31, -20), 0.0, 0.0], [Vector2(54.2, 9), 1.57, 0.0]],
	"CargoTank": [[Vector2(12.5, -14), 1.57, 0.0], [Vector2(95.6, -8), 1.57, 0.0]],
	"CargoMachine": [[Vector2(34, 20.2), -0.06, 0.0], [Vector2(95.4, -1), 1.50, 0.0]],
	"CargoStack": [[Vector2(12.7, -9), 0.12, 0.0], [Vector2(40.6, 19.6), 0.3, 0.0], [Vector2(54.2, 20.4), 0.15, 0.0], [Vector2(88.6, 20.3), -0.1, 0.0]],
	"CargoBurst": [[Vector2(38.4, -20.4), 0.05, 0.0], [Vector2(79.6, 20.2), 3.1, 0.0]],
}
const CARRIED_OUT := { # and by its door and its mouth, on the ground
	"CargoCrate": [[Vector2(76.5, 33.5), 0.5]], "CargoStack": [[Vector2(74.5, 29.2), 0.1]], "CargoBurst": [[Vector2(57.6, 30.5), 0.8]],
	"CargoLong": [[Vector2(112, 24.8), 0.05]], "CargoTank": [[Vector2(113.5, -22.5), 0.02]],
}
static func _cargo(arena: RCArena, side: float) -> void:
	for piece: String in CARGO:
		for one: Array in CARGO[piece]:
			RCWreck.cargo(arena, piece, Transform3D(Basis(Vector3.UP, one[1] * side), Vector3(one[0].x * side, FLOOR + one[2], one[0].y)))
	for piece: String in CARRIED_OUT:
		for one: Array in CARRIED_OUT[piece]:
			RCWreck.cargo(arena, piece, Transform3D(Basis(Vector3.UP, one[1] * side), Vector3(one[0].x * side, _lowest(side, one[0], 2.4) - 0.05, one[0].y)), true)

# Something as big in each place on both sides: the bow and the engines on one, stacks of scrap and containers on the other.
static func _cover(arena: RCArena, side: float, hull: Material, scrap: Material) -> void:
	var rust := RCModels.lit(Color(0.33, 0.21, 0.14), 0.15, 0.85)
	var green := RCModels.lit(Color(0.25, 0.29, 0.22), 0.1, 0.8)
	var pale := RCModels.lit(Color(0.45, 0.43, 0.38), 0.1, 0.8)
	if side < 0.0:
		# The bow, on the clifftop, its cut end towards the north bridge.
		RCWreck.bow(arena, Transform3D(Basis(Vector3.UP, -0.3), Vector3(-178, CLIFFTOP, -220)), 1.5)
		_stand(arena, side, Vector2(84, 84), Vector3(42, 9, 28), scrap)
		_stand(arena, side, Vector2(88, 82), Vector3(22, 17, 17), rust)
	else:
		_stand(arena, side, Vector2(154, -212), Vector3(48, 11, 34), scrap)
		_stand(arena, side, Vector2(151, -210), Vector3(28, 24, 22), rust)
		# The engines, on the spit, their bells turned to the bridge's end. The ground falls away that way, and they lean with it.
		RCWreck.engines(arena, Transform3D(Basis(Vector3.RIGHT, 0.061) * Basis(Vector3.UP, -0.93), Vector3(57, 27.0, 66)))
	# In front of the base: tall enough to hide it from the clifftop.
	_stand(arena, side, Vector2(184, 0), Vector3(4, 9.5, 28), pale)
	_stand(arena, side, Vector2(195, -36), Vector3(4, 10.5, 28), pale)
	_stand(arena, side, Vector2(195, 36), Vector3(4, 7, 26), pale)
	for at: Array in [[Vector2(140, -58), 0.3], [Vector2(124, 46), 1.3], [Vector2(198, 78), -0.5], [Vector2(110, 158), 0.2], [Vector2(150, -153), 0.2], [Vector2(162, -106), 0.9]]:
		_containers(arena, side, at[0], at[1], [rust, green, pale])
	for at: Array in [[Vector2(178, -62), 0.4, 1.0], [Vector2(176, 60), 1.1, 0.9], [Vector2(178, -96), 0.3, 0.6], [Vector2(228, 88), 0.0, 1.0], [Vector2(142, 150), 0.8, 0.9], [Vector2(137, -98), 0.2, 0.7], [Vector2(192, -202), 0.9, 0.9], [Vector2(92, -114), 0.5, 0.6], [Vector2(116, 150), 0.7, 0.8]]:
		_scrap_pile(arena, side, at[0], at[1], at[2], [scrap, rust, hull])

# Containers, 12 m long, stood about as they were left, some two high.
static func _containers(arena: RCArena, side: float, at: Vector2, turn: float, looks: Array) -> void:
	for one: Array in [[Vector2(0, 0), 0.0, 0], [Vector2(1.5, 3.4), 0.06, 0], [Vector2(0.8, 1.6), -0.10, 1], [Vector2(9.6, -4.6), 1.35, 0]]:
		var spot: Vector2 = at + (one[0] as Vector2).rotated(-turn)
		var y: float = _lowest(side, spot, 5.0) + 1.45 + 2.9 * one[2]
		arena.block(Vector3(spot.x * side, y, spot.y), Vector3(12, 2.9, 2.8), looks[hash(one[0]) % 3 if one[2] == 0 else 1], true, (turn + one[1]) * side)

# A heap of cut plates and beams: a low mound to drive round, or up its flatter side.
static func _scrap_pile(arena: RCArena, side: float, at: Vector2, turn: float, size: float, looks: Array) -> void:
	for one: Array in [[Vector2(0, 0), Vector3(9, 2.6, 7), 0.0, 0.0, 0], [Vector2(1.5, 0.5), Vector3(6, 4.6, 4.5), 0.5, 0.0, 1], [Vector2(-5, 1), Vector3(8, 0.7, 5), 0.15, 0.30, 2],
			[Vector2(4.5, -3), Vector3(7, 1.8, 3), 0.9, 0.12, 0], [Vector2(2, 4.6), Vector3(10, 1.0, 1.0), -0.35, 0.16, 1]]:
		var spot: Vector2 = at + (one[0] as Vector2).rotated(-turn) * size
		var block: Vector3 = one[1] * size
		arena.block(Vector3(spot.x * side, _lowest(side, at, 5.0 * size) + block.y / 2.0 + (block.x * 0.5 * sin(one[3]) if one[3] else 0.0), spot.y), block, looks[one[4]], true, (turn + one[2]) * side, one[3] * side)

static func _lowest(side: float, at: Vector2, reach: float) -> float:
	var low := RCRiver.ground(at.x * side, at.y)
	for i in 8:
		var spot := at + Vector2.from_angle(i * TAU / 8.0) * reach
		low = minf(low, RCRiver.ground(spot.x * side, spot.y))
	return low

# A box between two corners, on the right side, or mirrored on the left.
static func _box(arena: RCArena, side: float, from: Vector3, to: Vector3, look: Material) -> void:
	var middle := (from + to) / 2.0
	arena.block(Vector3(middle.x * side, middle.y, middle.z), to - from, look)

# A box standing on the ground, sunk in as far as the lowest ground under it.
static func _stand(arena: RCArena, side: float, at: Vector2, size: Vector3, look: Material) -> void:
	var low := INF
	var high := -INF
	for i in 5:
		for j in 5:
			var here := RCRiver.ground((at.x + size.x * (i / 4.0 - 0.5)) * side, at.y + size.z * (j / 4.0 - 0.5))
			low = minf(low, here)
			high = maxf(high, here)
	_box(arena, side, Vector3(at.x - size.x / 2.0, low - 0.5, at.y - size.z / 2.0), Vector3(at.x + size.x / 2.0, high + size.y, at.y + size.z / 2.0), look)

# Something to drive up along x, between two points on its top (x, height).
static func _slope(arena: RCArena, side: float, from: Vector2, to: Vector2, z: float, wide: float, look: Material) -> void:
	if from.x > to.x:
		var swap := from
		from = to
		to = swap
	var along := to - from
	var middle := (from + to) / 2.0 + Vector2(along.y, -along.x).normalized() * 0.4
	arena.block(Vector3(middle.x * side, middle.y, z), Vector3(along.length() + 0.3, 0.8, wide), look, true, 0.0, along.angle() * side)

# The same along z, between two points on its top (z, height), from north to south.
static func _across(arena: RCArena, side: float, x: float, wide: float, from: Vector2, to: Vector2, look: Material) -> void:
	var along := to - from
	var middle := (from + to) / 2.0 + Vector2(along.y, -along.x).normalized() * 0.4
	arena.block(Vector3(x * side, middle.y, middle.x), Vector3(along.length() + 0.3, 0.8, wide), look, true, -PI / 2.0, along.angle())
