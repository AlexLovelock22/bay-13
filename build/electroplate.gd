class_name RCElectroplate
## An electroplate's shape: a flat top held up over the block it's fixed to, with a side folded down beside it. Blocks fit under the top, and
## wedges under the slope. Each is drawn laid flat, in cells, and folded at its creases, as in tools/make_plates.py: the two have to agree.
## It comes left and right, which no amount of turning makes the same. A block's rot says which: LEFT more than the right one's.

const LEFT := 24
## Tier -> how many shots of an SMG of its own tier, up close, its shield takes. The one after that breaks the plate. The small ones take fewer,
## but lower tiers' SMGs fire faster too (RCTiers.LASER_PACE): one gun takes 3 seconds over a tier 1 plate, then 3.2, 4.1, 4.3 and 4.6. Guns of other tiers take GAIN times as many for each tier
## they're below it, and as many fewer above (toughness).
const HITS := { 1: 4.0, 2: 4.0, 3: 5.0, 4: 5.0, 5: 5.0 }
const GAIN := 1.3 # less than the 1.69 everything else goes by, so plates are fair in matches of other tiers. SMGs fire 1.125 times as slowly each tier, so any less and better ones would hardly be better
const BARE := 0.95 # and the plate itself, once that's down: a bit under one, so that one's always enough
const SHOT := 62.42 # what a tier 1 SMG does (RCTuning.laser_damage)
const CHARGE := 20.0 # seconds a shield takes to charge from nothing
const PAUSE := 3.0 # and it only starts this long after it was last hit
const THICK := 0.25 # cells
const UNDER := 0.5 # how high the top's underneath is, from the middle of the cell its mount is in
const MOUNT := Vector2(1.5, 0.5) # where that is on the flat plate
const POST := Vector3(0.24, 0.24, 0.5) # half the mount's post, for being hit. Nothing else can be built in its cell
const R2 := sqrt(2.0) # how long a side is that goes one cell out and one down
const LIFTED := sqrt(4.25) # and two out and half a one up
const ROUND := 0.6 # how round its corners are in its model, and how far along an edge that can start
const MOST := 0.5
## Tier -> its outline, along it and up it from the main crease, and its creases: how far up the flat plate each is, how far across that
## really is, and how far down. The tier 5 one's top leans up from the crease, and the
## tier 1 one goes half a block past its mount, so that a left and a right one either side of a row of blocks meet over the middle of it, and the
## tier 2 one goes on down past its slope, flat against the robot's side.
const SHAPES := {
	1: { rim = [Vector2(0, -R2), Vector2(2.5, -R2), Vector2(2.5, 1.5), Vector2(1.5, 1.5), Vector2(0, 0)], folds = [Vector3(-R2, -1, 1), Vector3(0, 0, 0), Vector3(1.5, 1.5, 0)] },
	2: { rim = [Vector2(0, -R2 - 2), Vector2(1, -R2 - 2), Vector2(3, -R2), Vector2(3, 0.4), Vector2(2.4, 1), Vector2(0, 1)], folds = [Vector3(-R2 - 2, -1, 3), Vector3(-R2, -1, 1), Vector3(0, 0, 0), Vector3(1, 1, 0)] },
	3: { rim = [Vector2(0, 0.5 - R2), Vector2(0.5, -R2), Vector2(5.4, -R2), Vector2(6, 0.6 - R2), Vector2(6, 0), Vector2(5, 1), Vector2(3, 1), Vector2(2, 2), Vector2(0, 2)], folds = [Vector3(-R2, -1, 1), Vector3(0, 0, 0), Vector3(2, 2, 0)] },
	4: { rim = [Vector2(-1, 0.4 - R2), Vector2(-0.6, -R2), Vector2(4.4, -R2), Vector2(5, 0.6 - R2), Vector2(5, 1), Vector2(1, 2), Vector2(-1, 2)], folds = [Vector3(-R2, -1, 1), Vector3(0, 0, 0), Vector3(2, 2, 0)] },
	5: { rim = [Vector2(0, 0.4 - R2), Vector2(0.4, -R2), Vector2(9, -R2), Vector2(4, 0), Vector2(2, LIFTED), Vector2(0, LIFTED)], folds = [Vector3(-R2, -1, 1), Vector3(0, 0, 0), Vector3(LIFTED, 2, -0.5)] },
}

