class_name RCCells
extends Node3D
## Something made of crystals round a core, that robots shoot out bit by bit: a tower to fight over (build/tower.gd), or a base's reactor
## (build/reactor.gd). The arena has them (build/arena.gd), and build/tower_hud.gd shows how they stand.
##
## The crystals are a ball two deep. Each of the outer ones holds on to the nearest inner ones, and drops off once those are gone. What
## holds them up is modelled by tools/make_arena.py.
##
## WORK IN PROGRESS: how the towers and reactors look and play isn't finished.

const STRONGER := 1.1 # each tier's crystals have this many times the last one's health: about as much more as guns do in a second
const DIRECT := 2.5 # what a plasma shell hits takes this many times as much: on a robot its blast gets lots of parts at once
const BLASTED := 0.2 # and what's near takes this many times: there are lots of crystals near
const HELD_BY := 2 # how many inner ones each outer one holds on to
const NOBODY := -1
const NEUTRAL := Color(0.95, 0.50, 0.08)
const OURS := Color(0.03, 0.26, 0.95)
const THEIRS := Color(0.90, 0.05, 0.03)
const METAL := Color(0.16, 0.17, 0.19)
const KIT := "res://maps/props/arena.glb"
const SOLID := "res://maps/arena.json" # what each piece of it is to bump into
const ROUND_ := Basis(Vector3.UP, PI) # the other half of anything there's two of
const ALONG := Basis(Vector3.UP, PI / 2.0) # they're modelled with the way through them along z, and the roads here all go along x
const BURSTS := 6 # crystals gone at once that get sparks and bits: more than that can't be told apart
const DROPS := 64 # that can be falling at once
const DROP_LIFE := 1.6 # seconds

## Pieces that float round it, turning together: what's drawn, and what's solid.
class Spin:
	var drawn := Node3D.new()
	var solid := AnimatableBody3D.new()
	var still: Transform3D # how it is before it's turned about its own up
	var wide := 1.0 # how much wider its pieces are than they're modelled, for room inside
	var turn: float # seconds it takes to go round. Less than 0: the other way

	## By the time of day, so that it's the same way round on every computer, or near enough.
	func now() -> Transform3D:
		return still * Transform3D(Basis(Vector3.UP, fposmod(Time.get_unix_time_from_system() / turn, 1.0) * TAU), Vector3.ZERO)

signal hurt_by(who: RCRobot, amount: float, where: Vector3)

var led := false # a server decides what happens to it, and says (hear)
var team := NOBODY
var _whose := NOBODY # to start with
var health := PackedFloat32Array() # each crystal's. 0: it's gone
var most := 1.0 # and what it is when it's whole
var high := 1.0 # metres up to the core
var out := 1.0 # from there to the middle of an outer crystal
var size := 1.0 # of a crystal, from its middle to about its corners
var top := 1.0 # metres up to the highest of what holds them
var times := 1.0 # how many times bigger than it's modelled all of it is
var places: PackedVector3Array # where each crystal is from the core, the inner ones first
var _holders: Array[PackedInt32Array] = [] # the inner ones each one holds on to. None: it's an inner one
var _fx: RCStage
var _quiet := 1e6 # seconds since it was last hurt
var _solid := StaticBody3D.new()
var _spins: Array[Spin] = []
var _whole := -1.0 # how much of it there is, or -1 if that has to be added up again
var _core: ShaderMaterial
var _lamp: ShaderMaterial # the lights on what holds them
var _look: ShaderMaterial
var _drawn: MultiMesh
var _stale := true # something's changed that hasn't been drawn
var _shown := PackedFloat32Array() # how big each is drawn
var _struck := PackedFloat32Array() # how lately each was hit: 1 just now
var _turns: Array[Basis] = [] # which way each points, and how long it is
var _drops: Array[Dictionary] = [] # those falling: { i, at, moving, turn, spin, age }
var _drops_drawn := DROPS # how many there were last time. All of them have to be put away to start with

static var _mesh: ArrayMesh
static var _pieces := {}
static var _hulls := {}

func _init(stage: RCStage, whose: int, each: float, tier: int, round_: float, deep: float, apart: float, times_: float) -> void:
	_fx = stage
	times = times_
	team = whose
	_whose = whose
	out = round_ * times
	_lay_out(deep * times, apart * times)
	most = roundf(each * pow(STRONGER, tier - 1))
	health.resize(places.size())
	health.fill(most)
	_shown.resize(places.size())
	_shown.fill(1.0)
	_struck.resize(places.size())
	_solid.collision_layer = RCRobot.WORLD_LAYER
	_solid.collision_mask = 0
	add_child(_solid)

