class_name RCShapeView
extends Node3D
## F4 while building, and F1 leaves only this on: the room each part really takes up (RCShapes), drawn over the robot. Two parts fit if these don't overlap, and a gun's yellow counts too.
##   green: wheels, hoverblades, legs and thrusters    orange: guns, with all they swing through in yellow
##   blue: blocks, rods and the seat    white: the part in your hand    red: where that would go through something

const Block = RCGrid.Block
const FINE := RCShapes.FINE
const LAYER := 1 << 14 # its own, as F1 hides the other helpers but not this
const MOVES := Color(0.15, 1.0, 0.35)
const GUNS := Color(1.0, 0.45, 0.08)
const REST := Color(0.25, 0.55, 1.0)
const HELD := Color(1.0, 1.0, 1.0)
const SWING := Color(1.0, 0.85, 0.15)
const CLASH := Color(1.0, 0.05, 0.03)

static var _meshes := {} # RCShapes' key -> its mesh
static var _swept := {}  # gun and which way is up -> all it swings through

var _drawn: Array[MultiMeshInstance3D] = []
var _held := MeshInstance3D.new()
var _mirrored := MeshInstance3D.new()
var _clash := MeshInstance3D.new()
var _swing := MeshInstance3D.new() # of a gun in hand
var _showing := [] # what's in hand and where, as last drawn

func _init() -> void:
	for one: MeshInstance3D in [_held, _mirrored, _clash]:
		_dress(one, CLASH if one == _clash else HELD, 0.75 if one == _clash else 0.12, 0.5 if one == _clash else 0.997) # red: in front of everything
		add_child(one)
	_clash.material_override.render_priority = 1
	_dress(_swing, SWING, 0.03, 0.998)
	add_child(_swing)

func _dress(node: GeometryInstance3D, color: Color, fill: float, nearer: float) -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/shape_view.gdshader")
	look.set_shader_parameter("color", color)
	look.set_shader_parameter("fill", fill)
	look.set_shader_parameter("nearer", nearer)
	node.material_override = look
	node.layers = LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Draws every part of a robot.
func show_robot(design: RCDesign) -> void:
	_showing = []
	for old in _drawn:
		old.queue_free()
	_drawn.clear()
	var places := {} # mesh -> [where each one is, colour, how solid]
	for block: Block in design.blocks.values():
		var plain := block.type == RCGrid.Part.PILOT or RCGrid.is_structural(block.type) or RCGrid.is_rod(block.type)
		var color := REST if plain else GUNS if RCGrid.is_weapon(block.type) else MOVES
		var where := RCGrid.cell_to_godot(Vector3(block.cell))
		places.get_or_add(_mesh_of(block), [[], color, 0.05 if plain else 0.16])[0].append(where)
		if RCGrid.WEAPON_REACH.has(block.type):
			places.get_or_add(_swing_of(block), [[], SWING, 0.03])[0].append(where)
	for mesh: Mesh in places:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = places[mesh][0].size()
		for i in many.instance_count:
			many.set_instance_transform(i, Transform3D(Basis(), places[mesh][0][i]))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		_dress(node, places[mesh][1], places[mesh][2], 0.998)
		add_child(node)
		_drawn.append(node)

## Whether the part in hand would go through something.
func is_clashing() -> bool:
	return _clash.visible

## Draws the part in hand, its mirror image, and where they'd go through something. Either can be null.
func show_held(design: RCDesign, held: Block, mirrored: Block) -> void:
	var now := [held.cell, held.kind, held.rot] if held else [null]
	if mirrored:
		now.append_array([mirrored.cell, mirrored.rot])
	if now == _showing: # working it out for a gun is too slow to do every time the view moves
		return
	_showing = now
	_swing.visible = held != null and RCGrid.WEAPON_REACH.has(held.type)
	if _swing.visible:
		_swing.mesh = _swing_of(held)
		_swing.position = RCGrid.cell_to_godot(Vector3(held.cell))
	var through := {}
	for pair: Array in [[_held, held], [_mirrored, mirrored]]:
		var block: Block = pair[1]
		pair[0].visible = block != null
		if not block:
			continue
		pair[0].mesh = _mesh_of(block)
		pair[0].position = RCGrid.cell_to_godot(Vector3(block.cell))
		var shape := RCShapes.of(block)
		_overlap(through, design, block.cell, shape)
		_overlap(through, design, block.cell, RCShapes.swing_of(block), true) # what its gun would hit
		shape = RCShapes.whole(block)
		for weapon: Block in design.weapons.values():
			var swing := RCShapes.swing_of(weapon)
			for at: Vector3i in shape:
				var c := block.cell + at
				if swing.has(c - weapon.cell):
					_add_overlap(through, c, shape[at], swing[c - weapon.cell])
	_clash.visible = not through.is_empty()
	if through:
		_clash.mesh = _build(through)

