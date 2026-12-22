class_name RCProps
## The small things that stand about in a yard: containers, a fuel tank and oil drums (tools/make_props.py). RCProps.put() stands one
## anywhere in an arena, with what robots bump into: plain boxes and cylinders. Their origins are on the ground, under the middle.
##
##   RCProps.put(arena, "Container", Transform3D(Basis(Vector3.UP, 0.3), Vector3(140, ground, -58)), RCProps.RUST)
##
##   Container      21 x 10.2 x 9.9 (long, high, wide). Its doors are at +x. They stack every 10.15, STACK
##   ContainerOpen  the same, but hollow, with its doors hanging open, a ramp up to its floor (4 further out) and its -z side stove in.
##                  Inside it's 8.2 wide and 8.7 high: room to drive in
##   Tank           18.3 x 9.5 x 7.7, its pump at -x and its ladder at +x
##   Drum           1.9 high and 1.3 across. DrumBeaten is the same with dents
##   Pallet         3 x 0.3 x 3. DrumPallet has five drums on it, 4.1 high, and DrumSpill's five have been knocked about, 5 x 3.3

const KIT := "res://maps/props/props.glb"
const PALE := Color(0.798, 0.788, 0.761) ## The guns' and the hangar's off-white.
const RUST := Color(0.49, 0.20, 0.145) ## These three are what containers come in.
const BLUE := Color(0.30, 0.38, 0.43)
const OCHRE := Color(0.63, 0.46, 0.20) ## Near the ship's.
const OLIVE := Color(0.42, 0.44, 0.33)

const STACK := 10.15 ## How far up the next container goes.

## How much bigger each is than it was modelled, as in tools/export_props.py. The rest are 2. What's below is as modelled.
const BIGGER := { "Container": 3.5, "ContainerOpen": 3.5, "Tank": 2.8 }
## What each is to bump into: boxes, from one corner to the other, and cylinders, as [middle, radius, height, which way it lies].
const BOXES := {
	"Container": [[Vector3(-2.96, 0, -1.355), Vector3(2.96, 2.88, 1.355)]],
	"ContainerOpen": [[Vector3(-2.96, 0, -1.355), Vector3(2.96, 0.27, 1.355)], [Vector3(-2.96, 2.76, -1.355), Vector3(2.96, 2.88, 1.355)], [Vector3(-2.96, 0, -1.355), Vector3(-2.78, 2.88, 1.355)],
		[Vector3(-2.96, 0, 1.17), Vector3(2.96, 2.88, 1.355)], [Vector3(-2.96, 0, -1.355), Vector3(2.96, 2.88, -1.15)]],
	"Tank": [[Vector3(-3.03, 0, -1.13), Vector3(3.03, 0.3, 1.13)], [Vector3(-3.13, 0.28, -0.56), Vector3(-2.4, 1.36, 0.56)], [Vector3(-1.68, 0.25, -1.36), Vector3(-1.16, 1.56, 1.36)],
		[Vector3(1.16, 0.25, -1.36), Vector3(1.68, 1.56, 1.36)], [Vector3(-0.98, 2.8, -0.46), Vector3(0.98, 3.0, 0.46)], [Vector3(-0.43, 2.9, -0.43), Vector3(0.43, 3.28, 0.43)]],
	"Pallet": [[Vector3(-0.76, 0, -0.76), Vector3(0.76, 0.155, 0.76)]],
	"DrumPallet": [[Vector3(-0.76, 0, -0.76), Vector3(0.76, 0.155, 0.76)]],
}
const CYLINDERS := {
	"Tank": [[Vector3(0, 1.82, 0), 1.16, 5.3, Vector3.RIGHT], [Vector3(3.10, 1.45, 0), 0.10, 1.85, Vector3.UP]],
	"Drum": [[Vector3(0, 0.475, 0), 0.325, 0.95, Vector3.UP]],
	"DrumBeaten": [[Vector3(0, 0.475, 0), 0.325, 0.95, Vector3.UP]],
	"DrumPallet": [[Vector3(0.02, 1.58, 0.02), 0.325, 0.95, Vector3.UP], [Vector3(-0.37, 0.63, 0.36), 0.325, 0.95, Vector3.UP], [Vector3(0.35, 0.63, 0.38), 0.325, 0.95, Vector3.UP],
		[Vector3(0.37, 0.63, -0.35), 0.325, 0.95, Vector3.UP], [Vector3(-0.34, 0.63, -0.37), 0.325, 0.95, Vector3.UP]],
	"DrumSpill": [[Vector3(-0.62, 0.475, -0.30), 0.325, 0.95, Vector3.UP], [Vector3(0.06, 0.475, -0.52), 0.325, 0.95, Vector3.UP], [Vector3(-0.42, 0.475, 0.42), 0.325, 0.95, Vector3.UP],
		[Vector3(0.774, 0.326, 0.327), 0.325, 0.95, Vector3(0.914, 0, -0.407)], [Vector3(1.012, 0.326, -0.246), 0.325, 0.95, Vector3(0.616, 0, 0.788)]],
}
## The open container's doors: where they're hung, and how far round they've swung, in degrees.
const DOORS := [[1.22, 112.0], [-1.22, 97.0]]

