class_name RCScorch
extends Node3D
## The marks shots leave on whatever they hit, glowing until they cool and then fading away. There's only so many: they're all
## made at the start, and a new one takes the oldest's place. They're only looks, and each computer has its own.

enum { POCK, HOLE, BURN } # an SMG's, a rail's and plasma's

## For each: how many there can be, how wide and how deep, how close together two are really one, how long before it's gone and
## until it's cold (seconds), how bright it glows, and how far off it can be seen.
const KINDS: Array[Dictionary] = [
	{ most = 64, wide = 0.62, deep = 0.5, same = 0.18, life = 18.0, cools = 1.1, glow = 5.0, seen = 70.0 },
	{ most = 16, wide = 1.7, deep = 0.9, same = 0.4, life = 28.0, cools = 5.0, glow = 6.0, seen = 160.0 },
	{ most = 24, wide = 6.0, deep = 2.4, same = 1.3, life = 32.0, cools = 6.0, glow = 5.0, seen = 260.0 },
]
const LOOKS: Array[Array] = [
	[[preload("res://build/scorch_pock.png"), preload("res://build/scorch_pock_hot.png")]],
	[[preload("res://build/scorch_hole.png"), preload("res://build/scorch_hole_hot.png")]],
	[[preload("res://build/scorch_burn_1.png"), preload("res://build/scorch_burn_1_hot.png")], [preload("res://build/scorch_burn_2.png"), preload("res://build/scorch_burn_2_hot.png")]],
]
const GOES := 5.0 # seconds it takes to fade away

class Mark:
	var decal: Decal
	var age := INF # INF if it isn't there

var _marks: Array[Array] = [[], [], []]
var _next := [0, 0, 0]
var _most := [64, 16, 24] # of each that are used
var _lasts := 1.0

## How many there can be, and how long they last, as shares of the most.
func set_detail(share: float, lasts: float) -> void:
	_lasts = lasts
	for kind in KINDS.size():
		_most[kind] = ceili(KINDS[kind].most * share)
		_next[kind] = 0
		for mark: Mark in _marks[kind].slice(_most[kind]):
			mark.age = INF
			mark.decal.hide()

func _ready() -> void:
	for kind in KINDS.size():
		var info := KINDS[kind]
		for i: int in info.most:
			var mark := Mark.new()
			mark.decal = Decal.new()
			var look: Array = LOOKS[kind][i % LOOKS[kind].size()]
			mark.decal.texture_albedo = look[0]
			mark.decal.texture_emission = look[1]
			mark.decal.cull_mask = 1 # not on robots, which are on RCBuilder.ROBOT_LAYER
			mark.decal.normal_fade = 0.25
			mark.decal.upper_fade = 0.2
			mark.decal.lower_fade = 0.2
			mark.decal.distance_fade_enabled = true
			mark.decal.distance_fade_begin = info.seen * 0.75
			mark.decal.distance_fade_length = info.seen * 0.25
			mark.decal.top_level = true
			mark.decal.hide()
			add_child(mark.decal)
			_marks[kind].append(mark)

## Leaves one there. Out is straight away from what was hit.
func add(kind: int, where: Vector3, out: Vector3) -> void:
	var info := KINDS[kind]
	for mark: Mark in _marks[kind]:
		if mark.age < info.life * _lasts - GOES and mark.decal.global_position.distance_squared_to(where) < info.same * info.same:
			mark.age = 0.0 # hot again
			return
	var next: Mark = _marks[kind][_next[kind]]
	_next[kind] = (_next[kind] + 1) % _most[kind]
	var aside := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	next.age = 0.0
	next.decal.global_transform = Transform3D(Basis(aside, out, aside.cross(out)).rotated(out, randf() * TAU), where)
	var wide: float = info.wide * randf_range(0.8, 1.2)
	next.decal.size = Vector3(wide, info.deep, wide)
	next.decal.modulate = Color.WHITE
	next.decal.show()

func clear() -> void:
	for kind in _marks:
		for mark: Mark in kind:
			mark.age = INF
			mark.decal.hide()

func _process(delta: float) -> void:
	for kind in KINDS.size():
		var info := KINDS[kind]
		var life: float = info.life * _lasts
		for mark: Mark in _marks[kind]:
			if mark.age == INF:
				continue
			var was := mark.age
			mark.age += delta
			if was < info.cools:
				var hot := maxf(1.0 - mark.age / info.cools, 0.0)
				mark.decal.emission_energy = info.glow * hot * hot
			if mark.age >= life:
				mark.age = INF
				mark.decal.hide()
			elif mark.age > life - GOES:
				mark.decal.modulate.a = (life - mark.age) / GOES
