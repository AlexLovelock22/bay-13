class_name RCGrid
## RC26's part and build rules, ported from Source/RC26/RCTypes.cpp. Cells use RC26's axes: x forward, y right, z up.

enum Part { PILOT, CUBE, WHEEL, HOVER, LASER, PLASMA, WEDGE, CORNER, INNER_CORNER, RAIL, LEG, THRUSTER, MINI_THRUSTER, ROD_2, ROD_3, ROD_4, ROD_ELBOW, NANO, TESLA, PLATE } # saved robots store these numbers: add new ones at the end

const CELL := 0.5
const MAX_CPU := 1511
const MAX_BLOCKS := 1600
const PILOT_CELL := Vector3i(0, 0, 1) # where the seat starts, and what left and right are mirrored across

## The pilot seat: cells forward, across and up, from its own cell at the bottom of its back. Parts only fix to it
## underneath, and at the middle of its back.
const SEAT := Vector3i(2, 1, 3)
const SEAT_BACK := Vector3i(0, 0, 1)
const MIN_CELL := Vector3i(-12, -12, 0)
const MAX_CELL := Vector3i(12, 12, 24)
const DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const UPS: Array[Vector3i] = [Vector3i(0, 0, 1), Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, -1)]
const NAMES := { Part.PILOT: "Pilot Seat", Part.CUBE: "Cube", Part.WHEEL: "Wheel", Part.HOVER: "Hoverblade", Part.WEDGE: "Wedge", Part.CORNER: "Corner", Part.INNER_CORNER: "Inner Corner", Part.LASER: "SMG", Part.PLASMA: "Plasma Cannon", Part.RAIL: "Rail Gun", Part.LEG: "Walker Leg", Part.THRUSTER: "Thruster", Part.MINI_THRUSTER: "Thruster", Part.ROD_2: "Aerorod 2", Part.ROD_3: "Aerorod 3", Part.ROD_4: "Aerorod 4", Part.ROD_ELBOW: "Aerorod Elbow", Part.NANO: "Nano Healer", Part.TESLA: "Tesla Blade", Part.PLATE: "Electroplate" }
const CPU := { Part.PILOT: 0, Part.CUBE: 1, Part.WHEEL: 15, Part.HOVER: 20, Part.WEDGE: 1, Part.CORNER: 1, Part.INNER_CORNER: 1, Part.LASER: 30, Part.PLASMA: 45, Part.RAIL: 60, Part.LEG: 25, Part.THRUSTER: 40, Part.MINI_THRUSTER: 15, Part.ROD_2: 1, Part.ROD_3: 2, Part.ROD_4: 3, Part.ROD_ELBOW: 3, Part.NANO: 40, Part.TESLA: 50, Part.PLATE: 15 }
const MASS := { Part.PILOT: 40.0, Part.CUBE: 10.0, Part.WHEEL: 20.0, Part.HOVER: 15.0, Part.WEDGE: 6.0, Part.CORNER: 3.0, Part.INNER_CORNER: 9.0, Part.LASER: 15.0, Part.PLASMA: 30.0, Part.RAIL: 35.0, Part.LEG: 40.0, Part.THRUSTER: 60.0, Part.MINI_THRUSTER: 22.0, Part.ROD_2: 5.0, Part.ROD_3: 6.0, Part.ROD_4: 7.0, Part.ROD_ELBOW: 8.0, Part.NANO: 20.0, Part.TESLA: 45.0, Part.PLATE: 30.0 } # kg
const LEG_CARRY := 1500.0 # kg each leg can hold up, so that losing one or two of them leaves enough. A robot too heavy for its legs drags its belly.
## A tier 1 SMG does 104 a second up close, 62 a shot (RCTuning.laser_damage, RCTiers.strength).
const HEALTH := { Part.PILOT: 175.0, Part.CUBE: 112.0, Part.WHEEL: 235.0, Part.HOVER: 175.0, Part.WEDGE: 78.0, Part.CORNER: 45.0, Part.INNER_CORNER: 101.0, Part.LASER: 235.0, Part.PLASMA: 360.0, Part.RAIL: 295.0, Part.LEG: 360.0, Part.THRUSTER: 175.0, Part.MINI_THRUSTER: 175.0, Part.ROD_2: 112.0, Part.ROD_3: 112.0, Part.ROD_4: 112.0, Part.ROD_ELBOW: 112.0, Part.NANO: 295.0, Part.TESLA: 485.0 }
const BUILD_ORDER: Array[int] = [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER, Part.PLATE, Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW, Part.WHEEL, Part.HOVER, Part.LEG, Part.THRUSTER, Part.MINI_THRUSTER, Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA]
## Accent colours, linear. Each robot has one (RCDesign.accent). They're saved by their place here, so add new ones to the end.
const PALETTE: Array[Color] = [Color(0.75, 0.75, 0.78), Color(0.80, 0.08, 0.06), Color(0.95, 0.38, 0.04), Color(0.95, 0.75, 0.05),
	Color(0.15, 0.65, 0.15), Color(0.08, 0.30, 0.85), Color(0.45, 0.15, 0.70), Color(0.04, 0.04, 0.05),
	Color(0.02, 0.36, 0.33), Color(0.90, 0.22, 0.46), Color(0.50, 0.85, 0.06), Color(0.02, 0.05, 0.22), Color(0.36, 0.17, 0.06), Color(0.24, 0.25, 0.27)]