# Adds where some room goes through a robot's parts.
static func _overlap(through: Dictionary, design: RCDesign, cell: Vector3i, room: Dictionary, whole := false) -> void:
	for at: Vector3i in room:
		var c := cell + at
		for other: Block in design.covered.get(c, []):
			_add_overlap(through, c, room[at], (RCShapes.whole(other) if whole else RCShapes.of(other))[c - other.cell])

static func _add_overlap(through: Dictionary, c: Vector3i, one: PackedInt64Array, other: PackedInt64Array) -> void:
	if not RCShapes.clash(one, other):
		return
	var both: PackedInt64Array = through.get(c, PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0]))
	for z in FINE:
		both[z] |= one[z] & other[z]
	through[c] = both

static func _mesh_of(block: Block) -> Mesh:
	var key := RCTiers.shape(block.kind) * 32 + block.rot
	if not _meshes.has(key):
		_meshes[key] = _build_slope(block) if block.type in RCShapes.SLOPES else _build(RCShapes.of(block))
	return _meshes[key]

static func _swing_of(weapon: Block) -> Mesh:
	var key := [RCTiers.shape(weapon.kind), RCGrid.rotation_up(weapon.rot)]
	if not _swept.has(key):
		_swept[key] = _build(RCShapes.swing_of(weapon))
	return _swept[key]

## A block with a slope, as it really is: in small cubes it'd be all steps.
static func _build_slope(block: Block) -> ArrayMesh:
	var corners: Array[Vector3] = []
	for x: float in [-0.5, 0.5]:
		for y: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				corners.append(Vector3(x, y, z))
	var faces := PackedVector3Array()
	var lines := PackedVector3Array()
	var planes: Array = RCGrid.hulls(block.kind, block.rot)[0]
	for plane: Plane in planes:
		var rim := corners.filter(func(p: Vector3) -> bool: return absf(plane.distance_to(p)) < 0.01 and planes.all(func(other: Plane) -> bool: return other.distance_to(p) < 0.01))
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
	return _mesh(faces, lines)

## A mesh of all the small cubes some cells fill: the outside faces, joined into strips, and lines along the edges.
static func _build(cells: Dictionary) -> ArrayMesh:
	var filled := {}
	for c: Vector3i in cells:
		var shape: PackedInt64Array = cells[c]
		for z in FINE:
			for y in FINE:
				var row := shape[z] >> (FINE * y) & 255
				for x in FINE:
					if row >> x & 1:
						filled[c * FINE + Vector3i(x, y, z)] = true
	var faces := PackedVector3Array()
	var lines := PackedVector3Array()
	for d in RCGrid.DIRS:
		var along := Vector3i(absi(d.y) + absi(d.z), absi(d.x), 0)
		var across := Vector3i(0, absi(d.z), absi(d.x) + absi(d.y))
		for v: Vector3i in filled:
			if filled.has(v + d):
				continue
			var corner := v + d.max(Vector3i.ZERO)
			for edge: Array in [[-across, corner, along], [across, corner + across, along], [-along, corner, across], [along, corner + along, across]]:
				if not _shows(filled, v + edge[0], d):
					lines.append(_point(edge[1]))
					lines.append(_point(edge[1] + edge[2]))
			if _shows(filled, v - along, d): # part of a strip that's been started
				continue
			var long := 1
			while _shows(filled, v + along * long, d):
				long += 1
			var a := _point(corner)
			var b := _point(corner + along * long)
			var c := _point(corner + along * long + across)
			var e := _point(corner + across)
			faces.append_array([a, b, c, a, c, e])
	return _mesh(faces, lines)

static func _mesh(faces: PackedVector3Array, lines: PackedVector3Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not faces:
		return mesh
	for one: Array in [[faces, Mesh.PRIMITIVE_TRIANGLES, 0.0], [lines, Mesh.PRIMITIVE_LINES, 1.0]]:
		var which := PackedVector2Array() # tells the shader which it's drawing
		which.resize(one[0].size())
		which.fill(Vector2(one[2], 0))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = one[0]
		arrays[Mesh.ARRAY_TEX_UV] = which
		mesh.add_surface_from_arrays(one[1], arrays)
	return mesh

static func _shows(filled: Dictionary, v: Vector3i, d: Vector3i) -> bool:
	return filled.has(v) and not filled.has(v + d)

## A small cube's corner, from the middle of its part's own cell, in metres.
static func _point(corner: Vector3i) -> Vector3:
	return RCGrid.TO_GODOT * ((Vector3(corner) / FINE - Vector3(0.5, 0.5, 0.5)) * RCGrid.CELL)
