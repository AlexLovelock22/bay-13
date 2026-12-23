class_name RCSurge
extends MeshInstance3D
## Lightning running out over a robot from a part a tesla blade has bitten, along the parts its damage goes to
## (RCRobot.surge). It's only for show: each computer works it out for itself.

const LIFE := 0.6 # seconds
const MOST := 90 # threads
const OUT := 0.60 # cells from a part's middle: just clear of its face
const STEPS := 5 # bends in each half of a thread

static var _looks := {} # hostile or not -> material

var _age := 0.0

## Null if there's nothing to run over.
static func over(design: RCDesign, from: RCGrid.Block, reach: int, hostile: bool) -> RCSurge:
	var inner := [[Vector3(from.cell), _face(design, from.cell, Vector3i(0, 0, 1))]] # where each thread could come from: a cell, and which face of it
	var threads := []
	var seen := { from: true }
	var ring := [from]
	for far in reach:
		ring = design.next_to(ring, seen)
		var here := []
		for block: RCGrid.Block in ring:
			var cell := Vector3(block.cell)
			var nearest: Array = inner[0]
			for one: Array in inner:
				if cell.distance_squared_to(one[0]) < cell.distance_squared_to(nearest[0]):
					nearest = one
			var face := _face(design, block.cell, nearest[1])
			if not face: # boxed in
				continue
			var beside: Array = []
			for one: Array in here:
				if cell.distance_squared_to(one[0]) < 2.5 and (not beside or cell.distance_squared_to(one[0]) < cell.distance_squared_to(beside[0])):
					beside = one
			here.append([cell, face])
			threads.append([nearest, here[-1], far])
			if beside: # so it's a web, not just spokes
				threads.append([beside, here[-1], far + 0.5])
		if here:
			inner = here
	if not threads:
		return null
	if threads.size() > MOST:
		threads.shuffle()
		threads.resize(MOST)
	var made := RCSurge.new()
	made.mesh = _weave(threads)
	made.material_override = _look(hostile)
	made.cast_shadow = SHADOW_CASTING_SETTING_OFF
	made.layers = RCBuilder.ROBOT_LAYER
	made.extra_cull_margin = 0.5
	return made

# A side of a cell with no block against it: that way, if it can be. Zero if there's none.
static func _face(design: RCDesign, cell: Vector3i, rather: Vector3i) -> Vector3i:
	for way: Vector3i in [rather, Vector3i(0, 0, 1), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, -1)]:
		if way and not design.blocks.has(cell + way):
			return way
	return Vector3i.ZERO

static func _weave(threads: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for thread: Array in threads:
		var from: Vector3 = thread[0][0] + Vector3(thread[0][1]) * OUT
		var to: Vector3 = thread[1][0] + Vector3(thread[1][1]) * OUT
		var bend := (from + to) / 2.0
		if thread[0][1] != thread[1][1]: # round the corner, not through it
			bend = thread[1][0] + Vector3(thread[0][1] + thread[1][1]) * OUT
		var points: Array[Vector3] = []
		for i in STEPS * 2 + 1:
			var t := float(i) / STEPS
			points.append(RCGrid.cell_to_godot(from.lerp(bend, t) if t < 1.0 else bend.lerp(to, t - 1.0)))
		var own := randf()
		for i in points.size() - 1:
			var along := (points[i + 1] - points[i]).normalized()
			var off := (RCGrid.TO_GODOT * Vector3(thread[0][1] + thread[1][1])).normalized() if thread[0][1] != -thread[1][1] else RCGrid.TO_GODOT * Vector3(thread[1][1])
			for corner: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, 1)]:
				var t := float(i + corner.y) / (points.size() - 1)
				st.set_normal(along)
				st.set_color(Color(off.x, off.y, off.z) * 0.5 + Color(0.5, 0.5, 0.5))
				st.set_uv(Vector2(corner.x, t))
				st.set_uv2(Vector2(thread[2] + t, own))
				st.add_vertex(points[i + corner.y])
	return st.commit()

static func _look(hostile: bool) -> ShaderMaterial:
	if not _looks.has(hostile):
		var look := ShaderMaterial.new()
		look.shader = preload("res://build/surge.gdshader")
		look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
		look.set_shader_parameter("tint", RCEffects.HOSTILE if hostile else RCBlades.BLUE)
		_looks[hostile] = look
	return _looks[hostile]

func _process(delta: float) -> void:
	_age += delta / LIFE
	if _age >= 1.0:
		queue_free()
	set_instance_shader_parameter("age", _age)