const PALETTE_NAMES: Array[String] = ["White", "Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Black", "Teal", "Pink", "Lime", "Navy", "Bronze", "Grey"]
## A weapon stands two cells tall on whatever face it's on. Its gun turns all the way round, but only tilts this far (degrees
## from the face), and sweeps a ball this big round the middle of its second cell, where nothing else may be built.
const WEAPON_MIN_PITCH := -28.0
const WEAPON_MAX_PITCH := 90.0
## How big that ball is, from its middle, in cells: the one number to change to let parts nearer a gun or keep them further off. Nothing that
## touches it can be placed, and nothing else about the gun matters. A gun with a small one can still clip parts higher than its base, as it only
## lifts over lower ones (RCAimLimits). A tier can have its own (reach in RCTiers.OWN). F4 shows it. Saved robots keep parts that are in the way.
const WEAPON_REACH := { Part.LASER: 2.2, Part.PLASMA: 1.9, Part.RAIL: 4.0, Part.NANO: 2.2 }
## The ring drawn round a gun, where that isn't the same. The nano healer's shows how far it really swings, but parts can go as near as to an SMG.
const WEAPON_RING := { Part.NANO: 2.5 }
## How many blocks have to be left between two legs on the same side, for them to step. Saved robots keep legs that are closer. The arc one steps
## along (RCMotion) goes by this too, so the arcs of two that are as close as can be just meet.
const LEG_GAP := 4
## A thruster's cells: forward, across, and up from the block it's on. Its own cell is the middle of its underside, where its
## foot is, one cell square. Those two cells high are as wide, in the middle of three, so they only half fill the outer ones.
const THRUSTERS := { Part.THRUSTER: Vector3i(5, 3, 3), Part.MINI_THRUSTER: Vector3i(4, 3, 2) }
## Aerorods: how many cells each reaches away from what it's on, counting its own. The elbow curves through as many again,
## towards its forward. Only their two ends take other parts (rod_ends).
const RODS := { Part.ROD_2: 2, Part.ROD_3: 3, Part.ROD_4: 4, Part.ROD_ELBOW: 3 }
const ELBOW_MIDDLE := Vector2(2.5, -0.5) # what its curve goes round: forward and up, in cells
const ELBOW_RADIUS := 2.5
## A tier 5 tesla blade's cells (tier 4's are in RCTiers.OWN), by how far out from the block it's on: how many to each side of its own. Its arcs fill the middle.
const TESLA_ROOM: Array[int] = [1, 3, 4, 5, 5, 3]
const TESLA_SPLAY := deg_to_rad(40.5) # its arms, as in tools/make_tesla.py

## RC26 axes -> Godot axes.
const TO_GODOT := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0))

class Block:
	var cell: Vector3i
	var type: int # which part it is, whatever its tier
	var color: int # in PALETTE: its robot's accent. Blocks and rods don't show it, as they're their tier's colour
	var own_paint := -1 # in PALETTE: for the test area's targets, whose blocks are painted. It isn't saved
	var rot: int
	var kind: int # which part and tier (RCTiers). These come from that:
	var tier: int
	var health: float
	var cpu: int
	var rank: int
	var mass: float
	func _init(c: Vector3i, k: int, col := 0, r := 0) -> void:
		cell = c; kind = k; color = col; rot = r
		type = RCTiers.part_of(k)
		tier = RCTiers.tier_of(k)
		if RCTiers.is_kind(k):
			health = RCTiers.health(k)
			cpu = RCTiers.cpu(k)
			rank = RCTiers.rank(k)
			mass = RCTiers.mass(k)
	## What colour it is, linear.
	func paint() -> Color:
		if own_paint >= 0:
			return RCGrid.PALETTE[own_paint]
		return RCGrid.PALETTE[color] if RCGrid.takes_accent(type) else RCTiers.PAINT[tier - 1]

static var _bases: Array[Basis] = []
static var _faces := {}
static var _face_masks := {} # for blocks_touch()
static var _masks := {}
static var _hulls := {}

static func cell_to_godot(c: Vector3) -> Vector3:
	return TO_GODOT * (c * CELL) + Vector3(0, CELL * 0.5, 0)

static func godot_to_cell(p: Vector3) -> Vector3:
	return Vector3(p.z, -p.x, p.y - CELL * 0.5) / CELL

static func is_structural(type: int) -> bool:
	return type != Part.WHEEL and type != Part.HOVER and type != Part.LEG and type != Part.PLATE and not is_thruster(type) and not is_rod(type) and not is_weapon(type)

## Whether it's painted in the robot's accent colour. The rest, blocks and rods, are their tier's (RCTiers.PAINT).
static func takes_accent(type: int) -> bool:
	return type == Part.PILOT or not is_structural(type) and not is_rod(type)

static func is_side_mounted(type: int) -> bool:
	return type == Part.WHEEL or type == Part.HOVER or type == Part.LEG

static func is_rod(type: int) -> bool:
	return RODS.has(type)

## A rod's two ends: [cell, which way it faces out of it] each, the one it was placed by first.
static func rod_ends(block: Block) -> Array:
	var up := rotation_up(block.rot)
	var far: int = RODS[block.type] - 1
	if block.type != Part.ROD_ELBOW:
		return [[block.cell, -up], [block.cell + up * far, up]]
	var forward := Vector3i((rotation_basis(block.rot) * Vector3(1, 0, 0)).round())
	return [[block.cell, -up], [block.cell + (up + forward) * far, forward]]

