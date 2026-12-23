class_name RCArena
extends Node3D
## The test area: RC26's test ground (RCArena::BuildGarage), grown: rocks to climb all round, and
## ramps, crates and a few target robots in the middle.
## Made the first time it's needed, well away from the hangar; its robots and crates are fresh on every visit.
## It also runs the match: who's in it, their teams, coming back after being destroyed, and what shots hit. It has no idea
## who is in charge of each robot, or whether anyone is watching.
## Positions here are in RC26's cm from its spawn point: x forward, y right, z up.

const Part = RCGrid.Part
const PLACE := Vector3(1000, 0, 0)
const RESPAWN := 4.0 # seconds
const HURT_AGAIN := 6.0 # seconds after an ally is whole again
const GROUND := AABB(Vector3(-115, -1, -95), Vector3(230, 1, 215)) # metres
const MARKING := Color(0.9, 0.55, 0.08)
const RAMP := Color(0.11, 0.15, 0.22)
## Piles of boulders to climb, in a ring round the spawn point with their slopes facing it: the slope in degrees, how far round to the
## left of straight ahead it is, and how high, in metres.
const ROCKS: Array[Array] = [[15.0, 130.0, 10.0], [25.0, 85.0, 14.0], [35.0, 43.0, 18.0], [45.0, 5.0, 22.0], [60.0, -33.0, 26.0], [75.0, -70.0, 28.0], [90.0, -107.0, 28.0]]
const PILE_TOP := 7.0 # metres from the middle of its top to the edge
const PILE_STEP := 6.4 # metres between one boulder and the next
const CLEARING := 50.0 # metres from the spawn point to the foot of each slope

const FOES := 0 # teams
const YOURS := 1

## A place in the match. It has a robot, except for a moment after that's destroyed.
class Entry:
	var design: RCDesign
	var place: Transform3D
	var team := FOES
	var controls: RCControls # whoever is in charge of it. Null: nobody, it just stands there
	var robot: RCRobot
	var wait := 0.0
	var always_hurt := false # something to practise healing on
	var follow: RCFollow # if it's driven on another computer: what we hear about it

signal spawned(entry: Entry)
signal struck_you(shooter: RCRobot) # someone else's shot landed on you, as it looks from here
signal claimed(type: int, from: Vector3, dir: Vector3, struck: Dictionary) # your shot hit something, but the server decides what that does

var tune: RCTuning
var map := "test" # or one of RCRiver.SITES: "river", where matches are played, or "yard"
var fx: RCStage
var entries: Array[Entry] = []
var hurts := true # whether what shots do is decided here. In a match on a server, the server does that
var _practice: Array[Entry] = [] # the targets and allies of the test area
var _boulders: Array[Mesh] = []
var _boulder_points := {} # mesh -> the corners of what things bump into
var _crates: Array[RigidBody3D] = []
var _ray := PhysicsRayQueryParameters3D.new()
var _solid := StaticBody3D.new()
var _edge_ray := PhysicsRayQueryParameters3D.new()
var grows: Array[ShaderMaterial] = [] # the looks of what hoverblades blow about (RCGrass.blow)
var _blowing := false
var edge := RCField.new() # the forcefield round the map
var _crate_look: BoxMesh
const SUN := Vector3(-48, 150, 0) # which way it points, in degrees. The canyon's shade is worked out for this (tools/build_canyon.gd)
## The daylight on each map with a sky: how strong the sun is and how soft its shadows, the light from all round, and how much of the
## sun the clouds take as they pass over, and how much haze there is, how much of the sky's veiled in thin cloud (maps/haze.gdshaderinc), and
## the sun's colour.
const DAY := {
	"river": [1.2, 1.8, Color(0.80, 0.86, 0.92), 0.55, 0.7, 1.0, 0.0, Color(1.0, 0.95, 0.87)], # through thin cloud
	"yard": [3.1, 2.0, Color(0.88, 0.93, 1.0), 0.46, 0.3, 0.45, 1.0, Color(1.0, 0.92, 0.80)], # a bright haze: warm in the sun, and soft but proper shadows
}
var sun := DirectionalLight3D.new()
var sunlight := {} # for shaders: its baked shadows (build/sun.gd), if it has any
var sunlit: Array[ShaderMaterial] = [] # what's drawn in them
var baking := false # they're being made

