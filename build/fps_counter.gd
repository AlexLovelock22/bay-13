class_name RCFpsCounter
extends CanvasLayer
## The frame rate, on a little housing in the top left corner, for anyone who's turned it on in the settings. Home's bar and the match screen
## say it in their own way, so it's only for building and the test area.

const SHAPE := Vector2(92, 32)

var _plate := Control.new()
var _fps := -1

func _ready() -> void:
	layer = 2
	add_child(_plate)
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.draw.connect(_draw_plate)

func show_it(on: bool) -> void:
	visible = on
	if not on:
		return
	_plate.scale = Vector2.ONE * get_viewport().get_visible_rect().size.y / 1080.0
	if roundi(Engine.get_frames_per_second()) != _fps:
		_fps = roundi(Engine.get_frames_per_second())
		_plate.queue_redraw()

func _draw_plate() -> void:
	RCUi.metal(_plate, PackedVector2Array([Vector2.ZERO, Vector2(SHAPE.x + SHAPE.y, 0), SHAPE, Vector2(0, SHAPE.y)]))
	_plate.draw_string(RCUi.font(700), Vector2(14, 22), str(_fps), HORIZONTAL_ALIGNMENT_RIGHT, 34, 16, Color.WHITE)
	_plate.draw_string(RCUi.font(600), Vector2(53, 22), "FPS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, RCInventory.QUIET)
