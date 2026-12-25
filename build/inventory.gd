class_name RCInventory
extends Control
## The parts you can build with. Q opens and closes it; clicking a part takes it and goes back to building.

const Part = RCGrid.Part
const SECTIONS := {
	"BLOCKS": [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER, Part.PILOT],
	"AERORODS": [Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW],
	"MOVEMENT": [Part.WHEEL, Part.HOVER, Part.LEG, Part.THRUSTER, Part.MINI_THRUSTER],
	"WEAPONS": [Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA],
}
const ROD := "Very light, and only its two ends take other parts. Look anywhere along it to build on from its free end. Easy to break, and whatever it alone was holding falls off."
const THRUSTER := "Pushes the way it points, so turn it before you place it ({turn}). Forward ones fire on {ahead}, backward ones on {back}, upward ones on {higher}. One off to a side turns the robot, and helps it steer. Heavy robots need more of them."
const ABOUT := {
	Part.PILOT: "Where you sit. Every robot needs one, and everything has to connect to it. Goes on top of a block, or on the front of one.",
	Part.CUBE: "The basic building block. Everything else fixes to its faces.",
	Part.WEDGE: "A sloped block. Nothing fixes to the slope.",
	Part.CORNER: "A corner piece that finishes where two slopes meet.",
	Part.INNER_CORNER: "A cube with one corner cut off, for inside corners.",
	Part.ROD_2: "Two blocks long. " + ROD,
	Part.ROD_3: "Three blocks long. " + ROD,
	Part.ROD_4: "Four blocks long. " + ROD,
	Part.ROD_ELBOW: "Curves through a full 90 degrees, three blocks each way. Turn it with {turn} before you place it. " + ROD,
	Part.WHEEL: "Fixes to the left or right side of a block. Front wheels steer, back ones help.",
	Part.HOVER: "Fixes to the side of a block and holds the robot off the ground. {^higher} and {lower_down} change the height.",
	Part.LEG: "Fixes to the side of a block and stands two cells below it. Walks over rough ground, faster the longer it keeps going. {^higher} jumps, {lower_down} crouches.",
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

var _tiles := {} # part -> RCPartTile
var _headings: Array[Control] = []
var _panel := RCPlate.new()
var _shade := ColorRect.new()
var _delete: Button
var _sure := RCConfirm.new() # before deleting the robot
var _parts := 0
var _only_asking := false # the Delete key asks without the inventory
var _view := RCTurntable.new()
var _name := RCUi.text(30, Color.WHITE, 700)
var _about := _text(16, QUIET)
var _bars: Array[RCGauge] = []
var _amounts: Array[Label] = []
var _amounts_shown: Array[float] = [0.0, 0.0, 0.0]
var _budget := RCGauge.new(60, 16.0)
var _rank := RCUi.text(18, Color.WHITE, 600)
var _budget_text := RCUi.text(17, Color.WHITE, 600)
var _tiers := RCTierRow.new()
var _tier := 1 # the one that's shown
var _held := Part.CUBE # a kind, as are these
var _shown := -1 # the part that's being described
var _back_in := -1.0 # seconds till it goes back to the one in hand
var _armed := -1
var _seated := false
var _endless := false
var _counts := {} # part -> how many are on the robot
var _cpu := 0
var _open := false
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
		room.add_child(models)
		add_child(room)
		_icons[part] = ImageTexture.new()
		take(room, _icons[part])
	return _icons[part]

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

## Takes it, once it's been drawn, and clears up.
static func take(studio: SubViewport, into: ImageTexture) -> void:
	await RenderingServer.frame_post_draw
	var image := studio.get_texture().get_image()
	if image:
		into.set_image(image)
	studio.queue_free()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	_shade.color = Color(0.01, 0.015, 0.02, 0.55)
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 16)
	_panel.add_child(rows)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	rows.add_child(top)
	top.add_child(RCUi.Title.new("INVENTORY"))
	var hint := _text(16, QUIET)
	hint.text = "Click a part to build with it    Q: close"
	top.add_child(hint)
	top.add_child(_tiers)
	_tiers.picked.connect(_show_tier)
	_delete = RCSettings._button(top, "Delete robot", ask_delete.bind(false))
	_delete.custom_minimum_size.x = 130
	RCConfirm.redden(_delete, 0.45)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 34)
	rows.add_child(body)
	var lockers := VBoxContainer.new()
	lockers.add_theme_constant_override("separation", 9)
	body.add_child(lockers)
	for section: String in SECTIONS:
		lockers.add_child(_heading(section))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		lockers.add_child(row)
		for part: int in SECTIONS[section]:
			row.add_child(_tile(part))

	# What's being looked at.
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	body.add_child(side)
	side.add_child(_view)
	side.add_child(_name)
	_about.custom_minimum_size = Vector2(RCTurntable.SHAPE.x, 168)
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
	var budget := HBoxContainer.new()
	budget.add_theme_constant_override("separation", 16)
	rows.add_child(budget)
	var label := RCUi.text(17, QUIET, 600)
	label.text = "ROBOT CPU"
	budget.add_child(label)
	_budget.most = RCGrid.MAX_CPU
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

