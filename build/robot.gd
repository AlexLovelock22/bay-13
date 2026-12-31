class_name RCRobot
extends Node3D
## One live robot: its body, RC26's wheel and hoverblade physics and animation (ported from RCRobot.cpp and RCVisuals.cpp),
## its aiming weapons, and its parts' health. It doesn't know who is driving it:
## build/arena.gd passes their controls on.
##
## Forces are worked out as accelerations and shared by mass, so robots of any size handle alike.
## The robot's body uses the same axes and origin as the build pad: forward is +Z, right is -X.

const Part = RCGrid.Part
const Block = RCGrid.Block

const TRACE_STEPS := 3       # ground rays either side of straight down, round the tyre
const TRACE_ARC := PI / 3
const PLAIN: Array[int] = [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER]
const FOLLOW_SPEED := 12.0   # how quickly a drawn wheel follows the ground, and droops when it leaves it
const DROOP_SPEED := 6.0
const FAR := 60.0 # metres: past this, small moving parts of others' robots needn't be moved every frame
const FAR_GAP := 1.0 / 80.0 # seconds between moving them there: less than a frame of a 60 Hz screen
const FAR_DRIVE := 1.0 / 40.0 # and between working out what its wheels and blades are doing
const HIDDEN_DRIVE := 1.0 / 20.0
const HIDDEN_GAP := 1.0 / 20.0 # and out of view, where only their shadows might show
const VISUAL_SINK := 0.08
const FAN_SPEED := 18.85     # rad/s
const BLADE_LIFT_KG := 150.0
const BANK_SPREAD := 1.0
const GRAVITY := 9.8
const WORLD_LAYER := 1
const WEAPON_RADIUS := 0.35 # what bumps into things: the stand and the body of the gun, not the barrel
const WEAPON_HEIGHT := 0.9 # for one that's two cells tall
const ROBOT_LAYER := 2
const EDGE_LAYER := 4 # the invisible walls round a map
## In water. Every robot floats, with this much of its height under; the water holds it back, so wheels on the bed wade
## slowly, half floating with little grip, so it paddles too, legs best.
const FLOAT_DEPTH := 0.25
const WADE_DRAG := 7.0 # per second, for each bit of it that's under
const SINK_DRAG := 3.0
const PADDLE := { "legs": 7.0, "wheels": 6.0, "else": 4.5 } # m/s², at full throttle: about 4, 3.5 and 2.5 m/s afloat
const PADDLE_TURN := 0.9 # rad/s

class Wheel:
	var block: RCGrid.Block
	var size: RCWheelSize
	var mount: Vector3 # the middle of the tyre
	var root: Transform3D
	var side: float    # +1 faces RC26's +Y, -1 is turned around
	var steer_factor := 0.0
	var steer := 0.0
	var drop := 0.0
	var grounded := false
	var visual_drop := 0.0
	var spin := 0.0
	var line := RCTracks.Line.new() # the tracks it's leaving

class Hover:
	var block: RCGrid.Block
	var mount: Vector3
	var root: Transform3D

class Thruster:
	var block: RCGrid.Block
	var info: Dictionary # in RCModels.THRUSTERS
	var root: Transform3D
	var push: Vector3  # the way it pushes the robot
	var mount: Vector3 # its middle
	var size: float    # next to the big one
	var power: float   # and how hard it pushes next to that
	var fire := 0.0    # how hard, 0 to 1
	var swing := 0.0   # how far its nozzle is turned to steer, radians
	var burst := 0.0   # 1 as it lights, then fading
	var shown := 0.0   # what's drawn, which eases after those
	var shown_swing := 0.0
	var open := 0.0    # how far its fins are, 0 to 1

class Weapon:
	var block: RCGrid.Block
	var root: Transform3D
	var info: Dictionary # in RCModels.WEAPONS
	var level: Basis # turns a direction on the robot into one from its mount
	var yaw := 0.0
	var pitch := 0.0
	var limits: PackedVector2Array # how far it can tilt each way round (RCAimLimits)
	var in_arc := true # whether it can turn to what's being aimed at
	var loaded := true # rail guns: whether it has its shot
	var wait := 0.0 # tesla blades: seconds until it can bite again
	var flare := 0.0 # and how brightly it's flaring from the last time, 1 to 0

signal destroyed
signal wounded # by an enemy
signal shoved(impulse: Vector3, offset: Vector3) # a shot pushed it, but it's moved by another computer (led)

var tune: RCTuning
var fx: RCStage
var team := 0
var guns: RCWeapons # fires its weapons, if anyone is in charge of it
var hurts := true # whether damage and healing are decided here (RCArena.hurts)
var led := false # it's driven on another computer, and just put where that says (follow())
var jumps := 0 # how many times it has been put somewhere else, rather than driven there
var design: RCDesign
var turbine := 0.0 # how far round nano healers' turbines are (build/nano.gd)
var models: RCModels # null if nobody is watching (RCStage.draws)
var body := RigidBody3D.new()
var wheels: Array[Wheel] = []
var hovers: Array[Hover] = []
var legs: RCLegs
var thrusters: Array[Thruster] = []
var weapons: Array[Weapon] = [] # its guns, all the same kind
var blades: Array[Weapon] = [] # its tesla blades, which it can have as well
var health := {} # Block -> what's left, with its shield's
var shields := {} # electroplate -> how much of that is its shield
var at := Transform3D() # where it's drawn
var extent := 1.0
var unseen := false # see set_unseen()
var target_height := 1.2
var steer := 0.0
var wheels_on_ground := 0
var hover_effort := 0.0
var hovering := false # whether any blade has ground under it
var thruster_lit := false # since this was last looked at, for the sound
var thrust_effort := 0.0 # all its thrusters together, for the sound: 1 is one flat out
var thrust_size := 1.0 # how big the ones firing are, on average: small ones sound higher
var alive := true
var parts: Array[Block] = [] # everything it was built with. The server and every game have them in the same order
var changed := {} # Block -> true: those hurt or mended since take_changes()
var number := -1 # what the server calls whoever has it
var hurt_by := -1 # the number of the last one to damage it, who may be gone by now
var hurt_with := -1 # and the part they did it with
var using := -1 # the kind of gun its own last shot to land was from
var water := -INF # how high the water's surface is, in the world, if there's any
var wet := 0.0 # how much of it's under, 0 to 1
var stir := 0.0 # how hard its hoverblades and thrusters blow on the water, 0 to 1 (for the wake, RCRiver.water_look)
var _was_wet := 0.0
var _paddling := 0.0 # the throttle, for wheels spinning in the water
var blasts := PackedVector4Array() # where its hoverblades and thrusters blow down on the water: x, z, how hard, how wide
var washes := PackedVector4Array() # and the same for the land, if anyone's watching: what grows there bends (RCGrass.blow)
var map_at := Vector3.INF # where the middle of the map is, if it has any land
var _every: Array[Array] = [] # the wheels, hoverblades, legs, thrusters, guns and tesla blades it was built with, whatever's left of them
var _lost: Array[Block] = [] # parts shot off, which can be grown back
var _full_health := 0.0
var _health_share := 1.0
var _full_shields := 0.0
var _resting := {} # electroplate -> seconds until its shield starts to charge, after a hit
var _sound := 1.0 # see soundness()
var _until_charge := 0.0
var _altered := {} # Block -> true: those lost or grown back since _build_body()
var _counted := {} # Block -> true: those it was built with then
var _others: Array[Block] = [] # and those of them that aren't plain blocks
var _solid := {} # cell -> how many parts fill it
var _mass := 0.0
var _boxes := {} # box of cells (AABB) -> its CollisionShape3D
var _other_shapes := {} # those of rods, weapons and so on: Block -> its CollisionShape3Ds
var _nano := 0.0 # healing it has had but not used yet
var _new_legs := false
var mended: Array[Vector3] = [] # on the robot: the damaged parts that the last heal() made good

var _undriven := 0.0 # seconds since someone else's last moved its wheels and legs (see follow)
var gap := 0.0 # seconds between moving its small parts and guns: 0 is every frame (see _find_gap)
var _undrawn := 0.0 # seconds since that was done
var _turn := 0 # which half of its wheels looks for the ground next (_wheels_follow)
var _drawn := Node3D.new()
var _fire_light: OmniLight3D # all its flames together
var _bounds := AABB()
var _reached := AABB() # the same, and everywhere its guns and legs could get to
var moving: RCMovingHits # where shots hit those
var _solid_low := 0.0 # the lowest thing that can touch the ground, from its own origin
var _clearance := 0.0 # how high the blades have to be for that to clear the ground
var _ray := PhysicsRayQueryParameters3D.new()
var _previous := Transform3D()
var _current := Transform3D()
var _drawn_steer := 0.0
var _fan_spin := 0.0
var _looseness := 1.0 # how easily the robot banks (see _hover_forces)
var _ground_up := Vector3.UP # which way the ground under its hoverblades faces, smoothed
var _damaged := false
var _calm := 0.0

func _init(for_design: RCDesign, tuning: RCTuning, effects: RCStage) -> void:
	design = for_design
	tune = tuning
	fx = effects
	target_height = tune.start_hover_height
	legs = RCLegs.new(self)
	_ray.collision_mask = WORLD_LAYER
	add_child(_drawn)
	if fx.draws:
		models = RCModels.new(_drawn, true)

	body.collision_layer = ROBOT_LAYER
	body.collision_mask = WORLD_LAYER | ROBOT_LAYER | EDGE_LAYER
	body.can_sleep = false
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.05
	body.angular_damp = 0.8
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.7
	body.physics_material_override.bounce = 0.15
	_bounds = AABB(RCGrid.cell_to_godot(Vector3(design.seat.cell)), Vector3.ZERO)
	parts.assign(design.blocks.values())
	for block in parts:
		health[block] = block.health
		if block.type == Part.PLATE:
			shields[block] = whole_shield(block)
			_full_shields += shields[block]
		var box := RCGrid.box_of(block)
		box.position += Vector3(block.cell)
		_bounds = _bounds.merge(in_metres(box))
		match block.type:
			Part.WHEEL:
				var wheel := Wheel.new()
				wheel.block = block
				wheel.size = RCWheelSize.of(block.kind)
				wheel.root = RCGrid.model_transform(block)
				wheel.mount = wheel.root.origin
				wheel.side = RCGrid.wheel_side(block)
				wheels.append(wheel)
			Part.HOVER:
				var hover := Hover.new()
				hover.block = block
				hover.root = RCGrid.model_transform(block)
				hover.mount = hover.root.origin
				hovers.append(hover)
			Part.LEG:
				legs.add(block)
				body.contact_monitor = true # so it knows when it's lying on its belly
				body.max_contacts_reported = 4
			Part.THRUSTER, Part.MINI_THRUSTER:
				var thruster := Thruster.new()
				thruster.block = block
				thruster.info = RCTiers.own(block.kind, "thruster", RCModels.THRUSTERS[block.type])
				thruster.power = thruster.info.power * RCTiers.thrust(block.kind)
				thruster.size = thruster.info.size
				thruster.root = RCGrid.model_transform(block)
				thruster.push = thruster.root.basis.z
				thruster.mount = thruster.root * Vector3(0, thruster.info.nozzle.y, 0)
				thrusters.append(thruster)
			Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO:
				var weapon := Weapon.new()
				weapon.block = block
				weapon.root = RCGrid.model_transform(block)
				weapon.info = RCTiers.gun(block.kind)
				weapon.level = weapon.root.basis.inverse()
				weapon.limits = RCAimLimits.of(design, block)
				weapons.append(weapon)
			Part.TESLA: # it never turns, so that's all there is to know
				var blade := Weapon.new()
				blade.block = block
				blade.root = RCGrid.model_transform(block)
				blades.append(blade)
	_every = [wheels.duplicate(), hovers.duplicate(), legs.legs.duplicate(), thrusters.duplicate(), weapons.duplicate(), blades.duplicate()]
	for left: float in health.values():
		_full_health += left
	extent = _bounds.size.length() / 2.0
	moving = RCMovingHits.new(self)
	_reached = moving.bounds(_bounds)
	if models:
		models.set_bounds(_bounds.grow(5.0 if thrusters else 1.5))
	_build_body()
	add_child(body)

func _ready() -> void:
	_arrange()
	legs.reset(body.transform)
	_draw(0.0)

