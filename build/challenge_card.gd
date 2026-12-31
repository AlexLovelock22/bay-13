class_name RCChallengeCard
extends Control
## Today's challenges (build/challenges.gd). They slide out of the garage's rail when its trophy's clicked. After a match they come
## out by themselves, once they can be seen, and what's been done runs up from where it was.

signal swap(slot: int)

const WIDE := 564.0
const LEAN := RCBattleDoor.LEAN / RCBattleDoor.BIG.y # its right side leans as doors do
const TOP := 26.0 # above the first
const ROW := 76.0
const FOOT := 54.0
const LEFT := 40.0
const RIGHT := 436.0 # where what they pay is lined up to
const FILL := 1.1 # seconds for one to run up
const STAYS := 3.5 # and how long they're out for after that, if nobody asked for them
const GREEN := Color("7fd89b")
const QUIET := Color("a4adb4")
const ICONS := { win = "win", finish = "play", kills = "kill", worth = "kill", mended = "health" }

var can_run := func() -> bool: return true ## Whether there's nothing over it.
var _in := Control.new() # what slides
var _is_out := false
var _slid := 0.0
var _goes_in := -1.0 # seconds, if it came out by itself
var _shown := {} # key -> how much of it is, and from and since when it's been going up
var _lit := {} # key -> how bright it still is from having just been done
var _version := -1
var _minute := -1
var _swaps: Array[Button] = []

func _init() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_in.mouse_filter = MOUSE_FILTER_IGNORE
	_in.draw.connect(_draw_all)
	_in.hide()
	add_child(_in)
	for i in 3:
		var button := Button.new()
		button.text = "Swap"
		button.tooltip_text = "Change it for another one. You can do that once a day"
		button.focus_mode = FOCUS_NONE
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.add_theme_font_override("font", RCUi.font(600))
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color("8fdcff"))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.pressed.connect(func() -> void:
			RCSound.menu("press")
			if i < RCChallenges.today.size():
				swap.emit(RCChallenges.today[i].slot))
		_in.add_child(button)
		_swaps.append(button)
	_fit()

func is_out() -> bool:
	return _is_out

## How far out, from 0 to 1.
func slid() -> float:
	return _slid if is_visible_in_tree() else 0.0

func slide(out: bool) -> void:
	_goes_in = -1.0
	if out == _is_out:
		return
	_is_out = out
	RCSound.menu("open" if out else "close")

func _fit() -> void:
	var all := RCChallenges.today
	size = Vector2(WIDE, TOP + ROW * all.size() + FOOT)
	_in.size = size
	for i in _swaps.size():
		_swaps[i].visible = i < all.size() and RCChallenges.can_swap and not all[i].paid
		_swaps[i].size = Vector2(52, 24)
		_swaps[i].position = Vector2(RIGHT - 47.0, TOP + ROW * i + 31)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _version != RCChallenges.version:
		_version = RCChallenges.version
		var kept := {}
		for one in RCChallenges.today: # what's new is as it is, and what was here already goes up to it
			kept[one.key] = _shown.get(one.key, float(one.done))
		_shown = kept
		_fit()
		_in.queue_redraw()
	@warning_ignore("integer_division")
	var minute := RCChallenges.left() / 60
	if minute != _minute:
		_minute = minute
		_in.queue_redraw()
	if _slid != float(_is_out):
		_slid = lerpf(_slid, float(_is_out), 1.0 - exp(-13.0 * delta))
		if absf(_slid - float(_is_out)) < 0.002:
			_slid = float(_is_out)
		_in.position.x = (_slid - 1.0) * WIDE
		_in.visible = _slid > 0.0
		_in.queue_redraw()
	for key: String in _lit.keys():
		_lit[key] -= delta * 0.8
		if _lit[key] <= 0.0:
			_lit.erase(key)
		_in.queue_redraw()
	if not can_run.call():
		return
	var due := RCChallenges.today.filter(func(one: Dictionary) -> bool: return _shown.get(one.key, float(one.done)) != one.done)
	if due and not _is_out:
		slide(true)
		_goes_in = STAYS
	if not due and _goes_in >= 0.0:
		_goes_in -= delta
		if _goes_in < 0.0:
			slide(false)
	if _slid < 0.95:
		return
	for one: Dictionary in due:
		_shown[one.key] = move_toward(_shown[one.key], one.done, one.many * minf(delta, 1.0 / 30.0) / FILL)
		if _shown[one.key] == one.done:
			RCSound.menu("press")
			if one.paid:
				_lit[one.key] = 1.0
				RCSound.play("menu_set", RCSound.BAY, 0.7, 1.2)
		_in.queue_redraw()