## Whether another part can be fixed to a part's face on that side of one of its cells.
static func takes(block: Block, cell: Vector3i, dir: Vector3i) -> bool:
	if block.type == Part.PILOT:
		return seat_takes(block.cell, cell, dir)
	if is_rod(block.type):
		return rod_ends(block).any(func(end: Array) -> bool: return end[0] == cell and end[1] == dir)
	return block.cell == cell and is_face_full(block, dir)

static func is_thruster(type: int) -> bool:
	return THRUSTERS.has(type)

static func is_weapon(type: int) -> bool:
	return type == Part.LASER or type == Part.PLASMA or type == Part.RAIL or type == Part.NANO or is_blade(type)

## A secondary weapon: it's fixed to a block, never turns, and hurts what it touches. It goes on any robot, whatever guns that has.
static func is_blade(type: int) -> bool:
	return type == Part.TESLA

# --- Rotations: 24, and as many again for left electroplates (RCElectroplate) = which way the part's up points (6) x a quarter-turn around it (4) ---

static func make_rotation(up: Vector3i, turns: int) -> int:
	return maxi(UPS.find(up), 0) * 4 + posmod(turns, 4)

static func rotation_up(rot: int) -> Vector3i:
	return UPS[(rot / 4) % 6]

static func rotation_basis(rot: int) -> Basis:
	if _bases.is_empty():
		for r in 24:
			var up := Vector3(UPS[r / 4])
			var base := Basis(Vector3(1, 0, 0), PI)
			if up.z > 0.5:
				base = Basis()
			elif up.z > -0.5:
				base = Basis(Vector3(0, 0, 1).cross(up), PI / 2)
			var b := Basis(up, (r % 4) * PI / 2) * base
			_bases.append(Basis(b.x.round(), b.y.round(), b.z.round()))
	return _bases[rot % 24]

static func normal_to_dir(n: Vector3) -> Vector3i:
	var a := n.abs()
	if a.x >= a.y and a.x >= a.z:
		return Vector3i(1 if n.x > 0 else -1, 0, 0)
	if a.y >= a.z:
		return Vector3i(0, 1 if n.y > 0 else -1, 0)
	return Vector3i(0, 0, 1 if n.z > 0 else -1)

## Whether a block has a flat face (square or triangle) that way. Nothing attaches to slopes.
static func is_face_full(block: Block, dir: Vector3i) -> bool:
	if block.type == Part.PILOT: # ask seat_takes()
		return false
	if not is_structural(block.type):
		return false
	if block.type != Part.WEDGE and block.type != Part.CORNER:
		return true
	var key := block.type * 32 + block.rot
	if not _faces.has(key):
		var full := []
		for d in DIRS:
			if DIRS.find(Vector3i((rotation_basis(block.rot).transposed() * Vector3(d)).round())) in ([1, 2, 3, 5] if block.type == Part.WEDGE else [1, 3, 5]):
				full.append(d)
		_faces[key] = full
	return dir in _faces[key]

## Whether two blocks in cells next to each other really touch, face to face, dir being the way from the first to the second. Meeting
## along an edge isn't enough: past the foot of a slope there's nothing to hold on to.
static func blocks_touch(block: Block, other: Block, dir: Vector3i) -> bool:
	return _face_mask(block, dir) & _face_mask(other, -dir) != 0

# Which bits of a block's side are filled, as a 4x4 grid that lines up with that of the block facing it.
static func _face_mask(block: Block, dir: Vector3i) -> int:
	if block.type == Part.CUBE:
		return 0xffff
	var key := (block.type * 32 + block.rot) * 6 + DIRS.find(dir)
	if _face_masks.has(key):
		return _face_masks[key]
	var inverse := rotation_basis(block.rot).transposed()
	var across := Vector3(absi(dir.y) + absi(dir.z), absi(dir.x), 0)
	var along := Vector3(0, absi(dir.z), absi(dir.x) + absi(dir.y))
	var mask := 0
	for i in 4:
		for j in 4:
			var l := inverse * (Vector3(dir) * 0.5 + across * ((i + 0.5) / 4.0 - 0.5) + along * ((j + 0.5) / 4.0 - 0.5))
			var inside := false
			match block.type:
				Part.WEDGE: inside = l.x + l.z < -0.001
				Part.CORNER: inside = l.x + l.y + l.z < -0.501
				Part.INNER_CORNER: inside = l.x + l.y + l.z < 0.499
			if inside:
				mask |= 1 << (i + 4 * j)
	_face_masks[key] = mask
	return mask

## Whether something can be fixed to one of the pilot seat's cells on that side.
static func seat_takes(seat: Vector3i, cell: Vector3i, dir: Vector3i) -> bool:
	var at := cell - seat
	return (dir == Vector3i(0, 0, -1) and at.z == 0) or (dir == Vector3i(-1, 0, 0) and at == SEAT_BACK)

