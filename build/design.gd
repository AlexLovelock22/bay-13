class_name RCDesign
## A robot as grid data, with RC26's rules for what can go where (FRCRobotDesign in RCTypes.cpp).

const Block = RCGrid.Block
const Part = RCGrid.Part

var blocks := {}  # own cell -> Block, in the order they were placed
var covered := {} # cell -> Array of the Blocks touching it
var weapons := {}  # own cell -> Block, just the weapons
var most := RCGrid.MAX_CPU # how much CPU it can have. The builder makes that its player's (RCLevels)
var blocked_by: Array[Block] = [] # the parts in the way, if that was why_not's last reason
var worth_saying := false # whether that reason isn't plain to see, so they should be told it
var seat: Block # the pilot seat, or null while it's off
var accent := 0 # what colour its guns, seat and whatever moves it are, in RCGrid.PALETTE. There's one for the whole robot
var cpu := 0
var rank := 0 # its robo ranking, in tenths, which says what tier it is: see RCTiers.RANKS
var lift := 0 # cells it's raised in the build area. Cells are counted from where the pilot seat starts, so those below go negative.
var slide := Vector2i.ZERO # and how many it's been moved forward and across, from the middle of the bay

func _init() -> void:
	reset()

func reset() -> void:
	blocks.clear()
	covered.clear()
	weapons.clear()
	seat = null
	cpu = 0
	rank = 0
	lift = 0
	slide = Vector2i.ZERO
	add(Block.new(RCGrid.PILOT_CELL, Part.PILOT, accent))

## Which tier of robot it is, and so which tech points it earns.
func tier() -> int:
	return RCTiers.of_rank(rank)

## Nothing on it but the pilot seat.
func is_bare() -> bool:
	return blocks.size() == 1 and seat != null

## Gives the whole robot that accent colour.
func paint(to: int) -> void:
	accent = to
	for block: Block in blocks.values():
		if RCGrid.takes_accent(block.type):
			block.color = to

func add(block: Block) -> void:
	blocks[block.cell] = block
	if block.type == Part.PILOT:
		seat = block
	if RCGrid.is_weapon(block.type):
		weapons[block.cell] = block
	cpu += block.cpu
	rank += block.rank
	for at: Vector3i in RCShapes.of(block):
		covered.get_or_add(block.cell + at, []).append(block)

func remove(cell: Vector3i) -> void:
	var block: Block = blocks.get(cell)
	if not block:
		return
	blocks.erase(cell)
	weapons.erase(cell)
	if block == seat:
		seat = null
	cpu -= block.cpu
	rank -= block.rank
	for at: Vector3i in RCShapes.of(block):
		var c := block.cell + at
		if covered.has(c):
			covered[c].erase(block)
			if covered[c].is_empty():
				covered.erase(c)

func in_bounds(c: Vector3i) -> bool:
	return c.clamp(_low(), _high()) == c

func _low() -> Vector3i:
	return RCGrid.MIN_CELL - moved()

func _high() -> Vector3i:
	return RCGrid.MAX_CELL - moved()

## How far the whole robot has been moved from where it starts, in cells.
func moved() -> Vector3i:
	return Vector3i(slide.x, slide.y, lift)

## Moves the whole robot in the build area. False, and it stays put, if that would take it out of it.
func move(by: Vector3i) -> bool:
	var low := _low() - by
	var high := _high() - by
	for c: Vector3i in covered:
		for axis in 3: # only the side it's going towards matters
			if by[axis] > 0 and c[axis] > high[axis] or by[axis] < 0 and c[axis] < low[axis]:
				# A leg's foot may stand outside, but not under the floor.
				if axis == 2 or covered[c].any(func(b: Block) -> bool: return b.type != Part.LEG or b.cell == c):
					return false
	slide += Vector2i(by.x, by.y)
	lift += by.z
	return true

## How many cells the robot has to go up for a part to clear the floor. Placing it does that (RCBuilder).
func rise_for(block: Block) -> int:
	var lowest := block.cell.z
	for at: Vector3i in RCShapes.of(block):
		lowest = mini(lowest, block.cell.z + at.z)
	return maxi(_low().z - lowest, 0)

