class_name RCKeyHints
extends Control
## The controls along the bottom, as keys that go down when you press them. Just a few, unless the settings say all of them or none.

## Rows of: the controls (or a key), what they do. Their keys come from build/keys.gd.
const FEW := [[[["inventory"], "Inventory"], [["accent"], "Accent colour"], [["garage"], "Garage"], [["test_area"], "Test area"], [["multiplayer"], "Multiplayer"], [[KEY_ESCAPE], "Settings and all controls"]]]
const ALL := [
	[[["place"], "Place, hold to repeat"], [["remove"], "Remove"], [["copy"], "Copy"], [["turn"], "Turn"], [["mirror"], "Mirror"], [["raise", "lower"], "Raise / lower"],
		[["slide_ahead", "slide_back", "slide_left", "slide_right"], "Move robot"], [["centre"], "Centre"], [["undo", "redo"], "Undo / redo"]],
	[[["fly_ahead", "fly_left", "fly_back", "fly_right"], "Move"], [["fly_up", "fly_down"], "Up / down"], [["inventory"], "Inventory"], [["accent"], "Accent colour"], [["garage"], "Garage"], [["delete"], "Delete robot"],
		[["test_robot"], "Test robot"], [["test_area"], "Test area"], [["multiplayer"], "Multiplayer"]],
]
const TALL := 18.0
const APART := 26.0
const SIZE := 12
const CAP_SIZE := 11

var only := [] ## Rows to show in place of those, whatever the settings say.
var _down := {} # key -> how far down it is, 0 to 1
var _widths: Array[float] = []
var _rows: Array[Array] = [] # as above, but with the keys
var _version := -1
var _many := ""

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_lay_out()

func _lay_out() -> void:
	_version = RCKeys.version
	_many = RCSettings.value("hints")
	visible = _many != "off" or not only.is_empty()
	var rows: Array = only if only else ALL if _many == "all" else FEW
	_down.clear()
	_widths.clear()
	_rows.clear()
	for row: Array in rows:
		var wide := -17.0
		var hints := []
		for hint: Array in row:
			var keys := []
			for what: Variant in hint[0]:
				for code: int in [what] if what is int else RCKeys.keys(what) if what == "turn" else [RCKeys.keys(what)[0] if RCKeys.keys(what)[0] else RCKeys.keys(what)[1]]:
					for key: int in RCKeys.caps(code):
						if not key in keys: # Ctrl once, for undo and redo
							keys.append(key)
			if not keys: # it isn't on any
				continue
			for key: int in keys:
				_down[key] = 0.0
				wide += _cap(RCKeys.cap(key)) + 3.0
			wide += _long(hint[1]) + 21.0
			hints.append([keys, hint[1]])
		_rows.append(hints)
		_widths.append(wide)
	custom_minimum_size = Vector2(_widths.max(), APART * rows.size())
	queue_redraw()

static func _long(says: String) -> float:
	return RCUi.font(500).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x

static func _cap(says: String) -> float:
	return maxf(TALL, RCUi.font(700).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, CAP_SIZE).x + 11.0)

func _process(delta: float) -> void:
	if _version != RCKeys.version or _many != RCSettings.value("hints"):
		_lay_out()
	if not is_visible_in_tree():
		return
	var changed := false
	for key: int in _down:
		var pressed := RCKeys._is_down(key)
		var now := move_toward(_down[key], float(pressed), delta * (20.0 if pressed else 6.0))
		if now != _down[key]:
			_down[key] = now
			changed = true
	if changed:
		queue_redraw()

func _draw() -> void:
	for i in _rows.size():
		var x := (size.x - _widths[i]) / 2.0
		var y := i * APART
		for hint: Array in _rows[i]:
			var lit := 0.0
			for key: int in hint[0]:
				var down: float = _down[key]
				var says := RCKeys.cap(key)
				var wide := _cap(says)
				draw_style_box(RCUi.box(Color(0.03, 0.035, 0.04, 0.9), Color.TRANSPARENT, 0, 5), Rect2(x, y + 2, wide, TALL + 2))
				var top := Rect2(x, y + 3.0 * down, wide, TALL)
				draw_style_box(RCUi.box(RCUi.ARMOUR.darkened(0.12).lerp(RCUi.CYAN, down), Color.TRANSPARENT, 0, 5), top)
				draw_string(RCUi.font(700), top.position + Vector2(0, 13), says, HORIZONTAL_ALIGNMENT_CENTER, wide, CAP_SIZE, RCUi.INK)
				x += wide + 3.0
				lit = maxf(lit, down)
			x += 4.0
			var at := Vector2(x, y + 13)
			draw_string_outline(RCUi.font(500), at, hint[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 4, Color(0, 0, 0, 0.7))
			draw_string(RCUi.font(500), at, hint[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(0.86, 0.89, 0.91).lerp(RCUi.CYAN, lit))
			x += _long(hint[1]) + 17.0
