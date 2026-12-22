class_name RCGarageMenu
extends CanvasLayer
## The garage, on G while building: every robot you've saved (build/garage.gd). Pick one to build and play with, or make, name,
## copy and delete them.

const PICTURE := Vector2i(440, 280)
const TILE := Vector2(236, 214)

var _root := Control.new()
var _panel := RCPlate.new()
var _count := RCInventory._text(16, RCInventory.QUIET)
var _grid := GridContainer.new()
var _name := LineEdit.new()
var _copy: Button
var _delete: Button
var _build: Button
var _sure := RCConfirm.new()
var _picked := ""
var _pictures := {} # key -> [what it was taken of, the picture]

@onready var _builder: RCBuilder = $"../Builder"
@onready var _drive: RCDrive = $"../Drive"

func _ready() -> void:
	layer = 19
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.hide()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	_panel.add_child(rows)
	var top := HBoxContainer.new()
	rows.add_child(top)
	top.add_child(RCUi.Title.new("GARAGE"))
	top.add_child(_count)
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	rows.add_child(_grid)
	rows.add_child(HSeparator.new())
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	rows.add_child(bottom)
	var label := RCInventory._text(17, Color.WHITE)
	label.text = "Name"
	bottom.add_child(label)
	_name.max_length = RCGarage.NAME_LENGTH
	_name.custom_minimum_size.x = 300
	_name.add_theme_font_override("font", RCUi.font(500))
	_name.add_theme_font_size_override("font_size", 17)
	_name.text_submitted.connect(func(_text: String) -> void: _name.release_focus())
	_name.focus_exited.connect(_rename)
	bottom.add_child(_name)
	_copy = RCSettings._button(bottom, "Copy", _on_copy)
	_delete = RCSettings._button(bottom, "Delete", _on_delete)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(gap)
	var back := RCSettings._button(bottom, "Back  (Esc)", close)
	_build = RCSettings._button(bottom, "Build this one", _on_build)
	for button: Button in [_copy, _delete, back, _build]:
		button.custom_minimum_size = Vector2(130, 42)
		RCSettings._paint(button, button == _build)
	_build.custom_minimum_size.x = 190
	RCConfirm.redden(_delete, 0.45)
	_root.add_child(_sure)
	_panel.resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)

func _centre() -> void:
	var view := _root.get_viewport_rect().size
	_panel.scale = Vector2.ONE * minf(view.y / 1080.0, view.x / (_panel.size.x + 40.0))
	_panel.position = (view - _panel.size * _panel.scale) / 2.0

# --- Coming and going ---

func is_open() -> bool:
	return _root.visible

func open() -> void:
	_builder.keep()
	_picked = RCGarage.current()
	_root.show()
	_panel.show()
	_sure.hide()
	$"../Camera".held = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fill()
	_panel.arrive()
	for i in _grid.get_child_count(): # the robots drop into place one after another
		var tile: Control = _grid.get_child(i)
		tile.offset_transform_scale = Vector2.ZERO
		RCUi.move(tile).tween_property(tile, "offset_transform_scale", Vector2.ONE, 0.26).set_delay(0.1 + 0.03 * i)

func close() -> void:
	if not is_open():
		return
	_rename()
	_name.release_focus()
	_root.hide()
	_builder.refresh_name()
	$"../Camera".held = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	var code := key.physical_keycode if key.physical_keycode else key.keycode
	if is_open():
		if key.keycode == KEY_ESCAPE or code == KEY_G and not _name.has_focus():
			close()
			get_viewport().set_input_as_handled()
	elif code == KEY_G and not (key.ctrl_pressed or key.alt_pressed) and _builder.active and not _builder.bare and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		open()
		get_viewport().set_input_as_handled()

# --- The robots ---

func _fill() -> void:
	for tile in _grid.get_children():
		_grid.remove_child(tile)
		tile.queue_free()
	var robots := RCGarage.keys()
	for key in robots:
		_grid.add_child(_tile(key))
	for i in range(robots.size(), RCGarage.SLOTS):
		_grid.add_child(_empty_tile(i == robots.size()))
	_count.text = "%d of %d    Click a robot to pick it, double click to build it" % [robots.size(), RCGarage.SLOTS]
	_name.text = RCGarage.name_of(_picked)
	_copy.disabled = RCGarage.is_full()
	_copy.modulate.a = 0.35 if _copy.disabled else 1.0
	_panel.reset_size()
	_centre()

