class_name RCBuilder
extends Node3D
## RC26's robot building, on the pad. Always on, except while build/drive.gd drives what was built. The robot is saved to the garage (build/garage.gd) by itself.

const Block = RCGrid.Block
const Part = RCGrid.Part
## F2 swaps to this one and back. Changes to it are kept in its own file, so they never touch yours.
const TEST_SAVE := "user://test_robot.json"
const TEST_ROBOT := "res://robots/smg_hover.json"
const REACH := 20.0 # metres
const RED_IN := 0.15  # seconds for a part that's in the way to turn red
const RED_OUT := 0.25 # and to turn back
const START_LIFT := 2 # an empty robot starts with room underneath
const GLIDE := 14.0   # how briskly it moves to a new height: most of the way in 2 / this seconds
const HOLD := 0.75     # seconds a click is held before it starts repeating
const REPEAT := 0.12   # and then between one part and the next
const ROBOT_LAYER := 1 << 1
const HELPER_LAYER := 1 << 12 # ghosts and outlines: not in the pad's reflection

var active := false
var bare := false # F1: just the robot, with no UI, ghosts or outlines, and clicks change nothing
var robot := Node3D.new()  # everything the robot is drawn with; hidden while driving, which draws its own
var models: RCModels
var design := RCDesign.new()
var part: int = Part.CUBE
var turns := 0
var _part_before: int = Part.CUBE # what was in hand before the pilot seat
var mirror := true
var aim_distance := INF # how far ahead the robot is, for the pad's grid glow

@onready var _camera: Camera3D = $"../Camera"
var _loose: MultiMesh
var _loose_boxes: MultiMeshInstance3D
var _ghost: Node3D
var _mirror_ghost: Node3D
var _hover_box: MeshInstance3D
var _mirror_line: MeshInstance3D
var _hud: RCBuildHud
var _gun := RCBuildGun.new()

var _target: Block       # what a click would place, or null
var _target_anchor: Vector3i
var _target_reason := ""
var _target_blocked_by: Array[Block] = []
var _in_way := {}        # Block -> how red it is, 0 to 1
var _reds := {}          # Block -> what's laid over it
var _spare_reds: Array[Node3D] = []
var _hit := {}
var _dirty := true       # the design, or what's selected, changed: aim again
var _last_view := Transform3D()
var _undo: Array[Array] = []
var _redo: Array[Array] = []
var _save_in := -1.0
var _holding := MOUSE_BUTTON_NONE # the click being held down to place or remove
var _again_in := 0.0
var _testing := false # building the F2 robot rather than one from the garage
var _file: String: # the robot that's being built
	get: return TEST_SAVE if _testing else RCGarage.path(RCGarage.current())

func _ready() -> void:
	add_child(robot)
	models = RCModels.new(robot)
	_make_helpers()
	_hud = RCBuildHud.new()
	_hud.builder = self
	add_child(_hud)
	_hud.inventory.picked.connect(func(chosen: int) -> void:
		if chosen == Part.PILOT:
			_hold_seat()
		part = chosen
		show_inventory(false)
		_changed_selection())
	_hud.inventory.closed.connect(show_inventory.bind(false))
	_hud.inventory.deleted.connect(func() -> void:
		show_inventory(false)
		_clear())
	_camera.add_child.call_deferred(_gun)
	_load_robot()
	_rebuild()
	set_active(true)
	# These two light the room through the lightmap. Their live shadows would only be redrawn for the robot,
	# which RobotLight already does.
	for light: String in ["../WindowBaked", "../PadBaked"]:
		if has_node(light):
			get_node(light).shadow_enabled = false
	# RobotLight and WindowBaked already light the robot from those sides: adding these washes out the paint, and
	# WindowKey is slow on a robot that fills the screen.
	for light: String in ["../PadBaked", "../WindowKey"]:
		if has_node(light):
			get_node(light).light_cull_mask &= ~(ROBOT_LAYER | RCBuildGun.LAYER)
	# With the robot left out, these two light nothing: the room has their light baked in, and is drawn the same without
	# them. They have to be showing when the lightmap is baked, so they're only hidden here.
	for light: String in ["../PadBaked", "../WindowKey"]:
		if has_node(light):
			get_node(light).hide()
	# Only the robot needs to cast live shadows (the room's are baked), so moving it doesn't redraw the room's.
	if has_node("../RobotLight"):
		$"../RobotLight".shadow_caster_mask = ROBOT_LAYER
	RCAimLimits.warm_up()
	_gun.hold(part)

