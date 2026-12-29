class_name RCHitView
extends Node3D
## F4 while driving, in a match or the test area: what shots and robots really hit, drawn over what you see. It doesn't show through anything.
##   green: wheels, hoverblades, legs and thrusters    orange: guns    blue: blocks, rods and the seat    red: a part shots can't find, which is a bug
##   yellow: what's left of towers and reactors    white: everything solid on the map near you, but for the ground
## Robots' are what RCRobot.raycast() goes by, which is what shots do (RCGrid.targets, and RCMovingHits for guns and legs). While building, F4 shows the room parts take up instead (RCShapeView).

const Block = RCGrid.Block
const NEAR := 120.0 # metres from the camera that solid things are drawn to
const LOOK_EVERY := 0.1 # seconds between seeing what's changed
const AT_ONCE := 25 # new outlines at a time, as working one out takes a moment
const SOLID := Color(1.0, 1.0, 1.0)
const CELLS := Color(1.0, 0.85, 0.15)

static var _meshes := {} # a part's kind and which way it's turned -> its mesh
static var _outlines := {} # a solid thing's shape -> its mesh

var _arena: RCArena
var _robots := {} # robot -> { node, parts: which it had when it was drawn }
var _towers := {} # RCCells -> its MultiMeshInstance3D
var _solids := [] # [CollisionShape3D, how far it reaches from its middle] each
var _counted := [] # what was there when they were last listed
var _near := {} # CollisionShape3D -> its MeshInstance3D
var _until_look := 0.0

func _init(arena: RCArena) -> void:
	_arena = arena
	process_priority = 90 # after the robots have moved

func _exit_tree() -> void:
	_outlines.clear() # the map's shapes go with it

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	camera.cull_mask |= RCShapeView.LAYER # it's left out in the garage
	_until_look -= delta
	var look := _until_look <= 0.0
	if look:
		_until_look = LOOK_EVERY
		_find_solids()
		_show_near(camera.global_position)
		_show_towers()
	_show_robots(look)
	for shape: Variant in _near:
		if is_instance_valid(shape):
			_near[shape].global_transform = shape.global_transform # some turn

# --- Robots ---

func _show_robots(look: bool) -> void:
	var here := {}
	for entry in _arena.entries:
		var robot := entry.robot
		if not robot:
			continue
		here[robot] = true
		if look or not _robots.has(robot):
			var parts := robot.health.keys()
			if not _robots.has(robot) or _robots[robot].parts != parts:
				if _robots.has(robot):
					_robots[robot].node.queue_free()
				_robots[robot] = { node = _draw_robot(robot), parts = parts, movers = [] }
				_add_movers(robot, _robots[robot])
		_robots[robot].node.global_transform = robot.at
		_robots[robot].node.visible = not robot.unseen
		_move(robot, _robots[robot].movers)
	for robot: Variant in _robots.keys():
		if not here.has(robot):
			_robots[robot].node.queue_free()
			_robots.erase(robot)

func _draw_robot(robot: RCRobot) -> Node3D:
	var whole := Node3D.new()
	var places := {} # [mesh, colour] -> where each one is
	for block: Block in robot.health:
		if RCMovingHits.moves(block.type):
			continue
		var plain := block.type == RCGrid.Part.PILOT or RCGrid.is_structural(block.type) or RCGrid.is_rod(block.type)
		var color := RCShapeView.REST if plain else RCShapeView.GUNS if RCGrid.is_weapon(block.type) else RCShapeView.MOVES
		if not robot.design.in_bounds(block.cell):
			color = RCShapeView.CLASH
		places.get_or_add([_mesh_of(block), color], []).append(RCGrid.cell_to_godot(Vector3(block.cell)))
	for what: Array in places:
		var node := _many(what[0], places[what])
		_dress(node, what[1], 0.12)
		whole.add_child(node)
	add_child(whole)
	return whole

# Guns and legs are boxes that go where their pieces do: a small cube each, stretched.
func _add_movers(robot: RCRobot, drawn: Dictionary) -> void:
	for guns: bool in [true, false]:
		var some := robot.moving.movers.filter(func(one: RCMovingHits.Mover) -> bool: return (one.gun != null) == guns and robot.health.has(one.block))
		if not some:
			continue
		var places := []
		for one: RCMovingHits.Mover in some:
			for box in one.boxes:
				places.append(Vector3.ZERO)
		var node := _many(_mesh_of(Block.new(Vector3i.ZERO, RCGrid.Part.CUBE)), places)
		node.custom_aabb = AABB(Vector3.ONE * -20.0, Vector3.ONE * 40.0)
		_dress(node, RCShapeView.GUNS if guns else RCShapeView.MOVES, 0.12)
		drawn.node.add_child(node)
		drawn.movers.append([node.multimesh, some])

static func _move(robot: RCRobot, movers: Array) -> void:
	for pair: Array in movers:
		var i := 0
		for one: RCMovingHits.Mover in pair[1]:
			var places := robot.moving.placed(one)
			for k in places.size():
				pair[0].set_instance_transform(i, places[k] * Transform3D(Basis.from_scale(one.boxes[k].size / RCGrid.CELL), one.boxes[k].get_center()))
				i += 1