const PANE := 0.222 # how far in from the outline the pane starts, under the frame

static var _solids := {}
static var _cubes := {}
static var _points := {}

## Where the pane's edge is, for its shader: its straight sides and its rounded corners, worked out as rounded() in tools/make_plates.py does.
static func pane_edge(tier: int) -> Dictionary:
	var outline: Array = SHAPES[tier].rim
	var many := outline.size()
	var sharp: Array[Vector2] = [] # the outline drawn in, before it's rounded
	for i in many:
		var before: Vector2 = (outline[i] - outline[i - 1]).normalized()
		var after: Vector2 = (outline[(i + 1) % many] - outline[i]).normalized()
		sharp.append(Geometry2D.line_intersects_line(outline[i] + Vector2(-before.y, before.x) * PANE, before, outline[i] + Vector2(-after.y, after.x) * PANE, after))
	var turns := PackedVector4Array()
	var ways := PackedVector2Array()
	var starts: Array[Vector2] = []
	var ends: Array[Vector2] = []
	for i in many:
		var on: int = (i + 1) % many
		var before := sharp[i] - sharp[i - 1]
		var after := sharp[on] - sharp[i]
		var turn := before.angle_to(after)
		var side := signf(turn)
		var half := tan(absf(turn) / 2.0)
		var most := minf(MOST, 0.42 * minf(outline[i].distance_to(outline[i - 1]), outline[i].distance_to(outline[on])))
		var round_ := minf(maxf(minf(ROUND, most / half) - PANE * side, 0.03), 0.48 * minf(before.length(), after.length()) / half)
		var way := before.normalized()
		starts.append(sharp[i] - way * round_ * half)
		ends.append(sharp[i] + after.normalized() * round_ * half)
		var middle := starts[i] + Vector2(-way.y, way.x) * round_ * side
		turns.append(Vector4(middle.x, middle.y, round_, cos(turn / 2.0)))
		ways.append((sharp[i] - middle).normalized())
	var sides := PackedVector4Array()
	for i in many:
		var to := starts[(i + 1) % many]
		sides.append(Vector4(ends[i].x, ends[i].y, to.x, to.y))
	return { sides = sides, turns = turns, ways = ways, corners = many }

## Its health at tier 1's strength (RCTiers.health), shield and all.
static func health(tier: int) -> float:
	return SHOT * (HITS[tier] + BARE)

## How much of that is its shield.
static func shield_share(tier: int) -> float:
	return HITS[tier] / (HITS[tier] + BARE)

## How many times as much of a gun's damage it takes to do the same to an electroplate, as that gun is of another tier: most of what each tier's
## guns gain on the last is taken off again, leaving GAIN. Gun is its tier, or 0 for damage that isn't to be changed. 1 for every other part.
static func toughness(block: RCGrid.Block, gun: int) -> float:
	return pow(RCTiers.STRONGER * RCTiers.SLOWER / GAIN, gun - block.tier) if gun > 0 and block.type == RCGrid.Part.PLATE else 1.0

static func is_left(rot: int) -> bool:
	return rot >= LEFT

static func other_hand(rot: int) -> int:
	return (rot + LEFT) % (LEFT * 2)

## The right one's convex solids as planes, in cells from its own: each flat stretch of it (in two, if there's an inside corner in it), then its mount.
static func solids(tier: int) -> Array:
	if not _solids.has(tier):
		_solids[tier] = _work_out(_cut_off(SHAPES[tier].rim), SHAPES[tier].folds)
	return _solids[tier]

