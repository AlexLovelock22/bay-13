class_name RCEffects
extends RCStage
## Sparks, debris, flashes, laser bolts and explosions, after RC26's RCEffects.cpp. Nothing here casts shadows.

const BOLT_SPEED := 1250.0 # m/s: the shot lands at once, this is just how fast its streak flies
const BOLT_LONGEST := 0.14 # seconds: from further off it flies faster, or it would arrive long after the damage
const BOLT_FADES := 400.0 # metres: as far as one that hits nothing is drawn
const BOLT_LENGTH := 20.0
const LIGHTS := 8
const BEAM_LIFE := 0.7
const BOLT := Color(0.2, 0.5, 1.0)
const HOSTILE := Color(1.0, 0.11, 0.05) # enemies' shots

## The sounds of a fight, and how many versions there are of each.
const SOUNDS := { laser_fire = 5, laser_hit = 4, rail_fire = 3, rail_empty = 0, rail_reload = 0, rail_charge = 0, rail_load = 6, plasma_fire = 6, plasma_charge = 0, plasma_reloaded = 0, plasma_trail = 0, plasma_impact = 6, field_hit = 3, field_slam = 0, water_hit = 3, water_blast = 0, near_zip = 4, near_crack = 2, nano_start = 0, nano_mend = 3, nano_grow = 3, tesla_hit = 4 }

## For the setting: what share of the sparks, dust and spray there is, how many scorch marks and how long they last, how many ripples
## shots make, how many tyre tracks and for how long, how many robots blow the grass about, and whether the forcefield has its heat haze.
const DETAIL := [
	{ bits = 0.35, marks = 0.24, lasts = 0.6, ripples = 8, tracks = 0.2, stay = 20.0, washers = 1, haze = false },
	{ bits = 0.67, marks = 0.5, lasts = 1.0, ripples = 16, tracks = 0.5, stay = 40.0, washers = 3, haze = true },
	{ bits = 1.0, marks = 1.0, lasts = 1.0, ripples = 32, tracks = 1.0, stay = 40.0, washers = 6, haze = true },
]
const CHIP_DRAG := 0.3
const FALLING := 32 # bits at once that splash when they land
const NEAR := 5.0 # metres past the edge of your robot that you hear enemies' shots go by

## How bright glowing things are next to RC26's colours.
const GLOW := 4.0

## Where effects can be. Look somewhere that's all outside this and Godot doesn't draw them, so it has to cover every map: the first
## is measured from the arena, and the second from the middle of the world, which the yard is 2560 m from.
const AROUND := AABB(Vector3(-500, -150, -500), Vector3(1000, 600, 1000))
const EVERYWHERE := AABB(Vector3.ONE * -8000, Vector3.ONE * 16000)

var _systems: Array[GPUParticles3D] = []
var _sparks := _system(1536, 9.0, 2.0, true, true, Vector3(0.025, 0.09, 0.025), true)
var _motes := _system(1024, 0.0, 0.0, false, false, Vector3.ONE, true)
var _chips := _system(3072, 9.8, CHIP_DRAG, true, false, Vector3.ONE, false)
var _hover_sparks := _system(1024, 0.0, 0.0, false, false, Vector3.ONE, true)
var _dust := _system(1024, -0.6, 3.0, false, false, Vector3.ONE, false)
var _spray := _system(1536, 9.8, 0.8, false, false, Vector3.ONE, false)
var _steam := _puff_system(512, -0.5, 1.6, preload("res://build/vapour.gdshader"))
var _puffs := _puff_system(1536, 0.5, 5.0, preload("res://build/impact.gdshader"))
var _plumes := _puff_system(2048, 9.8, 0.7, preload("res://build/impact.gdshader")) # white water
var _bolts := _layer(_streak_mesh(), true)
var _balls := _layer(_ball_mesh(), false)
var _beams := _layer(_beam_mesh(), true)
var _static := _layer(QuadMesh.new(), false, preload("res://build/static.gdshader"))
var _shells := _layer(BoxMesh.new(), false, preload("res://build/nano_shell.gdshader"), 320)
var _fields := _layer(QuadMesh.new(), false, preload("res://build/nano_field.gdshader"))
var _sight := _layer(_beam_mesh(), false, preload("res://build/laser_line.gdshader"))
var _bursts := _layer(_quad(), false, preload("res://build/plasma_burst.gdshader"))
var _rings := _layer(_quad(), false, preload("res://build/plasma_ring.gdshader"))
var _scorches := RCScorch.new()
var _tracks: RCTracks # null where there's no dirt
var pollen: RCPollen # the same
static var _bits := 1.0 # what share of the sparks, dust and spray is sent
var _falling: Array[Dictionary] = [] # bits on their way into the river: where they'll go in, how big they are, and in how long
var _near_wait := 0.0 # until another shot going past you is heard
var _live_plasma := [[], []] # what's in each of those
var _last_burst := [-1.0, Vector3.ZERO, 0] # when and where, and how many went off together
var _live_beams: Array[Dictionary] = []
var _live_bolts: Array[Dictionary] = []
var _live_balls: Array[Dictionary] = []
var _live_shells: Array[Dictionary] = []
var _live_bursts: Array[Dictionary] = []
var _clouds := {} # robot -> the cloud over the part of it being healed
var _lights: Array[OmniLight3D] = []
var _flashes: Array[Dictionary] = []
var _next_light := 0
var volume := 1.0 # of everything sound() plays
var colours: RCColours # what colour everything here is
var field: RCField # round the map
var _crackles := [] # this frame's: each a muzzle, or null, and a colour
var _sighted := false
var _last := {} # sound -> which version played last
var _loaded := {} # sounds, kept: Godot reads them from disk again otherwise, each time the last of one stops
var _playing := {} # sound -> its players, oldest first

func _init() -> void:
	draws = true

func _ready() -> void:
	add_child(_scorches)
	process_priority = 70 # after the robot, the camera and the weapons
	for i in LIGHTS:
		_lights.append(make_light())
		_flashes.append({ age = 1.0, life = 1.0, energy = 0.0 })
	# Everything a fight needs is made ready now, or it'd stop for a moment the first time each is used.
	for file: String in SOUNDS:
		for k in maxi(SOUNDS[file], 1):
			_stream(file + ("_%d" % (k + 1) if SOUNDS[file] else ""))
	for color: Color in [RCWeapons.PLASMA, HOSTILE]:
		plasma_ball(Vector3.ZERO, color, false).finish()