static func _many(mesh: Mesh, places: Array) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, Transform3D(Basis(), places[i]))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	return node

static func _dress(node: GeometryInstance3D, color: Color, fill: float) -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/shape_view.gdshader")
	look.set_shader_parameter("color", color)
	look.set_shader_parameter("fill", fill)
	look.set_shader_parameter("nearer", 0.996)
	node.material_override = look
	node.layers = RCShapeView.LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# The very planes a shot's tested against, as a mesh in metres.
static func _mesh_of(block: Block) -> Mesh:
	var key := block.kind * 64 + block.rot
	if not _meshes.has(key):
		var faces := PackedVector3Array()
		var lines := PackedVector3Array()
		for hull: Array in RCGrid.targets(block.kind, block.rot):
			var planes: Array[Plane] = []
			planes.assign(hull)
			var corners := Array(Geometry3D.compute_convex_mesh_points(planes))
			for plane in planes:
				var rim := corners.filter(func(p: Vector3) -> bool: return absf(plane.distance_to(p)) < 0.002)
				if rim.size() < 3:
					continue
				var middle: Vector3 = rim.reduce(func(sum: Vector3, p: Vector3) -> Vector3: return sum + p, Vector3.ZERO) / rim.size()
				var from: Vector3 = rim[0] - middle
				rim.sort_custom(func(a: Vector3, b: Vector3) -> bool: return from.signed_angle_to(a - middle, plane.normal) < from.signed_angle_to(b - middle, plane.normal))
				for i in rim.size():
					var a: Vector3 = RCGrid.TO_GODOT * (rim[i] * RCGrid.CELL)
					var b: Vector3 = RCGrid.TO_GODOT * (rim[(i + 1) % rim.size()] * RCGrid.CELL)
					faces.append_array([RCGrid.TO_GODOT * (middle * RCGrid.CELL), a, b])
					lines.append_array([a, b])
		_meshes[key] = RCShapeView._mesh(faces, lines)
	return _meshes[key]

# --- Towers and reactors ---

# Shots hit their cells, which are balls.
func _show_towers() -> void:
	for one: Variant in _towers.keys():
		_towers[one].queue_free()
	_towers.clear()
	var camera := get_viewport().get_camera_3d().global_position
	for one in _arena.cells:
		if one.middle().distance_to(camera) > NEAR * 2.0:
			continue
		var places := []
		for i in one.health.size():
			if one.health[i] > 0.0:
				places.append(one.places[i])
		if not places:
			continue
		var ball := SphereMesh.new()
		ball.radius = one.size
		ball.height = one.size * 2.0
		ball.radial_segments = 12
		ball.rings = 6
		var node := _many(ball, places)
		_dress(node, CELLS, 0.1)
		add_child(node)
		node.global_position = one.middle()
		_towers[one] = node

# --- Everything solid ---

func _find_solids() -> void:
	var now := [_arena._solid.get_child_count(), _arena.get_child_count(), _arena.cells.duplicate()]
	if now == _counted:
		return
	_counted = now
	_solids.clear()
	for shape: CollisionShape3D in _arena.find_children("*", "CollisionShape3D", true, false):
		var on := shape.get_parent() as CollisionObject3D
		if on and not on is RigidBody3D and on.collision_layer & RCRobot.WORLD_LAYER and shape.shape and not shape.shape is HeightMapShape3D:
			_solids.append([shape, _reach(shape.shape)])

static func _reach(shape: Shape3D) -> float:
	if shape is BoxShape3D:
		return shape.size.length() / 2.0
	if shape is SphereShape3D:
		return shape.radius
	if shape is CylinderShape3D:
		return Vector2(shape.radius, shape.height / 2.0).length()
	var points: PackedVector3Array = shape.points if shape is ConvexPolygonShape3D else shape.get_faces() if shape is ConcavePolygonShape3D else PackedVector3Array()
	var most := 0.0
	for point in points:
		most = maxf(most, point.length_squared())
	return sqrt(most)

func _show_near(from: Vector3) -> void:
	var here := {}
	var made := 0
	for one: Array in _solids:
		if not is_instance_valid(one[0]):
			continue
		var shape: CollisionShape3D = one[0]
		if shape.disabled or shape.global_position.distance_to(from) - one[1] > NEAR:
			continue
		here[shape] = true
		if _near.has(shape) or made >= AT_ONCE:
			continue
		made += 1
		var node := MeshInstance3D.new()
		node.mesh = _outline(shape.shape)
		_dress(node, SOLID, 0.6)
		add_child(node)
		_near[shape] = node
	for shape: Variant in _near.keys():
		if not here.has(shape):
			_near[shape].queue_free()
			_near.erase(shape)

# Godot's own drawing of a shape, but only its lines.
static func _outline(shape: Shape3D) -> Mesh:
	if not _outlines.has(shape):
		var made := ArrayMesh.new()
		var whole := shape.get_debug_mesh()
		for i in whole.get_surface_count():
			if whole.surface_get_primitive_type(i) == Mesh.PRIMITIVE_LINES:
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = whole.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				made.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
		_outlines[shape] = made
	return _outlines[shape]
