class_name RCMachine
extends Control
## The Forge's two machines (tools/make_machines.py), one at a time: the printer that makes parts, layer by layer, and the press
## that smashes the ones you scrap to bits (build/bits.gd). What's being looked at stands on the bed: the part itself if you have any, or what it would
## be, in light. It has a small studio of its own, drawn only while it can be seen.

signal struck
signal finished

const FILE := "res://parts/machines.glb"
const SHAPE := Vector2i(640, 540)
const REST := { print = 1.50, scrap = 1.72 } # how high what moves waits
const PRINTING := 2.0 # seconds from the first layer to the last
const LOWERING := 0.30 # before that, and
const RAISING := 0.35 # after it
const BLOWS: Array[float] = [0.18, 0.80, 1.42] # seconds in
const DOWN: Array[float] = [0.66, 0.34, 0.17] # how far each comes down, as a share of its height
const BROKEN: Array[float] = [0.34, 0.67, 1.0] # how much of it has come off by then
const OVER := 2.5
const PILE := 2.4 # how long what's left lies there after that
const SWEEP := 0.35
const COOL := 1.8

var mode := "print" # or "scrap"
var charge := 0.0 # it winds up as the button's held
var _studio: SubViewport
var _camera: Camera3D
var _still: Transform3D
var _pieces := {} # name -> MeshInstance3D
var _stand := Node3D.new() # the part itself
var _ghost := Node3D.new() # and in light
var _heat_light := OmniLight3D.new()
var _sparks: CPUParticles3D # thrown out by a blow
var _drips: CPUParticles3D # where it's printing
var _light := ShaderMaterial.new()
var _hot := ShaderMaterial.new()
var _cap := ShaderMaterial.new()
var _raw := RCModels.lit(Color(0.16, 0.15, 0.15), 0.6, 0.55) # where a bit broke off
var _cut := [] # the materials that stop at the layer being printed
var _bed: StandardMaterial3D
var _part := -1
var _grow := 1.0
var _tall := 1.0
var _wide := 1.0
var _running := -1.0 # seconds since it began, or -1
var _blow := 0
var _heat := 0.0
var _shake := 0.0
var _fresh := 0.0
var _swap := 0.0 # the machine's just changed, 1 to 0
var _side := 0.0 # where the head is along its beam
var _side_before := 0.0
var _warm := 0.0 # how much the wall behind is lit up
var _time := 0.0

var _heap := Node3D.new() # what it's smashed into
var _bits := [] # { node, made, home, body, was, now }, from the top down
var _pile := -1.0 # seconds until what's left is swept off, or -1
var _task := -1
var _working: RCBits
var _working_on := -1

static var _smashed := {} # part -> its bits, as { mesh, middle, box, points }
static var _shaders := {} # shader -> the same, with a cut

func _init() -> void:
	custom_minimum_size = SHAPE
	mouse_filter = MOUSE_FILTER_IGNORE
	var ghost := Shader.new() # it shows what's still to be printed, so it starts where the part stops
	ghost.code = _with_cut(preload("res://build/hologram.gdshader").code, "<", -1000.0)
	_light.shader = ghost
	_hot.shader = preload("res://build/hot.gdshader")
	_studio = RCInventory.studio(SHAPE, AABB(Vector3(-1.5, 0, -1), Vector3(3, 2, 2)), Vector3(0.42, 0.30, 1), 1.0)
	_studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera = _studio.get_child(-1)
	_camera.fov = 30.5
	_camera.look_at_from_position(Vector3(3.3, 2.75, 8.6), Vector3(0, 1.40, 0))
	_camera.environment.ambient_light_energy = 0.20
	_still = _camera.transform
	_studio.get_child(0).light_energy = 0.62
	_studio.get_child(0).rotation_degrees = Vector3(-42, 34, 0)
	_studio.get_child(0).shadow_enabled = true
	add_child(_studio)
	_cap.shader = preload("res://build/print_cap.gdshader")
	_dress()
	_studio.add_child(_stand)
	_studio.add_child(_ghost)
	_studio.add_child(_heap)
	_raw.emission_enabled = true
	_raw.emission = Color(1.0, 0.30, 0.04)
	_make_base()
	_heat_light.light_color = Color(1.0, 0.45, 0.12)
	_heat_light.omni_range = 5.0
	_heat_light.position = Vector3(0, 0.5, 1.1)
	_heat_light.light_energy = 0.0
	_studio.add_child(_heat_light)
	var front := OmniLight3D.new() # so the armour doesn't go flat
	front.position = Vector3(-3.0, 2.5, 4.0)
	front.omni_range = 9.0
	front.light_energy = 0.7
	front.light_color = Color(0.75, 0.9, 1.0)
	_studio.add_child(front)
	_sparks = _make_sparks(90, 0.75, true)
	_drips = _make_sparks(26, 0.35, false)