## How far to move it for its middle to be in the middle of the bay, at the same height.
func to_middle() -> Vector3i:
	var low := RCGrid.MAX_CELL * 9
	var high := -low
	for c: Vector3i in covered:
		if covered[c].any(func(b: Block) -> bool: return b.type != Part.LEG or b.cell == c): # legs' feet may stand outside
			low = low.min(c)
			high = high.max(c)
	if low > high:
		return Vector3i(-slide.x, -slide.y, 0)
	return Vector3i(-floori((low.x + high.x) / 2.0) - slide.x, -floori((low.y + high.y) / 2.0) - slide.y, 0)

## Whether whatever's in a cell can have a part fixed to its face on that side.
func takes(cell: Vector3i, dir: Vector3i) -> bool:
	return covered.get(cell, []).any(func(o: Block) -> bool: return RCGrid.takes(o, cell, dir))

func _is_seat(cell: Vector3i) -> bool:
	return seat != null and seat in covered.get(cell, [])

## Where the pilot seat goes when it's put on a block's top (standing on it) or front (hanging by its back).
static func seat_cell(attach_to: Vector3i, dir: Vector3i) -> Vector3i:
	return attach_to + dir - (RCGrid.SEAT_BACK if dir == Vector3i(1, 0, 0) else Vector3i.ZERO)

## Why the pilot seat can't be fixed to that block, or "".
func _seat_why_not(block: Block, attach_to: Vector3i) -> String:
	if seat:
		blocked_by = [seat]
		return "This robot already has a pilot seat"
	if blocks.is_empty():
		return ""
	for dir: Vector3i in [Vector3i(0, 0, 1), Vector3i(1, 0, 0)]:
		if block.cell == seat_cell(attach_to, dir):
			return "" if takes(attach_to, dir) else "Parts only attach to flat faces, not slopes"
	return "The pilot seat goes on top of a block, or on the front of one"

## For comparing models: true lets a robot carry every kind of gun at once. They all fire as whichever was placed
## first. Normally false: one kind only.
const MIX_WEAPONS := false

## The kind of gun this robot uses, or -1: it can only have one kind. Tesla blades are secondary weapons, so they don't count.
func gun_type() -> int:
	for weapon: Block in weapons.values():
		if not RCGrid.is_blade(weapon.type):
			return weapon.type
	return -1

## What it mostly fights with, or -1: its guns, or its tesla blades if it has none.
func weapon_type() -> int:
	var armed := gun_type()
	return armed if armed >= 0 or not weapons else weapons.values()[0].type

# Whether it's a gun of another kind than those already on.
func _mixes(type: int) -> bool:
	return not MIX_WEAPONS and RCGrid.is_weapon(type) and not RCGrid.is_blade(type) and gun_type() >= 0 and gun_type() != type

## Why a part can't go there, or "" if it can. Leaves what's in its way in blocked_by.
func why_not(block: Block, attach_to: Vector3i) -> String:
	blocked_by = []
	worth_saying = false
	var rise := rise_for(block)
	lift += rise # as it'll be once it's there
	var why := _why_not_here(block, attach_to)
	var top := _high().z
	lift -= rise
	if not why and rise > 0 and covered.keys().any(func(c: Vector3i) -> bool: return c.z > top):
		worth_saying = true
		return "Not enough height: the robot would have to go up %d, and there's no room above it" % rise
	return why

