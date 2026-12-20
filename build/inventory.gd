class_name RCInventory
extends Control
## The parts you can build with. Q opens and closes it; clicking a part takes it and goes back to building.

const Part = RCGrid.Part
const SECTIONS := {
	"BLOCKS": [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER, Part.PILOT],
	"AERORODS": [Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW],
	"MOVEMENT": [Part.WHEEL, Part.HOVER, Part.LEG, Part.THRUSTER, Part.MINI_THRUSTER],
	"WEAPONS": [Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO],
}
const ROD := "Very light, and only its two ends take other parts. Look anywhere along it to build on from its free end. Easy to break, and whatever it alone was holding falls off."
const ABOUT := {
	Part.PILOT: "Where you sit. Every robot needs one, and everything has to connect to it. Goes on top of a block, or on the front of one.",
	Part.CUBE: "The basic building block. Everything else fixes to its faces.",
	Part.WEDGE: "A sloped block. Nothing fixes to the slope.",
	Part.CORNER: "A corner piece that finishes where two slopes meet.",
	Part.INNER_CORNER: "A cube with one corner cut off, for inside corners.",
	Part.ROD_2: "Two blocks long. " + ROD,
	Part.ROD_3: "Three blocks long. " + ROD,
	Part.ROD_4: "Four blocks long. " + ROD,
	Part.ROD_ELBOW: "Curves through a full 90 degrees, three blocks each way. Turn it with the scroll wheel before you place it. " + ROD,
	Part.WHEEL: "Fixes to the left or right side of a block. Front wheels steer, back ones help.",
	Part.HOVER: "Fixes to the side of a block and holds the robot off the ground. Space and Shift change the height.",
	Part.LEG: "Fixes to the side of a block and stands two cells below it. Walks over rough ground, faster the longer it keeps going. Space jumps, Shift crouches.",
	Part.THRUSTER: "Pushes the way it points, so turn it before you place it (scroll wheel). Forward ones fire on W, backward ones on S, upward ones on Space. One off to a side turns the robot, and helps it steer. Heavy robots need more of them.",
	Part.MINI_THRUSTER: "The small version: about a third of the push, for a third of the room. Works just like the big one, and is handy for turning, for lifting a light robot, or for filling a gap.",
	Part.LASER: "Hits at once, one part per shot, and swivels as fast as you can aim. Up to six take turns, so more of them fire faster. Hold right click to zoom.",
	Part.PLASMA: "Lobs shells that explode. Up to six fire together, then take 4 seconds to reload. Medium swivel speed. Hold right click to zoom.",
	Part.RAIL: "A sniper's gun: one click, one shot, punching deep into a small spot. Each holds one shot, up to six in all. R reloads the lot in 15 seconds. Swivels slowly; hold right click to zoom.",
	Part.NANO: "Heals other robots, and grows back the parts they've lost. Up to six beams at once. Left click puts them all on one ally; right click shares them between every hurt ally in range. Left click also burns enemies, more slowly than it heals.",
}
const ACCENT := Color(0.45, 0.82, 1.0)
const QUIET := Color(0.68, 0.74, 0.82)
const ICON := 256

signal picked(part: int)
signal deleted # the whole robot, once they've said they're sure
signal closed

static var _icons := {} # part -> its picture

var _tiles := {} # part -> Button
var _notes := {} # part -> the line under its name
var _panel := PanelContainer.new()
var _delete: Button
var _sure := PanelContainer.new() # asks before deleting the robot
var _sure_about := _text(18, QUIET)
var _only_asking := false # the Delete key asks without the inventory
var _name := _text(22, Color.WHITE)
var _about := _text(16, QUIET)
var _numbers := _text(16, ACCENT)
var _held := Part.CUBE
var _armed := -1
var _seated := false

static func _text(size_: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size_)
	label.add_theme_color_override("font_color", color)
	return label

