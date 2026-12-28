class_name RCModeCards
extends Control
## The modes to pick from: leaning cards side by side, like the tabs along the top of home. The chosen one opens up over the others,
## its picture comes to life and it says what it's about. Click one, or go along them with the keys.

signal chosen(mode: int)
signal played ## The chosen one was clicked twice.

const LEAN := 96.0
const GAP := 16.0
const OFF := LEAN + 24.0 # how far off the screen's left the first one starts, so its lean's never seen, even when it shakes
const MARGIN := 48.0 # from there to what's on it
const OPEN := 2.7 # how much wider the chosen one is
const EACH := 5.5 # seconds each picture's up
const FADE := 1.1

var at := 0
var _cards: Array[Card] = []
var _wide: Array[float] = []
var _over := -1
var _since := 10.0 # seconds since they came in
var _look := Vector2.ZERO # how far off the middle the mouse is, eased

func _init() -> void:
	focus_mode = FOCUS_NONE
	for i in RCModes.LIST.size():
		var card := Card.new(i)
		_cards.append(card)
		_wide.append(OPEN if i == at else 1.0)
		add_child(card)
	mouse_exited.connect(func() -> void: _over = -1)

func arrive() -> void:
	_since = 0.0
	for card in _cards:
		card.load_pictures()

func pick(to: int) -> void:
	to = clampi(to, 0, _cards.size() - 1)
	if to == at:
		return
	at = to
	_cards[at].sweep = 0.0
	RCSound.menu("slide")
	chosen.emit(at)

## Shakes the chosen one, to say no.
func refuse() -> void:
	_cards[at].shake = 1.0

