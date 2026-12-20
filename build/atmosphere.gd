class_name RCAtmosphere
extends Node3D
## Bay 13's air: dust, light shafts and low mist (build/air.gdshader), and outside the window clouds and a ship now and
## then. All drawn by the graphics card except the ship's moves. Nothing here shows in the floor's mirror.

const LAYER := 1 << 15 # so the mirror and the reflections can leave it out
const DUST := 1600
const CLOUDS: Array[Array] = [ # middle, width, height, colour
	[Vector3(-70, 35, 150), 230.0, 130.0, Color(0.030, 0.055, 0.150)],
	[Vector3(75, -20, 190), 260.0, 140.0, Color(0.075, 0.045, 0.150)],
	[Vector3(5, 5, 270), 330.0, 150.0, Color(0.030, 0.085, 0.140)],
	[Vector3(-110, -35, 330), 330.0, 170.0, Color(0.090, 0.050, 0.130)],
	[Vector3(100, 60, 380), 380.0, 200.0, Color(0.035, 0.070, 0.190)]]
const SHIP_SIZE := 3.0 # it is 24 m long at 1: so far off, it has to be big to be seen
const SHIP_SPEED := 330.0

@export var shafts := 1.4 ## How bright the light shafts are.
@export var mist := 1.6 ## How thick the mist is.

var _air: MeshInstance3D
var _dust := MultiMeshInstance3D.new()
var _outside := Node3D.new() # the clouds and the ship
var _ship := MeshInstance3D.new()
var _ship_wait := 6.0 # seconds until the first one
var _ship_path := PackedVector3Array() # the points its curves are pulled towards
var _ship_along := 0.0 # in curves
var _ship_up := Vector3.UP
var _ship_roll_at := 0.0 # which curve it does a full roll on, and which way round; 0 for none
var _ship_roll_way := 0.0

func _ready() -> void:
	var noise: Texture2D = preload("res://hangar/cloud_noise.png")
	for viewer: Node in [get_node_or_null("../Reflections"), $"../Pad"._mirror]:
		if viewer:
			viewer.cull_mask &= ~LAYER

	var air := BoxMesh.new()
	air.size = Vector3(20.8, 14.17, 36.0)
	var look := _look(preload("res://build/air.gdshader"))
	look.set_shader_parameter("clouds", noise)
	look.render_priority = -10 # before the build gun's holograms and the like
	_air = _show(air, look, Vector3(0, 6.815, 0.7), self)
	add_child(_outside)

	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var specks := MultiMesh.new()
	specks.transform_format = MultiMesh.TRANSFORM_3D
	specks.use_custom_data = true
	specks.mesh = QuadMesh.new()
	specks.instance_count = DUST
	for i in DUST:
		specks.set_instance_transform(i, Transform3D(Basis(), Vector3(rng.randf_range(-10, 10), rng.randf_range(0, 13.4), rng.randf_range(-17, 18.5))))
		specks.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), pow(rng.randf(), 2.0)))
	specks.custom_aabb = AABB(Vector3(-11, -1, -18), Vector3(22, 16, 38))
	_dust.multimesh = specks
	_dust.material_override = _look(preload("res://build/dust.gdshader"))
	_plain(_dust, self)

	for i in CLOUDS.size():
		var sheet := QuadMesh.new()
		sheet.size = Vector2(CLOUDS[i][1], CLOUDS[i][2])
		var cloud := _look(preload("res://build/space_cloud.gdshader"))
		cloud.set_shader_parameter("clouds", noise)
		cloud.set_shader_parameter("color", Vector3(CLOUDS[i][3].r, CLOUDS[i][3].g, CLOUDS[i][3].b))
		cloud.set_shader_parameter("piece", Vector2(i * 0.37, i * 0.61))
		cloud.set_shader_parameter("flow", 0.0012 + 0.0004 * i)
		cloud.render_priority = -20
		_show(sheet, cloud, CLOUDS[i][0], _outside)

	$"../Camera".far = maxf($"../Camera".far, 3500.0) # so it reaches the ship
	_ship.mesh = load("res://hangar/ship.res")
	_ship.set_surface_override_material(0, _look(preload("res://build/ship.gdshader")))
	_ship.set_surface_override_material(1, _look(preload("res://build/ship_exhaust.gdshader")))
	_plain(_ship, _outside)
	_ship.hide()
	refresh()

