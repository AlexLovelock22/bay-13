class_name RCArena
extends Node3D
## Where robots drive and fight: a map (build/river.gd), and the match on it. The test area's the same place, the breaker's
## yard, with targets that just stand there.
## Made the first time it's needed, well away from the hangar; its robots are fresh on every visit.
## It runs the match: who's in it, their teams, coming back after being destroyed, and what shots hit. It has no idea
## who is in charge of each robot, or whether anyone is watching.

const Part = RCGrid.Part
const RESPAWN := 4.0 # seconds
## Where you start in the test area, and where the targets are: the wall, the cube and a copy of your own robot. In metres from the
## middle of the map as it's drawn (RCRiver.bigger), all on the flat ground of the left base, and turned to face each other.
const TEST_START := Vector2(-250, -24)
const TARGETS: Array[Vector2] = [Vector2(-255, 14), Vector2(-243, 14), Vector2(-250, -2)] # beside the base, where there's room
## And a block of each tier's cubes, tier 1 first, in a row off to your left as you start. The last is nearer, off the bank beside it.
const TIER_TARGETS: Array[Vector2] = [Vector2(-215, -35.6), Vector2(-215, -30.3), Vector2(-215, -25), Vector2(-215, -19.7), Vector2(-218, -13)]

## The towers: its letter, what it's called, where it stands, or on the ground there, and how many times bigger than it's modelled (the ship's can't be more: a slab hangs from the crane over it). One's nearer each side and one's halfway, and none are on the
## bridges, which are too thin to fight on. The ground's kept clear round them (RCYard.stands_by): "Update yard.bat" after moving one.
const TOWERS := [["A", "NORTH CLIFF", Vector2(128, -186), 3.0], ["B", "THE WRECK", Vector3(0, 29.5, 0), 2.0], ["C", "SOUTH BANK", Vector2(-84, 210), 3.0]]

## Each team's reactor stands behind where they start (RCRiver.SITES). The right side's: the left's is mirrored.
const REACTOR := Vector2(236, 38)
const AGAIN := 8.0 # seconds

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
	var follow: RCFollow # if it's driven on another computer: what we hear about it
	var lane := "" # and if a bot has it, which way across it's taking, and who it's fighting: the rest of its team go by it (net/wanderer.gd)
	var foe: RCRobot
	var bound := Vector3.INF # and where it's off to, and how far that is
	var to_go := INF
	var heading := Vector2.ZERO # which way it's trying to go just now, as x and z, or nothing if it's where it wants to be
	var fights := false # whether it's after somebody, even if it can't see them just now
	var pressed := 0.0 # seconds more it knows that somebody's held up behind it

signal spawned(entry: Entry)
signal struck_you(shooter: RCRobot) # someone else's shot landed on you, as it looks from here
signal claimed(kind: int, from: Vector3, dir: Vector3, struck: Dictionary) # your shot hit something, but the server decides what that does

var tune: RCTuning
var map := "yard" # one of RCRiver.SITES
var fx: RCStage
var entries: Array[Entry] = []
var towers: Array[RCTower] = [] # to fight over, if that's what's being played
var reactors: Array[RCReactor] = [] # and each team's own, by team
var shields: Array[RCShield] = []
var cells: Array[RCCells] = [] # the towers and the reactors: all there is to shoot at but robots
var _again := 0.0 # seconds until it's all put back, once a reactor's gone
var hurts := true # whether what shots do is decided here. In a match on a server, the server does that
var _boulders: Array[Mesh] = []
var stones: Array[Mesh] = [] # the same, looking as they do on a map with real ground
var _crags := {} # the big rocks that have been needed: which -> [how it looks, the corners of what's bumped into]
var stood := {} # which of RCYard.things, and which side's -> the nodes it's drawn with, and what's solid of it
var _boulder_points := {} # mesh -> the corners of what things bump into
var _ray := PhysicsRayQueryParameters3D.new()
var _solid := StaticBody3D.new()
var scene := Node3D.new() # what the map looks like, made this much bigger than it's drawn (RCRiver.bigger)
var _edge_ray := PhysicsRayQueryParameters3D.new()
var grows: Array[ShaderMaterial] = [] # the looks of what hoverblades blow about (RCGrass.blow)
var _blowing := false
var edge := RCField.new() # the forcefield round the map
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