## Whether a block's face on that side is a whole square, so nothing behind it can be seen. Stricter than is_face_full: parts
## can be fixed to the triangular sides of wedges and corners, but those only cover half a face.
static func hides_behind(block: Block, dir: Vector3i) -> bool:
	if not is_structural(block.type) or block.type == Part.CORNER:
		return false
	if block.type != Part.WEDGE and block.type != Part.INNER_CORNER:
		return true
	var local := Vector3i((rotation_basis(block.rot).transposed() * Vector3(dir)).round())
	if block.type == Part.WEDGE:
		return local == Vector3i(-1, 0, 0) or local == Vector3i(0, 0, -1)
	return local.x + local.y + local.z < 0

# --- The space parts take up ---

static func footprint(block: Block) -> Array[Vector3i]:
	var out := rotation_up(block.rot)
	var cells: Array[Vector3i] = []
	if block.type == Part.PLATE:
		for offset: Vector3i in RCShapes.of(block):
			cells.append(block.cell + offset)
		return cells
	if RCTiers.room(block.kind):
		return _cells_of(block)
	match block.type:
		Part.HOVER:
			var across := Vector3i(out.y, out.x, 0)
			for along in RCTiers.pad(block.kind): # one 2 across is in line with its block, so it's half in the cells each side
				for side in [-1, 0, 1]:
					cells.append(block.cell + out * along + across * side)
		Part.LEG: # its mount and the strut over it, then room for it to swing
			var across := Vector3i(out.y, out.x, 0)
			cells.append(block.cell)
			cells.append(block.cell + Vector3i(0, 0, 1))
			var swings := RCLegSize.of(block.kind).room
			for along: int in swings:
				for side in [-1, 0, 1]:
					for z in range(swings[along].x, swings[along].y + 1):
						cells.append(block.cell + out * along + across * side + Vector3i(0, 0, z))
		Part.WHEEL:
			for layer in RCWheelSize.of(block.kind).layers: # all three across for small ones too: they're in half of the outer ones
				for x in [-1, 0, 1]:
					for z in [-1, 0, 1]:
						cells.append(block.cell + Vector3i(x, wheel_side(block) * layer, z))
		Part.THRUSTER, Part.MINI_THRUSTER:
			var turned := rotation_basis(block.rot)
			var room := RCTiers.cells(block.kind)
			for x in room.x:
				for y in room.y:
					for z in room.z:
						cells.append(block.cell + Vector3i((turned * Vector3(x - room.x / 2, y - room.y / 2, z)).round()))
		Part.PILOT:
			for x in SEAT.x:
				for z in SEAT.z:
					cells.append(block.cell + Vector3i(x, 0, z))
		Part.ROD_2, Part.ROD_3, Part.ROD_4:
			for along: int in RODS[block.type]:
				cells.append(block.cell + out * along)
		Part.ROD_ELBOW:
			var forward := Vector3i((rotation_basis(block.rot) * Vector3(1, 0, 0)).round())
			for x: int in RODS[block.type]:
				for z: int in RODS[block.type]:
					cells.append(block.cell + forward * x + out * z)
		Part.TESLA:
			var across := Vector3i((rotation_basis(block.rot) * Vector3(0, 1, 0)).round())
			var room: Array = RCTiers.blade(block.kind).room
			for along in room.size():
				for side in range(-room[along], room[along] + 1):
					cells.append(block.cell + out * along + across * side)
		_:
			cells.append(block.cell)
			if is_weapon(block.type):
				cells.append(block.cell + out)
	return cells

# The same for a tier with room of its own: every cell any of it is in.
static func _cells_of(block: Block) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for box: AABB in RCTiers.room(block.kind):
		var turned := _turned(box, block.rot).grow(-0.001)
		var low := Vector3i(turned.position.round())
		var high := Vector3i(turned.end.round())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					if not block.cell + Vector3i(x, y, z) in cells:
						cells.append(block.cell + Vector3i(x, y, z))
	return cells

static func _turned(box: AABB, rot: int) -> AABB:
	return Transform3D(rotation_basis(rot), Vector3.ZERO) * box

static func wheel_side(block: Block) -> int:
	return -1 if rotation_up(block.rot).y < 0 else 1

## Which of a cell's 4x4x4 sub-cells a part keeps others out of: just its shape, so a wedge can tuck into a hoverblade's
## corner, or beside a wheel's suspension.
static func build_mask(block: Block, cell: Vector3i) -> int:
	if block.type == Part.PLATE:
		return _plate_mask(block, cell - block.cell)
	var room := RCTiers.room(block.kind)
	if room:
		return _room_mask(block, cell - block.cell, room)
	if block.type == Part.PILOT or block.type == Part.CUBE or block.type == Part.LEG or is_weapon(block.type) or is_thruster(block.type): # thrusters go by their models (RCShapes)
		return -1 # all 64 bits (cells outside the footprint are never asked for)
	var offset := cell - block.cell
	var size := RCWheelSize.of(block.kind) if block.type == Part.WHEEL else null
	var pad := RCTiers.pad(block.kind)
	var key := [RCTiers.shape(block.kind) if size else block.type, block.rot, offset, pad]
	if _masks.has(key):
		return _masks[key]
	var mask := 0
	var inverse := rotation_basis(block.rot).transposed()
	var out := Vector3(rotation_up(block.rot))
	for z in 4:
		for y in 4:
			for x in 4:
				var p := (Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5)) / 4.0 - Vector3(0.5, 0.5, 0.5)
				var inside := false
				if block.type == Part.WHEEL:
					var w := Vector3(offset) + p
					inside = _in_wheel(Vector3(absf(w.x), w.y * out.y + 0.5, w.z), size)
				elif block.type == Part.HOVER:
					var q := Vector3(offset) - model_offset(block) + p
					var along := q.x * out.x + q.y * out.y
					var across := absf(q.x * out.y - q.y * out.x)
					var half := pad / 2.0
					inside = absf(q.x) < half and absf(q.y) < half and across - along < half + 0.499 and across + along < half + 0.749
				elif is_rod(block.type):
					inside = _in_rod(block.type, inverse * (Vector3(offset) + p))
				else:
					var l := inverse * p
					match block.type:
						Part.WEDGE: inside = l.x + l.z < -0.001
						Part.CORNER: inside = l.x + l.y + l.z < -0.501
						Part.INNER_CORNER: inside = l.x + l.y + l.z < 0.499
				if inside:
					mask |= 1 << (x + 4 * y + 16 * z)
	_masks[key] = mask
	return mask

