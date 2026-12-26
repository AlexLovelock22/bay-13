class_name RCCells
extends Node3D
## Something made of cells round a core, that robots shoot out one by one: a tower to fight over (build/tower.gd), or a base's reactor
## (build/reactor.gd). The arena has them (build/arena.gd), and build/tower_hud.gd shows how they stand.

const STRONGER := 1.6 # each tier's cells have this many times the last one's health: about as much more as guns do
const BLASTED := 2.5 # plasma does this many times as much to them: on a robot its blast gets lots of parts at once
const NOBODY := -1
const NEUTRAL := Color(0.95, 0.50, 0.08)
const OURS := Color(0.03, 0.26, 0.95)
const THEIRS := Color(0.90, 0.05, 0.03)
const METAL := Color(0.16, 0.17, 0.19)

signal hurt_by(who: RCRobot, amount: float, where: Vector3)

var led := false # a server decides what happens to it, and says (hear)
var team := NOBODY
var _whose := NOBODY # to start with
var health := PackedFloat32Array() # each cell's. 0: it's gone
var most := 1.0 # and what it is when it's whole
var high := 1.0 # metres up to the core
var out := 1.0 # from there to the middle of each cell
var size := 1.0 # of a cell, from its middle to its corners
var places: PackedVector3Array # which way each cell is from the core
var _fx: RCStage
var _quiet := 1e6 # seconds since it was last hurt
var _solid := StaticBody3D.new()
var _cells: Array[MeshInstance3D] = []
var _looks: Array[StandardMaterial3D] = []
var _core: StandardMaterial3D
var _shown := PackedFloat32Array() # how big each is drawn

static var _twelve := PackedVector3Array()
static var _twenty := PackedVector3Array()
static var _mesh: ArrayMesh

func _init(stage: RCStage, whose: int, each: float, tier: int, round_: PackedVector3Array) -> void:
	_fx = stage
	team = whose
	_whose = whose
	places = round_
	most = roundf(each * pow(STRONGER, tier - 1))
	health.resize(places.size())
	health.fill(most)
	_shown.resize(places.size())
	_shown.fill(1.0)
	_solid.collision_layer = RCRobot.WORLD_LAYER
	_solid.collision_mask = 0
	add_child(_solid)

## Twelve ways out from the middle, evenly spread: the corners of an icosahedron.
static func twelve() -> PackedVector3Array:
	if not _twelve:
		var far := (1.0 + sqrt(5.0)) / 2.0
		for a: float in [-1.0, 1.0]:
			for b: float in [-far, far]:
				for way: Vector3 in [Vector3(a, b, 0), Vector3(0, a, b), Vector3(b, 0, a)]:
					_twelve.append(way.normalized())
	return _twelve

## And twenty, in the gaps between those: the corners of a dodecahedron.
static func twenty() -> PackedVector3Array:
	if not _twenty:
		var far := (1.0 + sqrt(5.0)) / 2.0
		for a: float in [-1.0, 1.0]:
			for b: float in [-1.0, 1.0]:
				for c: float in [-1.0, 1.0]:
					_twenty.append(Vector3(a, b, c).normalized())
				for way: Vector3 in [Vector3(a / far, 0, b * far), Vector3(0, b * far, a / far), Vector3(b * far, a / far, 0)]:
					_twenty.append(way.normalized())
	return _twenty

# --- What it looks like, and what robots bump into ---

## A drum: how far up its middle is, how tall, and how wide at the bottom and the top.
func _drum(up: float, tall: float, bottom: float, top: float) -> void:
	var shape := CylinderShape3D.new()
	shape.height = tall
	shape.radius = (bottom + top) / 2.0
	RCRobot.add_shape(_solid, shape, Transform3D(Basis(), Vector3(0, up, 0)))
	if _fx.draws:
		var mesh := CylinderMesh.new()
		mesh.height = tall
		mesh.bottom_radius = bottom
		mesh.top_radius = top
		mesh.radial_segments = 8
		_show(mesh, Transform3D(Basis(), Vector3(0, up, 0)), _metal())