func _stream(named: String) -> AudioStream:
	if not _loaded.has(named):
		_loaded[named] = load("res://audio/%s.wav" % named)
	return _loaded[named]

func make_light() -> OmniLight3D:
	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_specular = 0.3
	light.hide()
	add_child(light)
	return light

func _puff_system(amount: int, gravity: float, drag: float, shader: Shader) -> GPUParticles3D:
	var system := _system(amount, gravity, drag, false, false, Vector3.ONE, false)
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	var puff := QuadMesh.new()
	puff.material = look
	system.draw_pass_1 = puff
	return system

func _system(amount: int, gravity: float, drag: float, bounce: bool, along_path: bool, size: Vector3, glows: bool) -> GPUParticles3D:
	var process := ShaderMaterial.new()
	process.shader = preload("res://build/particles.gdshader")
	process.set_shader_parameter("gravity", gravity)
	process.set_shader_parameter("drag", drag)
	process.set_shader_parameter("bounce", bounce)
	process.set_shader_parameter("along_path", along_path)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	if glows:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var p := GPUParticles3D.new()
	p.process_material = process
	p.draw_pass_1 = mesh
	p.amount = amount
	p.set_meta("amount", amount)
	_systems.append(p)
	p.lifetime = 2.0
	p.fixed_fps = 0
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AROUND
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = RCBuilder.ROBOT_LAYER
	add_child(p)
	return p

func _layer(mesh: Mesh, long_way: bool, shader: Shader = preload("res://build/streak.gdshader"), most := 64) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = most
	multi.visible_instance_count = 0
	multi.custom_aabb = EVERYWHERE
	var node := MultiMeshInstance3D.new()
	node.top_level = true # its pieces are placed in the world
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = RCBuilder.ROBOT_LAYER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("long_way", long_way)
	material.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	node.material_override = material
	add_child(node)
	return multi

