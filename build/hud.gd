class_name RCBuildHud
extends CanvasLayer
## What you see while building: crosshair, the part you're holding, the robot's CPU and tier, the controls and messages.

signal said(text: String)

var builder: RCBuilder
var loose := 0
var reason := _label(17, RCUi.RED) # why the part won't go there, if that isn't plain to see
var inventory := RCInventory.new()
var accents: RCAccentStrip
var crosshair := RCBuildCrosshair.new()
var _reason_before := ""
var _message := _label(20, RCUi.AMBER)
var _warning := _label(18, Color.WHITE)
var _tray := VBoxContainer.new() # along the bottom
var _hand := RCHand.new()
var _name := RCUi.text(15, RCUi.INK, 700)
var _gauge := RCGauge.new(24, 10.0)
var _cpu := RCUi.text(13, Color.WHITE, 600)
var _rank := RCRankBar.new()
var _parts := RCUi.text(13, Color.WHITE, 600)
var _mirror := RCUi.text(13, Color.WHITE, 600)
var _away := 1.0 # 1 while the bottom's out of sight
var _fade: Tween

## On a dark plate.
static func _label(size: int, color: Color) -> Label:
	var made := RCUi.text(size, color, 600)
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var plate := RCUi.box(Color(RCUi.FRAME, 0.9), color.darkened(0.25), 8, 9)
	plate.content_margin_left = 20
	plate.content_margin_right = 20
	made.add_theme_stylebox_override("normal", plate)
	RCUi.loosen(made)
	return made

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.add_child(crosshair)

	var middle := VBoxContainer.new()
	middle.add_theme_constant_override("separation", 8)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(middle)
	middle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	middle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	middle.offset_top = 40
	middle.add_child(reason)
	middle.add_child(_message)
	reason.hide()
	_message.hide()

	_tray.add_theme_constant_override("separation", 7)
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_tray)
	_warning.get_theme_stylebox("normal").bg_color = Color(0.42, 0.08, 0.06, 0.94)
	_warning.get_theme_stylebox("normal").border_color = RCUi.RED
	_warning.hide()
	_tray.add_child(_warning)
	var status := PanelContainer.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	status.add_theme_stylebox_override("panel", RCUi.box(Color(RCUi.FRAME, 0.85), RCUi.EDGE, 4, 8))
	_tray.add_child(status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	status.add_child(row)
	var plate := RCUi.box(RCUi.ARMOUR, Color.TRANSPARENT, 2, 6)
	plate.content_margin_left = 12
	plate.content_margin_right = 12
	_name.add_theme_stylebox_override("normal", plate)
	RCUi.loosen(_name)
	for piece: Control in [_name, _gauge, _cpu, _parts, _mirror]:
		row.add_child(piece)
	_mirror.custom_minimum_size.x = 82
	RCUi.loosen(_mirror)
	var hints := RCKeyHints.new()
	hints.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_tray.add_child(hints)

	root.add_child(_rank)
	_rank.climbed.connect(func(tier: int) -> void:
		say("TIER %d ROBOT" % tier)
		RCSound.play("nano_grow_1", RCSound.BAY, 0.5, 0.8))
	root.add_child(_hand)
	root.add_child(inventory)
	accents = RCAccentStrip.new(builder)
	root.add_child(accents)
	_tray.minimum_size_changed.connect(_tray.reset_size) # it only grows by itself
	_tray.resized.connect(_settle)
	get_viewport().size_changed.connect(_settle)
	_settle()

func _process(delta: float) -> void:
	if not visible:
		if _away != 1.0:
			_away = 1.0 # so it comes in again
			_rank.start_over()
		return
	if reason.text != _reason_before:
		_reason_before = reason.text
		reason.visible = reason.text != ""
		if reason.visible:
			_pop(reason)
	var to := float(builder._camera.held) # a menu is open
	if _away != to:
		_away = move_toward(_away, to, delta * 4.5)
		_settle()

## The bottom, the same share of the screen at any resolution. It drops out of the way of menus.
func _settle() -> void:
	var view := get_viewport().get_visible_rect().size
	var by := minf(view.y / 1080.0, view.x / (_tray.size.x + 40.0))
	var drop := _away * _away * 260.0 * by
	_tray.scale = Vector2.ONE * by
	_rank.scale = Vector2.ONE * by
	_rank.size = Vector2(view.x / by, RCRankBar.TALL)
	_rank.position = Vector2(0, view.y - RCRankBar.TALL * by + drop)
	var under := RCRankBar.TALL + 10.0
	_tray.position = Vector2((view.x - _tray.size.x * by) / 2.0, view.y - (_tray.size.y + under) * by + drop)
	# Beside the controls, or above them if there's no room.
	_hand.scale = Vector2.ONE * by * 0.72
	var hand := _hand.custom_minimum_size * _hand.scale
	var beside := view.x - hand.x - 24.0 * by > _tray.position.x + _tray.size.x * by
	_hand.position = view - hand - Vector2(18, under + 6.0 if beside else _tray.size.y + under + 12.0) * by + Vector2(_away * _away * 400.0 * by, 0)

static func _pop(what: Control) -> void:
	what.offset_transform_scale = Vector2(0.6, 0.6)
	RCUi.move(what).tween_property(what, "offset_transform_scale", Vector2.ONE, 0.18)

## They clicked, but it won't go there.
func deny() -> void:
	RCUi.shake(reason)

func refresh() -> void:
	if not is_node_ready():
		return
	_hand.show_part(builder.part, inventory.icon(builder.part))
	_hand.show_left(builder.left_of(builder.part))
	var named := builder.robot_name().to_upper()
	if _name.text != named:
		_name.text = named
		_pop(_name)
		_rank.start_over()
	var most := RCLevels.budget()
	_gauge.most = most
	_gauge.value = builder.design.cpu
	_gauge.color = RCUi.RED if builder.design.cpu > most else RCUi.AMBER if builder.design.cpu > most * 0.9 else RCUi.CYAN
	_cpu.text = "CPU %d / %d" % [builder.design.cpu, most]
	_rank.show_rank(builder.design.rank, RCTiers.rank(builder.part) if builder.left_of(builder.part) else 0)
	_parts.text = "PARTS %d" % builder.design.blocks.size()
	var mirror := "MIRROR ON" if builder.mirror else "MIRROR OFF"
	if _mirror.text != mirror:
		_mirror.text = mirror
		_mirror.add_theme_color_override("font_color", RCUi.CYAN if builder.mirror else RCInventory.QUIET)
		_pop(_mirror)
	var wrong := ""
	if not builder.design.seat:
		wrong = "NO PILOT SEAT"
	elif loose:
		wrong = "%d NOT CONNECTED TO THE PILOT SEAT" % loose
	if wrong and not _warning.visible:
		_pop(_warning)
	_warning.text = wrong
	_warning.visible = wrong != ""

func say(text: String) -> void:
	said.emit(text)
	_message.text = text
	_message.show()
	_message.modulate.a = 1.0
	_pop(_message)
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_interval(2)
	_fade.tween_property(_message, "modulate:a", 0.0, 0.3)
	_fade.tween_callback(_message.hide)