func _init(tuning: RCTuning, stage: RCStage, on := "yard") -> void:
	tune = tuning
	fx = stage
	map = on

func _ready() -> void:
	RCRiver.use(map)
	position = RCRiver.PLACE
	_ray.collision_mask = RCRobot.WORLD_LAYER
	add_child(fx)
	_solid.collision_layer = RCRobot.WORLD_LAYER
	_solid.collision_mask = 0
	_solid.physics_material_override = PhysicsMaterial.new()
	_solid.physics_material_override.friction = 0.7
	add_child(_solid)
	add_child(scene)
	_edge_ray.collision_mask = RCRobot.EDGE_LAYER
	add_child(edge)

	sun.rotation_degrees = SUN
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
	RCRiver.build(self, _solid, fx.draws)
	RCFoam.find(self, _solid)
	_set_air(DAY[map][4], DAY[map][5], DAY[map][6])
	if RCRiver.water_look: # the river works out its own light
		var round_about: Color = (DAY[map][2] as Color).srgb_to_linear() * DAY[map][3]
		RCRiver.water_look.set_shader_parameter("ambient", Vector3(round_about.r, round_about.g, round_about.b))
	if fx.draws and map == "yard":
		RCYardLook.show(self)
	if fx.draws and not baking:
		RCSun.use(self, map)
	if fx is RCEffects:
		fx.colours = RCColours.new(self)
		fx.field = edge

## What the ground's drawn with, on a map with real ground.
func ground_look() -> ShaderMaterial:
	return (scene.find_child("Canyon", false, false).get_child(0) as MeshInstance3D).mesh.surface_get_material(0)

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
				look.set_shader_parameter("bigger", RCRiver.bigger()) # maps/place.gdshaderinc
				look.set_shader_parameter("cloud_dark", dark)
				look.set_shader_parameter("thick", haze)
				look.set_shader_parameter("veil", veil)

## As the settings say.
func set_shadows() -> void:
	var quality: int = RCSettings.value("shadows")
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_max_distance = 130.0 if quality == 2 else 60.0
	sun.directional_shadow_split_1 = 0.18 if quality == 2 else 0.3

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
	scene.add_child(node)
	return node

func boulder(kind: int) -> Mesh:
	return _boulders[kind]

## The corners of what things bump into, for the same one.
func boulder_points(kind: int) -> PackedVector3Array:
	return _boulder_points[_boulders[kind]]

## One of the rocks as big as a house, rocks/cliff_*.glb, looking like the stones on this map. Only loaded if there are any.
func crag(kind: int) -> Array:
	if not _crags.has(kind):
		var scene: Node = load("res://rocks/cliff_%d.glb" % kind).instantiate()
		var mesh: Mesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
		scene.free()
		if stones:
			var look: ShaderMaterial = stones[0].surface_get_material(0).duplicate()
			look.set_shader_parameter("shape", load("res://rocks/cliff_%d_shape.png" % kind))
			mesh.surface_set_material(0, look)
		_crags[kind] = [mesh, mesh.create_convex_shape().points]
	return _crags[kind]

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

# --- Visits ---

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

## With nobody in it.
func open() -> void:
	show()
	RCRiver.use(map)
	set_shadows()
	if fx.draws:
		RCModels.light(self)
		for look in sunlit: # some are shared between maps
			RCSun.light(look, self)
		RCGrass.set_detail(self, RCSettings.value("ground"))
		fx.set_detail(RCSettings.value("effects")) # each map has its own
		for look in grows:
			if look.get_shader_parameter("heights"):
				fx.set_ground(look)
				fx.fill_air(look, self)
				break

