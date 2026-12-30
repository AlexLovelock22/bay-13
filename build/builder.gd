class_name RCBuilder
extends Node3D
## RC26's robot building, on the pad. Always on, except while build/drive.gd drives what was built. The robot is saved to the garage (build/garage.gd) by itself.

const Block = RCGrid.Block
const Part = RCGrid.Part
## F2 swaps to this one and back. Changes to it are kept in its own file, so they never touch yours.
const TEST_SAVE := "user://test_robot.json" # unless they're signed in: then it's in their folder
const TEST_ROBOT := "res://robots/smg_hover.json"
const REACH := 20.0 # metres
const RED_IN := 0.15  # seconds for a part that's in the way to turn red
const RED_OUT := 0.25 # and to turn back
const START_LIFT := 2 # an empty robot starts with room underneath
const GLIDE := 18.0   # how briskly the robot moves to a new place in the bay: most of the way in 4 / this seconds
const SLIDE_HOLD := 0.22  # seconds an arrow key is held before it keeps going
const SLIDE_REPEAT := 0.1 # and then between one cell and the next
const SLIDES := { slide_ahead = Vector2i(1, 0), slide_back = Vector2i(-1, 0), slide_left = Vector2i(0, -1), slide_right = Vector2i(0, 1) } # cells towards the window, and to the right as you face it
const HOLD := 0.75     # seconds a click is held before it starts repeating
const REPEAT := 0.12   # and then between one part and the next
const ROBOT_LAYER := 1 << 1
const HELPER_LAYER := 1 << 12 # ghosts and outlines: not in the pad's reflection

var active := false
var bare := false # F1: just the robot, with no UI, ghosts or outlines (but F4's hitboxes, if they're on), and clicks change nothing
var locked := false # the tutorial (build/tutorial.gd) is showing them round: look, but don't touch
var home := false # the garage (build/garage_menu.gd) is open: just the robot, as with F1
var robot := Node3D.new()  # everything the robot is drawn with; hidden while driving, which draws its own
var models: RCModels
var design := RCDesign.new()
var part: int = Part.CUBE # its kind: the part and its tier (RCTiers)
var turns := 0
var left := false # which electroplate: they come left and right (RCElectroplate)
var _told_hand := false # said how to swap them, since one was last in hand
var _part_before: int = Part.CUBE # what was in hand before the pilot seat
var mirror := true
var aim_distance := INF # how far ahead the robot is, for the pad's grid glow

@onready var _drive: RCDrive = $"../Drive"
@onready var _camera: Camera3D = $"../Camera"
var _loose: MultiMesh
var _loose_boxes: MultiMeshInstance3D
var _ghost: Node3D
var _mirror_ghost: Node3D
var _hover_box: MeshInstance3D
var _hover_ring: MeshInstance3D # instead of that round a gun: how far it swings
var _hover_motion: MeshInstance3D # and round a wheel, leg or thruster: how it moves
var _steps := MultiMesh.new() # the same for a leg or thruster being placed, and the legs near it on that side
var _mirror_line: MeshInstance3D
var _hud: RCBuildHud
var _gun := RCBuildGun.new()
var _balance: RCBalanceMark # F5: where the robot's centre of mass is. The same
var _shapes: RCShapeView # F4: the room parts take up. Made when it's first wanted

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
var _holding := "" # "place" or "remove", while its button is being held down to place or remove
var _again_in := 0.0
var _gliding := Vector3.ZERO # m/s, on its way to a new place
var _slide_in := 0.0
var _slid := false # whether the arrow key being held has moved it yet: all of it is undone at once
var _fitted := {} # kind -> how many are on it
var wanted: Block # one the tutorial took off, for them to put back: there's a hologram where it goes
var _hologram: Node3D
var _testing := false # building the F2 robot rather than one from the garage
var _file: String: # the robot that's being built
	get: return (RCPlayer.folder() + "test_robot.json" if RCPlayer.is_signed_in() else TEST_SAVE) if _testing else RCGarage.path(RCGarage.current())