## Where these parts balance, in the robot's own metres, for showing it while building. The sums are the ones in _build_body, so change both.
static func balance_of(blocks: Array) -> Vector3:
	var solid := {}
	var volume := 0.0
	var balance := Vector3.ZERO
	for block: Block in blocks:
		for c in solid_cells(block):
			solid[c] = true
		var weight := 0.0
		var where := RCGrid.model_transform(block).origin
		if RCGrid.is_rod(block.type):
			weight = pow(RCGrid.CELL, 3) * block.mass / RCGrid.MASS[Part.CUBE]
			where = in_metres(_moved(RCGrid.box_of(block), block.cell)).get_center()
		elif RCGrid.is_thruster(block.type):
			weight = pow(RCGrid.CELL, 3) * block.mass / RCGrid.MASS[Part.CUBE]
			where = RCGrid.model_transform(block) * Vector3(0, RCTiers.own(block.kind, "thruster", RCModels.THRUSTERS[block.type]).nozzle.y, 0)
		elif block.type == Part.WHEEL and RCWheelSize.of(block.kind).is_small():
			var size := RCWheelSize.of(block.kind)
			weight = size.wide * 2.0 * size.radius * 1.4 * size.radius * 1.8
		elif block.type == Part.HOVER and RCTiers.pad(block.kind) == 2:
			var pad := in_metres(_moved(RCGrid.box_of(block), block.cell)).grow(-0.01)
			weight = pad.get_volume()
			where = pad.get_center()
		elif RCGrid.is_weapon(block.type) or block.type in [Part.LEG, Part.PLATE]:
			weight = _weight_of(block)
			where = _gear_middle(block)
		volume += weight
		balance += where * weight
	for cells in merge_cells(solid):
		var box := in_metres(cells).grow(-0.01)
		volume += box.get_volume()
		balance += box.get_center() * box.get_volume()
	return balance / volume if volume else Vector3.ZERO

## What a part counts towards the balance by its weight, as the room that many cubes would take up.
static func _weight_of(block: Block) -> float:
	return pow(RCGrid.CELL, 3) * block.mass / RCGrid.MASS[Part.CUBE]

## Where a weapon's or a leg's weight is: the middle of the gun and its stand, or of the thigh. It doesn't move as they do.
static func _gear_middle(block: Block) -> Vector3:
	var place := RCGrid.model_transform(block)
	if block.type == Part.PLATE:
		return place.origin + RCElectroplate.middle(block.tier, block.rot)
	if block.type == Part.LEG:
		var size := RCLegSize.of(block.kind)
		var thigh := (size.hip_at + size.knee_at) / 2.0
		return place * Vector3(0, thigh.y, thigh.x)
	var up := 1.15 if RCGrid.is_blade(block.type) else WEAPON_HEIGHT * RCTiers.tall(block.kind) / 4.0
	return place * (RCModels.FLOOR + Vector3.UP * up)

static func in_metres(cells: AABB) -> AABB:
	return AABB(RCGrid.cell_to_godot(cells.position), Vector3.ZERO).expand(RCGrid.cell_to_godot(cells.end))