## A long teardrop along +Z, 1 m long and 1 m thick: round head, tapering and dimming to the tail.
static func _streak_mesh() -> ArrayMesh:
	var profile: Array[Vector2] = [] # thickness, brightness
	for ring in 33:
		var t := ring / 32.0
		var head := (t - 0.94) / 0.06
		var r := 0.5 * (sqrt(maxf(1.0 - head * head, 0.0)) if t >= 0.94 else 0.12 + 0.88 * pow(t / 0.94, 1.6))
		profile.append(Vector2(0.0 if ring == 0 else r, smoothstep(0.0, 0.85, t)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 32:
		for side in 16:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var at := profile[ring + corner.x]
				var angle := (side + corner.y) * TAU / 16
				var out := Vector3(cos(angle), sin(angle), 0)
				st.set_normal(out)
				st.set_uv(Vector2(at.y, 0))
				st.add_vertex(out * at.x + Vector3(0, 0, (ring + corner.x) / 32.0 - 0.5))
	st.index()
	return st.commit()

## A plain tube along +Z, 1 m long and 1 m thick.
static func _beam_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 16:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var angle := (side + corner.y) * TAU / 16
			var out := Vector3(cos(angle), sin(angle), 0)
			st.set_normal(out)
			st.set_uv(Vector2.ONE)
			st.add_vertex(out * 0.5 + Vector3(0, 0, corner.x - 0.5))
	st.index()
	return st.commit()

static func _quad() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	return quad

static func _ball_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 24
	sphere.rings = 12
	var arrays := sphere.get_mesh_arrays()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	uv.fill(Vector2.ONE)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## How much of it all there is: 0 to 2.
func set_detail(level: int) -> void:
	var much: Dictionary = DETAIL[level]
	_bits = much.bits
	_scorches.set_detail(much.marks, much.lasts)
	if _tracks:
		_tracks.set_detail(much.tracks, much.stay)
	RCRiver.most_ripples = much.ripples
	RCGrass.most_washers = much.washers
	RCField.hazy = much.haze
	for system in _systems:
		var amount := ceili(system.get_meta("amount") * much.bits) # the graphics card goes through them all, sent or not
		if system.amount != amount: # which clears it
			system.amount = amount

static func _send(to: GPUParticles3D, where: Vector3, moving: Vector3, color: Color, life: float, spin: float, size: float, shrink: float) -> void:
	if _bits >= 1.0 or randf() < _bits:
		send(to, where, moving, color, life, spin, size, shrink)

## The same, however few there are to be.
static func send(to: GPUParticles3D, where: Vector3, moving: Vector3, color: Color, life: float, spin: float, size: float, shrink: float) -> void:
	var turned := Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, randf() * PI) if spin else Basis()
	to.emit_particle(Transform3D(turned, where), moving, color, Color(life, spin, size, shrink), 31)

# --- The effects ---

static func _blue(color: Color, hostile_: bool) -> Color:
	return reddened(color) if hostile_ else color

func sparks(where: Vector3, dir: Vector3, color: Color, count: int, speed: float, spread: float) -> void:
	for i in count:
		_send(_sparks, where, cone(dir, spread) * speed * randf_range(0.4, 1.0), color * GLOW, randf_range(0.2, 0.45), 0.0, randf_range(0.7, 1.3), 0.2)

func debris(where: Vector3, color: Color, count: int, speed: float) -> void:
	var wet := colours != null and colours.over_water(where)
	for i in count:
		var moving := (scatter(1.0) + Vector3(0, 0.8, 0)).normalized() * speed * randf_range(0.4, 1.0)
		var from := where + scatter(0.15)
		var life := randf_range(0.8, 1.6)
		var size := randf_range(0.06, 0.14) if i else randf_range(0.16, 0.26) # one's most of the block
		if wet and i < 3 and _falling.size() < FALLING:
			var takes := _falls_in(from, moving)
			if takes > 0.0:
				life = takes
				_falling.append({ wait = takes, size = size, at = from + Vector3(moving.x, 0, moving.z) * (1.0 - exp(-CHIP_DRAG * takes)) / CHIP_DRAG })
		if i:
			_send(_chips, from, moving, color, life, randf_range(4.0, 12.0), size, 0.3)
		else:
			send(_chips, from, moving, color, life, randf_range(4.0, 12.0), size, 0.8)

# How long a chip takes to fall into the river, or 0 if it's gone before it gets there. As build/particles.gdshader moves it.
func _falls_in(from: Vector3, moving: Vector3) -> float:
	var above := -colours.depth(from)
	if above <= 0.0:
		return 0.0
	for i in range(1, 39):
		var t := i * 0.05
		if above + (moving.y + 9.8 / CHIP_DRAG) * (1.0 - exp(-CHIP_DRAG * t)) / CHIP_DRAG - 9.8 / CHIP_DRAG * t <= 0.0:
			return t
	return 0.0

# Bits getting there: a few drops each, and ripples if there's any to spare.
func _drop_in(delta: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var bit := _falling[i]
		bit.wait -= delta
		if bit.wait > 0.0:
			continue
		_falling.remove_at(i)
		if not colours.over_water(bit.at):
			continue
		var where: Vector3 = bit.at + Vector3.UP * colours.depth(bit.at)
		for k in roundi(20.0 * bit.size) + 2:
			_send(_spray, where + scatter(0.06), cone(Vector3.UP, 28.0) * randf_range(1.5, 5.0), Color(0.73, 0.78, 0.81), randf_range(0.4, 0.8), 3.0, randf_range(0.05, 0.10), 0.35)
		_send(_plumes, where, Vector3.UP * randf_range(1.0, 2.5), Color(0.86, 0.92, 0.95), 0.45, 0.0, bit.size * 1.2, 3.0)
		if RCRiver.ripples.size() < RCRiver.most_ripples * 0.75: # shots come first
			RCRiver.ripple(where, bit.size * 1.6)
		sound("water_hit", 3, where, 0.22, 6.0, 50.0, 0.15, 4, null, 1.35)

func dust(where: Vector3, moving: Vector3, size := 0.11) -> void:
	_send(_dust, where + scatter(0.08), moving + scatter(0.4) + Vector3(0, 0.4, 0), Color(0.2, 0.19, 0.18), randf_range(0.5, 0.9), 2.0, size, 0.25)

func set_ground(look: ShaderMaterial) -> void:
	if not _tracks:
		_tracks = RCTracks.new()
		add_child(_tracks)
		set_detail(RCSettings.value("effects"))
	_tracks.use(look)

func fill_air(look: ShaderMaterial, arena: RCArena) -> void:
	if not pollen:
		pollen = RCPollen.new()
		add_child(pollen)
		arena.grows.append(pollen.look) # hoverblades blow it about too
	pollen.use(look, arena)
	pollen.visible = RCSettings.value("pollen")

func track(line: RCTracks.Line, at: Vector3, side: Vector3, hard: float, skid: float) -> void:
	if _tracks and at.distance_squared_to(ear()) < RCTracks.SEEN * RCTracks.SEEN:
		_tracks.roll(line, at, side, hard, skid)
	else:
		line.going = false

func clipping(where: Vector3, moving: Vector3) -> void:
	if colours:
		_send(_dust, where + scatter(0.2), moving + scatter(0.6), colours.ground_at(where) * randf_range(0.9, 1.7), randf_range(0.5, 1.1), 6.0, randf_range(0.03, 0.07), 0.4)

## Water thrown up: drops, or, misty, a puff of fine spray.
func spray(where: Vector3, moving: Vector3, size := 0.1, misty := false) -> void:
	if misty:
		_send(_steam, where + scatter(0.2), moving * 0.6 + scatter(0.5), Color(0.52, 0.57, 0.59), randf_range(0.7, 1.3), 0.0, size * randf_range(2.5, 4.0), randf_range(3.0, 4.0))
	else:
		_send(_spray, where + scatter(0.15), moving + scatter(0.6), Color(0.60, 0.66, 0.68), randf_range(0.45, 0.8), 3.0, size * randf_range(0.7, 1.3), 0.3)

## Something landing in the water: a burst of drops and spray, power about 1 for a hard landing.
func splash(where: Vector3, power: float, wide: float) -> void:
	for i in mini(int(14.0 * power * (1.0 + wide * 0.5)), 48):
		var out := Vector3(randf() - 0.5, 0, randf() - 0.5).normalized()
		spray(where + out * wide * randf_range(0.3, 1.0), out * randf_range(1.0, 4.0) + Vector3.UP * randf_range(3.0, 7.0) * power, 0.12)
	for i in mini(int(5.0 * power * (1.0 + wide * 0.3)), 14):
		spray(where + scatter(wide), Vector3.UP * randf_range(0.5, 2.0), 0.15, true)

## Where a shot goes into the river on its way from one place to another, or null if it doesn't.
func _wets(from: Vector3, to: Vector3) -> Variant:
	var above := -colours.depth(from) if colours else INF
	var under := colours.depth(to) if colours else -INF
	return from.lerp(to, above / (above + under)) if above > 0.0 and under > 0.0 else null

## A shot going into the water: a column thrown up, a crown of drops round it, mist, and ripples spreading from it. Size
## is about 1 for an SMG's and 4.5 for a plasma shell's.
func plunge(where: Vector3, size: float, share := 1.0) -> void:
	var hard := sqrt(size)
	var white := Color(0.86, 0.92, 0.95)
	for i in roundi((12.0 + 15.0 * size) * share): # the column: slower bits stay low and wide, so it tapers
		var fast := pow(randf(), 1.6) # most of it near the bottom, so it stays joined to the water
		_send(_plumes, where + scatter(0.15 * size) * (1.0 - fast), cone(Vector3.UP, lerpf(24.0, 5.0, fast)) * lerpf(1.5, 11.0, fast) * hard, white * randf_range(0.85, 1.1),
			(0.70 + 0.45 * fast) * lerpf(0.8, 1.25, clampf(size / 3.0, 0.0, 1.0)), 0.0, lerpf(0.42, 0.24, fast) * randf_range(0.8, 1.2) * hard, randf_range(2.6, 3.8))
	for i in roundi((8.0 + 16.0 * size) * share):
		var moving := cone(Vector3.UP, 13.0) * randf_range(4.0, 14.0) * hard
		if i % 2 == 0:
			moving = (Vector3.UP * randf_range(0.9, 1.7) + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)) * randf_range(2.5, 5.0) * hard
		_send(_spray, where + scatter(0.12 * size), moving, white * 0.85, clampf(moving.y * 0.16, 0.4, 1.8), 3.0, randf_range(0.09, 0.18) * hard, 0.35)
	for i in roundi((1.0 + 3.0 * size) * share):
		_send(_steam, where + scatter(0.3 * size), Vector3.UP * randf_range(1.0, 6.0) * hard + scatter(0.9 * size), white, randf_range(0.7, 1.0) + 0.3 * size, 0.0, randf_range(0.25, 0.4) * size + 0.05, randf_range(2.6, 3.8))
	RCRiver.ripple(where, size)

## A puff out of a nano healer's exhaust.
func vapour(where: Vector3, moving: Vector3, hostile_ := false) -> void:
	_send(_steam, where, moving + scatter(0.12), _blue(Color(0.45, 0.85, 1.1), hostile_), randf_range(0.6, 1.1), 0.0, randf_range(0.08, 0.12), randf_range(3.0, 4.2))

## Where nano beams land: a soft pale burst of light, and vapour rolling off. Power is up to 1, for six beams.
func mend(where: Vector3, out: Vector3, power: float, hostile_ := false) -> void:
	if randf() < 0.5:
		flash(where + out * 0.35, _blue(Color(0.35, 0.75, 1.0), hostile_), 1.8 * (0.4 + 0.6 * power), 4.5, 0.22)
	for i in 2 + int(randf() < power):
		_send(_steam, where + scatter(0.35), out * randf_range(0.4, 1.4) + scatter(1.1), _blue(Color(0.60, 1.10, 1.45), hostile_), randf_range(0.5, 1.0), 0.0, randf_range(0.16, 0.28), randf_range(3.0, 4.5))

## A part healed back on: a ring of light and a big poof, all round it.
func mended(where: Vector3, hostile_ := false) -> void:
	if _live_bursts.size() < 24:
		_live_bursts.append({ age = 0.0, at = where, own = randf(), hostile = hostile_ })
	sparks(where, Vector3.UP, _blue(Color(0.35, 0.75, 1.0), hostile_), 10, 8.0, 180.0)
	for i in 12:
		_send(_steam, where + scatter(0.30), scatter(2.4), _blue(Color(0.70, 1.20, 1.45), hostile_), randf_range(0.5, 1.1), 0.0, randf_range(0.18, 0.30), randf_range(3.0, 4.4))

## The cloud over the part of a robot being healed. Call it every frame; it dies away by itself. Power is up to 1.
func cloud(robot: RCRobot, where: Vector3, power: float) -> void:
	if not _clouds.has(robot):
		_clouds[robot] = { power = 0.0, own = randf() }
	_clouds[robot].hostile = hostile(robot)
	_clouds[robot].at = where
	_clouds[robot].wanted = power

## Light round one block of a robot: a cage that closes on it if it's locking back on, or else a glow passing over it.
func shell(robot: RCRobot, block_at: Vector3, bright: float, locking: bool, wait := 0.0) -> void:
	if _live_shells.size() < _shells.instance_count:
		_live_shells.append({ age = -wait, life = 0.75 if locking else 0.42, robot = robot, at = block_at, bright = bright, locking = locking, own = randf() })

## A foot coming down: dust thrown out along the floor, chips and sparks off its claws. Power is 0.5 for a walking
## step, 1 at a run, and up to 3 for landing a jump.
func stomp(where: Vector3, normal: Vector3, power: float) -> void:
	var side := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.BACK).normalized()
	var puffs := roundi(6 + 7 * power)
	for i in puffs:
		var out := side.rotated(normal, (i + randf()) * TAU / puffs)
		dust(where + out * 0.35 + normal * 0.05, out * randf_range(1.5, 3.2) * (0.6 + 0.6 * power), randf_range(0.10, 0.17) * (0.7 + 0.2 * power))
	for i in roundi(2 + 3 * power):
		var out := side.rotated(normal, randf() * TAU)
		_send(_chips, where + out * 0.3 + normal * 0.06, (out * randf_range(0.8, 1.8) + normal * randf_range(1.2, 2.6)) * (0.6 + 0.5 * power), Color(0.16, 0.16, 0.17), randf_range(0.5, 1.0), randf_range(4.0, 12.0), randf_range(0.04, 0.08) * (0.8 + 0.3 * power), 0.3)
	for i in roundi(5 * power):
		var out := side.rotated(normal, randf() * TAU)
		sparks(where + out * 0.35 + normal * 0.05, (out + normal * 0.5).normalized(), Color(1.0, 0.55, 0.18), 1, 3.0 + 2.5 * power, 20.0)
	if power > 1.5:
		flash(where + normal * 0.4, Color(0.5, 0.85, 1.0), 0.8 * power, 2.0 + power, 0.15)