func _dress() -> void:
	var colors := {
		CREAM = RCModels.lit(Color(0.50, 0.485, 0.445), 0.05, 0.48), FRAME = RCModels.lit(Color(0.050, 0.055, 0.063), 0.2, 0.5),
		STEEL = RCModels.lit(Color(0.20, 0.21, 0.225), 0.5, 0.38), TRIM = RCModels.lit(Color(0.018, 0.020, 0.024), 0.1, 0.6),
		BRONZE = RCModels.lit(Color(0.42, 0.22, 0.07), 0.5, 0.35), RUBBER = RCModels.lit(Color(0.022, 0.022, 0.024), 0.0, 0.75), CHROME = RCModels.lit(Color(0.45, 0.47, 0.50), 0.55, 0.22),
		HAZARD = RCModels.lit(Color(0.72, 0.40, 0.02), 0.0, 0.5), GLOW = RCModels.glowing(RCModels.BLUE, 1.8), HOT = RCModels.glowing(Color(1.0, 0.25, 0.02), 1.0),
	}
	_bed = colors.HOT
	var file: Node = load(FILE).instantiate()
	for node: MeshInstance3D in file.find_children("*", "MeshInstance3D", true, false):
		var piece := MeshInstance3D.new()
		piece.mesh = node.mesh
		for i in piece.mesh.get_surface_count():
			piece.set_surface_override_material(i, colors.get(piece.mesh.surface_get_material(i).resource_name, colors.FRAME))
		_pieces[String(node.name)] = piece
		_studio.add_child(piece)
	file.free()
	for sign: Array in [["FORGE 01", Vector3(-0.98, -0.48, 1.0625), 34], ["BAY 13", Vector3(0.98, -0.48, 1.0625), 34], ["13", Vector3(-1.57, 0.23, 0.497), 64], ["13", Vector3(1.57, 0.23, 0.497), 64]]:
		var made := Label3D.new() # stencilled on
		made.text = sign[0]
		made.position = sign[1]
		made.rotation.x = -0.09 if sign[2] > 40 else 0.0 # the columns' armour leans back
		made.font = RCUi.font(700)
		made.font_size = sign[2] * 2
		made.pixel_size = 0.00135
		made.outline_size = 0
		made.modulate = Color(0.10, 0.11, 0.12, 0.85)
		_studio.add_child(made)

func _make_sparks(many: int, life: float, burst: bool) -> CPUParticles3D:
	var made := CPUParticles3D.new()
	var speck := BoxMesh.new()
	speck.size = Vector3(0.016, 0.016, 0.11) if burst else Vector3(0.011, 0.011, 0.05)
	speck.material = RCModels.glowing(Color(1.0, 0.42, 0.06), 6.0)
	made.mesh = speck
	made.emitting = false
	made.one_shot = burst
	made.explosiveness = 0.95 if burst else 0.0
	made.amount = many
	made.lifetime = life
	made.local_coords = false
	if burst:
		made.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		made.emission_ring_axis = Vector3.UP
		made.emission_ring_radius = 0.75
		made.emission_ring_inner_radius = 0.55
		made.emission_ring_height = 0.1
	made.direction = Vector3(0, 0.45, 1)
	made.spread = 180.0
	made.flatness = 0.55
	made.initial_velocity_min = 1.8 if burst else 0.4
	made.initial_velocity_max = 5.2 if burst else 1.5
	made.gravity = Vector3(0, -7.0, 0)
	made.particle_flag_rotate_y = true
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	made.scale_amount_curve = shrink
	_studio.add_child(made)
	return made

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _studio:
		_studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

func is_running() -> bool:
	return _running >= 0.0

func set_mode(to: String) -> void:
	if to != mode:
		mode = to
		_swap = 1.0
		_sweep()
		_dress_part()
		_get_ready()

func show_part(part: int) -> void:
	if part != _part:
		_part = part
		_fresh = 1.0
		_place_part()
	_running = -1.0
	_heat = 0.0
	_uncut()
	_sweep()
	_dress_part()
	_get_ready()

