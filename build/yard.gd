class_name RCYard
## The breaker's yard: a dead space freighter lying across the river, being cut up, under a gantry crane. The wreck's
## made of build/wreck.gd's pieces, and so are the crane, the cargo and the scrap. Three ways from base to base: the north bridge between the clifftops, through the wreck's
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
	[Vector2(-80, -222), Vector2(134, -222), -6.0], # north, high up
	[Vector2(-80, 158), Vector2(80, 158), 9.0], # south, low down
]

## The forcefield (build/field.gd), from the north round to the south: just behind the cliffs round the edge, whose corners are round.
const EDGE := [Vector2(0, -286), Vector2(229, -286), Vector2(278, -273), Vector2(316, -249), Vector2(336, -215), Vector2(340, -171), Vector2(340, -109), Vector2(328, -78), Vector2(313, -56),
	Vector2(313, 101), Vector2(301, 163), Vector2(268, 211), Vector2(224, 244), Vector2(151, 256), Vector2(112, 258), Vector2(78, 294), Vector2(0, 294)]

## The road from behind each base, up between the cliffs and round onto the clifftop: tools/shape_yard.py's, with a dirt track on it.
const ROAD := [Vector2(243, -30), Vector2(255, -52), Vector2(273, -64), Vector2(301, -84), Vector2(324, -117), Vector2(325, -171), Vector2(301, -215), Vector2(255, -228),
	Vector2(206, -207)] # and onto the high bridge

## The other dirt roads, from place to place. The right side's: the left's are the same. tools/build_canyon.gd rounds their corners off.
const ROADS := [
	ROAD,
	[Vector2(235, 34), Vector2(239, 16), Vector2(240, -4), Vector2(237, -22), Vector2(214, -24), Vector2(188, -17), Vector2(155, -6), Vector2(127, 0)], # out of the base to the ship,
	[Vector2(235, 34), Vector2(222, 26), Vector2(209, 25), Vector2(188, 33), Vector2(155, 34), Vector2(133, 14), Vector2(127, 0)], # and the other way round
	[Vector2(235, 34), Vector2(253, 32), Vector2(268, 43), Vector2(275, 67), Vector2(277, 96), Vector2(268, 134), Vector2(250, 171), Vector2(224, 191), Vector2(198, 184), Vector2(164, 173), Vector2(127, 162)], # by the fuel to the low bridge
	[Vector2(155, 34), Vector2(155, 62), Vector2(124, 96), Vector2(111, 123), Vector2(110, 139)], # past the engines to it
	[Vector2(237, -22), Vector2(211, -36), Vector2(164, -39), Vector2(127, -41), Vector2(112, -54), Vector2(110, -92)], # the cutting yard, and up to the shelf
]
## Which of those lead onto a bridge: which road, and which of LINES. They're given their ends by it, so they always meet, wherever it goes: the
## bridges aren't the same on both sides.
const ONTO := { 0: 0, 3: 1, 4: 1 }
const LEAD := 28.0 # metres straight out from a bridge's end that a road comes in from

## Where you drive onto a bridge on that side, and which way from there is off it. (Its end piece goes on from there, under the ground.)
static func bridge_foot(line: int, side: float) -> Array[Vector2]:
	var road := RCBridges.Road.new(LINES[line])
	var over := side > 0.0 # they all go from left to right
	return [road.flat(road.long if over else 0.0), road.way(road.long) if over else -road.way(0.0)]

## ROADS on that side, all the way. Dug: only as far as they're dug into the ground, which stops short of a bridge, as that's shaped by the lie of the
## land at its ends.
static func roads(side: float, dug := false) -> Array[PackedVector2Array]:
	var all: Array[PackedVector2Array] = []
	for r in ROADS.size():
		var road := PackedVector2Array()
		for at: Vector2 in ROADS[r]:
			road.append(Vector2(at.x * side, at.y))
		if ONTO.has(r):
			var foot := bridge_foot(ONTO[r], side)
			road.append_array([foot[0] + foot[1] * LEAD, foot[0] + foot[1] * LEAD / 2.0, foot[0] + foot[1] * (4.0 if dug else -13.0)]) # some of the way under it, as its marks fade out at its end
		all.append(road)
	return all