func _ready() -> void:
	add_child(robot)
	models = RCModels.new(robot)
	_make_helpers()
	_hud = RCBuildHud.new()
	_hud.builder = self
	add_child(_hud)
	_hud.inventory.picked.connect(func(chosen: int) -> void:
		if RCTiers.part_of(chosen) == Part.PILOT:
			_hold_seat(chosen)
		part = chosen
		show_inventory(false)
		_changed_selection())
	_hud.inventory.closed.connect(show_inventory.bind(false))
	_hud.accents.closed.connect(_free_view)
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
	if RCTiers.part_of(part) == Part.PILOT and design.seat: # it's on: back to what was in hand
		part = _part_before
		_gun.hold(part)
	models.draw(design, false)
	if _shapes and _shapes.visible:
		_shapes.show_robot(design)
	if _balance and _balance.visible:
		_balance.show_robot(design)
	_fitted.clear()
	for block: Block in design.blocks.values():
		_fitted[block.kind] = _fitted.get(block.kind, 0) + 1
	var boxes: Array[Transform3D] = []
	for block in design.disconnected():
		boxes.append(_box_transform(block, 1.02))
	RCModels.fill(_loose, boxes, [])
	_hud.loose = boxes.size()
	_dirty = true

## How many more of a part there are to put on. The test robot isn't short of anything.
func left_of(kind: int) -> int:
	return RCStash.MOST if _testing or RCStash.is_endless(kind) and RCStash.is_known(kind) else maxi(RCStash.many(kind) - _fitted.get(kind, 0), 0)

## Some have been scrapped, so what's been undone could need more than there are.
func forget_undone() -> void:
	_undo.clear()
	_redo.clear()

## Eases to where the design has been moved to in the bay, or goes straight there.
func _glide(delta := INF) -> void:
	var place := RCGrid.TO_GODOT * (Vector3(design.moved()) * RCGrid.CELL)
	if position == place:
		return
	# A spring that never overshoots. It keeps its speed from one cell to the next, so holding a key is one smooth move.
	var off := position - place
	var push := (_gliding + off * GLIDE) * delta
	var left := exp(-GLIDE * delta)
	if delta == INF or (off + push).length() * left < 0.001 and _gliding.length() < 0.05:
		position = place
		_gliding = Vector3.ZERO
	else:
		position = place + (off + push) * left
		_gliding = (_gliding - push * GLIDE) * left
	_mirror_line.position.x = position.x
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
	_make_ring().reparent(ghost, false)
	add_child(ghost)
	ghost.hide()
	return ghost

## How far a weapon's gun reaches: one cell here, stretched to fit by _ring_place.
func _make_ring() -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.outer_radius = RCGrid.CELL
	ring.inner_radius = ring.outer_radius - 0.01
	ring.rings = 64
	ring.ring_segments = 6
	return _helper(ring, _light(Color(0.1, 1.0, 1.2)))

## Where a weapon's ring goes, from its model: round the gun, however low that is.
static func _ring_place(kind: int) -> Transform3D:
	var wide: float = RCTiers.own(kind, "ring", RCGrid.WEAPON_RING.get(RCTiers.part_of(kind), RCTiers.reach(kind)))
	return Transform3D(Basis.from_scale(Vector3.ONE * wide), Vector3(0, RCGrid.CELL * RCTiers.tall(kind) / 2.0, 0))

func _show_ghost(ghost: Node3D, block: Block, material: Material) -> void:
	ghost.visible = block != null
	ghost.get_child(3).visible = block != null and RCGrid.WEAPON_REACH.has(block.type)
	if not block:
		return
	if RCGrid.WEAPON_REACH.has(block.type):
		ghost.get_child(3).transform = _ring_place(block.kind)
	ghost.transform = RCGrid.model_transform(block).scaled_local(Vector3.ONE * 0.98)
	for i in 3:
		var node: MeshInstance3D = ghost.get_child(i)
		var pieces := RCModels.pieces_of(block)
		node.mesh = RCModels.meshes[pieces[i]] if i < pieces.size() else null
		node.position = RCModels.rest(block.kind, pieces[i]) if i < pieces.size() else Vector3.ZERO
		node.material_override = material