func _init(tuning: RCTuning, stage: RCStage, on := "test") -> void:
	tune = tuning
	fx = stage
	map = on

func _ready() -> void:
	if map != "test":
		RCRiver.use(map)
	position = RCRiver.PLACE if map != "test" else PLACE
	_ray.collision_mask = RCRobot.WORLD_LAYER
	add_child(fx)
	_solid.collision_layer = RCRobot.WORLD_LAYER
	_solid.collision_mask = 0
	_solid.physics_material_override = PhysicsMaterial.new()
	_solid.physics_material_override.friction = 0.7
	add_child(_solid)
	_edge_ray.collision_mask = RCRobot.EDGE_LAYER
	add_child(edge)

	sun.rotation_degrees = SUN
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.light_energy = 1.5
	if DAY.has(map):
		sun.light_energy = DAY[map][0]
		sun.shadow_blur = DAY[map][1]
		sun.light_color = DAY[map][7]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	set_shadows()

	for i in 6:
		var mesh := _stone("boulder_%d" % i)
		_boulders.append(mesh)
		_boulder_points[mesh] = mesh.create_convex_shape().points
	if map == "yard": # ledges of rock too, in its banks
		for named in RCRiver.LEDGES:
			var scene: Node = load("res://rocks/%s.glb" % named).instantiate()
			var mesh: Mesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
			scene.free()
			_boulders.append(mesh)
			_boulder_points[mesh] = mesh.create_convex_shape().points
	if map != "test":
		RCRiver.build(self, _solid, fx.draws)
		RCFoam.find(self, _solid)
		_set_air(DAY[map][4], DAY[map][5], DAY[map][6])
		if RCRiver.water_look: # the river works out its own light
			var round_about: Color = (DAY[map][2] as Color).srgb_to_linear() * DAY[map][3]
			RCRiver.water_look.set_shader_parameter("ambient", Vector3(round_about.r, round_about.g, round_about.b))
		if fx.draws and not baking:
			RCSun.use(self, map)
	else:
		_build_test()
	if fx is RCEffects:
		fx.colours = RCColours.new(self)
		fx.field = edge

## What the ground's drawn with, on a map with real ground.
func ground_look() -> ShaderMaterial:
	return (find_child("Canyon", false, false).get_child(0) as MeshInstance3D).mesh.surface_get_material(0)

# Tells everything here how dark the clouds that shade it are, how thick the haze is, and how veiled the sky.
func _set_air(dark: float, haze: float, veil: float) -> void:
	for node: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		var looks: Array[Material] = [node.material_override]
		var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh else null
		if mesh:
			for i in mesh.get_surface_count():
				looks.append(mesh.surface_get_material(i))
		for look in looks:
			if look is ShaderMaterial:
				look.set_shader_parameter("cloud_dark", dark)
				look.set_shader_parameter("thick", haze)
				look.set_shader_parameter("veil", veil)

## RC26's test ground, grown.
func _build_test() -> void:
	var floor_look := ShaderMaterial.new()
	floor_look.shader = preload("res://build/arena_floor.gdshader")
	_place_box(Transform3D(Basis(), GROUND.get_center()), GROUND.size, floor_look)
	for axis in [0, 2]: # a low wall round the edge, inside the forcefield
		for end in 2:
			var wall := GROUND
			wall.position.y = -1.0
			wall.size.y = 3.0
			wall.position[axis] = GROUND.end[axis] if end else GROUND.position[axis] - 1.0
			wall.size[axis] = 1.0
			_place_box(Transform3D(Basis(), wall.get_center()), wall.size, RCModels.lit(Color(0.07, 0.08, 0.10), 0.0, 0.8))

	edge.enclose(RCField.box(GROUND.grow(-0.05)), fx.draws)

	# A jump ahead, bumps behind, a side slope, and crates to push.
	box(Vector3(1800, 0, 110), Vector3(1000, 600, 40), RAMP, 15.0)
	for i in 6:
		box(Vector3(-1000 - i * 220, 0, 0), Vector3(60, 800, 30), RAMP)
	box(Vector3(0, 2200, 60), Vector3(1600, 1200, 40), RAMP, 0.0, -12.0)
	_crate_look = BoxMesh.new()
	_crate_look.size = Vector3.ONE * 0.8
	_crate_look.material = RCModels.lit(Color(0.30, 0.13, 0.035), 0.0, 0.8)

	for rock in ROCKS:
		_pile(rock[0], deg_to_rad(rock[1]), rock[2])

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