## And from those right up onto the ship's ramps: three across its mouth, and the one to its roof. Only painted on, after all that grows there's been
## placed, so they move nothing.
const APPROACHES := [
	[Vector2(155, -6), Vector2(127, 0), Vector2(112, 0)],
	[Vector2(188, -17), Vector2(164, -13), Vector2(136, -13), Vector2(112, -13)],
	[Vector2(155, 34), Vector2(145, 22), Vector2(130, 13), Vector2(112, 13)],
	[Vector2(214, -24), Vector2(188, -27), Vector2(151, -30), Vector2(112, -30)],
]
const RAMP_FEET := [Vector2(118, -31), Vector2(118, 16)] # bare all along here
## Where it's worn bare by all that goes on there: from, to, how far round that, and how bare.
const WORN := [
	[Vector2(226, 24), Vector2(226, 44), 22.0, 0.62], [Vector2(216, 0), Vector2(139, 0), 24.0, 0.60], [Vector2(133, -14), Vector2(133, 14), 15.0, 1.0], # the base, and from there to the ship
	[Vector2(216, -58), Vector2(143, -58), 19.0, 0.72], [Vector2(110, -56), Vector2(110, -90), 9.0, 0.7], [Vector2(139, -98), Vector2(139, -98), 12.0, 0.8],
	[Vector2(244, 92), Vector2(244, 92), 19.0, 0.95], [Vector2(209, 62), Vector2(209, 62), 16.0, 0.9], [Vector2(233, 46), Vector2(233, 38), 16.0, 0.7], [Vector2(124, 47), Vector2(151, 62), 15.0, 0.7],
	[Vector2(62, 69), Vector2(86, 90), 34.0, 0.85], [Vector2(122, 145), Vector2(106, 168), 15.0, 0.8], [Vector2(112, 188), Vector2(172, 204), 15.0, 0.85],
	[Vector2(172, -256), Vector2(198, -254), 27.0, 0.85], [Vector2(220, -250), Vector2(220, -250), 13.0, 0.85], [Vector2(172, -174), Vector2(172, -174), 13.0, 0.6],
]

## How far from the nearest tower's or reactor's foot that is, in the drawing's metres: less than 0 under it.
static func stands_by(spot: Vector2) -> float:
	var off := Vector2(absf(spot.x), spot.y).distance_to(RCArena.REACTOR) - RCReactor.FOOT * RCReactor.TIMES / RCRiver.SITES.yard.bigger
	for tower: Array in RCArena.TOWERS:
		if tower[2] is Vector2: # not one on the ship
			off = minf(off, spot.distance_to(tower[2]) - RCTower.FOOT * tower[3] / RCRiver.SITES.yard.bigger)
	return off

## How bare the ground is there, and how strewn with rubble: 0 to 1. `uneven`: metres its edge is out by.
static func worn(spot: Vector2, uneven := 0.0) -> Vector2:
	var at := Vector2(absf(spot.x), spot.y)
	var bare := 0.0
	for one: Array in WORN:
		var off := at.distance_to(Geometry2D.get_closest_point_to_segment(at, one[0], one[1])) + uneven
		bare = maxf(bare, one[3] * (1.0 - smoothstep(one[2] * 0.6, one[2] * 1.2, off)))
	bare = maxf(bare, 0.9 * (1.0 - smoothstep(4.0, 12.0, stands_by(spot) + uneven * 0.4)))
	var stony := 0.0
	for one: Array in blocks():
		if one[0].what == "Heap" and one[0].side != ("right" if spot.x < 0.0 else "left"):
			var big: float = one[0].size
			var off := at.distance_to(one[0].at) + uneven * 0.4
			stony = maxf(stony, 0.75 * (1.0 - smoothstep(6.0 * big, 9.0 * big + 3.0, off)))
	return Vector2(maxf(bare, stony), stony)

