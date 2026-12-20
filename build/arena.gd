class_name RCArena
extends Node3D
## The test area: RC26's test ground (RCArena::BuildGarage), with ramps, crates, target robots and a shooting range.
## Made the first time it's needed, well away from the hangar; its robots and crates are fresh on every visit.
## Positions here are in RC26's cm from its spawn point: x forward, y right, z up.

const Part = RCGrid.Part
const PLACE := Vector3(1000, 0, 0)
const RESPAWN := 4.0 # seconds
const GROUND := AABB(Vector3(-65, -1, -70), Vector3(130, 1, 150)) # metres
const MARKING := Color(0.9, 0.55, 0.08)
const RAMP := Color(0.11, 0.15, 0.22)
const RANGE := Vector3(-6000, 4400, 0)

class Target:
	var design: RCDesign
	var place: Transform3D
	var throttle := 0.0 # the moving one drives itself, turning back every few seconds
	var flip := 1.0
	var age := 0.0
	var robot: RCRobot
	var wait := 0.0

var drive: RCDrive
var fx := RCEffects.new()
var targets: Array[Target] = []
var _crates: Array[RigidBody3D] = []
var _ray := PhysicsRayQueryParameters3D.new()
var _solid := StaticBody3D.new()
var _crate_look: BoxMesh

func _ready() -> void:
	position = PLACE
	_ray.collision_mask = RCRobot.WORLD_LAYER
	add_child(fx)
	_solid.collision_layer = RCRobot.WORLD_LAYER
	_solid.collision_mask = 0
	_solid.physics_material_override = PhysicsMaterial.new()
	_solid.physics_material_override.friction = 0.7
	add_child(_solid)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 80.0
	sun.directional_shadow_split_1 = 0.25
	add_child(sun)

	var floor_look := ShaderMaterial.new()
	floor_look.shader = preload("res://build/arena_floor.gdshader")
	_place_box(Transform3D(Basis(), GROUND.get_center()), GROUND.size, floor_look)
	for axis in [0, 2]: # a low wall round the edge, with an invisible one above it
		for end in 2:
			var wall := GROUND
			wall.position.y = -1.0
			wall.size.y = 3.0
			wall.position[axis] = GROUND.end[axis] if end else GROUND.position[axis] - 1.0
			wall.size[axis] = 1.0
			_place_box(Transform3D(Basis(), wall.get_center()), wall.size, RCModels.lit(Color(0.07, 0.08, 0.10), 0.0, 0.8))
			wall.size.y = 40.0
			RCRobot.add_box(_solid, wall)

	# A jump ahead, bumps behind, a side slope, and crates to push.
	box(Vector3(1800, 0, 110), Vector3(1000, 600, 40), RAMP, 15.0)
	for i in 6:
		box(Vector3(-1000 - i * 220, 0, 0), Vector3(60, 800, 30), RAMP)
	box(Vector3(0, 2200, 60), Vector3(1600, 1200, 40), RAMP, 0.0, -12.0)
	_crate_look = BoxMesh.new()
	_crate_look.size = Vector3.ONE * 0.8
	_crate_look.material = RCModels.lit(Color(0.30, 0.13, 0.035), 0.0, 0.8)

	_target(Vector3(2600, -1000, 0), 180, _wall_bot())
	_target(Vector3(3000, 1000, 0), 0, _tower())
	_target(Vector3(1500, 1200, 0), 0, _hover_drone())
	_target(Vector3(4600, -200, 0), 180, _heavy_tank())
	_target(Vector3(4600, 2600, 0), 0, _fortress())
	_target(Vector3(-3200, 2200, 0), 0, _heavy_hover())
	# One drives back and forth along its strip.
	var moving := _target(Vector3(-3000, -5000, 0), 0, _wall_bot())
	moving.throttle = 0.6
	moving.flip = 3.0
	box(Vector3(-3000, -5000, 0.5), Vector3(5000, 700, 1), MARKING * 0.35)

	# The range: a firing line, then a post every 20 m.
	box(RANGE + Vector3(0, 0, 0.5), Vector3(30, 1200, 1), MARKING)
	_label(RANGE + Vector3(0, 0, 160), "FIRING LINE")
	for i in range(1, 6):
		var post := RANGE + Vector3(i * 2000, 0, 0)
		box(post + Vector3(0, 0, 0.5), Vector3(10, 1200, 1), MARKING * 0.6)
		_label(post + Vector3(0, 0, 480), "%d m" % (i * 20))
		_target(post, 180, _range_post())

static func to_metres(rc26: Vector3) -> Vector3:
	return RCGrid.TO_GODOT * rc26 / 100.0