## The core, this big, and a strut out to each cell.
func _round_core(big: float, thick: float) -> void:
	var ball := SphereShape3D.new()
	ball.radius = big
	RCRobot.add_shape(_solid, ball, Transform3D(Basis(), Vector3(0, high, 0)))
	if not _fx.draws:
		return
	_core = _glow()
	_show(_cell_mesh(), Transform3D(Basis.from_scale(Vector3.ONE * big * 1.2), Vector3(0, high, 0)), _core)
	var strut := CylinderMesh.new()
	strut.top_radius = thick * 0.6
	strut.bottom_radius = thick
	strut.height = out
	strut.radial_segments = 6
	for way in places:
		_show(strut, Transform3D(Basis(Quaternion(Vector3.UP, way)), Vector3(0, high, 0) + way * out / 2.0), _metal())
		var look := _glow()
		_looks.append(look)
		_cells.append(_show(_cell_mesh(), Transform3D(Basis(), Vector3(0, high, 0) + way * out), look))

func _show(mesh: Mesh, at: Transform3D, look: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at
	node.material_override = look
	add_child(node)
	return node

static func _metal() -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = METAL
	look.metallic = 0.5
	look.roughness = 0.55
	return look

static func _glow() -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.roughness = 0.25
	look.emission_enabled = true
	return look

## A dodecahedron, a metre from its middle to its corners: twelve flat sides, each with five corners.
static func _cell_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var corners := twenty()
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in twelve():
		var side: Array = Array(corners)
		side.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.dot(face) > b.dot(face))
		side = side.slice(0, 5)
		var across: Vector3 = (side[0] - face * side[0].dot(face)).normalized()
		var over := face.cross(across)
		side.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2(a.dot(over), a.dot(across)) > atan2(b.dot(over), b.dot(across)))
		for i in [0, 1, 2, 0, 2, 3, 0, 3, 4]:
			made.set_normal(face)
			made.add_vertex(side[i])
	_mesh = made.commit()
	return _mesh

# --- Being shot ---

func middle() -> Vector3:
	return global_position + Vector3.UP * high

func cell_at(i: int) -> Vector3:
	return middle() + places[i] * out

func cells_left() -> int:
	var left := 0
	for one in health:
		left += 1 if one > 0.0 else 0
	return left

## How much of it there is, 0 to 1.
func wholeness() -> float:
	var left := 0.0
	for one in health:
		left += one
	return left / (most * health.size())

## As it was to start with.
func renew() -> void:
	team = _whose
	health.fill(most)
	_shown.fill(0.0)
	_quiet = 1e6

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