## No boulders here. The right side's.
const CLEAR := [
	Rect2(0, -38, 132, 76), # the wreck
	Rect2(30, 52, 80, 78), # the engines
	Rect2(148, -282, 66, 52), # the bow
	Rect2(101, -96, 18, 50), # the way up to the shelf
	Rect2(171, 101, 70, 70), # the hill
	Rect2(24, -72, 62, 24), Rect2(24, 205, 62, 28), # the ways out of the river
	Rect2(119, -96, 18, 28), # between the shelf and the scrap at its foot
	Rect2(70, -103, 34, 19), # the gangway's end
]

const PATHS := { # as RCRiver.PATHS
	"base": [Vector2(-216, 31), ["yard_n", "yard_s", "climb"]],
	"yard_n": [Vector2(-204, -30), ["base", "pass_n"]],
	"yard_s": [Vector2(-204, 31), ["base", "pass_s", "round"]],
	"pass_n": [Vector2(-149, -36), ["yard_n", "mouth"]],
	"pass_s": [Vector2(-149, 35), ["yard_s", "mouth"]],
	"mouth": [Vector2(-125, 0), ["pass_n", "pass_s", "hold_door"]],
	"hold_door": [Vector2(-100, 13), ["mouth", "hold"]],
	"hold": [Vector2(-68, 4), ["hold_door", "hold_gap"]],
	"hold_gap": [Vector2(-49, -10), ["hold", "deck_end"]],
	"deck_end": [Vector2(-25, 0), ["hold_gap", "deck"]],
	"deck": [Vector2(0, -3), ["deck_end", "+deck_end"]],
	"climb": [Vector2(-251, -48), ["base", "gap"]],
	"gap": [Vector2(-290, -76), ["climb", "bend"]],
	"bend": [Vector2(-318, -112), ["gap", "half_way"]],
	"half_way": [Vector2(-321, -166), ["bend", "bend_too"]],
	"bend_too": [Vector2(-299, -211), ["half_way", "climbed"]],
	"climbed": [Vector2(-255, -226), ["bend_too", "top"]],
	"top": [Vector2(-204, -204), ["climbed", "north_end"]],
	"north_end": [Vector2(-162, -222), ["top", "north_bridge"]],
	"north_bridge": [Vector2(0, -230), ["north_end", "+north_end"]],
	"round": [Vector2(-151, 62), ["yard_s", "bank"]],
	"bank": [Vector2(-115, 104), ["round", "south_end"]],
	"south_end": [Vector2(-98, 155), ["bank", "south_bridge"]],
	"south_bridge": [Vector2(0, 169), ["south_end", "+south_end"]],
}
## How high the places that aren't on the ground are.
const STANDS := { "hold_door": FLOOR, "hold": FLOOR, "hold_gap": FLOOR, "deck_end": FLOOR, "deck": FLOOR, "north_bridge": 76.2, "south_bridge": 28.3 }

## What stands about in the yard is in this file, which the test area's mover (build/mover.gd) changes: "Update yard.bat" after moving a lot, so the
## grass, the boulders and the shadows go by it. Each thing has `what` it is, where it's `at`, its `turn` in degrees, and which `side` it's on: the right
## side's place and turn are given even if it's only on the left. Then, for some, its `size`, its `kind`, its `paint` and how many `high`.
##   Container and so on (build/props.gd), CargoCrate and so on (RCWreck.CARGO_BOXES), ScrapPlates and ScrapBits
##   Heap    of scrap: its kind is one of RCWreck.HEAPS
##   Rock    one of the boulders, much bigger than those strewn about by tools/build_canyon.gd
##   Crag    a rock as big as a house or so, one of rocks/cliff_*.glb
##   Ledge   of rock, with the bits that have broken off it: where each is from its middle, its turn and tip, its size and which boulder
const LAYOUT := "res://maps/yard_layout.json"
const PAINTS := { "PALE": RCProps.PALE, "RUST": RCProps.RUST, "BLUE": RCProps.BLUE, "OCHRE": RCProps.OCHRE, "OLIVE": RCProps.OLIVE }
const SIDES := { "both": [-1.0, 1.0], "left": [-1.0], "right": [1.0] }
const TAKES_UP := { "Container": Vector2(21, 9.9), "ContainerOpen": Vector2(29, 9.9), "Tank": Vector2(18.3, 7.7) } # the rest are 4 m or so
static var things := _read() # number -> thing. In here `at` is a Vector2 and `turn` is in radians
static var _blocks := [] # what's to be kept clear of: [thing, half its size, how far round that]. Worked out when it's first asked for