func _place_part() -> void:
	for stand: Node3D in [_stand, _ghost]:
		for node in stand.get_children():
			stand.remove_child(node)
			node.queue_free()
		var bounds := RCInventory.pieces(_part, stand)
		var middle := bounds.get_center()
		for node: MeshInstance3D in stand.get_children():
			node.position -= Vector3(middle.x, bounds.position.y, middle.z)
			if stand == _ghost:
				node.material_override = _light
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				node.material_overlay = _hot
		_wide = Vector2(bounds.size.x, bounds.size.z).length()
		_grow = minf(1.62 / _wide, 1.18 / bounds.size.y) * (0.72 if RCGrid.is_structural(RCTiers.part_of(_part)) and RCTiers.part_of(_part) != RCGrid.Part.PILOT else 1.0)
		_tall = bounds.size.y * _grow
	_wide *= _grow

func _dress_part() -> void:
	var there := RCStash.many(_part) > 0
	_stand.visible = there and _bits.is_empty()
	_ghost.visible = not there and _bits.is_empty()
	_stand.scale = Vector3.ONE * _grow
	_ghost.scale = Vector3.ONE * _grow
	_stand.position.y = 0.01
	_ghost.position.y = 0.01
	_light.set_shader_parameter("color", Color(0.30, 0.80, 1.0) if RCStash.is_known(_part) else Color(0.42, 0.50, 0.56))

func run() -> void:
	_running = 0.0
	_blow = 0
	_sweep()
	_stand.show()
	_ghost.visible = mode == "print"
	if mode == "print":
		_slice()
		_cut_to(0.0)
		RCSound.play("nano_start", RCSound.BAY, 0.4, 0.8)

# --- Printing: the part with everything above one height left out ---

func _slice() -> void:
	_cut = [_hot, _cap]
	var done := {}
	for node: MeshInstance3D in _stand.get_children():
		for i in node.mesh.get_surface_count():
			var was := node.mesh.surface_get_material(i)
			if not done.has(was):
				done[was] = _sliced(was)
				_cut.append(done[was])
			node.set_surface_override_material(i, done[was])

static func _with_cut(code: String, side: String, start: float) -> String:
	return code.replace("void fragment() {", "uniform float cut_at = %.1f;\nvoid fragment() {\n\tif ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y %s cut_at) {\n\t\tdiscard;\n\t}" % [start, side])

func _sliced(was: Material) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	var painted := was as ShaderMaterial
	var from: Shader = painted.shader if painted else preload("res://build/print_plain.gdshader")
	if not _shaders.has(from):
		var cut := Shader.new()
		cut.code = _with_cut(from.code, ">", 1000.0)
		_shaders[from] = cut
	made.shader = _shaders[from]
	if painted:
		for each: Dictionary in from.get_shader_uniform_list():
			made.set_shader_parameter(each.name, painted.get_shader_parameter(each.name))
	else:
		var plain := was as StandardMaterial3D
		made.set_shader_parameter("albedo", Color(0.75, 0.75, 0.78).linear_to_srgb() if plain.vertex_color_use_as_albedo else plain.albedo_color)
		made.set_shader_parameter("metal", plain.metallic)
		made.set_shader_parameter("rough", plain.roughness)
		if plain.emission_enabled:
			made.set_shader_parameter("glow", plain.emission * minf(plain.emission_energy_multiplier, 1.6))
	made.next_pass = _cap
	return made

func _cut_to(height: float) -> void:
	for material: ShaderMaterial in _cut:
		material.set_shader_parameter("cut_at", height)
	_light.set_shader_parameter("cut_at", height if height < 1000.0 else -1000.0)

func _uncut() -> void:
	_cut_to(1000.0)
	_cut.clear()
	for node: MeshInstance3D in _stand.get_children():
		for i in node.mesh.get_surface_count():
			node.set_surface_override_material(i, null)

# --- Smashing ---

## What the bits land on: the bed and the base round it. Nothing goes over the edge.
func _make_base() -> void:
	var base := StaticBody3D.new()
	base.physics_material_override = PhysicsMaterial.new()
	base.physics_material_override.friction = 0.9
	var bed := CylinderShape3D.new()
	bed.radius = 0.86
	bed.height = 0.2
	_solid(base, bed, Vector3(0, -0.10, 0))
	for one: Array in [[Vector3(2.20, 0.4, 1.84), Vector3(0, -0.25, 0)], [Vector3(3.68, 0.5, 2.0), Vector3(0, -0.39, 0)],
			[Vector3(0.6, 4, 2.2), Vector3(1.60, 1.8, 0)], [Vector3(0.6, 4, 2.2), Vector3(-1.60, 1.8, 0)],
			[Vector3(4, 4, 0.4), Vector3(0, 1.8, 1.19)], [Vector3(4, 4, 0.4), Vector3(0, 1.8, -1.19)]]:
		var box := BoxShape3D.new()
		box.size = one[0]
		_solid(base, box, one[1])
	_studio.add_child(base)

