class_name RCBayStrip
extends Control
## A row of leaning tiles (build/robot_tile.gd) along the bottom that runs left and right: the wheel moves it, and so does the bar underneath,
## which is only there if they don't all fit. Its ends lean as they do.

const APART := RCPartShelf.RIM - RCPartTile.LEAN
const ROOM := 14.0 # for the bar
const BAR := 5.0

var row := HBoxContainer.new()
var _at := 0.0 # how far along it's been moved, in pixels
var _shown := 0.0
var _drag := false

func _init() -> void:
	clip_contents = true
	clip_children = CLIP_CHILDREN_AND_DRAW # to the shape it draws, as that leans
	mouse_filter = MOUSE_FILTER_STOP
	row.add_theme_constant_override("separation", int(APART))
	row.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(row)
	row.resized.connect(queue_redraw)

func clear() -> void:
	for tile in row.get_children():
		row.remove_child(tile)
		tile.queue_free()

## Runs along until this one's in the middle.
func show_tile(tile: Control, at_once := false) -> void:
	_at = _kept(tile.position.x + tile.size.x / 2.0 - size.x / 2.0)
	if at_once:
		_shown = _at

## As big as it needs to be, but no wider than this.
func fit(most: float) -> void:
	var tall := row.get_combined_minimum_size().y
	custom_minimum_size = Vector2(minf(_long(), most), tall + (ROOM if _long() > most else 0.0))
	queue_redraw()

func _long() -> float:
	return row.get_combined_minimum_size().x

func _kept(at: float) -> float:
	return clampf(at, 0.0, maxf(_long() - size.x, 0.0))

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_at = _kept(_at)
	if absf(_at - _shown) > 0.3:
		_shown = lerpf(_shown, _at, 1.0 - exp(-14.0 * delta))
		queue_redraw()
	else:
		_shown = _at
	row.position.x = -_shown

func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
		_at = _kept(_at + (-220.0 if click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 220.0))
		accept_event()
	elif click and click.button_index == MOUSE_BUTTON_LEFT:
		_drag = click.pressed and click.position.y > size.y - 16.0
		if _drag:
			_run_to(click.position.x)
	elif event is InputEventMouseMotion and _drag:
		_run_to(event.position.x)

func _run_to(x: float) -> void:
	_at = _kept(x / size.x * _long() - size.x / 2.0)

func _draw() -> void:
	var tall := row.get_combined_minimum_size().y
	var lean := RCPartTile.LEAN
	draw_colored_polygon(PackedVector2Array([Vector2(lean, 0), Vector2(size.x, 0), Vector2(size.x - lean, tall), Vector2(0, tall)]), RCUi.FRAME)
	if _long() <= size.x:
		return
	var slot := Rect2(4.0, size.y - BAR - 2.0, size.x - lean - 12.0, BAR)
	draw_rect(slot, RCUi.RECESS)
	draw_rect(Rect2(slot.position.x + slot.size.x * _shown / _long(), slot.position.y, slot.size.x * size.x / _long(), BAR), RCUi.CYAN.darkened(0.25))