func hover_spark(where: Vector3, moving: Vector3, hostile_ := false) -> void:
	_send(_hover_sparks, where + scatter(0.1), moving + scatter(0.6), _blue(Color(0.2, 1.1, 1.5), hostile_), randf_range(0.15, 0.25), 0.0, randf_range(0.035, 0.05), 0.1)

## Flecks thrown out with a thruster's flame: mostly blue, the odd one amber.
func exhaust_spark(where: Vector3, moving: Vector3, hostile_ := false) -> void:
	var color := Color(1.6, 0.65, 0.15) if randf() < 0.3 else _blue(Color(0.35, 1.1, 1.7), hostile_)
	_send(_hover_sparks, where + scatter(0.16), moving + scatter(2.2), color, randf_range(0.15, 0.40), 0.0, randf_range(0.04, 0.075), 0.1)

func trail(where: Vector3, color: Color, size := 0.12) -> void:
	_send(_motes, where + scatter(size * 0.5), scatter(size * 5.0), color * GLOW * 0.35, 0.3, 1.0, size, 0.1)

func flash(where: Vector3, color: Color, energy: float, radius: float, life: float) -> void:
	var light := _lights[_next_light] # the oldest is cut short
	_flashes[_next_light] = { age = 0.0, life = life, energy = energy }
	_next_light = (_next_light + 1) % LIGHTS
	light.global_position = where
	light.light_color = color.linear_to_srgb()
	light.omni_range = radius
	light.light_energy = energy
	light.show()