static func _solid(on: CollisionObject3D, shape: Shape3D, at: Vector3) -> void:
	var made := CollisionShape3D.new()
	made.shape = shape
	made.position = at
	on.add_child(made)

## Works out what it breaks into while it's still only being looked at.
func _get_ready() -> void:
	if mode != "scrap" or _part < 0 or RCStash.is_endless(_part) or _smashed.has(_part) or _working_on == _part:
		return
	_collect(true)
	var surfaces := []
	var nodes := _stand.get_children()
	for n in nodes.size():
		if nodes[n].mesh == RCModels.meshes["TeslaArcs"]: # nothing there to crush
			continue
		for i: int in nodes[n].mesh.get_surface_count():
			surfaces.append([nodes[n].mesh.surface_get_arrays(i), nodes[n].position, n * 100 + i])
	_working = RCBits.new()
	_working_on = _part
	_task = WorkerThreadPool.add_task(_working.work_out.bind(surfaces, _grow, _part + 1))

func _collect(wait := false) -> void:
	if _task < 0 or not (wait or WorkerThreadPool.is_task_completed(_task)):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var done := []
	var from: Array = RCTiers.pieces(_working_on)
	for bit in _working.bits:
		var mesh := ArrayMesh.new()
		for which: int in bit.surfaces:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			var had: Array = bit.surfaces[which]
			arrays[Mesh.ARRAY_VERTEX] = had[0]
			arrays[Mesh.ARRAY_NORMAL] = had[1]
			arrays[Mesh.ARRAY_TANGENT] = had[2]
			arrays[Mesh.ARRAY_TEX_UV] = had[3]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if which != RCBits.RAW:
				mesh.surface_set_material(mesh.get_surface_count() - 1, RCModels.meshes[from[floori(which / 100.0)]].surface_get_material(which % 100))
		done.append({ mesh = mesh, middle = bit.middle, box = bit.box, points = bit.points })
	_smashed[_working_on] = done
	_working = null
	_working_on = -1

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## Swaps the part for the same thing in bits, still together.
func _shatter() -> void:
	_get_ready()
	_collect(true)
	_stand.hide()
	for made: Dictionary in _smashed[_part]:
		var node := MeshInstance3D.new()
		node.mesh = made.mesh
		RCInventory.tint(node, _part)
		for i in made.mesh.get_surface_count():
			if not made.mesh.surface_get_material(i):
				node.set_surface_override_material(i, _raw)
		node.material_overlay = _hot
		node.transform = Transform3D(_stand.basis.orthonormalized(), _stand.position) * Transform3D(Basis(), made.middle)
		_heap.add_child(node)
		_bits.append({ node = node, made = made, high = made.middle.y + made.box.end.y + randf_range(-0.06, 0.06) * _tall, body = null, was = node.transform, now = node.transform })
	_bits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.high > b.high)

func _knock_off(share: float) -> void:
	var until := ceili(_bits.size() * share)
	for i in _bits.size():
		var bit: Dictionary = _bits[i]
		if bit.body:
			bit.body.apply_central_impulse(Vector3(randf_range(-0.3, 0.3), randf_range(0.4, 1.1), randf_range(-0.3, 0.3))) # they all jump
		elif i < until:
			_let_fall(bit)
		else: # it's holding on, but not as straight as it was
			bit.node.rotate(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf_range(0.04, 0.14))
			bit.node.position += Vector3(randf_range(-0.02, 0.02), -0.015, randf_range(-0.02, 0.02))
			bit.was = bit.node.transform
			bit.now = bit.was

func _let_fall(bit: Dictionary) -> void:
	var body := RigidBody3D.new()
	var box: AABB = bit.made.box
	var shape: Shape3D
	if box.size[box.size.min_axis_index()] < 0.03:
		shape = BoxShape3D.new()
		shape.size = box.size.max(Vector3.ONE * 0.03)
	else:
		shape = ConvexPolygonShape3D.new()
		shape.points = bit.made.points
	_solid(body, shape, Vector3.ZERO)
	body.transform = bit.node.transform
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.8
	body.physics_material_override.bounce = 0.12
	body.angular_damp = 1.2
	body.gravity_scale = 1.25
	var out := Vector3(body.position.x, 0, body.position.z).normalized() + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
	var in_ := -Vector3(body.position.x, 0, body.position.z) * 1.5 # so it ends as a heap, whatever shape it was
	body.linear_velocity = in_ + out * randf_range(0.0, 0.8) + Vector3.UP * randf_range(0.0, 1.3)
	body.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	_heap.add_child(body)
	bit.body = body

