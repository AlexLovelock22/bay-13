class_name RCInventory
extends Control
## The parts you can build with, on the whole screen beside the rail down the left (build/side_rail.gd). Q opens and closes it; clicking a part takes it and
## goes back to building. Clicking one they can't use yet goes to where they can get it.

const OUT := 0.14 ## Seconds for its pieces to slide off.
const LIGHT := 0.62 # how bright the bay is behind it
const DIM := 0.2 # and for a moment between this and the Forge
const Part = RCGrid.Part
const ROD := "Very light, and only its two ends take other parts. Look anywhere along it to build on from its free end. Easy to break, and whatever it alone was holding falls off."
const THRUSTER := "Pushes the way it points, so turn it before you place it ({turn}). Forward ones fire on {ahead}, backward ones on {back}, upward ones on {higher}. One off to a side turns the robot, and helps it steer. Heavy robots need more of them."
const ABOUT := {
	Part.PILOT: "Where you sit. Every robot needs one, and everything has to connect to it. Goes on top of a block, or on the front of one.",
	Part.LIGHT: "What every robot starts from. It costs nothing and never runs out, but one shot goes straight through it.",
	Part.LIGHT_WEDGE: "A light sloped block. Nothing fixes to the slope.",
	Part.LIGHT_CORNER: "A light corner piece that finishes where two slopes meet.",
	Part.LIGHT_INNER: "A light cube with one corner cut off, for inside corners.",
	Part.CUBE: "An armoured block, nearly three times as tough as light chassis even in tier 1. Everything else fixes to its faces.",
	Part.WEDGE: "A sloped block. Nothing fixes to the slope.",
	Part.CORNER: "A corner piece that finishes where two slopes meet.",
	Part.INNER_CORNER: "A cube with one corner cut off, for inside corners.",
	Part.PLATE: "Armour that covers a lot of robot for one part. Most of its health is a shield, which charges up by itself in 20 seconds once it's been left alone for 3. It stops any shot dead, however hard, but with it down one more breaks the plate. It stands on its mount a block up, so blocks fit under it and wedges under its slope. {turn} turns it, and {other_hand} swaps between the left one and the right one.",
	Part.ROD_2: "Two blocks long. " + ROD,
	Part.ROD_3: "Three blocks long. " + ROD,
	Part.ROD_4: "Four blocks long. " + ROD,
	Part.ROD_ELBOW: "Curves through a full 90 degrees, three blocks each way. Turn it with {turn} before you place it. " + ROD,
	Part.WHEEL: "Fixes to the left or right side of a block. Front wheels steer, back ones help.",
	Part.HOVER: "Fixes to the side of a block and holds the robot off the ground. {^higher} and {lower_down} change the height.",
	Part.LEG: "Fixes to the side of a block and stands two or three cells below it. Walks over rough ground, faster the longer it keeps going. {^higher} jumps, {lower_down} crouches.",
	Part.THRUSTER: "The big one: 5 cells by 3 by 3. " + THRUSTER,
	Part.MINI_THRUSTER: THRUSTER,
	Part.LASER: "Hits at once, hurting the part it hits most and those round it a little, and swivels as fast as you can aim. Up to six take turns, so more of them fire faster. Low tiers fire quickest; high ones hit harder. Hold {second} to zoom.",
	Part.PLASMA: "Lobs shells that explode. Up to six fire together, then take 4 seconds to reload. Medium swivel speed. Hold {second} to zoom.",
	Part.RAIL: "A sniper's gun: one click, one shot, punching deep into a small spot. Each holds one shot, up to six in all. {^reload} reloads the lot in 15 seconds. Swivels slowly; hold {second} to zoom.",
	Part.NANO: "Heals other robots, and grows back the parts they've lost. Up to six beams at once. {^fire} puts them all on one ally; {second} shares them between every hurt ally in range. {^fire} also burns enemies, more slowly than it heals.",
	Part.TESLA: "A secondary weapon for ramming: it goes on any robot, whatever guns that has. It's always live: whatever an enemy has inside its arcs is bitten twice a second, however fast you're going, and the shock surges on through the parts round it. Fixes flat to a block and points straight out from it; {turn} stands it upright. Up to six work at once.",
}
const ACCENT := RCUi.CYAN
const QUIET := Color(0.70, 0.74, 0.77)
const ICON := 256

