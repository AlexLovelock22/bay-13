class_name RCBuildHud
extends CanvasLayer
## What you see while building: crosshair, the part you're holding, CPU and messages.

const HELP := "Left click: place    Right click: remove    Middle click: copy    Wheel / R: turn    M: mirror    . / ,: raise / lower    Q: inventory\nWASD + Space / Shift: move    Ctrl+Z / Ctrl+Y: undo / redo    Delete: clear    F2: test robot    T: test area"

var builder: RCBuilder
var loose := 0
var reason := _label(16, Color(1, 0.55, 0.45))
var _message := _label(20, Color(1, 0.8, 0.4))
var _status := _label(18)
var _help := _label(14, Color(1, 1, 1, 0.6))
var inventory := RCInventory.new()
var _holding := _label(18)
var _picture := TextureRect.new()
var _fade: Tween

static func _label(size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	for size: Vector2 in [Vector2(18, 2), Vector2(2, 18)]:
		var bar := ColorRect.new()
		bar.color = Color(1, 1, 1, 0.8)
		root.add_child(bar)
		bar.set_anchors_preset(Control.PRESET_CENTER)
		bar.position = -size / 2
		bar.size = size

	var middle := VBoxContainer.new()
	root.add_child(middle)
	middle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	middle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	middle.offset_top = 36
	middle.add_child(reason)
	middle.add_child(_message)

	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -14
	bottom.offset_top = -14
	bottom.add_child(_status)

	_help.text = HELP
	bottom.add_child(_help)

	# Bottom right: the part in hand.
	var hand := VBoxContainer.new()
	root.add_child(hand)
	_picture.custom_minimum_size = Vector2(150, 150)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hand.add_child(_picture)
	hand.add_child(_holding)
	hand.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	hand.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hand.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(inventory)

func refresh() -> void:
	if not is_node_ready():
		return
	_picture.texture = inventory.icon(builder.part)
	_holding.text = "%s\n%d CPU    Q: inventory" % [RCGrid.NAMES[builder.part], RCGrid.CPU[builder.part]]
	_status.text = "CPU %d / %d     Parts %d     Mirror %s" % [builder.design.cpu, RCGrid.MAX_CPU, builder.design.blocks.size(), "on" if builder.mirror else "off"]
	if loose:
		_status.text += "     %d not connected to the pilot seat" % loose
	_status.add_theme_color_override("font_color", Color(1, 0.45, 0.35) if loose else Color.WHITE)

func say(text: String) -> void:
	_message.text = text
	_message.modulate.a = 1
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_interval(2)
	_fade.tween_property(_message, "modulate:a", 0.0, 0.5)
