class_name RCTurntable
extends Control
## The part being looked at, turning on a stand. It's drawn by a small studio of its own, and only while it can be seen.

const SHAPE := Vector2i(440, 390)
const SPIN := 0.7 # radians a second, once it's settled

var tint := RCUi.CYAN: ## The light it stands in.
	set(to):
		tint = to
		queue_redraw()
		_color_smoke()
var bare := false: ## Without the box round it, or the smoke.
	set(to):
		bare = to
		for layer: Control in get_children().filter(func(one: Node) -> bool: return one is ColorRect):
			layer.visible = not to
var _studio: SubViewport
var _camera: Camera3D
var _stand := Node3D.new()
var _shine := ShaderMaterial.new()
var _smoke: Array[ShaderMaterial] = [] # behind the part, and in front of it
var _front := Control.new() # the part and its stand, in between
static var _noise: NoiseTexture3D
var _part := -1
var _spin := SPIN
var _time := 0.0
var _fresh := 0.0 # how new it is, 1 to 0

func _init() -> void:
	custom_minimum_size = SHAPE
	mouse_filter = MOUSE_FILTER_IGNORE
	_shine.shader = preload("res://build/hologram.gdshader")
	_studio = RCInventory.studio(SHAPE * 2, AABB(-Vector3.ONE, Vector3.ONE * 2.0), Vector3(0, 0.45, 1), 1.0)
	_studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera = _studio.get_child(-1)
	_studio.add_child(_stand)
	add_child(_studio)
	if not _noise: # one between all of them. It's made on a thread of its own, and there's no smoke till it's done
		_noise = NoiseTexture3D.new()
		for way in ["width", "height", "depth"]:
			_noise.set(way, 64)
		_noise.seamless = true
		_noise.noise = FastNoiseLite.new()
		_noise.noise.frequency = 0.035
		_noise.noise.fractal_octaves = 4
	for layer: Control in [ColorRect.new(), _front, ColorRect.new()]:
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(layer)
		if layer != _front:
			var smoke := ShaderMaterial.new()
			smoke.shader = preload("res://build/preview_smoke.gdshader")
			smoke.set_shader_parameter("noise", _noise)
			smoke.set_shader_parameter("front", not _smoke.is_empty())
			layer.material = smoke
			_smoke.append(smoke)
	_front.draw.connect(_draw_front)
	_color_smoke()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _studio:
		_studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

func show_part(part: int, again := false) -> void:
	if part == _part and not again:
		return
	_part = part
	for node in _stand.get_children():
		_stand.remove_child(node)
		node.queue_free()
	var bounds := RCInventory.pieces(part, _stand)
	for node: MeshInstance3D in _stand.get_children():
		node.position -= bounds.get_center()
		node.material_overlay = _shine
	_camera.position = Vector3(0, 0.42, 1).normalized() * bounds.size.length() * (3.1 if RCGrid.is_structural(RCTiers.part_of(part)) and RCTiers.part_of(part) != RCGrid.Part.PILOT else 2.15)
	_camera.look_at(Vector3.ZERO)
	_stand.rotation.y = -2.2
	_spin = 11.0
	_fresh = 1.0

func _color_smoke() -> void:
	# Its tier's colour, going into another. Tiers 1 and 5 are greys, which would only look like dust.
	var hue := tint
	if tint.s < 0.3:
		hue = Color(0.25, 0.60, 1.0) if tint.v > 0.75 else Color(1.0, 0.50, 0.14)
	for smoke in _smoke:
		smoke.set_shader_parameter("hue", hue)
		smoke.set_shader_parameter("other", Color.from_hsv(fposmod(hue.h + 0.09, 1.0), minf(hue.s * 1.1, 1.0), hue.v * 0.8))

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_spin = lerpf(_spin, SPIN, 1.0 - exp(-5.0 * delta))
	_stand.rotate_y(_spin * delta)
	_fresh = move_toward(_fresh, 0.0, delta * 2.2)
	_stand.scale = Vector3.ONE * (1.0 - 0.45 * pow(_fresh, 3.0))
	_shine.set_shader_parameter("strength", 1.4 * _fresh)
	for smoke in _smoke:
		smoke.set_shader_parameter("puff", _fresh)
	_front.queue_redraw()
	queue_redraw()

func _draw() -> void:
	if not bare:
		RCUi.hollow(self, size, tint)
	draw_texture_rect(RCPartTile.glow(), Rect2(size.x * 0.02, size.y * 0.58, size.x * 0.96, size.y * 0.42), false, Color(tint, 0.34))
	draw_texture_rect(RCPartTile.glow(), Rect2(size.x * 0.12, size.y * 0.06, size.x * 0.76, size.y * 0.80), false, Color(tint, 0.10))

func _draw_front() -> void:
	if not bare:
		RCUi.hollow_edge(_front, size)
	# The stand: rings on the floor, with marks going round.
	var middle := Vector2(size.x / 2.0, size.y * 0.80)
	_front.draw_set_transform(middle, 0.0, Vector2(1.0, 0.26) * size.x / SHAPE.x)
	for ring: Array in [[150.0, 0.30, 2.0], [122.0, 0.16, 1.5]]:
		_front.draw_arc(Vector2.ZERO, ring[0], 0.0, TAU, 72, Color(tint, ring[1]), ring[2], true)
	for i in 3:
		_front.draw_arc(Vector2.ZERO, 136.0, _time * 0.8 + i * TAU / 3.0, _time * 0.8 + i * TAU / 3.0 + 0.7, 16, Color(tint, 0.75), 6.0, true)
	_front.draw_set_transform(Vector2.ZERO)
	_front.draw_texture_rect(_studio.get_texture(), Rect2(Vector2.ZERO, size), false)
	if _fresh > 0.0: # scanned in, top to bottom
		var y := lerpf(size.y - 6.0, 6.0, _fresh)
		if bare: # there's nothing at its sides for it to end at
			for side: float in [-1.0, 1.0]:
				var middle_ := Vector2(size.x / 2.0, y)
				_front.draw_polygon(PackedVector2Array([middle_, middle_ + Vector2(side * size.x * 0.42, 0), middle_ + Vector2(0, 3)]), PackedColorArray([Color(RCUi.CYAN, 0.8), Color(RCUi.CYAN, 0), Color(RCUi.CYAN, 0.8)]))
			return
		_front.draw_rect(Rect2(4, y, size.x - 8, 2), Color(RCUi.CYAN, 0.9))
		_front.draw_polygon(PackedVector2Array([Vector2(4, maxf(y - 50, 4)), Vector2(size.x - 4, maxf(y - 50, 4)), Vector2(size.x - 4, y), Vector2(4, y)]),
			PackedColorArray([Color(RCUi.CYAN, 0), Color(RCUi.CYAN, 0), Color(RCUi.CYAN, 0.2), Color(RCUi.CYAN, 0.2)]))