static func _plate_mask(block: Block, offset: Vector3i) -> int:
	var key := [block.kind, block.rot, offset]
	if _masks.has(key):
		return _masks[key]
	var shape: PackedInt64Array = RCShapes.of(block)[offset]
	var mask := 0
	for i in 512:
		@warning_ignore("integer_division")
		if RCShapes.has(shape, i % 8, i / 8 % 8, i / 64):
			@warning_ignore("integer_division")
			mask |= 1 << (i % 8 / 2 + 4 * (i / 8 % 8 / 2) + 16 * (i / 64 / 2))
	_masks[key] = mask
	return mask

static func _room_mask(block: Block, offset: Vector3i, room: Array) -> int:
	var key := [block.kind, block.rot, offset]
	if not _masks.has(key):
		var boxes := room.map(func(box: AABB) -> AABB: return _turned(box, block.rot))
		var mask := 0
		for i in 64:
			@warning_ignore("integer_division")
			var p := Vector3(offset) + (Vector3(i % 4, i / 4 % 4, i / 16) + Vector3(0.5, 0.5, 0.5)) / 4.0 - Vector3(0.5, 0.5, 0.5)
			if boxes.any(func(box: AABB) -> bool: return box.has_point(p)):
				mask |= 1 << i
		_masks[key] = mask
	return _masks[key]

## Whether a rod fills a point, in cells from its own: a plate at each end, and a beam half a cell across.
static func _in_rod(type: int, p: Vector3) -> bool:
	if absf(p.y) > 0.5:
		return false
	if p.z < -0.25:
		return absf(p.x) < 0.5
	if type != Part.ROD_ELBOW:
		return p.z > RODS[type] - 0.75 or maxf(absf(p.x), absf(p.y)) < 0.25
	if p.x > 2.25:
		return absf(p.z - 2.0) < 0.5
	return absf(p.y) < 0.25 and absf(ELBOW_MIDDLE.distance_to(Vector2(p.x, p.z)) - ELBOW_RADIUS) < 0.25

## Whether a wheel ever reaches a point, in cells: x along the robot from the axle, y out from the block it's on, z up.
## Counts the tyre steered as far as it goes, and the suspension arms swinging down. Swinging up on a hard bump, the top one can go 10 cm
## into the cell above the mount, but that's left free: a block belongs there.
static func _in_wheel(p: Vector3, size: RCWheelSize) -> bool:
	if p.y < size.inner + 0.01: # the suspension: one cell across, and further up and down the nearer it is to the tyre
		var swing := clampf((p.y - 0.21) / ((size.face - size.knuckle) / CELL - 0.21), 0.0, 1.0)
		var top := 0.5 if p.y < 1.0 else 0.5 + 0.4 * swing
		if p.x < 0.5 and p.z < top and p.z > -0.5 - 0.8 * swing:
			return true
	var from_middle := Vector2(p.y - size.face / CELL, p.x)
	var round_it := size.radius / CELL
	var wide := size.wide / CELL
	if absf(p.z) > round_it or from_middle.length() > Vector2(round_it, wide).length() + 0.1:
		return false
	var spare := 0.09 if p.y > 1.0 else 0.0 # sub-cells are coarse; right beside the mount a whole block just fits
	for degrees in [-30, -20, -10, 0, 10, 20, 30]:
		var q := from_middle.rotated(deg_to_rad(degrees))
		var out := absf(q.x)
		if out < wide + spare and Vector2(q.y, p.z).length() < round_it + spare - 0.5 * maxf(out - wide + 0.3, 0.0): # its shoulders are rounded
			return true
	return false

## Whether a gun can swing through a point, in cells from the middle of what it sweeps. Never below the deck it stands on, 1.5 down: long
## ones would reach a flat deck, but they lift over it (RCAimLimits).
static func in_sweep(d: Vector3, up: Vector3, slope: float, reach: float) -> bool:
	var height := d.dot(up)
	var across := sqrt(maxf(d.length_squared() - height * height, 0.0))
	return d.length_squared() <= reach * reach and height >= maxf(slope * across, -1.5)

## The middle of a part's model from its own cell, in cells: a wheel's tyre, a hoverblade's pad.
static func model_offset(block: Block) -> Vector3:
	match block.type:
		Part.WHEEL: return Vector3(rotation_up(block.rot)) * RCWheelSize.of(block.kind).middle
		Part.HOVER: return Vector3(rotation_up(block.rot)) * (RCTiers.pad(block.kind) - 1) / 2.0
	return Vector3.ZERO