static func add_shape(to: CollisionObject3D, shape: Shape3D, at: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	to.add_child(node)

static func add_box(to: CollisionObject3D, box: AABB) -> void:
	var shape := BoxShape3D.new()
	shape.size = box.size
	add_shape(to, shape, Transform3D(Basis(), box.get_center()))

## One body for the whole robot: its blocks and hoverblades, and the parts of its wheels that shouldn't go through walls.
## Its look goes with it, since both change when parts are shot off.
## Only what has changed since last time is worked out again: a big robot being shot apart would stutter otherwise.
func _build_body() -> void:
	var first := _others.is_empty() # the seat's always one
	var altered: Array = design.blocks.values() if first else _altered.keys()
	_altered.clear()
	for block: Block in altered: # the rest keep the shapes they have
		for shape: Node in _other_shapes.get(block, []):
			shape.free()
		_other_shapes.erase(block)
	var cells_changed := false
	for block: Block in altered:
		var on: bool = design.blocks.get(block.cell) == block
		if on == _counted.has(block):
			continue
		if on:
			_counted[block] = true
		else:
			_counted.erase(block)
		_mass += block.mass if on else -block.mass
		for c in solid_cells(block):
			cells_changed = true
			_solid[c] = _solid.get(c, 0) + (1 if on else -1)
			if _solid[c] == 0:
				_solid.erase(c)
	_others.clear()
	for block: Block in design.blocks.values():
		if not block.type in PLAIN:
			_others.append(block)
	body.mass = _mass
	if cells_changed:
		var had := _boxes
		_boxes = {}
		for cells in merge_cells(_solid):
			var kept: Variant = had.get(cells)
			had.erase(cells)
			if not kept:
				add_box(body, in_metres(cells).grow(-0.01)) # a hair smaller than the cells, as in RC26
				kept = body.get_child(-1)
			_boxes[cells] = kept
		for shape: Node in had.values():
			shape.free()
	var volume := 0.0
	var balance := Vector3.ZERO
	_solid_low = INF
	for cells: AABB in _boxes:
		var box := in_metres(cells).grow(-0.01)
		volume += box.get_volume()
		balance += box.get_center() * box.get_volume()
		_solid_low = minf(_solid_low, box.position.y)
	for block: Block in _others:
		if RCGrid.is_rod(block.type):
			var weight := _add_rod(block)
			volume += weight
			balance += in_metres(_moved(RCGrid.box_of(block), block.cell)).get_center() * weight
		elif block.type == Part.PLATE:
			_add_plate(block)
			volume += _weight_of(block)
			balance += _gear_middle(block) * _weight_of(block)
	for wheel in wheels:
		if wheel.size.is_small():
			var weight := _add_tyre(wheel)
			volume += weight
			balance += wheel.mount * weight
	# A thruster counts towards the balance by its weight, not the room it takes up.
	for thruster in thrusters:
		var made := []
		for box: AABB in thruster.info.solid:
			if not _other_shapes.has(thruster.block):
				var shape := BoxShape3D.new()
				shape.size = box.size
				add_shape(body, shape, thruster.root.translated_local(box.get_center()))
				made.append(body.get_child(-1))
			_solid_low = minf(_solid_low, (thruster.root * box).position.y)
		if made:
			_other_shapes[thruster.block] = made
		var weight: float = pow(RCGrid.CELL, 3) * thruster.block.mass / RCGrid.MASS[Part.CUBE]
		volume += weight
		balance += thruster.mount * weight
	for hover in hovers: # the smaller ones
		if RCTiers.pad(hover.block.kind) != 2:
			continue
		var pad := in_metres(_moved(RCGrid.box_of(hover.block), hover.block.cell)).grow(-0.01)
		if not _other_shapes.has(hover.block):
			var shape := BoxShape3D.new()
			shape.size = pad.size
			add_shape(body, shape, Transform3D(Basis(), pad.get_center()))
			_other_shapes[hover.block] = [body.get_child(-1)]
		_solid_low = minf(_solid_low, pad.position.y)
		volume += pad.get_volume()
		balance += pad.get_center() * pad.get_volume()
	for block: Block in design.weapons.values():
		volume += _weight_of(block)
		balance += _gear_middle(block) * _weight_of(block)
	for leg in legs.legs:
		volume += _weight_of(leg.block)
		balance += _gear_middle(leg.block) * _weight_of(leg.block)
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = balance / volume
	# Weapons bump into things too, whichever way they're turned.
	for block: Block in design.weapons.values():
		if RCGrid.is_blade(block.type):
			_add_blade(block)
			continue
		var tall := WEAPON_HEIGHT * RCTiers.tall(block.kind) / 2.0
		var place := RCGrid.model_transform(block).translated_local(RCModels.FLOOR + Vector3.UP * tall / 2.0)
		if not _other_shapes.has(block):
			var drum := CylinderShape3D.new()
			drum.radius = WEAPON_RADIUS
			drum.height = tall
			add_shape(body, drum, place)
			_other_shapes[block] = [body.get_child(-1)]
		var up := absf(place.basis.y.y)
		_solid_low = minf(_solid_low, place.origin.y - tall / 2.0 * up - WEAPON_RADIUS * sqrt(maxf(1.0 - up * up, 0.0)))
	# So do legs' thighs. Their feet don't: they're placed, not bumped (build/legs.gd).
	for leg in legs.legs:
		if _other_shapes.has(leg.block):
			continue
		var hip := Vector3(0, leg.size.hip_at.y, leg.size.hip_at.x)
		var knee := Vector3(0, leg.size.knee_at.y, leg.size.knee_at.x)
		var thigh := BoxShape3D.new()
		thigh.size = Vector3(0.46 * leg.size.thick(), 0.46 * leg.size.thick(), hip.distance_to(knee))
		add_shape(body, thigh, leg.root * Transform3D(Basis.looking_at(knee - hip, Vector3.RIGHT), (hip + knee) / 2.0))
		_other_shapes[leg.block] = [body.get_child(-1)]
	_clearance = 0.0
	for hover in hovers:
		_clearance += (hover.mount.y - _solid_low + 0.03) / hovers.size()
	if models and first:
		models.draw(design, true)
	elif models:
		models.redraw(design, altered, _others)

## A small wheel's tyre bumps into things, all but the bottom, as a bigger one's does. Those are whole cells, but this is between them.
## Returns what it counts towards the balance.
func _add_tyre(wheel: Wheel) -> float:
	var size := wheel.size
	var box := BoxShape3D.new()
	box.size = Vector3(size.wide * 2.0, size.radius * 1.4, size.radius * 1.8)
	if not _other_shapes.has(wheel.block):
		add_shape(body, box, Transform3D(Basis(), wheel.mount + Vector3.UP * size.radius * 0.2))
		_other_shapes[wheel.block] = [body.get_child(-1)]
	_solid_low = minf(_solid_low, wheel.mount.y - size.radius * 0.5)
	return box.size.x * box.size.y * box.size.z

static func _moved(box: AABB, by: Vector3i) -> AABB:
	return AABB(box.position + Vector3(by), box.size)

## A tesla blade's metal bumps into things: its housing and its arms. Its arcs go right in.
func _add_blade(block: Block) -> void:
	var place := RCGrid.model_transform(block).translated_local(RCModels.FLOOR)
	var solids := [[Transform3D(Basis(), Vector3(0, 0.55, 0)), Vector3(1.04, 0.90, 0.46)]]
	var less: float = RCTiers.blade(block.kind).less
	for side: float in [1.0, -1.0]:
		var turned := Basis(Vector3.BACK, -side * RCGrid.TESLA_SPLAY)
		solids.append([Transform3D(turned, Vector3(side, 0.8, 0) + turned.y * (0.92 - less / 2.0)), Vector3(0.40, 2.12 - less, 0.46)])
	var made := []
	for solid: Array in solids:
		var there: Transform3D = place * solid[0]
		var half: Vector3 = solid[1] / 2.0
		if not _other_shapes.has(block):
			var shape := BoxShape3D.new()
			shape.size = solid[1]
			add_shape(body, shape, there)
			made.append(body.get_child(-1))
		_solid_low = minf(_solid_low, there.origin.y - absf(there.basis.x.y) * half.x - absf(there.basis.y.y) * half.y - absf(there.basis.z.y) * half.z)
	if made:
		_other_shapes[block] = made

## An electroplate bumps into things with each flat stretch of it, and its mount.
func _add_plate(block: Block) -> void:
	var place := RCGrid.model_transform(block).origin
	var made := []
	for points in RCElectroplate.corners(block.tier, block.rot):
		for point in points:
			_solid_low = minf(_solid_low, place.y + point.y)
		if not _other_shapes.has(block):
			var shape := ConvexPolygonShape3D.new()
			shape.points = points
			add_shape(body, shape, Transform3D(Basis(), place))
			made.append(body.get_child(-1))
	if made:
		_other_shapes[block] = made

## A rod's beam bumps into things, in three straight pieces for the elbow. Returns what it counts towards the balance.
func _add_rod(block: Block) -> float:
	var place := RCGrid.model_transform(block)
	if not _other_shapes.has(block):
		var before := body.get_child_count()
		var beam := BoxShape3D.new()
		if block.type == Part.ROD_ELBOW:
			var radius := RCGrid.ELBOW_RADIUS * RCGrid.CELL
			beam.size = Vector3(0.3, 2.0 * radius * sin(PI / 12), 0.3)
			for i in 3:
				var angle := (i + 0.5) * PI / 6
				var middle_ := Vector3(0, RCGrid.ELBOW_MIDDLE.y, RCGrid.ELBOW_MIDDLE.x) * RCGrid.CELL + Vector3(0, sin(angle), -cos(angle)) * radius * 0.98
				add_shape(body, beam, place * Transform3D(Basis(Vector3.RIGHT, angle), middle_))
		else:
			var reach: float = RCGrid.RODS[block.type] * RCGrid.CELL
			beam.size = Vector3(0.3, reach - 0.02, 0.3)
			add_shape(body, beam, place.translated_local(Vector3(0, (reach - RCGrid.CELL) / 2.0, 0)))
		_other_shapes[block] = body.get_children().slice(before)
	var ends := RCGrid.rod_ends(block)
	for end: Array in ends:
		_solid_low = minf(_solid_low, RCGrid.cell_to_godot(Vector3(end[0])).y - 0.15)
	return pow(RCGrid.CELL, 3) * block.mass / RCGrid.MASS[Part.CUBE]

## How the wheels steer and how easily the robot leans: needs its centre of mass, so the body has to be in the world.
func _arrange() -> void:
	legs.arrange()
	# Wheels steer by how far in front of the centre of mass they are; rear ones the other way, half as much.
	var middle := centre()
	var furthest := 0.0
	for wheel in wheels:
		furthest = maxf(furthest, absf(wheel.mount.z - middle.z))
	for wheel in wheels:
		wheel.steer_factor = (wheel.mount.z - middle.z) / furthest if furthest > RCGrid.CELL else 0.0
		if wheel.steer_factor < 0.0:
			wheel.steer_factor *= 0.5
	# Heavy robots on a few narrow-set blades bank further and level out more slowly.
	if hovers:
		var spread := 0.0
		for hover in hovers:
			spread += pow(hover.mount.x - middle.x, 2)
		spread = maxf(sqrt(spread / hovers.size()), RCGrid.CELL)
		_looseness = clampf(body.mass / (hovers.size() * BLADE_LIFT_KG) * BANK_SPREAD / spread, 0.1, 4.0)

## The cells of a part that bump into things. Wheels: the suspension, and the tyre's middle and top. The bottom stays
## clear, or it would drag on the ground and fight the suspension.
static func solid_cells(block: RCGrid.Block) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	if RCGrid.is_weapon(block.type) or block.type in [Part.LEG, Part.PLATE] or RCGrid.is_thruster(block.type) or RCGrid.is_rod(block.type):
		return cells
	for c in RCGrid.footprint(block):
		var from := c - block.cell
		match block.type:
			Part.WHEEL:
				var size := RCWheelSize.of(block.kind)
				if absi(from.y) < (1 if size.is_small() else size.layers - 2):
					if from.x != 0 or from.z != 0:
						continue
				elif size.is_small(): # its tyre has a box of its own (_add_tyre)
					continue
				elif from.z < 0 or (from.x != 0 and from.z != 0): # the corners of its box are mostly empty
					continue
			Part.HOVER:
				if RCTiers.pad(block.kind) == 2: # it's half in some of these, so it has a box of its own
					continue
				var filled := 0
				var mask := RCGrid.build_mask(block, c)
				for bit in 64:
					filled += (mask >> bit) & 1
				if filled < 40:
					continue
		cells.append(c)
	return cells

## Joins cells into as few boxes as it easily can (in cells): far quicker to simulate.
static func merge_cells(cells: Dictionary) -> Array[AABB]:
	var left := cells.duplicate()
	var order: Array = left.keys()
	order.sort()
	var boxes: Array[AABB] = []
	for c: Vector3i in order:
		if not left.has(c):
			continue
		var size := Vector3i.ONE
		while left.has(Vector3i(c.x + size.x, c.y, c.z)):
			size.x += 1
		while _all_there(left, Vector3i(c.x, c.y + size.y, c.z), Vector3i(size.x, 1, 1)):
			size.y += 1
		while _all_there(left, Vector3i(c.x, c.y, c.z + size.z), Vector3i(size.x, size.y, 1)):
			size.z += 1
		for x in size.x:
			for y in size.y:
				for z in size.z:
					left.erase(Vector3i(c.x + x, c.y + y, c.z + z))
		boxes.append(AABB(Vector3(c) - Vector3(0.5, 0.5, 0.5), Vector3(size)))
	return boxes

static func _all_there(cells: Dictionary, from: Vector3i, size: Vector3i) -> bool:
	for x in size.x:
		for y in size.y:
			for z in size.z:
				if not cells.has(Vector3i(from.x + x, from.y + y, from.z + z)):
					return false
	return true

# --- Moving ---

func centre() -> Vector3:
	return PhysicsServer3D.body_get_direct_state(body.get_rid()).center_of_mass_local

## The middle of the robot, where it's drawn.
func middle() -> Vector3:
	return at * centre()

## Its lowest part's height, from its own origin: below 0 if it was built downwards.
func lowest() -> float:
	return _bounds.position.y

func teleport(to: Transform3D) -> void:
	body.transform = to
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	jumps += 1
	_previous = to
	_current = to
	_ground_up = Vector3.UP
	at = to
	_drawn.transform = to
	legs.reset(to)

## Back onto its wheels, where it is, facing the way it was.
func flip_upright() -> void:
	var forward := body.basis.z
	var up := Basis(Vector3.UP, atan2(forward.x, forward.z))
	var middle_now := body.transform * centre()
	teleport(Transform3D(up, middle_now + Vector3.UP * 1.5 - up * centre()))

## One physics step, with the controls from -1 to 1.
func step(delta: float, throttle: float, steer_wanted: float, climb: float) -> void:
	_previous = _current
	_current = body.transform
	drive(delta, throttle, steer_wanted, climb)

## Instead of a step, for a robot that's driven on another computer: puts it where it is there. Others still bump into it.
## Its wheels, legs and so on are worked out here from how it moves; nothing they do can move it.
func follow(delta: float, state: RCState, jumped: bool) -> void:
	if not led:
		led = true
		body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		body.freeze = true
	if jumped:
		teleport(state.place)
	else:
		_previous = _current
		_current = state.place
		body.transform = state.place
	body.angular_velocity = state.turning
	body.linear_velocity = state.moving + state.turning.cross(state.place.basis * centre())
	if not fx.draws:
		return
	# It's put where it is above, so this only moves its wheels and legs, and throws up dust. Nobody can tell if that's less often far off.
	_undriven += delta
	var wait := 0.0 if jumped or gap <= 0.0 else HIDDEN_DRIVE if gap >= HIDDEN_GAP else 0.0 if legs.legs else FAR_DRIVE
	if _undriven < wait - 0.001:
		legs.hold()
		return
	drive(_undriven, state.throttle, state.steer, state.climb)
	_undriven = 0.0

## The same for a target. One that has settled costs nothing until something comes near or hits it.
func idle_step(delta: float, throttle: float, near: bool) -> void:
	var busy := near or throttle != 0.0
	if body.freeze:
		_previous = _current
		if not busy:
			return
		wake()
	step(delta, throttle, 0.0, 0.0)
	var moving := body.linear_velocity.length_squared() + body.angular_velocity.length_squared()
	_calm = 0.0 if busy or moving > 0.002 else _calm + delta
	if _calm > 1.0:
		body.freeze = true

## It was driven on another computer, and is moved here from now on.
func let_go() -> void:
	led = false
	body.freeze = false

func wake() -> void:
	if led:
		return
	body.freeze = false
	_calm = 0.0

func drive(delta: float, throttle: float, steer_wanted: float, climb: float) -> void:
	var returning := absf(steer_wanted) < absf(steer) or steer_wanted * steer < 0.0
	steer = move_toward(steer, steer_wanted, (tune.steer_return_speed if returning else tune.steer_speed) * delta)
	var least := maxf(tune.min_hover_height, _clearance)
	target_height = clampf(target_height + climb * tune.hover_climb_rate * delta, least, maxf(least, tune.max_hover_height))
	var effort := clampf(absf(throttle) * 0.8 + absf(steer) * 0.35 + absf(climb) * 0.6, 0.0, 1.0)
	hover_effort = lerpf(hover_effort, effort, minf(delta * 4.0, 1.0))
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	wet = _float(state) if water > -INF else 0.0
	stir = 0.0
	_paddling = throttle
	blasts.clear()
	washes.clear()
	if wheels and led:
		_wheels_follow(delta, throttle, state)
	elif wheels:
		_wheel_forces(delta, throttle, state)
	if wheels and map_at != Vector3.INF and models and not unseen:
		_leave_tracks(state)
	if hovers:
		_hover_forces(delta, throttle, state)
	if legs.legs:
		legs.step(delta, throttle, climb, state)
	if thrusters:
		_thruster_forces(delta, throttle, climb, state)
	if wet > 0.05 and not (hovers and hovering):
		_paddle(throttle, state)
	if models and water > -INF and not unseen:
		_splash(delta, state)
	_was_wet = wet

## Water thrown up as it lands in it, and from its bow as it pushes through.
func _splash(delta: float, state: PhysicsDirectBodyState3D) -> void:
	var moving := state.linear_velocity
	var middle_ := body.transform.origin + state.center_of_mass
	var water_here := _water_at(middle_)
	if wet > 0.0 and _was_wet == 0.0 and moving.y < -2.5:
		fx.splash(Vector3(middle_.x, water_here, middle_.z), clampf(-moving.y / 8.0, 0.3, 1.5), extent * 0.5)
	var flat := Vector3(moving.x, 0, moving.z)
	var speed := flat.length()
	if wet < 0.02:
		return
	# Splashes round it where its own blocks meet the water: a few even sitting still, as the waves slap it.
	var tries := (1.5 + speed * 3.0 + absf(moving.y) * 6.0) * delta * clampf(parts.size() / 15.0, 1.0, 4.0)
	var count := int(tries) + int(randf() < tries - int(tries))
	for i in mini(count, 4):
		var block := parts[randi() % parts.size()]
		if not design.blocks.has(block.cell):
			continue
		var spot := at * RCGrid.cell_to_godot(Vector3(block.cell))
		var surface := _water_at(spot)
		if absf(spot.y - surface) > 0.45:
			continue
		var out := Vector3(spot.x - middle_.x, 0, spot.z - middle_.z).normalized()
		fx.spray(Vector3(spot.x, surface, spot.z) + out * 0.3, out * randf_range(1.0, 3.0) + flat * 0.25 + Vector3.UP * randf_range(1.0, 2.5 + speed * 0.2), 0.08, randf() < 0.25)
	if speed < 1.0:
		return
	var ahead := flat / speed
	var aside := ahead.cross(Vector3.UP)
	var reach := extent * 0.45
	for i in 2:
		if randf() < speed * delta * 5.0 * minf(wet * 6.0, 1.0):
			var side := -1.0 if i == 0 else 1.0
			var bow := Vector3(middle_.x, water_here, middle_.z) + ahead * reach + aside * side * randf_range(0.0, reach * 0.8)
			fx.spray(bow, flat * 0.35 + aside * side * randf_range(1.5, 3.0) + Vector3.UP * randf_range(1.5, 2.5 + speed * 0.25), 0.1)
	if randf() < speed * delta * 1.5:
		fx.spray(Vector3(middle_.x, water_here, middle_.z) - ahead * reach, flat * 0.2 + Vector3.UP * 0.8, 0.14, true)

## A wheel spinning in the water throws it up behind it.
func _churn(hub: Vector3, radius: float, forward: Vector3, throttle: float, delta: float) -> void:
	var surface := _water_at(hub)
	if absf(throttle) < 0.1 or absf(hub.y - surface) > radius * 1.2:
		return
	stir = maxf(stir, absf(throttle) * 0.6)
	if unseen or not models or randf() > absf(throttle) * delta * 28.0:
		return
	var back := Vector3(forward.x, 0, forward.z).normalized() * -signf(throttle)
	fx.spray(Vector3(hub.x, surface, hub.z) + back * radius * 0.8, back * randf_range(3.0, 6.5) + Vector3.UP * randf_range(2.0, 4.5) + RCStage.scatter(1.0), 0.11, randf() < 0.3)

## How high the water is there, waves and all.
func _water_at(at_: Vector3) -> float:
	return water + RCRiver.wave(at_.x, at_.z, RCRiver.clock())

## Holds it up in the water, from columns across it, so it sits level and rights itself; and slows it. How much is under.
func _float(state: PhysicsDirectBodyState3D) -> float:
	var frame := body.transform
	if (frame * _bounds).position.y >= water + 0.3: # the highest a wave goes
		return 0.0
	var under_all := 0.0
	for i in 3:
		for k in 3:
			var x := _bounds.position.x + _bounds.size.x * (i + 0.5) / 3.0
			var z := _bounds.position.z + _bounds.size.z * (k + 0.5) / 3.0
			var low := frame * Vector3(x, _bounds.position.y, z)
			var high := frame * Vector3(x, _bounds.end.y, z)
			if low.y > high.y:
				var was := low
				low = high
				high = was
			var under := clampf((_water_at(low) - low.y) / maxf(high.y - low.y, 0.3), 0.0, 1.0)
			if under <= 0.0:
				continue
			under_all += under / 9.0
			body.apply_force(Vector3.UP * body.mass * GRAVITY / FLOAT_DEPTH * under / 9.0, low.lerp(high, under * 0.5) - frame.origin)
	if under_all > 0.0:
		var moving := state.linear_velocity
		body.apply_central_force(-Vector3(moving.x * WADE_DRAG, moving.y * SINK_DRAG, moving.z * WADE_DRAG) * body.mass * under_all)
		body.apply_torque(state.inverse_inertia_tensor.inverse() * -state.angular_velocity * 2.0 * under_all)
	return under_all

## In the water: it swims, slowly, and turns, on top of whatever its wheels or legs on the bottom do.
func _paddle(throttle: float, state: PhysicsDirectBodyState3D) -> void:
	var push: float = PADDLE.legs if legs.legs else PADDLE.wheels if wheels else PADDLE.else
	var forward := Vector3(body.transform.basis.z.x, 0, body.transform.basis.z.z).normalized()
	var deep := minf(wet / 0.2, 1.0)
	body.apply_central_force(forward * throttle * push * deep * body.mass)
	var twist := Vector3(0, (-steer * PADDLE_TURN - state.angular_velocity.y) * 3.0 * deep, 0)
	body.apply_torque(state.inverse_inertia_tensor.inverse() * twist)

func _wheel_forces(delta: float, throttle: float, state: PhysicsDirectBodyState3D) -> void:
	var space := state.get_space_state()
	var at := body.transform
	var up := at.basis.y
	var right := -at.basis.x
	var centre := at.origin + state.center_of_mass # which Godot gives from the body's origin, not the world's
	var velocity := state.linear_velocity
	var turning := state.angular_velocity
	# Springs are sized to the robot's weight, so every wheel rests at the same height whatever it weighs.
	var share := body.mass / wheels.size()
	var stiffness := share * GRAVITY / (tune.suspension_sag * tune.suspension_travel)
	var damping := 2.0 * 0.6 * sqrt(stiffness * share)
	var rolling := velocity.dot(at.basis.z)
	# With no throttle, the robot comes to a stop, and steering then turns it on the spot: the tyres grip towards a slow
	# spin about its middle. (RC26's skid steer did this on its own, and crept forwards through the angled wheels.)
	var spot := 0.0 if absf(throttle) > 0.05 else 1.0 - clampf(absf(rolling) / 0.7, 0.0, 1.0)
	var spot_turning := up * -steer * deg_to_rad(tune.spot_turn_speed)
	wheels_on_ground = 0
	for wheel in wheels:
		wheel.steer = deg_to_rad(tune.max_steer_angle) * steer * wheel.steer_factor
		var mount := at * wheel.mount
		var tread_forward := at.basis.z.rotated(up, -wheel.steer)
		var tread_side := right.rotated(up, -wheel.steer)
		# The wheel is a disc, not a point: look down from points across its tread and ride on whichever holds it
		# highest, so bumps lift it smoothly as the tyre rolls onto them.
		wheel.grounded = false
		wheel.drop = tune.suspension_travel
		var normal := Vector3.UP
		var contact := Vector3.ZERO
		for step in range(-TRACE_STEPS, TRACE_STEPS + 1):
			var angle := TRACE_ARC * step / TRACE_STEPS
			var lift := wheel.size.radius * cos(angle)
			var start_at := mount + tread_forward * (wheel.size.radius * sin(angle))
			for edge: float in [-wheel.size.tread, wheel.size.tread]:
				var from := start_at + tread_side * edge
				_ray.from = from
				_ray.to = from - up * (tune.suspension_travel + lift)
				var hit := space.intersect_ray(_ray)
				if hit:
					var drop := from.distance_to(hit.position) - lift
					if not wheel.grounded or drop < wheel.drop:
						wheel.grounded = true
						wheel.drop = drop
						normal = hit.normal
						contact = hit.position
		wheel.drop = clampf(wheel.drop, -tune.suspension_compression, tune.suspension_travel)
		if wet > 0.02:
			if not wheel.grounded: # the water holds it up, rather than letting it hang
				wheel.drop = minf(tune.suspension_rest_drop, tune.suspension_travel)
			_churn(mount - up * wheel.drop, wheel.size.radius, tread_forward, throttle, delta)
		if not wheel.grounded:
			continue
		wheels_on_ground += 1

		var moving := velocity + turning.cross(mount - centre)
		# Carries the weight at the rest height; drooping into a dip unloads the spring.
		var spring := maxf(0.0, share * GRAVITY + stiffness * (minf(tune.suspension_rest_drop, tune.suspension_travel) - wheel.drop) - damping * moving.dot(up))
		var ahead := tread_forward.slide(normal).normalized()
		var across := ahead.cross(normal) # to the right
		var ahead_speed := moving.dot(ahead)
		var across_speed := moving.dot(across)

		# Skid steer on top of the steering angle: outside wheels push harder.
		var offset := (mount - centre).dot(right)
		var side := 0.0 if absf(offset) < 0.1 else signf(offset)
		var push := clampf(throttle - steer * side * tune.skid_steer, -1.0, 1.0)
		var accel := -ahead_speed * tune.coast_brake
		var spin := spot_turning.cross(mount - centre)
		if absf(throttle) < 0.05:
			var coasting := -steer * side * tune.skid_steer * tune.wheel_accel - rolling * tune.coast_brake
			accel = lerpf(coasting, (spin.dot(ahead) - ahead_speed) * tune.slow_brake, spot)
			across_speed -= spin.dot(across) * spot
		elif absf(push) > 0.05:
			accel = push * tune.wheel_accel
			if push * ahead_speed > 0.0:
				accel *= clampf(1.0 - absf(ahead_speed) / tune.wheel_max_speed, 0.0, 1.0)
		# Drift: sideways grip fades with speed, mostly while steering, and more at the rear.
		var fast := clampf((absf(ahead_speed) - tune.drift_start_speed) / maxf(tune.wheel_max_speed - tune.drift_start_speed, 0.01), 0.0, 1.0)
		var behind := (mount - centre).dot(at.basis.z) < 0.0
		var loss := (1.0 - tune.drift_grip) * fast * (0.4 + 0.6 * absf(steer)) * (tune.rear_drift_bias if behind else 1.0)
		var grip := clampf(1.0 - loss, 0.1, 1.0)
		var limit := spring * tune.wheel_friction
		var sideways := clampf(-across_speed * 0.5 * grip / delta * share, -limit * grip, limit * grip)
		var traction := (ahead * accel * share + across * sideways).limit_length(limit)
		body.apply_force(up * spring + traction, mount - at.origin)

		# Dust when skidding or going fast.
		var slip := absf(across_speed) + absf(ahead_speed) * 0.3
		if randf() < clampf(slip / 15.0, 0.0, 1.0) * delta * 30.0:
			fx.dust(contact, moving * -0.1)

## The wheels of a robot that's driven on another computer. They can't move it, so all that matters is where the ground is
## under each, to draw it there: fewer rays than _wheel_forces, and half the wheels at a time.
func _wheels_follow(delta: float, throttle: float, state: PhysicsDirectBodyState3D) -> void:
	var space := state.get_space_state()
	var at := body.transform
	var up := at.basis.y
	var right := -at.basis.x
	var centre := at.origin + state.center_of_mass
	_turn = 1 - _turn
	wheels_on_ground = 0
	for i in wheels.size():
		var wheel := wheels[i]
		wheel.steer = deg_to_rad(tune.max_steer_angle) * steer * wheel.steer_factor
		var mount := at * wheel.mount
		var tread_forward := at.basis.z.rotated(up, -wheel.steer)
		if i % 2 == _turn:
			var tread_side := right.rotated(up, -wheel.steer) * wheel.size.tread
			wheel.grounded = false
			wheel.drop = tune.suspension_travel
			for step in range(-1, 2):
				var lift := wheel.size.radius * cos(TRACE_ARC * 0.5 * step)
				var start_at := mount + tread_forward * (wheel.size.radius * sin(TRACE_ARC * 0.5 * step))
				for edge: float in [-1.0, 1.0]:
					_ray.from = start_at + tread_side * edge
					_ray.to = _ray.from - up * (tune.suspension_travel + lift)
					var hit := space.intersect_ray(_ray)
					if hit:
						wheel.grounded = true
						wheel.drop = minf(wheel.drop, _ray.from.distance_to(hit.position) - lift)
			wheel.drop = clampf(wheel.drop, -tune.suspension_compression, tune.suspension_travel)
			if wet > 0.02 and not wheel.grounded: # the water holds it up, rather than letting it hang
				wheel.drop = minf(tune.suspension_rest_drop, tune.suspension_travel)
		if wet > 0.02:
			_churn(mount - up * wheel.drop, wheel.size.radius, tread_forward, throttle, delta)
		if not wheel.grounded:
			continue
		wheels_on_ground += 1
		# Dust when skidding or going fast.
		var moving := state.linear_velocity + state.angular_velocity.cross(mount - centre)
		var slip := absf(moving.dot(tread_forward.cross(up))) + absf(moving.dot(tread_forward)) * 0.3
		if randf() < clampf(slip / 15.0, 0.0, 1.0) * delta * 30.0:
			fx.dust(mount - up * (wheel.drop + wheel.size.radius), moving * -0.1)

# Its tyres mark the ground, but not a bridge, a roof or the bottom of the river.
func _leave_tracks(state: PhysicsDirectBodyState3D) -> void:
	var up := body.transform.basis.y
	var centre := body.transform.origin + state.center_of_mass
	for wheel in wheels:
		var hub := body.transform * wheel.mount
		var at_ := hub - up * (wheel.drop + wheel.size.radius)
		var ground := map_at.y + RCRiver.ground_here(at_.x - map_at.x, at_.z - map_at.z) if wheel.grounded else -INF
		if absf(at_.y - ground) > 0.5 or ground < water:
			wheel.line.going = false
			continue
		var side := (-body.transform.basis.x).rotated(up, -wheel.steer)
		var moving := state.linear_velocity + state.angular_velocity.cross(hub - centre)
		var sliding := absf(moving.dot(side))
		fx.track(wheel.line, at_, side * wheel.size.tread, 0.75 + sliding * 0.06, (sliding - 1.0) / 4.0)

func _hover_forces(delta: float, throttle: float, state: PhysicsDirectBodyState3D) -> void:
	var space := state.get_space_state()
	var at := body.transform
	var centre := at.origin + state.center_of_mass # which Godot gives from the body's origin, not the world's
	var velocity := state.linear_velocity
	var turning := state.angular_velocity
	var share := body.mass / hovers.size()
	var reach := target_height * 2.0
	var in_range := 0
	var facing := Vector3.ZERO
	var steepest := cos(deg_to_rad(tune.hover_max_slope))
	# How fast the ground comes up to meet it as it climbs. Blades hold it steady against that, not against rising at all,
	# or going uphill would press it into the slope.
	var uphill := maxf(-(velocity.x * _ground_up.x + velocity.z * _ground_up.z) / _ground_up.y, 0.0)
	# Each blade holds its own height above the ground, which also levels the robot.
	for hover in hovers:
		var mount := at * hover.mount
		if not unseen and randf() < delta * (15.0 + 30.0 * hover_effort):
			fx.hover_spark(mount - at.basis.y * 0.14, Vector3(0, -3.5, 0), fx.hostile(self))
		_ray.from = mount
		_ray.to = mount + Vector3.DOWN * reach
		var hit := space.intersect_ray(_ray)
		var below: float = hit.position.y if hit else -INF
		var surface := _water_at(mount) if water > -INF else -INF
		var on_water := surface > below and mount.y - surface < reach # over water, it hovers on that, waves and all
		if on_water:
			below = surface
		if below == -INF:
			continue
		in_range += 1
		facing += hit.normal if not on_water and hit.normal.y > steepest else Vector3.UP
		var distance: float = mount.y - below
		if on_water: # and blows it about
			var blowing := 1.0 - distance / reach
			stir = maxf(stir, blowing)
			blasts.append(Vector4(mount.x, mount.z, blowing * (0.75 + 0.25 * hover_effort), 0.9))
			if not unseen and models and randf() < blowing * delta * 70.0:
				var out := RCStage.scatter(1.0)
				out = Vector3(out.x, 0, out.z).normalized()
				fx.spray(Vector3(mount.x, surface, mount.z) + out * 0.5, out * randf_range(4.0, 8.0) + Vector3.UP * randf_range(0.8, 2.2), 0.11, randf() < 0.5)
		var rising := (velocity + turning.cross(mount - centre)).y
		var lift := clampf(GRAVITY + tune.hover_stiffness * (target_height - distance) - tune.hover_damping * (rising - uphill), 0.0, tune.hover_max_lift * GRAVITY)
		body.apply_force(Vector3.UP * lift * share, mount - at.origin)
		if not on_water:
			_blow_on_land(mount, below, clampf(1.35 - distance / 4.5, 0.0, 1.0) * (0.85 + 0.35 * hover_effort), 1.3 + distance * 0.35, delta)
		# Ground wash, stronger the closer the blade is.
		if not on_water and randf() < (1.0 - distance / reach) * delta * 12.0:
			var out := RCStage.scatter(1.0)
			fx.dust(Vector3(mount.x, below, mount.z), Vector3(out.x, 0, out.z).normalized() * 3.0)
	hovering = in_range > 0
	_ground_up = _ground_up.lerp(facing.normalized() if hovering else Vector3.UP, 1.0 - exp(-12.0 * delta)).normalized()
	if not hovering:
		return
	var authority := float(in_range) / hovers.size()
	var forward := Vector3(at.basis.z.x, 0, at.basis.z.z).normalized()
	var flat := Vector3(velocity.x, 0, velocity.z)
	var along := forward.slide(_ground_up).normalized() # so it's no quicker over a slope than on the flat
	var push := Vector2(along.x, along.z).length() if along.y * throttle > 0.0 else 1.0
	body.apply_central_force((forward * throttle * push * tune.hover_accel - flat * tune.hover_drag) * authority * body.mass)

	# Tilt with the ground, and lean into turns by how hard the robot is really turning.
	var inward := Vector3(0, turning.y, 0).cross(flat)
	var bank := minf(atan(inward.length() / GRAVITY) * tune.hover_bank * _looseness, deg_to_rad(tune.hover_max_bank))
	var up_wanted := (_ground_up * cos(bank) + inward.normalized() * sin(bank)).normalized()
	# Looser robots level more softly; damping keeps the same ratio, so they rock rather than wobble.
	var firmness := tune.hover_upright / maxf(_looseness, 0.5)
	var settle := tune.hover_upright_damping * sqrt(firmness / tune.hover_upright)
	var twist := at.basis.y.cross(up_wanted) * firmness - Vector3(turning.x, 0, turning.z) * settle
	twist.y = (-steer * tune.hover_yaw_rate - turning.y) * 4.0
	body.apply_torque(state.inverse_inertia_tensor.inverse() * twist * authority)

# Something blowing down on the ground there: what grows on it bends, and bits of it fly. Not on a bridge or a roof.
func _blow_on_land(spot: Vector3, height: float, hard: float, wide: float, delta: float) -> void:
	if hard < 0.04 or map_at == Vector3.INF or unseen or not models:
		return
	if absf(map_at.y + RCRiver.ground_here(spot.x - map_at.x, spot.z - map_at.z) - height) > 0.6 or height < water:
		return
	washes.append(Vector4(spot.x, spot.z, hard, wide))
	if randf() < hard * hard * delta * 14.0:
		var out := RCStage.scatter(1.0)
		out = Vector3(out.x, 0, out.z).normalized()
		fx.clipping(Vector3(spot.x, height + 0.15, spot.z) + out * wide, out * randf_range(2.0, 5.0) * hard + Vector3.UP * randf_range(0.5, 2.2))

const NOZZLE_SWING := 0.21 # radians
const FIN_KICK := 0.25 # how far open a thruster's fins go just for being lit, and how quickly they move
const FIN_SPEED := 5.0

## Thrusters really push: the same force whatever the robot weighs, from where they are. Each fires when that helps with
## what's being asked for, and swings its nozzle to steer.
func _thruster_forces(delta: float, throttle: float, climb: float, state: PhysicsDirectBodyState3D) -> void:
	var frame := body.transform
	var middle := centre()
	var velocity := state.linear_velocity
	var all := 0.0
	var firing := 0.0
	for thruster in thrusters:
		var push := thruster.push
		var lever := thruster.mount - middle
		var turns := lever.cross(push).y # which way it would turn the robot, by how far off to the side it is
		var help := -steer * clampf(turns, -1.0, 1.0) if absf(turns) > 0.3 else 0.0
		var asked := push.z * throttle + push.y * climb
		var wanted := 0.0
		if asked > 0.05:
			wanted = clampf(asked + help * 0.7, 0.0, 1.0) # the inside ones ease off in a turn
		elif asked > -0.05:
			wanted = maxf(help, 0.0) * 0.8
		if wanted > 0.5 and thruster.fire < 0.1 and thruster.burst <= 0.0:
			thruster.burst = 1.0
			thruster_lit = true
			fx.flash(frame * (thruster.mount - push * 1.5 * thruster.size), Color(1.0, 0.28, 0.12) if fx.hostile(self) else Color(0.25, 0.65, 1.0), 5.0 * thruster.power, 6.0 * thruster.size, 0.25)
		thruster.fire = move_toward(thruster.fire, wanted, (5.0 if wanted > thruster.fire else 7.0) * delta)
		var level := 1.0 - absf(push.y)
		var swing := -steer * signf(lever.x * push.x + lever.z * push.z) * level * NOZZLE_SWING
		thruster.swing = move_toward(thruster.swing, swing, 1.6 * delta)
		all += thruster.fire * thruster.power
		firing += thruster.fire
		if thruster.fire <= 0.0:
			continue
		var way := frame.basis * push.rotated(Vector3.UP, thruster.swing)
		var force := tune.thruster_force * thruster.power * thruster.fire * clampf(1.0 - velocity.dot(way) / tune.thruster_max_speed, 0.0, 1.0)
		# Being high up or low down tips it only a little, or anything with one on its roof would go over on its nose.
		body.apply_force(way * force, frame.basis * (middle + Vector3(lever.x, lever.y * 0.2, lever.z)))
		if not unseen and randf() < thruster.fire * (1.0 + 2.0 * thruster.burst) * delta * 55.0 * thruster.size:
			fx.exhaust_spark(frame * (thruster.mount - push * 1.3 * thruster.size), velocity - way * randf_range(9.0, 17.0), fx.hostile(self))
		# Spray where the exhaust meets water, straight down or skimming over it.
		if water > -INF:
			var nozzle := frame * (thruster.mount - push * 1.2 * thruster.size)
			var out := -way
			var surface := _water_at(nozzle)
			var above := nozzle.y - surface
			var reach := 6.0 * thruster.size
			var meets := Vector3.INF
			if above > 0.0 and out.y < -0.1 and above / -out.y < reach:
				meets = nozzle + out * (above / -out.y)
			elif above > -0.3 and above < 1.5: # skimming
				meets = Vector3(nozzle.x, surface, nozzle.z) + Vector3(out.x, 0, out.z) * 1.5
			if meets != Vector3.INF:
				var blowing := thruster.fire * (1.0 - clampf(nozzle.distance_to(meets) / reach, 0.0, 1.0))
				stir = maxf(stir, blowing)
				if blowing > 0.05:
					blasts.append(Vector4(meets.x, meets.z, blowing, 1.2 * thruster.size))
				if not unseen and models and randf() < blowing * delta * 45.0:
					var along := Vector3(out.x, 0, out.z)
					fx.spray(meets, along.normalized() * randf_range(4.0, 8.0) * (0.5 + along.length()) + Vector3.UP * randf_range(1.0, 3.0), 0.1, randf() < 0.4)
		if map_at != Vector3.INF and models and not unseen:
			var nozzle := frame * (thruster.mount - push * 1.2 * thruster.size)
			var land := map_at.y + RCRiver.ground_here(nozzle.x - map_at.x, nozzle.z - map_at.z)
			var above := nozzle.y - land
			var reach := 6.0 * thruster.size
			var meets := Vector3.INF
			if above > 0.0 and way.y > 0.1 and above / way.y < reach:
				meets = nozzle - way * (above / way.y)
			elif above > -0.3 and above < 1.3: # skimming over it
				meets = Vector3(nozzle.x, land, nozzle.z) - Vector3(way.x, 0, way.z) * 1.5
			if meets != Vector3.INF:
				_blow_on_land(meets, meets.y, thruster.fire * (1.0 - clampf(nozzle.distance_to(meets) / reach, 0.0, 1.0)) * 1.2, 1.1 * thruster.size, delta)
		# Dust where the exhaust meets the ground.
		if not unseen and randf() < thruster.fire * delta * 30.0 * thruster.power:
			_ray.from = frame * (thruster.mount - push * 1.2 * thruster.size)
			_ray.to = _ray.from - way * 4.0
			var hit := state.get_space_state().intersect_ray(_ray)
			if hit:
				fx.dust(hit.position, -way.slide(hit.normal) * 5.0 + RCStage.scatter(2.0).slide(hit.normal), 0.14)
	thrust_effort = all
	if firing > 0.0:
		thrust_size = all / firing
	# In the air, with nothing else to hold it, they keep it level and let it steer.
	if wheels_on_ground > 0 or legs.on_ground > 0 or hovers and hovering:
		return
	var turning := state.angular_velocity
	var twist := frame.basis.y.cross(Vector3.UP) * tune.thruster_upright - Vector3(turning.x, 0, turning.z) * 2.0 * sqrt(tune.thruster_upright)
	twist.y = (-steer * tune.thruster_turn_rate - turning.y) * 2.0
	body.apply_torque(state.inverse_inertia_tensor.inverse() * twist * clampf(0.4 + all, 0.0, 1.0))

# --- Being shot ---

func same_side(other: RCRobot) -> bool:
	return other.team == team

## Takes the robot out of sight: from its guns' sights you'd see little else when looking down.
func set_unseen(on: bool) -> void:
	unseen = on
	_drawn.visible = not on

static var _soft_spot: GradientTexture2D

## A soft dark patch on the ground under it, which fades as it leaves the ground. Its real shadow is the sun's. This is for
## where little of the sky reaches, so it still looks heavy in the shade.
func shade_ground() -> void:
	if not _soft_spot:
		_soft_spot = GradientTexture2D.new()
		_soft_spot.gradient = Gradient.new()
		_soft_spot.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		_soft_spot.gradient.colors = PackedColorArray([Color(0, 0, 0, 0.75), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0)])
		_soft_spot.fill = GradientTexture2D.FILL_RADIAL
		_soft_spot.fill_from = Vector2(0.5, 0.5)
		_soft_spot.fill_to = Vector2(1.0, 0.5)
		_soft_spot.width = 128
		_soft_spot.height = 128
	var patch := Decal.new()
	patch.texture_albedo = _soft_spot
	patch.size = Vector3(_bounds.size.x * 1.35 + 0.5, 4.0, _bounds.size.z * 1.35 + 0.5)
	patch.position = Vector3(_bounds.get_center().x, _bounds.position.y, _bounds.get_center().z)
	patch.upper_fade = 0.5
	patch.lower_fade = 1.0
	patch.cull_mask = 1 # not on robots, which are on RCBuilder.ROBOT_LAYER
	patch.distance_fade_enabled = true
	patch.distance_fade_begin = 90.0
	patch.distance_fade_length = 40.0
	_drawn.add_child(patch)

