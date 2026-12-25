class_name RCBuildGun
extends Node3D
## The tool you hold while building (tools/make_buildgun.py): the part you've picked hangs over its projector, its name is
## on the display, and it kicks when it puts a part down or takes one off. Hangs from the camera.

const LAYER := 1 << 13 # not in the pad's reflection
const HOLD := Vector3(0.35, -0.30, -0.62) # from the eye: right, up, back
const POINT := Vector3(0.0, 172.0, 0.0) # degrees: 180 is dead ahead. From the corner, a little outwards looks straighter
const SIZE := 0.50 # it's modelled as big as a weapon
# From make_buildgun.py.
const CLAW := Vector3(0, 0.150, 0.545)
const PROJECTOR := Vector3(0, 0.215, 0.270)
const SCREEN := Vector3(0, 0.1755, -0.1645)
const SCREEN_UP := Vector3(0, 0.094, 0.104)
const SCREEN_SIZE := Vector2(0.112, 0.120)
const MUZZLE := Vector3(0, 0, 0.72)
const HOLOGRAM := 0.17 # how big the part's picture is
const FLIP_TIME := 0.5 # seconds its jump and flip takes, when there are none left
const JUMP := 0.075
const SPRING := 15.0 # how briskly it settles after a kick
const CLAWS_OPEN := 13.0 # degrees each claw swings outwards
const PLACED := Color(0.30, 0.80, 1.0)
const TAKEN := Color(1.0, 0.45, 0.12)

const SOUNDS := { place = 3, remove = 2, turn = 0, pick = 0, deny = 0 } # how many versions of each: audio/build_*.wav
const VOLUME := 0.55

var _gun := Node3D.new()
var _players := {}
var _claws: Array[Node3D] = []
var _hologram := Node3D.new()
var _shown: Array[MeshInstance3D] = []
var _picture := ShaderMaterial.new()
var _glow: StandardMaterial3D
var _beam := MeshInstance3D.new()
var _beam_look := StandardMaterial3D.new()
var _display := SubViewport.new()
var _name := _line(46, Color(0.55, 0.92, 1.0))
var _cost := _line(34, Color(1.0, 0.62, 0.25))
var _part := -1
var _flash := 0.0     # 1 as it fires, fading to 0
var _kick := 0.0      # pushed by firing, and springs back: about 1 at its height
var _kick_speed := 0.0
var _spin := 0.0      # the hologram's slow turn
var _quarter := 0.0   # and the quarter turns you've made, catching up
var _quarters := 0.0
var _appear := 1.0
var _flip := 1.0      # how far through its flip, 0 to 1
var _sway := Vector2.ZERO
var _walk := 0.0
var _last := Transform3D()
var _beam_to := Vector3.ZERO