# Two balls of them, one inside the other, each evenly spread. None at the very bottom, where it's held up.
func _lay_out(deep: float, apart: float) -> void:
	var inner := 0
	for layer in 2:
		var r := out - deep * (1 - layer)
		var count := roundi(4.0 * PI * r * r / (apart * apart * 0.87))
		for i in count:
			var up := 1.0 - 2.0 * (i + 0.5) / count
			if up < -0.95:
				continue
			var turn := i * PI * (3.0 - sqrt(5.0))
			var wide := sqrt(1.0 - up * up)
			places.append(Vector3(wide * cos(turn), up, wide * sin(turn)) * r)
			var near: Array[int] = []
			if layer:
				var at := places[-1]
				near.assign(range(inner))
				near.sort_custom(func(a: int, b: int) -> bool: return places[a].distance_squared_to(at) < places[b].distance_squared_to(at))
				near = near.slice(0, HELD_BY)
			_holders.append(PackedInt32Array(near))
		if not layer:
			inner = places.size()

# --- What it looks like, and what robots bump into ---

## Somewhere to put pieces that float round the core, leaning this much, and go round once in so many seconds.
func _spin(lean: float, up: float, turn: float) -> Spin:
	var spin := Spin.new()
	spin.still = Transform3D(ALONG * Basis(Vector3.RIGHT, lean), Vector3(0, up * times, 0))
	spin.turn = turn
	spin.solid.sync_to_physics = false
	spin.solid.collision_layer = RCRobot.WORLD_LAYER
	spin.solid.collision_mask = 0
	spin.solid.transform = spin.now()
	add_child(spin.solid)
	add_child(spin.drawn)
	_spins.append(spin)
	return spin

## What's solid of the pieces that turn, for looking past.
func floating() -> Array[RID]:
	var all: Array[RID] = []
	for spin in _spins:
		all.append(spin.solid.get_rid())
	return all

## A piece of what holds them up, there (from its foot, as it's modelled), or of what turns, from the middle of that. Painted is which textures it has.
func _piece(called: String, at: Transform3D, painted: String, on: Spin = null) -> void:
	var big := times * (on.wide if on else 1.0)
	if not on:
		at = Transform3D(ALONG) * at
	at.origin *= big
	if _hulls.is_empty():
		_hulls = JSON.parse_string(FileAccess.get_file_as_string(SOLID))
	for numbers: Array in _hulls[called]:
		var points := PackedVector3Array()
		for k in range(0, numbers.size(), 3):
			points.append(Vector3(numbers[k], numbers[k + 1], numbers[k + 2]) * big) # not by its transform: shapes mustn't be scaled
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		RCRobot.add_shape(on.solid if on else _solid, shape, at)
	if not _fx.draws:
		return
	if _pieces.is_empty():
		var kit: Node = load(KIT).instantiate()
		for node: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			_pieces[String(node.name)] = node.mesh
		kit.free()
	if not _lamp:
		_lamp = _light(2.2)
	var node := MeshInstance3D.new()
	node.mesh = _pieces[called]
	node.transform = at.scaled_local(Vector3.ONE * big)
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for i in node.mesh.get_surface_count():
		node.set_surface_override_material(i, _lamp if node.mesh.surface_get_material(i).resource_name == "GLOW" else RCProps.look(painted, RCProps.PALE))
	(on.drawn if on else self).add_child(node)