static func model_basis(block: Block) -> Basis:
	return TO_GODOT * part_basis(block) * TO_GODOT.transposed()

## How a part's model is turned, in cells. Some parts only ever turn to face out.
static func part_basis(block: Block) -> Basis:
	var b := rotation_basis(block.rot)
	match block.type:
		Part.PILOT: b = Basis()
		Part.WHEEL: b = Basis(Vector3(0, 0, 1), PI if wheel_side(block) < 0 else 0.0)
		Part.HOVER, Part.LEG:
			var out := rotation_up(block.rot)
			b = Basis(Vector3(0, 0, 1), atan2(out.y, out.x))
	return b

static func model_transform(block: Block) -> Transform3D:
	return Transform3D(model_basis(block), cell_to_godot(Vector3(block.cell) + model_offset(block)))

## The box around a part: its middle from its own cell, and size, in cells.
static func box_of(block: Block) -> AABB:
	var its_own := RCTiers.room(block.kind)
	if its_own:
		return its_own.map(func(box: AABB) -> AABB: return _turned(box, block.rot)).reduce(func(all: AABB, box: AABB) -> AABB: return all.merge(box))
	if block.type == Part.PLATE:
		return RCElectroplate.box(block.tier, block.rot)
	var middle := Vector3.ZERO
	var size := Vector3.ONE
	match block.type:
		Part.WHEEL:
			var wheel := RCWheelSize.of(block.kind)
			middle = Vector3(0, wheel_side(block) * (wheel.layers - 1) / 2.0, 0)
			size = Vector3(2 if wheel.is_small() else 3, wheel.layers, 2 if wheel.is_small() else 3)
		Part.HOVER:
			middle = model_offset(block)
			size = Vector3(RCTiers.pad(block.kind), RCTiers.pad(block.kind), 1)
		Part.LEG:
			var leg := RCLegSize.of(block.kind)
			middle = Vector3(rotation_up(block.rot)) * leg.layers / 2.0 + Vector3(0, 0, (leg.low + leg.high) / 2.0)
			size = Vector3(3, 3, leg.high - leg.low + 1) + Vector3(rotation_up(block.rot)).abs() * (leg.layers - 2)
		Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO:
			middle = Vector3(rotation_up(block.rot)) / 2.0
			size = Vector3.ONE + Vector3(rotation_up(block.rot)).abs()
		Part.TESLA:
			var room: Array = RCTiers.blade(block.kind).room
			middle = Vector3(rotation_up(block.rot)) * (room.size() - 1) / 2.0
			size = (rotation_basis(block.rot) * Vector3(1, room.max() * 2 + 1, room.size())).abs().round()
		Part.PILOT:
			size = Vector3(SEAT)
			middle = (size - Vector3.ONE) / 2.0
		Part.THRUSTER, Part.MINI_THRUSTER:
			var room := RCTiers.cells(block.kind)
			middle = rotation_basis(block.rot) * Vector3(-0.5 if room.x % 2 == 0 else 0.0, 0, (room.z - 1) / 2.0)
			size = (rotation_basis(block.rot) * Vector3(room)).abs().round()
		Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW:
			var far: int = RODS[block.type] - 1
			var reach := Vector3(far if block.type == Part.ROD_ELBOW else 0, 0, far)
			middle = rotation_basis(block.rot) * reach / 2.0
			size = (rotation_basis(block.rot) * (reach + Vector3.ONE)).abs().round()
	return AABB(middle - size / 2, size)

# --- Mirroring left <-> right across the middle ---

static func mirror_cell(c: Vector3i) -> Vector3i:
	return Vector3i(c.x, 2 * PILOT_CELL.y - c.y, c.z)

static func mirror_block(block: Block) -> Block:
	var m := Block.new(mirror_cell(block.cell), block.kind, block.color, block.rot)
	if is_side_mounted(block.type):
		var out := rotation_up(block.rot)
		m.rot = make_rotation(Vector3i(out.x, -out.y, out.z), 0)
		return m
	if block.type == Part.PLATE: # what's left becomes right, and turned to match
		var there := Basis.from_scale(Vector3(1, -1, 1)) * RCElectroplate.turned(block.rot)
		for r in RCElectroplate.LEFT * 2:
			if RCElectroplate.turned(r).is_equal_approx(there):
				m.rot = r
		return m
	var marks: Array[Vector3] = []
	match block.type:
		Part.WEDGE: marks = [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1)]
		Part.CORNER: marks = [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, 1)]
		Part.INNER_CORNER: marks = [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(-1, 1, 1)]
		Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA, Part.THRUSTER, Part.MINI_THRUSTER, Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW: marks = [Vector3(0, 0, 1), Vector3(2, 0, 0)] # unlike lengths, so up and forward can't swap
		_: return m
	var target := {}
	for mark in marks:
		var p := rotation_basis(block.rot) * mark
		target[Vector3i(Vector3(p.x, -p.y, p.z).round())] = true
	for r in 24:
		if marks.all(func(mark: Vector3) -> bool: return target.has(Vector3i((rotation_basis(r) * mark).round()))):
			m.rot = r
			break
	return m

# --- Aiming: parts as convex solids ---

