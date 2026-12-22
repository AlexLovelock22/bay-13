class_name RCAsteroids
extends Node3D
## Asteroids drifting past outside the hangar's window: big ones that tumble, two giants far off, and small debris.
## The window is at z = 19 and faces +Z. Shapes come from tools/make_asteroids.gd.

const SHAPES := 5
const COUNT := 55
const NEAREST := 55.0 # metres: how far off the hangar they keep
const FURTHEST := 400.0
const ACROSS := 170.0 # how far to each side they go before starting again at the other
const HIGH := 75.0
const MIDDLE := 10.0 # the window's height
const LOOKS_BIG := 0.04 # size over distance: these get the detailed shape
const LOOKS_SMALL := 0.022 # and anything under this the plainest
const DEBRIS := 260
## Place and size of the ones that stay put.
const GIANTS: Array[Array] = [[Vector3(-62, 38, 395), 34.0], [Vector3(88, -12, 430), 46.0]]

class Rock:
	var node: MeshInstance3D
	var size: float
	var drift: Vector3
	var axis: Vector3
	var speed: float # radians a second

var _rocks: Array[Rock] = []
var _debris: Array[MultiMeshInstance3D] = []
var _scrolled := 0.0

func _ready() -> void:
	var rng := RandomNumberGenerator.new() # the same view every time
	rng.seed = 13
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/asteroid.gdshader")
	look.set_shader_parameter("stone", preload("res://rocks/rock_color.png"))
	look.set_shader_parameter("bumps", preload("res://rocks/rock_normal.png"))
	for i in COUNT:
		var away := lerpf(NEAREST, FURTHEST, sqrt(rng.randf()))
		var size := lerpf(1.2, 13.0, pow(rng.randf(), 2.5)) * lerpf(0.45, 1.3, away / FURTHEST) # none huge close by
		var where := Vector3(rng.randf_range(-ACROSS, ACROSS), MIDDLE + rng.randf_range(-HIGH, HIGH), away + size)
		_add(look, rng, i % SHAPES, where, size, Vector3(rng.randf_range(0.5, 1.6), rng.randf_range(-0.05, 0.05), 0), rng.randf_range(0.03, 0.16) / sqrt(size / 3.0))
	for i in GIANTS.size():
		_add(look, rng, i * 2, GIANTS[i][0], GIANTS[i][1], Vector3.ZERO, 0.006)

	# The debris goes past as one sheet, twice over end to end, so there's always some in the window.
	var pebbles := MultiMesh.new()
	pebbles.transform_format = MultiMesh.TRANSFORM_3D
	pebbles.use_custom_data = true
	pebbles.mesh = load("res://rocks/pebble.res")
	pebbles.instance_count = DEBRIS
	for i in DEBRIS:
		var turned := Basis(_direction(rng), rng.randf() * TAU).scaled(Vector3.ONE * lerpf(0.10, 0.9, pow(rng.randf(), 3.0)))
		pebbles.set_instance_transform(i, Transform3D(turned, Vector3(rng.randf_range(-ACROSS, ACROSS), MIDDLE + rng.randf_range(-45, 45), rng.randf_range(32, 230))))
		var axis := _direction(rng)
		pebbles.set_instance_custom_data(i, Color(axis.x, axis.y, axis.z, rng.randf_range(0.1, 0.7)))
	for i in 2:
		var sheet := MultiMeshInstance3D.new()
		sheet.multimesh = pebbles
		sheet.material_override = look
		_plain(sheet)
		_debris.append(sheet)
	_add_wreck()
	_process(0.0)

## A TRY-OUT, to see the breaker's yard's hull in this light: a piece of it tumbling past, clear of the asteroids.
const WRECK_REACH := 38.0 # from its middle to its furthest corner
var _wreck: Node3D

func _add_wreck() -> void:
	_wreck = RCWreck.adrift([["Fins", "Peel"], ["Peel", "Mount"], ["Mount", "Fins"]], Vector2(0, -3.5))
	_wreck.transform = Transform3D(Basis.from_euler(Vector3(0.35, 0.5, 0.15)), Vector3(-22, 16, 112))
	add_child(_wreck)
	for rock in _rocks:
		var off := Vector2(rock.node.position.y - _wreck.position.y, rock.node.position.z - _wreck.position.z)
		if rock.drift and off.length() < WRECK_REACH + rock.size + 4.0:
			rock.node.position.z = _wreck.position.z + WRECK_REACH + rock.size * 1.3 + 8.0

func _drift_wreck(delta: float) -> void:
	_wreck.position.x += 0.9 * delta
	if _wreck.position.x > ACROSS + WRECK_REACH: # well out of sight
		_wreck.position.x -= (ACROSS + WRECK_REACH) * 2.0
	_wreck.basis = _wreck.basis.rotated(Vector3(0.45, 0.85, 0.28).normalized(), 0.055 * delta).orthonormalized()

static func _direction(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()

func _plain(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)

func _add(look: Material, rng: RandomNumberGenerator, shape: int, where: Vector3, size: float, drift: Vector3, speed: float) -> void:
	var rock := Rock.new()
	rock.node = MeshInstance3D.new()
	var looks := size / where.z
	rock.node.mesh = load("res://rocks/asteroid_%s%d.res" % ["" if looks > LOOKS_BIG else "far_" if looks < LOOKS_SMALL else "mid_", shape])
	rock.node.material_override = look
	rock.node.transform = Transform3D(Basis(_direction(rng), rng.randf() * TAU).scaled(Vector3.ONE * size), where)
	rock.size = size
	rock.drift = drift
	rock.axis = _direction(rng)
	rock.speed = speed
	_plain(rock.node)
	_rocks.append(rock)

func _process(delta: float) -> void:
	_drift_wreck(delta)
	for rock in _rocks:
		var where := rock.node.position + rock.drift * delta
		if where.x > ACROSS:
			where.x -= ACROSS * 2.0
		if absf(where.y - MIDDLE) > HIGH:
			rock.drift.y = -rock.drift.y
			where.y = clampf(where.y, MIDDLE - HIGH, MIDDLE + HIGH)
		# It grows out of nothing at the edge, well out of sight from most of the hangar, rather than popping in.
		var size := rock.size * (smoothstep(ACROSS, ACROSS - 15.0, absf(where.x)) if rock.drift else 1.0)
		var turned := rock.node.basis.orthonormalized().rotated(rock.axis, rock.speed * delta)
		rock.node.transform = Transform3D(turned.scaled(Vector3.ONE * maxf(size, 0.001)), where)
	_scrolled = fposmod(_scrolled + delta * 0.8, ACROSS * 2.0)
	for i in 2:
		_debris[i].position.x = _scrolled - ACROSS * 2.0 * i