static func _read() -> Dictionary:
	var all := {}
	for one: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(LAYOUT)):
		one.at = Vector2(one.at[0], one.at[1])
		one.turn = deg_to_rad(one.turn)
		one.side = one.get("side", "both")
		all[all.size()] = one
	return all

## Writes them all down again. False if it can't.
static func save() -> bool:
	_blocks.clear()
	var lines := PackedStringArray()
	for one: Dictionary in things.values():
		var line := one.duplicate()
		line.at = [snappedf(one.at.x, 0.01), snappedf(one.at.y, 0.01)]
		line.turn = snappedf(rad_to_deg(wrapf(one.turn, -PI, PI)), 0.01)
		if one.side == "both":
			line.erase("side")
		lines.append(JSON.stringify(_whole(line), "", false))
	var file := FileAccess.open(LAYOUT, FileAccess.WRITE)
	return file != null and file.store_string("[\n" + ",\n".join(lines) + "\n]\n")

# JSON makes every number a fraction: 2 would be written as 2.0.
static func _whole(what: Variant) -> Variant:
	if what is Array:
		return what.map(_whole)
	if what is Dictionary:
		for key: String in what:
			what[key] = _whole(what[key])
	elif what is float and what == floorf(what):
		return int(what)
	return what

static func blocks() -> Array:
	if _blocks.is_empty():
		for one: Dictionary in things.values():
			match one.what:
				"Heap":
					_blocks.append([one, Vector2.ZERO, 7.0 * one.size])
				"ScrapPlates":
					_blocks.append([one, Vector2.ZERO, 4.5])
				"Rock":
					_blocks.append([one, Vector2.ZERO, 1.2 * one.size])
				"Crag":
					_blocks.append([one, Vector2.ZERO, 6.5 * one.size])
				_ when RCProps.is_one(one.what):
					_blocks.append([one, TAKES_UP.get(one.what, Vector2(4, 4)) / 2.0, 0.0])
	return _blocks

## The trees there's something to bump into of, pines up on the clifftop and broad ones below: where, and how high. More grow past the edge (tools/build_canyon.gd).
const TREES := [
	Vector3(209, 127, 16), Vector3(215, 135, 13), Vector3(203, 138, 14), # on the hill
	Vector3(245, -158, 15), Vector3(251, -147, 12), Vector3(214, -158, 14), # the clifftop, inside the road's bend
	Vector3(292, -236, 15), Vector3(239, 201, 14), Vector3(90, 244, 14), # at its edges
]

## Whether any of the bigger things is that near.
static func in_the_way(spot: Vector2, near: float) -> bool:
	if stands_by(spot) < near:
		return true
	var at := Vector2(absf(spot.x), spot.y)
	for one: Array in blocks():
		var off := (at - (one[0].at as Vector2)).rotated(one[0].turn).abs() - (one[1] as Vector2)
		if off.max(Vector2.ZERO).length() < near + one[2]:
			return true
	return false