var _ok := _light(Color(0.05, 0.45, 0.10), true)
var _bad := _light(Color(0.55, 0.05, 0.05), true)
var _mirrored := _light(Color(0.05, 0.30, 0.38), true)
var _wanting := _light(Color.BLACK, true)
var _blocking := ShaderMaterial.new()

## Parts in the way of what's being placed fade to red, with a ring for the room a weapon needs.
func _show_blocking(delta: float) -> void:
	var blocking: Array[Block] = []
	if _target_reason and active and not (_shapes and _shapes.visible and _shapes.is_clashing()): # that shows it better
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
	_hover_ring = _make_ring()
	_hover_ring.hide()
	_hover_motion = _helper(null, _light(Color(0.1, 1.0, 1.2)))
	_hover_motion.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hover_motion.hide()
	_steps.transform_format = MultiMesh.TRANSFORM_3D
	var steps := RCModels.add_multi(self, _steps)
	steps.material_override = _hover_motion.material_override
	steps.layers = HELPER_LAYER
	steps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		_hud.accents.close()
	active = on
	_glide()
	_mirror_line.visible = on and mirror
	_show_tools()
	robot.visible = on
	_loose_boxes.visible = on
	if _shapes and not on:
		_shapes.hide()
	if _balance and not on:
		_balance.hide()
	if not on:
		_show_blocking(0.0)
		_steps.instance_count = 0
	_hud.refresh()
	_dirty = true

func set_bare(on: bool) -> void:
	show_inventory(false)
	_hud.accents.close()
	bare = on
	_show_tools()
	_dirty = true

func set_home(on: bool) -> void:
	home = on
	_show_tools()
	_dirty = true

func _show_tools() -> void:
	_hud.visible = active and not bare and not home
	_gun.visible = _hud.visible
	_camera.set_cull_mask_value(13, not bare and not home) # HELPER_LAYER
	_camera.set_cull_mask_value(15, not home) # RCShapeView.LAYER

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _save_in >= 0.0:
			_save_robot()

## Choosing a part: frees the mouse and holds the camera still meanwhile. `moving_on` is for closing it to open another menu, which wants them the same.
func show_inventory(on: bool, moving_on := false) -> void:
	if on == _hud.inventory.is_open():
		return
	_camera.held = on or moving_on
	if on:
		_hud.inventory.open(part, design, _testing)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_hud.inventory.close()
		if not moving_on:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## The swatches (build/accent_strip.gd), which hold the camera still too, but leave the robot in view to try them on.
func _show_accents() -> void:
	_camera.held = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_camera.set_cull_mask_value(13, false) # HELPER_LAYER: nothing in front of it
	_camera.set_cull_mask_value(15, false)
	_hud.accents.open()

func _free_view() -> void:
	_show_tools()
	_camera.held = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Shows the robot in that accent colour, without keeping it.
func show_accent(color: int) -> void:
	design.paint(color)
	models.draw(design, false)

func set_accent(color: int) -> void:
	if color == design.accent:
		return
	_remember()
	_redo.clear()
	show_accent(color)
	_dirty = true
	_save_in = 1.0