func _card_at(where: Vector2) -> int:
	for i in _cards.size():
		var on := where - _cards[i].position
		var down := on.y / maxf(size.y, 1.0)
		if down >= 0.0 and down <= 1.0 and on.x > LEAN * (1.0 - down) and on.x < _cards[i].size.x - LEAN * down:
			return i
	return -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _card_at(event.position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if over >= 0 else CURSOR_ARROW
			if over >= 0:
				RCSound.menu("point")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var on := _card_at(event.position)
		if on >= 0:
			if on == at and event.double_click:
				played.emit()
			pick(on)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_since += delta
	var soon := 1.0 - exp(-11.0 * delta)
	var all := 0.0
	for i in _cards.size():
		_wide[i] = lerpf(_wide[i], OPEN if i == at else 1.18 if i == _over else 1.0, soon)
		all += _wide[i]
	var mouse := (get_local_mouse_position() / size.max(Vector2.ONE) - Vector2(0.5, 0.5)).clampf(-0.6, 0.6)
	_look = _look.lerp(mouse, 1.0 - exp(-4.0 * delta))
	# They overlap by the lean, so the gap between two is the same all the way down.
	var room := size.x - OFF - LEAN - GAP * (_cards.size() - 1)
	var x := 0.0
	for i in _cards.size():
		var card := _cards[i]
		var wide := room * _wide[i] / all + (OFF if i == 0 else 0.0)
		var come := clampf((_since - 0.07 * i) / 0.42, 0.0, 1.0)
		come = 1.0 - pow(1.0 - come, 4.0)
		card.position = Vector2(x + 14.0 * card.shake * sin(card.shake * 26.0), (1.0 - come) * 260.0)
		card.modulate.a = come
		card.size = Vector2(wide + LEAN, size.y)
		card.open = move_toward(card.open, float(i == at), delta / 0.26)
		card.warm = move_toward(card.warm, float(i == _over), delta / 0.12)
		card.move(delta, _look)
		x += wide + GAP

class Card extends Control:
	var mode: Dictionary
	var open := 0.0 # 1 is chosen
	var warm := 0.0 # pointed at
	var shake := 0.0
	var sweep := -1.0
	var _number := 0
	var _picture := ColorRect.new()
	var _look := ShaderMaterial.new()
	var _shots: Array = []
	var _time := 0.0
	var _said := 0.0 # how much of what it says has faded in

	func _init(number: int) -> void:
		_number = number
		mode = RCModes.LIST[number]
		open = float(number == 0)
		mouse_filter = MOUSE_FILTER_IGNORE
		_look.shader = preload("res://build/mode_card.gdshader")
		_look.set_shader_parameter("lean", LEAN)
		_look.set_shader_parameter("shut", float(mode.has("shut")))
		_picture.material = _look
		_picture.mouse_filter = MOUSE_FILTER_IGNORE
		_picture.show_behind_parent = true
		add_child(_picture)
		_picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	func load_pictures() -> void:
		_shots = RCModes.pictures(mode)
		_time = 0.0

	func move(delta: float, look: Vector2) -> void:
		if not _shots:
			return
		_time += delta * lerpf(0.0, 1.0, open)
		shake = move_toward(shake, 0.0, delta / 0.35)
		if sweep >= 0.0:
			sweep += delta / 0.55
			if sweep > 1.2:
				sweep = -1.0
		_said = move_toward(_said, float(open > 0.75), delta / (0.25 if open > 0.75 else 0.08))
		var now := int(_time / EACH)
		_look.set_shader_parameter("one", _shots[now % _shots.size()])
		_look.set_shader_parameter("two", _shots[(now + 1) % _shots.size()])
		_look.set_shader_parameter("blend", smoothstep(EACH - FADE, EACH, fmod(_time, EACH)) if _shots.size() > 1 else 0.0)
		_look.set_shader_parameter("size", size)
		_look.set_shader_parameter("zoom", 1.24 + 0.03 * sin(_time * 0.35) + 0.03 * warm * (1.0 - open))
		_look.set_shader_parameter("pan", look * Vector2(0.022, 0.016) + Vector2(0.008 * sin(_time * 0.23), 0.075)) # up a little, clear of the lettering
		_look.set_shader_parameter("lit", lerpf(0.0 + 0.45 * warm, 1.0, open))
		_look.set_shader_parameter("sweep", sweep)
		_look.set_shader_parameter("soft", 1.0 / maxf(get_global_transform_with_canvas().get_scale().x, 0.01))
		queue_redraw()

	## Its left edge, this far down.
	func _left(y: float) -> float:
		return LEAN * (1.0 - y / size.y)

	## Where what's on it starts, this far down: so far in from its left edge, or straight down the screen's margin on the first.
	func _start(y: float, inset := 28.0) -> float:
		return OFF + MARGIN if _number == 0 else _left(y) + inset

	## How much of its width is on the screen, less the lean.
	func _across() -> float:
		return size.x - LEAN - (OFF if _number == 0 else 0.0)

	func _draw() -> void:
		var edge := RCUi.EDGE.lerp(RCUi.CYAN, warm * 0.8).lerp(RCUi.AMBER if mode.ready else RCUi.HAZARD.darkened(0.2), open)
		var shape := PackedVector2Array([Vector2(LEAN, 0), Vector2(size.x, 0), Vector2(size.x - LEAN, size.y), Vector2(0, size.y), Vector2(LEAN, 0)])
		# A metal frame, with the picture set into it.
		draw_polyline(shape, RCUi.FRAME.lightened(0.10 + 0.06 * open), 15.0, true)
		var inner := PackedVector2Array([Vector2(LEAN + 6.5, 7.5), Vector2(size.x - 9.5, 7.5), Vector2(size.x - LEAN - 6.5, size.y - 7.5), Vector2(9.5, size.y - 7.5)])
		draw_polyline(inner + PackedVector2Array([inner[0]]), Color(0, 0, 0, 0.8), 2.5, true)
		draw_line(inner[3] + Vector2(0, 2.5), inner[2] + Vector2(0, 2.5), Color(1, 1, 1, 0.16), 1.5, true)
		draw_polyline(shape, edge, 2.0 + open, true)
		if open > 0.0: # a light along its foot
			var long := (size.x - LEAN) * open
			draw_line(Vector2(0, size.y), Vector2(long, size.y), Color(edge, 0.35), 12.0, true)
			draw_line(Vector2(0, size.y), Vector2(long, size.y), edge.lightened(0.4), 4.0, true)
		_draw_tag()
		# Its name grows and rises to make room for the rest.
		var named := RCUi.font(700, 88)
		var full := named.get_string_size(mode.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		var fits := minf((_across() - 56.0) / full, 1.0)
		var big := minf(lerpf(0.50, 1.0, open), fits)
		var y := lerpf(size.y - 34.0, size.y - 158.0, open)
		var x := _start(y)
		draw_set_transform(Vector2(x, y), 0.0, Vector2.ONE * big)
		draw_string(named, Vector2(0, 3), mode.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(0, 0, 0, 0.55))
		draw_string(named, Vector2.ZERO, mode.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(0.72, 0.78, 0.82).lerp(Color.WHITE, maxf(open, warm)))
		draw_set_transform(Vector2.ZERO)
		if _said > 0.0:
			_draw_about(y)

	func _draw_tag() -> void:
		var says: String = mode.tag
		var wide := RCUi.font(700).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 30.0
		var tall := 28.0
		var y := 24.0
		var x := _start(y, 24.0)
		var slip := LEAN * tall / size.y
		var back := RCUi.CYAN if mode.ready else RCUi.HAZARD
		draw_colored_polygon(PackedVector2Array([Vector2(x + slip, y), Vector2(x + wide + slip, y), Vector2(x + wide, y + tall), Vector2(x, y + tall)]), back.lerp(RCUi.FRAME, 0.35 * (1.0 - maxf(open, warm))))
		draw_string(RCUi.font(700), Vector2(x + 16, y + 19.5), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, RCUi.INK)

	func _draw_about(y: float) -> void:
		var ink := Color(1, 1, 1, _said)
		var x := _start(y + 40.0) + (1.0 - _said) * 30.0
		draw_multiline_string(RCUi.font(500), Vector2(x, y + 36.0), mode.about, HORIZONTAL_ALIGNMENT_LEFT, minf(_across() - 80.0, 640.0), 19, 2, Color(0.84, 0.88, 0.91, _said))
		x = _start(size.y - 40.0) + (1.0 - _said) * 50.0
		for fact: String in mode.facts:
			var wide := RCUi.font(700).get_string_size(fact, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 26.0
			if x + wide > size.x - LEAN:
				break
			var chip := Rect2(x, size.y - 62.0, wide, 32)
			RCUi.metal(self, PackedVector2Array([chip.position + Vector2(4, 0), Vector2(chip.end.x + 4, chip.position.y), chip.end - Vector2(4, 0), Vector2(x - 4, chip.end.y)]), RCUi.FRAME.lightened(0.16), RCUi.FRAME.darkened(0.1), 0.0, _said)
			draw_string(RCUi.font(700), chip.position + Vector2(13, 21.5), fact, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
			x += wide + 8.0