## A solid block, in metres, turned by so many radians, and its right end tipped up by slope: for the river map. Its look,
## if anyone is watching.
func block(middle: Vector3, size: Vector3, material: Material, solid := true, turn := 0.0, slope := 0.0) -> MeshInstance3D:
	var at := Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.BACK, slope), middle)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		RCRobot.add_shape(_solid, shape, at)
	if not fx.draws:
		return null
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node

func add_boulder(rng: RandomNumberGenerator, where: Vector3, size: float) -> void:
	_boulder(rng, Transform3D(), where, size, Vector3.ZERO)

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

func boulder(kind: int) -> Mesh:
	return _boulders[kind]

## The corners of what things bump into, for the same one.
func boulder_points(kind: int) -> PackedVector3Array:
	return _boulder_points[_boulders[kind]]

## One of the stones tools/make_rocks.py made.
static func _stone(named: String) -> Mesh:
	var scene: Node = load("res://rocks/%s.glb" % named).instantiate()
	var mesh: Mesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
	scene.free()
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/rock.gdshader")
	look.set_shader_parameter("shape", load("res://rocks/%s_shape.png" % named))
	look.set_shader_parameter("stone", preload("res://rocks/rock_color.png"))
	look.set_shader_parameter("bumps", preload("res://rocks/rock_normal.png"))
	mesh.surface_set_material(0, look)
	return mesh

## A heap of boulders, as steep as it's told on the side facing the spawn point and steep all round the rest. It's the same
## every time, for everyone: nothing here may depend on chance or on the computer.
func _pile(slope: float, bearing: float, height: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = roundi(slope)
	var front := tan(deg_to_rad(minf(slope, 84.0)))
	var foot := PILE_TOP + height / front # from its middle to where the slope starts
	var at := Transform3D(Basis(Vector3.UP, bearing), Vector3.ZERO)
	at.origin = at.basis.z * (CLEARING + foot)
	var rise := func(x: float, z: float) -> float: # how high it should be there
		var out := Vector2(x, z).length()
		var steep := lerpf(1.6, front, smoothstep(0.45, 0.9, -z / maxf(out, 0.01)))
		return minf(height, (PILE_TOP + height / steep - out) * steep)
	var reach := ceili(foot / PILE_STEP) + 1
	for i in range(-reach, reach + 1):
		for j in range(-reach, reach + 1):
			var x := (i + 0.5 * (j & 1) + rng.randf_range(-0.2, 0.2)) * PILE_STEP
			var z := (j + rng.randf_range(-0.2, 0.2)) * PILE_STEP
			var top: float = rise.call(x, z)
			if top < 0.5:
				continue
			var lowest := top # of the places next to it: it's open to the air down to there
			for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				lowest = minf(lowest, rise.call(x + way.x * PILE_STEP, z + way.y * PILE_STEP))
			var lean := Vector2(rise.call(x + 1.0, z) - rise.call(x - 1.0, z), rise.call(x, z + 1.0) - rise.call(x, z - 1.0)) / 2.0
			var tip := minf(atan(lean.length()), 0.45) # its flat top lies along the slope, more or less
			top += rng.randf_range(-1.0, 1.0) * clampf(front * 2.0, 0.5, 1.6)
			while true:
				var size := PILE_STEP * rng.randf_range(0.50, 0.72)
				_boulder(rng, at, Vector3(x, top - size * 0.75, z), size, Vector3(lean.y, 0, -lean.x).normalized() * tip)
				top -= size * 1.25
				if top < maxf(lowest, 0.8):
					break
				x += rng.randf_range(-0.8, 0.8)
				z += rng.randf_range(-0.8, 0.8)
	for i in 10: # some have rolled off
		var angle := rng.randf_range(-0.6, PI + 0.6)
		var size := rng.randf_range(0.5, 1.7)
		var away := PILE_TOP + height / 1.6 + rng.randf_range(2.0, 8.0)
		_boulder(rng, at, Vector3(cos(angle) * away, size * 0.4, sin(angle) * away), size, Vector3.ZERO)
	var sign := _label("%d\u00b0" % roundi(slope))
	add_child(sign)
	sign.transform = at * Transform3D(sign.basis, Vector3(0, 6.0, -foot - 3.0))

func _boulder(rng: RandomNumberGenerator, pile: Transform3D, where: Vector3, size: float, tip: Vector3) -> void:
	var turned := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25)) * Basis(Vector3.BACK, rng.randf_range(-0.25, 0.25))
	if tip:
		turned = Basis(tip.normalized(), tip.length()) * turned
	var mesh: Mesh = _boulders[rng.randi() % _boulders.size()]
	var at := pile * Transform3D(turned, where)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at.scaled_local(Vector3.ONE * size)
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	var shape := ConvexPolygonShape3D.new()
	shape.points = Transform3D(Basis().scaled(Vector3.ONE * size), Vector3.ZERO) * _boulder_points[mesh]
	RCRobot.add_shape(_solid, shape, at)

