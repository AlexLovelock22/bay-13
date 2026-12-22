class_name RCYard
## The breaker's yard: a dead space freighter lying across the river, being cut up, under a gantry crane. This is a block-out,
## in plain boxes, to try the layout. Three ways from base to base: the north bridge between the clifftops, through the wreck's
## hold (or over its roof, or along the river under it), and the low south bridge. Half way up the north cliff there's a ledge,
## with a gangway from it to the wreck's roof. The ground's from tools/shape_yard.py, which has to agree with where things are
## here. Everything is in metres, x east, y up, z south, and the same on both sides, but for what it's dressed up as. Only the
## right side's listed: x is mirrored for the left.

const FLOOR := 29.5 # the hold's
const DECK := 37.5 # the side decks in it
const ROOF := 50.0
const BELLY := 23.0 # its underside, over the river
const LEDGE := 43.0
const CUT := 17.0 # how far from the middle each half of the wreck starts
const MOUTH := 105.0 # and ends
const HALF := 25.0 # half its width
const WALL := 2.0

const LINES := [ # as RCBridges.LINES
	[Vector2(-68, -148), Vector2(68, -148), -10.0], # north, high up
	[Vector2(-66, 132), Vector2(66, 132), 9.0], # south, low down
]

## The invisible walls, from the north round to the south: just behind the cliffs round the edge, whose corners are round.
const EDGE := [Vector2(0, -238), Vector2(138, -238), Vector2(176, -230), Vector2(208, -209), Vector2(229, -177), Vector2(238, -138), Vector2(259, -70),
	Vector2(259, 90), Vector2(250, 136), Vector2(224, 174), Vector2(186, 200), Vector2(140, 210), Vector2(112, 212), Vector2(78, 245), Vector2(0, 245)]

## No boulders here. The right side's.
const CLEAR := [
	Rect2(0, -38, 132, 76), # the wreck
	Rect2(76, 60, 48, 46), # the engines
	Rect2(100, -210, 40, 32), # the bow
	Rect2(198, -108, 28, 80), Rect2(136, -164, 28, 72), Rect2(101, -96, 18, 50), Rect2(86, -140, 18, 46), # the ways up
	Rect2(24, -72, 62, 24), Rect2(24, 166, 62, 28), # the ways out of the river
	Rect2(70, -103, 34, 19), # the gangway's end
]

const PATHS := { # as RCRiver.PATHS
	"base": [Vector2(-212, 0), ["yard_n", "yard_s", "climb"]],
	"yard_n": [Vector2(-168, -30), ["base", "pass_n", "steep"]],
	"yard_s": [Vector2(-168, 31), ["base", "pass_s", "bank"]],
	"pass_n": [Vector2(-139, -36), ["yard_n", "mouth", "steep"]],
	"pass_s": [Vector2(-139, 35), ["yard_s", "mouth"]],
	"mouth": [Vector2(-125, 0), ["pass_n", "pass_s", "hold_door"]],
	"hold_door": [Vector2(-100, 13), ["mouth", "hold"]],
	"hold": [Vector2(-68, 4), ["hold_door", "hold_gap"]],
	"hold_gap": [Vector2(-49, -10), ["hold", "deck_end"]],
	"deck_end": [Vector2(-25, 0), ["hold_gap", "deck"]],
	"deck": [Vector2(0, -3), ["deck_end", "+deck_end"]],
	"climb": [Vector2(-212, -40), ["base", "ledge_out"]],
	"ledge_out": [Vector2(-211, -103), ["climb", "ledge"]],
	"ledge": [Vector2(-151, -98), ["ledge_out", "ledge_in", "top"]],
	"steep": [Vector2(-110, -50), ["yard_n", "pass_n", "ledge_in"]],
	"ledge_in": [Vector2(-109, -97), ["steep", "ledge", "steep_too"]],
	"steep_too": [Vector2(-95, -99), ["ledge_in", "steep_top"]],
	"steep_top": [Vector2(-95, -138), ["steep_too", "north_end"]],
	"top": [Vector2(-150, -160), ["ledge", "north_end"]],
	"north_end": [Vector2(-92, -146), ["top", "steep_top", "north_bridge"]],
	"north_bridge": [Vector2(0, -158), ["north_end", "+north_end"]],
	"bank": [Vector2(-146, 104), ["yard_s", "south_end"]],
	"south_end": [Vector2(-92, 125), ["bank", "south_bridge"]],
	"south_bridge": [Vector2(0, 141), ["south_end", "+south_end"]],
}
const LANES := { "pass_n": "middle", "pass_s": "middle", "mouth": "middle", "hold_door": "middle", "hold": "middle", "hold_gap": "middle", "deck_end": "middle", "deck": "middle",
	"climb": "top", "ledge_out": "top", "ledge": "top", "steep": "top", "ledge_in": "top", "steep_too": "top", "steep_top": "top", "top": "top", "north_end": "top", "north_bridge": "top",
	"bank": "bottom", "south_end": "bottom", "south_bridge": "bottom" }
