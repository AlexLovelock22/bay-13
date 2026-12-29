class_name RCAccentStrip
extends RCPlate
## Along the bottom, over the bay or the garage: the accent colours (RCGrid.PALETTE) a robot's guns, seat and whatever moves it can be.
## Pointing at one tries it on the whole robot, clicking keeps it, and closing it any other way puts back the one it had.

signal chosen # and it's been kept
signal closed

const SWATCH := Vector2(58, 58)
const ORDER: Array[int] = [0, 13, 7, 12, 1, 2, 3, 10, 4, 8, 5, 11, 6, 9] # as they're shown, places in RCGrid.PALETTE
const LINGER := 0.12 # seconds a colour stays on after they stop pointing at it, so crossing the gaps doesn't flicker

var builder: RCBuilder
var _named := RCUi.text(20, Color.WHITE, 700)
var _hint := RCUi.text(15, RCInventory.QUIET)
var _swatches := {} # place in the palette -> its button
var _was := 0 # the robot's, until one's kept
var _back_in := -1.0
var _open := false

func _init(for_builder: RCBuilder) -> void:
	super()
	builder = for_builder
	hide()

var _version := -1 # of the keys in the hint

func _ready() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	add_child(rows)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	rows.add_child(top)
	var title := RCUi.text(20, RCUi.CYAN, 700)
	title.text = "ACCENT COLOUR"
	top.add_child(title)
	_named.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_named)
	top.add_child(_hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	rows.add_child(row)
	for color in ORDER:
		var button := RCSettings._button(row, "", _keep.bind(color))
		button.custom_minimum_size = SWATCH
		button.mouse_entered.connect(_try.bind(color))
		button.mouse_exited.connect(func() -> void: _back_in = LINGER)
		_swatches[color] = button
	resized.connect(_settle)
	get_viewport().size_changed.connect(_settle)

func _process(delta: float) -> void:
	super(delta)
	if _open and _version != RCKeys.version:
		_say_how()
	if _back_in >= 0.0:
		_back_in -= delta
		if _back_in < 0.0 and _open:
			_try(_was)

## In the middle at the bottom, and the same share of the screen at any resolution.
func _settle() -> void:
	var view := get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / (size.x + 40.0))
	scale = Vector2.ONE * by
	position = Vector2((view.x - size.x * by) / 2.0, view.y - (size.y + 34.0) * by)

func _say_how() -> void:
	_version = RCKeys.version
	_hint.text = "%s: keep it    %s: close" % [RCPadIcons.word(JOY_BUTTON_A), RCPadIcons.word(JOY_BUTTON_B)] if RCGamepad.used \
		else "Point to try one, click to keep it    %s: close" % RCKeys.says("accent")

func is_open() -> bool:
	return _open

func open() -> void:
	if _open:
		return
	_open = true
	builder.keep() # or a colour that's only being tried could be saved with what they've just built
	_was = builder.design.accent
	_back_in = -1.0
	_say_how()
	for color: int in _swatches:
		var button: Button = _swatches[color]
		var paint := RCGrid.PALETTE[color].linear_to_srgb()
		var mine := color == _was
		button.add_theme_stylebox_override("normal", _box(paint, Color.WHITE if mine else RCUi.EDGE, 4 if mine else 2))
		for state: String in ["hover", "pressed"]:
			button.add_theme_stylebox_override(state, _box(paint, RCUi.CYAN, 4))
	_try(_was)
	mouse_filter = MOUSE_FILTER_STOP
	show()
	reset_size()
	_settle()
	arrive()

static func _box(back: Color, border: Color, wide: int) -> StyleBoxFlat:
	var made := RCUi.box(back, border, 0, 10)
	made.set_border_width_all(wide)
	return made

func _try(color: int) -> void:
	if not _open:
		return
	_back_in = -1.0
	_named.text = RCGrid.PALETTE_NAMES[color]
	if color != builder.design.accent:
		builder.show_accent(color)

func _keep(color: int) -> void:
	if not _open:
		return
	builder.show_accent(_was) # so undoing it goes back to that
	builder.set_accent(color)
	_was = color
	RCSound.menu("set")
	close()
	chosen.emit()

## Puts back the colour the robot had, unless one was kept.
func close() -> void:
	if not _open:
		return
	if builder.design.accent != _was:
		builder.show_accent(_was)
	_open = false
	mouse_filter = MOUSE_FILTER_IGNORE
	if is_visible_in_tree():
		leave(hide)
	else:
		hide()
	closed.emit()