func _label(text: String) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.03
	label.modulate = MARKING.linear_to_srgb()
	label.rotation_degrees.y = 180
	label.double_sided = false # from behind it would only be in the way
	return label

# --- Visits ---

func _target(where: Vector3, yaw: float, design: RCDesign) -> void:
	var target := Entry.new()
	target.design = design
	target.place = Transform3D(Basis(Vector3.UP, deg_to_rad(-yaw)), PLACE + to_metres(where) + Vector3(0, 0.05, 0))
	_practice.append(target)

# Painted blue and white.
func _ally(where: Vector3, yaw: float, design: RCDesign) -> void:
	for block: RCGrid.Block in design.blocks.values():
		if block.color != 7:
			block.color = 5 if block.color in [4, 6] else 0
	_target(where, yaw, design)
	_practice.back().team = YOURS
	_practice.back().always_hurt = true

## Puts another robot in the match. Whoever has the controls is in charge of it, until leave().
func join(design: RCDesign, team: int, place: Transform3D, controls: RCControls) -> Entry:
	var entry := Entry.new()
	entry.design = design
	entry.team = team
	entry.place = place
	entry.controls = controls
	entries.append(entry)
	_spawn(entry)
	return entry

func leave(entry: Entry) -> void:
	entries.erase(entry)
	if entry.robot:
		entry.robot.free()
		entry.robot = null

## Where a team's robots start in a match, in a line facing the other team's.
static func start_of(team: int, slot: int) -> Transform3D:
	return RCRiver.start_of(team, slot)

## The others on a robot's team.
func allies_of(robot: RCRobot) -> Array[RCRobot]:
	var list: Array[RCRobot] = []
	for entry in entries:
		if entry.robot and entry.robot != robot and entry.robot.alive and robot.same_side(entry.robot):
			list.append(entry.robot)
	return list

## Tears a chunk out of one side of an ally, and knocks the rest about.
func _hurt(target: Entry) -> void:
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
	target.robot.damage(hurt)

## With the targets, allies and crates, or with nobody and nothing loose in it.
func open(practice := true) -> void:
	show()
	if map != "test":
		RCRiver.use(map)
	set_shadows()
	if fx.draws:
		RCModels.light(self)
		for look in sunlit: # some are shared with the other map
			RCSun.light(look, self)
		RCGrass.set_detail(self, RCSettings.value("ground"))
		fx.set_detail(RCSettings.value("effects")) # each map has its own
		for look in grows:
			if look.get_shader_parameter("heights"):
				fx.set_ground(look)
				fx.fill_air(look, self)
				break
	if not practice:
		return
	entries.assign(_practice)
	for target in entries:
		_spawn(target)
	for i in 6:
		var crate := RigidBody3D.new()
		crate.mass = 30.0
		crate.collision_layer = RCRobot.WORLD_LAYER
		crate.collision_mask = RCRobot.WORLD_LAYER | RCRobot.ROBOT_LAYER | RCRobot.EDGE_LAYER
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
	for target in entries:
		if target.robot:
			target.robot.free()
			target.robot = null
	entries.clear()
	for crate in _crates:
		crate.free()
	_crates.clear()