func ball(where: Vector3, color: Color, from: Vector3, to: Vector3, life: float, facing := Basis()) -> void:
	if _live_balls.size() < 64:
		_live_balls.append({ age = 0.0, life = life, at = Transform3D(facing, where), from = from, to = to, color = color })

func explosion(where: Vector3, radius: float, color: Color) -> void:
	var scale_by := radius / 3.0
	if pollen:
		pollen.push(where, radius * 1.5)
	flash(where, color, 14.0 * scale_by, radius * 4.0, 0.35)
	sparks(where, Vector3.UP, color, roundi(40 * scale_by), 16.0 * scale_by, 180.0)
	sparks(where, Vector3.UP, Color(1.0, 0.85, 0.6), roundi(20 * scale_by), 9.0 * scale_by, 180.0)
	ball(where, color * GLOW, Vector3.ONE * radius * 0.4, Vector3.ONE * radius * 1.3, 0.18)
	for i in roundi(12 * scale_by):
		dust(where, scatter(4.0 * scale_by), 0.5 * scale_by)

## A bit thrown off a plasma shell as it flies: usually a spark, and now and then a wisp of vapour.
func fleck(where: Vector3, way: Vector3, color: Color) -> void:
	var pale := color.lerp(Color.WHITE, randf_range(0.1, 0.6))
	_send(_sparks, where + scatter(0.15), way * randf_range(8.0, 30.0) + scatter(5.0), pale * GLOW, randf_range(0.15, 0.40), 0.0, randf_range(0.5, 1.1), 0.1)
	if randf() < 0.4:
		_send(_steam, where + scatter(0.15), way * 4.0 + scatter(0.8), color * 0.9, randf_range(0.3, 0.6), 0.0, randf_range(0.16, 0.28), randf_range(2.5, 3.6))

func _plasma(kind: int, at: Transform3D, color: Color, life: float) -> void:
	if _live_plasma[kind].size() < 64:
		_live_plasma[kind].append({ age = 0.0, life = life, at = at, color = color })

## A plasma shell leaving its cannon.
func plasma_muzzle(where: Vector3, dir: Vector3, color: Color) -> void:
	_plasma(0, Transform3D(Basis().scaled(Vector3.ONE * randf_range(1.1, 1.5)), where + dir * 0.3), color * GLOW * 0.7, 0.16)
	sparks(where, dir, color.lerp(Color.WHITE, 0.4), 12, 14.0, 28.0)
	flash(where, color, 4.0, 7.0, 0.14)

## A plasma shell going off. Radius is how far it hurts, and out is straight away from what it hit.
func plasma_burst(where: Vector3, out: Vector3, radius: float, color: Color, on := Color(0.3, 0.3, 0.3)) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var together: int = _last_burst[2] + 1 if now - _last_burst[0] < 0.12 and where.distance_to(_last_burst[1]) < radius * 1.5 else 0
	_last_burst = [now, where, together]
	if pollen and not together:
		pollen.push(where, radius)
	var share := 1.0 / (1.0 + 0.45 * together) # a volley lands almost at once, and all of it in full would only be white
	var big := radius / 4.5
	_plasma(0, Transform3D(Basis().scaled(Vector3.ONE * radius * randf_range(0.95, 1.30)), where + out * radius * 0.22 + scatter(0.25 * together)), color * GLOW * share, randf_range(0.60, 0.80))
	var aside := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var lying := Basis(aside, out.cross(aside).normalized(), out).rotated(out, randf() * TAU)
	_plasma(1, Transform3D(lying.scaled_local(Vector3.ONE * radius * randf_range(1.0, 1.2)), where + out * 0.07), color * GLOW * share, randf_range(0.9, 1.2))
	var pale := color.lerp(Color.WHITE, 0.55)
	sparks(where, out, color, roundi(46 * big * share), 24.0 * big, 88.0)
	sparks(where, out, pale, roundi(26 * big * share), 15.0 * big, 65.0)
	for i in roundi(7 * share): # gobs of it, thrown out
		_send(_motes, where + out * 0.2, cone(out, 75.0) * randf_range(5.0, 14.0) * big, pale * GLOW, randf_range(0.25, 0.5), 9.0, randf_range(0.08, 0.15), 0.1)
	for i in roundi(8 * share):
		_send(_steam, where + out * 0.4 + scatter(0.6 * big), cone(out, 80.0) * randf_range(2.0, 7.0) * big, color.lerp(Color.WHITE, 0.1) * 1.2, randf_range(0.5, 1.1), 0.0, randf_range(0.35, 0.65) * big, randf_range(2.8, 4.2))
	var under := colours.depth(where) if colours else -INF
	if under > -radius * 0.4 and colours.over_water(where): # in the river, or just over it
		var near_it := clampf(1.0 - absf(under) / 12.0, 0.4, 1.0)
		plunge(where + Vector3.UP * under, radius * near_it, share)
		if not together:
			sound("water_blast", 0, where, near_it, 14.0, 140.0, 0.05, 3)
	for i in roundi(5 * share) if under < 0.0 else 0:
		puff(where, cone(out, 55.0), on, 1.9 * big)
	for i in roundi(8 * share) if under < 0.0 else 0:
		_send(_chips, where + out * 0.15, cone(out, 65.0) * randf_range(4.0, 12.0) * big, on, randf_range(0.6, 1.2), randf_range(6.0, 14.0), randf_range(0.06, 0.13), 0.3)
	flash(where + out * 0.6, pale, 14.0 * big * share, radius * 4.5, 0.16)
	flash(where + out * 0.6, color, 10.0 * big * share, radius * 4.0, 0.65)
	if me: # you feel it if it's close
		var near := 1.0 - me.middle().distance_to(where) / (radius * 4.0)
		if near > 0.0:
			shaken.emit(2.2 * near * big, 0.35)