signal picked(part: int)
signal wanted(page: String, part: int) ## They clicked one they'd have to unlock or print first: where that is, and which.
signal deleted # the whole robot, once they've said they're sure
signal closed

static var _icons := {} # kind -> its picture. Tiers that look the same share one

var _shelf: RCLockers
var _panel := Control.new() # everything but what's behind it
var _shade := ColorRect.new()
var _dark := Control.new() # over that, behind the lockers
var _sure := RCConfirm.new() # before deleting the robot
var _parts := 0
var _only_asking := false # the Delete key asks without the inventory
var _side := RCPartSheet.new() # the part being looked at
var _foot := Budget.new()
var _held := Part.LIGHT # a kind, as are these
var _shown := -1 # the part that's being described
var _back_in := -1.0 # seconds till it goes back to the one in hand
var _armed := -1
var _seated := false
var _endless := false
static var _outlines := {} # a part's mesh -> its outermost points, for the ones that are known
var _counts := {} # part -> how many are on the robot
var _cpu := 0
var _open := false
var follows := false ## It's opening in place of the Forge or the like, so what's behind it is out of focus already.
var _gone := false # its pieces have slid off already, before it closes

static func _text(size_: int, color: Color) -> Label:
	return RCUi.text(size_, color)

static func _box(back: Color, border := Color.TRANSPARENT, margin := 10) -> StyleBoxFlat:
	return RCUi.box(back, border, margin)

## What a part's for, and how that tier of it is better.
static func about(kind: int) -> String:
	return RCTiers.better(kind) + RCKeys.fill(ABOUT[RCTiers.part_of(kind)])

## Paints a model that's by itself: blocks and rods are their tier's colour. The rest are left white, as they could be any robot's.
static func tint(node: MeshInstance3D, kind: int) -> void:
	if not RCGrid.takes_accent(RCTiers.part_of(kind)):
		var paint := RCTiers.paint(kind)
		node.set_instance_shader_parameter("tint", Vector3(paint.r, paint.g, paint.b))

## Puts a part's models in there, and says how much room they take.
static func pieces(part: int, into: Node3D) -> AABB:
	var bounds := AABB()
	for model: String in RCTiers.pieces(part):
		var node := MeshInstance3D.new()
		node.mesh = RCModels.meshes[model]
		node.position = RCModels.rest(part, model)
		tint(node, part)
		into.add_child(node)
		var box := AABB(node.mesh.get_aabb().position + node.position, node.mesh.get_aabb().size)
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	return bounds

## A picture of a part, taken once by a little studio of its own.
func icon(kind: int) -> Texture2D:
	var part := RCTiers.shape(kind) if RCGrid.takes_accent(RCTiers.part_of(kind)) else kind # blocks and rods are their tier's colour
	if not _icons.has(part):
		var models := Node3D.new()
		var bounds := pieces(part, models)
		var from := Vector3(-0.75, 0.6, 1.0).normalized()
		var type := RCTiers.body(part)
		if type == Part.WHEEL:
			from = Vector3(-1.0, 0.4, 0.7).normalized()
		elif type == Part.LEG or RCGrid.is_rod(type):
			from = Vector3(-1.0, 0.35, 0.45).normalized()
		var room := studio(Vector2i(ICON, ICON), bounds, from, 2.3 if RCGrid.is_structural(type) or RCGrid.is_rod(type) else 1.65)
		fit(room.get_child(-1), models)
		room.add_child(models)
		add_child(room)
		_icons[part] = ImageTexture.new()
		take(room, _icons[part])
	return _icons[part]