# Its corners are rounded, which solids can't be: one that's rounded off a good way is cut off flat there, so nothing's hit where there's no plate.
static func _cut_off(outline: Array) -> Array:
	var cut := []
	for k in outline.size():
		var at: Vector2 = outline[k]
		var before: Vector2 = outline[k - 1] - at
		var after: Vector2 = outline[(k + 1) % outline.size()] - at
		var turn := PI - absf(before.angle_to(after))
		var most := minf(MOST, 0.42 * minf(before.length(), after.length()))
		var gone := minf(ROUND, most / tan(turn / 2.0)) * (1.0 / cos(turn / 2.0) - 1.0) # from the corner to the middle of its curve
		if gone < 0.08 or before.cross(after) * (outline[1] - outline[0]).cross(outline[2] - outline[1]) > 0.0:
			cut.append(at)
			continue
		var along := gone / sin(turn / 2.0)
		cut.append_array([at + before.normalized() * along, at + after.normalized() * along])
	return cut

static func _work_out(outline: Array, folds: Array) -> Array:
	var list := []
	var ways: Array[Vector3] = [] # up each stretch of it, once it's folded
	for i in folds.size() - 1:
		ways.append(Vector3(0, folds[i + 1].y - folds[i].y, folds[i].z - folds[i + 1].z).normalized())
	for i in ways.size():
		var way := ways[i]
		var out := Vector3(0, -way.z, way.y)
		var base := Vector3(-MOUNT.x, folds[i].y - MOUNT.y, UNDER - folds[i].z)
		var cuts := _inside_corners(outline, folds[i].x, folds[i + 1].x)
		for n in cuts.size() - 1:
			var strip := PackedVector2Array([Vector2(cuts[n], folds[i].x), Vector2(cuts[n + 1], folds[i].x), Vector2(cuts[n + 1], folds[i + 1].x), Vector2(cuts[n], folds[i + 1].x)])
			for flat: PackedVector2Array in Geometry2D.intersect_polygons(PackedVector2Array(outline), strip):
				var planes: Array[Plane] = [Plane(out, out.dot(base) + THICK), Plane(-out, -out.dot(base))]
				if Geometry2D.is_polygon_clockwise(flat):
					flat.reverse()
				for k in flat.size():
					var a := flat[k]
					var b := flat[(k + 1) % flat.size()]
					if a.distance_to(b) < 0.001:
						continue
					var side := Vector2(b.y - a.y, a.x - b.x).normalized()
					var normal := Vector3(side.x, 0, 0) + way * side.y
					for j: int in [i, i + 1]: # at a crease both stretches end halfway between them, so there's no gap
						if j > 0 and j < ways.size() and absf(a.y - folds[j].x) < 0.001 and absf(b.y - folds[j].x) < 0.001:
							normal = (ways[j - 1] + ways[j]).normalized() * signf(side.y)
					planes.append(Plane(normal, normal.dot(base + Vector3(a.x, 0, 0) + way * (a.y - folds[i].x))))
				var ends := Array(flat).map(func(p: Vector2) -> float: return p.x)
				for way_out: float in [-1.0, 1.0]: # a point that ends on a crease would go on past its end there, as the crease's side leans
					var end: float = ends.max() if way_out > 0.0 else ends.min()
					if ends.filter(func(x: float) -> bool: return absf(x - end) < 0.001).size() == 1:
						planes.append(Plane(Vector3(way_out, 0, 0), way_out * (end - MOUNT.x)))
				list.append(planes)
	list.append(RCGrid._box(Vector3.ZERO, POST))
	return list

# Where along a stretch to cut it, so each piece bulges outwards everywhere, as solids have to: at any corner of the outline that goes in.
static func _inside_corners(outline: Array, low: float, high: float) -> Array[float]:
	var cuts: Array[float] = [-20.0, 20.0] # past both ends of any plate
	var way := -1.0 if Geometry2D.is_polygon_clockwise(PackedVector2Array(outline)) else 1.0
	for k in outline.size():
		var at: Vector2 = outline[k]
		var before: Vector2 = outline[k - 1]
		var after: Vector2 = outline[(k + 1) % outline.size()]
		var turn := (at - before).cross(after - at)
		if turn * way < -0.001 and at.y > low + 0.001 and at.y < high - 0.001:
			cuts.append(at.x)
	cuts.sort()
	return cuts