func _physics_process(_delta: float) -> void:
	for bit: Dictionary in _bits:
		if bit.body:
			bit.was = bit.now
			bit.now = bit.body.transform

func _move_bits() -> void:
	var small := 1.0 if _pile < 0.0 else clampf(_pile / SWEEP, 0.001, 1.0)
	for bit: Dictionary in _bits:
		if bit.body:
			bit.node.transform = bit.was.interpolate_with(bit.now, Engine.get_physics_interpolation_fraction()).scaled_local(Vector3.ONE * small)

func _sweep() -> void:
	for node in _heap.get_children():
		node.queue_free()
	_bits.clear()
	_pile = -1.0

# --- Moving ---

func _strike() -> void:
	RCSound.play("build_place_%d" % (_blow + 1), RCSound.BAY, 0.8, 0.5 - 0.05 * _blow)
	RCSound.play("plasma_impact_%d" % (_blow + 1), RCSound.BAY, 0.22, 0.75)
	_shake = 1.0
	_heat = 0.35 + 0.1 * _blow
	if _blow == 0:
		_shatter()
	_knock_off(BROKEN[_blow])
	_sparks.position.y = minf(_tall * DOWN[_blow], 0.6) + 0.05
	_sparks.restart()
	struck.emit()
	_blow += 1

func _process(delta: float) -> void:
	if not is_visible_in_tree() or _part < 0:
		return
	delta = minf(delta, 0.05)
	_time += delta
	_fresh = move_toward(_fresh, 0.0, delta * 3.2)
	_swap = move_toward(_swap, 0.0, delta * 2.4)
	_shake = move_toward(_shake, 0.0, delta * 3.4)
	if _running >= 0.0:
		_running += delta
	var height: float = REST[mode] + 0.7 * _swap * _swap
	var warm := 0.0
	if mode == "print":
		height -= 0.05 * charge
		var side := 0.55 * sin(_time * 0.7) * (1.0 - charge)
		if _running >= 0.0:
			var share := clampf((_running - LOWERING) / PRINTING, 0.0, 1.0)
			var layer := 0.01 + _tall * share
			warm = float(share > 0.0 and share < 1.0)
			_cut_to(layer if share < 1.0 else 1000.0)
			var down := smoothstep(0.0, LOWERING, _running) * (1.0 - smoothstep(0.0, RAISING, _running - LOWERING - PRINTING))
			height = lerpf(height, layer + 0.015, down)
			var was := _side
			side = lerpf(side, sin(_running * 19.0) * _wide * 0.42, down)
			if warm and signf(was - _side_before) != signf(side - was): # it's turned round at the end of a layer
				RCSound.play("menu_point_2", RCSound.BAY, 0.30, 1.0 + 0.7 * share)
		_side_before = _side
		_side = side
		_drips.emitting = warm > 0.0
		_drips.position = Vector3(_side, height + 0.01, 0)
		if _running >= LOWERING + PRINTING + RAISING:
			_finish()
	else:
		_drips.emitting = false
		height += 0.16 * charge + 0.006 * sin(_time * 60.0) * charge
		if _running >= 0.0:
			height = _ram_at(_running)
			while _blow < BLOWS.size() and _running >= BLOWS[_blow]:
				_strike()
			if _running >= OVER:
				_finish()
	_collect()
	if _pile >= 0.0:
		_pile -= delta
		if _pile < 0.0: # and there's the next one
			_sweep()
			_dress_part()
			_fresh = 1.0
	_move_bits()
	if _running < 0.0 or mode == "scrap":
		_heat = maxf(_heat - delta / COOL, 0.0)
	for piece: String in _pieces:
		_pieces[piece].visible = piece.begins_with("Printer") == (mode == "print")
	_pieces.PressRam.position.y = height
	_pieces.PrinterBeam.position.y = height
	_pieces.PrinterHead.position = Vector3(_side, height, 0)
	if _running < 0.0:
		_stand.rotation.y += delta * 0.55
	_ghost.rotation = _stand.rotation
	_hot.set_shader_parameter("heat", _heat)
	_raw.emission_energy_multiplier = 5.0 * _heat
	_light.set_shader_parameter("strength", (0.75 if RCStash.is_known(_part) else 0.4) * (0.45 if _running >= 0.0 else 1.0) + 0.9 * _fresh + 0.7 * charge)
	_heat_light.position = Vector3(_side, height + 0.12, 0.35) if warm else Vector3(0, 0.5, 1.1)
	_heat_light.light_energy = _heat * 2.2 + _shake * 3.0 + charge * 1.0 + warm * (1.1 + 0.3 * sin(_time * 47.0))
	_bed.emission_energy_multiplier = 1.0 + 0.25 * sin(_time * 1.7) + 4.0 * charge + 3.0 * _heat + 1.5 * warm
	_warm = lerpf(_warm, clampf(_heat + _shake * 0.6 + charge * 0.4 + warm * 0.55, 0.0, 1.0), 1.0 - exp(-14.0 * delta))
	_camera.transform = _still
	_camera.position += Vector3(sin(_time * 91.0), cos(_time * 77.0), 0) * 0.045 * _shake * _shake
	queue_redraw()