static func _box(back: Color, border := Color.TRANSPARENT, margin := 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = back
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(margin)
	return box

## A picture of a part, taken once by a little studio of its own.
func icon(part: int) -> Texture2D:
	if not _icons.has(part):
		var studio := SubViewport.new()
		studio.size = Vector2i(ICON, ICON)
		studio.own_world_3d = true
		studio.transparent_bg = true
		studio.msaa_3d = Viewport.MSAA_4X
		studio.render_target_update_mode = SubViewport.UPDATE_ONCE
		var bounds := AABB()
		for model: String in RCModels.PIECES[part]:
			var node := MeshInstance3D.new()
			node.mesh = RCModels.meshes[model]
			node.position = RCModels.rest(part, model)
			studio.add_child(node)
			var box := AABB(node.mesh.get_aabb().position + node.position, node.mesh.get_aabb().size)
			bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
		for light: Array in [[Vector3(-50, -15, 0), 0.75, Color(1, 0.96, 0.9)], [Vector3(-10, 110, 0), 0.35, Color(0.6, 0.78, 1)]]:
			var lamp := DirectionalLight3D.new()
			lamp.rotation_degrees = light[0]
			lamp.light_energy = light[1]
			lamp.light_color = light[2]
			studio.add_child(lamp)
		var camera := Camera3D.new()
		camera.fov = 24
		camera.environment = Environment.new()
		camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		camera.environment.ambient_light_color = Color(0.6, 0.7, 0.9)
		camera.environment.ambient_light_energy = 0.22
		camera.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var from := Vector3(-0.75, 0.6, 1.0).normalized()
		if part == Part.WHEEL:
			from = Vector3(-1.0, 0.4, 0.7).normalized()
		elif part == Part.LEG or RCGrid.is_rod(part):
			from = Vector3(-1.0, 0.35, 0.45).normalized()
		camera.look_at_from_position(bounds.get_center() + from * bounds.size.length() * (2.3 if RCGrid.is_structural(part) else 1.65), bounds.get_center())
		studio.add_child(camera)
		add_child(studio)
		_icons[part] = ImageTexture.new()
		_take(studio, part)
	return _icons[part]

func _take(studio: SubViewport, part: int) -> void:
	await RenderingServer.frame_post_draw
	var image := studio.get_texture().get_image()
	if image:
		_icons[part].set_image(image)
	studio.queue_free()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_panel.add_theme_stylebox_override("panel", _box(Color(0.03, 0.045, 0.075, 0.94), Color(0.25, 0.45, 0.65, 0.7), 26))
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_panel.add_child(rows)
	var top := HBoxContainer.new()
	rows.add_child(top)
	var title := _text(28, ACCENT)
	title.text = "INVENTORY"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	var hint := _text(16, QUIET)
	hint.text = "Click a part to build with it    Q: close"
	top.add_child(hint)
	top.add_theme_constant_override("separation", 24)
	_delete = RCSettings._button(top, "Delete robot", ask_delete.bind(false))
	_delete.custom_minimum_size.x = 130
	_redden(_delete, 0.45)
	for section: String in SECTIONS:
		var heading := _text(16, QUIET)
		heading.text = section
		rows.add_child(heading)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		rows.add_child(row)
		for part: int in SECTIONS[section]:
			row.add_child(_tile(part))
	rows.add_child(HSeparator.new())
	rows.add_child(_name)
	rows.add_child(_about)
	rows.add_child(_numbers)
	_make_sure()
	_panel.resized.connect(_centre)
	_sure.resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)
	_centre()

func _make_sure() -> void:
	_sure.add_theme_stylebox_override("panel", _box(Color(0.06, 0.03, 0.035, 0.98), Color(0.85, 0.25, 0.2, 0.9), 26))
	add_child(_sure)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	_sure.add_child(rows)
	var title := _text(26, Color.WHITE)
	title.text = "Delete the whole robot?"
	rows.add_child(title)
	rows.add_child(_sure_about)
	var answers := HBoxContainer.new()
	answers.add_theme_constant_override("separation", 12)
	answers.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(answers)
	var keep := RCSettings._button(answers, "Keep it", func() -> void:
		if _only_asking:
			closed.emit()
		else:
			_sure.hide()
			_panel.show())
	RCSettings._paint(keep, false)
	var go := RCSettings._button(answers, "Yes, delete it", func() -> void: deleted.emit())
	_redden(go, 1.0)
	for button: Button in [keep, go]:
		button.custom_minimum_size = Vector2(170, 40)