func _tile(key: String) -> Button:
	var parts := RCGarage.parts_of(key)
	var design := RCDesign.new()
	design.from_data(parts)
	var tile := _blank(key == _picked)
	tile.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
			_pick(key)
			if click.double_click:
				_on_build.call_deferred())
	tile.set_meta("key", key)
	var rows := _rows(tile)
	var picture := TextureRect.new()
	picture.texture = _picture(key, design, parts)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(picture)
	var named := RCInventory._text(17, Color.WHITE)
	named.text = RCGarage.name_of(key)
	named.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	named.clip_text = true
	named.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rows.add_child(named)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(line)
	var kind: Texture2D = RCMatchHud.CLASSES.get(design.weapon_type())
	if kind:
		var icon := TextureRect.new()
		icon.texture = kind
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = RCInventory.ACCENT
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(icon)
	var note := RCInventory._text(14, RCInventory.QUIET)
	note.text = "%d CPU%s" % [design.cpu, "    on the pad" if key == RCGarage.current() else ""]
	line.add_child(note)
	return tile

func _empty_tile(next: bool) -> Button:
	var tile := _blank(false)
	if next:
		tile.text = "+  New robot"
		tile.add_theme_font_size_override("font_size", 19)
		tile.pressed.connect(_on_new)
	else:
		tile.disabled = true
		tile.modulate.a = 0.35
	return tile

func _blank(picked: bool) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = TILE
	tile.focus_mode = Control.FOCUS_NONE
	tile.add_theme_font_override("font", RCUi.font(600))
	RCUi.enliven(tile)
	_paint(tile, picked)
	return tile

static func _paint(tile: Button, picked: bool) -> void:
	RCSettings._paint(tile, picked)
	tile.add_theme_stylebox_override("disabled", tile.get_theme_stylebox("normal"))

static func _rows(tile: Button) -> VBoxContainer:
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 2)
	tile.add_child(rows)
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	return rows

## Taken again only if the robot's changed.
func _picture(key: String, design: RCDesign, parts: Array) -> Texture2D:
	if _pictures.has(key) and _pictures[key][0] == parts:
		return _pictures[key][1]
	var bounds := AABB()
	for block: RCGrid.Block in design.blocks.values():
		var cells := RCGrid.box_of(block)
		var box := RCRobot.in_metres(AABB(cells.position + Vector3(block.cell), cells.size))
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	var studio := RCInventory.studio(PICTURE, bounds, Vector3(-0.85, 0.6, 1.0), 1.75)
	var robot := Node3D.new()
	studio.add_child(robot)
	var models := RCModels.new(robot)
	models.draw(design, false)
	add_child(studio)
	var picture := ImageTexture.new()
	_pictures[key] = [parts, picture]
	RCInventory.take(studio, picture)
	return picture

func _pick(key: String) -> void:
	if key == _picked:
		return
	_rename()
	_picked = key
	_name.text = RCGarage.name_of(key)
	for tile: Button in _grid.get_children():
		if tile.has_meta("key"):
			_paint(tile, tile.get_meta("key") == key)

func _rename() -> void:
	if _picked in RCGarage.keys() and _name.text.strip_edges() != RCGarage.name_of(_picked):
		RCGarage.rename(_picked, _name.text)
		if is_open():
			_fill()

func _on_new() -> void:
	_rename()
	var made := RCGarage.add_empty()
	if made:
		_picked = made
		_name.text = RCGarage.name_of(made) # or it'd be given the name of the one before
		_on_build()

func _on_copy() -> void:
	_rename()
	var made := RCGarage.copy(_picked)
	if made:
		_picked = made
		_fill()

func _on_delete() -> void:
	_rename()
	_panel.hide()
	_sure.ask("Delete %s?" % RCGarage.name_of(_picked), "The whole robot goes from your garage. This can't be undone with Ctrl+Z.", func() -> void:
		var was_out := _picked == RCGarage.current()
		_pictures.erase(_picked)
		RCGarage.remove(_picked)
		if was_out:
			_builder.was_deleted()
		_picked = RCGarage.current()
		_panel.show()
		_fill(), _panel.show)

func _on_build() -> void:
	_rename()
	_builder.build(_picked)
	close()
