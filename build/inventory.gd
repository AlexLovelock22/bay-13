class_name RCInventory
extends Control
## The parts you can build with, on the whole screen under the bar along the top. Q opens and closes it; clicking a part takes it and goes back to building.

const OUT := 0.14 ## Seconds for its pieces to slide off.
const LIGHT := 0.62 # how bright the bay is behind it
const DIM := 0.2 # and for a moment between this and the Forge
const Part = RCGrid.Part
const ROD := "Very light, and only its two ends take other parts. Look anywhere along it to build on from its free end. Easy to break, and whatever it alone was holding falls off."
const THRUSTER := "Pushes the way it points, so turn it before you place it ({turn}). Forward ones fire on {ahead}, backward ones on {back}, upward ones on {higher}. One off to a side turns the robot, and helps it steer. Heavy robots need more of them."
const ABOUT := {
	Part.PILOT: "Where you sit. Every robot needs one, and everything has to connect to it. Goes on top of a block, or on the front of one.",
	Part.CUBE: "The basic building block. Everything else fixes to its faces.",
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
signal deleted # the whole robot, once they've said they're sure
signal closed

static var _icons := {} # kind -> its picture. Tiers that look the same share one

var _shelf: RCPartShelf
var _panel := MarginContainer.new() # everything but what's behind it
var _shade := ColorRect.new()
var _delete: Button
var _sure := RCConfirm.new() # before deleting the robot
var _parts := 0
var _only_asking := false # the Delete key asks without the inventory
var _view := RCTurntable.new()
var _side := Housing.new() # the part being looked at
var _foot := HBoxContainer.new()
var _chip := Chip.new()
var _name := RCUi.text(32, Color.WHITE, 700)
var _about := _text(16, QUIET)
var _bars: Array[RCGauge] = []
var _amounts: Array[Label] = []
var _amounts_shown: Array[float] = [0.0, 0.0, 0.0]
var _budget := RCGauge.new(60, 16.0)
var _rank := RCUi.text(18, Color.WHITE, 600)
var _budget_text := RCUi.text(17, Color.WHITE, 600)
var _held := Part.CUBE # a kind, as are these
var _shown := -1 # the part that's being described
var _back_in := -1.0 # seconds till it goes back to the one in hand
var _armed := -1
var _seated := false
var _endless := false
var _counts := {} # part -> how many are on the robot
var _cpu := 0
var _open := false
var follows := false ## It's opening in place of the Forge or the like, so what's behind it is out of focus already.
var _gone := false # its pieces have slid off already, before it closes
var _reading: Tween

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
		var paint := RCTiers.PAINT[RCTiers.tier_of(kind) - 1]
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
		var type := RCTiers.part_of(part)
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
		for point in node.mesh.create_convex_shape().points: # only its outermost ones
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
	for edge: Array in [["top", 106], ["left", 0], ["right", 0], ["bottom", 0]]:
		_panel.add_theme_constant_override("margin_" + edge[0], edge[1])
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_panel.add_child(rows)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	rows.add_child(body)
	_shelf = RCPartShelf.new(icon)
	_shelf.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(_shelf)
	_shelf.picked.connect(func(kind: int) -> void: picked.emit(kind))
	_shelf.looked.connect(func(kind: int) -> void:
		_back_in = -1.0
		_describe(kind))
	_shelf.looked_away.connect(func() -> void: _back_in = 0.25)

	# What's being looked at.
	body.add_child(_side)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 11)
	_side.add_child(side)
	_view.custom_minimum_size = RCTurntable.SHAPE * 1.25
	side.add_child(_view)
	var titled := HBoxContainer.new()
	titled.add_theme_constant_override("separation", 14)
	side.add_child(titled)
	titled.add_child(_chip)
	titled.add_child(_name)
	_about.custom_minimum_size = Vector2(_view.custom_minimum_size.x, 100)
	_about.size_flags_vertical = SIZE_EXPAND_FILL
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING # or words jump lines as they're written
	side.add_child(_about)
	for stat: Array in [["CPU", RCGrid.CPU, RCUi.AMBER], ["HEALTH", RCGrid.HEALTH, RCUi.CYAN], ["WEIGHT", RCGrid.MASS, RCUi.ARMOUR]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		side.add_child(row)
		var named := RCUi.text(15, QUIET, 600)
		named.text = stat[0]
		named.custom_minimum_size.x = 66
		row.add_child(named)
		var bar := RCGauge.new(20)
		bar.color = stat[2]
		bar.most = stat[1].values().max() * (RCTiers.strength(RCTiers.kind(0, RCTiers.COUNT)) if stat[0] == "HEALTH" else 1.0)
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(bar)
		var amount := RCUi.text(18, Color.WHITE, 600)
		amount.custom_minimum_size.x = 72
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(amount)
		_bars.append(bar)
		_amounts.append(amount)

	var ranked := HBoxContainer.new()
	side.add_child(ranked)
	var ranking := RCUi.text(15, QUIET, 600)
	ranking.text = "ROBO RANKING"
	ranking.size_flags_horizontal = SIZE_EXPAND_FILL
	ranked.add_child(ranking)
	ranked.add_child(_rank)

	# The robot's CPU, and what this part would add to it.
	rows.add_child(_foot)
	_foot.custom_minimum_size.y = Foot.TALL
	_foot.add_theme_constant_override("separation", 6)
	var back := _foot_button("Back to building", func() -> void: closed.emit())
	RCSettings._paint(back, false)
	var housing := Foot.new()
	housing.size_flags_horizontal = SIZE_EXPAND_FILL
	_foot.add_child(housing)
	_delete = _foot_button("Delete robot", ask_delete.bind(false))
	RCConfirm.redden(_delete, 0.45)
	var budget := HBoxContainer.new()
	budget.add_theme_constant_override("separation", 16)
	housing.add_child(budget)
	var label := RCUi.text(17, QUIET, 600)
	label.text = "ROBOT CPU"
	budget.add_child(label)
	_budget.size_flags_horizontal = SIZE_EXPAND_FILL
	budget.add_child(_budget)
	_budget_text.custom_minimum_size.x = 210
	_budget_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	budget.add_child(_budget_text)

	add_child(_sure)
	_panel.resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)
	_centre()