## The first cell a shot from here meets, as RCArena.trace() has it, or {}.
func raycast(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var off := from - middle()
	var along := -off.dot(dir)
	var wide := out + size
	if along < -wide or along > reach + wide or (off + dir * along).length_squared() > wide * wide:
		return {}
	var best := {}
	for i in health.size():
		if health[i] <= 0.0:
			continue
		var to := off - places[i] * out
		var near := -to.dot(dir)
		var inside := size * size - (to + dir * near).length_squared()
		if inside < 0.0:
			continue
		var distance := near - sqrt(inside)
		if distance < 0.0 or distance > reach:
			continue
		reach = distance
		var where := from + dir * distance
		best = { position = where, normal = (where - cell_at(i)).normalized(), distance = distance, tower = self, cell = i }
	return best

## Takes health off some of its cells (which -> how much). Returns how many that shot out, or -1 if it hurt nothing, as RCRobot.damage() does.
func damage(hurt: Dictionary, by: RCRobot) -> int:
	if led or by.team == team or is_safe():
		return -1
	var gone := 0
	var lost := 0.0
	var worst := -1
	for i: int in hurt:
		if health[i] <= 0.0 or hurt[i] <= 0.0:
			continue
		if worst < 0 or hurt[i] > hurt[worst]:
			worst = i
		lost += minf(hurt[i], health[i])
		health[i] = maxf(health[i] - hurt[i], 0.0)
		if health[i] <= 0.0:
			gone += 1
			_burst(i)
	if worst < 0:
		return -1
	_quiet = 0.0
	hurt_by.emit(by, lost, cell_at(worst))
	_lost(gone, by.team)
	return gone

## How it stands, for the server to send: whose it is, then what each cell has left.
func told() -> PackedInt32Array:
	var numbers := PackedInt32Array([team])
	for one in health:
		numbers.append(ceili(one))
	return numbers

## The same, heard from the server. Fresh is how it is at the start of a round, or when you've only just got here, so none of that's news.
func hear(numbers: PackedInt32Array, fresh: bool) -> void:
	if numbers.size() != health.size() + 1:
		return
	if fresh:
		renew()
	var gone := 0
	for i in health.size():
		var before := health[i]
		var now := float(numbers[i + 1])
		if not fresh:
			if now < before:
				_quiet = 0.0
			if before > 0.0 and now <= 0.0:
				gone += 1
				_burst(i)
			elif before <= 0.0 and now > 0.0:
				_grow(i)
		health[i] = now
	var from := team
	team = numbers[0]
	if not fresh:
		_heard(from, gone)

# What's just been heard had it another team's before, and this many cells shot out.
func _heard(_from: int, _gone: int) -> void:
	pass

# Some of it's been shot out, by a team.
func _lost(_gone: int, _by: int) -> void:
	pass

## A plasma shell going off near it.
func blast(where: Vector3, radius: float, amount: float, by: RCRobot, struck := -1, direct := 0.0) -> int:
	if not is_by(where, radius):
		return -1
	var hurt := {}
	for i in health.size():
		var off := maxf(where.distance_to(cell_at(i)) - size, 0.0)
		if i == struck:
			hurt[i] = direct * BLASTED
		elif off < radius:
			hurt[i] = amount * BLASTED * (1.0 - off / radius)
	return damage(hurt, by)

func _burst(i: int) -> void:
	var at := cell_at(i)
	_fx.debris(at, colour().lerp(Color.WHITE, 0.3), 14, 7.0)
	_fx.sparks(at, places[i], colour(), 26, 12.0, 100.0)
	_fx.flash(at, colour(), 7.0, 12.0, 0.25)
	_fx.sound("plasma_impact", 6, at, 0.9, 20.0, 160.0, 0.05, 3, null, 1.35)

func _grow(i: int) -> void:
	health[i] = most
	_shown[i] = 0.0
	_fx.sparks(cell_at(i), places[i], colour(), 6, 4.0, 90.0)
	_fx.sound("nano_grow", 3, cell_at(i), 0.7, 20.0, 120.0, 0.05, 3)

## Every physics step.
func step(delta: float) -> void:
	_quiet += delta

## Every frame: bright while they're whole, and flickering as they go.
func draw(delta: float) -> void:
	if not _core:
		return
	var tint := colour()
	_core.albedo_color = tint * 0.35
	_core.emission = tint
	_core.emission_energy_multiplier = 0.7 + (1.6 * absf(sin(Time.get_ticks_msec() * 0.012)) if is_pressed() else 0.0)
	for i in health.size():
		var whole := health[i] / most
		_cells[i].visible = whole > 0.0
		if whole <= 0.0:
			continue
		_shown[i] = minf(_shown[i] + delta * 4.0, 1.0)
		_cells[i].scale = Vector3.ONE * size * lerpf(0.2, 1.0, _shown[i])
		_looks[i].albedo_color = tint.lerp(Color(0.05, 0.05, 0.05), 0.35 + 0.4 * (1.0 - whole))
		_looks[i].emission = tint
		_looks[i].emission_energy_multiplier = lerpf(0.03, 0.45, whole) * (1.0 if whole > 0.5 or randf() > 0.25 else 0.3)