## How high the places that aren't on the ground are.
const STANDS := { "hold_door": FLOOR, "hold": FLOOR, "hold_gap": FLOOR, "deck_end": FLOOR, "deck": FLOOR, "north_bridge": 58.2, "south_bridge": 28.0 }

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
	var inside := RCModels.lit(Color(0.27, 0.25, 0.22), 0.1, 0.85)
	var plate := RCModels.lit(Color(0.36, 0.22, 0.14), 0.2, 0.75) # what can be driven up
	var crane := RCModels.lit(Color(0.24, 0.20, 0.17), 0.3, 0.7)
	var scrap := RCModels.lit(Color(0.33, 0.31, 0.29), 0.1, 0.85)
	for side: float in [-1, 1]:
		_wreck(arena, side, hull, inside, plate)
		_cover(arena, side, hull, scrap)
		for i in EDGE.size() - 1:
			var from := Vector3(EDGE[i].x * side, 0, EDGE[i].y)
			var to := Vector3(EDGE[i + 1].x * side, 0, EDGE[i + 1].y)
			var wall := BoxShape3D.new()
			wall.size = Vector3(from.distance_to(to) + 1.0, RCArena.WALL_HEIGHT, 1.0)
			RCRobot.add_shape(arena._solid, wall, Transform3D(Basis(Vector3.UP, atan2(from.z - to.z, to.x - from.x)), (from + to) / 2.0))

	# The gap between the halves: open to both bridges, with a little cover.
	_box(arena, 1, Vector3(-CUT, FLOOR - 1.5, -HALF), Vector3(CUT, FLOOR, HALF), inside)
	_box(arena, 1, Vector3(-4.5, FLOOR, 8), Vector3(4.5, FLOOR + 3.4, 12), scrap)
	for side: float in [-1, 1]:
		_box(arena, side, Vector3(8, FLOOR, -17), Vector3(12, FLOOR + 2.8, -9), scrap)

	# The crane, standing in the river, with a plate of the roof hanging from it.
	for side: float in [-1, 1]:
		for z: float in [-58, 58]:
			_box(arena, side, Vector3(8, 6, z - 2.5), Vector3(13, 98, z + 2.5), crane)
			_box(arena, side, Vector3(6, 6, z - 4.5), Vector3(15, 19.5, z + 4.5), scrap)
		_box(arena, side, Vector3(8.5, 98, -72), Vector3(12.5, 104, 72), crane)
	for z: float in [-58, 0, 58]:
		_box(arena, 1, Vector3(-8.5, 99, z - 2), Vector3(8.5, 103, z + 2), crane)
	for z: float in [-58, 58]:
		for y: float in [38, 68]:
			_box(arena, 1, Vector3(-8, y, z - 1), Vector3(8, y + 2.5, z + 1), crane)
	arena.block(Vector3(0, 72, 0), Vector3(26, 1.2, 17), hull, true, 0.35, 0.12)
	for x: float in [-8, 8]:
		_box(arena, 1, Vector3(x - 0.25, 72, -0.25), Vector3(x + 0.25, 99, 0.25), crane)

