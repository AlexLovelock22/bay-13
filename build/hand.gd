class_name RCHand
extends Control
## The part in hand, bottom right. Taking another one runs it in like a magazine.

const WINDOW := Rect2(4, 4, 112, 100)

var _icons: Array[Texture2D] = [null, null] # now, and before
var _named := ""
var _cost := 0
var _left := -1 # how many more there are, or MOST for no end of them
var _slide := 1.0 # 0 just changed, 1 in place
var _window := Control.new()

func _init() -> void:
	custom_minimum_size = Vector2(312, 108)
	mouse_filter = MOUSE_FILTER_IGNORE
	_window.position = WINDOW.position
	_window.size = WINDOW.size
	_window.clip_contents = true
	_window.mouse_filter = MOUSE_FILTER_IGNORE
	_window.draw.connect(_draw_window)
	add_child(_window)

func show_part(named: String, cost: int, picture: Texture2D) -> void:
	if named == _named:
		return
	_named = named
	_cost = cost
	_icons = [picture, _icons[0]]
	_slide = 0.0

func show_left(left: int) -> void:
	if left != _left:
		_left = left
		queue_redraw()

func _process(delta: float) -> void:
	if _slide < 1.0:
		_slide = minf(_slide + delta * 4.0, 1.0)
		queue_redraw()
		_window.queue_redraw()

func _draw() -> void:
	draw_style_box(RCUi.box(Color(RCUi.FRAME, 0.94), RCUi.EDGE.lerp(RCUi.CYAN, 1.0 - _slide), 0, 14), Rect2(Vector2.ZERO, size))
	var plate := RCUi.box(RCUi.ARMOUR.lerp(Color.WHITE, 1.0 - _slide), Color.TRANSPARENT, 0, 0)
	draw_style_box(plate, Rect2(124, 14, size.x - 138, 40))
	draw_string(RCUi.font(700, 88), Vector2(136, 42), _named.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, size.x - 158, 20, RCUi.INK)
	draw_string(RCUi.font(600), Vector2(136, 82), "%d CPU" % _cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RCUi.AMBER)
	if _left >= RCStash.MOST:
		RCUi.hazard(self, Rect2(size.x - 96, 70, 74, 12), _slide * 30.0)
	else:
		draw_string(RCUi.font(700), Vector2(size.x - 122, 82), "%d LEFT" % _left, HORIZONTAL_ALIGNMENT_RIGHT, 100, 18, Color.WHITE if _left else RCUi.RED)

func _draw_window() -> void:
	_window.draw_rect(Rect2(Vector2.ZERO, WINDOW.size), RCUi.RECESS)
	var gone := ease(_slide, 0.25)
	for i in 2:
		if _icons[i] and (i == 0 or gone < 1.0):
			_window.draw_texture_rect(_icons[i], Rect2(6, (1.0 - gone) * WINDOW.size.y - i * WINDOW.size.y, 100, 100), false)