static func _redden(button: Button, strength: float) -> void:
	var back := Color(0.07, 0.10, 0.15, 0.9).lerp(Color(0.62, 0.10, 0.08, 0.95), strength)
	for state: Array in [["normal", 0.0], ["hover", 0.12], ["pressed", 0.2]]:
		button.add_theme_stylebox_override(state[0], _box(back.lightened(state[1]), Color(0.95, 0.35, 0.28, 0.8), 5))

## Asks whether to delete the robot, in place of the inventory. Alone if it's all they opened it for.
func ask_delete(alone: bool) -> void:
	_only_asking = alone
	_panel.hide()
	_sure.show()
	_centre()

func _tile(part: int) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(190, 158)
	tile.focus_mode = FOCUS_NONE
	tile.pressed.connect(func() -> void: picked.emit(part))
	tile.mouse_entered.connect(_describe.bind(part))
	tile.mouse_exited.connect(func() -> void: _describe(_held))
	var rows := VBoxContainer.new()
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 0)
	tile.add_child(rows)
	rows.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
	var picture := TextureRect.new()
	picture.texture = icon(part)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_child(picture)
	var title := _text(17, Color.WHITE)
	title.text = RCGrid.NAMES[part]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	var note := _text(14, QUIET)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(note)
	_tiles[part] = tile
	_notes[part] = note
	return tile

# In the middle, and the same share of the screen at any resolution.
func _centre() -> void:
	var view := get_viewport_rect().size
	_panel.scale = Vector2.ONE * minf(view.y / maxf(1080.0, _panel.size.y + 40.0), view.x / (_panel.size.x + 40.0))
	_panel.position = (view - _panel.size * _panel.scale) / 2.0
	_sure.scale = Vector2.ONE * view.y / 1080.0
	_sure.position = (view - _sure.size * _sure.scale) / 2.0

func open(held: int, design: RCDesign) -> void:
	_held = held
	_armed = -1 if RCDesign.MIX_WEAPONS else design.weapon_type()
	_seated = design.seat != null
	for part: int in _tiles:
		var tile: Button = _tiles[part]
		tile.disabled = _locked(part)
		tile.modulate.a = 0.4 if tile.disabled else 1.0
		var back := Color(0.10, 0.30, 0.48, 0.9) if part == held else Color(0.07, 0.10, 0.15, 0.9)
		var border := ACCENT if part == held else Color.TRANSPARENT
		tile.add_theme_stylebox_override("normal", _box(back, border))
		tile.add_theme_stylebox_override("disabled", _box(back, border))
		tile.add_theme_stylebox_override("hover", _box(back.lightened(0.12), border if part == held else Color(ACCENT, 0.5)))
		tile.add_theme_stylebox_override("pressed", _box(back.lightened(0.2), ACCENT))
		var have: int = design.blocks.values().filter(func(b: RCGrid.Block) -> bool: return b.type == part).size()
		_notes[part].text = "%d CPU%s" % [RCGrid.CPU[part], "    %d on robot" % have if have else ""]
	_describe(held)
	_panel.show()
	_sure.hide()
	_delete.disabled = design.is_bare()
	_delete.modulate.a = 0.35 if _delete.disabled else 1.0
	var parts := design.blocks.size() - (1 if design.seat else 0)
	_sure_about.text = "%s will go. Only the pilot seat stays, ready for a new robot.\nIf you change your mind, Ctrl+Z brings it back." % ("1 part" if parts == 1 else "All %d parts" % parts)
	show()
	_centre()

# Robots carry one kind of weapon, and one pilot seat.
func _locked(part: int) -> bool:
	return part == Part.PILOT and _seated or RCGrid.is_weapon(part) and _armed >= 0 and _armed != part

func _describe(part: int) -> void:
	_name.text = RCGrid.NAMES[part]
	_about.text = ABOUT[part]
	if part == Part.PILOT and _seated:
		_about.text = "This robot has its pilot seat. Right click the seat to take it off, then put it somewhere else."
	elif _locked(part):
		_about.text = "Robots carry one kind of weapon. Remove this robot's %ss to use these." % RCGrid.NAMES[_armed]
	_numbers.text = "%d CPU      %d health      %d kg" % [RCGrid.CPU[part], RCGrid.HEALTH[part], RCGrid.MASS[part]]
	if part == RCGrid.Part.LEG:
		_numbers.text += "      carries %d kg" % RCGrid.LEG_CARRY