func _input(event: InputEvent) -> void:
	if _hud.accents.is_open():
		if event is InputEventKey and event.is_pressed() and not event.is_echo() and (RCKeys.is_it(event, "accent") or event.keycode == KEY_ESCAPE):
			_hud.accents.close()
			get_viewport().set_input_as_handled()
			return
	if bare and active and not home and not locked and not event.is_echo() and RCKeys.is_it(event, "shapes"):
		_show_shapes()
		get_viewport().set_input_as_handled()
		return
	if bare or home or locked or _camera.held and not _hud.inventory.is_open(): # another menu is open
		return
	var open := _hud.inventory.is_open()
	if active and not event.is_echo() and (RCKeys.is_it(event, "inventory") and (event is InputEventKey or not open) or open and event.is_pressed() and event is InputEventKey and event.keycode == KEY_ESCAPE):
		if open or event is InputEventKey or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			show_inventory(not open)
			get_viewport().set_input_as_handled()
			return
	if not active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: # the camera takes the click that brings the mouse back
		return
	if event.is_pressed() and _control(event):
		get_viewport().set_input_as_handled()

const HERE: Array[String] = ["place", "remove", "copy", "turn", "turn_back", "other_hand", "mirror", "shapes", "balance", "raise", "lower", "centre", "undo", "redo", "delete", "accent", "test_robot"]

## Does what a key or button is for (build/keys.gd). False if it isn't for anything here.
func _control(event: InputEvent) -> bool:
	for way: String in SLIDES:
		if RCKeys.is_it(event, way):
			if not event.is_echo(): # _keep_sliding does the rest
				_slid = false
				_slide_in = SLIDE_HOLD
				if not _slide(SLIDES[way]):
					_hud.say("It's at the edge of the bay")
			return true
	var at := HERE.find_custom(func(one: String) -> bool: return RCKeys.is_it(event, one))
	if at < 0:
		return false
	var what := HERE[at]
	if event.is_echo() and not what in ["raise", "lower", "undo", "redo"]: # held down, these keep going
		return true
	match what:
		"place", "remove":
			_holding = what
			_again_in = HOLD
			_place() if what == "place" else _remove()
		"copy": _pick()
		"turn": _turn_part(1)
		"turn_back": _turn_part(-1)
		"other_hand": _swap_hand()
		"undo": _step(_undo, _redo)
		"redo": _step(_redo, _undo)
		"raise": _raise(1)
		"lower": _raise(-1)
		"centre": _centre()
		"accent": _show_accents()
		"test_robot": _swap_robot()
		"mirror":
			mirror = not mirror
			_mirror_line.visible = mirror
			_changed_selection()
		"shapes": _show_shapes()
		"balance": _show_balance()
		"delete":
			if design.is_bare():
				_hud.say("There's nothing to delete")
			else:
				show_inventory(true)
				_hud.inventory.ask_delete(true)
	return true

func _show_balance() -> void:
	if not _balance:
		_balance = RCBalanceMark.new(HELPER_LAYER)
		_balance.hide()
		add_child(_balance)
	_balance.visible = not _balance.visible
	if _balance.visible:
		_balance.show_robot(design)
		_hud.say("Centre of mass")

func _show_shapes() -> void:
	if not _shapes:
		_shapes = RCShapeView.new()
		_shapes.hide()
		add_child(_shapes)
	_shapes.visible = not _shapes.visible
	if _shapes.visible:
		_shapes.show_robot(design)
		_hud.say("Hitboxes: parts can't overlap each other or a gun's yellow")
	_dirty = true

func _changed_selection() -> void:
	_dirty = true
	_gun.hold(part)
	_hud.refresh()
	var plate := RCTiers.part_of(part) == Part.PLATE
	if plate and not _told_hand:
		_hud.say(RCKeys.fill("%s plate: {other_hand} swaps left and right" % ("Left" if left else "Right")))
	_told_hand = plate

func _turn_part(by: int) -> void:
	turns = posmod(turns + by, 4)
	_gun.turn(by)
	_dirty = true

## From a right electroplate to a left one and back, still pointing the same way.
func _swap_hand() -> void:
	if RCTiers.part_of(part) != Part.PLATE:
		_hud.say("Only electroplates come left and right")
		return
	left = not left
	_gun.turn(1)
	_dirty = true
	_hud.say("Left plate" if left else "Right plate")

