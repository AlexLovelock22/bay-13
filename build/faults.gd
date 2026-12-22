class_name RCFaults
extends Node3D
## The wreck's broken-off engines, not quite dead: now and then one of them spits blue sparks, and some of those times it coughs
## up a puff of bluish smoke. Only looks, and each computer has its own. Where they are is RCWreck.BELLS.

const SEEN_FROM := 320.0 # further off, it doesn't bother
const QUIET := [5.0, 14.0] # s between one fault and the next
const COUGHS := 0.35 # how many of them make smoke
const AT_ONCE := 2
const SPARK := Color(0.35, 0.95, 1.9) * 3.0
const SMOKE := Color(0.17, 0.33, 0.66)

var _sparks: GPUParticles3D
var _smoke: GPUParticles3D
var _slots: Array[Dictionary] = [] # each a light, and the fault it's showing, if any
var _wait := 1.0
var _last := -1

func _init(ground: float) -> void: # how high that is under them, in the world
	_sparks = _system(420, 9.0, 0.35, true, ground)
	_smoke = _system(110, -0.55, 0.55, false, ground)
	for i in AT_ONCE:
		var light := OmniLight3D.new()
		light.light_color = Color(0.45, 0.70, 1.0)
		light.light_specular = 0.4
		light.shadow_enabled = false
		light.hide()
		add_child(light)
		_slots.append({ light = light, left = 0.0 })

func _system(amount: int, gravity: float, drag: float, spark: bool, ground: float) -> GPUParticles3D:
	var moves := ShaderMaterial.new()
	moves.shader = preload("res://build/particles.gdshader")
	for named: Array in [["gravity", gravity], ["drag", drag], ["bounce", spark], ["along_path", spark], ["floor_height", ground]]:
		moves.set_shader_parameter(named[0], named[1])
	var made := GPUParticles3D.new()
	if spark:
		var streak := BoxMesh.new()
		streak.size = Vector3(0.065, 0.95, 0.065)
		var glow := StandardMaterial3D.new()
		glow.vertex_color_use_as_albedo = true
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		streak.material = glow
		made.draw_pass_1 = streak
	else:
		var puff := QuadMesh.new()
		var look := ShaderMaterial.new()
		look.shader = preload("res://build/vapour.gdshader")
		look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
		puff.material = look
		made.draw_pass_1 = puff
	made.process_material = moves
	made.amount = amount
	made.lifetime = 5.0
	made.fixed_fps = 0
	made.local_coords = false
	made.emitting = false
	made.visibility_aabb = AABB(Vector3(10, -8, -35), Vector3(60, 60, 70))
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made)
	return made

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_visible_in_tree() or not camera or camera.global_position.distance_to(global_position) > SEEN_FROM:
		for slot in _slots:
			_stop(slot)
		return
	_wait -= delta
	for slot in _slots:
		if slot.left > 0.0:
			_carry_on(slot, delta)
		elif _wait <= 0.0:
			start(slot, randf() < COUGHS)
			_wait = randf_range(0.10, 0.35) if randf() < 0.12 else randf_range(QUIET[0], QUIET[1]) # sometimes two go off together

## Sets one off.
func start(slot: Dictionary, cough: bool) -> void:
	var which := randi() % RCWreck.BELLS.size()
	if which == _last:
		which = (which + 1) % RCWreck.BELLS.size()
	_last = which
	var bell: Array = RCWreck.BELLS[which]
	var size: float = bell[2]
	var inside := randf() < 0.7 # or round its throat
	slot.at = Vector3(bell[3], bell[0], bell[1])
	slot.size = size
	slot.inside = inside
	slot.left = randf_range(0.25, 0.9)
	slot.smoking = 1.6 if cough else 0.0
	slot.power = 1.0
	slot.flick = 0.0
	slot.light.position = slot.at + Vector3((13.0 if inside else 5.0) * size, 0, 0 if inside else 3.4 * size)
	slot.light.omni_range = 15.0 * size
	_spit(slot, 34 if cough else 12, 1.0)
	if cough:
		for i in 11:
			_puff(slot, randf_range(7.0, 19.0), randf_range(1.9, 2.9), randf_range(2.8, 4.4))

func _carry_on(slot: Dictionary, delta: float) -> void:
	slot.left -= delta
	slot.flick -= delta
	if slot.flick <= 0.0: # it stutters
		slot.flick = randf_range(0.03, 0.11)
		slot.power = randf_range(0.35, 1.0) if randf() < 0.72 else 0.0
	if slot.power > 0.0 and randf() < delta * 14.0:
		_spit(slot, randi_range(2, 7), 0.7)
	if slot.smoking > 0.0 and randf() < delta * 5.0: # wisps after a cough
		_puff(slot, randf_range(4.0, 8.0), randf_range(1.0, 1.6), randf_range(2.0, 3.2))
	slot.light.visible = slot.power > 0.0
	slot.light.light_energy = slot.power * 3.0
	if slot.left <= 0.0:
		_stop(slot)

func _stop(slot: Dictionary) -> void:
	slot.left = 0.0
	slot.light.hide()

func _spit(slot: Dictionary, count: int, hard: float) -> void:
	var size: float = slot.size
	var way := Vector3.RIGHT
	var from: Vector3 = slot.at + Vector3(12.8 * size, 0, 0) # its mouth, so none of them rattle about inside
	if not slot.inside: # off one side of its throat
		var turn := randf() * TAU
		var out := Vector3(0, cos(turn), sin(turn))
		way = (out + Vector3.RIGHT * 0.5).normalized()
		from = slot.at + Vector3(4.6 * size, 0, 0) + out * 2.9 * size
	for i in count:
		var moving := RCStage.cone(way, 24.0 if slot.inside else 50.0) * randf_range(20.0, 48.0) * hard * lerpf(0.7, 1.0, size)
		RCEffects._send(_sparks, global_transform * from, global_basis * moving, SPARK, randf_range(0.35, 1.1), 0.0, randf_range(0.6, 1.2), 0.15)

func _puff(slot: Dictionary, speed: float, wide: float, life: float) -> void:
	var size: float = slot.size
	var from: Vector3 = slot.at + Vector3(randf_range(11.0, 13.5) * size, randf_range(-1.2, 1.8) * size, randf_range(-1.6, 1.6) * size)
	var moving := RCStage.cone(Vector3.RIGHT, 16.0) * speed * size
	RCEffects._send(_smoke, global_transform * from, global_basis * moving, SMOKE * randf_range(0.85, 1.12), life, 0.0, wide * lerpf(0.75, 1.0, size), randf_range(2.2, 3.0))