func _draw_all() -> void:
	var all := RCChallenges.today
	if not all:
		return
	var tall := size.y
	_in.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(WIDE - tall * LEAN, 0), Vector2(WIDE, tall), Vector2(0, tall)]), Color("1a1e22"))
	_in.draw_line(Vector2(WIDE - tall * LEAN, 0), Vector2(WIDE, tall), Color("1a1e22"), 2.0, true)
	for i in all.size():
		var one := all[i]
		# One after another, each a little behind the last.
		var here := clampf(_slid * 1.9 - 0.5 - i * 0.2, 0.0, 1.0)
		here = 1.0 - pow(1.0 - here, 3.0)
		var y := TOP + ROW * i
		_in.draw_set_transform(Vector2((here - 1.0) * 34.0, y))
		_swaps[i].modulate.a = here
		var done: float = _shown.get(one.key, float(one.done))
		var is_done: bool = one.paid and done >= one.done
		var lit: float = _lit.get(one.key, 0.0)
		if lit > 0.0:
			_in.draw_rect(Rect2(0, -8, RIGHT + 16.0, ROW - 6), Color(RCUi.AMBER, 0.28 * lit))
		var ink := Color(Color.WHITE, here * (0.6 if is_done else 1.0))
		var middle := Vector2(LEFT + 24, 26)
		RCIcons.ring(_in, middle, 24.0, clampf(done / one.many, 0.0, 1.0) * here, Color(GREEN if is_done else Color("8fdcff"), here))
		var icon: String = ICONS.get(RCChallenges.ALL.get(one.key, {}).get("what", ""), "kill")
		RCIcons.draw(_in, "tick" if is_done else icon, middle, 25.0, Color(GREEN, here) if is_done else ink)
		var from := LEFT + 68.0
		var room := RIGHT - from - 76.0 # clear of what it pays
		var big := 20
		while big > 17 and RCUi.font(550).get_string_size(one.says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > room:
			big -= 1
		var is_long: bool = RCUi.font(550).get_string_size(one.says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > room # over two lines, then
		_in.draw_multiline_string(RCUi.font(550), Vector2(from, 13 if is_long else 23), one.says, HORIZONTAL_ALIGNMENT_LEFT, room, big, 2, ink)
		_in.draw_string(RCUi.font(500), Vector2(from, 54 if is_long else 45), "Paid" if is_done else RCChallenges.told(done, one), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(QUIET, here))
		if not is_done:
			_price(one.bolts, 16, here)
	_in.draw_set_transform(Vector2.ZERO)
	var low := TOP + ROW * all.size()
	var got := all.all(func(one: Dictionary) -> bool: return one.paid)
	_in.draw_line(Vector2(LEFT, low - 8), Vector2(RIGHT, low - 8), Color(1, 1, 1, 0.10), 1.0)
	@warning_ignore("integer_division")
	var again := "New in %d h" % (_minute / 60) if _minute >= 60 else "New in %d min" % maxi(_minute, 1)
	_in.draw_string(RCUi.font(550), Vector2(LEFT, low + 21), "All three done. %s" % again if got else "All three pay more, and tech points", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GREEN if got else QUIET)
	if not got:
		_price(RCChallenges.bonus, low + 15, 1.0)

# Cores, up against the right.
func _price(many: int, y: float, seen: float) -> void:
	var says := RCCoin.spaced(many)
	var long := RCUi.font(650).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_in.draw_string(RCUi.font(650), Vector2(RIGHT - long, y + 7), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, seen))
	RCCoin.draw(_in, RCCoin.BOLTS, Vector2(RIGHT - long - 17.0, y), 10.0, seen)