func _process(delta: float) -> void:
	if _save_in >= 0.0:
		_save_in -= delta
		if _save_in < 0.0:
			_save_robot()
	if active:
		_keep_sliding(delta)
		_glide(delta)
	if active and not home and (_dirty or _camera.global_transform != _last_view):
		_dirty = false
		_last_view = _camera.global_transform
		_aim()
	if wanted:
		_wanting.albedo_color = Color(0.10, 0.62, 0.85) * (0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.005))
	if active:
		_hold(delta)
		_show_blocking(delta)

## Keeps placing or removing while the click is held down, wherever you look.
func _hold(delta: float) -> void:
	if not _holding:
		return
	if not RCKeys.held(_holding) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or bare or _camera.held:
		_holding = ""
		return
	_again_in -= delta
	if _again_in > 0.0:
		return
	if _holding == "place":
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
	return RCGrid.make_rotation(dir, 0 if RCGrid.is_side_mounted(type) else turns) + (RCElectroplate.LEFT if type == Part.PLATE and left else 0)

## Whether anything can ever be fixed to that kind of part. Looking at a gun, wheel or the like, there's nothing to preview or say no to.
static func _takes_parts(type: int) -> bool:
	return RCGrid.is_structural(type) or RCGrid.is_rod(type) # the seat counts as the first

func _aim() -> void:
	design.most = RCLevels.budget()
	var view := _camera.global_transform
	var from := RCGrid.godot_to_cell(view.origin - position)
	var dir := RCGrid.TO_GODOT.transposed() * -view.basis.z
	_hit = design.raycast(from, dir.normalized(), 200.0)
	aim_distance = _hit.distance * RCGrid.CELL if _hit else INF
	_target = null
	_target_reason = ""
	var telling := ""
	var reflected: Block
	var in_reach: bool = active and _hit and aim_distance <= REACH
	var swings: bool = in_reach and RCGrid.WEAPON_REACH.has(_hit.block.type)
	var moves: bool = in_reach and RCMotion.has(_hit.block.type)
	_hover_box.visible = in_reach and _takes_parts(_hit.block.type) and _hit.block.type != Part.PILOT # round anything else it's mostly air
	_hover_ring.visible = swings
	_hover_motion.visible = moves
	if in_reach:
		if swings:
			_hover_ring.transform = RCGrid.model_transform(_hit.block) * _ring_place(_hit.block.kind)
		elif moves:
			_hover_motion.transform = RCGrid.model_transform(_hit.block)
			_hover_motion.mesh = RCMotion.of(_hit.block.kind, _drive.tune.max_steer_angle)
		else:
			_hover_box.transform = _box_transform(_hit.block, 1.01)
	if in_reach and _takes_parts(_hit.block.type):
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
		_target = Block.new(_target_anchor + out, part, design.accent, _rotation_for(RCTiers.part_of(part), out))
		if RCTiers.part_of(part) == Part.PILOT:
			_target = Block.new(RCDesign.seat_cell(_target_anchor, out), part, design.accent)
		_target_reason = design.why_not(_target, _target_anchor)
		_target_blocked_by = design.blocked_by
		telling = _target_reason if design.worth_saying else ""
		if not _target_reason and left_of(part) < 1:
			_target_reason = "None left"
		if not _target_reason:
			reflected = _mirror_target()
	elif active and design.blocks.is_empty(): # nothing to aim at: the seat goes where it starts
		_target = Block.new(RCGrid.PILOT_CELL, part, design.accent)
		_target_reason = design.why_not(_target, RCGrid.PILOT_CELL)
		_target_blocked_by = []
	_show_ghost(_ghost, _target, _bad if _target_reason else _ok)
	_show_ghost(_mirror_ghost, reflected, _mirrored)
	_show_steps(reflected)
	if _shapes and _shapes.visible:
		_shapes.show_held(design, null if bare else _target, null if bare else reflected)
		_ghost.hide() # they shine too brightly to see where it would go through something
		_mirror_ghost.hide()
	_hud.reason.text = telling
	_hud.crosshair.blocked = _target_reason != "" or in_reach and not _takes_parts(_hit.block.type) # an X is enough to say nothing goes on a gun