## The middle of the box it fits in, in the world: middle() is where its weight is.
func box_middle() -> Vector3:
	return at * _bounds.get_center()

## How far it goes from there, in a direction in the world.
func reach(way: Vector3) -> float:
	var half := _bounds.size / 2.0
	return absf(at.basis.x.dot(way)) * half.x + absf(at.basis.y.dot(way)) * half.y + absf(at.basis.z.dot(way)) * half.z

## Where things about it are shown: just over it, whichever way up it is.
func label_place() -> Vector3:
	return box_middle() + Vector3.UP * (reach(Vector3.UP) + 1.0)

## Where you look from through the guns' sights, from the seat: just clear of the top of the robot.
func lookout() -> Vector3:
	var middle_ := _bounds.get_center()
	return Vector3(middle_.x, _bounds.end.y + 0.7, middle_.z) - RCGrid.cell_to_godot(Vector3(design.seat.cell))

## Where a ray first meets the robot: { position, normal, distance, robot, block }, or {}. By the parts' real shapes.
## Solid: only its blocks count, not its wheels, hoverblades and weapons. Still: nor its guns and legs, but everything else does.
func raycast(from: Vector3, dir: Vector3, reach: float, solid := false, still := false) -> Dictionary:
	var to_local := at.affine_inverse()
	var local_from := to_local * from
	var local_dir := to_local.basis * dir
	if not (_bounds if solid or still else _reached).intersects_segment(local_from, local_from + local_dir * reach):
		return {}
	var hit := design.raycast(RCGrid.godot_to_cell(local_from), RCGrid.TO_GODOT.transposed() * local_dir, reach / RCGrid.CELL, solid, not solid) # its own guns still see past its rods
	if hit:
		hit.distance *= RCGrid.CELL
		hit.normal = RCGrid.TO_GODOT * hit.normal
	if not solid and not still:
		var moved := moving.raycast(local_from, local_dir, hit.distance if hit else reach)
		if moved:
			hit = moved
	if not hit:
		return {}
	return { position = from + dir * hit.distance, normal = at.basis * hit.normal, distance = hit.distance, robot = self, block = hit.block }