## A section's name, and a line that runs out from it.
func _heading(named: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := RCUi.text(16, ACCENT, 700)
	label.text = named
	row.add_child(label)
	var line := ColorRect.new()
	line.color = RCUi.EDGE
	line.custom_minimum_size.y = 2
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	line.offset_transform_enabled = true
	line.offset_transform_pivot_ratio = Vector2.ZERO
	row.add_child(line)
	_headings.append(line)
	return row

## Asks whether to delete the robot, in place of the inventory. Alone if it's all they opened it for.
func ask_delete(alone: bool) -> void:
	_only_asking = alone
	_panel.hide()
	_sure.ask("Delete the whole robot?", "%s will go. Only the pilot seat stays, ready for a new robot.\nIf you change your mind, %s brings it back." % ["1 part" if _parts == 1 else "All %d parts" % _parts, RCKeys.says("undo")],
		func() -> void: deleted.emit(), func() -> void:
			if _only_asking:
				closed.emit()
			else:
				_panel.show()
				_panel.arrive())

func _tile(part: int) -> RCPartTile:
	var tile := RCPartTile.new(part, icon(part))
	tile.pressed.connect(func() -> void: picked.emit(tile.part))
	tile.mouse_entered.connect(func() -> void:
		_back_in = -1.0
		_describe(tile.part))
	tile.mouse_exited.connect(func() -> void: _back_in = 0.25)
	_tiles[part] = tile
	return tile

# In the middle, and the same share of the screen at any resolution.
func _centre() -> void:
	var view := get_viewport_rect().size
	_panel.scale = Vector2.ONE * minf(view.y / maxf(1080.0, _panel.size.y + 40.0), view.x / (_panel.size.x + 40.0))
	_panel.position = (view - _panel.size * _panel.scale) / 2.0

## Not the same as being visible: it takes a moment to go once it's closed.
func is_open() -> bool:
	return _open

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
	_held = held
	_tier = RCTiers.tier_of(held)
	_set_tiles(0.12)
	var down := 0
	for section: String in SECTIONS:
		var line := _headings[down]
		line.offset_transform_scale = Vector2(0, 1)
		RCUi.move(line, Tween.TRANS_CUBIC).tween_property(line, "offset_transform_scale:x", 1.0, 0.45).set_delay(0.1 + 0.05 * down)
		down += 1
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
	_panel.show()
	_describe(held)
	_centre()
	_panel.arrive()
	_fade(1.0, 0.2)

# Every part, in the tier that's shown. Their shutters roll up one after another, from this long after.
func _set_tiles(after: float) -> void:
	_tiers.show_tier(_tier, func(tier: int) -> bool: return _endless or tier == 1 or SECTIONS.values().any(func(list: Array) -> bool:
		return list.any(func(part: int) -> bool: return RCStash.many(RCTiers.kind(part, tier)) > 0)))
	var down := 0
	for section: String in SECTIONS:
		var along := 0
		for part: int in SECTIONS[section]:
			var tile: RCPartTile = _tiles[part]
			var kind := RCTiers.kind(part, _tier)
			tile.visible = RCTiers.exists(kind)
			tile.show_kind(kind, icon(kind))
			tile.locked = _locked(kind)
			tile.disabled = tile.locked
			tile.held = kind == _held
			tile.count = _counts.get(kind, 0)
			tile.left = _left(kind)
			tile.roll_up(after + 0.035 * (along + down))
			along += 1
		down += 1

func _show_tier(tier: int) -> void:
	if tier == _tier:
		return
	_tier = tier
	_set_tiles(0.0)
	var kind := RCTiers.at(RCTiers.part_of(_shown), tier)
	_describe(kind if kind >= 0 else RCTiers.kind(Part.CUBE, tier))

func close() -> void:
	if not _open:
		return
	_open = false
	mouse_filter = MOUSE_FILTER_IGNORE
	_sure.hide()
	_fade(0.0, 0.14)
	if _panel.visible and is_visible_in_tree():
		_panel.leave(hide)
	else:
		hide()

func _fade(to: float, seconds: float) -> void:
	RCUi.move(_shade, Tween.TRANS_LINEAR).tween_property(_shade, "modulate:a", to, seconds).from(1.0 - to)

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
	_name.text = RCTiers.named(part).to_upper()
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
	_budget_text.text = "%d / %d" % [_cpu, RCGrid.MAX_CPU] + ("   +%d" % _budget.extra if _budget.extra else "")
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