## Puts the targets out, for testing. Nobody's in charge of them: they just stand there, and come back after they're destroyed.
func put_targets(yours: RCDesign) -> void:
	var designs := [_wall(), _cube(), yours]
	for i in designs.size():
		join(designs[i], FOES, _on_base(TARGETS[i], PI), null)
	for i in TIER_TARGETS.size():
		join(_tier_block(i + 1), FOES, _on_base(TIER_TARGETS[i], -PI / 2), null)

## Puts the towers out, as strong as this tier's guns need. Whose each one is to start with, if they aren't all nobody's.
func put_towers(tier: int, whose: Array[int] = []) -> void:
	for i in TOWERS.size():
		var tower := RCTower.new(fx, TOWERS[i][0], TOWERS[i][1], tier, TOWERS[i][3], whose[i] if whose else RCTower.NOBODY)
		tower.position = RCRiver.real(TOWERS[i][2]) if TOWERS[i][2] is Vector3 else _footing(TOWERS[i][2], RCTower.FOOT * TOWERS[i][3])
		tower.led = not hurts
		add_child(tower)
		towers.append(tower)
		cells.append(tower)

# The ground there, as low as it is anywhere round a foot that wide, so none of its edge hangs over a dip.
static func _footing(at: Vector2, wide: float) -> Vector3:
	at *= RCRiver.bigger()
	var low := RCRiver.ground_here(at.x, at.y)
	for i in 16:
		var edge := at + Vector2.from_angle(i * TAU / 16.0) * wide
		low = minf(low, RCRiver.ground_here(edge.x, edge.y))
	return Vector3(at.x, low, at.y)

## And each side's base: its reactor, and the shield over that. A team's shield is up until the other one has every tower.
## Again is whether it all starts again by itself once somebody's won: a match does that itself.
func put_bases(tier: int, again := true) -> void:
	for team in 2:
		var at := Vector2(REACTOR.x * (1.0 if team == FOES else -1.0), REACTOR.y) * RCRiver.bigger()
		var shield := RCShield.new(fx, team)
		shield.position = Vector3(at.x, RCRiver.surface_here(at.x, at.y), at.y)
		add_child(shield)
		shields.append(shield)
		var reactor := RCReactor.new(fx, team, tier)
		reactor.shield = shield
		reactor.position = shield.position
		reactor.led = not hurts
		if again:
			reactor.fallen.connect(func() -> void: _again = AGAIN)
		add_child(reactor)
		reactors.append(reactor)
		cells.append(reactor)
	fx.shields = shields

# Whether a team's shield is between a place and a shot going off somewhere else.
func _covered(where: Vector3, from: Vector3, by: RCRobot) -> bool:
	return shields.any(func(shield: RCShield) -> bool: return shield.covers(where, from, by))

# The towers' say in the shields, and starting again once somebody's won.
func _run_bases(delta: float) -> void:
	for shield in shields:
		shield.set_up(not towers.all(func(tower: RCTower) -> bool: return tower.team == 1 - shield.team))
		if hurts:
			shield.heal(entries, delta)
	if _again > 0.0:
		_again -= delta
		if _again <= 0.0:
			for one in cells:
				one.renew()

## Where you start with them.
func test_start() -> Transform3D:
	return _on_base(TEST_START, 0.0)

func _on_base(at: Vector2, turn: float) -> Transform3D:
	at *= RCRiver.bigger()
	return Transform3D(Basis(Vector3.UP, turn), position + Vector3(at.x, RCRiver.surface_here(at.x, at.y) + 0.05, at.y))

func close() -> void:
	hide()
	fx.clear()
	for target in entries:
		if target.robot:
			target.robot.free()
			target.robot = null
	entries.clear()
	clear_bases()

## Takes the towers and bases away.
func clear_bases() -> void:
	for node: Node in cells + shields:
		node.free()
	cells.clear()
	towers.clear()
	reactors.clear()
	shields.clear()
	fx.shields = shields
	_again = 0.0