static func _wreck(arena: RCArena, side: float, hull: Material, inside: Material, plate: Material) -> void:
	var inner := HALF - WALL
	var under := ROOF - 0.8
	_box(arena, side, Vector3(CUT, BELLY, -HALF), Vector3(MOUTH, FLOOR, HALF), inside)
	for z: float in [-17, 17]: # what it's propped up on
		_box(arena, side, Vector3(34, 6, z - 2.5), Vector3(39, BELLY, z + 2.5), inside)
	# The sides, with a door in the south one, and the roof, with a hole for the ramp up through it and one to see down.
	_box(arena, side, Vector3(CUT, FLOOR, -HALF), Vector3(MOUTH, under, -inner), hull)
	_box(arena, side, Vector3(CUT, FLOOR, inner), Vector3(60, under, HALF), hull)
	_box(arena, side, Vector3(74, FLOOR, inner), Vector3(MOUTH, under, HALF), hull)
	_box(arena, side, Vector3(60, FLOOR + 7.0, inner), Vector3(74, under, HALF), hull)
	_box(arena, side, Vector3(CUT, under, -HALF), Vector3(54, ROOF, HALF), hull)
	_box(arena, side, Vector3(88, under, -HALF), Vector3(MOUTH, ROOF, HALF), hull)
	_box(arena, side, Vector3(54, under, -HALF), Vector3(88, ROOF, -9), hull)
	_box(arena, side, Vector3(54, under, 5), Vector3(88, ROOF, 13.5), hull)
	_box(arena, side, Vector3(74, under, -9), Vector3(88, ROOF, 5), hull)
	_box(arena, side, Vector3(54, under, inner), Vector3(88, ROOF, HALF), hull)
	# Two walls across the hold, one from each side, so it can't be seen or shot straight through.
	_box(arena, side, Vector3(99, FLOOR, -inner), Vector3(101, under, 4), inside)
	_box(arena, side, Vector3(48, FLOOR, -4), Vector3(50, DECK - 0.6, inner), inside)
	_box(arena, side, Vector3(48, DECK - 0.6, -4), Vector3(50, under, 13.5), inside)
	# The side decks: up a ramp along the north side, across a gangway, and up another through the roof.
	_box(arena, side, Vector3(CUT, DECK - 0.6, -inner), Vector3(52, DECK, -13.5), inside)
	_box(arena, side, Vector3(CUT, DECK - 0.6, 13.5), Vector3(42, DECK, inner), inside)
	_box(arena, side, Vector3(22, DECK - 0.6, -13.5), Vector3(33, DECK, 13.5), inside)
	_slope(arena, side, Vector2(84, FLOOR), Vector2(52, DECK), -18.2, 9.4, plate)
	_slope(arena, side, Vector2(42, DECK), Vector2(88, ROOF), 18.2, 9.4, plate)
	# In at the end, in at the side, and up the outside to the roof.
	_slope(arena, side, Vector2(121, 27.7), Vector2(MOUTH, FLOOR), 0.0, 40.0, plate)
	_across(arena, side, 67.0, 14.0, Vector2(HALF - 0.2, FLOOR), Vector2(HALF + 12.0, 27.7), plate)
	_slope(arena, side, Vector2(121, 27.7), Vector2(42, ROOF), -30.0, 10.0, plate)
	_box(arena, side, Vector3(CUT, under, -35), Vector3(42, ROOF, -HALF), plate)
	_box(arena, side, Vector3(CUT, ROOF, -35), Vector3(42, ROOF + 1.4, -34.4), hull) # a kerb, where you turn onto the roof
	_box(arena, side, Vector3(CUT, ROOF, -35), Vector3(CUT + 0.6, ROOF + 1.4, -12), hull)
	for x: float in [40, 64, 88]:
		_box(arena, side, Vector3(x - 0.7, 6, -34.5), Vector3(x + 0.7, minf(lerpf(27.7, ROOF, (121.0 - x) / 79.0), ROOF) - 1.6, -33.1), inside)
	# The gangway from the ledge to the roof, high over the yard.
	_across(arena, side, 80.0, 10.0, Vector2(-93, LEDGE + 0.1), Vector2(-HALF + 0.2, ROOF), plate)
	_box(arena, side, Vector3(74, LEDGE - 0.7, -99), Vector3(101, LEDGE + 0.1, -86), plate) # where it lands
	for x: float in [75.2, 84.8]:
		var from := Vector3(x * side, LEDGE + 0.8, -91)
		var to := Vector3(x * side, ROOF + 0.7, -HALF)
		arena.block((from + to) / 2.0, Vector3(from.distance_to(to), 1.0, 0.4), hull, true, -PI / 2.0, atan2(to.y - from.y, to.z - from.z))
		for z: float in [-44, -74]:
			_box(arena, side, Vector3(x - 0.7, 20, z - 0.7), Vector3(x + 0.7, lerpf(ROOF, LEDGE, (-HALF - z) / 68.0) - 0.8, z + 0.7), inside)