## A laser shot: its muzzle flash, the streak, and (once that gets there) what it does to whatever it hit.
func bolt(from: Vector3, to: Vector3, hit: Dictionary, hostile_ := false) -> void:
	var dir := (to - from).normalized()
	var length := from.distance_to(to) if hit else minf(from.distance_to(to), BOLT_FADES)
	var facing := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT, true)
	if _live_bolts.size() < 64:
		_live_bolts.append({ age = 0.0, past = _passes(from, dir, length, hit) if hostile_ else {}, from = from, dir = dir, facing = facing, length = length, speed = maxf(BOLT_SPEED, length / BOLT_LONGEST), hit = hit, color = HOSTILE if hostile_ else BOLT })
	sparks(from, dir, Color(1.0, 0.12, 0.06), 2, 4.0, 25.0)
	flash(from, Color(1.0, 0.45, 0.35) if hostile_ else Color(0.75, 0.88, 1.0), 1.2, 3.0, 0.05)
	ball(from + dir * 0.03, Color.WHITE * GLOW, Vector3.ONE * 0.14, Vector3.ONE * 0.05, 0.05)
	ball(from + dir * 0.14, (Color(1.0, 0.35, 0.22) if hostile_ else Color(0.45, 0.75, 1.0)) * GLOW, Vector3(0.09, 0.09, 0.42), Vector3(0, 0, 0.2), 0.06, facing)

func spasm(where: Vector3, out: Vector3, size: float, slam: bool) -> void:
	var glow := Color(0.35, 0.8, 1.0)
	var on := -1
	for i in shields.size():
		if absf(where.distance_to(shields[i].global_position) - RCShield.ROUND) < 0.6:
			on = i
	if on >= 0:
		shields[on].hit(where, size)
		glow = shields[on].colour().lerp(Color.WHITE, 0.3)
	else:
		field.hit(where, size, 1.0 if slam else 0.75)
	sparks(where, out, glow, 22 if slam else 4, 10.0 if slam else 7.0, 80.0)
	flash(where + out * 0.6, glow, 6.0 if slam else 1.4, size * 1.4 + 2.0, 0.25 if slam else 0.1)
	if slam:
		sound("field_slam", 0, where, clampf(size / 11.0, 0.35, 1.0), 14.0, 120.0, 0.08, 4)
	else:
		sound("field_hit", 3, where, 0.5, 10.0, 90.0, 0.08, 5)

func scorch(kind: int, hit: Dictionary) -> void:
	for what: String in ["robot", "block", "field", "tower"]:
		if hit.get(what):
			return
	if not colours or colours.depth(hit.position) < 0.0: # not at the bottom of the river
		_scorches.add(kind, hit.position, hit.normal)

# Where an enemy's shot passes closest to you, as { at, along, close }, or nothing if it doesn't come near, or hits you.
func _passes(from: Vector3, dir: Vector3, length: float, hit: Dictionary) -> Dictionary:
	if not me or hit.get("robot") == me:
		return {}
	var along := (me.middle() - from).dot(dir)
	if along < 4.0 or along > length + 2.0: # it stopped short of you
		return {}
	var at := from + dir * minf(along, length)
	var off := at.distance_to(me.middle()) - me.extent
	return { at = at - dir * 4.0, along = minf(along, length), close = 1.0 - maxf(off, 0.0) / NEAR } if off < NEAR else {}

func _whip(past: Dictionary, file: String, versions: int, level: float) -> void:
	if _near_wait > 0.0:
		return
	_near_wait = 0.05
	sound(file, versions, past.at, level * lerpf(0.35, 1.0, past.close), 30.0, 30.0, 0.09, 4)

## Static at the muzzles of loaded rail guns, as if overcharged. Call it every frame. An empty one's place is null, so the others keep their own.
func crackle(muzzles: Array, color: Color, delta: float) -> void:
	for muzzle: Variant in muzzles:
		_crackles.append([muzzle, color])
		if muzzle == null:
			continue
		var at: Transform3D = muzzle
		if randf() < delta * 3.0: # now and then it spits a few sparks
			for spark in randi_range(1, 4):
				_send(_sparks, at.origin + scatter(0.04), cone(at.basis.z, 80.0) * randf_range(1.0, 3.0), color * GLOW, randf_range(0.12, 0.3), 0.0, randf_range(0.3, 0.5), 0.2)

## A thin laser line. Call it every frame.
func sight(from: Vector3, to: Vector3, color: Color) -> void:
	var dir := (to - from).normalized()
	var facing := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT, true)
	_sighted = true
	_sight.set_instance_transform(0, Transform3D(facing.scaled_local(Vector3(1, 1, from.distance_to(to))), (from + to) / 2.0))
	_sight.set_instance_color(0, color)

## A rail gun's shot: a straight beam that hangs in the air and thins out, with motes drifting off it.
func rail(from: Vector3, to: Vector3, hit: Dictionary, color: Color) -> void:
	var dir := (to - from).normalized()
	var length := from.distance_to(to)
	var facing := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT, true)
	if _live_beams.size() < 16:
		_live_beams.append({ age = 0.0, at = Transform3D(facing, (from + to) / 2.0), length = length, color = color })
	for i in mini(roundi(length * 2.0), 160):
		trail(from + dir * randf() * length, color)
	sparks(from, dir, color, 16, 9.0, 25.0)
	flash(from, color, 5.0, 7.0, 0.15)
	ball(from + dir * 0.1, color * GLOW, Vector3.ONE * 0.45, Vector3.ONE * 0.1, 0.1)
	var past := _passes(from, dir, length, hit) if color == HOSTILE else {}
	if past:
		_whip(past, "near_crack", 2, 1.0)
		shaken.emit(0.7 * past.close, 0.25)
	if hit.has("field"):
		spasm(to, hit.normal, 9.0, true)
	var meets: Variant = _wets(from, to) if hit else null
	if meets != null:
		plunge(meets, 2.8)
		sound("water_blast", 0, meets, 0.6, 12.0, 120.0, 0.06, 3, null, 1.35)
	if hit:
		scorch(RCScorch.HOLE, hit)
	if hit and (meets == null or hit.has("robot")):
		sparks(to, hit.normal, color, 24, 12.0, 70.0)
		sparks(to, hit.normal, Color(1.0, 0.85, 0.6), 16, 9.0, 60.0)
		flash(to, color, 6.0, 8.0, 0.2)
		ball(to, color * GLOW, Vector3.ONE * 0.3, Vector3.ONE * 1.1, 0.12)