func _spawn(target: Entry) -> void:
	var design := RCDesign.new() # a copy: it loses parts as they're shot off
	design.remove(design.seat.cell)
	design.lift = target.design.lift # or shots at whatever's below where the seat starts go straight through: raycast() only looks inside the build area
	design.slide = target.design.slide
	for block: RCGrid.Block in target.design.blocks.values():
		if block == target.design.seat: # its own, as it's as strong as this robot's tier
			block = RCGrid.Block.new(block.cell, block.kind, block.color, block.rot)
			block.health = RCTiers.seat_health(target.design.rank)
		design.add(block)
	target.robot = RCRobot.new(design, tune, fx)
	target.robot.team = target.team
	target.robot.hurts = hurts
	add_child(target.robot)
	target.robot.global_transform = Transform3D()
	target.robot.water = position.y + RCRiver.WATER
	target.robot.map_at = position
	if fx.draws:
		target.robot.shade_ground()
	target.robot.teleport(target.place.translated(Vector3.UP * maxf(-target.robot.lowest(), 0.0)))
	if target.controls:
		target.robot.guns = RCWeapons.new(target.robot, self)
		target.robot.add_child(target.robot.guns)
	target.robot.destroyed.connect(func() -> void:
		target.robot.hide()
		target.robot.body.process_mode = Node.PROCESS_MODE_DISABLED
		target.robot.queue_free()
		target.robot = null
		target.wait = RESPAWN, CONNECT_ONE_SHOT)
	target.wait = 0.0
	spawned.emit(target)

func respawn(target: Entry) -> void:
	_spawn(target)
	fx.sparks(target.place.origin + Vector3.UP, Vector3.UP, Color(0.5, 0.8, 1.0), 30, 6.0, 70.0)

## Every physics step.
func step(delta: float) -> void:
	for one in cells:
		one.step(delta)
	if shields:
		_run_bases(delta)
	for target in entries:
		if not target.robot:
			target.wait -= delta
			if target.wait <= 0.0 and hurts:
				respawn(target)
			continue
		var robot := target.robot
		robot.charge(delta)
		if target.follow:
			target.follow.step(target, delta)
			continue
		if target.controls:
			_drive(target, delta)
			continue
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
	for one in cells:
		one.draw(delta)
	for shield in shields:
		shield.draw(delta)
	edge.draw(delta, entries, fx)
	if RCRiver.water_look:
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
	var ground := RCRiver.BOUNDS
	return AABB(ground.position - Vector3(10, 150, 10), ground.size + Vector3(20, 150 + RCField.HIGH, 20)).has_point(point - position)

# --- Shooting ---

## What a shot from here meets first: { position, normal, distance, and robot and block, tower and cell, or field, and shield if it's that }, or {}.
func trace(from: Vector3, dir: Vector3, reach: float, shooter: RCRobot) -> Dictionary:
	_ray.from = from
	_ray.to = from + dir * reach
	var best := {}
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit:
		best = { position = hit.position, normal = hit.normal, distance = from.distance_to(hit.position) }
		reach = best.distance
	for target in entries:
		if target.robot and target.robot != shooter:
			var struck := target.robot.raycast(from, dir, reach)
			if struck:
				best = struck
				reach = struck.distance
	for one in cells:
		var struck := one.raycast(from, dir, reach)
		if struck:
			best = struck
			reach = struck.distance
	for shield in shields:
		var struck := shield.raycast(from, dir, reach, shooter)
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

## Whether nothing but robots is in the way from one point to another. Past: solid things that don't count.
func clear(from: Vector3, to: Vector3, past: Array[RID] = []) -> bool:
	_ray.from = from
	_ray.to = to
	_ray.exclude = past
	var fine := get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
	if past:
		_ray.exclude = []
	return fine

## Whether a robot's there to be seen, and within so many radians of the middle of a view.
func in_view(view: Transform3D, robot: RCRobot, within: float) -> bool:
	return off_centre(view, robot) < within and (clear(view.origin, robot.middle()) or clear(view.origin, robot.label_place()))

## How far the edge of a robot is from the middle of a view, in radians. 0 or less if the middle's on it.
static func off_centre(view: Transform3D, robot: RCRobot) -> float:
	var to := robot.middle() - view.origin
	return (-view.basis.z).angle_to(to) - atan2(robot.extent, to.length())

