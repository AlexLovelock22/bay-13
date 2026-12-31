class_name RCAllBays
extends Control
## Every robot you have, a page of them over the garage, for when there are too many to go round on the wheel (build/bay_wheel.gd).

signal closed

const APART := 26
const SIDE := 60.0

var _grid := GridContainer.new()
var _scroll := ScrollContainer.new()
var _said := ""
var _seen := 0.0

func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := _scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 8
	bar.add_theme_stylebox_override("scroll", RCUi.box(Color(1, 1, 1, 0.06), Color.TRANSPARENT, 0, 0))
	for look: Array in [["grabber", 0.3], ["grabber_highlight", 0.5], ["grabber_pressed", 0.7]]:
		bar.add_theme_stylebox_override(look[0], RCUi.box(Color(1, 1, 1, look[1]), Color.TRANSPARENT, 0, 0))
	_grid.add_theme_constant_override("h_separation", APART)
	_grid.add_theme_constant_override("v_separation", APART)
	_scroll.add_child(_grid)

func tiles() -> Array:
	return _grid.get_children()

func clear() -> void:
	for tile in _grid.get_children():
		_grid.remove_child(tile)
		tile.queue_free()

func add(tile: RCRobotTile) -> void:
	_grid.add_child(tile)

func say(many: int) -> void:
	_said = "%d of %d" % [many, RCGarage.SLOTS]
	queue_redraw()

func is_open() -> bool:
	return visible

func open() -> void:
	RCSound.menu("open")
	_seen = 0.0
	show()
	_fit()
	for i in tiles().size():
		tiles()[i].come_in(minf(i * 0.03, 0.4))
	for tile: RCRobotTile in tiles():
		if tile.held:
			_scroll.ensure_control_visible.call_deferred(tile)

func close() -> void:
	if visible:
		hide()
		RCSound.menu("close")
		closed.emit()

func show_tile(tile: Control) -> void:
	_scroll.ensure_control_visible(tile)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_fit()

func _fit() -> void:
	_scroll.position = Vector2(SIDE, 132)
	_scroll.size = Vector2(size.x - SIDE - 24.0, size.y - 132.0 - 40.0)
	_grid.columns = maxi(int((_scroll.size.x - 20.0 + APART) / (RCRobotTile.SIZE.x + APART)), 1)

func _process(delta: float) -> void:
	if visible and _seen < 1.0:
		_seen = minf(_seen + delta / 0.18, 1.0)
		queue_redraw()

func _gui_input(event: InputEvent) -> void: # anywhere but on one of them
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.053, 0.062, 0.94 * _seen))
	var bold := RCUi.font(650)
	draw_string(bold, Vector2(SIDE, 88), "Your robots", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color(1, 1, 1, _seen))
	var long := bold.get_string_size("Your robots", HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x
	draw_string(RCUi.font(500), Vector2(SIDE + long + 22, 88), _said, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("a4adb4") * Color(1, 1, 1, _seen))
	if not RCGamepad.used:
		RCUi.key_cap(self, "ESC", Vector2(size.x - SIDE - RCUi.cap_width("ESC"), 72), Color(1, 1, 1, 0.7 * _seen))