func _ram_at(time: float) -> float:
	var rest: float = REST.scrap
	for i in range(BLOWS.size() - 1, -1, -1):
		var hit := maxf(_tall * DOWN[i], 0.03)
		var since := time - BLOWS[i]
		var last := i == BLOWS.size() - 1
		if since >= 0.0: # back up, slower, and down again for the next
			var up := lerpf(hit, rest if last else hit + 0.6, smoothstep(0.05, 0.7 if last else 0.34, since))
			if not last and time > BLOWS[i + 1] - 0.10:
				return lerpf(maxf(_tall * DOWN[i + 1], 0.03), hit + 0.6, pow((BLOWS[i + 1] - time) / 0.10, 0.5))
			return up
	return lerpf(maxf(_tall * DOWN[0], 0.03), rest, pow(clampf((BLOWS[0] - time) / 0.13, 0.0, 1.0), 0.5))

func _finish() -> void:
	_running = -1.0
	if mode == "print":
		_heat = 0.12
	else:
		_pile = PILE
	_uncut()
	_dress_part()
	finished.emit()

# --- Drawing ---

func _draw() -> void:
	# A corner of the bay for it to stand in: a wall with a lamp behind, and the floor.
	var floor_ := size.y * 0.80
	draw_style_box(_back(), Rect2(Vector2.ZERO, size))
	var dim := Color(0.055, 0.075, 0.092)
	draw_polygon(PackedVector2Array([Vector2(3, 90), Vector2(size.x - 3, 90), Vector2(size.x - 3, floor_), Vector2(3, floor_)]), PackedColorArray([RCUi.RECESS, RCUi.RECESS, dim.lightened(0.05), dim.lightened(0.05)]))
	draw_polygon(PackedVector2Array([Vector2(3, floor_), Vector2(size.x - 3, floor_), Vector2(size.x - 3, size.y - 24), Vector2(3, size.y - 24)]), PackedColorArray([dim.darkened(0.25), dim.darkened(0.25), RCUi.RECESS, RCUi.RECESS]))
	for x: float in [0.09, 0.91]:
		draw_rect(Rect2(size.x * x - 5, 70, 10, floor_ - 130), Color(RCUi.CYAN, 0.10))
		draw_rect(Rect2(size.x * x - 1.5, 74, 3, floor_ - 138), Color(RCUi.CYAN, 0.55))
	var warm := _warm
	if warm > 0.005:
		var middle := Vector2(size.x / 2.0, size.y * 0.55)
		var glow := PackedVector2Array([middle])
		var shades := PackedColorArray([Color(1.0, 0.42, 0.08, 0.34 * warm)])
		for i in 33:
			glow.append(middle + Vector2.from_angle(TAU * i / 32.0) * Vector2(size.x * 0.48, size.y * 0.42))
			shades.append(Color(1.0, 0.3, 0.02, 0.0))
		for i in 32:
			draw_polygon(PackedVector2Array([glow[0], glow[i + 1], glow[i + 2]]), PackedColorArray([shades[0], shades[1], shades[1]]))
	draw_texture_rect(_studio.get_texture(), Rect2(Vector2.ZERO, size), false)

static var _frame: StyleBoxFlat
static func _back() -> StyleBoxFlat:
	if not _frame:
		_frame = RCUi.box(RCUi.RECESS, RCUi.EDGE, 0, 18)
	return _frame