## As the settings say.
func refresh() -> void:
	var beams: bool = RCSettings.value("shafts")
	var low: bool = RCSettings.value("mist")
	_air.visible = beams or low # one pass draws both
	_air.material_override.set_shader_parameter("shafts", shafts if beams else 0.0)
	_air.material_override.set_shader_parameter("mist", mist if low else 0.0)
	_dust.visible = RCSettings.value("dust")
	_outside.visible = RCSettings.value("space")

static func _look(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

func _plain(node: GeometryInstance3D, into: Node3D) -> void:
	node.layers = LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	into.add_child(node)

func _show(mesh: Mesh, look: Material, where: Vector3, into: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = look
	node.position = where
	_plain(node, into)
	return node

func _process(delta: float) -> void:
	if not _outside.is_visible_in_tree():
		return
	if _ship.visible:
		_fly_ship(delta)
		return
	_ship_wait -= delta
	if _ship_wait <= 0.0:
		_plan_ship()
		_fly_ship(0.0)
		_ship.show()

## A new way past the window: a string of curves, each running smoothly into the next, winding up, down, nearer and further
## as it crosses. It stays over 600 m off, behind all the asteroids, and starts and ends too far to the side to be seen.
func _plan_ship() -> void:
	const POINTS := 8
	const APART := 480.0
	var way := 1.0 if randf() < 0.5 else -1.0
	var height := randf_range(20.0, 70.0)
	var angle := randf() * TAU
	var turning := 1.0 if randf() < 0.5 else -1.0
	_ship_path.clear()
	for i in POINTS:
		var wide := randf_range(110.0, 185.0)
		_ship_path.append(Vector3(((i - (POINTS - 1) / 2.0) * APART + randf_range(-50.0, 50.0)) * way, height + sin(angle) * wide, 900.0 + cos(angle) * wide * 1.6))
		if randf() < 0.1: # now and then it winds back the other way
			turning = -turning
		angle += turning * randf_range(0.8, 1.5)
	_ship_along = 0.0
	_ship_up = Vector3.UP
	_ship_roll_way = [0.0, 0.0, 0.0, 0.0, 1.0, -1.0].pick_random()
	_ship_roll_at = randf_range(1.5, 2.5)

## Where it is on its curves (0), how fast that changes (1) and how that bends (2).
func _ship_at(along: float, what: int) -> Vector3:
	var i := clampi(int(along), 0, _ship_path.size() - 4)
	var u := along - i
	var a := _ship_path[i]
	var b := _ship_path[i + 1]
	var c := _ship_path[i + 2]
	var d := _ship_path[i + 3]
	match what:
		0: return (a * pow(1.0 - u, 3.0) + b * (3.0 * u * u * u - 6.0 * u * u + 4.0) + c * (-3.0 * u * u * u + 3.0 * u * u + 3.0 * u + 1.0) + d * u * u * u) / 6.0
		1: return (-a * (1.0 - u) * (1.0 - u) + b * (3.0 * u * u - 4.0 * u) + c * (-3.0 * u * u + 2.0 * u + 1.0) + d * u * u) / 2.0
	return a * (1.0 - u) + b * (3.0 * u - 2.0) + c * (1.0 - 3.0 * u) + d * u

func _fly_ship(delta: float) -> void:
	var going := _ship_at(_ship_along, 1)
	var pull := _ship_at(_ship_along, 2).slide(going.normalized()) * SHIP_SPEED * SHIP_SPEED / going.length_squared()
	# Slower through the tight turns, faster out of them.
	var pace := SHIP_SPEED * lerpf(1.3, 0.8, smoothstep(20.0, 170.0, pull.length())) / going.length()
	_ship_along += pace * delta
	if _ship_along >= _ship_path.size() - 3:
		_ship.hide()
		_ship_wait = randf_range(20.0, 50.0)
		return
	# It banks hard into each turn, a moment behind it, and its nose swings into the turn ahead of it.
	pull.y = maxf(pull.y, -30.0) # never left upside down
	_ship_up = _ship_up.lerp((Vector3.UP * 80.0 + pull).normalized(), 1.0 - exp(-5.0 * delta))
	var nose := _ship_at(minf(_ship_along + pace * 0.35, _ship_path.size() - 3.001), 1)
	var roll := _ship_roll_way * TAU * smoothstep(0.0, 1.0, _ship_along - _ship_roll_at)
	_ship.transform = Transform3D((Basis.looking_at(nose, _ship_up, true) * Basis(Vector3.BACK, roll)).scaled(Vector3.ONE * SHIP_SIZE), _ship_at(_ship_along, 0))