## How it's turned, in cells, from the right one lying flat. A left one's is a mirror image, so this isn't for its model: that has one of its own.
static func turned(rot: int) -> Basis:
	var basis := RCGrid.rotation_basis(rot)
	return basis * Basis.from_scale(Vector3(1, -1, 1)) if is_left(rot) else basis

static func hulls(tier: int, rot: int) -> Array:
	var turn := turned(rot)
	return solids(tier).map(func(planes: Array) -> Array: return planes.map(func(plane: Plane) -> Plane: return Plane(turn * plane.normal, plane.d)))

## The cells it's in, and which small cubes it fills there, as RCShapes.of() gives them.
static func room(tier: int, rot: int) -> Dictionary:
	const FINE := RCShapes.FINE
	if not _cubes.has(tier):
		_cubes[tier] = _fill(tier)
	var turn := turned(rot)
	var cells := {}
	for spot: Vector3 in _cubes[tier]:
		var p := turn * spot
		var c := Vector3i(p.round())
		var at := Vector3i(((p - Vector3(c) + Vector3(0.5, 0.5, 0.5)) * FINE).floor())
		if not cells.has(c):
			cells[c] = PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
		cells[c][at.z] |= 1 << (at.x + FINE * at.y)
	return cells

# The middles of the small cubes the right one fills. One that's half in doesn't count, so two plates or a wedge fit right up to a slanting edge.
static func _fill(tier: int) -> PackedVector3Array:
	const FINE := RCShapes.FINE
	var found := {}
	var parts := solids(tier)
	for i in parts.size():
		var planes: Array = parts[i]
		var box := _box_round(planes)
		if i == parts.size() - 1: # nothing else goes in the mount's cell
			box = AABB(Vector3.ONE * -0.5, Vector3.ONE)
			planes = RCGrid._box(Vector3.ZERO, Vector3.ONE * 0.5)
		var low := Vector3i(((box.position + Vector3.ONE * 0.5) * FINE).floor())
		var high := Vector3i(((box.end + Vector3.ONE * 0.5) * FINE).floor())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var p := (Vector3(x, y, z) + Vector3.ONE * 0.5) / FINE - Vector3.ONE * 0.5
					var inside := true
					for plane: Plane in planes:
						if plane.distance_to(p) > -0.01:
							inside = false
							break
					if inside:
						found[p] = true
	return PackedVector3Array(found.keys())

static func _box_round(planes: Array) -> AABB:
	var typed: Array[Plane] = []
	typed.assign(planes)
	var corners := Geometry3D.compute_convex_mesh_points(typed)
	var box := AABB(corners[0], Vector3.ZERO)
	for corner in corners:
		box = box.expand(corner)
	return box

## The box round the whole of it, in cells from its own.
static func box(tier: int, rot: int) -> AABB:
	var all := AABB(Vector3.ONE * -0.5, Vector3.ONE)
	for planes: Array in hulls(tier, rot):
		all = all.merge(_box_round(planes))
	return all

## Each solid's corners in metres, from the middle of its own cell: what it bumps into things with.
static func corners(tier: int, rot: int) -> Array[PackedVector3Array]:
	var key := tier * 64 + rot
	if not _points.has(key):
		var list: Array[PackedVector3Array] = []
		for planes: Array in hulls(tier, rot):
			var typed: Array[Plane] = []
			typed.assign(planes)
			var points := PackedVector3Array()
			for corner in Geometry3D.compute_convex_mesh_points(typed):
				points.append(RCGrid.TO_GODOT * (corner * RCGrid.CELL))
			list.append(points)
		_points[key] = list
	return _points[key]

## Where it balances, in metres from the middle of its own cell.
static func middle(tier: int, rot: int) -> Vector3:
	var sum := Vector3.ZERO
	var many := 0
	for spot: Vector3 in room(tier, rot):
		sum += spot
		many += 1
	return RCGrid.TO_GODOT * (sum / many * RCGrid.CELL)