static var _meshes := {}
static var _looks := {}

## Stands one there. `paint` is for all but the drums on DrumPallet and DrumSpill, which have colours of their own: leave those PALE.
static func put(arena: RCArena, what: String, where: Transform3D, paint := PALE) -> void:
	if arena.fx.draws:
		arena.add_child(show_one(what, where, paint))
	add_solid(arena._solid, what, where)

## One of everything, around where you start in the yard, to look over. ONLY FOR REVIEW: build/drive.gd calls it, and both can go.
## They're put away in a match.
static func review(arena: RCArena, on: bool) -> void:
	if not arena.has_meta("review"):
		if not on:
			return
		var had := arena.get_children() + arena._solid.get_children()
		_put_review(arena)
		arena.set_meta("review", (arena.get_children() + arena._solid.get_children()).filter(func(node: Node) -> bool: return not node in had))
	for node: Node3D in arena.get_meta("review"):
		node.visible = on
		if node is CollisionShape3D:
			node.disabled = not on

static func _put_review(arena: RCArena) -> void:
	for one: Array in [["Container", Vector2(-203, -27.5), PI / 2.0 + 0.03, RUST, 0.0], ["Container", Vector2(-202.8, -27), PI / 2.0 - 0.05, OCHRE, STACK], ["ContainerOpen", Vector2(-223, 28), PI / 2.0 - 0.08, BLUE, 0.0],
			["Tank", Vector2(-203, 26.5), -PI / 2.0 + 0.06, PALE, 0.0], ["DrumPallet", Vector2(-191.5, -4.5), 0.3, PALE, 0.0], ["DrumSpill", Vector2(-192, 4), 0.8, PALE, 0.0],
			["Drum", Vector2(-192.5, -8.2), 0.0, OLIVE, 0.0], ["DrumBeaten", Vector2(-190.7, -8.8), 2.0, RUST, 0.0]]:
		var at: Vector2 = one[1]
		put(arena, one[0], Transform3D(Basis(Vector3.UP, one[2]), Vector3(at.x, RCRiver.ground(at.x, at.y) + one[4], at.y)), one[3])

## Only how it looks.
static func show_one(what: String, where: Transform3D, paint := PALE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _mesh(what)
	node.transform = where
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for i in node.mesh.get_surface_count():
		node.set_surface_override_material(i, _look(node.mesh.surface_get_material(i).resource_name, paint))
	return node

## Only what's bumped into.
static func add_solid(to: CollisionObject3D, what: String, where: Transform3D) -> void:
	var big: float = BIGGER.get(what, 2.0)
	for box: Array in BOXES.get(what, []):
		_add_box(to, where, big, Transform3D(Basis(), (box[0] + box[1]) / 2.0), box[1] - box[0])
	for round_: Array in CYLINDERS.get(what, []):
		var shape := CylinderShape3D.new()
		shape.radius = round_[1] * big
		shape.height = round_[2] * big
		RCRobot.add_shape(to, shape, where * Transform3D(Basis(Quaternion(Vector3.UP, (round_[3] as Vector3).normalized())), round_[0] * big))
	if what == "ContainerOpen":
		_add_box(to, where, big, Transform3D(Basis(Vector3.BACK, -0.2065), Vector3(3.49, 0.099, 0)), Vector3(1.19, 0.10, 2.18)) # its ramp
		for one: Array in DOORS:
			var turn := deg_to_rad(one[1])
			var out := Vector3(sin(turn), 0, -signf(one[0]) * cos(turn)) # from the hinge along the door
			_add_box(to, where, big, Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), Vector3(2.86, 1.49, one[0]) + out * 0.6), Vector3(1.19, 2.36, 0.14))

static func _add_box(to: CollisionObject3D, where: Transform3D, big: float, at: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size * big
	RCRobot.add_shape(to, shape, where * Transform3D(at.basis, at.origin * big))

static func _mesh(what: String) -> Mesh:
	if _meshes.is_empty():
		var kit: Node = load(KIT).instantiate()
		for node: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(node.name)] = node.mesh
		kit.free()
	return _meshes[what]

# Each colour of each is one material, shared by all that have it.
static func _look(skin: String, paint: Color) -> Material:
	var key := [skin, paint]
	if not _looks.has(key):
		if skin == "VOID":
			_looks[key] = RCModels.lit(Color(0.01, 0.01, 0.01), 0.0, 0.95)
		elif skin == "GLOW":
			_looks[key] = RCModels.glowing(RCModels.BLUE, 1.6)
		else:
			var look := ShaderMaterial.new()
			look.shader = preload("res://maps/props/prop.gdshader")
			for map: String in ["color", "orm", "normal"]:
				look.set_shader_parameter(map + "_map", load("res://maps/props/%s_%s.png" % [skin.to_lower(), map]))
			look.set_shader_parameter("detail_map", preload("res://hangar/detail.png"))
			look.set_shader_parameter("paint", paint)
			_looks[key] = look
	return _looks[key]