## Takes them all, a few to a frame, while the curtain's up: taking them as a menu opens makes it stutter.
func take_pictures() -> void:
	var kinds: Array = _shelf.tiles.keys()
	var meshes := []
	for kind: int in kinds:
		for model: String in RCTiers.pieces(kind):
			if not meshes.has(RCModels.meshes[model]) and not _outlines.has(RCModels.meshes[model]):
				meshes.append(RCModels.meshes[model])
	var found := []
	found.resize(meshes.size())
	# Nearly all the time pictures take is this, so the processor's cores share it. On threads of its own, not WorkerThreadPool's: reading a mesh
	# waits for the thread that draws, which can be waiting for one of those.
	var threads: Array[Thread] = []
	var many := clampi(OS.get_processor_count() - 2, 1, 8)
	for first in many:
		threads.append(Thread.new())
		threads[-1].start(func() -> void:
			for i in range(first, meshes.size(), many):
				found[i] = (meshes[i] as Mesh).create_convex_shape().points)
	for thread in threads:
		while thread.is_alive(): # with frames in between, as if drawing hasn't a thread of its own it's this one that has to answer
			await get_tree().process_frame
		thread.wait_to_finish()
	for i in meshes.size():
		_outlines[meshes[i]] = found[i]
	for i in kinds.size():
		_shelf.tiles[kinds[i]].show_picture(icon(kinds[i]))
		if i % 8 == 7:
			await get_tree().process_frame
	await get_tree().process_frame

## Somewhere to take a picture of whatever's put in it: lamps and a camera, looking from that way and this many times its size off.
static func studio(size_: Vector2i, bounds: AABB, from: Vector3, away: float) -> SubViewport:
	var made := SubViewport.new()
	made.size = size_
	made.own_world_3d = true
	made.transparent_bg = true
	made.msaa_3d = Viewport.MSAA_4X
	made.render_target_update_mode = SubViewport.UPDATE_ONCE
	for light: Array in [[Vector3(-50, -15, 0), 0.75, Color(1, 0.96, 0.9)], [Vector3(-10, 110, 0), 0.35, Color(0.6, 0.78, 1)]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = light[0]
		lamp.light_energy = light[1]
		lamp.light_color = light[2]
		made.add_child(lamp)
	var camera := Camera3D.new()
	camera.fov = 24
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color(0.6, 0.7, 0.9)
	camera.environment.ambient_light_energy = 0.22
	camera.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	camera.look_at_from_position(bounds.get_center() + from.normalized() * bounds.size.length() * away, bounds.get_center())
	made.add_child(camera)
	return made

## Moves the camera so all of a part's in the picture, and in the middle of it. What's nearest looks biggest, so the middle of its box isn't enough to go by.
static func fit(camera: Camera3D, models: Node3D) -> void:
	var points := PackedVector3Array()
	for node: MeshInstance3D in models.get_children():
		for point: Vector3 in _outlines[node.mesh] if _outlines.has(node.mesh) else node.mesh.create_convex_shape().points: # only its outermost ones
			points.append(node.position + point)
	var most := tan(deg_to_rad(camera.fov / 2.0)) * 0.94
	for turn in 3: # moving it changes what looks biggest, a little
		var seen := Rect2()
		var away := 0.0
		for i in points.size():
			var at := points[i] * camera.transform # as the camera sees it
			var spot := Vector2(at.x, at.y) / -at.z
			seen = seen.expand(spot) if i else Rect2(spot, Vector2.ZERO)
			away -= at.z / points.size()
		var middle := seen.get_center()
		var back := maxf(maxf(seen.size.x, seen.size.y) / 2.0 / most - 1.0, 0.0)
		camera.position += camera.basis * Vector3(middle.x, middle.y, back) * away

## Takes it, once it's been drawn, and clears up.
static func take(studio: SubViewport, into: ImageTexture) -> void:
	for i in 2: # by the second, the frame it's in has been sent off to be drawn, and asking for the picture waits for that
		await studio.get_tree().process_frame
	var image := studio.get_texture().get_image()
	if image:
		into.set_image(image)
	studio.queue_free()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	_shade.material = ShaderMaterial.new()
	_shade.material.shader = preload("res://build/backdrop.gdshader")
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_dark.mouse_filter = MOUSE_FILTER_IGNORE
	_dark.draw.connect(draw_dark.bind(_dark))
	_shade.add_child(_dark)
	_dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_shelf = RCLockers.new(icon)
	for piece: Control in [_shelf, _side, _foot]:
		_panel.add_child(piece)
	_shelf.picked.connect(_click)
	_shelf.looked.connect(func(kind: int) -> void:
		_back_in = -1.0
		_describe(kind))
	_shelf.looked_away.connect(func() -> void: _back_in = 0.25)

	_foot.empty.pressed.connect(ask_delete.bind(false))
	add_child(_sure)
	get_viewport().size_changed.connect(_centre)
	_centre()

## Behind the lockers, for the Forge as well.
static func draw_dark(on: Control) -> void:
	var all := on.size
	for part: Array in [[0.0, 0.55, 0.85, 0.63], [0.55, 0.8, 0.63, 0.0]]:
		var from := Color(0.047, 0.059, 0.071, part[2])
		var to := Color(from, part[3])
		on.draw_polygon(PackedVector2Array([Vector2(all.x * part[0], 0), Vector2(all.x * part[1], 0), Vector2(all.x * part[1], all.y), Vector2(all.x * part[0], all.y)]), PackedColorArray([from, to, to, from]))

func _process(delta: float) -> void:
	if _back_in >= 0.0:
		_back_in -= delta
		if _back_in < 0.0 and _open:
			_describe(_held)

# Takes it, or goes to where they can get one.
func _click(kind: int) -> void:
	if not _locked(kind):
		picked.emit(kind)
	elif _get_from(kind):
		wanted.emit(_get_from(kind), kind)
	else:
		RCUi.shake(_shelf.tiles[kind], 5.0)

## Where they'd get one they haven't got: "blueprints", "forge", or nowhere if that isn't what's stopping them.
func _get_from(kind: int) -> String:
	return "" if _left(kind) else "forge" if RCStash.is_known(kind) else "blueprints"

## What clicking it does, for a controller's hints.
func does(kind: int) -> String:
	return "Pick" if not _locked(kind) else { blueprints = "Unlock it", forge = "Print more" }.get(_get_from(kind), "")

## Asks whether to delete the robot, in place of the inventory. Alone if it's all they opened it for.
func ask_delete(alone: bool) -> void:
	_only_asking = alone
	_panel.hide()
	_see_robot(true)
	_sure.ask("Delete the whole robot?", "%s will go. Only the pilot seat stays, ready for a new robot.\nIf you change your mind, %s brings it back." % ["1 part" if _parts == 1 else "All %d parts" % _parts, RCKeys.says("undo")],
		func() -> void: deleted.emit(), func() -> void:
			if _only_asking:
				closed.emit()
			else:
				_panel.show()
				_see_robot(false)
				_arrive())

# All of the screen but the rail. What's on it is the same share of the screen at any resolution.
func _centre() -> void:
	var view := get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0) # as the rail goes by
	var all := view / by
	var wide := all.x - RCSideRail.WIDE - RCPartSheet.WIDE - 34.0
	_panel.scale = Vector2.ONE * by
	_panel.size = all
	_shelf.position = Vector2(RCSideRail.WIDE, 0)
	_shelf.size = Vector2(wide, all.y - Budget.TALL)
	_side.position = Vector2(all.x - RCPartSheet.WIDE, 0)
	_side.size = Vector2(RCPartSheet.WIDE, all.y)
	_foot.position = Vector2(RCSideRail.WIDE, all.y - Budget.TALL)
	_foot.size = Vector2(wide, Budget.TALL)