## The core, this big as it's modelled, and the crystals round it.
func _ball(big: float) -> void:
	big *= times
	var ball := SphereShape3D.new()
	ball.radius = big
	RCRobot.add_shape(_solid, ball, Transform3D(Basis(), Vector3(0, high, 0)))
	if not _fx.draws:
		return
	_core = _light(1.0)
	var core := MeshInstance3D.new()
	var round_ := SphereMesh.new()
	round_.radius = big
	round_.height = big * 2.0
	round_.radial_segments = 24
	round_.rings = 12
	core.mesh = round_
	core.position.y = high
	core.material_override = _core
	add_child(core)
	_look = ShaderMaterial.new()
	_look.shader = preload("res://build/crystal.gdshader")
	_drawn = MultiMesh.new()
	_drawn.transform_format = MultiMesh.TRANSFORM_3D
	_drawn.use_custom_data = true
	_drawn.mesh = _gem()
	_drawn.instance_count = places.size() + DROPS
	_drawn.custom_aabb = AABB(Vector3.ONE * -(out + size) - Vector3(0, high, 0), Vector3.ONE * (out + size) * 2.0 + Vector3(0, high, 0)) # they fall
	var chance := RandomNumberGenerator.new()
	chance.seed = 26
	for way in places:
		var lean := Vector3(chance.randf_range(-0.1, 0.1), chance.randf_range(-0.1, 0.1), chance.randf_range(-0.1, 0.1))
		var wide := chance.randf_range(0.92, 1.06) * size
		_turns.append(Basis(Quaternion(Vector3.UP, (way.normalized() + lean).normalized())) * Basis.from_scale(Vector3(wide, wide * chance.randf_range(1.05, 1.55), wide)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _drawn
	node.material_override = _look
	node.position.y = high
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)

static func _light(power: float) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = preload("res://maps/wreck/lamp.gdshader")
	look.set_shader_parameter("power", power)
	return look

## A crystal, about a metre from its middle to its tip: six-sided, and coming to a point.
static func _gem() -> ArrayMesh:
	if _mesh:
		return _mesh
	var rings: Array[PackedVector3Array] = []
	for ring: Vector2 in [Vector2(0.55, -0.55), Vector2(0.88, -0.25), Vector2(0.80, 0.42), Vector2(0.16, 0.95)]: # how wide, and how high
		var corners := PackedVector3Array()
		for i in 6:
			corners.append(Vector3(ring.x * cos(i * TAU / 6.0), ring.y, ring.x * sin(i * TAU / 6.0)))
		rings.append(corners)
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := func(corners: Array) -> void:
		var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
		for i in range(1, corners.size() - 1):
			for corner: Vector3 in [corners[0], corners[i], corners[i + 1]]:
				made.set_normal(normal)
				made.add_vertex(corner)
	for k in 3:
		for i in 6:
			var j := (i + 1) % 6
			side.call([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]])
	side.call(Array(rings[3])) # the inside end's never seen
	_mesh = made.commit()
	return _mesh

# --- Being shot ---

func middle() -> Vector3:
	return global_position + Vector3.UP * high

func cell_at(i: int) -> Vector3:
	return middle() + places[i]

func cells_left() -> int:
	return health.size() - health.count(0.0)

## How much of it there is, 0 to 1.
func wholeness() -> float:
	if _whole < 0.0:
		var left := 0.0
		for one in health:
			left += one
		_whole = left / (most * health.size())
	return _whole

func _changed() -> void:
	_whole = -1.0
	_stale = true

## As it was to start with.
func renew() -> void:
	team = _whose
	health.fill(most)
	_shown.fill(0.0)
	_drops.clear()
	_quiet = 1e6
	_changed()

## Whether nothing can hurt it just now.
func is_safe() -> bool:
	return false

## Whether someone's been shooting at it in the last second or so.
func is_pressed() -> bool:
	return _quiet < 1.2

func colour() -> Color:
	return NEUTRAL if team == NOBODY else THEIRS if _fx.is_theirs(team) else OURS

## Whether this is anywhere near it, or this near.
func is_by(where: Vector3, near := 0.0) -> bool:
	return where.distance_to(middle()) < out + size + near