func _why_not_here(block: Block, attach_to: Vector3i) -> String:
	var dir := block.cell - attach_to
	if block.type == Part.PILOT:
		var why := _seat_why_not(block, attach_to)
		if why:
			return why
	elif blocks.is_empty():
		return "Put the pilot seat down first ({inventory})"
	elif _is_seat(attach_to):
		if not RCGrid.seat_takes(seat.cell, attach_to, dir):
			return "The pilot seat only takes parts underneath, or at the middle of its back"
	elif not takes(attach_to, dir):
		if covered.get(attach_to, []).any(func(o: Block) -> bool: return RCGrid.is_rod(o.type)):
			return "Aerorods only take parts at their two ends"
		return "Parts only attach to flat faces, not slopes"
	if block.type == Part.WHEEL and dir.y == 0:
		return "Wheels only fit on the left or right side of a block"
	if block.type == Part.HOVER and dir.z != 0:
		return "Hoverblades only fit on the sides of a block, not the top or bottom"
	if block.type == Part.LEG and dir.z != 0:
		return "Legs only fit on the sides of a block, not the top or bottom"
	if _mixes(block.type):
		worth_saying = true
		return "Robots can only use one kind of gun (this one has %ss)" % RCGrid.NAMES[gun_type()]
	var total: int = cpu + block.cpu
	if total > most:
		worth_saying = true
		return "Not enough CPU (%d / %d)%s" % [total, most, ". Higher levels have more" if most < RCGrid.MAX_CPU else ""]
	if blocks.has(block.cell): # two wedges could share a cell by shape, but parts are told apart by their cell
		blocked_by = _in_the_way(block)
		return "That cell is occupied"
	var no_room := ""
	if RCGrid.is_side_mounted(block.type):
		no_room = "Not enough room for a %s there" % RCGrid.NAMES[block.type].to_lower()
	elif block.type == Part.PILOT:
		no_room = "Not enough room for the pilot seat there (it's two cells long and three tall)"
	elif RCGrid.is_thruster(block.type):
		no_room = "Not enough room for a thruster there (turn it: {turn})"
	elif block.type == Part.ROD_ELBOW:
		no_room = "Not enough room for the elbow there: it curves round to the side (turn it: {turn})"
	elif RCGrid.is_rod(block.type):
		no_room = "Not enough room there: that rod is %d cells long" % RCGrid.RODS[block.type]
	elif block.type == Part.PLATE:
		no_room = "Not enough room for an electroplate there (turn it: {turn})"
	elif RCGrid.is_blade(block.type):
		no_room = "Not enough room for a tesla blade there (turn it: {turn})"
	elif RCGrid.is_weapon(block.type):
		no_room = "Not enough room for a weapon there (it stands two cells tall)"
	if _legs_beside(block):
		blocked_by = _in_the_way(block)
		return "Too close to another leg: they need %d blocks between them to step" % RCGrid.LEG_GAP
	var shape := RCShapes.of(block)
	for at: Vector3i in shape:
		var c := block.cell + at
		if block.type == Part.LEG: # its foot may stand outside the build area
			if not in_bounds(block.cell) or c.z > _high().z:
				return "Outside the build area"
		elif not in_bounds(c):
			return no_room if no_room else "Outside the build area"
		for other: Block in covered.get(c, []):
			if RCShapes.clash(RCShapes.of(other)[c - other.cell], shape[at]):
				blocked_by = _in_the_way(block)
				if no_room:
					return no_room
				return "That cell is occupied" if other.cell == c else "That would clip into another part (try turning it: {turn})"
	if block.type in [Part.WEDGE, Part.CORNER, Part.INNER_CORNER] and not would_hold(block):
		return "That way round it only touches by an edge (turn it: {turn})"
	# Weapons need room to swing and shoot.
	for other in _swung_through(block):
		blocked_by = _in_the_way(block)
		return "Too close to %s: a weapon needs room to swing (the ring)" % ("another weapon" if RCGrid.is_weapon(other.type) else "other parts")
	for weapon: Block in weapons.values():
		if RCShapes.swings_through(weapon, block):
			blocked_by = _in_the_way(block)
			return "That's in a weapon's line of fire"
	if blocks.size() >= RCGrid.MAX_BLOCKS:
		return "Block limit reached (%d)" % RCGrid.MAX_BLOCKS
	return ""