## A solid block. Pitch tips its front up, roll tips its right side down.
func box(middle: Vector3, size: Vector3, color: Color, pitch := 0.0, roll := 0.0) -> void:
	var turned := Basis(Vector3.RIGHT, deg_to_rad(-pitch)) * Basis(Vector3.BACK, deg_to_rad(roll))
	_place_box(Transform3D(turned, to_metres(middle)), to_metres(size).abs(), RCModels.lit(color, 0.0, 0.8), size.z > 2.0)

func _place_box(at: Transform3D, size: Vector3, material: Material, solid := true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		RCRobot.add_shape(_solid, shape, at)

func _label(where: Vector3, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.007
	label.modulate = MARKING.linear_to_srgb()
	label.position = to_metres(where)
	label.rotation_degrees.y = 180 # read from the firing line
	add_child(label)

# --- Visits ---

func _target(where: Vector3, yaw: float, design: RCDesign) -> Target:
	var target := Target.new()
	target.design = design
	target.place = Transform3D(Basis(Vector3.UP, deg_to_rad(-yaw)), PLACE + to_metres(where) + Vector3(0, 0.05, 0))
	targets.append(target)
	return target

func open() -> void:
	show()
	for target in targets:
		_spawn(target)
	for i in 6:
		var crate := RigidBody3D.new()
		crate.mass = 30.0
		crate.collision_layer = RCRobot.WORLD_LAYER
		crate.collision_mask = RCRobot.WORLD_LAYER | RCRobot.ROBOT_LAYER
		RCRobot.add_box(crate, AABB(Vector3.ONE * -0.4, Vector3.ONE * 0.8))
		var look := MeshInstance3D.new()
		look.mesh = _crate_look
		crate.add_child(look)
		crate.position = to_metres(Vector3(900, -600 + i * 120, 41))
		add_child(crate)
		_crates.append(crate)

func close() -> void:
	hide()
	fx.clear()
	for target in targets:
		if target.robot:
			target.robot.free()
			target.robot = null
	for crate in _crates:
		crate.free()
	_crates.clear()

func _spawn(target: Target) -> void:
	var design := RCDesign.new()
	for block: RCGrid.Block in target.design.blocks.values():
		if block.type == Part.PILOT:
			continue
		design.add(block)
	target.robot = RCRobot.new(design, drive, fx)
	target.robot.name = "Target"
	add_child(target.robot)
	target.robot.global_transform = Transform3D()
	target.robot.teleport(target.place)
	target.age = 0.0
	target.robot.destroyed.connect(func() -> void:
		target.robot.hide()
		target.robot.body.process_mode = Node.PROCESS_MODE_DISABLED
		target.robot.queue_free()
		target.robot = null
		target.wait = RESPAWN, CONNECT_ONE_SHOT)

## Every physics step.
func step(delta: float, player: RCRobot) -> void:
	for target in targets:
		if not target.robot:
			target.wait -= delta
			if target.wait <= 0.0:
				_spawn(target)
				fx.sparks(target.place.origin + Vector3.UP, Vector3.UP, Color(0.5, 0.8, 1.0), 30, 6.0, 70.0)
			continue
		target.age += delta
		var robot := target.robot
		var near := robot.body.position.distance_to(player.body.position) < robot.extent + player.extent + 4.0
		robot.idle_step(delta, target.throttle * (-1.0 if fmod(target.age, target.flip * 2.0) >= target.flip else 1.0), near)

## Every frame.
func draw(delta: float) -> void:
	for target in targets:
		if target.robot:
			target.robot.draw(delta)

func contains(point: Vector3) -> bool:
	return GROUND.grow(5.0).merge(AABB(GROUND.position, GROUND.size + Vector3(0, 60, 0))).has_point(point - PLACE)

# --- Shooting ---

## What a shot from here meets first: { position, normal, distance, and robot and block, or crate }, or {}.
func trace(from: Vector3, dir: Vector3, reach: float, shooter: RCRobot) -> Dictionary:
	_ray.from = from
	_ray.to = from + dir * reach
	var best := {}
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit:
		best = { position = hit.position, normal = hit.normal, distance = from.distance_to(hit.position) }
		if hit.collider is RigidBody3D:
			best.crate = hit.collider
		reach = best.distance
	for target in targets:
		if target.robot and target.robot != shooter:
			var struck := target.robot.raycast(from, dir, reach)
			if struck:
				best = struck
				reach = struck.distance
	return best

## A plasma shell going off. Returns how many parts it destroyed, or -1 if it hurt nothing.
func blast(where: Vector3, _shooter: RCRobot) -> int:
	var destroyed := -1
	for target in targets:
		if target.robot:
			destroyed = maxi(destroyed, target.robot.blast(where, drive.plasma_radius, drive.plasma_damage, 3.0, 0.4))
	for crate in _crates: # loose things are thrown; robots aren't
		var away := crate.global_position - where
		var push := 1.0 - away.length() / drive.plasma_radius
		if push > 0.0:
			crate.apply_central_impulse(away.normalized() * 9.0 * push * crate.mass)
	return destroyed

# --- The target robots (RCArena.cpp) ---

# Adds a part unless something's there already. Wheels and hoverblades stick out from the block beside them.
static func _add(d: RCDesign, x: int, y: int, z: int, type: int, color: int) -> void:
	var cell := Vector3i(x, y, z - 1) # the pilot seat stands on the bottom deck
	if d.blocks.has(cell) or d.covered.get(cell, []).has(d.blocks[RCGrid.PILOT_CELL]):
		return
	var rot := 0
	if RCGrid.is_side_mounted(type):
		for out: Vector3i in RCGrid.DIRS:
			if out.z == 0 and not (type == Part.WHEEL and out.y == 0) and d.blocks.has(cell - out) and RCGrid.is_structural(d.blocks[cell - out].type):
				rot = RCGrid.make_rotation(out, 0)
	d.add(RCGrid.Block.new(cell, type, color, rot))

static func _fill(d: RCDesign, from: Vector3i, to: Vector3i, type: int, color: Callable) -> void:
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for z in range(from.z, to.z + 1):
				_add(d, x, y, z, type, color.call(x, y, z))

static func _plain(color: int) -> Callable:
	return func(_x: int, _y: int, _z: int) -> int: return color

## A wheeled chassis carrying a chequered wall.
static func _wall_bot() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-2, -2, 1), Vector3i(2, 2, 1), Part.CUBE, _plain(0))
	_fill(d, Vector3i(-1, -2, 2), Vector3i(-1, 2, 4), Part.CUBE, func(_x: int, y: int, z: int) -> int: return 1 if (y + z) % 2 == 0 else 0)
	for x in [-2, 2]:
		for y in [-3, 3]:
			_add(d, x, y, 1, Part.WHEEL, 7)
	return d