## The first crystal a shot from here meets, as RCArena.trace() has it, or {}.
func raycast(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var off := from - middle()
	var along := -off.dot(dir)
	var wide := out + size
	if along < -wide or along > reach + wide or (off + dir * along).length_squared() > wide * wide:
		return {}
	var best := -1
	var square := size * size
	for i in health.size():
		if health[i] <= 0.0:
			continue
		var to := off - places[i]
		var near := -to.dot(dir)
		var inside := square - to.length_squared() + near * near
		if inside < 0.0:
			continue
		var distance := near - sqrt(inside)
		if distance < 0.0 or distance > reach:
			continue
		reach = distance
		best = i
	if best < 0:
		return {}
	var where := from + dir * reach
	return { position = where, normal = (where - cell_at(best)).normalized(), distance = reach, tower = self, cell = best }

## A hit on some of its crystals (which -> how much). What's more than one has left goes on to those nearest it, so that a big gun's shot
## isn't wasted on something this small. Returns what damage() does.
func strike(hits: Dictionary, by: RCRobot) -> int:
	var hurt := {}
	for i: int in hits:
		var left: float = hits[i]
		while left > 0.0:
			var next := i if health[i] > hurt.get(i, 0.0) else _next_to(i, hurt)
			if next < 0:
				break
			var takes := minf(left, health[next] - hurt.get(next, 0.0))
			hurt[next] = hurt.get(next, 0.0) + takes
			left -= takes
	return damage(hurt, by)

# The nearest to one that has anything left after this much damage, or -1.
func _next_to(i: int, hurt: Dictionary) -> int:
	var best := -1
	var least := INF
	for k in health.size():
		if health[k] <= 0.0:
			continue
		var away := places[k].distance_squared_to(places[i])
		if away < least and health[k] > hurt.get(k, 0.0):
			least = away
			best = k
	return best

## Takes health off some of its crystals (which -> how much). Returns how many that got rid of, or -1 if it hurt nothing, as
## RCRobot.damage() does. Ones that drop off count as whoever's who shot out what held them.
func damage(hurt: Dictionary, by: RCRobot) -> int:
	if led or by.team == team or is_safe():
		return -1
	var gone: Array[int] = []
	var lost := 0.0
	var worst := -1
	for i: int in hurt:
		if health[i] <= 0.0 or hurt[i] <= 0.0:
			continue
		if worst < 0 or hurt[i] > hurt[worst]:
			worst = i
		lost += minf(hurt[i], health[i])
		health[i] = maxf(health[i] - hurt[i], 0.0)
		_struck[i] = 1.0
		if health[i] <= 0.0:
			gone.append(i)
	if worst < 0:
		return -1
	if gone:
		for i in health.size():
			if health[i] > 0.0 and _is_loose(i):
				health[i] = 0.0
				gone.append(i)
	_quiet = 0.0
	_changed()
	_go(gone)
	hurt_by.emit(by, lost, cell_at(worst))
	_lost(gone.size(), by.team)
	return gone.size()

# Whether everything it held on to has gone.
func _is_loose(i: int) -> bool:
	if _holders[i].is_empty():
		return false
	for holder in _holders[i]:
		if health[holder] > 0.0:
			return false
	return true

## How many numbers told() is.
func told_long() -> int:
	return 1 + ceili(health.size() / 16.0)

## How it stands, for the server to send: whose it is, then how much each crystal has left, sixteen to a number: 0 is gone, 1 up to half,
## 2 more than that and 3 whole.
func told() -> PackedInt32Array:
	var numbers := PackedInt32Array()
	numbers.resize(told_long())
	numbers[0] = team
	for i in health.size():
		var part := 0 if health[i] <= 0.0 else 3 if health[i] >= most else 2 if health[i] > most * 0.5 else 1
		numbers[1 + (i >> 4)] |= part << ((i & 15) * 2)
	return numbers

## The same, heard from the server. Fresh is how it is at the start of a round, or when you've only just got here, so none of that's news.
func hear(numbers: PackedInt32Array, fresh: bool) -> void:
	if numbers.size() != told_long():
		return
	if fresh:
		renew()
	var gone: Array[int] = []
	var back: Array[int] = []
	for i in health.size():
		var before := health[i]
		var now: float = [0.0, 0.25, 0.75, 1.0][(numbers[1 + (i >> 4)] >> ((i & 15) * 2)) & 3] * most
		health[i] = now
		if fresh or now == before:
			continue
		if now < before:
			_quiet = 0.0
			_struck[i] = 1.0
		if now <= 0.0:
			gone.append(i)
		elif before <= 0.0:
			back.append(i)
	_changed()
	_go(gone) # in the colour it was
	var from := team
	team = numbers[0]
	for i in back:
		_grow(i)
	if not fresh:
		_heard(from, gone.size())

# What's just been heard had it another team's before, and this many crystals gone.
func _heard(_from: int, _gone: int) -> void:
	pass

# Some of it's gone, thanks to a team.
func _lost(_gone: int, _by: int) -> void:
	pass

## A plasma shell going off near it. One that strikes it reaches as many crystals however big it's made.
func blast(where: Vector3, radius: float, amount: float, by: RCRobot, struck := -1, direct := 0.0) -> int:
	if not is_by(where, radius):
		return -1
	var hits := {}
	if struck >= 0:
		radius *= times
		hits[struck] = direct * DIRECT
	for i in health.size():
		var off := maxf(where.distance_to(cell_at(i)) - size, 0.0)
		if i != struck and health[i] > 0.0 and off < radius:
			hits[i] = amount * BLASTED * (1.0 - off / radius)
	return strike(hits, by)

# These have gone: shot out, or dropped off with what held them.
func _go(gone: Array[int]) -> void:
	if not _fx.draws:
		return
	var tint := colour()
	var shown := 0
	for i in gone:
		if _is_loose(i) and _drops.size() < DROPS:
			var way := places[i].normalized()
			_drops.append({ i = i, at = places[i], moving = way * randf_range(0.5, 2.5) + Vector3(0, randf_range(-0.5, 1.0), 0), turn = Basis(),
				spin = RCStage.scatter(randf_range(1.0, 5.0)), age = -randf_range(0.0, 0.12) })
		elif shown < BURSTS:
			shown += 1
			var at := cell_at(i)
			_fx.debris(at, tint.lerp(Color.WHITE, 0.3), 5, 6.0)
			_fx.sparks(at, places[i], tint, 9, 11.0, 100.0)
			if shown == 1:
				_fx.flash(at, tint, 5.0, 9.0, 0.2)
				_fx.sound("plasma_impact", 6, at, 0.55, 20.0, 130.0, 0.12, 3, null, 1.7)

func _grow(i: int) -> void:
	health[i] = most
	_shown[i] = 0.0
	_changed()
	if i % 4 == 0: # they come by the dozen
		_fx.sparks(cell_at(i), places[i], colour(), 4, 4.0, 90.0)
		_fx.sound("nano_grow", 3, cell_at(i), 0.6, 20.0, 120.0, 0.05, 3)

## Every physics step.
func step(delta: float) -> void:
	_quiet += delta
	for spin in _spins:
		spin.solid.transform = spin.now()

## Every frame.
func draw(delta: float) -> void:
	if not _drawn:
		return
	for spin in _spins:
		spin.drawn.transform = spin.now()
	var tint := colour()
	var power := _brightness()
	_look.set_shader_parameter("tint", tint)
	_lamp.set_shader_parameter("color", METAL.lerp(tint, power))
	_lamp.set_shader_parameter("power", 2.2 * power)
	_core.set_shader_parameter("color", METAL.lerp(tint, power))
	_core.set_shader_parameter("power", (0.8 + (2.0 * absf(sin(Time.get_ticks_msec() * 0.012)) if is_pressed() else 0.0)) * power)
	if _stale:
		_stale = false
		for i in health.size():
			var whole := health[i] / most
			_shown[i] = minf(_shown[i] + delta * 4.0, 1.0) if whole > 0.0 else 0.0
			_struck[i] = maxf(_struck[i] - delta * 6.0, 0.0)
			if whole > 0.0 and _shown[i] < 1.0 or _struck[i] > 0.0:
				_stale = true
			_drawn.set_instance_transform(i, Transform3D(_turns[i].scaled(Vector3.ONE * _shown[i]), places[i]))
			_drawn.set_instance_custom_data(i, Color(whole, _struck[i], fposmod(i * 0.618, 1.0)))
	_draw_drops(delta, tint)

# How bright its lights are, 0 to 1.
func _brightness() -> float:
	return 1.0

func _draw_drops(delta: float, tint: Color) -> void:
	for k in range(_drops.size() - 1, -1, -1):
		var one := _drops[k]
		one.age += delta
		if one.age < 0.0:
			continue
		one.moving.y -= 9.8 * delta
		one.at += one.moving * delta
		one.turn = Basis(one.spin.normalized(), one.spin.length() * delta) * one.turn
		if one.at.y < -high or one.age > DROP_LIFE: # it breaks up when it lands
			if k % 3 == 0:
				_fx.debris(middle() + one.at, tint.lerp(Color.WHITE, 0.3), 3, 3.0)
			_drops.remove_at(k)
	for k in mini(maxi(_drops.size(), _drops_drawn), DROPS):
		var shape := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		if k < _drops.size():
			shape = Transform3D((_drops[k].turn as Basis).orthonormalized() * _turns[_drops[k].i], _drops[k].at)
			_drawn.set_instance_custom_data(places.size() + k, Color(0.45, 0.0, fposmod(_drops[k].i * 0.618, 1.0)))
		_drawn.set_instance_transform(places.size() + k, shape)
	_drops_drawn = _drops.size()