## The legs a leg would step into: those facing the same way, too near along the side, and not a whole leg further out, up or down. None if it
## isn't one.
func _legs_beside(leg: Block) -> Array[Block]:
	var list: Array[Block] = []
	if leg.type != Part.LEG:
		return list
	var out := RCGrid.rotation_up(leg.rot)
	var size := RCLegSize.of(leg.kind)
	for other: Block in blocks.values():
		if other.type == Part.LEG and RCGrid.rotation_up(other.rot) == out:
			var apart := (other.cell - leg.cell).abs()
			var ahead := apart.x if out.x == 0 else apart.y
			var outward := apart.y if out.x == 0 else apart.x
			var its := RCLegSize.of(other.kind) # the bigger of the two is what matters
			if ahead <= RCGrid.LEG_GAP and outward < maxi(size.layers, its.layers) and apart.z < maxi(size.high - size.low, its.high - its.low) + 1:
				list.append(other)
	return list

## The parts a weapon's gun would swing through. None if it isn't a weapon.
func _swung_through(weapon: Block) -> Array[Block]:
	var found := {}
	var swing := RCShapes.swing_of(weapon)
	for at: Vector3i in swing:
		var c := weapon.cell + at
		for other: Block in covered.get(c, []):
			if not found.has(other) and RCShapes.clash(RCShapes.whole(other)[c - other.cell], swing[at]):
				found[other] = true
	var list: Array[Block] = []
	list.assign(found.keys())
	return list

## Every part that keeps another from going there: those it would touch, those a weapon would swing into, and weapons
## that would swing into it.
func _in_the_way(block: Block) -> Array[Block]:
	var found := {}
	if blocks.has(block.cell):
		found[blocks[block.cell]] = true
	var shape := RCShapes.of(block)
	for at: Vector3i in shape:
		var c := block.cell + at
		for other: Block in covered.get(c, []):
			if RCShapes.clash(RCShapes.of(other)[c - other.cell], shape[at]):
				found[other] = true
	for weapon: Block in weapons.values():
		if RCShapes.swings_through(weapon, block):
			found[weapon] = true
	for other in _swung_through(block):
		found[other] = true
	for other in _legs_beside(block):
		found[other] = true
	var list: Array[Block] = []
	list.assign(found.keys())
	return list

## Whether flat faces cover a block on all six sides, so it can't be seen.
func is_buried(block: Block) -> bool:
	if not RCGrid.is_structural(block.type):
		return false
	for dir in RCGrid.DIRS:
		var other: Block = blocks.get(block.cell + dir)
		if not other or not RCGrid.hides_behind(other, -dir):
			return false
	return true

## Parts not connected to the pilot seat through flat faces, or along rods. None while there's no seat.
func disconnected() -> Array[Block]:
	var loose: Array[Block] = []
	if not seat:
		return loose
	var reached := { seat: true }
	var todo: Array[Block] = [seat]
	while not todo.is_empty():
		var block: Block = todo.pop_back()
		for joint: Array in _joints(block):
			var dir: Vector3i = joint[1]
			var next: Vector3i = joint[0] + dir
			for other: Block in covered.get(next, []):
				if reached.has(other) or not _joined(block, other, next, dir):
					continue
				reached[other] = true
				if RCGrid.is_structural(other.type) or RCGrid.is_rod(other.type):
					todo.append(other)
	for block: Block in blocks.values():
		if not reached.has(block):
			loose.append(block)
	return loose

## The parts joined to any of these that aren't in seen yet, which they're added to: one step further out through the robot.
func next_to(some: Array, seen: Dictionary) -> Array:
	var found := []
	for block: Block in some:
		for joint: Array in _joints(block):
			var dir: Vector3i = joint[1]
			var next: Vector3i = joint[0] + dir
			for other: Block in covered.get(next, []):
				if not seen.has(other) and _joined(block, other, next, dir):
					seen[other] = true
					found.append(other)
	return found