# Something as big in each place on both sides: the bow and the engines on one, stacks of scrap and containers on the other.
static func _cover(arena: RCArena, side: float, hull: Material, scrap: Material) -> void:
	var rust := RCModels.lit(Color(0.33, 0.21, 0.14), 0.15, 0.85)
	var green := RCModels.lit(Color(0.25, 0.29, 0.22), 0.1, 0.8)
	var pale := RCModels.lit(Color(0.45, 0.43, 0.38), 0.1, 0.8)
	if side < 0.0:
		_stand(arena, side, Vector2(120, -194), Vector3(34, 18, 24), hull)
		_stand(arena, side, Vector2(100, 78), Vector3(42, 9, 28), scrap)
		_stand(arena, side, Vector2(104, 76), Vector3(22, 17, 17), rust)
	else:
		_stand(arena, side, Vector2(120, -194), Vector3(34, 9, 24), scrap)
		_stand(arena, side, Vector2(118, -192), Vector3(19, 17, 15), rust)
		_stand(arena, side, Vector2(100, 78), Vector3(42, 17, 28), hull)
		for at: Vector2 in [Vector2(89, 33.5), Vector2(100, 30.5), Vector2(111, 33.5)]: # its bells, over the way to the bridge
			_box(arena, side, Vector3(at.x - 4.5, at.y - 4.5, 92), Vector3(at.x + 4.5, at.y + 4.5, 102), rust)
	# In front of the base: tall enough to hide it from the clifftop.
	_stand(arena, side, Vector2(184, 0), Vector3(4, 9.5, 28), pale)
	_stand(arena, side, Vector2(195, -31), Vector3(4, 10.5, 28), pale)
	_stand(arena, side, Vector2(195, 31), Vector3(4, 7, 26), pale)
	_stand(arena, side, Vector2(151, -87), Vector3(26, 2.6, 2.6), pale) # on the ledge's edge, below the way down from the top
	for at: Array in [[Vector2(140, -58), 0.3], [Vector2(124, 46), 1.3], [Vector2(178, 88), -0.5], [Vector2(118, 164), 0.2], [Vector2(111, -171), 0.15]]:
		_containers(arena, side, at[0], at[1], [rust, green, pale])
	for at: Array in [[Vector2(178, -62), 0.4, 1.0], [Vector2(185, 65), 1.1, 0.9], [Vector2(184, -91), 0.3, 0.6], [Vector2(206, 126), 0.0, 1.2], [Vector2(150, 142), 0.8, 1.0], [Vector2(130, -108), 0.2, 0.7], [Vector2(182, -176), 0.9, 1.1], [Vector2(74, -118), 0.5, 0.6], [Vector2(107, 147), 0.7, 0.8]]:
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