## Not the same as being visible: it takes a moment to go once it's closed.
func is_open() -> bool:
	return _open

## Whether it's asking if they're sure, which has to be answered first.
func is_asking() -> bool:
	return _open and _sure.visible

## `endless` is for the test robot, which isn't short of anything.
func open(held: int, design: RCDesign, endless := false) -> void:
	_endless = endless
	_open = true
	_held = held
	_armed = -1 if RCDesign.MIX_WEAPONS else design.gun_type()
	_seated = design.seat != null
	_cpu = design.cpu
	_counts = {}
	for block: RCGrid.Block in design.blocks.values():
		_counts[block.kind] = _counts.get(block.kind, 0) + 1
	_set_tiles()
	_shelf.show_part(held)
	_shelf.roll_up(0.12)
	_foot.cpu = _cpu
	_shown = -1
	_back_in = -1.0
	_sure.hide()
	_foot.empty.disabled = design.is_bare()
	_parts = design.blocks.size() - (1 if design.seat else 0)
	mouse_filter = MOUSE_FILTER_STOP
	show()
	_see_robot(false)
	_panel.show()
	_describe(held)
	_centre()
	_arrive()
	_gone = false
	if follows:
		_shade.modulate.a = 1.0
		dim(_shade, DIM, LIGHT, 0.25)
	else:
		_fade(1.0, 0.2)
	follows = false