## The same for a shot at the part a player says it hit. That's believed of a gun or a leg if the shot went anywhere it could have been,
## with nothing else of the robot's in front.
func strike(from: Vector3, dir: Vector3, reach: float, part: Block) -> Dictionary:
	var hit := raycast(from, dir, reach, false, true)
	if part and health.has(part) and RCMovingHits.moves(part.type):
		var to_local := at.affine_inverse()
		var there := moving.through(part, to_local * from, to_local.basis * dir, reach)
		if there.x < (hit.distance if hit else INF):
			var distance := minf(there.y, hit.distance) if hit else there.y
			return { position = from + dir * distance, normal = -dir, distance = distance, robot = self, block = part }
	return hit

## Splash damage: full in the middle, falling to nothing at the edge. Blocks shield what's behind them: each one in the way
## lets only some of it through, so it eats armour layer by layer. The part it struck, if it struck one, takes the direct amount instead:
## a leg's hip can be a long way from its foot. Returns as damage() does.
func blast(where: Vector3, radius: float, amount: float, falloff: float, pass_through: float, by: RCRobot, struck: Block = null, direct := 0.0, tier := 0) -> int:
	if not alive or not _bounds.grow(radius).has_point(at.affine_inverse() * where):
		return -1
	var from := RCGrid.godot_to_cell(at.affine_inverse() * where)
	var reach := radius / RCGrid.CELL
	var hurt := {}
	for block: Block in health:
		var cell := Vector3(block.cell)
		if RCGrid.is_rod(block.type) or block.type == Part.PLATE: # whichever bit of it is nearest
			for c in RCGrid.footprint(block):
				if Vector3(c).distance_to(from) < cell.distance_to(from) and RCGrid.build_mask(block, c) != 0:
					cell = Vector3(c)
		var away := cell.distance_to(from)
		var left := 1.0 - maxf(away - 0.5, 0.0) / reach
		if left <= 0.0:
			continue
		var share := amount * pow(left, falloff)
		var samples := ceili(away * 2.0)
		var last := block.cell
		var i := 1
		while i < samples and share > 1.0:
			var c := Vector3i(from.lerp(cell, float(i) / samples).round())
			if c != block.cell and c != last and (design.blocks.has(c) or block.type != Part.PLATE and design.has_plate(c)):
				share *= pass_through
				last = c
			i += 1
		if share > 1.0:
			hurt[block] = share
	if struck and health.has(struck):
		hurt[struck] = direct
	return damage(hurt, by, 0.0, struck, tier)