## Where legs step, while placing one, to see how it fits in beside the others. And which way a thruster will push.
func _show_steps(reflected: Block) -> void:
	var places: Array[Transform3D] = []
	if _target and _target.type == Part.LEG and RCGrid.rotation_up(_target.rot).z == 0:
		_steps.mesh = RCMotion.of(_target.kind, 0.0)
		places.append(RCGrid.model_transform(_target))
		if reflected:
			places.append(RCGrid.model_transform(reflected))
		for block: Block in design.blocks.values():
			if block.type == Part.LEG and RCGrid.rotation_up(block.rot) == RCGrid.rotation_up(_target.rot) and block.cell.distance_squared_to(_target.cell) <= 100:
				places.append(RCGrid.model_transform(block))
	elif _target and RCGrid.is_thruster(_target.type):
		_steps.mesh = RCMotion.of(_target.kind, 0.0)
		places.append(RCGrid.model_transform(_target))
		if reflected:
			places.append(RCGrid.model_transform(reflected))
	_steps.instance_count = places.size()
	for i in places.size():
		_steps.set_instance_transform(i, places[i])

## The other half of what a click would place, or null if there's none or it doesn't fit.
func _mirror_target() -> Block:
	if not mirror or _target.type == Part.PILOT or left_of(part) < 2:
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
	if _target_reason: # the crosshair's an X already
		_gun.play("deny")
		_hud.deny()
		if left_of(part) < 1:
			_gun.flip()
			_hud.say("None left. Print more in the Forge")
		return
	var other := _mirror_target()
	var kind := _target.kind
	_remember()
	design.move(Vector3i(0, 0, design.rise_for(_target)))
	design.add(_target)
	if other:
		design.add(other)
		_shimmer(other, false)
	_shimmer(_target, false)
	_gun.fire(_place_of(_target), false)
	_hud.crosshair.kick()
	_edited()
	if part == kind and left_of(kind) < 1: # that was the last one
		_gun.flip()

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

# --- For the tutorial: one part comes off, and only that can go back on ---

## Whether there's one of those on it that could be put back on. They may not have as many as are on it.
func can_take_off(type: int) -> bool:
	return design.blocks.values().any(func(block: Block) -> bool: return block.type == type and left_of(block.kind) + 1 + mini(RCStash.many(block.kind) - _fitted.get(block.kind, 0), 0) > 0)

## Takes the nearest one off. The robot's only saved once it's back on, so nothing's missing if the game's closed before that. False if there's none.
func take_off(type: int) -> bool:
	put_back()
	if not can_take_off(type):
		return false
	keep()
	for block: Block in design.blocks.values():
		if block.type == type and (not wanted or _place_of(block).distance_to(_camera.global_position) < _place_of(wanted).distance_to(_camera.global_position)):
			wanted = block
	turns = 0
	design.remove(wanted.cell)
	_shimmer(wanted, true)
	_edited()
	_save_in = -1.0
	_wanting.no_depth_test = true # it may be round the far side
	_hologram = _make_ghost()
	_show_ghost(_hologram, wanted, _wanting)
	_hologram.get_child(3).hide()
	return true

## Puts it back on for them, if it's still off.
func put_back() -> void:
	if wanted:
		design.add(wanted)
		_want_none()
		_rebuild()
		_hud.refresh()

func _want_none() -> void:
	wanted = null
	if _hologram:
		_hologram.queue_free()
		_hologram = null

## They've clicked: puts it on if that's where they're looking.
func place_wanted() -> bool:
	if _dirty:
		_aim()
	if not wanted or not _target or _target_reason or _target.kind != wanted.kind or _target.cell != wanted.cell or RCGrid.rotation_up(_target.rot) != RCGrid.rotation_up(wanted.rot):
		_gun.play("deny")
		_hud.deny()
		return false
	_target = wanted # turned just as it was
	_want_none()
	var both := mirror
	mirror = false
	_place()
	mirror = both
	_undo.pop_back() # there's nothing to undo
	return true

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
		_hold_seat(block.kind)
		_hud.say("Now put the pilot seat somewhere else")
	elif mirror:
		var other: Block = design.blocks.get(RCGrid.mirror_cell(block.cell))
		if other and other.type == block.type:
			design.remove(other.cell)
			_shimmer(other, true)
	_edited()