func _set_tiles() -> void:
	for kind: int in _shelf.tiles:
		var tile: RCPartTile = _shelf.tiles[kind]
		tile.locked = _locked(kind)
		tile.count = _counts.get(kind, 0)
		tile.left = _left(kind)
	_shelf.hold(_held)

func close() -> void:
	if not _open:
		return
	_open = false
	mouse_filter = MOUSE_FILTER_IGNORE
	_sure.hide()
	_fade(0.0, 0.14)
	if _panel.visible and is_visible_in_tree() and not _gone:
		_leave(hide)
	else:
		hide()

func _fade(to: float, seconds: float) -> void:
	RCUi.move(_shade, Tween.TRANS_LINEAR).tween_property(_shade, "modulate:a", to, seconds).from(1.0 - to)

## The bay behind it is out of focus, except while it asks about deleting the robot that's there.
func _see_robot(on: bool) -> void:
	_shade.material.set_shader_parameter("blur", 0.0 if on else 4.0)
	_shade.material.set_shader_parameter("light", 0.5 if on else LIGHT)
	_dark.visible = not on

# Each piece comes in from its own edge of the screen, as home's do, and goes back to it.
func _pieces() -> Array:
	return [[_shelf._rail, Vector2(0, -130)], [_shelf._scroll, Vector2(0, 46)], [_side, Vector2(660, 0)], [_foot, Vector2(0, 110)]]

func _arrive() -> void:
	bring_in(_pieces())

## For the Forge as well: each is a piece, and how far off it starts.
static func bring_in(pieces_: Array) -> void:
	RCSound.menu("open")
	var late := 0.0
	for piece: Array in pieces_:
		RCUi.loosen(piece[0])
		piece[0].offset_transform_position = piece[1]
		piece[0].modulate.a = 0.0
		var coming := RCUi.move(piece[0], Tween.TRANS_CUBIC)
		coming.tween_property(piece[0], "offset_transform_position", Vector2.ZERO, 0.30).set_delay(late)
		coming.tween_property(piece[0], "modulate:a", 1.0, 0.14).set_delay(late)
		late += 0.03

func _leave(then: Callable) -> void:
	send_out(_pieces())
	_foot.get_meta("moving").chain().tween_callback(then)

## And back off again.
static func send_out(pieces_: Array) -> void:
	RCSound.menu("close")
	for piece: Array in pieces_:
		RCUi.loosen(piece[0])
		var going := RCUi.move(piece[0], Tween.TRANS_CUBIC, Tween.EASE_IN)
		going.tween_property(piece[0], "offset_transform_position", piece[1], OUT)
		going.tween_property(piece[0], "modulate:a", 0.0, OUT)

## What's behind goes darker while one of these takes another's place, as the camera isn't in the same place for both.
static func dim(shade: ColorRect, from: float, to: float, seconds: float) -> void:
	RCUi.move(shade, Tween.TRANS_SINE).tween_method(func(light: float) -> void: shade.material.set_shader_parameter("light", light), from, to, seconds)

## The first half of going from here to the Forge or the like. It's still open till that takes over.
func clear_off() -> void:
	_gone = true
	send_out(_pieces())
	dim(_shade, LIGHT, DIM, OUT)

## How many more of it could go on.
func _left(part: int) -> int:
	return maxi(RCStash.many(part) - _counts.get(part, 0), 0) if not (_endless or RCStash.is_endless(part) and RCStash.is_known(part)) else RCStash.MOST

# Robots carry one kind of gun, and one pilot seat, and no more of anything than there are.
func _locked(kind: int) -> bool:
	var part := RCTiers.part_of(kind)
	return not _left(kind) or part == Part.PILOT and _seated or RCGrid.is_weapon(part) and not RCGrid.is_blade(part) and _armed >= 0 and _armed != part