## A shot that drills in where it hits: it spends its damage on the part it struck, then on those nearest behind it along
## its path, until it's used up or too far in. What's left then goes on through the rest of the robot. Returns as damage() does.
func pierce(struck: Block, where: Vector3, dir: Vector3, amount: float, reach: float, by: RCRobot, tier := 0) -> int:
	if not alive or not health.has(struck):
		return -1
	var hurt := {}
	var spare := _drill(hurt, struck, where, dir, amount, reach, tier)
	return damage(hurt, by, spare, struck, tier)

const FEWEST := 5 # parts for a surge to be shared between, if there are that many

## An SMG's shot or a tesla blade's bite. Some of it (held) drills in, and the rest surges out through the parts joined to the one it
## struck, up to that many parts away and less the further it gets. Not into the pilot seat. Returns as damage() does.
func surge(struck: Block, where: Vector3, dir: Vector3, amount: float, held: float, reach: float, far: int, by: RCRobot, tier := 0) -> int:
	if not alive or not health.has(struck):
		return -1
	var hurt := {}
	var spare := _drill(hurt, struck, where, dir, amount * held, reach, tier)
	if _is_shielded(struck): # it keeps it all off what's round it, or what holds the plate on would go first
		return damage(hurt, by, 0.0, struck, tier)
	var shares := {}
	var whole := 0.0
	var seen := { struck: true }
	var ring := [struck]
	var i := 0
	while ring and (i < far or shares.size() < FEWEST): # a gun only holds on to one block, which shouldn't get the lot
		ring = design.next_to(ring, seen)
		for block: Block in ring:
			if block.type != Part.PILOT:
				shares[block] = maxf(1.0 - float(i) / far, 0.5 / far)
				whole += shares[block]
		i += 1
	if not shares:
		spare += amount * (1.0 - held)
	for block: Block in shares:
		hurt[block] = hurt.get(block, 0.0) + amount * (1.0 - held) * shares[block] / whole
	return damage(hurt, by, spare, struck, tier)

## Shows one, from the part it struck. Red if it's from an enemy.
func show_surge(struck: Block, far: int, hostile: bool) -> void:
	if not models or unseen:
		return
	var threads := RCSurge.over(design, struck, far, hostile)
	if threads:
		_drawn.add_child(threads)

# Spends damage straight in from where a shot struck. Returns what's left of it.
func _drill(hurt: Dictionary, struck: Block, where: Vector3, dir: Vector3, amount: float, reach: float, tier: int) -> float:
	var from := RCGrid.godot_to_cell(at.affine_inverse() * where)
	var way := (RCGrid.TO_GODOT.transposed() * (at.basis.inverse() * dir)).normalized()
	var order := []
	for block: Block in health:
		var off := Vector3(block.cell) - from
		var deep := off.dot(way)
		var aside := (off - way * deep).length()
		var far := absf(deep) + 2.0 * aside # half as far sideways as it goes in
		if block != struck and deep > -0.5 and far <= reach / RCGrid.CELL:
			order.append([far, block])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	order.push_front([0.0, struck])
	for next: Array in order:
		if amount <= 0.0:
			break
		hurt[next[1]] = minf(amount, _takes(next[1], tier))
		if _is_shielded(next[1]):
			return 0.0
		amount -= hurt[next[1]]
	return amount

# Whether it's an electroplate with any of its shield left. That stops a whole shot, however hard: what's over is lost, and doesn't reach the plate.
func _is_shielded(block: Block) -> bool:
	return shields.get(block, 0.0) > 0.0

# How much of a gun's damage a part can take, going by the gun's tier: only electroplates care which that is.
func _takes(block: Block, tier: int) -> float:
	return (shields[block] if _is_shielded(block) else health[block]) * RCElectroplate.toughness(block, tier)

# Nothing's wasted: whatever's more than a part had left goes on to those joined to it, shared out evenly, then to those joined to
# them, and so on through the whole robot until it's used up. The pilot seat only gets what nothing else could take.
func _route(hurt: Dictionary, spare: float, tier: int) -> void:
	var ring := []
	var seen := {}
	for block: Block in hurt.keys():
		var most := _takes(block, tier)
		if _is_shielded(block):
			hurt[block] = minf(hurt[block], most)
		elif hurt[block] >= most:
			spare += hurt[block] - most
			hurt[block] = most
			ring.append(block)
			seen[block] = true
	if seen.has(design.seat): # that's the end of it anyway
		return
	while spare > 0.5 and ring:
		ring = design.next_to(ring, seen)
		var takers := ring.filter(func(b: Block) -> bool: return b.type != Part.PILOT and health.has(b))
		takers.sort_custom(func(a: Block, b: Block) -> bool: return _takes(a, tier) - hurt.get(a, 0.0) < _takes(b, tier) - hurt.get(b, 0.0))
		for i in takers.size(): # the weakest first, so what they can't take goes to the others
			var block: Block = takers[i]
			var given := minf(_takes(block, tier) - hurt.get(block, 0.0), spare / (takers.size() - i))
			hurt[block] = hurt.get(block, 0.0) + given
			spare -= given
	if spare > 0.5 and health.has(design.seat):
		hurt[design.seat] = hurt.get(design.seat, 0.0) + spare

## Hurts parts (Block -> how much). By is whose shot it was: it can't hurt its own team, and anything over what those parts have
## left, or spare, goes on through the rest of the robot. An electroplate's shield goes before the plate does. Struck is the part it hit, if
## it was one: that's what says whether it hit a shield. Tier is the gun's, for electroplates (RCElectroplate.toughness). Returns how many that destroyed, or -1 if it hit nothing.
func damage(hurt: Dictionary, by: RCRobot = null, spare := 0.0, struck: Block = null, tier := 0) -> int:
	if not hurts or not alive or hurt.is_empty() or by and same_side(by):
		return -1
	if by:
		hurt_by = by.number
		hurt_with = by.using
		wounded.emit()
		_route(hurt, spare, tier)
	for block: Block in hurt:
		if block.type == Part.PLATE:
			hurt[block] = (shields[block] if _is_shielded(block) else health[block]) if hurt[block] >= _takes(block, tier) * 0.999999 else hurt[block] / RCElectroplate.toughness(block, tier)
	var dead: Array[Block] = []
	var taken := 0.0
	var soaked := 0.0 # by shields
	var on_shield := false
	var worst: Block
	for block: Block in hurt:
		taken += minf(hurt[block], health[block])
		if not worst or hurt[block] > hurt[worst]:
			worst = block
		if shields.has(block):
			var held := minf(hurt[block], shields[block])
			shields[block] -= held
			_resting[block] = RCElectroplate.PAUSE
			soaked += held
			if block == struck:
				on_shield = held >= hurt[block] * 0.5
		health[block] -= hurt[block]
		changed[block] = true
		_show_wear(block)
		if health[block] <= 0.0:
			dead.append(block)
	if by and by.guns:
		by.guns.shielded = by.guns.shielded or (on_shield if struck else soaked > taken * 0.5)
		by.guns.dealt.emit(self, taken, RCGrid.cell_to_godot(Vector3(worst.cell)))
	wake()
	_count_health()
	if dead.is_empty():
		return 0
	if dead.any(func(b: Block) -> bool: return b.type == Part.PILOT):
		_die()
		return dead.size()
	for block in dead:
		_break(block)
	# Anything no longer connected to the pilot falls apart.
	for block in design.cut_off(dead):
		_break(block)
	if design.is_bare(): # a pilot with nothing left round them is done for
		_die()
		return dead.size()
	_count_health()
	_damaged = true
	return dead.size()