## Shows the design as it is now.
func _rebuild() -> void:
	if part == Part.PILOT and design.seat: # it's on: back to what was in hand
		part = _part_before
		_gun.hold(part)
	models.draw(design, false)
	var boxes: Array[Transform3D] = []
	for block in design.disconnected():
		boxes.append(_box_transform(block, 1.02))
	RCModels.fill(_loose, boxes, [])
	_hud.loose = boxes.size()
	_dirty = true

## Eases to the height the design is raised to, or goes straight there.
func _glide(delta := INF) -> void:
	var height := design.lift * RCGrid.CELL
	if position.y == height:
		return
	position.y = lerpf(position.y, height, 1.0 - exp(-GLIDE * delta))
	if absf(position.y - height) < 0.001:
		position.y = height
	_dirty = true # it moved under the crosshair

# --- Helpers: ghosts, outlines, mirror line ---

static func _box_transform(block: Block, grow: float) -> Transform3D:
	var box := RCGrid.box_of(block)
	var size := box.size * RCGrid.CELL * grow
	return Transform3D(Basis.from_scale(Vector3(size.y, size.z, size.x)), RCGrid.cell_to_godot(Vector3(block.cell) + box.get_center()))

func _helper(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = HELPER_LAYER
	add_child(node)
	return node

static func _light(c: Color, additive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c.linear_to_srgb()
	if additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

func _make_ghost() -> Node3D:
	var ghost := Node3D.new()
	for i in 3:
		var node := _helper(null, null)
		node.reparent(ghost, false)
	# How far a weapon's gun reaches: one cell here, stretched to fit in _show_ghost.
	var ring := TorusMesh.new()
	ring.outer_radius = RCGrid.CELL
	ring.inner_radius = ring.outer_radius - 0.01
	ring.rings = 64
	ring.ring_segments = 6
	var reach := _helper(ring, _light(Color(0.1, 1.0, 1.2)))
	reach.position.y = RCGrid.CELL
	reach.reparent(ghost, false)
	add_child(ghost)
	ghost.hide()
	return ghost

func _show_ghost(ghost: Node3D, block: Block, material: Material) -> void:
	ghost.visible = block != null
	ghost.get_child(3).visible = block != null and RCGrid.is_weapon(block.type)
	if not block:
		return
	if RCGrid.is_weapon(block.type):
		ghost.get_child(3).scale = Vector3.ONE * RCGrid.WEAPON_REACH[block.type]
	ghost.transform = RCGrid.model_transform(block).scaled_local(Vector3.ONE * 0.98)
	for i in 3:
		var node: MeshInstance3D = ghost.get_child(i)
		var pieces: Array = RCModels.PIECES[block.type]
		node.mesh = RCModels.meshes[pieces[i]] if i < pieces.size() else null
		node.position = RCModels.rest(block.type, pieces[i]) if i < pieces.size() else Vector3.ZERO
		node.material_override = material

var _ok := _light(Color(0.05, 0.45, 0.10), true)
var _bad := _light(Color(0.55, 0.05, 0.05), true)
var _mirrored := _light(Color(0.05, 0.30, 0.38), true)
var _blocking := ShaderMaterial.new()

## Parts in the way of what's being placed fade to red, with a ring for the room a weapon needs.
func _show_blocking(delta: float) -> void:
	var blocking: Array[Block] = []
	if _target_reason and active:
		blocking = _target_blocked_by
	for block in blocking:
		if not _in_way.has(block):
			_in_way[block] = 0.0
			var red: Node3D = _spare_reds.pop_back() if _spare_reds else _make_ghost()
			_show_ghost(red, block, _blocking)
			red.transform = RCGrid.model_transform(block)
			red.get_child(3).material_override = _blocking
			_reds[block] = red
	for block: Block in _in_way.keys():
		var there: bool = design.blocks.get(block.cell) == block and active
		_in_way[block] = move_toward(_in_way[block], 1.0, delta / RED_IN) if block in blocking else move_toward(_in_way[block], 0.0, delta / RED_OUT)
		if not there or _in_way[block] <= 0.0 and not block in blocking:
			_reds[block].hide()
			_spare_reds.append(_reds[block])
			_reds.erase(block)
			_in_way.erase(block)
			continue
		for node: MeshInstance3D in _reds[block].get_children():
			node.set_instance_shader_parameter("fade", smoothstep(0.0, 1.0, _in_way[block]))

func _make_helpers() -> void:
	_blocking.shader = preload("res://build/blocking.gdshader")
	_ghost = _make_ghost()
	_mirror_ghost = _make_ghost()
	var white := ShaderMaterial.new()
	white.shader = preload("res://build/outline.gdshader")
	var red: ShaderMaterial = white.duplicate()
	red.set_shader_parameter("color", Color(1, 0.1, 0.05))
	_hover_box = _helper(BoxMesh.new(), white)
	var box := BoxMesh.new()
	box.material = red
	_loose = MultiMesh.new()
	_loose.transform_format = MultiMesh.TRANSFORM_3D
	_loose.mesh = box
	var loose := RCModels.add_multi(self, _loose)
	loose.layers = HELPER_LAYER
	_loose_boxes = loose
	loose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# On the pad: a line the mirror runs along.
	var line := BoxMesh.new()
	line.size = Vector3(0.025, 0.004, 12.5)
	_mirror_line = _helper(line, _light(Color(0.1, 1.0, 1.2)))
	_mirror_line.top_level = true # stays on the pad when the robot is raised
	_mirror_line.position.y = 0.006

# --- Building mode ---

## Off while driving.
func set_active(on: bool) -> void:
	if not on:
		show_inventory(false)
	active = on
	_glide()
	_mirror_line.visible = on and mirror
	_hud.visible = on and not bare
	_gun.visible = _hud.visible
	robot.visible = on
	_loose_boxes.visible = on
	if not on:
		_show_blocking(0.0)
	_hud.refresh()
	_dirty = true

func set_bare(on: bool) -> void:
	show_inventory(false)
	bare = on
	_hud.visible = active and not on
	_gun.visible = _hud.visible
	_camera.set_cull_mask_value(13, not on) # HELPER_LAYER

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _save_in >= 0.0:
			_save_robot()

## Choosing a part: frees the mouse and holds the camera still meanwhile.
func show_inventory(on: bool) -> void:
	if on == _hud.inventory.is_open():
		return
	_camera.held = on
	if on:
		_hud.inventory.open(part, design)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_hud.inventory.close()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if bare or _camera.held and not _hud.inventory.is_open(): # another menu is open
		return
	if active and event is InputEventKey and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if key == KEY_Q or (key == KEY_ESCAPE and _hud.inventory.is_open()):
			show_inventory(not _hud.inventory.is_open())
			get_viewport().set_input_as_handled()
			return
	if not active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: # the camera takes the click that brings the mouse back
		return
	if event is InputEventMouseButton:
		if event.pressed:
			match event.button_index:
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
					_holding = event.button_index
					_again_in = HOLD
					_place() if _holding == MOUSE_BUTTON_LEFT else _remove()
				MOUSE_BUTTON_MIDDLE: _pick()
				MOUSE_BUTTON_WHEEL_UP: _turn_part(1)
				MOUSE_BUTTON_WHEEL_DOWN: _turn_part(-1)
	elif event is InputEventKey and event.pressed:
		if not _key(event):
			return
	else:
		return
	get_viewport().set_input_as_handled()

func _key(event: InputEventKey) -> bool:
	var key := event.physical_keycode if event.physical_keycode else event.keycode
	if event.ctrl_pressed: # by letter, so undo follows the keyboard layout
		match event.keycode:
			KEY_Z: _step(_redo, _undo) if event.shift_pressed else _step(_undo, _redo)
			KEY_Y: _step(_redo, _undo)
			_: return false
		return true
	if key == KEY_PERIOD or key == KEY_COMMA: # held down, it keeps going
		_raise(1 if key == KEY_PERIOD else -1)
		return true
	if event.echo:
		return key != KEY_F11
	match key:
		KEY_R: _turn_part(1)
		KEY_M:
			mirror = not mirror
			_mirror_line.visible = mirror
		KEY_DELETE:
			if design.is_bare():
				_hud.say("There's nothing to delete")
			else:
				show_inventory(true)
				_hud.inventory.ask_delete(true)
		KEY_F2: _swap_robot()
		_: return false
	_changed_selection()
	return true

func _changed_selection() -> void:
	_dirty = true
	_gun.hold(part)
	_hud.refresh()

func _turn_part(by: int) -> void:
	turns = posmod(turns + by, 4)
	_gun.turn(by)
	_dirty = true

func _process(delta: float) -> void:
	if _save_in >= 0.0:
		_save_in -= delta
		if _save_in < 0.0:
			_save_robot()
	if active:
		_glide(delta)
	if active and (_dirty or _camera.global_transform != _last_view):
		_dirty = false
		_last_view = _camera.global_transform
		_aim()
	if active:
		_hold(delta)
		_show_blocking(delta)

## Keeps placing or removing while the click is held down, wherever you look.
func _hold(delta: float) -> void:
	if not _holding:
		return
	if not Input.is_mouse_button_pressed(_holding) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or bare or _camera.held:
		_holding = MOUSE_BUTTON_NONE
		return
	_again_in -= delta
	if _again_in > 0.0:
		return
	if _holding == MOUSE_BUTTON_LEFT:
		if not _target or _target_reason: # nothing fits here: wait till they look somewhere it does
			return
		_place()
	else:
		if not _hit or aim_distance > REACH or _hit.block.type == Part.PILOT: # the seat takes a click of its own
			return
		_remove()
	_again_in = REPEAT

# --- Aiming and editing ---

func _rotation_for(type: int, dir: Vector3i) -> int:
	return RCGrid.make_rotation(dir, 0 if RCGrid.is_side_mounted(type) else turns)

func _aim() -> void:
	var view := _camera.global_transform
	var from := RCGrid.godot_to_cell(view.origin - position)
	var dir := RCGrid.TO_GODOT.transposed() * -view.basis.z
	_hit = design.raycast(from, dir.normalized(), 200.0)
	aim_distance = _hit.distance * RCGrid.CELL if _hit else INF
	_target = null
	_target_reason = ""
	var reflected: Block
	var in_reach: bool = active and _hit and aim_distance <= REACH
	_hover_box.visible = in_reach
	if in_reach:
		_hover_box.transform = _box_transform(_hit.block, 1.01)
		var out := RCGrid.normal_to_dir(_hit.normal)
		_target_anchor = _hit.block.cell
		if _hit.block.type == Part.PILOT: # it has several cells: the one you're looking at
			var box := RCGrid.box_of(_hit.block)
			var spot: Vector3 = from + dir.normalized() * _hit.distance - _hit.normal * 0.5
			_target_anchor = Vector3i(spot.round()).clamp(_target_anchor, _target_anchor + Vector3i(box.size) - Vector3i.ONE)
		elif RCGrid.is_rod(_hit.block.type): # looking anywhere along it means whichever end is free, or else the nearest
			var spot: Vector3 = from + dir.normalized() * _hit.distance
			var nearest := INF
			for end: Array in RCGrid.rod_ends(_hit.block):
				var away := spot.distance_to(Vector3(end[0])) + (100.0 if design.covered.has(end[0] + end[1]) else 0.0)
				if away < nearest:
					nearest = away
					_target_anchor = end[0]
					out = end[1]
		_target = Block.new(_target_anchor + out, part, 0, _rotation_for(part, out))
		if part == Part.PILOT:
			_target = Block.new(RCDesign.seat_cell(_target_anchor, out), part, RCGrid.PILOT_COLOR)
		_target_reason = design.why_not(_target, _target_anchor)
		_target_blocked_by = design.blocked_by
		if not _target_reason:
			reflected = _mirror_target()
	elif active and design.blocks.is_empty(): # nothing to aim at: the seat goes where it starts
		_target = Block.new(RCGrid.PILOT_CELL, part, RCGrid.PILOT_COLOR)
		_target_reason = design.why_not(_target, RCGrid.PILOT_CELL)
		_target_blocked_by = []
	_show_ghost(_ghost, _target, _bad if _target_reason else _ok)
	_show_ghost(_mirror_ghost, reflected, _mirrored)
	_hud.reason.text = _target_reason
	_hud.crosshair.blocked = _target_reason != ""

## The other half of what a click would place, or null if there's none or it doesn't fit.
func _mirror_target() -> Block:
	if not mirror or _target.type == Part.PILOT:
		return null
	var other := RCGrid.mirror_block(_target)
	if other.cell == _target.cell:
		return null
	design.add(_target)
	var fits := design.why_not(other, RCGrid.mirror_cell(_target_anchor)) == ""
	design.remove(_target.cell)
	return other if fits else null

func _place() -> void:
	if _dirty:
		_aim()
	if not _target:
		return
	if _target_reason: # already shown under the crosshair
		_gun.play("deny")
		_hud.deny()
		return
	var other := _mirror_target()
	_remember()
	design.add(_target)
	if other:
		design.add(other)
		_shimmer(other, false)
	_shimmer(_target, false)
	_gun.fire(_place_of(_target), false)
	_hud.crosshair.kick()
	_edited()

## A new part starts as light and cools into the real thing. One taken off leaves its light behind for a moment.
func _shimmer(block: Block, taking: bool) -> void:
	var light := _make_ghost()
	var color := Color(0.75, 0.22, 0.04) if taking else Color(0.12, 0.75, 1.0)
	var look := _light(color, true)
	_show_ghost(light, block, look)
	light.get_child(3).hide()
	var place := RCGrid.model_transform(block)
	var small := place.scaled_local(Vector3.ONE * (0.80 if taking else 1.015))
	light.transform = place.scaled_local(Vector3.ONE * (1.0 if taking else 1.10))
	var fade := light.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
	fade.tween_property(light, "transform", small, 0.22 if taking else 0.12).set_ease(Tween.EASE_IN if taking else Tween.EASE_OUT)
	fade.tween_property(look, "albedo_color", Color.BLACK, 0.24 if taking else 0.42).set_ease(Tween.EASE_IN if taking else Tween.EASE_OUT)
	fade.chain().tween_callback(light.queue_free)

func _place_of(block: Block) -> Vector3:
	return global_transform * RCGrid.cell_to_godot(Vector3(block.cell))

func _remove() -> void:
	if not _hit or aim_distance > REACH:
		return
	var block: Block = _hit.block
	_remember()
	_gun.fire(_place_of(block), true)
	_hud.crosshair.kick()
	_shimmer(block, true)
	design.remove(block.cell)
	if block.type == Part.PILOT: # take it in hand, to put it somewhere else
		_hold_seat()
		_hud.say("Now put the pilot seat somewhere else")
	elif mirror:
		var other: Block = design.blocks.get(RCGrid.mirror_cell(block.cell))
		if other and other.type == block.type:
			design.remove(other.cell)
			_shimmer(other, true)
	_edited()

func _hold_seat() -> void:
	if part != Part.PILOT:
		_part_before = part
	part = Part.PILOT
	_gun.hold(part)

func say(text: String) -> void:
	_hud.say(text)

## Whether the robot can be driven. Says so if not.
func has_seat() -> bool:
	if not design.seat:
		_hud.say("Put the pilot seat on first")
		_gun.play("deny")
	return design.seat != null

func _pick() -> void:
	if _hit and aim_distance <= REACH:
		if _hit.block.type != Part.PILOT:
			part = _hit.block.type
			turns = _hit.block.rot % 4
		_changed_selection()

func _raise(by: int) -> void:
	_remember()
	if design.raise(by):
		_edited()
	else:
		_undo.pop_back()
		_hud.say("Can't go any higher" if by > 0 else "Can't go any lower")

func _clear() -> void:
	if not design.is_bare():
		_remember()
		design.reset()
		design.lift = START_LIFT
		_edited()
		_hud.say("Robot deleted (Ctrl+Z brings it back)")

func _remember() -> void:
	_undo.append(design.to_data())
	if _undo.size() > 200:
		_undo.pop_front()

func _step(from: Array[Array], to: Array[Array]) -> void:
	if from.is_empty():
		return
	to.append(design.to_data())
	design.from_data(from.pop_back())
	_edited(true)

func _edited(keep_redo := false) -> void:
	if not keep_redo:
		_redo.clear()
	_rebuild()
	_hud.refresh()
	_aim()
	_save_in = 1.0

# --- Saving ---

func _swap_robot() -> void:
	keep()
	_testing = not _testing
	_open_robot()
	_hud.say("Test robot (F2: back to yours)" if _testing else RCGarage.name_of(RCGarage.current()))

## Puts a robot from the garage on the pad.
func build(key: String) -> void:
	if key == RCGarage.current() and not _testing:
		return
	keep()
	_testing = false
	RCGarage.choose(key)
	_open_robot()
	_hud.say(RCGarage.name_of(key))

## The robot that was out has gone from the garage, so the one that's taken its place comes out.
func was_deleted() -> void:
	_save_in = -1.0
	if not _testing:
		_open_robot()

## Saves any changes now rather than in a moment.
func keep() -> void:
	if _save_in >= 0.0:
		_save_robot()

func refresh_name() -> void:
	_hud.refresh()

func robot_name() -> String:
	return "Test robot" if _testing else RCGarage.name_of(RCGarage.current())

func _open_robot() -> void:
	_undo.clear()
	_redo.clear()
	design.reset()
	_load_robot()
	_rebuild()
	_glide()
	_changed_selection()

func _save_robot() -> void:
	_save_in = -1.0
	if not _testing:
		RCGarage.store(RCGarage.current(), design.to_data())
		return
	var file := FileAccess.open(_file, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({ version = 1, parts = design.to_data() }))
	else:
		push_warning("Couldn't save the robot: %s" % error_string(FileAccess.get_open_error()))

func _load_robot() -> void:
	_read_robot()
	if not design.seat:
		_hold_seat()

func _read_robot() -> void:
	var from := _file
	if from == TEST_SAVE and not FileAccess.file_exists(from):
		from = TEST_ROBOT
	if not FileAccess.file_exists(from):
		design.lift = START_LIFT
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(from))
	if data is Dictionary and data.get("parts") is Array:
		design.from_data(data.parts)
		var lost: int = data.parts.filter(func(d: Variant) -> bool: return not (d is Array and d.size() == 1)).size() - design.blocks.size()
		if lost > 0: # the rules changed since it was saved: keep it as it was too
			var kept := "%s_before_%s.json" % [_file.get_basename(), Time.get_datetime_string_from_system().replace(":", "-")]
			DirAccess.copy_absolute(from, kept)
			_save_in = 1.0
			_hud.say.call_deferred("%d parts no longer fit and were left out. Your old robot is kept as %s" % [lost, kept.get_file()])
	else:
		DirAccess.copy_absolute(from, _file + ".bad")
		push_warning("The saved robot couldn't be read; kept a copy as %s.bad" % _file)