func _hold_seat(kind: int) -> void:
	if RCTiers.part_of(part) != Part.PILOT:
		_part_before = part
	part = kind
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
			part = _hit.block.kind
			turns = _hit.block.rot % 4
			if _hit.block.type == Part.PLATE:
				left = RCElectroplate.is_left(_hit.block.rot)
		_changed_selection()

func _keep_sliding(delta: float) -> void:
	var way := Vector2i.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not bare and not locked and not _camera.held and not RCKeys.chording():
		for one: String in SLIDES:
			if RCKeys.held(one):
				way += SLIDES[one]
	if not way:
		return
	_slide_in -= delta
	if _slide_in <= 0.0:
		_slide_in = maxf(_slide_in + SLIDE_REPEAT, 0.0)
		_slide(way)

## Moves the robot a cell across the bay. Returns whether it could.
func _slide(way: Vector2i) -> bool:
	var before := design.to_data() if not _slid else []
	var went := false
	for by: Vector3i in [Vector3i(way.x, 0, 0), Vector3i(0, way.y, 0)]: # one at a time, so it slides along an edge
		if by and design.move(by):
			went = true
	if went:
		if not _slid:
			_slid = true
			_remember(before)
			_redo.clear()
			_hud.refresh()
		_save_in = 1.0
	return went

## Back to the middle of the bay.
func _centre() -> void:
	var by := design.to_middle()
	if not by:
		_hud.say("It's in the middle already")
		return
	var before := design.to_data()
	if design.move(by):
		_remember(before)
		_redo.clear()
		_save_in = 1.0

func _raise(by: int) -> void:
	_remember()
	if design.move(Vector3i(0, 0, by)):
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
		_hud.say(RCKeys.fill("Robot deleted ({undo} brings it back)"))

func _remember(was := design.to_data()) -> void:
	_undo.append(was)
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
	_hud.say(RCKeys.fill("Test robot ({test_robot}: back to yours)") if _testing else RCGarage.name_of(RCGarage.current()))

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

## What's in the garage was changed by something else (build/account.gd), and the one that's out may not be what it was.
func was_swapped() -> void:
	_save_in = -1.0
	_testing = false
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
	_want_none()
	_undo.clear()
	_redo.clear()
	design.accent = 0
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
	if RCPlayer.is_nobody(): # nothing at all on the pad, not even a seat
		design.remove(RCGrid.PILOT_CELL)
		return
	_read_robot()
	if not design.seat:
		_hold_seat(Part.PILOT)

func _read_robot() -> void:
	var from := _file
	if _testing and not FileAccess.file_exists(from):
		from = TEST_ROBOT
	if not FileAccess.file_exists(from):
		design.lift = START_LIFT
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(from))
	if data is Dictionary and data.get("parts") is Array:
		design.from_data(data.parts)
		var lost: int = data.parts.filter(func(d: Variant) -> bool: return not RCDesign.is_place(d)).size() - design.blocks.size()
		if lost > 0: # the rules changed since it was saved: keep it as it was too
			var kept := "%s_before_%s.json" % [_file.get_basename(), Time.get_datetime_string_from_system().replace(":", "-")]
			DirAccess.copy_absolute(from, kept)
			_save_in = 1.0
			_hud.say.call_deferred("%d parts no longer fit and were left out. Your old robot is kept as %s" % [lost, kept.get_file()])
	else:
		DirAccess.copy_absolute(from, _file + ".bad")
		push_warning("The saved robot couldn't be read; kept a copy as %s.bad" % _file)