func _spawn(target: Entry) -> void:
	var design := RCDesign.new() # a copy: it loses parts as they're shot off
	design.remove(design.seat.cell)
	for block: RCGrid.Block in target.design.blocks.values():
		design.add(block)
	target.robot = RCRobot.new(design, tune, fx)
	target.robot.team = target.team
	target.robot.hurts = hurts
	add_child(target.robot)
	target.robot.global_transform = Transform3D()
	if map != "test":
		target.robot.water = position.y + RCRiver.WATER
		target.robot.map_at = position
		if fx.draws:
			target.robot.shade_ground()
	if target.controls:
		target.robot.teleport(target.place.translated(Vector3.UP * maxf(-target.robot.lowest(), 0.0)))
		target.robot.guns = RCWeapons.new(target.robot, self)
		target.robot.add_child(target.robot.guns)
	else:
		target.robot.teleport(target.place)
	target.robot.destroyed.connect(func() -> void:
		target.robot.hide()
		target.robot.body.process_mode = Node.PROCESS_MODE_DISABLED
		target.robot.queue_free()
		target.robot = null
		target.wait = RESPAWN, CONNECT_ONE_SHOT)
	target.wait = 0.0
	if target.always_hurt:
		_hurt(target)
	spawned.emit(target)

func respawn(target: Entry) -> void:
	_spawn(target)
	fx.sparks(target.place.origin + Vector3.UP, Vector3.UP, Color(0.5, 0.8, 1.0), 30, 6.0, 70.0)

## Every physics step.
func step(delta: float) -> void:
	for target in entries:
		if not target.robot:
			target.wait -= delta
			if target.wait <= 0.0 and hurts:
				respawn(target)
			continue
		var robot := target.robot
		if target.follow:
			target.follow.step(target, delta)
			continue
		if target.controls:
			_drive(target, delta)
			continue
		if target.always_hurt:
			target.wait = target.wait + delta if robot.wholeness() >= 1.0 else 0.0
			if target.wait > HURT_AGAIN:
				_hurt(target)
		var near := entries.any(func(other: Entry) -> bool:
			return other.controls and other.robot and robot.body.position.distance_to(other.robot.body.position) < robot.extent + other.robot.extent + 4.0)
		robot.idle_step(delta, 0.0, near)

func _drive(entry: Entry, delta: float) -> void:
	var robot := entry.robot
	var controls := entry.controls
	if robot.body.position.y - position.y < -150.0:
		robot.teleport(entry.place) # fell through the world somehow
	if controls.flip:
		controls.flip = false
		robot.flip_upright()
	robot.step(delta, controls.throttle, controls.steer, controls.climb)

## Every frame: moves the robots to where they are now.
func draw(delta: float) -> void:
	for target in entries:
		if target.robot:
			target.robot.draw(delta)
	edge.draw(delta, entries, fx)
	if map != "test" and RCRiver.water_look:
		_wakes()
	if grows:
		_blowing = RCGrass.blow(self, _blowing)

# Tells the river where the robots in it are, so it draws their wakes and where they blow on it.
func _wakes() -> void:
	var boats := PackedVector4Array()
	var sizes := PackedVector4Array()
	var blasts := PackedVector4Array()
	for target in entries:
		var robot := target.robot
		if robot and blasts.size() < RCRiver.BLASTS:
			blasts.append_array(robot.blasts.slice(0, RCRiver.BLASTS - blasts.size()))
		if robot and boats.size() < RCRiver.BOATS and (robot.wet > 0.01 or robot.stir > 0.01):
			var at := robot.middle()
			var moving := robot.body.linear_velocity
			boats.append(Vector4(at.x, at.z, moving.x, moving.z))
			sizes.append(Vector4(robot.extent * 0.4, robot.stir, robot.wet, 0.0))
	var count := boats.size()
	var camera := get_viewport().get_camera_3d()
	if camera and RCRiver.water_node:
		RCRiver.water_node.global_position = Vector3(camera.global_position.x, position.y + RCRiver.WATER, camera.global_position.z)
	RCRiver.water_look.set_shader_parameter("wave_time", RCRiver.clock())
	RCRiver.draw_ripples()
	RCRiver.water_look.set_shader_parameter("blast_count", blasts.size())
	blasts.resize(RCRiver.BLASTS)
	RCRiver.water_look.set_shader_parameter("blasts", blasts)
	boats.resize(RCRiver.BOATS)
	sizes.resize(RCRiver.BOATS)
	RCRiver.water_look.set_shader_parameter("boat_count", count)
	RCRiver.water_look.set_shader_parameter("boats", boats)
	RCRiver.water_look.set_shader_parameter("boat_sizes", sizes)

