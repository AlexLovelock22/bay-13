class_name RCField
extends StaticBody3D
## The forcefield round a map. Robots can't go through it, and shots stop at it unless there's a robot past it that they'd hit
## (it bends inwards here and there). It can't be seen until you're close, and spasms where it's hit.

const LOW := -100.0 # metres: where it starts
const HIGH := 1900.0 # and ends: higher than anything can fly
const SHOWN := 700.0 # as far up as there's anything to see
const HEXAGON := 1.4 # metres across
const HITS := 16 # as in build/field.gdshaderinc
const HAZE := 90.0 # metres from your robot to it that there's anything to draw within
const TOUCH := 0.35 # metres
const HARD := 1.5 # m/s: going into it slower than this does nothing
const RUB := 0.22 # seconds between flickers while something's dragged along it

var _loop := PackedVector2Array()
var _outward := PackedVector2Array() # each side's
var _glow: MeshInstance3D
var _haze: MeshInstance3D
static var hazy := true # RCEffects.set_detail
var _hits: Array[Dictionary] = []
var _robots := {} # robot -> how it's moving towards it

func _init() -> void:
	collision_layer = RCRobot.EDGE_LAYER
	collision_mask = 0
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.05
	physics_material_override.bounce = 0.35

## The corners of a box, from above.
static func box(of: AABB) -> PackedVector2Array:
	return [Vector2(of.position.x, of.position.z), Vector2(of.end.x, of.position.z), Vector2(of.end.x, of.end.z), Vector2(of.position.x, of.end.z)]

## Puts it round these points, in order either way round. Water is how high there's any, in the world.
func enclose(points: PackedVector2Array, looks: bool, water := -10000.0) -> void:
	_loop = points
	var turning := -1.0 if Geometry2D.is_polygon_clockwise(points) else 1.0
	for i in points.size():
		var along := (_corner(i + 1) - points[i]).normalized()
		_outward.append(Vector2(along.y, -along.x) * turning)
	if _outward and Geometry2D.is_point_in_polygon((points[0] + _corner(1)) / 2.0 + _outward[0] * 0.1, points):
		for i in _outward.size():
			_outward[i] = -_outward[i]
	for i in points.size():
		var along := _corner(i + 1) - points[i]
		# Where it turns inwards its sides are a little longer, to meet behind the corner.
		var before := 1.0 if _outward[i - 1].dot(along) < 0.0 else 0.0
		var after := 1.0 if _outward[(i + 1) % points.size()].dot(along) > 0.0 else 0.0
		var way := along.normalized()
		var middle := points[i] + along / 2.0 + way * (after - before) / 2.0 + _outward[i] * 0.5
		var wall := BoxShape3D.new()
		wall.size = Vector3(along.length() + before + after, HIGH - LOW, 1.0)
		RCRobot.add_shape(self, wall, Transform3D(Basis(Vector3.UP, atan2(-way.y, way.x)), Vector3(middle.x, (LOW + HIGH) / 2.0, middle.y)))
	if looks:
		_make_looks(water)

func _corner(i: int) -> Vector2:
	return _loop[i % _loop.size()]

func _make_looks(water: float) -> void:
	var whole := 0.0
	for i in _loop.size():
		whole += _loop[i].distance_to(_corner(i + 1))
	var hexagons := roundf(whole / HEXAGON) # so they meet all the way round
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var round_ := 0.0
	for i in _loop.size():
		var next := round_ + _loop[i].distance_to(_corner(i + 1)) * hexagons / whole
		for at: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var place := _corner(i + at.x)
			var up := SHOWN if at.y else LOW
			st.set_uv(Vector2(next if at.x else round_, up / HEXAGON))
			st.add_vertex(Vector3(place.x, up, place.y))
		round_ = next
	var mesh := st.commit()
	_haze = _layer(mesh, preload("res://build/field_haze.gdshader"), -100, hexagons)
	_glow = _layer(mesh, preload("res://build/field_glow.gdshader"), 1, hexagons)
	_look(_glow).set_shader_parameter("water", water)

func _layer(mesh: Mesh, shader: Shader, order: int, hexagons: float) -> MeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = shader
	look.render_priority = order
	look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	look.set_shader_parameter("round_", hexagons)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.hide()
	add_child(node)
	return node

static func _look(node: MeshInstance3D) -> ShaderMaterial:
	return node.material_override