## Like disconnected(), just after losing some parts, if nothing was loose before: far quicker with a big robot. It looks from what was
## next to each of them back towards the seat, and usually gets to something that's still held within a few steps.
func cut_off(gone: Array[Block]) -> Array[Block]:
	var loose: Array[Block] = []
	if not seat:
		return loose
	var held := {}
	for joint: Array in _joints(seat):
		for other: Block in covered.get(joint[0] + joint[1], []):
			if other != seat and _joined(seat, other, joint[0] + joint[1], joint[1]):
				held[other] = true
	var fallen := {}
	var hanging := {} # parts that hold nothing else, and might have lost what held them
	for lost in gone:
		for joint: Array in _joints(lost):
			for other: Block in covered.get(joint[0] + joint[1], []):
				if other == seat or held.has(other) or fallen.has(other):
					continue
				if not RCGrid.is_structural(other.type) and not RCGrid.is_rod(other.type):
					hanging[other] = true
				else:
					_find_seat(other, held, fallen, hanging)
	for part: Block in hanging:
		if not held.has(part) and not _is_held(part, fallen):
			fallen[part] = true
	if fallen:
		for block: Block in blocks.values():
			if fallen.has(block):
				loose.append(block)
	return loose

# Everything it passes is held if it gets to something that is, and has fallen if it doesn't.
func _find_seat(from: Block, held: Dictionary, fallen: Dictionary, hanging: Dictionary) -> void:
	var seen := { from: true }
	var near: Array[Block] = [from] # got closer to the seat
	var other_ways: Array[Block] = []
	var ends := {}
	while near or other_ways:
		var block: Block = near.pop_back() if near else other_ways.pop_back()
		var far := block.cell.distance_squared_to(seat.cell)
		for joint: Array in _joints(block):
			var dir: Vector3i = joint[1]
			var next: Vector3i = joint[0] + dir
			for other: Block in covered.get(next, []):
				if other == seat or seen.has(other) or not _joined(block, other, next, dir):
					continue
				if not RCGrid.is_structural(other.type) and not RCGrid.is_rod(other.type):
					ends[other] = true
					continue
				seen[other] = true
				if held.has(other):
					held.merge(seen)
					return
				if other.cell.distance_squared_to(seat.cell) < far:
					near.append(other)
				else:
					other_ways.append(other)
		if held.has(block):
			held.merge(seen)
			return
	fallen.merge(seen)
	hanging.merge(ends)

func _is_held(part: Block, fallen: Dictionary) -> bool:
	for joint: Array in _joints(part):
		var there: Vector3i = joint[0] + joint[1]
		for other: Block in covered.get(there, []):
			if other != seat and not fallen.has(other) and (RCGrid.is_structural(other.type) or RCGrid.is_rod(other.type)):
				if (not RCGrid.is_rod(other.type) or RCGrid.takes(other, there, -joint[1])) and _joined(other, part, joint[0], -joint[1]):
					return true
	return false

## Where a part might hold on to others: [cell, which way] each.
static func _joints(block: Block) -> Array:
	if RCGrid.is_rod(block.type):
		return RCGrid.rod_ends(block)
	var list := []
	var cells: Array[Vector3i] = [block.cell]
	if block.type == Part.PILOT:
		cells = RCGrid.footprint(block)
	for c in cells:
		for dir in RCGrid.DIRS:
			if block.type != Part.PILOT or RCGrid.seat_takes(block.cell, c, dir):
				list.append([c, dir])
	return list

## Whether a part that isn't on the robot would hold on to something that is.
func would_hold(block: Block) -> bool:
	for joint: Array in _joints(block):
		var dir: Vector3i = joint[1]
		var there: Vector3i = joint[0] + dir
		for other: Block in covered.get(there, []):
			if other.type == Part.PILOT or RCGrid.is_rod(other.type):
				if not RCGrid.takes(other, there, -dir):
					continue
			elif not RCGrid.is_structural(other.type):
				continue
			if _joined(other, block, joint[0], -dir):
				return true
	return false