# A laser shot getting there: sparks the colour of the shot, and dust the colour of what it hit.
func _land(bolt_: Dictionary) -> void:
	var hit: Dictionary = bolt_.hit
	var at: Vector3 = hit.position
	var out: Vector3 = hit.normal
	var hot: Color = bolt_.color
	if hit.has("field"):
		spasm(at, out, 2.6 * clampf(at.distance_to(ear()) / 40.0, 1.0, 2.2), false) # bigger further off, or you'd never see it
		return
	var on_robot: bool = hit.get("block") != null
	var meets: Variant = _wets(bolt_.from, at)
	if meets != null:
		plunge(meets, 0.9 * clampf(meets.distance_to(ear()) / 35.0, 1.0, 2.2)) # bigger further off, or you'd never see it
		sound("water_hit", 3, meets, 0.45, 10.0, 100.0, 0.08, 4)
		if not on_robot: # it stops at the bottom, out of sight
			return
	sound("laser_hit", 4, at, 0.45, 12.0, 120.0, 0.05, 4)
	var far := clampf(at.distance_to(ear()) / 22.0, 1.0, 2.6) # bigger further off, or you'd never see it
	var pale := hot.lerp(Color.WHITE, 0.55)
	ball(at + out * 0.03, pale * GLOW, Vector3.ONE * 0.26 * far, Vector3.ONE * 0.06, 0.07)
	sparks(at, out, hot, 9 if on_robot else 6, 9.0, 70.0)
	sparks(at, out, pale, 4 if on_robot else 2, 6.0, 45.0)
	flash(at + out * 0.2, pale, 2.2 if on_robot else 1.2, 4.0, 0.09)
	scorch(RCScorch.POCK, hit)
	var color := colour_of(hit)
	puff(at, out, color, far)
	for i in 3 if on_robot else 2:
		_send(_chips, at + out * 0.05, cone(out, 60.0) * randf_range(2.0, 5.0), color, randf_range(0.4, 0.8), randf_range(6.0, 14.0), randf_range(0.03, 0.06) * far, 0.3)

func colour_of(hit: Dictionary) -> Color:
	if hit.has("field"):
		return Color(0.35, 0.65, 0.85)
	if hit.has("tower"):
		return (hit.tower as RCCells).colour()
	return colours.of(hit) if colours else Color(0.3, 0.3, 0.3)

## A quick puff of dust knocked off something: a jet straight out of it, and a skirt along it.
func puff(where: Vector3, out: Vector3, color: Color, size := 1.0) -> void:
	var grey := color.get_luminance()
	var powder := Color(grey, grey, grey).lerp(color, 1.2).clamp(Color(0.02, 0.02, 0.02), Color.WHITE) * 1.25 # stronger than it is, or it's lost in the haze
	for i in 5:
		_send(_puffs, where + out * 0.10 * size, cone(out, 24.0) * randf_range(2.0, 9.0) * size, powder * randf_range(0.85, 1.15), randf_range(0.4, 0.9), 0.0, randf_range(0.16, 0.26) * size, randf_range(3.0, 4.4))
	for i in 4:
		var along := scatter(1.0).slide(out).normalized()
		_send(_puffs, where + out * 0.12 * size, (along + out * 0.5) * randf_range(1.5, 4.0) * size, powder * randf_range(0.8, 1.05), randf_range(0.35, 0.7), 0.0, randf_range(0.14, 0.20) * size, randf_range(3.0, 4.0))

func clear() -> void:
	_live_bolts.clear()
	_live_beams.clear()
	_crackles.clear()
	_static.visible_instance_count = 0
	_sight.visible_instance_count = 0
	field.clear()
	RCRiver.ripples.clear()
	_scorches.clear()
	if _tracks:
		_tracks.clear()
	if pollen:
		pollen.clear()
	_falling.clear()
	for thing in get_children():
		if thing is AudioStreamPlayer3D or thing is RCPlasmaBall:
			thing.queue_free()
	_playing.clear()
	_live_balls.clear()
	for kind: Array in _live_plasma:
		kind.clear()
	_live_shells.clear()
	_live_bursts.clear()
	_clouds.clear()
	for system: GPUParticles3D in [_sparks, _motes, _chips, _hover_sparks, _dust, _steam, _puffs, _plumes]:
		system.restart()
		system.emitting = false

func _process(delta: float) -> void:
	_near_wait -= delta
	_drop_in(delta)
	_static.visible_instance_count = mini(_crackles.size(), _static.instance_count)
	for i in _static.visible_instance_count:
		if _crackles[i][0] == null:
			_static.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var muzzle: Transform3D = _crackles[i][0]
		_static.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.6), muzzle.origin))
		_static.set_instance_color(i, _crackles[i][1] * GLOW)
	_crackles.clear()
	_sight.visible_instance_count = int(_sighted)
	_sighted = false

	for i in range(_live_bolts.size() - 1, -1, -1):
		var b := _live_bolts[i]
		var was: float = b.age * b.speed
		b.age += delta
		var flown: float = b.age * b.speed
		if b.past and flown >= b.past.along:
			_whip(b.past, "near_zip", 4, 0.55)
			b.past = {}
		if b.hit and was < b.length and flown >= b.length:
			_land(b)
		if flown - BOLT_LENGTH >= b.length:
			_live_bolts.remove_at(i)
	_bolts.visible_instance_count = _live_bolts.size()
	for i in _live_bolts.size():
		var b := _live_bolts[i]
		var head: float = minf(b.age * b.speed, b.length)
		var tail: float = maxf(b.age * b.speed - BOLT_LENGTH, 0.0)
		_bolts.set_instance_transform(i, Transform3D(b.facing.scaled_local(Vector3(0.22, 0.22, maxf(head - tail, 0.01))), b.from + b.dir * (head + tail) / 2.0))
		_bolts.set_instance_color(i, b.color * GLOW)

	for i in range(_live_beams.size() - 1, -1, -1):
		_live_beams[i].age += delta
		if _live_beams[i].age >= BEAM_LIFE:
			_live_beams.remove_at(i)
	_beams.visible_instance_count = _live_beams.size()
	for i in _live_beams.size():
		var b := _live_beams[i]
		var left: float = pow(1.0 - b.age / BEAM_LIFE, 2.0)
		_beams.set_instance_transform(i, b.at.scaled_local(Vector3(0.04 + 0.14 * left, 0.04 + 0.14 * left, b.length)))
		_beams.set_instance_color(i, b.color * GLOW * left)

	for i in range(_live_balls.size() - 1, -1, -1):
		_live_balls[i].age += delta
		if _live_balls[i].age >= _live_balls[i].life:
			_live_balls.remove_at(i)
	_balls.visible_instance_count = _live_balls.size()
	for i in _live_balls.size():
		var b := _live_balls[i]
		var t: float = b.age / b.life
		var size: Vector3 = b.from.lerp(b.to, t).max(Vector3.ONE * 0.001)
		_balls.set_instance_transform(i, b.at.scaled_local(size))
		_balls.set_instance_color(i, b.color * (1.0 - t * t))

	for kind in 2:
		var live: Array = _live_plasma[kind]
		var layer: MultiMesh = [_bursts, _rings][kind]
		for i in range(live.size() - 1, -1, -1):
			live[i].age += delta
			if live[i].age >= live[i].life:
				live.remove_at(i)
		layer.visible_instance_count = live.size()
		for i in live.size():
			var b: Dictionary = live[i]
			layer.set_instance_transform(i, b.at)
			layer.set_instance_color(i, Color(b.color, b.age / b.life))

	_draw_healing(delta)

	for i in LIGHTS:
		var f := _flashes[i]
		if f.age < f.life:
			f.age += delta
			var left: float = maxf(1.0 - f.age / f.life, 0.0)
			_lights[i].light_energy = f.energy * left * left
			_lights[i].visible = left > 0.0

