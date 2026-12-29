class_name RCShapes
## The room each part really takes up, for what fits next to what: parts can go anywhere their models don't go through each other.
## A cell is split into small cubes, FINE each way, and two parts clash if they both fill one. What each fills comes from its model
## (part_shapes.gd, made by tools/bake_shapes.gd), except that:
##   blocks are worked out exactly, and the pilot seat and guns fill all of their own cells
##   wheels and legs are as they stand in the bay, not every way they can steer or swing, though a wheel's suspension has room to drop
## F4 shows them (build/shape_view.gd).

const Block = RCGrid.Block
const SLOPES: Array[int] = [RCGrid.Part.WEDGE, RCGrid.Part.CORNER, RCGrid.Part.INNER_CORNER]
const FINE := 8 # small cubes to a cell, each way: 6.25 cm

static var _full := PackedInt64Array([-1, -1, -1, -1, -1, -1, -1, -1])
static var _shapes := {}
static var _whole := {}
static var _swings := {}

## The cells a part is in, from its own -> which small cubes it fills there: a number for each layer up, with bit x + 8y.
## Don't change what this gives you: it's kept.
static func of(block: Block) -> Dictionary:
	var key := RCTiers.shape(block.kind) * 64 + block.rot
	if not _shapes.has(key):
		_shapes[key] = _work_out(Block.new(Vector3i.ZERO, block.kind, 0, block.rot))
	return _shapes[key]

## The same, but right up to a slope's face, for what a gun would hit. In of(), slopes are a little short of that, so they go close beside parts.
static func whole(block: Block) -> Dictionary:
	if not block.type in SLOPES:
		return of(block)
	var key := block.type * 32 + block.rot
	if not _whole.has(key):
		_whole[key] = { Vector3i.ZERO: _finer(block, -1) }
	return _whole[key]

static func clash(one: PackedInt64Array, other: PackedInt64Array) -> bool:
	for z in FINE:
		if one[z] & other[z]:
			return true
	return false

static func has(shape: PackedInt64Array, x: int, y: int, z: int) -> bool:
	return shape[z] >> (x + FINE * y) & 1 == 1

## The middle of a small cube, from the middle of its cell, in cells.
static func middle(x: int, y: int, z: int) -> Vector3:
	return (Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5)) / FINE - Vector3(0.5, 0.5, 0.5)

## All a weapon's gun swings through, as of() gives a part's room: a ball round the middle of its second cell (RCGrid.WEAPON_REACH), but not
## below how far down it tilts. Nothing for tesla blades, which never move.
static func swing_of(weapon: Block) -> Dictionary:
	if not RCGrid.WEAPON_REACH.has(weapon.type):
		return {}
	var up := RCGrid.rotation_up(weapon.rot)
	var key := [RCTiers.shape(weapon.kind), up]
	if not _swings.has(key):
		_swings[key] = _work_out_swing(Vector3(up), RCTiers.reach(weapon.kind))
	return _swings[key]

static func _work_out_swing(up: Vector3, reach: float) -> Dictionary:
	var slope := tan(deg_to_rad(RCGrid.WEAPON_MIN_PITCH))
	var far := ceili(reach)
	var cells := {}
	for x in range(-far, far + 1):
		for y in range(-far, far + 1):
			for z in range(-far, far + 1):
				var c := Vector3(x, y, z)
				if c.length() > reach + 0.87: # not even its nearest corner's in
					continue
				var shape := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
				var any := false
				for k in FINE:
					for j in FINE:
						for i in FINE:
							if RCGrid.in_sweep(c + middle(i, j, k), up, slope, reach):
								shape[k] |= 1 << (i + FINE * j)
								any = true
				if any:
					cells[Vector3i(c + up)] = shape
	return cells

## Whether a weapon's gun would swing through a part.
static func swings_through(weapon: Block, part: Block) -> bool:
	var swing := swing_of(weapon)
	var shape := whole(part)
	for at: Vector3i in shape:
		var there: Variant = swing.get(part.cell + at - weapon.cell)
		if there != null and clash(there, shape[at]):
			return true
	return false

static func _work_out(block: Block) -> Dictionary:
	if block.type == RCGrid.Part.PLATE:
		return RCElectroplate.room(block.tier, block.rot)
	var cells := {}
	var baked: Array = RCPartShapes.SHAPES.get(RCTiers.shape(block.kind), [])
	if baked:
		_unpack(block, baked, cells)
		return cells
	for c in RCGrid.footprint(block):
		var coarse := RCGrid.build_mask(block, c)
		if coarse == -1:
			cells[c] = _full
		elif coarse != 0:
			var shape := _finer(block, coarse)
			if shape != PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0]):
				cells[c] = shape
	return cells

# Turned the way the block is, and only what it filled when shapes were rougher, so no robot saved before loses anything.
static func _unpack(block: Block, baked: Array, cells: Dictionary) -> void:
	var low: Vector3i = baked[0]
	var size: Vector3i = baked[1]
	var bits := Marshalls.base64_to_raw(baked[2])
	var turn := RCGrid.part_basis(block)
	var rough := {}
	for c in RCGrid.footprint(block):
		rough[c] = RCGrid.build_mask(block, c)
	for i in size.x * size.y * size.z:
		if not bits[i >> 3] >> (i & 7) & 1:
			continue
		@warning_ignore("integer_division")
		var local := Vector3(low + Vector3i(i % size.x, i / size.x % size.y, i / size.x / size.y))
		var p := turn * ((local + Vector3(0.5, 0.5, 0.5)) / FINE - Vector3(0.5, 0.5, 0.5))
		var c := Vector3i(p.round())
		var at := Vector3i(((p - Vector3(c) + Vector3(0.5, 0.5, 0.5)) * FINE).floor())
		if not rough.get(c, 0) >> (at.x / 2 + 4 * (at.y / 2) + 16 * (at.z / 2)) & 1:
			continue
		if not cells.has(c):
			cells[c] = PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
		cells[c][at.z] |= 1 << (at.x + FINE * at.y)

static func _finer(block: Block, coarse: int) -> PackedInt64Array:
	var shape := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
	var inverse := RCGrid.rotation_basis(block.rot).transposed()
	for z in FINE:
		for y in FINE:
			for x in FINE:
				@warning_ignore("integer_division")
				var inside := coarse >> (x / 2 + 4 * (y / 2) + 16 * (z / 2)) & 1 == 1
				var l := inverse * middle(x, y, z)
				match block.type:
					RCGrid.Part.WEDGE: inside = inside and l.x + l.z < -0.001
					RCGrid.Part.CORNER: inside = inside and l.x + l.y + l.z < -0.501
					RCGrid.Part.INNER_CORNER: inside = inside and l.x + l.y + l.z < 0.499
				if inside:
					shape[z] |= 1 << (x + FINE * y)
	return shape
