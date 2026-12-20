class_name RCArena
extends Node3D
## The test area: RC26's test ground (RCArena::BuildGarage), grown: rocks to climb all round, and
## ramps, crates and a few target robots in the middle.
## Made the first time it's needed, well away from the hangar; its robots and crates are fresh on every visit.
## Positions here are in RC26's cm from its spawn point: x forward, y right, z up.

const Part = RCGrid.Part
const PLACE := Vector3(1000, 0, 0)
const RESPAWN := 4.0 # seconds
const HURT_AGAIN := 6.0 # seconds after an ally is whole again
const GROUND := AABB(Vector3(-115, -1, -95), Vector3(230, 1, 215)) # metres
const MARKING := Color(0.9, 0.55, 0.08)
const RAMP := Color(0.11, 0.15, 0.22)
## Rocks to climb, in a ring round the spawn point with their slopes facing it: the slope in degrees, how far round to the
## left of straight ahead it is, and how high, in metres.
const ROCKS: Array[Array] = [[15.0, 130.0, 10.0], [25.0, 85.0, 14.0], [35.0, 43.0, 18.0], [45.0, 5.0, 22.0], [60.0, -33.0, 26.0], [75.0, -70.0, 28.0], [90.0, -107.0, 28.0]]
const ROCK_TOP := 11.0 # metres from the middle of its top to the edge
const CLEARING := 50.0 # metres from the spawn point to the foot of each slope

class Target:
	var design: RCDesign
	var place: Transform3D
	var robot: RCRobot
	var wait := 0.0
	var ally := false

var drive: RCDrive
var fx := RCEffects.new()
var targets: Array[Target] = []
var _crates: Array[RigidBody3D] = []
var _ray := PhysicsRayQueryParameters3D.new()
var _solid := StaticBody3D.new()
var _crate_look: BoxMesh
var sun := DirectionalLight3D.new()

func _ready() -> void:
	position = PLACE
	_ray.collision_mask = RCRobot.WORLD_LAYER
	add_child(fx)
	_solid.collision_layer = RCRobot.WORLD_LAYER
	_solid.collision_mask = 0
	_solid.physics_material_override = PhysicsMaterial.new()
	_solid.physics_material_override.friction = 0.7
	add_child(_solid)

	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.light_energy = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	set_shadows()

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

	var stone := ShaderMaterial.new()
	stone.shader = preload("res://build/rock.gdshader")
	stone.set_shader_parameter("stone", preload("res://rocks/rock_color.png"))
	stone.set_shader_parameter("bumps", preload("res://rocks/rock_normal.png"))
	for rock in ROCKS:
		_climbing_rock(rock[0], deg_to_rad(rock[1]), rock[2], stone)

	# Something to shoot at, behind you.
	_target(Vector3(-3600, 1400, 0), 0, _heavy_tank())
	_target(Vector3(-3800, 0, 0), 0, _fortress())
	_target(Vector3(-3400, -1400, 0), 0, _hover_drone())
	# Allies to heal, in front of you. They're always getting hurt.
	_ally(Vector3(1400, -1500, 0), 120, _heavy_tank())
	_ally(Vector3(200, -2200, 0), 60, _hover_drone())
	_ally(Vector3(2500, 1300, 0), 200, _heavy_tank())

## As the settings say.
func set_shadows() -> void:
	var quality: int = RCSettings.value("shadows")
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_max_distance = 130.0 if quality == 2 else 60.0
	sun.directional_shadow_split_1 = 0.18 if quality == 2 else 0.3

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

## A rock with one side at a set slope, and boulders about its foot: made beforehand by tools/make_rocks.gd.
func _climbing_rock(slope: float, bearing: float, height: float, look: Material) -> void:
	var mesh: ArrayMesh = load("res://rocks/rock_%d.res" % roundi(slope))
	var spread := ROCK_TOP + height / tan(deg_to_rad(slope)) # from its middle to the foot of the slope
	var at := Transform3D(Basis(Vector3.UP, bearing), Vector3.ZERO)
	at.origin = at.basis.z * (CLEARING + spread)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = look
	node.transform = at
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	RCRobot.add_shape(_solid, shape, at)
	var sign := _label("%d\u00b0" % roundi(slope))
	node.add_child(sign)
	sign.position = Vector3(0, 6.0, -spread - 1.0)

func _label(text: String) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.03
	label.modulate = MARKING.linear_to_srgb()
	label.rotation_degrees.y = 180
	return label

# --- Visits ---

func _target(where: Vector3, yaw: float, design: RCDesign) -> void:
	var target := Target.new()
	target.design = design
	target.place = Transform3D(Basis(Vector3.UP, deg_to_rad(-yaw)), PLACE + to_metres(where) + Vector3(0, 0.05, 0))
	targets.append(target)

# Painted blue and white.
func _ally(where: Vector3, yaw: float, design: RCDesign) -> void:
	for block: RCGrid.Block in design.blocks.values():
		if block.color != 7:
			block.color = 5 if block.color in [4, 6] else 0
	_target(where, yaw, design)
	targets.back().ally = true

func allies() -> Array[RCRobot]:
	var list: Array[RCRobot] = []
	for target in targets:
		if target.ally and target.robot and target.robot.alive:
			list.append(target.robot)
	return list

## Tears a chunk out of one side of an ally, and knocks the rest about.
func _hurt(target: Target) -> void:
	var seat := Vector3(target.robot.design.seat.cell)
	var parts: Array = target.robot.health.keys().filter(func(b: RCGrid.Block) -> bool: return Vector3(b.cell).distance_to(seat) > 1.9)
	if parts.is_empty():
		return
	var side := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(0, 0.6)).normalized()
	parts.sort_custom(func(a: RCGrid.Block, b: RCGrid.Block) -> bool: return Vector3(a.cell).dot(side) > Vector3(b.cell).dot(side))
	var hurt := {}
	var gone := ceili(parts.size() * randf_range(0.2, 0.5))
	for i in parts.size():
		if i < gone:
			hurt[parts[i]] = 9999.0
		elif randf() < 0.35:
			hurt[parts[i]] = RCGrid.HEALTH[parts[i].type] * randf_range(0.2, 0.8)
	target.robot.damage(hurt, true)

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
	target.robot.destroyed.connect(func() -> void:
		target.robot.hide()
		target.robot.body.process_mode = Node.PROCESS_MODE_DISABLED
		target.robot.queue_free()
		target.robot = null
		target.wait = RESPAWN, CONNECT_ONE_SHOT)
	target.robot.friendly = target.ally
	target.wait = 0.0
	if target.ally:
		_hurt(target)

## Every physics step.
func step(delta: float, player: RCRobot) -> void:
	for target in targets:
		if not target.robot:
			target.wait -= delta
			if target.wait <= 0.0:
				_spawn(target)
				fx.sparks(target.place.origin + Vector3.UP, Vector3.UP, Color(0.5, 0.8, 1.0), 30, 6.0, 70.0)
			continue
		var robot := target.robot
		if target.ally:
			target.wait = target.wait + delta if robot.wholeness() >= 1.0 else 0.0
			if target.wait > HURT_AGAIN:
				_hurt(target)
		var near := robot.body.position.distance_to(player.body.position) < robot.extent + player.extent + 4.0
		robot.idle_step(delta, 0.0, near)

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

## Whether nothing but robots is in the way from one point to another.
func clear(from: Vector3, to: Vector3) -> bool:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()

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
