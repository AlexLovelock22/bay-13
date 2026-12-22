class_name RCKeyHints
extends Control
## The controls along the bottom, as keys that go down when you press them.

## Rows of: the keys (what's on each, and which it is; mouse buttons are strings), what they do.
const ROWS := [
	[[[["LMB", "1"]], "Place, hold to repeat"], [[["RMB", "2"]], "Remove"], [[["MMB", "3"]], "Copy"], [[["R", KEY_R]], "Turn, or wheel"], [[["M", KEY_M]], "Mirror"],
		[[[".", KEY_PERIOD], [",", KEY_COMMA]], "Raise / lower"], [[["Q", KEY_Q]], "Inventory"], [[["G", KEY_G]], "Garage"], [[["CTRL", KEY_CTRL], ["Z", KEY_Z], ["Y", KEY_Y]], "Undo / redo"]],
	[[[["W", KEY_W], ["A", KEY_A], ["S", KEY_S], ["D", KEY_D]], "Move"], [[["SPACE", KEY_SPACE], ["SHIFT", KEY_SHIFT]], "Up / down"], [[["DEL", KEY_DELETE]], "Delete robot"], [[["F2", KEY_F2]], "Test robot"],
		[[["T", KEY_T]], "Test area"], [[["SHIFT", KEY_SHIFT], ["T", KEY_T]], "River map"], [[["N", KEY_N]], "Multiplayer"]],
]
const TALL := 24.0
const APART := 34.0
const SIZE := 14

var _down := {} # which -> how far down it is, 0 to 1
var _widths: Array[float] = []

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for row: Array in ROWS:
		var wide := -17.0
		for hint: Array in row:
			for key: Array in hint[0]:
				_down[key[1]] = 0.0
				wide += _cap(key[0]) + 3.0
			wide += _long(hint[1]) + 21.0
		_widths.append(wide)
	custom_minimum_size = Vector2(_widths.max(), APART * ROWS.size())

static func _long(says: String) -> float:
	return RCUi.font(500).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x

static func _cap(says: String) -> float:
	return maxf(TALL, RCUi.font(700).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var changed := false
	for key: Variant in _down:
		var pressed := Input.is_mouse_button_pressed(int(key)) if key is String else Input.is_physical_key_pressed(key)
		var now := move_toward(_down[key], float(pressed), delta * (20.0 if pressed else 6.0))
		if now != _down[key]:
			_down[key] = now
			changed = true
	if changed:
		queue_redraw()

func _draw() -> void:
	for i in ROWS.size():
		var x := (size.x - _widths[i]) / 2.0
		var y := i * APART
		for hint: Array in ROWS[i]:
			var lit := 0.0
			for key: Array in hint[0]:
				var down: float = _down[key[1]]
				var wide := _cap(key[0])
				draw_style_box(RCUi.box(Color(0.03, 0.035, 0.04, 0.9), Color.TRANSPARENT, 0, 5), Rect2(x, y + 2, wide, TALL + 2))
				var top := Rect2(x, y + 3.0 * down, wide, TALL)
				draw_style_box(RCUi.box(RCUi.ARMOUR.darkened(0.12).lerp(RCUi.CYAN, down), Color.TRANSPARENT, 0, 5), top)
				draw_string(RCUi.font(700), top.position + Vector2(0, 17), key[0], HORIZONTAL_ALIGNMENT_CENTER, wide, 13, RCUi.INK)
				x += wide + 3.0
				lit = maxf(lit, down)
			x += 4.0
			var at := Vector2(x, y + 17)
			draw_string_outline(RCUi.font(500), at, hint[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 5, Color(0, 0, 0, 0.7))
			draw_string(RCUi.font(500), at, hint[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(0.86, 0.89, 0.91).lerp(RCUi.CYAN, lit))
			x += _long(hint[1]) + 17.0