func _describe(part: int) -> void:
	if part == _shown:
		return
	_shown = part
	var says := "No limit"
	var more := ""
	var icon_ := ""
	var text := about(part)
	var left := _left(part)
	var from := _get_from(part)
	if from:
		icon_ = from
		says = "Unlock it first" if from == "blueprints" else "None left. Print more" if not RCStash.many(part) else "All %d are on this robot" % RCStash.many(part)
		if not RCGamepad.used:
			says = "Click to unlock it" if from == "blueprints" else "None left. Click to print more" if not RCStash.many(part) else "All %d are on this robot. Click to print more" % RCStash.many(part)
	elif _locked(part):
		icon_ = "lock"
		if RCTiers.part_of(part) == Part.PILOT:
			says = "One's all it can have"
			text = RCKeys.fill("This robot has its pilot seat. Take the seat off with {remove}, then put it somewhere else.")
		else:
			says = "Robots carry one kind of gun"
			text = "Remove this robot's %ss to use these." % RCGrid.NAMES[_armed]
	else:
		if left < RCStash.MOST:
			says = "%d left" % left
		if _counts.get(part, 0):
			more = "%d on this robot" % _counts[part]
		if RCTiers.part_of(part) == Part.LEG:
			text += " Carries %d kg." % RCGrid.LEG_CARRY[RCTiers.tier_of(part)]
	_side.show_part(part, text, says, more, icon_)
	_foot.extra = 0 if _locked(part) else RCTiers.cpu(part)

## The robot's CPU along the bottom, with what this part would add to it, and the bin that empties the robot.
class Budget extends Control:
	const TALL := 64.0
	const LEAN := 14.0

	var cpu := 0
	var extra := 0
	var empty := Button.new() ## Deletes the robot.
	var _shown := 0.0
	var _time := 0.0
	var _warm := 0.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		empty.focus_mode = FOCUS_NONE
		empty.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		empty.tooltip_text = "Delete robot"
		for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			empty.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		empty.size = Vector2(56, 56)
		add_child(empty)
		resized.connect(func() -> void: empty.position = Vector2(size.x - 84.0, 4))

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			_shown = 0.0
			return
		_time += delta
		_shown = lerpf(_shown, cpu, 1.0 - exp(-11.0 * delta)) if absf(_shown - cpu) > 0.5 else float(cpu)
		_warm = move_toward(_warm, float(empty.is_hovered() and not empty.disabled), delta / 0.12)
		queue_redraw()

	func _draw() -> void:
		var most := RCLevels.budget()
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x - LEAN, 0), size, Vector2(0, TALL)]), Color("191d21"))
		draw_line(Vector2(size.x - LEAN, 0), size, Color("191d21"), 1.5, true)
		var over := cpu + extra > most
		var bold := RCUi.font(650)
		var right := size.x - 104.0
		if extra:
			draw_string(bold, Vector2(right - 60, 41), "+%d" % extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, RCUi.RED if over else RCSideRail.LAMP)
		right -= 74.0
		var under := "/ %d" % most
		var small := RCUi.font(500).get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		draw_string(RCUi.font(500), Vector2(right - small, 40), under, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, RCSideRail.QUIET)
		var long := bold.get_string_size(str(cpu), HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
		draw_string(bold, Vector2(right - small - long - 8, 41), str(cpu), HORIZONTAL_ALIGNMENT_LEFT, -1, 25, RCUi.RED if cpu > most else Color.WHITE)
		RCIcons.draw(self, "cpu", Vector2(64, 32), 26.0, RCSideRail.QUIET)
		var pulse := 0.55 + 0.35 * sin(_time * 4.0)
		RCPartSheet.blocks(self, Rect2(90, 25, right - small - 80.0 - 90.0, 14), 16.0, minf(_shown / most, 1.0), RCUi.RED if cpu > most else Color("8fdcff"), float(extra) / most, Color(RCUi.RED if over else RCSideRail.LAMP, pulse))
		RCIcons.draw(self, "del", empty.position + empty.size / 2.0 + Vector2(0, float(empty.button_pressed)), 27.0, Color(RCSideRail.QUIET, 0.3) if empty.disabled else RCSideRail.QUIET.lerp(RCUi.RED.lightened(0.25), _warm))