## Whether one part holds on to another, in the cell next to one of its joints.
static func _joined(block: Block, other: Block, next: Vector3i, dir: Vector3i) -> bool:
	if RCGrid.is_rod(other.type): # by one of its ends, never by its side
		return RCGrid.takes(other, next, -dir) and (block.type == Part.PILOT or RCGrid.takes(block, next - dir, dir))
	if other.type == Part.PILOT:
		return RCGrid.takes(other, next, -dir) and (not RCGrid.is_structural(block.type) or RCGrid.is_face_full(block, dir))
	if other.cell != next:
		return false
	if block.type == Part.PILOT:
		return not RCGrid.is_structural(other.type) or RCGrid.is_face_full(other, -dir)
	if RCGrid.is_rod(block.type):
		return not RCGrid.is_structural(other.type) or RCGrid.is_face_full(other, -dir)
	if RCGrid.is_structural(block.type) and RCGrid.is_structural(other.type):
		return RCGrid.blocks_touch(block, other, dir)
	return RCGrid.is_face_full(block, dir) or RCGrid.is_face_full(other, -dir)

## The first part along a ray (in cells): { block, normal, distance }, or {}. Solid: only blocks count, not what's fixed to them.
## Shot: as shots see it. Rods are thicker (RCGrid.targets), and guns and legs are left out: they move (RCMovingHits).
func raycast(from: Vector3, dir: Vector3, reach: float, solid := false, shot := false) -> Dictionary:
	# Clip to the build volume, then walk its cells.
	var low := Vector3(_low()) - Vector3(0.5, 0.5, 0.5)
	var high := Vector3(_high()) + Vector3(0.5, 0.5, 0.5)
	var t := 0.0
	for i in 3:
		if absf(dir[i]) < 1e-6:
			if from[i] < low[i] or from[i] > high[i]:
				return {}
			continue
		var a := (low[i] - from[i]) / dir[i]
		var b := (high[i] - from[i]) / dir[i]
		t = maxf(t, minf(a, b))
		reach = minf(reach, maxf(a, b))
	if t >= reach:
		return {}
	var c := Vector3i((from + dir * (t + 1e-4)).round()).clamp(_low(), _high())
	var best := {}
	var tested := {}
	# Where it leaves this cell by each side: only the one it crosses changes from cell to cell.
	var way := Vector3i(dir.sign())
	var out_x := (c.x + 0.5 * way.x - from.x) / dir.x if absf(dir.x) > 1e-6 else INF
	var out_y := (c.y + 0.5 * way.y - from.y) / dir.y if absf(dir.y) > 1e-6 else INF
	var out_z := (c.z + 0.5 * way.z - from.z) / dir.z if absf(dir.z) > 1e-6 else INF
	while t < reach:
		var exit := minf(minf(out_x, out_y), out_z)
		var here: Variant = covered.get(c)
		if here == null:
			t = exit
			if out_x == exit:
				c.x += way.x
				out_x = (c.x + 0.5 * way.x - from.x) / dir.x
			elif out_y == exit:
				c.y += way.y
				out_y = (c.y + 0.5 * way.y - from.y) / dir.y
			else:
				c.z += way.z
				out_z = (c.z + 0.5 * way.z - from.z) / dir.z
			continue
		for block: Block in here:
			if tested.has(block):
				continue
			tested[block] = true
			if shot and RCMovingHits.moves(block.type):
				continue
			if solid and not RCGrid.is_structural(block.type) and not RCGrid.is_rod(block.type):
				continue
			var hit := RCGrid.ray_part(block.kind, block.rot, from - Vector3(block.cell), dir, shot)
			if hit and (best.is_empty() or hit[0] < best.distance):
				best = { block = block, distance = hit[0], normal = hit[1] }
		if best and best.distance <= exit + 1e-4:
			break
		t = exit
		if out_x == exit:
			c.x += way.x
			out_x = (c.x + 0.5 * way.x - from.x) / dir.x
		elif out_y == exit:
			c.y += way.y
			out_y = (c.y + 0.5 * way.y - from.y) / dir.y
		else:
			c.z += way.z
			out_z = (c.z + 0.5 * way.z - from.z) / dir.z
	return best if best and best.distance <= reach else {}

## Whether there's an electroplate across a cell, not just its mount.
func has_plate(cell: Vector3i) -> bool:
	return covered.get(cell, []).any(func(o: Block) -> bool: return o.type == Part.PLATE)