## A box lying from one point to another, as planes in cells. Points are (out, up) in metres, as are its half width and depth.
static func _bar(out: Vector3, from: Vector2, to: Vector2, wide: float, deep: float) -> Array[Plane]:
	var along := (to - from).normalized()
	var way := out * along.x + Vector3(0, 0, along.y)
	var up := out * -along.y + Vector3(0, 0, along.x)
	var across := way.cross(up)
	var middle := (from + to) / 2.0
	var centre := (out * middle.x + Vector3(0, 0, middle.y)) / CELL
	var planes: Array[Plane] = []
	for side: Array in [[way, from.distance_to(to) / 2.0], [across, wide], [up, deep]]:
		for k: float in [1.0, -1.0]:
			planes.append(Plane(side[0] * k, (side[0] * k).dot(centre) + side[1] / CELL))
	return planes

## Convex solids of a part as planes (normal, distance), in cells from its own cell.
static func hulls(kind: int, rot: int) -> Array:
	var key := kind * 64 + rot
	if _hulls.has(key):
		return _hulls[key]
	var type := RCTiers.part_of(kind)
	var list := []
	if RCTiers.room(kind):
		for box: AABB in RCTiers.room(kind):
			var turned := _turned(box, rot)
			list.append(_box(turned.get_center(), turned.size / 2.0))
		_hulls[key] = list
		return list
	var b := rotation_basis(rot)
	match type:
		Part.PLATE:
			list = RCElectroplate.hulls(RCTiers.tier_of(kind), rot)
		Part.PILOT:
			list.append(_box((Vector3(SEAT) - Vector3.ONE) / 2.0, Vector3(SEAT) / 2.0))
		Part.WHEEL:
			var side := -1.0 if rotation_up(rot).y < 0 else 1.0
			var size := RCWheelSize.of(kind)
			list.append(_box(Vector3(0, side * (size.inner - 1.0) / 2.0, 0), Vector3(0.5, size.inner / 2.0, 0.5))) # suspension
			var wide := size.wide / CELL - 0.027
			var tyre: Array[Plane] = [Plane(Vector3(0, side, 0), size.middle + wide), Plane(Vector3(0, -side, 0), wide - size.middle)]
			for i in 16:
				tyre.append(Plane(Vector3(cos(i * TAU / 16), 0, sin(i * TAU / 16)), size.radius / CELL))
			list.append(tyre)
		Part.HOVER:
			var out := Vector3(rotation_up(rot))
			var half := RCTiers.pad(kind) / 2.0
			var middle := out * (half - 0.5)
			var pad := _box(middle, Vector3(half, half, 0.4))
			for side: float in [-1.0, 1.0]:
				var across := Vector3(out.y, out.x, 0) * side
				pad.append(Plane((across - out).normalized(), (half + 0.5 + (across - out).dot(middle)) / sqrt(2)))
				pad.append(Plane((across + out).normalized(), (half + 0.75 + (across + out).dot(middle)) / sqrt(2)))
			list.append(pad)
		Part.LEG:
			var out := Vector3(rotation_up(rot))
			var leg := RCLegSize.of(kind)
			var thick := leg.thick()
			list.append(_bar(out, Vector2(-0.25, 0), Vector2(-0.19, 0), 0.245, 0.245))
			list.append(_bar(out, Vector2(-0.19, 0), Vector2(0.3, 0), 0.17, 0.245)) # joint 0
			list.append(_bar(out, Vector2(0.15, 0), leg.hip_at + Vector2(0.202, 0) * thick, 0.35 * thick, 0.2 * thick))
			list.append(_bar(out, leg.hip_at, leg.knee_at + (leg.knee_at - leg.hip_at) * 0.17, 0.35 * thick, 0.28 * thick))
			var pinned := leg.knee_at + leg.strut_front.rotated(deg_to_rad(leg.stand.y))
			list.append(_bar(out, Vector2(RCLegSize.YAW_OUT, 0) + leg.strut_back - Vector2(0.081, 0.051) * thick, pinned + Vector2(0.071, 0.045) * thick, 0.3 * thick, 0.12 * thick)) # the strut, or both
			list.append(_bar(out, leg.knee_at + (leg.knee_at - leg.ankle_at) * 0.36, leg.ankle_at, 0.27 * thick, 0.25 * thick))
			list.append(_bar(out, leg.ankle_at, Vector2(leg.ankle_at.x, leg.sole), leg.foot, leg.foot))
		Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW: # a plate at each end, and the beam between them
			var far: float = RODS[type] - 1
			var solids := [_box(Vector3(0, 0, -0.375), Vector3(0.5, 0.5, 0.125))]
			if type == Part.ROD_ELBOW:
				solids.append(_box(Vector3(far + 0.375, 0, far), Vector3(0.125, 0.5, 0.5)))
				for i in ELBOW_STEPS:
					solids.append(elbow_step(i, 0.2))
			else:
				solids.append(_box(Vector3(0, 0, far + 0.375), Vector3(0.5, 0.5, 0.125)))
				solids.append(_box(Vector3(0, 0, far / 2.0), Vector3(0.19, 0.17, far / 2.0 + 0.3)))
			for planes: Array in solids:
				list.append(planes.map(func(plane: Plane) -> Plane: return Plane(b * plane.normal, plane.d)))
		Part.THRUSTER, Part.MINI_THRUSTER: # as near as makes no odds to the boxes they bump into things with
			for metres: AABB in RCTiers.own(kind, "thruster", RCModels.THRUSTERS[type]).solid:
				var box := Transform3D(TO_GODOT.transposed()) * metres
				list.append(_box(box.get_center() / CELL, box.size / CELL / 2.0).map(func(plane: Plane) -> Plane: return Plane(b * plane.normal, plane.d)))
		Part.TESLA: # its base, housing and links, and two arms (tools/make_tesla.py)
			var solids := [_box(Vector3(0, 0, -0.1), Vector3(0.46, 0.46, 0.4)), _box(Vector3(0, 0, 0.8), Vector3(0.46, 1.05, 0.7)), _box(Vector3(0, 0, 1.0), Vector3(0.2, 2.0, 0.22))]
			var less: float = RCTiers.blade(kind).less / CELL / 2.0
			for side: float in [-1.0, 1.0]:
				var along := Vector3(0, side * sin(TESLA_SPLAY), cos(TESLA_SPLAY))
				var middle := Vector3(0, side * 2.0, 1.1) + along * (1.84 - less)
				var arm: Array[Plane] = []
				for face: Array in [[along, 2.14 - less], [Vector3(0, along.z, -along.y), 0.38], [Vector3(1, 0, 0), 0.46]]:
					for k: float in [1.0, -1.0]:
						arm.append(Plane(face[0] * k, (face[0] * k).dot(middle) + face[1]))
				solids.append(arm)
			for planes: Array in solids:
				list.append(planes.map(func(plane: Plane) -> Plane: return Plane(b * plane.normal, plane.d)))
		Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO:
			var up := Vector3(rotation_up(rot))
			var more := (RCTiers.tall(kind) - 1.0) / 2.0
			list.append(_box(up * more, Vector3(0.5, 0.5, 0.5) + up.abs() * more))
		_:
			var planes := _box(Vector3.ZERO, Vector3(0.5, 0.5, 0.5))
			match type:
				Part.WEDGE: planes.append(Plane(b * Vector3(1, 0, 1).normalized(), 0))
				Part.CORNER: planes.append(Plane(b * Vector3(1, 1, 1).normalized(), -0.5 / sqrt(3)))
				Part.INNER_CORNER: planes.append(Plane(b * Vector3(1, 1, 1).normalized(), 0.5 / sqrt(3)))
			list.append(planes)
	_hulls[key] = list
	return list