static func _line(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _ready() -> void:
	process_priority = 50 # after the camera has moved
	add_child(_gun)
	_gun.scale = Vector3.ONE * SIZE
	_model("BuildGun", _gun)
	for side in [1, -1]: # the lower claw is the same one, upside down
		var claw := Node3D.new()
		claw.position = Vector3(0, CLAW.y * side, CLAW.z)
		_gun.add_child(claw)
		_model("BuildClaw", claw)
		_claws.append(claw)
	_make_hologram()
	_make_display()
	for sound: String in SOUNDS:
		var versions := AudioStreamRandomizer.new()
		versions.random_pitch = 1.04
		for i in maxi(SOUNDS[sound], 1):
			versions.add_stream(i, load("res://audio/build_%s%s.wav" % [sound, "_%d" % (i + 1) if SOUNDS[sound] else ""]))
		var player := AudioStreamPlayer.new()
		player.stream = versions
		player.volume_linear = VOLUME
		player.bus = RCSound.BAY
		player.max_polyphony = 4
		add_child(player)
		_players[sound] = player
	var line := CylinderMesh.new()
	line.top_radius = 0.5
	line.bottom_radius = 0.5
	line.height = 1.0
	line.radial_segments = 8
	line.rings = 1
	line.cap_top = false
	line.cap_bottom = false
	_beam_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam.mesh = line
	_beam.material_override = _beam_look
	_beam.top_level = true
	_beam.hide()
	_setup(_beam)
	add_child(_beam)
	_last = get_parent().global_transform
	if _part >= 0:
		_show_part()

static func _setup(node: MeshInstance3D) -> void:
	node.layers = LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC

func _model(piece: String, to: Node3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = RCModels.meshes[piece]
	for i in node.mesh.get_surface_count():
		var look: Material = node.mesh.surface_get_material(i)
		if look is StandardMaterial3D: # what glows
			if look == RCModels.meshes["BuildGun"].surface_get_material(i) or not _glow:
				look = look.duplicate()
			look.use_z_clip_scale = true
			look.z_clip_scale = 0.25
			if node.mesh.surface_get_material(i).resource_name == "GLOW" or look.emission.b > look.emission.r:
				if _glow:
					look = _glow # the claws light up with the rest
				else:
					_glow = look
		node.set_surface_override_material(i, look)
	_setup(node)
	to.add_child(node)

func _make_hologram() -> void:
	_picture.shader = preload("res://build/hologram.gdshader")
	_hologram.position = PROJECTOR + Vector3(0, 0.155, 0)
	_gun.add_child(_hologram)
	for i in 3:
		var node := MeshInstance3D.new()
		node.material_override = _picture
		_setup(node)
		_hologram.add_child(node)
		_shown.append(node)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.115
	cone.bottom_radius = 0.045
	cone.height = 0.13
	cone.cap_top = false
	cone.cap_bottom = false
	cone.rings = 1
	var light := MeshInstance3D.new()
	light.mesh = cone
	var look: ShaderMaterial = _picture.duplicate()
	look.set_shader_parameter("beam", true)
	light.material_override = look
	light.position = PROJECTOR + Vector3(0, 0.055, 0)
	_setup(light)
	_gun.add_child(light)

func _make_display() -> void:
	_display.size = Vector2i(240, 256)
	_display.disable_3d = true
	_display.render_target_update_mode = SubViewport.UPDATE_ONCE
	var back := ColorRect.new()
	back.color = Color(0.010, 0.045, 0.065)
	back.size = _display.size
	_display.add_child(back)
	var rows := VBoxContainer.new()
	rows.position = Vector2(15, 14)
	rows.size = Vector2(210, 228)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 14)
	rows.add_child(_name)
	rows.add_child(_cost)
	_display.add_child(rows)
	add_child(_display)
	var quad := QuadMesh.new()
	quad.size = SCREEN_SIZE
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_texture = _display.get_texture()
	look.albedo_color = Color(1.5, 1.5, 1.5)
	look.use_z_clip_scale = true
	look.z_clip_scale = 0.25
	var screen := MeshInstance3D.new()
	screen.mesh = quad
	screen.material_override = look
	var up := SCREEN_UP.normalized()
	var out := Vector3(0, up.z, -up.y)
	screen.transform = Transform3D(Basis(up.cross(out), up, out), SCREEN + out * 0.0065)
	_setup(screen)
	_gun.add_child(screen)

## The part it would put down.
func hold(part: int) -> void:
	if part != _part:
		_part = part
		if is_node_ready():
			_show_part()
			play("pick")

func _show_part() -> void:
	var part := _part
	_appear = 0.0
	_name.text = RCGrid.NAMES[RCTiers.part_of(part)].to_upper()
	var longest := 0
	for word in _name.text.split(" "):
		longest = maxi(longest, word.length())
	_name.add_theme_font_size_override("font_size", 46 if longest < 8 else 29)
	_cost.text = "T%d   %d CPU" % [RCTiers.tier_of(part), RCTiers.cpu(part)]
	_display.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bounds := AABB()
	var pieces: Array = RCTiers.pieces(part)
	for i in _shown.size():
		_shown[i].mesh = RCModels.meshes[pieces[i]] if i < pieces.size() else null
		if i < pieces.size():
			_shown[i].position = RCModels.rest(part, pieces[i])
			var box := AABB(_shown[i].mesh.get_aabb().position + _shown[i].position, _shown[i].mesh.get_aabb().size)
			bounds = bounds.merge(box) if i else box
	for node in _shown:
		node.position -= bounds.get_center()
	_hologram.set_meta("size", HOLOGRAM * 1.7 / bounds.size.length())

## The hologram jumps and turns head over heels: a picture is all that's left of that part.
func flip() -> void:
	if _flip >= 1.0:
		_flip = 0.0

func turn(by: int) -> void:
	_quarters += by
	play("turn")

func play(sound: String) -> void:
	if is_node_ready():
		_players[sound].play()

## Puts a part down or takes one off, over there.
func fire(at: Vector3, taking: bool) -> void:
	_flash = 1.0
	play("remove" if taking else "place")
	_kick_speed = SPRING * exp(1.0) * (1.0 - clampf(_kick, 0.0, 0.8)) # gentler while it's still settling
	_beam_to = at
	_beam_look.albedo_color = (TAKEN if taking else PLACED)

func _process(delta: float) -> void:
	var eye: Transform3D = get_parent().global_transform
	if not visible:
		_last = eye
		_beam.hide()
		return
	# It trails a little behind the view, and bobs as you move.
	var turned := _last.basis.inverse() * eye.basis
	var moved := eye.origin - _last.origin
	_last = eye
	var want := Vector2(clampf(turned.z.x, -0.06, 0.06), clampf(turned.z.y, -0.06, 0.06)) * (0.010 / maxf(delta, 0.002))
	_sway = _sway.lerp(want.limit_length(0.12), 1.0 - exp(-10.0 * delta))
	_walk += moved.length()
	_flash = move_toward(_flash, 0.0, delta / 0.32)
	var push := _kick_speed + SPRING * _kick
	var settle := exp(-SPRING * delta)
	_kick_speed = (_kick_speed - SPRING * push * delta) * settle
	_kick = (_kick + push * delta) * settle
	var breath := sin(Time.get_ticks_msec() * 0.0013)
	_gun.position = HOLD + Vector3(_sway.x * 0.25 + sin(_walk * 1.6) * 0.004, _sway.y * -0.25 + breath * 0.002 + absf(cos(_walk * 1.6)) * 0.004, _kick * 0.035)
	_gun.basis = Basis.from_euler(Vector3(deg_to_rad(POINT.x - _kick * 3.0) + _sway.y * 0.5, deg_to_rad(POINT.y) + _sway.x * 0.6, 0)).scaled(Vector3.ONE * SIZE)
	for i in 2: # they spread apart together, the top one up and the bottom one down
		_claws[i].rotation = Vector3(deg_to_rad(CLAWS_OPEN * _kick) * (2 * i - 1), 0, PI * i)
	_glow.emission_energy_multiplier = 3.0 + 9.0 * _flash * _flash
	_appear = minf(_appear + delta / 0.18, 1.0)
	_spin += delta * 0.6
	_quarter = lerpf(_quarter, _quarters, 1.0 - exp(-14.0 * delta))
	var grown := maxf(smoothstep(0.0, 1.0, _appear), 0.02) # never quite flat, which can't be drawn
	_hologram.basis = Basis(Vector3.UP, _spin + _quarter * PI / 2).scaled(Vector3(grown, lerpf(0.2, 1.0, grown), grown) * _hologram.get_meta("size", 1.0))
	_flip = minf(_flip + delta / FLIP_TIME, 1.0)
	var up := sin(_flip * PI)
	_hologram.basis = Basis(Vector3.RIGHT, smoothstep(0.0, 1.0, _flip) * -TAU) * _hologram.basis
	_hologram.position = PROJECTOR + Vector3(0, 0.155 + up * JUMP, 0)
	_picture.set_shader_parameter("strength", lerpf(2.2, 1.0, grown) + _flash * _flash + up * 0.8)
	# A line of light to where it's working.
	_beam.visible = _flash > 0.6
	if _beam.visible:
		var from := _gun.global_transform * MUZZLE
		var along := _beam_to - from
		var fade := (_flash - 0.6) / 0.4
		var side := along.cross(eye.basis.y).normalized()
		_beam.global_transform = Transform3D(Basis(side * 0.018 * fade, along, side.cross(along).normalized() * 0.018 * fade), from + along / 2.0)
		_beam_look.albedo_color.a = fade * 0.8