## Whether a boulder of that size can be there: not in the way of what's built, or of where bots drive.
static func room_for(spot: Vector2, size: float) -> bool:
	var at := Vector2(-absf(spot.x), spot.y)
	for area: Rect2 in CLEAR:
		if area.grow(size * 1.2).has_point(Vector2(-at.x, at.y)):
			return false
	if size > 0.7 and worn(spot).x > 0.4: # nor where people work
		return false
	if in_the_way(spot, 1.0 + size * 1.2) or size > 0.7 and stands_by(spot) < 14.0 + size * 1.2: # with room to fight round a tower
		return false
	for one: Array in blocks(): # with a way round each heap, for robots
		if size > 0.9 and one[0].what == "Heap" and Vector2(absf(spot.x), spot.y).distance_to(one[0].at) < one[2] + 9.0 + size * 1.2:
			return false
	for named: String in PATHS:
		for next: String in PATHS[named][1]:
			if PATHS.has(next) and at.distance_to(Geometry2D.get_closest_point_to_segment(at, PATHS[named][0], PATHS[next][0])) < 6.0 + size * 1.2:
				return false
	return true

## All the way round, in order.
static func outline() -> PackedVector2Array:
	var points := PackedVector2Array(EDGE.slice(1, -1)) # not the two in the middle, which it goes straight past
	for i in range(EDGE.size() - 2, 0, -1): # the left side's, back up
		points.append(EDGE[i] * Vector2(-1, 1))
	return points

static func build(arena: RCArena) -> void:
	for side: float in [-1, 1]:
		_wreck(arena, side)
		_landmarks(arena, side)
		for tree: Vector3 in TREES:
			var trunk := CylinderShape3D.new()
			trunk.radius = tree.z * 0.03
			trunk.height = tree.z * 0.6
			RCRobot.add_shape(arena._solid, trunk, Transform3D(Basis(), Vector3(tree.x * side, RCRiver.ground(tree.x * side, tree.y) + tree.z * 0.27, tree.y)))

	for number: int in things:
		for side: float in SIDES[things[number].side]:
			stand(arena, number, side)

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

# What's left of its cargo: where, turned how much, and how far up. It's all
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
static func _cargo(arena: RCArena, side: float) -> void:
	for piece: String in CARGO:
		for one: Array in CARGO[piece]:
			RCWreck.cargo(arena, piece, Transform3D(Basis(Vector3.UP, one[1] * side), Vector3(one[0].x * side, FLOOR + one[2], one[0].y)))

# Something as big in each place on both sides: the bow and a big heap of scrap on one, containers and the engines on the other.
static func _landmarks(arena: RCArena, side: float) -> void:
	if side < 0.0:
		# The bow, on the clifftop, its cut end towards the north bridge.
		RCWreck.bow(arena, Transform3D(Basis(Vector3.UP, -0.3), Vector3(-204, CLIFFTOP, -264)), 1.5)
	else:
		# The engines, on the spit, their bells turned to the bridge's end. The ground falls away that way, and they lean with it.
		RCWreck.engines(arena, Transform3D(Basis(Vector3.RIGHT, 0.061) * Basis(Vector3.UP, -0.93), Vector3(57, 27.0, 73)))