const ELBOW_STEPS := 5
## One of the straight pieces that stand in for the elbow's curve, as planes.
static func elbow_step(i: int, half: float) -> Array[Plane]:
	var angle := (i + 0.5) * PI / 2 / ELBOW_STEPS
	var inwards := Vector3(cos(angle), 0, -sin(angle))
	var along := Vector3(sin(angle), 0, cos(angle))
	var middle := Vector3(ELBOW_MIDDLE.x, 0, ELBOW_MIDDLE.y) - inwards * ELBOW_RADIUS * 0.99
	var planes: Array[Plane] = []
	for side: Array in [[inwards, half], [along, ELBOW_RADIUS * sin(PI / 4 / ELBOW_STEPS) + 0.03], [Vector3(0, 1, 0), 0.17]]:
		for k: float in [1.0, -1.0]:
			planes.append(Plane(side[0] * k, (side[0] * k).dot(middle) + side[1]))
	return planes

static func _box(middle: Vector3, half: Vector3) -> Array[Plane]:
	var planes: Array[Plane] = []
	for d in DIRS:
		var n := Vector3(d)
		planes.append(Plane(n, n.dot(middle) + absf(n.dot(half))))
	return planes

static var _targets := {}
## The same, for what shots hit. Rods are a whole block thick all the way along: as thin as they look, they're too hard to hit.
static func targets(kind: int, rot: int) -> Array:
	if not is_rod(RCTiers.part_of(kind)):
		return hulls(kind, rot)
	var key := kind * 64 + rot
	if not _targets.has(key):
		var rod := Block.new(Vector3i.ZERO, kind, 0, rot)
		var list := []
		if rod.type == Part.ROD_ELBOW:
			for cell in footprint(rod):
				if build_mask(rod, cell): # not the corners its curve goes past
					list.append(_box(Vector3(cell), Vector3(0.5, 0.5, 0.5)))
		else:
			var room := box_of(rod)
			list.append(_box(room.get_center(), room.size / 2.0))
		_targets[key] = list
	return _targets[key]

## Where a ray (in cells, from a part's own cell) enters a part: [distance, normal], or [] if it misses. Shot: as targets() has it.
static func ray_part(kind: int, rot: int, from: Vector3, dir: Vector3, shot := false) -> Array:
	var best := []
	for planes: Array in (targets(kind, rot) if shot else hulls(kind, rot)):
		var near := 0.0
		var far := INF
		var normal := Vector3.ZERO
		for plane: Plane in planes:
			var facing := plane.normal.dot(dir)
			var gap := plane.d - plane.normal.dot(from)
			if absf(facing) < 1e-6:
				if gap < 0:
					far = -1.0
					break
			elif facing < 0:
				if gap / facing > near:
					near = gap / facing
					normal = plane.normal
			else:
				far = minf(far, gap / facing)
		if near < far and normal != Vector3.ZERO and (best.is_empty() or near < best[0]):
			best = [near, normal]
	return best