func _process(delta: float) -> void:
	if _back_in >= 0.0:
		_back_in -= delta
		if _back_in < 0.0 and _open:
			_describe(_held)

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

# All of the screen, clear of BATTLE and the money along the top. What's on it is the same share of the screen at any resolution.
func _centre() -> void:
	var view := get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0) # as the bar goes by
	_panel.scale = Vector2.ONE * by
	_panel.size = view / by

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
	_budget.empty()
	_budget.value = _cpu
	for bar in _bars:
		bar.empty()
	_shown = -1
	_back_in = -1.0
	_sure.hide()
	_delete.disabled = design.is_bare()
	_delete.modulate.a = 0.35 if _delete.disabled else 1.0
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
		tile.disabled = tile.locked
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

# Each piece comes in from its own edge of the screen, as home's do, and goes back to it.
func _pieces() -> Array:
	return [[_shelf._rail, Vector2(-240, 0)], [_shelf._scroll, Vector2(0, 46)], [_side, Vector2(660, 0)], [_foot, Vector2(0, 110)]]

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

func _foot_button(named: String, pressed: Callable) -> Button:
	var edge := MarginContainer.new() # clear of the edge of the screen
	for side: Array in [["left", 18], ["right", 18], ["top", 8], ["bottom", 14]]:
		edge.add_theme_constant_override("margin_" + side[0], side[1])
	_foot.add_child(edge)
	var button := RCSettings._button(edge, named, pressed)
	button.custom_minimum_size.x = 156
	return button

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
	_view.show_part(part, true)
	_name.text = RCGrid.NAMES[RCTiers.part_of(part)].to_upper()
	_chip.tier = RCTiers.tier_of(part)
	_chip.queue_redraw()
	_view.tint = RCTiers.colour(RCTiers.tier_of(part))
	_about.text = about(part)
	_rank.text = "+" + RCTiers.says_rank(RCTiers.rank(part))
	_rank.add_theme_color_override("font_color", RCTiers.colour(RCTiers.tier_of(part)).lightened(0.2))
	if RCTiers.part_of(part) == Part.PILOT and _seated:
		_about.text = RCKeys.fill("This robot has its pilot seat. Take the seat off with {remove}, then put it somewhere else.")
	elif _left(part) == 0 and not RCStash.is_known(part) and RCStash.is_endless(part):
		_about.text = "Unlock its blueprint first. After that there's no end to them."
	elif not _endless and not RCStash.many(part):
		_about.text = "You have its blueprint, but none to build with. Print some in the Forge." if RCStash.is_known(part) else "Unlock its blueprint first, then print some in the Forge."
	elif not _left(part):
		_about.text = "All %d of yours are on this robot. Print more in the Forge." % RCStash.many(part)
	elif _locked(part):
		_about.text = "Robots carry one kind of gun. Remove this robot's %ss to use these." % RCGrid.NAMES[_armed]
	elif RCTiers.part_of(part) == Part.LEG:
		_about.text += " Carries %d kg." % RCGrid.LEG_CARRY
	_about.add_theme_color_override("font_color", RCUi.AMBER if _locked(part) else QUIET)
	_budget.extra = 0.0 if _locked(part) else float(RCTiers.cpu(part))
	_budget.most = RCLevels.budget()
	_budget_text.text = "%d / %d" % [_cpu, RCLevels.budget()] + ("   +%d" % _budget.extra if _budget.extra else "")
	# The words write themselves out and the numbers run up.
	if _reading:
		_reading.kill()
	_reading = create_tween().set_parallel()
	_name.visible_ratio = 0.0
	_about.visible_ratio = 0.0
	_reading.tween_property(_name, "visible_ratio", 1.0, 0.16)
	_reading.tween_property(_about, "visible_ratio", 1.0, 0.35).set_delay(0.05)
	var worth: Array[float] = [RCTiers.cpu(part), RCTiers.health(part), RCTiers.mass(part)]
	for i in 3:
		_bars[i].value = worth[i]
		_reading.tween_method(_count.bind(i), _amounts_shown[i], worth[i], 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _count(now: float, which: int) -> void:
	_amounts_shown[which] = now
	_amounts[which].text = "%d%s" % [roundi(now), " kg" if which == 2 else ""]

## A piece of the bay's equipment that's come out of the right of the screen, with its corners cut off.
class Housing extends PanelContainer:
	const CUT := 34.0

	func _init() -> void:
		var room := StyleBoxEmpty.new()
		room.content_margin_left = 26
		room.content_margin_right = 24
		room.content_margin_top = 24
		room.content_margin_bottom = 20
		add_theme_stylebox_override("panel", room)
		size_flags_vertical = SIZE_FILL

	func _draw() -> void:
		RCUi.metal(self, PackedVector2Array([Vector2(CUT, 0), Vector2(size.x + 4, 0), Vector2(size.x + 4, size.y), Vector2(CUT, size.y), Vector2(0, size.y - CUT), Vector2(0, CUT)]), RCUi.FRAME.lightened(0.11), RCUi.FRAME.darkened(0.25))
		RCUi.hazard(self, Rect2(CUT + 8, 9, 96, 5), 0.0, RCUi.HAZARD.darkened(0.15))
		for at: Vector2 in [Vector2(size.x - 14, 12), Vector2(size.x - 14, size.y - 12), Vector2(CUT + 2, size.y - 11)]:
			RCUi.bolt(self, at, 3.5)

## The bar along the top, the other way up: it stands on the bottom of the screen.
class Foot extends PanelContainer:
	const TALL := 60.0

	func _init() -> void:
		var room := StyleBoxEmpty.new()
		room.content_margin_left = TALL + 16.0
		room.content_margin_right = TALL + 16.0
		room.content_margin_top = 4
		add_theme_stylebox_override("panel", room)

	func _draw() -> void:
		RCUi.metal(self, PackedVector2Array([Vector2(size.y, 0), Vector2(size.x - size.y, 0), Vector2(size.x, size.y), Vector2(0, size.y)]))
		draw_line(Vector2(size.y + 6, 0), Vector2(size.x - size.y - 6, 0), Color(RCUi.CYAN, 0.25), 6.0, true)
		draw_line(Vector2(size.y + 6, 0), Vector2(size.x - size.y - 6, 0), RCUi.CYAN.lightened(0.2), 2.0, true)

## Which tier it is, in its colour.
class Chip extends Control:
	var tier := 1

	func _init() -> void:
		custom_minimum_size = Vector2(66, 32)
		size_flags_vertical = SIZE_SHRINK_CENTER

	func _draw() -> void:
		var paint := RCTiers.colour(tier)
		draw_polygon(PackedVector2Array([Vector2(12, 0), Vector2(size.x, 0), Vector2(size.x - 12, size.y), Vector2(0, size.y)]), RCTopBar._shade(paint.lightened(0.2), paint.darkened(0.18)))
		draw_string(RCUi.spaced(700), Vector2(0, 23), "T%d" % tier, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, RCUi.INK)