## What a shot does where it hits. From and dir are where it was and which way it was going. Returns how many parts it
## destroyed, or -1 if it hurt nothing. Kind is the gun's part and tier.
func land(kind: int, shooter: RCRobot, from: Vector3, dir: Vector3, struck: Dictionary) -> int:
	var type := RCTiers.part_of(kind)
	var strength := RCTiers.strength(kind)
	if shooter:
		shooter.using = type
	if not hurts:
		if shooter == fx.me:
			claimed.emit(kind, from, dir, struck)
		elif fx.me and (struck.get("robot") == fx.me or type == Part.PLASMA and struck.position.distance_to(fx.me.middle()) < tune.plasma_radius + fx.me.extent):
			struck_you.emit(shooter)
		return -1
	if type == Part.PLASMA:
		return blast(struck.position, shooter, strength, struck.get("robot"), struck.get("block"), struck.get("tower"), struck.get("cell", -1), RCTiers.splash(kind), RCTiers.tier_of(kind))
	var tower: RCCells = struck.get("tower")
	if tower:
		var amount := tune.rail_damage if type == Part.RAIL else tune.tesla_damage if type == Part.TESLA else laser_damage(from.distance_to(struck.position)) * (1.0 + tune.laser_shared)
		return tower.strike({ struck.cell: amount * strength }, shooter)
	var shove := dir * (RCWeapons.RAIL_PUSH if type == Part.RAIL else RCWeapons.TESLA_PUSH if type == Part.TESLA else RCWeapons.LASER_PUSH * RCTiers.pace(kind))
	var target: RCRobot = struck.get("robot")
	if not target:
		return -1
	var destroyed: int
	if type == Part.RAIL:
		destroyed = target.pierce(struck.block, struck.position, dir, tune.rail_damage * strength, tune.rail_depth, shooter, RCTiers.tier_of(kind))
	elif type == Part.TESLA:
		destroyed = target.surge(struck.block, struck.position, dir, tune.tesla_damage * strength, tune.tesla_held, tune.tesla_depth, tune.tesla_spread, shooter, RCTiers.tier_of(kind))
	else:
		var hit := laser_damage(from.distance_to(struck.position)) * strength
		destroyed = target.surge(struck.block, struck.position, dir, hit * (1.0 + tune.laser_shared), 1.0 / (1.0 + tune.laser_shared), 0.0, tune.laser_reach, shooter, RCTiers.tier_of(kind))
	if target.alive:
		target.push(shove, struck.position - target.body.global_position)
	return destroyed

## A plasma shell going off. Returns how many parts it destroyed, or -1 if it hurt nothing.
func blast(where: Vector3, shooter: RCRobot, strength := 1.0, struck: RCRobot = null, part: RCGrid.Block = null, on: RCCells = null, cell := -1, splash := strength, tier := 0) -> int:
	var destroyed := -1
	for target in entries:
		if target.robot and not _covered(target.robot.middle(), where, shooter):
			destroyed = maxi(destroyed, target.robot.blast(where, tune.plasma_radius, tune.plasma_damage * splash, 3.0, 0.4, shooter,
				part if target.robot == struck else null, tune.plasma_direct * strength, tier))
	for one in cells:
		destroyed = maxi(destroyed, one.blast(where, tune.plasma_radius, tune.plasma_damage * splash, shooter, cell if one == on else -1, tune.plasma_direct * strength))
	return destroyed

# --- Robots to fight ---