## A shot's push.
func push(impulse: Vector3, offset: Vector3) -> void:
	if led:
		shoved.emit(impulse, offset)
	else:
		body.apply_impulse(impulse, offset)

func _break(block: Block) -> void:
	var where := at * RCGrid.cell_to_godot(Vector3(block.cell))
	fx.debris(where, block.paint(), 8, 4.0)
	fx.sparks(where, Vector3.UP, Color(1.0, 0.55, 0.15), 8, 6.0, 90.0)
	design.remove(block.cell)
	health.erase(block)
	shields.erase(block)
	changed[block] = true
	_altered[block] = true
	_lost.append(block)

# Has it drawn as damaged as it is.
func _show_wear(block: Block) -> void:
	if models:
		var whole := whole_shield(block)
		models.wear(block, own_health(block) / (block.health - whole), 1.0 - shields[block] / whole if whole else 0.0)

# --- Electroplates' shields ---

static func whole_shield(block: Block) -> float:
	return block.health * RCElectroplate.shield_share(block.tier) if block.type == Part.PLATE else 0.0

## What a part has left without its shield.
func own_health(block: Block) -> float:
	return health[block] - shields.get(block, 0.0)

## Every physics step, everywhere: shields that aren't whole charge up, once they've been left alone for a bit. The server says how they are whenever they're hit.
func charge(delta: float) -> void:
	_until_charge -= delta
	if _until_charge > 0.0 or not shields or not alive:
		return
	const EVERY := 0.1
	_until_charge += EVERY
	var any := false
	for block: Block in shields:
		var whole := whole_shield(block)
		if _resting.has(block):
			_resting[block] -= EVERY
			if _resting[block] <= 0.0:
				_resting.erase(block)
			continue
		if shields[block] >= whole:
			continue
		var more := minf(whole / RCElectroplate.CHARGE * EVERY, whole - shields[block])
		shields[block] += more
		health[block] += more
		if whole - shields[block] < 0.01: # told once it's done, in case they've drifted apart
			health[block] += whole - shields[block]
			shields[block] = whole
			if hurts:
				changed[block] = true
		_show_wear(block)
		any = true
	if any:
		_count_health()

# --- Being healed ---

func _count_health() -> void:
	var left := 0.0
	var guarded := 0.0
	for block: Block in health:
		left += health[block]
		guarded += shields.get(block, 0.0)
	_health_share = 1.0 if _lost.is_empty() and left >= _full_health - 0.5 else clampf(left / _full_health, 0.0, 0.999)
	var whole := _full_health - _full_shields
	_sound = 1.0 if _lost.is_empty() and left - guarded >= whole - 0.5 else clampf((left - guarded) / whole, 0.0, 0.999)

## How much of the robot there is, 0 to 1, counting the parts it has lost.
func wholeness() -> float:
	return _health_share

## The same without shields, which charge up by themselves: at 1, there's nothing for anyone to heal.
func soundness() -> float:
	return _sound

## The health it was built with.
func full_health() -> float:
	return _full_health

## And that without its shields, which is all that can be healed.
func sound_health() -> float:
	return _full_health - _full_shields

## Mends what's damaged, then grows lost parts back one at a time, working outwards from the pilot seat. Each takes as much
## healing as it has health, not counting shields: those only charge, from nothing on a plate that's grown back. Returns where parts grew back.
func heal(amount: float) -> Array[Vector3]:
	var grown: Array[Vector3] = []
	mended.clear()
	if not hurts or not alive or _sound >= 1.0:
		_nano = 0.0
		return grown
	_nano += amount
	for block: Block in health:
		if _nano <= 0.0:
			break
		var needs: float = block.health - whole_shield(block) - own_health(block)
		var given := minf(needs, _nano)
		if needs > 0.0 and needs <= _nano:
			mended.append(RCGrid.cell_to_godot(Vector3(block.cell)))
		health[block] += given
		if given > 0.0:
			changed[block] = true
			_show_wear(block)
		_nano -= given
	if _nano > 0.0:
		_sort_lost()
	while _nano > 0.0 and _lost:
		var next := _lost.find_custom(design.would_hold)
		if next < 0:
			_nano = 0.0
			break
		var block := _lost[next]
		var cost: float = block.health - whole_shield(block)
		if _nano < cost:
			break
		_nano -= cost
		_lost.remove_at(next)
		grown.append(_grow(block, cost))
	_count_health()
	if grown:
		_damaged = true # so it's put together again
		wake()
	return grown

func _grow(block: Block, left: float, shield := 0.0) -> Vector3:
	design.add(block)
	health[block] = left + shield
	if block.type == Part.PLATE:
		shields[block] = shield
	_show_wear(block)
	changed[block] = true
	_altered[block] = true
	_new_legs = _new_legs or block.type == Part.LEG
	var where := at * RCGrid.cell_to_godot(Vector3(block.cell))
	fx.sparks(where, Vector3.UP, RCNano.RED if fx.hostile(self) else RCNano.BLUE, 6, 4.0, 180.0)
	return where

# --- Told by the server ---

# How a part is, to send: what health it has left, rounded up. For an electroplate it's how much of the plate there is, then of its shield, out of 255 each.
func _sum_up(block: Block) -> int:
	if not health.has(block):
		return 0
	if block.type != Part.PLATE:
		return clampi(ceili(health[block]), 0, 65535)
	var whole := whole_shield(block)
	return clampi(ceili(own_health(block) / (block.health - whole) * 255.0), 1, 255) << 8 | clampi(ceili(shields[block] / whole * 255.0), 0, 255)

## What has happened to its parts since this was last asked, to send: each one's place in parts, and how it is (_sum_up).
func take_changes() -> PackedInt32Array:
	var list := PackedInt32Array()
	for block: Block in changed:
		list.append(parts.find(block) << 16 | _sum_up(block))
	changed.clear()
	return list

## The same for everything that isn't as it was built, for someone who has only just arrived.
func all_changes() -> PackedInt32Array:
	var list := PackedInt32Array()
	for i in parts.size():
		var left: float = health.get(parts[i], 0.0)
		if left < parts[i].health:
			list.append(i << 16 | _sum_up(parts[i]))
	return list

## Does what the server said. Returns where parts grew back; mended is as after heal().
func hear_changes(list: PackedInt32Array) -> Array[Vector3]:
	var grown: Array[Vector3] = []
	mended.clear()
	if not alive:
		return grown
	for change in list:
		if change < 0 or change >> 16 >= parts.size():
			continue
		var block := parts[change >> 16]
		var left := float(change & 65535)
		var shield := 0.0
		if block.type == Part.PLATE:
			var whole := whole_shield(block)
			shield = whole * (change & 255) / 255.0
			left = (block.health - whole) * (change >> 8 & 255) / 255.0
		var most := block.health - whole_shield(block)
		if left <= 0.0:
			if health.has(block):
				_break(block)
				_damaged = true
		elif health.has(block):
			if own_health(block) < left - 0.01 and left >= most:
				mended.append(RCGrid.cell_to_godot(Vector3(block.cell)))
			health[block] = minf(left, most) + shield # it was rounded up
			if shields.has(block):
				if shield < shields[block] - 0.01:
					_resting[block] = RCElectroplate.PAUSE
				shields[block] = shield
			_show_wear(block)
		else:
			_lost.erase(block)
			grown.append(_grow(block, minf(left, most), shield))
			_damaged = true
	changed.clear()
	_count_health()
	return grown

## It's gone, the server says.
func hear_destroyed() -> void:
	if alive:
		_die()

## Where the parts within reach of somewhere on the robot are, leaving out those boxed in on every side.
func parts_near(spot: Vector3, reach: float) -> Array[Vector3]:
	var near: Array[Vector3] = []
	var middle_cell := RCGrid.godot_to_cell(spot)
	for block: Block in health:
		if Vector3(block.cell).distance_to(middle_cell) <= reach / RCGrid.CELL:
			for way: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
				if not design.blocks.has(block.cell + way):
					near.append(RCGrid.cell_to_godot(Vector3(block.cell)))
					break
	return near

## The part that heal() is mending, on the robot: a damaged one, or where the next will grow back. Any part if it's whole.
func sore_spot() -> Vector3:
	for block: Block in health:
		if own_health(block) < block.health - whole_shield(block) - 0.01:
			return RCGrid.cell_to_godot(Vector3(block.cell))
	if _lost:
		_sort_lost()
		return RCGrid.cell_to_godot(Vector3(_lost[maxi(_lost.find_custom(design.would_hold), 0)].cell))
	return RCGrid.cell_to_godot(Vector3(health.keys().pick_random().cell))

# In the order they grow back: outward from the seat.
func _sort_lost() -> void:
	var seat := Vector3(design.seat.cell)
	_lost.sort_custom(func(a: Block, b: Block) -> bool: return Vector3(a.cell).distance_squared_to(seat) < Vector3(b.cell).distance_squared_to(seat))

func _die() -> void:
	alive = false
	fx.explosion(middle(), 5.0, Color(1.0, 0.45, 0.1))
	for block: Block in design.blocks.values():
		fx.debris(at * RCGrid.cell_to_godot(Vector3(block.cell)), block.paint(), 3, 8.0)
	destroyed.emit()

## Those of some wheels, legs and so on whose parts are still there, in the order the robot is drawn in.
func _still_on(parts: Array) -> Array:
	var by_block := {}
	for part: Variant in parts:
		by_block[part.block] = part
	var list := []
	if by_block:
		for block: Block in design.blocks.values():
			if by_block.has(block):
				list.append(by_block[block])
	return list

func _mend() -> void:
	_damaged = false
	var near := _altered.keys()
	wheels.assign(_still_on(_every[0]))
	hovers.assign(_still_on(_every[1]))
	legs.legs.assign(_still_on(_every[2]))
	thrusters.assign(_still_on(_every[3]))
	weapons.assign(_still_on(_every[4]))
	blades.assign(_still_on(_every[5]))
	for weapon in weapons: # what was in a gun's way may be gone
		if near.any(func(b: Block) -> bool: return b == weapon.block or b.cell.distance_squared_to(weapon.block.cell) < pow(RCAimLimits.FAR + (3.0 if b.type in PLAIN else 9.0), 2)):
			weapon.limits = RCAimLimits.of(design, weapon.block)
	_build_body()
	_arrange()
	if _new_legs:
		_new_legs = false
		legs.reset(body.transform)

# --- Weapons ---

const ARC_SPARE := 0.017 # radians
const SWIVEL_EASE := 30.0 # how sharply a gun settles on its target

## Whether a weapon could be turned to a point.
func can_aim(weapon: Weapon, target: Vector3) -> bool:
	var local := (at.basis * weapon.root.basis).inverse() * (target - (at * gun(weapon)).origin)
	var wanted := atan2(local.y, Vector2(local.x, local.z).length())
	var limit := RCAimLimits.at(weapon.limits, atan2(local.x, local.z))
	return wanted >= limit.x - ARC_SPARE and wanted <= limit.y + ARC_SPARE

## Turns a weapon towards a point, as far as its arc and as fast as its swivel speed let it. It turns on the robot, so the
## robot turning under it costs it time too.
func aim(weapon: Weapon, target: Vector3, delta: float) -> void:
	_turn_to(weapon, at.affine_inverse() * target, 1.0 - exp(-SWIVEL_EASE * delta), deg_to_rad(_swivel(weapon.block.type)) * delta)

## The same for several at once.
func aim_all(list: Array[Weapon], target: Vector3, delta: float) -> void:
	if not list:
		return
	var there := at.affine_inverse() * target
	var ease_by := 1.0 - exp(-SWIVEL_EASE * delta)
	var most := deg_to_rad(_swivel(list[0].block.type)) * delta # a robot only has one kind
	for weapon in list:
		_turn_to(weapon, there, ease_by, most)