## A copy without the parts that aren't connected, which is what gets driven.
func connected() -> RCDesign:
	var copy := RCDesign.new()
	copy.from_data(to_data())
	for block in copy.disconnected():
		copy.remove(block.cell)
	return copy

## How far it's raised, and moved if it has been, then each part with the cell it's in. Those are counted from the floor, but
## not from where it's been moved to.
func to_data() -> Array:
	return [[lift, slide.x, slide.y] if slide else [lift]] + blocks.values().map(func(b: Block) -> Array: return [b.cell.x, b.cell.y, b.cell.z + lift, b.kind, b.color, b.rot])

## Whether a row of saved data says where the robot is, rather than being a part.
static func is_place(row: Variant) -> bool:
	return row is Array and (row.size() == 1 or row.size() == 3)

# The accent colour of a saved robot. Each part has it, so if they differ it's what most have. The seat only counts if there's nothing else
# to go by, as it was saved in another colour once.
static func _accent_in(data: Array) -> int:
	var many := {}
	var seats := 0
	for d: Variant in data:
		if not (d is Array and d.size() == 6 and RCTiers.is_kind(int(d[3])) and RCGrid.takes_accent(RCTiers.part_of(int(d[3])))):
			continue
		var color := posmod(int(d[4]), RCGrid.PALETTE.size())
		if RCTiers.part_of(int(d[3])) == Part.PILOT:
			seats = color
		else:
			many[color] = many.get(color, 0) + 1
	var most := seats
	for color: int in many:
		if many[color] > many.get(most, 0):
			most = color
	return most

## Loads saved data, dropping anything that overlaps or isn't a part we have.
func from_data(data: Array) -> void:
	accent = _accent_in(data)
	reset()
	var raised: Array = data.filter(func(d: Variant) -> bool: return is_place(d))
	var seats: Array = data.filter(func(d: Variant) -> bool: return d is Array and d.size() == 6 and RCTiers.is_kind(int(d[3])) and RCTiers.part_of(int(d[3])) == Part.PILOT)
	if raised:
		var most := RCGrid.MAX_CELL.z - RCGrid.MIN_CELL.z
		lift = clampi(int(raised[0][0]), -most, most)
		if raised[0].size() == 3:
			var far := RCGrid.MAX_CELL - RCGrid.MIN_CELL
			slide = Vector2i(clampi(int(raised[0][1]), -far.x, far.x), clampi(int(raised[0][2]), -far.y, far.y))
	elif seats: # saved when the seat couldn't be moved, so its height says how far the robot is raised
		lift = clampi(int(seats[0][2]), RCGrid.MIN_CELL.z, RCGrid.MAX_CELL.z) - RCGrid.PILOT_CELL.z
	if seats:
		var placed := Block.new(Vector3i(int(seats[0][0]), int(seats[0][1]), int(seats[0][2]) - lift), RCTiers.settled(int(seats[0][3])), accent)
		if RCGrid.footprint(placed).all(in_bounds):
			remove(RCGrid.PILOT_CELL)
			add(placed)
	elif raised:
		remove(RCGrid.PILOT_CELL)
	for d: Variant in data:
		if not (d is Array and d.size() == 6 and RCTiers.is_kind(int(d[3]))):
			continue
		var block := Block.new(Vector3i(int(d[0]), int(d[1]), int(d[2]) - lift), RCTiers.settled(int(d[3])), accent, posmod(int(d[5]), RCElectroplate.LEFT * 2 if RCTiers.part_of(int(d[3])) == Part.PLATE else 24))
		if not block.type in RCGrid.BUILD_ORDER or cpu + block.cpu > RCGrid.MAX_CPU or blocks.size() >= RCGrid.MAX_BLOCKS:
			continue
		if _mixes(block.type):
			continue
		var shape := RCShapes.of(block)
		var fits := in_bounds(block.cell) and not blocks.has(block.cell) and shape.keys().all(func(at: Vector3i) -> bool:
			var c := block.cell + at
			return covered.get(c, []).all(func(o: Block) -> bool: return not RCShapes.clash(RCShapes.of(o)[c - o.cell], shape[at])))
		if fits:
			add(block)
