class_name RCMotion
extends RefCounted
## How a part moves, drawn as arcs with arrows round it when you look at one while building, instead of a box. Wheels, legs and thrusters so far. Guns have a
## ring of their own (RCBuilder).

const THICK := 0.008 # metres, from the middle of a line to its edge
const ARROW := Vector2(0.032, 0.085) # how wide each side, and how long
const ROLL := 0.11 # metres from a wheel's tyre to the arc over it
const ROLL_EACH_WAY := 50.0 # degrees
const ROLL_OUT := 0.076 # and how far in from the tyre's outer edge: by the rim
const STEER := 0.05 # and from the tyre to the one it steers along, just outside the rim

const STEP := 0.469 # and from a leg's knee out to the arc it steps along
const PUSH := 0.6 # how far the arrow for a thruster's push comes out of its back, next to how long it is

static var _meshes := {}

static func has(type: int) -> bool:
	return type == RCGrid.Part.WHEEL or type == RCGrid.Part.LEG or RCGrid.is_thruster(type)

## The arcs for a part, round its model's middle. A wheel's rim faces -X, and a leg's knee and a thruster's nose +Z.
static func of(kind: int, steer_angle: float) -> Mesh:
	var type := RCTiers.part_of(kind)
	var key := [RCTiers.shape(kind), steer_angle]
	if not _meshes.has(key):
		var points := SurfaceTool.new()
		points.begin(Mesh.PRIMITIVE_TRIANGLES)
		if type == RCGrid.Part.LEG:
			var each_way := (RCGrid.LEG_GAP + 1) / 2.0 * RCGrid.CELL
			var leg := RCLegSize.of(kind)
			var out := leg.knee_at.x + STEP * leg.thick()
			_arc(points, Vector3.UP * leg.knee_at.y, Vector3.BACK, Vector3.RIGHT, out, asin(each_way / out))
		elif RCGrid.is_thruster(type):
			var box: AABB = RCModels.meshes[RCTiers.pieces(kind)[0]].get_aabb()
			var hole: Vector3 = RCTiers.own(kind, "thruster", RCModels.THRUSTERS[type]).nozzle
			_arrow(points, hole, Vector3(hole.x, hole.y, box.position.z - box.size.z * PUSH))
		else:
			var size := RCWheelSize.of(kind)
			_arc(points, Vector3.LEFT * (size.wide - ROLL_OUT), Vector3.UP, Vector3.BACK, size.radius + ROLL, deg_to_rad(ROLL_EACH_WAY))
			_arc(points, Vector3.ZERO, Vector3.LEFT, Vector3.BACK, size.radius + STEER, deg_to_rad(steer_angle))
		_meshes[key] = points.commit()
	return _meshes[key]

# A straight arrow along Z, with its point at the far end.
static func _arrow(points: SurfaceTool, from: Vector3, to: Vector3) -> void:
	var neck := to - (to - from).normalized() * ARROW.y
	var rings: Array = [[from, 0.0], [from, THICK], [neck, THICK], [neck, ARROW.x], [to, 0.0]]
	for i in rings.size() - 1:
		for side in 6:
			for one: Array in [[i, side], [i + 1, side], [i + 1, side + 1], [i, side], [i + 1, side + 1], [i, side + 1]]:
				var round_it: float = one[1] * TAU / 6.0
				points.add_vertex(rings[one[0]][0] + Vector3(cos(round_it), sin(round_it), 0) * rings[one[0]][1])

# An arc round a point, as far each way from one direction towards another, with an arrow at both ends.
static func _arc(points: SurfaceTool, middle: Vector3, top: Vector3, along: Vector3, radius: float, each_way: float) -> void:
	var across := top.cross(along)
	var tip := ARROW.y / radius # the arrows end where the movement does
	var rings: Array = [[-each_way, 0.0], [tip - each_way, ARROW.x], [tip - each_way, THICK]]
	for i in range(1, 24):
		rings.append([lerpf(tip - each_way, each_way - tip, i / 24.0), THICK])
	rings.append_array([[each_way - tip, THICK], [each_way - tip, ARROW.x], [each_way, 0.0]])
	for i in rings.size() - 1:
		for side in 6:
			var corners: Array[Vector3] = []
			for one: Array in [[rings[i], side], [rings[i + 1], side], [rings[i + 1], side + 1], [rings[i], side + 1]]:
				var out := top * cos(one[0][0]) + along * sin(one[0][0])
				var round_it: float = one[1] * TAU / 6.0
				corners.append(middle + out * radius + (out * cos(round_it) + across * sin(round_it)) * one[0][1])
			for corner in [0, 1, 2, 0, 2, 3]:
				points.add_vertex(corners[corner])