## How far inside it a place in the world is, and which way is straight out from there.
func nearest(at: Vector3) -> Dictionary:
	var here := Vector2(at.x - global_position.x, at.z - global_position.z)
	var best := INF
	var side := 0
	var spot := here
	for i in _loop.size():
		var on := Geometry2D.get_closest_point_to_segment(here, _loop[i], _corner(i + 1))
		var away := here.distance_squared_to(on)
		if away < best:
			best = away
			side = i
			spot = on
	return { away = sqrt(best), out = Vector3(_outward[side].x, 0, _outward[side].y), spot = Vector3(spot.x + global_position.x, at.y, spot.y + global_position.z) }

## Something hit it there. Size is how far that spreads, in metres.
func hit(where: Vector3, size: float, bright: float) -> void:
	if not _glow:
		return
	for one in _hits: # a volley's are all one
		if one.age < 0.06 and one.at.distance_to(where) < size * 0.4:
			one.size = maxf(one.size, size)
			one.bright = minf(one.bright + bright * 0.25, 1.6)
			return
	if _hits.size() >= HITS:
		var least := 0
		for i in _hits.size():
			if _hits[i].size * (1.0 - _hits[i].age / _hits[i].life) < _hits[least].size * (1.0 - _hits[least].age / _hits[least].life):
				least = i
		_hits.remove_at(least)
	_hits.append({ at = where, age = 0.0, life = 0.35 + 0.085 * size, size = size, bright = bright, own = randf() })

func clear() -> void:
	_hits.clear()
	_robots.clear()

## Every frame.
func draw(delta: float, entries: Array[RCArena.Entry], fx: RCStage) -> void:
	if not _glow:
		return
	for robot: Variant in _robots.keys():
		if not is_instance_valid(robot):
			_robots.erase(robot)
	for entry in entries:
		if entry.robot:
			_feel(entry.robot, delta, fx)
	for i in range(_hits.size() - 1, -1, -1):
		_hits[i].age += delta
		if _hits[i].age >= _hits[i].life:
			_hits.remove_at(i)
	var camera := get_viewport().get_camera_3d()
	var you := Vector4(0, -100000, 0, 0)
	var near := false
	if is_instance_valid(fx.me):
		var at := fx.me.box_middle()
		you = Vector4(at.x, at.y, at.z, fx.me.extent * 0.7)
		near = nearest(at).away < HAZE + fx.me.extent
	elif camera:
		you = Vector4(camera.global_position.x, camera.global_position.y, camera.global_position.z, 0)
		near = nearest(camera.global_position).away < HAZE
	_haze.visible = near and hazy # it needs a copy of the whole picture, so only then
	_glow.visible = near or not _hits.is_empty()
	if not _glow.visible:
		return
	var hits := PackedVector4Array()
	var powers := PackedVector4Array()
	for one in _hits:
		hits.append(Vector4(one.at.x, one.at.y, one.at.z, one.age / one.life))
		powers.append(Vector4(one.size, one.bright, one.own, 0))
	hits.resize(HITS)
	powers.resize(HITS)
	for node: MeshInstance3D in [_haze, _glow]:
		_look(node).set_shader_parameter("you", you)
		_look(node).set_shader_parameter("hit_count", _hits.size())
		_look(node).set_shader_parameter("hits", hits)
		_look(node).set_shader_parameter("powers", powers)

# Notices robots running into it, which is worked out here since everyone else's are only moved about.
func _feel(robot: RCRobot, delta: float, fx: RCStage) -> void:
	var it: Dictionary = _robots.get_or_add(robot, { wait = 0.0, gap = INF, speed = 0.0, rub = 0.0, at = Vector3.ZERO })
	it.wait -= delta
	if it.wait > 0.0:
		return
	var at := robot.box_middle()
	var close := nearest(at)
	var gap: float = close.away - robot.reach(close.out)
	if gap > 6.0:
		it.gap = INF
		it.wait = (gap - 5.0) / RCServer.TOP_SPEED # it can't be there before that
		return
	if it.gap < INF and delta > 0.0:
		var speed := clampf((it.gap - gap) / delta, 0.0, 50.0)
		it.rub -= delta
		var hard := maxf(speed, it.speed)
		var spot: Vector3 = close.spot
		if gap < TOUCH and it.gap >= TOUCH and hard > HARD:
			fx.spasm(spot, -close.out, lerpf(4.0, 14.0, clampf(hard / 25.0, 0.0, 1.0)), true)
			it.rub = RUB
		elif gap < TOUCH and it.rub <= 0.0 and at.distance_to(it.at) / delta > 2.0:
			fx.spasm(spot + Vector3.UP * randf_range(-1.0, 1.0), -close.out, randf_range(2.5, 4.0), false)
			it.rub = RUB
		it.speed = speed
	it.gap = gap
	it.at = at
