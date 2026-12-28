class_name RCTurntable
extends Control
## The part being looked at, turning on a stand. It's drawn by a small studio of its own, and only while it can be seen.

const SHAPE := Vector2i(440, 390)
const SPIN := 0.7 # radians a second, once it's settled

var tint := RCUi.CYAN ## The light it stands in.
var _studio: SubViewport
var _camera: Camera3D
var _stand := Node3D.new()
var _shine := ShaderMaterial.new()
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

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_spin = lerpf(_spin, SPIN, 1.0 - exp(-5.0 * delta))
	_stand.rotate_y(_spin * delta)
	_fresh = move_toward(_fresh, 0.0, delta * 2.2)
	_stand.scale = Vector3.ONE * (1.0 - 0.45 * pow(_fresh, 3.0))
	_shine.set_shader_parameter("strength", 1.4 * _fresh)
	queue_redraw()

func _draw() -> void:
	RCUi.hollow(self, size, tint)
	draw_texture_rect(RCPartTile.glow(), Rect2(size.x * 0.02, size.y * 0.58, size.x * 0.96, size.y * 0.42), false, Color(tint, 0.34))
	draw_texture_rect(RCPartTile.glow(), Rect2(size.x * 0.12, size.y * 0.06, size.x * 0.76, size.y * 0.80), false, Color(tint, 0.10))
	RCUi.hollow_edge(self, size)
	# The stand: rings on the floor, with marks going round.
	var middle := Vector2(size.x / 2.0, size.y * 0.80)
	draw_set_transform(middle, 0.0, Vector2(1.0, 0.26) * size.x / SHAPE.x)
	for ring: Array in [[150.0, 0.30, 2.0], [122.0, 0.16, 1.5]]:
		draw_arc(Vector2.ZERO, ring[0], 0.0, TAU, 72, Color(tint, ring[1]), ring[2], true)
	for i in 3:
		draw_arc(Vector2.ZERO, 136.0, _time * 0.8 + i * TAU / 3.0, _time * 0.8 + i * TAU / 3.0 + 0.7, 16, Color(tint, 0.75), 6.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(_studio.get_texture(), Rect2(Vector2.ZERO, size), false)
	if _fresh > 0.0: # scanned in, top to bottom
		var y := lerpf(size.y - 6.0, 6.0, _fresh)
		draw_rect(Rect2(4, y, size.x - 8, 2), Color(RCUi.CYAN, 0.9))
		draw_polygon(PackedVector2Array([Vector2(4, maxf(y - 50, 4)), Vector2(size.x - 4, maxf(y - 50, 4)), Vector2(size.x - 4, y), Vector2(4, y)]),
			PackedColorArray([Color(RCUi.CYAN, 0), Color(RCUi.CYAN, 0), Color(RCUi.CYAN, 0.2), Color(RCUi.CYAN, 0.2)]))