## Every frame after that: the guns, which aim where each robot's controls are looking.
func act(delta: float) -> void:
	for entry in entries:
		if not entry.robot or not entry.robot.guns:
			continue
		if entry.follow and hurts and not entry.robot.guns.has_nano():
			continue # on the server, players' guns are fired by their own computers, which claim what they hit. Beams aren't
		entry.robot.guns.update(delta, entry.controls)

## Whether a robot could be there: the server puts anyone it hears is somewhere else back. The walls round the edge go up
## as high as anyone can fly, so it's only ever someone cheating, or a robot that fell through the world.
func contains(point: Vector3) -> bool:
	var ground := RCRiver.BOUNDS if map != "test" else GROUND
	return AABB(ground.position - Vector3(10, 150, 10), ground.size + Vector3(20, 150 + RCField.HIGH, 20)).has_point(point - position)

# --- Shooting ---

## What a shot from here meets first: { position, normal, distance, and robot and block, or crate, or field }, or {}.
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
	for target in entries:
		if target.robot and target.robot != shooter:
			var struck := target.robot.raycast(from, dir, reach)
			if struck:
				best = struck
				reach = struck.distance
	if not best.has("robot"): # the forcefield never saves anyone who's in front of the gun
		_edge_ray.from = from
		_edge_ray.to = from + dir * reach
		hit = get_world_3d().direct_space_state.intersect_ray(_edge_ray)
		if hit:
			best = { position = hit.position, normal = hit.normal, distance = from.distance_to(hit.position), field = true }
	return best

## What an SMG's shot does from this far off.
func laser_damage(away: float) -> float:
	return tune.laser_damage * lerpf(1.0, tune.laser_least, clampf((away - tune.laser_near) / (tune.laser_far - tune.laser_near), 0.0, 1.0))

## Whether nothing but robots is in the way from one point to another.
func clear(from: Vector3, to: Vector3) -> bool:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()

## Whether a robot's there to be seen, and within so many radians of the middle of a view.
func in_view(view: Transform3D, robot: RCRobot, within: float) -> bool:
	return off_centre(view, robot) < within and (clear(view.origin, robot.middle()) or clear(view.origin, robot.label_place()))

## How far the edge of a robot is from the middle of a view, in radians. 0 or less if the middle's on it.
static func off_centre(view: Transform3D, robot: RCRobot) -> float:
	var to := robot.middle() - view.origin
	return (-view.basis.z).angle_to(to) - atan2(robot.extent, to.length())

## What a shot does where it hits. From and dir are where it was and which way it was going. Returns how many parts it
## destroyed, or -1 if it hurt nothing.
func land(type: int, shooter: RCRobot, from: Vector3, dir: Vector3, struck: Dictionary) -> int:
	if not hurts:
		if shooter == fx.me:
			claimed.emit(type, from, dir, struck)
		elif fx.me and (struck.get("robot") == fx.me or type == Part.PLASMA and struck.position.distance_to(fx.me.middle()) < tune.plasma_radius + fx.me.extent):
			struck_you.emit(shooter)
		return -1
	if type == Part.PLASMA:
		return blast(struck.position, shooter)
	var shove := dir * (RCWeapons.RAIL_PUSH if type == Part.RAIL else RCWeapons.LASER_PUSH)
	if struck.get("crate"):
		struck.crate.apply_impulse(shove, struck.position - struck.crate.global_position)
	var target: RCRobot = struck.get("robot")
	if not target:
		return -1
	var destroyed: int
	if type == Part.RAIL:
		destroyed = target.pierce(struck.block, struck.position, dir, tune.rail_damage, tune.rail_depth, shooter)
	else:
		destroyed = target.damage({ struck.block: laser_damage(from.distance_to(struck.position)) }, shooter)
	if target.alive:
		target.push(shove, struck.position - target.body.global_position)
	return destroyed

## A plasma shell going off. Returns how many parts it destroyed, or -1 if it hurt nothing.
func blast(where: Vector3, shooter: RCRobot) -> int:
	var destroyed := -1
	for target in entries:
		if target.robot:
			destroyed = maxi(destroyed, target.robot.blast(where, tune.plasma_radius, tune.plasma_damage, 3.0, 0.4, shooter))
	for crate in _crates: # loose things are thrown; robots aren't
		var away := crate.global_position - where
		var push := 1.0 - away.length() / tune.plasma_radius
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