func _draw_healing(delta: float) -> void:
	var shown := 0
	for i in range(_live_shells.size() - 1, -1, -1):
		var s := _live_shells[i]
		s.age += delta
		if s.age >= s.life or not is_instance_valid(s.robot) or not s.robot.alive:
			_live_shells.remove_at(i)
		elif s.age > 0.0:
			var t: float = s.age / s.life
			var size := 1.05
			if s.locking: # it speeds up as it closes
				size = lerpf(2.3, 1.06, pow(minf(t / 0.33, 1.0), 2.0))
			var at: Transform3D = s.robot.at
			_shells.set_instance_transform(shown, at * Transform3D(Basis().scaled(Vector3.ONE * RCGrid.CELL * size), s.at))
			_shells.set_instance_color(shown, Color(t, s.own, s.bright, (1.0 if s.locking else 0.0) + (2.0 if hostile(s.robot) else 0.0)))
			shown += 1
	_shells.visible_instance_count = shown

	shown = 0
	for robot: Variant in _clouds.keys():
		var c: Dictionary = _clouds[robot]
		c.power = move_toward(c.power, c.wanted, delta * 4.0)
		c.wanted = 0.0
		if c.power <= 0.0:
			_clouds.erase(robot)
		elif shown < _fields.instance_count:
			_fields.set_instance_transform(shown, Transform3D(Basis().scaled(Vector3.ONE * (2.2 + 1.6 * c.power)), c.at))
			_fields.set_instance_color(shown, Color(0.35 + 0.65 * c.power if c.power > 0.2 else c.power * 2.4, c.own, 0.0, 2.0 if c.hostile else 1.0))
			shown += 1
	for i in range(_live_bursts.size() - 1, -1, -1):
		var b := _live_bursts[i]
		b.age += delta / 0.45
		if b.age >= 1.0:
			_live_bursts.remove_at(i)
		elif shown < _fields.instance_count:
			_fields.set_instance_transform(shown, Transform3D(Basis().scaled(Vector3.ONE * 3.2), b.at))
			_fields.set_instance_color(shown, Color(1.0, b.own, maxf(b.age, 0.001), 2.0 if b.hostile else 1.0))
			shown += 1
	_fields.visible_instance_count = shown

## Shakes the view, if it's your robot it happened to.
func shake(robot: RCRobot, strength: float, time := 0.25) -> void:
	if robot == me:
		shaken.emit(strength, time)

func plasma_ball(where: Vector3, color: Color, with_sound: bool) -> RCPlasmaBall:
	var made := RCPlasmaBall.new(self, color)
	add_child(made)
	made.global_position = where
	if with_sound:
		made.sound = sound("plasma_trail", 0, where, 1.8, 15.0, 80.0, 0.0, 0, made)
	return made

# --- Sounds ---

func ear() -> Vector3:
	return get_viewport().get_camera_3d().global_position

## Full volume this close, then fading evenly to nothing over a distance, as RC26's do.
static func loudness(distance: float, full_within: float, fade_over: float) -> float:
	return clampf(1.0 - (distance - full_within) / fade_over, 0.0, 1.0)

func nearness(robot: RCRobot) -> float:
	return 1.0 if is_close(robot) else loudness(robot.middle().distance_to(ear()), 8.0, 45.0)

## One that's as loud wherever the camera is, as the menus' are. It goes when what it's on does.
func sound_flat(file: String, level: float, on: Node3D, pitch := 1.0) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = _stream(file)
	player.bus = RCSound.WEAPONS
	player.volume_linear = level * volume
	player.pitch_scale = pitch
	on.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

## Plays one of a sound's versions at random, never the same one twice running. With a limit, a new one cuts the oldest off.
func sound(file: String, versions: int, where: Vector3, level: float, full_within: float, fade_over: float, pitch_spread := 0.0, limit := 0, on: Node3D = null, pitch := 1.0) -> AudioStreamPlayer3D:
	var picked := file
	if versions:
		var pick := randi_range(1, versions)
		if pick == _last.get(file, 0):
			pick = pick % versions + 1
		_last[file] = pick
		picked += "_%d" % pick
	var player := AudioStreamPlayer3D.new()
	player.stream = _stream(picked)
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.bus = RCSound.WEAPONS
	player.attenuation_filter_cutoff_hz = 20500 # off: Godot otherwise muffles anything that isn't at full volume
	player.volume_linear = level * volume * loudness(where.distance_to(ear()), full_within, fade_over)
	player.pitch_scale = pitch * (1.0 + randf_range(-pitch_spread, pitch_spread))
	(on if on else self).add_child(player)
	player.global_position = where
	player.finished.connect(player.queue_free)
	player.play()
	if limit:
		var playing: Array = _playing.get_or_add(file, []).filter(func(p: Variant) -> bool: return is_instance_valid(p))
		playing.append(player)
		while playing.size() > limit:
			playing.pop_front().queue_free()
		_playing[file] = playing
	return player