func _turn_to(weapon: Weapon, there: Vector3, ease_by: float, most: float) -> void:
	var local := weapon.level * (there - gun(weapon).origin)
	if local.length_squared() < 0.0001:
		return
	var bearing := atan2(local.x, local.z)
	var wanted := atan2(local.y, Vector2(local.x, local.z).length())
	var limit := RCAimLimits.at(weapon.limits, bearing)
	weapon.in_arc = wanted >= limit.x - ARC_SPARE and wanted <= limit.y + ARC_SPARE
	weapon.yaw = wrapf(weapon.yaw + clampf(angle_difference(weapon.yaw, bearing) * ease_by, -most, most), -PI, PI)
	weapon.pitch += clampf((clampf(wanted, limit.x, limit.y) - weapon.pitch) * ease_by, -most, most)
	limit = RCAimLimits.at(weapon.limits, weapon.yaw) # on its way round it lifts over what it passes
	weapon.pitch = clampf(weapon.pitch, limit.x, limit.y)

func _swivel(type: int) -> float:
	match type:
		Part.LASER: return tune.laser_swivel
		Part.PLASMA: return tune.plasma_swivel
		Part.RAIL: return tune.rail_swivel
	return tune.nano_swivel

## Where a weapon's gun is on the robot: its hinge, with +Z down the barrel.
func gun(weapon: Weapon) -> Transform3D:
	var turned := Transform3D(Basis(Vector3.UP, weapon.yaw), RCModels.FLOOR)
	var hinge: Vector3 = weapon.info.hinge
	if not weapon.info.base_turns:
		turned.origin += hinge
		hinge = Vector3.ZERO
	return weapon.root * turned * Transform3D(Basis(Vector3.RIGHT, -weapon.pitch), hinge)

func _draw_weapons() -> void:
	if not weapons or not models:
		return
	var type := weapons[0].block.type
	if not RCDesign.MIX_WEAPONS and weapons.all(func(w: Weapon) -> bool: return is_same(w.info, weapons[0].info)): # they all look the same, so there's nothing to look up for each
		var pieces: Array = RCTiers.pieces(weapons[0].block.kind)
		var healing := type == Part.NANO
		var guns_drawn := models.multi(weapons[0].info.body if healing else pieces[1]).get_rid()
		var fans := models.multi(weapons[0].info.fan).get_rid() if healing else RID()
		var fan := Transform3D(Basis(Vector3.BACK, turbine), RCModels.FAN * weapons[0].info.get("size", 1.0))
		var bases := models.multi(pieces[0]).get_rid()
		var hinge: Vector3 = weapons[0].info.hinge
		for i in weapons.size():
			var weapon := weapons[i]
			var turned := weapon.root * Transform3D(Basis(Vector3.UP, weapon.yaw), RCModels.FLOOR)
			RenderingServer.multimesh_instance_set_transform(bases, i, turned)
			var barrel := turned * Transform3D(Basis(Vector3.RIGHT, -weapon.pitch), hinge)
			RenderingServer.multimesh_instance_set_transform(guns_drawn, i, barrel)
			if healing:
				RenderingServer.multimesh_instance_set_transform(fans, i, barrel * fan)
		return
	var drawn := {} # model -> how many so far
	for weapon in weapons:
		var pieces: Array = RCTiers.pieces(weapon.block.kind)
		var healing := weapon.block.type == Part.NANO
		var model: String = weapon.info.body if healing else pieces[1]
		var i: int = drawn.get(model, 0)
		drawn[model] = i + 1
		models.multi(model).set_instance_transform(i, gun(weapon))
		if healing:
			models.multi(weapon.info.fan).set_instance_transform(i, gun(weapon) * Transform3D(Basis(Vector3.BACK, turbine), RCModels.FAN * weapon.info.size))
		var base: int = drawn.get(pieces[0], 0)
		drawn[pieces[0]] = base + 1
		if weapon.info.base_turns:
			models.multi(pieces[0]).set_instance_transform(base, weapon.root * Transform3D(Basis(Vector3.UP, weapon.yaw), RCModels.FLOOR))

# --- Drawing (every frame; the physics runs 120 times a second) ---

## Moves what's drawn to where the robot is now.
func draw(delta: float) -> void:
	if models and models.hostile != fx.hostile(self):
		models.set_hostile(fx.hostile(self))
	if models:
		models.detail = 1.0 if fx.is_close(self) else 0.25 # yours is the one you see up close
	var mended_now := _damaged
	if _damaged:
		_mend()
	if models:
		models.show_wear()
	if led or not body.freeze:
		_draw(delta, mended_now)

func _draw(delta: float, at_once := false) -> void:
	at = _previous.interpolate_with(_current, Engine.get_physics_interpolation_fraction())
	if not models:
		return
	_drawn.transform = at
	gap = 0.0 if at_once else _find_gap() # losing parts puts what's left back at rest, so it's all moved again
	if gap < HIDDEN_GAP: # its feet stay where they are on the ground as it moves, so they can't wait
		legs.draw(models, at, Engine.get_physics_interpolation_fraction())
	_undrawn += delta
	if _undrawn < gap:
		return
	delta = _undrawn
	_undrawn = 0.0
	if gap >= HIDDEN_GAP:
		legs.draw(models, at, Engine.get_physics_interpolation_fraction())
	_drawn_steer = lerpf(_drawn_steer, steer, 1.0 - exp(-40.0 * delta))
	_draw_wheels(delta)
	_draw_hovers(delta)
	_draw_thrusters(delta)

## How long its small parts can go without being moved before anyone could tell. Yours never waits.
func _find_gap() -> float:
	var camera := body.get_viewport().get_camera_3d()
	if fx.is_close(self) or not camera:
		return 0.0
	var to := middle() - camera.global_position
	var ahead := -to.dot(camera.global_basis.z)
	var aside := sqrt(maxf(to.length_squared() - ahead * ahead, 0.0))
	var view := camera.get_viewport().get_visible_rect().size
	var wide := tan(deg_to_rad(camera.fov) / 2.0)
	if aside > maxf(ahead, 0.0) * wide * view.length() / view.y + extent * 2.0:
		return HIDDEN_GAP
	return FAR_GAP if ahead * wide > FAR * 0.56 else 0.0 # 0.56 is that at the usual zoom

func _draw_wheels(delta: float) -> void:
	if not wheels:
		return
	var drawn := {} # how many of each size so far, and its pieces: they're drawn size by size
	var middle := at * centre()
	var speed := body.linear_velocity
	var turning := body.angular_velocity
	var most_steer := -deg_to_rad(tune.max_steer_angle) * _drawn_steer
	for wheel in wheels:
		var size := wheel.size
		if not drawn.has(size):
			drawn[size] = [0, size.pieces.map(func(piece: String) -> RID: return models.multi(piece).get_rid())]
		var i: int = drawn[size][0]
		var multis: Array = drawn[size][1]
		drawn[size][0] += 1
		# Eases towards the suspension instead of snapping, but never sinks more than a little into the ground.
		if wheel.grounded:
			wheel.visual_drop = minf(lerpf(wheel.visual_drop, wheel.drop, minf(delta * FOLLOW_SPEED, 1.0)), wheel.drop + VISUAL_SINK)
		else:
			wheel.visual_drop = lerpf(wheel.visual_drop, wheel.drop, minf(delta * DROOP_SPEED, 1.0))
		var steered := Basis(Vector3.UP, most_steer * wheel.steer_factor)
		# Each rolls at its own speed: the outside ones faster in a turn, and opposite ways turning on the spot.
		var moving := speed + turning.cross(at * wheel.mount - middle)
		wheel.spin = fmod(wheel.spin + moving.dot(at.basis * steered.z) * delta / size.radius, TAU)
		if wet > 0.02 and not wheel.grounded: # paddling
			wheel.spin = fmod(wheel.spin + _paddling * 9.0 * delta, TAU)
		var turned := steered * Basis(Vector3.RIGHT, wheel.spin * wheel.side)
		# The plate stays on its block and the knuckle rides with the wheel; the arms swing between them, and the spring
		# squeezes and stretches.
		var root := wheel.root
		RenderingServer.multimesh_instance_set_transform(multis[0], i, root * Transform3D(turned, Vector3(0, -wheel.visual_drop, 0)))
		var places := size.pose(wheel.visual_drop)
		for k in places.size():
			RenderingServer.multimesh_instance_set_transform(multis[k + 1], i, root * places[k])

func _draw_thrusters(delta: float) -> void:
	if not thrusters:
		return
	var drawn := {} # how many of each kind so far: they're drawn kind by kind, but their flames all together
	var flames := models.multi("ThrusterFlame").get_rid()
	var ease_by := 1.0 - exp(-18.0 * delta)
	var open_by := 1.0 - exp(-FIN_SPEED * delta)
	var moving := at.basis.inverse() * body.linear_velocity
	var hottest := 0.0
	var middle := Vector3.ZERO
	var all := 0.0
	for i in thrusters.size():
		var thruster := thrusters[i]
		thruster.shown = lerpf(thruster.shown, thruster.fire, ease_by)
		thruster.shown_swing = lerpf(thruster.shown_swing, thruster.swing, ease_by)
		hottest = maxf(hottest, thruster.shown)
		thruster.burst = maxf(thruster.burst - delta / 0.4, 0.0)
		middle += (thruster.mount - thruster.push * 1.9 * thruster.size) * thruster.shown * thruster.power
		all += thruster.shown * thruster.power
		var nozzle := thruster.root * Transform3D(Basis(thruster.root.basis.inverse() * Vector3.UP, thruster.shown_swing), thruster.info.nozzle)
		var place: int = drawn.get(thruster.info.model, 0)
		drawn[thruster.info.model] = place + 1
		models.multi(thruster.info.model).set_instance_transform(place, nozzle)
		RenderingServer.multimesh_instance_set_transform(flames, i, nozzle.translated_local(Vector3(0, 0, -0.03)).scaled_local(thruster.info.flame))
		RenderingServer.multimesh_instance_set_custom_data(flames, i, Color(thruster.shown, fposmod(i * 0.618, 1.0), thruster.burst * thruster.burst, 0))
		# Its fins open as the robot speeds up the way it pushes, and crack open a little as it lights.
		thruster.open = lerpf(thruster.open, clampf(moving.dot(thruster.push) / tune.thruster_max_speed + FIN_KICK * thruster.fire, 0.0, 1.0), open_by)
		var fins := models.multi(thruster.info.fin).get_rid()
		for k in RCModels.FINS:
			RenderingServer.multimesh_instance_set_transform(fins, place * RCModels.FINS + k, thruster.root * RCModels.fin(thruster.info, k, thruster.open))
	models.nozzle_glow.emission_energy_multiplier = lerpf(0.5, 1.5, hottest) * RCModels.LIGHTS
	if not _fire_light:
		_fire_light = OmniLight3D.new()
		_fire_light.omni_range = 7.0
		_fire_light.light_specular = 0.4
		_drawn.add_child(_fire_light)
	_fire_light.visible = all > 0.02
	if _fire_light.visible:
		_fire_light.position = middle / all
		_fire_light.light_color = Color(1.0, 0.34, 0.16) if models.hostile else Color(0.30, 0.62, 1.0)
		_fire_light.light_energy = 2.6 * minf(sqrt(all), 2.0) * randf_range(0.88, 1.0)

func _draw_hovers(delta: float) -> void:
	if not hovers:
		return
	models.hover_glow.emission_energy_multiplier = lerpf(0.6, 1.4, hover_effort) * RCModels.LIGHTS
	models.hover_plasma.set_shader_parameter("strength", lerpf(0.5, 1.8, hover_effort))
	var drawn := {} # rotor -> how many so far: they're in the order of the design (RCModels.draw)
	_fan_spin = fmod(_fan_spin + FAN_SPEED * delta, TAU)
	# The rotors lean into the direction of travel, fully at 60% of top speed.
	var travel := at.basis.inverse() * body.linear_velocity
	var full_lean_at := tune.hover_accel / tune.hover_drag * 0.6
	for i in hovers.size():
		var hover := hovers[i]
		var flat := hover.root.basis.inverse() * travel
		flat.y = 0.0
		var lean := Basis()
		if flat.length() > 0.001:
			lean = Basis(Vector3.UP.cross(flat).normalized(), deg_to_rad(30.0) * minf(flat.length() / full_lean_at, 1.0))
		var way := -1.0
		for rotor: String in RCTiers.pieces(hover.block.kind).slice(1):
			var which: int = drawn.get(rotor, 0)
			drawn[rotor] = which + 1
			models.multi(rotor).set_instance_transform(which, hover.root * Transform3D(lean * Basis(Vector3.UP, way * _fan_spin), RCModels.rest(hover.block.kind, rotor)))
			way = -way