## A tall column with arms, good for shooting chunks off.
static func _tower() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-1, -1, 1), Vector3i(1, 1, 1), Part.CUBE, _plain(0))
	_fill(d, Vector3i(-1, 0, 2), Vector3i(-1, 0, 7), Part.CUBE, _plain(5))
	for arm: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_add(d, arm.x - 1, arm.y, 6, Part.CUBE, 2)
	return d

## A floating plate on four hoverblades.
static func _hover_drone() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-1, -1, 1), Vector3i(1, 1, 1), Part.CUBE, _plain(6))
	for side: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		_add(d, side.x, side.y, 1, Part.HOVER, 7)
	return d

## A big wheeled tank: two decks, a turret, a sloped nose and six wheels.
static func _heavy_tank() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-4, -2, 1), Vector3i(4, 2, 2), Part.CUBE, func(_x: int, y: int, z: int) -> int: return 4 if z == 2 and absi(y) == 2 else 0)
	_fill(d, Vector3i(5, -2, 1), Vector3i(5, 2, 2), Part.WEDGE, _plain(4))
	_fill(d, Vector3i(-1, -1, 3), Vector3i(1, 1, 4), Part.CUBE, _plain(4))
	_add(d, 1, -1, 5, Part.PLASMA, 7)
	_add(d, 1, 1, 5, Part.PLASMA, 7)
	for x in [-3, 0, 3]:
		for y in [-3, 3]:
			_add(d, x, y, 1, Part.WHEEL, 7)
	return d

## A solid chequered block that sits still: shows each plasma crater clearly.
static func _fortress() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-3, -3, 0), Vector3i(2, 2, 4), Part.CUBE, func(x: int, y: int, z: int) -> int: return 0 if posmod(x + y + z, 2) == 0 else 2)
	return d

## A wide hover platform on six hoverblades.
static func _heavy_hover() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-3, -2, 1), Vector3i(3, 2, 1), Part.CUBE, _plain(5))
	_fill(d, Vector3i(-1, -1, 2), Vector3i(1, 1, 2), Part.CUBE, _plain(0))
	for blade: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(-2, 3), Vector2i(2, 3), Vector2i(-2, -3), Vector2i(2, -3)]:
		_add(d, blade.x, blade.y, 1, Part.HOVER, 7)
	return d

## A range post: a dark foot, a pale column and a red top.
static func _range_post() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-1, -1, 1), Vector3i(1, 1, 1), Part.CUBE, _plain(7))
	_fill(d, Vector3i(-1, 0, 2), Vector3i(-1, 0, 5), Part.CUBE, _plain(0))
	_add(d, -1, 0, 6, Part.CUBE, 1)
	return d