# Adds a part unless something's there already. Wheels and hoverblades stick out from the block beside them. Blocks can be painted for as
# long as they're here: -1 leaves them their tier's colour, as they always are once they've been saved or sent.
static func _add(d: RCDesign, x: int, y: int, z: int, type: int, color: int) -> void:
	var cell := Vector3i(x, y, z - 1) # the pilot seat stands on the bottom deck
	if d.blocks.has(cell) or d.covered.get(cell, []).has(d.blocks[RCGrid.PILOT_CELL]):
		return
	var rot := 0
	if RCGrid.is_side_mounted(type):
		for out: Vector3i in RCGrid.DIRS:
			if out.z == 0 and not (type == Part.WHEEL and out.y == 0) and d.blocks.has(cell - out) and RCGrid.is_structural(d.blocks[cell - out].type):
				rot = RCGrid.make_rotation(out, 0)
	var block := RCGrid.Block.new(cell, type, 0, rot)
	if RCGrid.takes_accent(block.type):
		block.color = color
	else:
		block.own_paint = color
	d.add(block)

static func _fill(d: RCDesign, from: Vector3i, to: Vector3i, type: int, color: Callable) -> void:
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for z in range(from.z, to.z + 1):
				_add(d, x, y, z, type, color.call(x, y, z))

static func _plain(color: int) -> Callable:
	return func(_x: int, _y: int, _z: int) -> int: return color

## A big wheeled tank: two decks, a turret, a sloped nose and six wheels.
static func _heavy_tank() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-4, -2, 1), Vector3i(4, 2, 2), Part.CUBE, _plain(-1))
	_fill(d, Vector3i(5, -2, 1), Vector3i(5, 2, 2), Part.WEDGE, _plain(-1))
	_fill(d, Vector3i(-1, -1, 3), Vector3i(1, 1, 4), Part.CUBE, _plain(-1))
	_add(d, 1, -1, 5, Part.PLASMA, 7)
	_add(d, 1, 1, 5, Part.PLASMA, 7)
	for x in [-3, 0, 3]:
		for y in [-3, 3]:
			_add(d, x, y, 1, Part.WHEEL, 7)
	return d

## The targets to test on. A big standing square, one block thick, on a foot that holds it up, with the seat behind it.
static func _wall() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-3, -3, 1), Vector3i(1, 3, 1), Part.CUBE, _plain(0))
	_fill(d, Vector3i(2, -7, 1), Vector3i(2, 7, 15), Part.CUBE, func(_x: int, y: int, z: int) -> int: return 0 if posmod(y + z, 2) == 0 else 4)
	return d

## A block of one tier's cubes, in that tier's colour, with "T1" to "T5" on its front and back in painted cubes. It's chequered
## everywhere else, and right through, to show how big a hole is. The seat's towards the back, so there are cubes to get through first.
const LETTERS := { "T": ["###", ".#.", ".#.", ".#.", ".#."], "1": [".#.", "##.", ".#.", ".#.", "###"], "2": ["###", "..#", "###", "#..", "###"],
	"3": ["###", "..#", "###", "..#", "###"], "4": ["#.#", "#.#", "###", "..#", "..#"], "5": ["###", "#..", "###", "..#", "###"] }
static func _tier_block(tier: int) -> RCDesign:
	var d := RCDesign.new()
	var ink := 7 if tier < 4 else 0 # black, or white on the dark ones
	var other := 7 if tier < 5 else 0 # the rest of the chequers
	_fill(d, Vector3i(-2, -4, 1), Vector3i(4, 4, 7), RCTiers.kind(Part.CUBE, tier), func(x: int, y: int, z: int) -> int:
		if x > -2 and x < 4:
			return -1 if posmod(x + y + z, 2) == 0 else other
		var across := 3 - y * signi(x) # from the left of the "T", as you look at that side
		var down := 6 - z
		if down < 0 or down > 4 or across < 0 or across > 6 or across == 3:
			return -1
		var letter: Array = LETTERS["T" if across < 3 else str(tier)]
		return ink if letter[down][across % 4] == "#" else -1)
	return d

## And a big solid cube, with the seat inside it. Their chequers show how big a hole is.
static func _cube() -> RCDesign:
	var d := RCDesign.new()
	_fill(d, Vector3i(-5, -5, 1), Vector3i(5, 5, 11), Part.CUBE, func(x: int, y: int, z: int) -> int: return 0 if posmod(x + y + z, 2) == 0 else 2)
	return d