## Stands one of `things` on one of its sides, and notes in the arena what that added to it.
static func stand(arena: RCArena, number: int, side: float) -> void:
	var one: Dictionary = things[number]
	var at := where(one, side)
	var looks := arena.scene.get_child_count()
	var solids := arena._solid.get_child_count()
	match one.what:
		"Heap":
			RCWreck.heap(arena, one.kind, at, one.size)
		"ScrapPlates", "ScrapBits":
			RCWreck.scrap(arena, one.what, at, one.get("size", 1.0))
		"Rock":
			RCRiver.stone(arena, int(one.kind), at, one.size)
		"Crag":
			RCRiver.stone(arena, RCRiver.CRAG + int(one.kind), at, one.size)
		"Ledge":
			RCRiver.stone(arena, 6 + int(one.kind), at, one.size)
			for bit: Array in one.bits:
				var off := Vector2(bit[0], bit[1]).rotated(-one.turn)
				var spot := Vector2((one.at.x + off.x) * side, one.at.y + off.y)
				var turned := Basis.from_euler(Vector3(deg_to_rad(bit[3]), 0, deg_to_rad(bit[4]))) * Basis(Vector3.UP, one.turn + deg_to_rad(bit[2]))
				RCRiver.stone(arena, int(bit[6]), Transform3D(turned, Vector3(spot.x, RCRiver.ground(spot.x, spot.y) + bit[5] * 0.3, spot.y)), bit[5])
		_ when RCProps.is_one(one.what):
			var paint: Color = PAINTS[one.get("paint", "PALE")]
			for i in int(one.get("high", 1)): # what's on top isn't quite straight, and is another colour
				RCProps.put(arena, one.what, at * Transform3D(Basis(Vector3.UP, -0.07 * i), Vector3(0, RCProps.STACK * i, 0)), paint if i == 0 else RCProps.RUST if paint != RCProps.RUST else RCProps.OCHRE)
		_:
			RCWreck.cargo(arena, one.what, at, true)
	var added: Array[Node] = []
	for i in range(looks, arena.scene.get_child_count()):
		added.append(arena.scene.get_child(i))
	var hard: Array[Node] = []
	for i in range(solids, arena._solid.get_child_count()):
		hard.append(arena._solid.get_child(i))
	arena.stood[Vector2i(number, int(side))] = [added, hard]

## Where one goes on that side: on the lowest ground under it, so it never hangs in the air.
static func where(one: Dictionary, side: float) -> Transform3D:
	var at := Vector2(one.at.x * side, one.at.y)
	var turn: float = one.turn * side
	match one.what:
		"Heap":
			return _put(side, one.at, one.turn, 5.0 * one.size)
		"ScrapPlates":
			return _put(side, one.at, one.turn, 4.0)
		"ScrapBits": # they lie along the ground
			var lie := func(dx: float, dz: float) -> float: return RCRiver.ground(at.x + dx, at.y + dz)
			var up := Vector3(lie.call(-3, 0) - lie.call(3, 0), 6.0, lie.call(0, -3) - lie.call(0, 3)).normalized()
			return Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn), Vector3(at.x, lie.call(0, 0), at.y))
		"Rock": # half buried
			return Transform3D(Basis.from_euler(Vector3(0.08, 0, 0.06 * side)) * Basis(Vector3.UP, turn), Vector3(at.x, _lowest(side, one.at, one.size) + one.size * 0.45, at.y))
		"Crag":
			return Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, _lowest(side, one.at, 5.0 * one.size), at.y))
		"Ledge": # its front is at -z
			var front := at - Vector2(sin(turn), cos(turn)) * 4.0
			return Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, (RCRiver.ground(at.x, at.y) + RCRiver.ground(front.x, front.y)) / 2.0 - 0.3, at.y))
		_ when RCProps.is_one(one.what): # what's open faces the same way north or south on both sides
			var half: Vector2 = TAKES_UP.get(one.what, Vector2(3, 3)) / 2.0
			var low := INF
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2.ZERO]:
				var spot := (one.at as Vector2) + (corner * half).rotated(-one.turn)
				low = minf(low, RCRiver.ground(spot.x * side, spot.y))
			return Transform3D(Basis(Vector3.UP, one.turn if side > 0.0 else PI - one.turn), Vector3(at.x, low - 0.05, at.y))
	return Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, _lowest(side, one.at, 2.4) - 0.05, at.y))

static func _put(side: float, at: Vector2, turn: float, reach: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn if side > 0.0 else PI - turn), Vector3(at.x * side, _lowest(side, at, reach), at.y))

static func _lowest(side: float, at: Vector2, reach: float) -> float:
	var low := RCRiver.ground(at.x * side, at.y)
	for i in 8:
		var spot := at + Vector2.from_angle(i * TAU / 8.0) * reach
		low = minf(low, RCRiver.ground(spot.x * side, spot.y))
	return low

