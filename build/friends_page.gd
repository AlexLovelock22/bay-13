class_name RCFriendsPage
extends Control
## The FRIENDS page, over the whole screen beside the rail: your platoon in its seats along the top, your friends and whoever wants to be one under them, and whoever you've
## picked down the right, with what you've said to each other. build/friends.gd knows who they are, and build/chat.gd what's been said.

const GREEN := Color(0.45, 0.95, 0.55)
const MOST := 4 # in a platoon (accounts/Platoons.cs)
const EDGE := RCPartSheet.EDGE
const LONG := RCPartSheet.LONG
const QUIET := RCPartSheet.QUIET
const LAMP := Color("ffc872")
const PAPER := Color("eef1f3")
const LEFT := 52.0 # from the rail
const SEATS := 190.0 # how tall those are
const LEAN := 24.0
const TALK := 254.0 # where what's been said starts

## A plate with a word on it, leaning as everything does.
class Press extends Button:
	var says := ""
	var color := Color.TRANSPARENT # of the plate, if it's more than a shade lighter than what's behind it
	var big := 17
	var _warm := 0.0

	func _init(tall := 36.0, to_big := 17) -> void:
		RCForge._blank(self)
		mouse_filter = Control.MOUSE_FILTER_PASS # so the wheel gets to the list
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		custom_minimum_size.y = tall
		big = to_big
		button_down.connect(func() -> void: RCSound.menu("press"))

	func set_to(to_says: String, to_color := Color.TRANSPARENT) -> void:
		if says == to_says and color == to_color:
			return
		says = to_says
		color = to_color
		custom_minimum_size.x = RCUi.font(650).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + big * 2.0
		queue_redraw()

	func _process(delta: float) -> void:
		var warm := move_toward(_warm, float(is_hovered() and not disabled), delta / 0.12)
		if warm != _warm:
			_warm = warm
			queue_redraw()

	func _draw() -> void:
		var lean := size.y * 0.2
		var plain := color.a == 0.0
		var plate := PackedVector2Array([Vector2.ZERO, Vector2(size.x - lean, 0), size, Vector2(0, size.y)])
		draw_colored_polygon(plate, Color(1, 1, 1, lerpf(0.09, 0.18, _warm)) if plain else color.lerp(Color.WHITE, 0.35 * _warm))
		var ink := Color("d5dbdf").lerp(Color.WHITE, _warm) if plain else RCUi.INK
		draw_string(RCUi.font(650), Vector2(0, size.y / 2.0 + big * 0.36 + float(button_pressed)), says, HORIZONTAL_ALIGNMENT_CENTER, size.x - lean * 0.6, big, Color(ink, 0.4 if disabled else 1.0))

## Somebody. Click it to pick them, and there can be buttons on its right.
class Row extends Button:
	var named := ""
	var about := ""
	var lamp := Color.TRANSPARENT
	var chosen := false
	var unread := 0
	var _buttons := HBoxContainer.new()
	var _made := []
	var _warm := 0.0
	var _lit := 0.0

	func _init() -> void:
		RCForge._blank(self)
		custom_minimum_size.y = 62
		mouse_filter = Control.MOUSE_FILTER_PASS # so the wheel gets to the list
		_buttons.alignment = BoxContainer.ALIGNMENT_END
		_buttons.add_theme_constant_override("separation", 6)
		_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_buttons)
		_buttons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
		resized.connect(queue_redraw)

	## Offers are [what it says, what it does, whether it's the main one].
	func fill(to_named: String, to_about: String, to_lamp: Color, to_chosen: bool, offers: Array, to_unread := 0) -> void:
		unread = to_unread
		named = to_named
		about = to_about
		lamp = to_lamp
		chosen = to_chosen
		var says := offers.map(func(one: Array) -> String: return one[0])
		if says != _made: # they're kept otherwise, as one may be being pressed
			_made = says
			for old in _buttons.get_children():
				_buttons.remove_child(old)
				old.queue_free()
			for one: Array in offers:
				var button := Press.new()
				button.set_to(one[0], PAPER if one[2] else Color.TRANSPARENT)
				button.pressed.connect(one[1])
				_buttons.add_child(button)
		queue_redraw()

	func _process(delta: float) -> void:
		var was := [_warm, _lit]
		_warm = move_toward(_warm, float(is_hovered()), delta / 0.12)
		_lit = move_toward(_lit, float(chosen), delta / 0.15)
		if was != [_warm, _lit]:
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(0, size.y - 1.0, size.x, 1.0), Color(1, 1, 1, 0.06))
		var back := Color(1, 1, 1, 0.05 * _warm + 0.08 * _lit)
		var none := Color(back, 0.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([back, none, none, back]))
		draw_rect(Rect2(0, 0, 4, size.y), Color(LAMP, _lit))
		var x := 20.0
		if lamp.a > 0.0:
			draw_circle(Vector2(26, 23), 5.0, lamp, true, -1.0, true)
			x = 46.0
		var room := size.x - x - 24.0 - _buttons.get_combined_minimum_size().x
		var called := RCMatchHud.fitted(named, 21, room - (34.0 if unread else 0.0))
		draw_string(RCUi.font(600), Vector2(x, 30 if about else 38), called, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE if lamp != RCUi.EDGE or chosen else Color("c3cace"))
		if unread:
			var at := Vector2(x + RCUi.font(600).get_string_size(called, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 20.0, 23)
			draw_circle(at, 10.5, LAMP, true, -1.0, true)
			draw_string(RCUi.font(700), at + Vector2(-10, 5), str(unread) if unread < 10 else "9+", HORIZONTAL_ALIGNMENT_CENTER, 20, 14, RCUi.INK)
		draw_string(RCUi.font(500), Vector2(x, 51), RCMatchHud.fitted(about, 16, room, 500), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, QUIET)

## One of the platoon's seats, with somebody in it or its shutter half down. Click it to pick them, and whoever leads can send them away.
class Seat extends Button:
	signal sent_away

	var who := {}
	var about := ""
	var lamp := Color.TRANSPARENT
	var chosen := false
	var first := false
	var picture: Texture2D
	var _away := Button.new()
	var _shut := 1.0 # how far down its shutter is
	var _warm := 0.0

	func _init() -> void:
		RCForge._blank(self)
		clip_contents = true
		RCForge._blank(_away)
		_away.size = Vector2(38, 38)
		_away.draw.connect(func() -> void: # a cross
			var ink := Color.WHITE if _away.is_hovered() else QUIET
			for way: Vector2 in [Vector2(6, 6), Vector2(6, -6)]:
				_away.draw_line(_away.size / 2.0 - way, _away.size / 2.0 + way, ink, 2.5, true))
		_away.pressed.connect(func() -> void:
			RCSound.menu("press")
			sent_away.emit())
		add_child(_away)

	func _has_point(at: Vector2) -> bool:
		var off := LEAN * at.y / size.y
		return at.y >= 0.0 and at.y <= size.y and at.x >= (0.0 if first else off) and at.x <= size.x - LEAN + off

	func fill(to_who: Dictionary, to_about := "", to_lamp := Color.TRANSPARENT, to_chosen := false, away := "") -> void:
		who = to_who
		about = to_about
		lamp = to_lamp
		chosen = to_chosen
		disabled = who.is_empty()
		mouse_default_cursor_shape = CURSOR_ARROW if disabled else CURSOR_POINTING_HAND
		_away.visible = away != ""
		_away.tooltip_text = away
		queue_redraw()

	func _process(delta: float) -> void:
		var was := [_shut, _warm]
		_shut = move_toward(_shut, float(who.is_empty()), delta / 0.3)
		_warm = move_toward(_warm, float(is_hovered() and not disabled), delta / 0.12)
		if was != [_shut, _warm]:
			queue_redraw()

	func _band(top: float, bottom: float) -> PackedVector2Array:
		var a := LEAN * top / size.y
		var b := LEAN * bottom / size.y
		return PackedVector2Array([Vector2(0.0 if first else a, top), Vector2(size.x - LEAN + a, top), Vector2(size.x - LEAN + b, bottom), Vector2(0.0 if first else b, bottom)])

	func _draw() -> void:
		_away.position = Vector2(size.x - LEAN - 38.0, 6)
		var tier: int = who.get("tier", 0)
		var color := RCTiers.colour(tier) if tier else QUIET
		var there := 1.0 - _shut
		draw_polygon(_band(0, size.y), RCUi.shade(Color("12161a"), Color("171c20").lerp(color, 0.22 * there)))
		var middle := Vector2(size.x * 0.62, size.y * 0.42)
		if there > 0.0:
			var round_ := Vector2.ONE * size.y * 1.3
			draw_texture_rect(RCPartTile.glow(), Rect2(middle - round_ / 2.0, round_), false, Color(color, (0.22 + 0.2 * _warm) * there))
		if picture:
			var big := size.y * (0.92 + 0.05 * _warm)
			draw_texture_rect(picture, Rect2(middle - Vector2.ONE * big / 2.0, Vector2.ONE * big), false, Color(1, 1, 1, lerpf(1.0, 0.25, _shut)))
		if _shut > 0.0:
			RCLocker.slats(self, _band, maxf(size.y * 0.5 * _shut, 4.0))
		if who:
			draw_polygon(_band(size.y - 96.0, size.y), RCUi.shade(Color(0, 0, 0, 0), Color(0.03, 0.04, 0.05, 0.92))) # so they can be read
			var x := 22.0 if first else 40.0
			var room := size.x - x - 24.0
			draw_circle(Vector2(x + 5, size.y - 49), 5.0, lamp, true, -1.0, true)
			draw_string(RCUi.font(600), Vector2(x + 19, size.y - 42), RCMatchHud.fitted(who.name, 21, room - 19.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE)
			draw_string(RCUi.font(500), Vector2(x, size.y - 17), RCMatchHud.fitted(about, 16, room, 500), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, QUIET)
			if tier:
				draw_string(RCUi.font(750), Vector2(20, 34), str(tier), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, color)
		draw_colored_polygon(_band(size.y - (6.0 if chosen else 3.0), size.y), LAMP if chosen else Color(color, 0.7 * there + 0.12))

var _friends: RCFriends
var _chat: RCChat
var _shade := ColorRect.new()
var _dark := Control.new() # over that, behind everything
var _panel := Control.new() # everything but what's behind it
var _seats: Array[Seat] = []
var _orders := HBoxContainer.new()
var _platoon_says := RCUi.text(17, QUIET)
var _go := Press.new(46.0, 20)
var _quit := Press.new(46.0, 18)
var play: Callable ## What BATTLE and Ready do (RCLobby.play_together). Returns what went wrong, or "".
var waiting := false: ## In the queue.
	set(to):
		if waiting != to:
			waiting = to
			_tell()
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _rows := {} # what it's for -> the row, or heading
var _foot := Control.new() # how people are added
var _field := LineEdit.new()
var _add := Press.new(40.0, 18)
var _copy := Press.new(40.0, 18)
var _code := ""
var _says := RCUi.text(17, QUIET, 550)
var _side := Control.new() # whoever's picked
var _who := RCUi.text(38, Color.WHITE, 600)
var _doing := RCUi.text(18, QUIET, 550)
var _lamp := Color.TRANSPARENT
var _does := HBoxContainer.new()
var _talk := RichTextLabel.new() # what's been said
var _write := HBoxContainer.new()
var _message := LineEdit.new()
var _drafts := {} # who to -> what's been typed but not sent
var _loaded := 0 # whose messages those are
var _marking := false
var _complaint := RCComplaint.new()
var _offered := []
var _picked := 0 # whose number
var _tier := 1
var _sure := "" # which of its buttons has been pressed once
var _icons: Callable
var _keyed := []

## `icons` gives a part's picture.
func _init(friends: RCFriends, chat: RCChat, icons: Callable) -> void:
	_friends = friends
	_chat = chat
	_icons = icons

func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	_shade.material = ShaderMaterial.new()
	_shade.material.shader = preload("res://build/backdrop.gdshader")
	_shade.material.set_shader_parameter("light", RCInventory.LIGHT)
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_dark.mouse_filter = MOUSE_FILTER_IGNORE
	_dark.draw.connect(RCInventory.draw_dark.bind(_dark))
	_shade.add_child(_dark)
	_dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_panel)
	for i in range(MOST - 1, -1, -1): # each over the one after it
		var seat := Seat.new()
		seat.first = i == 0
		seat.pressed.connect(func() -> void:
			RCSound.menu("press")
			pick(seat.who.id))
		seat.sent_away.connect(func() -> void: _try(_friends.dismiss.bind(seat.who.id)))
		_seats.push_front(seat)
		_panel.add_child(seat)
	for piece: Control in [_orders, _scroll, _says, _foot, _side]:
		_panel.add_child(piece)
	_make_platoon()
	_make_list()
	_make_side()
	add_child(_complaint)
	_chat.heard.connect(_on_heard)
	_chat.changed.connect(func() -> void:
		if not _chat.works: # somebody else may sign in
			_drafts.clear()
			_message.clear()
			_picked = 0
			_loaded = 0
			_talk.clear()
		_tell())
	_friends.changed.connect(_tell)
	resized.connect(_place)

func _make_platoon() -> void:
	_orders.add_theme_constant_override("separation", 8)
	_platoon_says.size_flags_horizontal = SIZE_EXPAND_FILL
	_platoon_says.size_flags_vertical = SIZE_SHRINK_CENTER
	_platoon_says.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_go.pressed.connect(func() -> void: _try(play))
	_quit.set_to("Leave platoon")
	_quit.pressed.connect(func() -> void: _try(_friends.leave))
	for piece: Control in [_platoon_says, _go, _quit]:
		_orders.add_child(piece)

func _make_list() -> void:
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	RCLockers.thin(_scroll.get_v_scroll_bar())
	var room := MarginContainer.new()
	room.size_flags_horizontal = SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", 18)
	_scroll.add_child(room)
	_list.add_theme_constant_override("separation", 0)
	room.add_child(_list)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_says.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_foot.draw.connect(_draw_foot)
	_plain(_field)
	_field.placeholder_text = "Add by friend code"
	_field.max_length = 20
	_field.text_submitted.connect(func(_text: String) -> void: _on_add())
	_add.set_to("Add", PAPER)
	_add.pressed.connect(_on_add)
	_copy.set_to("Copy")
	_copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_code)
		_say("Copied. Send it to a friend, and they can add you with it."))
	for piece: Control in [_field, _add, _copy]:
		_foot.add_child(piece)

func _make_side() -> void:
	RCUi.loosen(_side)
	_side.mouse_filter = MOUSE_FILTER_IGNORE
	_side.draw.connect(_draw_side)
	_who.position = Vector2(EDGE, 104)
	_who.size = Vector2(LONG, 48)
	_doing.position = Vector2(EDGE + 22, 154)
	_does.position = Vector2(EDGE, 194)
	_does.add_theme_constant_override("separation", 6)
	_talk.position = Vector2(EDGE, TALK)
	_talk.bbcode_enabled = false # what they've typed is only ever letters
	_talk.scroll_following = true
	_talk.focus_mode = FOCUS_NONE
	RCLockers.thin(_talk.get_v_scroll_bar())
	_talk.add_theme_constant_override("line_separation", 6)
	_talk.add_theme_font_override("normal_font", RCUi.font(550))
	_talk.add_theme_font_size_override("normal_font_size", 19)
	_talk.add_theme_color_override("default_color", Color.WHITE)
	_plain(_message)
	_message.max_length = RCChat.LONGEST
	_message.size_flags_horizontal = SIZE_EXPAND_FILL
	_message.text_submitted.connect(func(_text: String) -> void: _on_send())
	_message.text_changed.connect(func(text: String) -> void: _drafts[_picked] = text)
	_write.add_theme_constant_override("separation", 6)
	_write.add_child(_message)
	var send := Press.new(48.0, 19)
	send.set_to("Send", PAPER)
	send.pressed.connect(_on_send)
	_write.add_child(send)
	for piece: Control in [_who, _doing, _does, _talk, _write]:
		_side.add_child(piece)

# Somewhere to type: a dark strip, with a line under it that lights up.
static func _plain(field: LineEdit) -> void:
	field.add_theme_font_override("font", RCUi.font(500))
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_color_override("font_placeholder_color", Color(QUIET, 0.7))
	field.add_theme_color_override("caret_color", LAMP)
	field.custom_minimum_size.x = 0
	for state: String in ["normal", "focus"]:
		var strip := StyleBoxFlat.new()
		strip.bg_color = Color(1, 1, 1, 0.07) if state == "normal" else Color.TRANSPARENT # the second's drawn over the first
		strip.border_width_bottom = 2
		strip.border_color = Color(1, 1, 1, 0.22) if state == "normal" else LAMP
		strip.content_margin_left = 14
		strip.content_margin_right = 10
		field.add_theme_stylebox_override(state, strip)

# --- Opening it ---

## Part is only there for the other pages. `follows` is for opening in place of another that had the bay out of focus already.
func open(_part := -1, follows := false) -> void:
	for seat in _seats:
		seat.picture = _icons.call(RCGrid.Part.PILOT)
	show()
	modulate.a = 1.0
	if not follows:
		RCUi.move(self, Tween.TRANS_LINEAR).tween_property(self, "modulate:a", 1.0, 0.12).from(0.0)
	RCInventory.dim(_shade, RCInventory.DIM if follows else RCInventory.LIGHT, RCInventory.LIGHT, 0.25)
	_place()
	_sure = ""
	_say("")
	_tell()
	_friends.look_on_steam()
	_scroll.scroll_vertical = 0
	RCInventory.bring_in(_pieces())

func _pieces() -> Array:
	return _seats.map(func(seat: Seat) -> Array: return [seat, Vector2(0, -SEATS - 20.0)]) + [[_orders, Vector2(0, 46)], [_scroll, Vector2(0, 46)], [_side, Vector2(660, 0)], [_foot, Vector2(0, 110)]]

## The first half of going from here to the inventory, which then takes over.
func clear_off() -> void:
	stop_typing()
	RCInventory.send_out(_pieces())
	RCInventory.dim(_shade, RCInventory.LIGHT, RCInventory.DIM, RCInventory.OUT)

func close() -> void:
	stop_typing()
	stop_reporting()
	_loaded = 0 # there may be more by next time
	hide()

## A code or a message is being typed, so the keys are letters.
func is_typing() -> bool:
	return visible and (_field.has_focus() or _message.has_focus())

func stop_typing() -> void:
	_field.release_focus()
	_message.release_focus()

func is_reporting() -> bool:
	return _complaint.visible

func stop_reporting() -> void:
	_complaint.hide()

func pick(id: int) -> void:
	_picked = id
	_sure = ""
	_message.release_focus()
	_message.text = _drafts.get(id, "")
	_loaded = 0
	_tell()

## The arrows aren't for choosing robots here, and Enter's for writing to whoever's picked.
func key(event: InputEventKey) -> bool:
	if RCKeys.is_it(event, "chat") and _write.visible:
		_message.grab_focus()
		return true
	return event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER] or RCKeys.is_it(event, "fly_left") or RCKeys.is_it(event, "fly_right")

## How many people want to be friends, or want you in their platoon, and how many messages there are to read.
func asks() -> int:
	return _friends.asking.size() + _friends.invited.size() + _friends.friends.reduce(func(sum: int, one: Dictionary) -> int: return sum + one.unread, 0)

## The tier of the robot that's out.
func set_tier(to: int) -> void:
	if to != _tier:
		_tier = to
		if visible:
			_tell()

## For a controller: brings it into sight.
func reveal(what: Control) -> void:
	if _scroll.is_ancestor_of(what): # the platoon doesn't scroll
		_scroll.ensure_control_visible(what)

## Where a controller starts.
func first() -> Control:
	for row: Control in _list.get_children():
		if row is Row:
			return row
	return _copy

func _process(_delta: float) -> void:
	var looks := [RCGamepad.used, RCKeys.version]
	if visible and looks != _keyed:
		_keyed = looks
		_side.queue_redraw()

# Laid out as the inventory is.
func _place() -> void:
	if size.x < 10.0:
		return
	var by := minf(size.y / 1080.0, size.x / 1500.0)
	var all := size / by
	var wide := all.x - RCSideRail.WIDE - RCPartSheet.WIDE - 34.0
	var from := RCSideRail.WIDE + LEFT
	var bottom := all.y - RCForge.Bench.TALL
	_panel.scale = Vector2.ONE * by
	_panel.size = all
	var each := (wide - LEAN) / MOST
	for i in MOST:
		_seats[i].position = Vector2(RCSideRail.WIDE + each * i, 0)
		_seats[i].size = Vector2(each + LEAN - 6.0, SEATS)
	_orders.position = Vector2(from, SEATS + 16)
	_orders.size = Vector2(wide - LEFT - 18.0, 48)
	var said := 52.0 if _says.visible else 0.0
	_says.position = Vector2(from, bottom - 52)
	_says.size = Vector2(wide - LEFT, 48)
	_scroll.position = Vector2(from, SEATS + 78)
	_scroll.size = Vector2(wide - LEFT, bottom - 14.0 - said - _scroll.position.y)
	_foot.position = Vector2(RCSideRail.WIDE, bottom)
	_foot.size = Vector2(wide, RCForge.Bench.TALL)
	_add.position = Vector2(wide - 34.0 - _add.custom_minimum_size.x, 12)
	_field.size = Vector2(minf(330.0, wide * 0.32), 40)
	_field.position = Vector2(_add.position.x - 6.0 - _field.size.x, 12)
	_copy.position = Vector2(336, 12)
	for button: Press in [_add, _copy]:
		button.size = button.custom_minimum_size
	_side.position = Vector2(all.x - RCPartSheet.WIDE, 0)
	_side.size = Vector2(RCPartSheet.WIDE, all.y)
	_write.position = Vector2(EDGE, all.y - 128.0)
	_write.size = Vector2(LONG, 48)
	_talk.size = Vector2(LONG, all.y - (148.0 if _write.visible else 80.0) - TALK)

func _draw_foot() -> void:
	var lean := RCForge.Bench.LEAN
	var big := _foot.size
	_foot.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(big.x - lean, 0), big, Vector2(0, big.y)]), Color("191d21"))
	_foot.draw_line(Vector2(big.x - lean, 0), big, Color("191d21"), 1.5, true)
	if _code:
		_foot.draw_string(RCUi.font(500), Vector2(LEFT, 39), "Your code", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, QUIET)
		_foot.draw_string(RCUi.font(650), Vector2(LEFT + 96, 40), _code, HORIZONTAL_ALIGNMENT_LEFT, 180, 23, Color.WHITE)

func _draw_side() -> void:
	RCPartSheet.draw_back(_side)
	if _who.text:
		_side.draw_circle(Vector2(EDGE + 7, 167), 6.0, _lamp if _lamp.a > 0.0 else RCUi.EDGE, true, -1.0, true)
		_side.draw_rect(Rect2(EDGE, TALK - 14.0, LONG, 1), Color(1, 1, 1, 0.1))
	else:
		var middle := Vector2(EDGE + LONG / 2.0, _side.size.y * 0.42)
		RCIcons.draw(_side, "friends", middle, 110.0, Color(QUIET, 0.35))
		_side.draw_string(RCUi.font(500), Vector2(EDGE, middle.y + 96), "Pick somebody to see more about them", HORIZONTAL_ALIGNMENT_CENTER, LONG, 19, QUIET)
	if not RCGamepad.used: # a controller has its own row of them here
		RCPartSheet.draw_way_back(_side, "garage", "Back to the garage")

# --- What's on it ---

func _say(what: String, wrong := false) -> void:
	_says.text = what
	_says.add_theme_color_override("font_color", LAMP if wrong else Color.WHITE)
	if _says.visible != (what != ""):
		_says.visible = what != ""
		_place()

# Does it, and says so if it couldn't be. Then says what's given.
func _try(what: Callable, after := "") -> void:
	var why: String = await what.call()
	_say(why if why else after, why != "")
	if why:
		RCSound.menu("no")

func _on_add() -> void:
	var with := _field.text.strip_edges()
	if not with:
		_field.grab_focus()
		return
	_add.disabled = true
	var why := await _friends.add(with)
	_add.disabled = false
	_say(why if why else "Done. They're your friend once they say yes.", why != "")
	if why:
		RCSound.menu("no")
	else:
		_field.clear()

static func _lamp_of(one: Dictionary) -> Color:
	return GREEN if one.doing == "garage" else LAMP if RCFriends.is_on(one) else RCUi.EDGE

func _tell() -> void:
	if not visible:
		return
	_tell_platoon()
	_code = "%s-%s" % [_friends.code.left(4), _friends.code.substr(4)] if _friends.code else ""
	_copy.visible = _code != ""
	_foot.queue_redraw()
	var on := _friends.friends.filter(RCFriends.is_on)
	var wanted: Array[Array] = [] # key, then what fill() takes, or only a heading's words
	for one: Dictionary in _friends.invited:
		wanted.append(["invited " + one.platoon, one, "Wants you in their platoon", LAMP, [["Join", _try.bind(_friends.answer.bind(one.platoon, true)), true], ["No", _try.bind(_friends.answer.bind(one.platoon, false)), false]]])
	for one: Dictionary in _friends.asking:
		wanted.append(["asking %d" % one.id, one, "Wants to be friends", LAMP, [["Yes", _try.bind(_friends.add.bind("", one.id)), true], ["No", _try.bind(_friends.remove.bind(one.id)), false]]])
	if _friends.friends:
		var said := "Friends, %d on" % on.size() if on else "Friends"
		wanted.append(["friends", said, ""])
	for one: Dictionary in on + _friends.friends.filter(func(one: Dictionary) -> bool: return not RCFriends.is_on(one)):
		wanted.append(["friend %d" % one.id, one, RCFriends.says(one), _lamp_of(one), [["Invite", _try.bind(_friends.invite.bind(one.id)), false]] if _can_invite(one) else [], one.unread])
	for one: Dictionary in _friends.asked:
		wanted.append(["asked %d" % one.id, one, "Hasn't answered yet", RCUi.EDGE, [["Never mind", _try.bind(_friends.remove.bind(one.id)), false]]])
	if not wanted:
		wanted.append(["none", "", "Nobody yet. Give a friend your code, or type in theirs. Both are at the bottom of this page." if _friends.heard else _friends.trouble if _friends.trouble else "One moment"])
	var steam_says: String = {
		ok = "None of your Steam friends play this yet." if not _friends._on_steam else "",
		private = "Your friends list is private on Steam, so we can't see who plays. You can change that in your Steam profile's privacy settings, or use friend codes.",
		down = "Can't ask Steam just now." if not _friends.steam else "",
	}.get(_friends.steam_says, "")
	if steam_says:
		wanted.append(["Steam friends who play", "Steam friends who play", ""])
		wanted.append(["steam says", "", steam_says])
	for list: Array in [["Steam friends who play", _friends.steam, "On your Steam friends list", "Add", func(id: int) -> Callable: return _friends.add.bind("", id)], ["Played with lately", _friends.lately, "", "Add", func(id: int) -> Callable: return _friends.add.bind("", id)], ["Talked lately", _strangers(), "", "Add", func(id: int) -> Callable: return _friends.add.bind("", id)], ["Blocked", _friends.blocked, "They can't reach you", "Unblock", func(id: int) -> Callable: return _friends.unblock.bind(id)]]:
		if list[1]:
			wanted.append([list[0], list[0], ""])
		for one: Dictionary in list[1]:
			wanted.append(["%s %d" % [list[0], one.id], one, list[2], Color.TRANSPARENT, [[list[3], _try.bind(list[4].call(one.id)), false]]])
	_fill(_list, _rows, wanted)
	_tell_picked()

# Whoever's said something in the lobby and isn't on this page already.
func _strangers() -> Array:
	var known := {}
	for list: Array in [_friends.friends, _friends.asking, _friends.asked, _friends.steam, _friends.lately, _friends.blocked]:
		for one: Dictionary in list:
			known[one.id] = true
	return _chat.talkers().filter(func(one: Dictionary) -> bool: return not known.has(one.id)).slice(0, 8)

func _can_invite(one: Dictionary) -> bool:
	var there: Array = _friends.platoon.get("members", [])
	return RCFriends.is_on(one) and there.size() < MOST and there.all(func(other: Dictionary) -> bool: return other.id != one.id)

func _tell_platoon() -> void:
	var leading := _friends.is_leading()
	var there: Array = _friends.platoon.get("members", [])
	if not _friends.platoon:
		_seats[0].fill({ id = 0, name = RCPlayer.named(), tier = _tier }, "Tier %d robot" % _tier, GREEN)
	for i in range(0 if _friends.platoon else 1, MOST):
		if i >= there.size():
			_seats[i].fill({})
			continue
		var one: Dictionary = there[i]
		var chosen: bool = one.id == _picked and one.id != _friends.me
		if one.doing == "asked":
			_seats[i].fill(one, "Hasn't answered yet", RCUi.EDGE, chosen, "Never mind" if leading else "")
			continue
		var leads: bool = one.id == _friends.platoon.leader
		var does := "Leading" if leads else "In a match" if one.doing == "match" else "Ready" if one.ready else "Not ready yet"
		_seats[i].fill(one, does if one.tier else "Has no robot", GREEN if leads or one.ready else LAMP, chosen, "Send them away" if leading and not leads else "")
	var together := _friends.is_together()
	var held := _friends.holds_up() if together else ""
	_platoon_says.text = "Your platoon: up to %d friends who always fight on the same team. Invite one who's on." % MOST if not together else "In the queue for a tier %d match." % _friends.plays() if waiting else held if held else "Everyone's ready." if leading else "Waiting for %s to start." % _friends.members()[0].name
	_go.visible = together
	_quit.visible = not _friends.platoon.is_empty()
	var ready_: bool = _friends.mine().get("ready", false)
	_go.set_to("Leave the queue" if waiting else "Battle" if leading else "Not ready" if ready_ else "Ready", Color.TRANSPARENT if waiting or (held != "" if leading else ready_) else LAMP if leading else PAPER)

# Each row's kept for as long as it's wanted, so nothing's pulled from under the pointer.
func _fill(into: Container, rows: Dictionary, wanted: Array[Array]) -> void:
	var keys := wanted.map(func(one: Array) -> String: return one[0])
	for key_: String in rows.keys():
		if not key_ in keys:
			into.remove_child(rows[key_])
			rows[key_].queue_free()
			rows.erase(key_)
	for i in wanted.size():
		var one := wanted[i]
		if one[1] is String:
			if not rows.has(one[0]):
				var label := RCUi.text(21, Color.WHITE, 600) if one[1] else RCUi.text(18, QUIET)
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if one[1]:
					label.custom_minimum_size.y = 54
					label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
				rows[one[0]] = label
				into.add_child(label)
			rows[one[0]].text = one[1] if one[1] else one[2]
		else:
			if not rows.has(one[0]):
				var row := Row.new()
				var id: int = one[1].id
				row.pressed.connect(func() -> void:
					RCSound.menu("press")
					pick(id))
				rows[one[0]] = row
				into.add_child(row)
			rows[one[0]].fill(one[1].name, one[2], one[3], one[1].id == _picked, one[4], one[5] if one.size() > 5 else 0)
		into.move_child(rows[one[0]], i)

# Whoever's on the right.
func _tell_picked() -> void:
	var lists := { friend = _friends.friends, asking = _friends.asking, asked = _friends.asked, lately = _friends.lately, blocked = _friends.blocked, steam = _friends.steam, talked = _strangers() }
	var kind := ""
	var who := {}
	for which: String in lists:
		for one: Dictionary in lists[which]:
			if one.id == _picked:
				kind = which
				who = one
	var big := 38
	while who and big > 24 and RCUi.font(600).get_string_size(who.name, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > LONG:
		big -= 1
	_who.add_theme_font_size_override("font_size", big)
	_who.text = RCMatchHud.fitted(who.name, big, LONG) if who else ""
	_lamp = _lamp_of(who) if kind == "friend" else LAMP if kind == "asking" else Color.TRANSPARENT
	_side.queue_redraw()
	_doing.text = { friend = RCFriends.says(who) if who else "", asking = "Wants to be friends", asked = "Hasn't answered yet", lately = "You've played together lately", steam = "On your Steam friends list", talked = "Said something in the lobby", blocked = "Blocked: they can't reach you, and aren't told" }.get(kind, "")
	_tell_talk(kind, who)
	var offers := []
	if kind == "friend":
		offers.append("Remove friend")
	if kind and kind != "blocked":
		offers.append_array(["Block", "Unmute" if _chat.muted.has(_picked) else "Mute"])
	if kind:
		offers.append("Report")
	var made := [offers, _picked, _sure]
	if made == _offered:
		return
	_offered = made
	for old in _does.get_children():
		_does.remove_child(old)
		old.queue_free()
	for says: String in offers:
		var id := _picked
		var button := Press.new(38.0, 17)
		button.set_to(says, Color("ff7a68") if _sure == says else Color.TRANSPARENT)
		button.pressed.connect(func() -> void:
			if says == "Report":
				_complaint.open_about(who.name, func(reason: int) -> String: return await _chat.report(id, RCComplaint.REASONS.keys()[reason]))
			elif says in ["Mute", "Unmute"]: # which is easily undone
				_chat.mute(id, says == "Mute")
				_say("You won't see what they say in chat till you close the game." if says == "Mute" else "")
			elif _sure == says:
				_sure = ""
				_try(_friends.block.bind(id) if says == "Block" else _friends.remove.bind(id))
				_tell_picked()
			else: # once more, as it can't be taken back without asking them again
				_sure = says
				_say("Press %s again if you're sure." % says, true)
				_tell_picked())
		_does.add_child(button)

# --- What's been said ---

func _tell_talk(kind: String, who: Dictionary) -> void:
	if _write.visible != (kind == "friend"):
		_write.visible = kind == "friend"
		_place()
	if kind == "friend":
		_message.placeholder_text = "Write to %s" % who.name
		if _loaded != _picked:
			_loaded = _picked
			_talk.clear()
			_load_talk()
		elif who.unread and not _marking: # they've seen it
			_marking = true
			await _chat.has_read(who.id)
			_marking = false
		return
	_loaded = 0
	_talk.clear()
	for line: Dictionary in _chat.lines: # what's been heard from them
		if kind and line.by == _picked and line.kind != "dm":
			_talk_line("[%s] " % line.kind.capitalize(), RCChatBox.COLOURS[line.kind], line.said)

func _load_talk() -> void:
	var id := _picked
	var all: Variant = await _chat.with(id)
	if id != _loaded or not visible: # they've gone on to somebody else
		return
	_talk.clear()
	if all == null:
		_talk_line("", Color.WHITE, "Can't get your messages just now.")
		return
	var day := ""
	var bias: int = Time.get_time_zone_from_system().bias * 60
	for line: Dictionary in all:
		var when := Time.get_datetime_string_from_unix_time(Time.get_unix_time_from_datetime_string(line.at.left(19)) + bias)
		if when.left(10) != day:
			day = when.left(10)
			_talk.push_paragraph(HORIZONTAL_ALIGNMENT_CENTER)
			_talk.push_color(QUIET)
			_talk.add_text(_day(day))
			_talk.pop()
			_talk.pop()
		var mine: bool = line.by == _friends.me
		_talk_line("You " if mine else _who.text + " ", QUIET if mine else RCChatBox.PURPLE, line.said)
	_tell_picked() # which says they've been read

static func _day(day: String) -> String:
	var today := Time.get_unix_time_from_datetime_string(Time.get_date_string_from_system())
	var ago := roundi((today - Time.get_unix_time_from_datetime_string(day)) / 86400.0)
	return "Today" if ago <= 0 else "Yesterday" if ago == 1 else "%d days ago" % ago

func _talk_line(before: String, colour: Color, said: String) -> void:
	_talk.push_paragraph(HORIZONTAL_ALIGNMENT_LEFT)
	_talk.push_color(colour)
	_talk.add_text(before)
	_talk.pop()
	_talk.add_text(said)
	_talk.pop()

func _on_heard(line: Dictionary, _old: bool) -> void:
	if not visible:
		return
	if line.kind == "dm" and _picked in [line.by, line.to]:
		_load_talk()
	else:
		_tell()

func _on_send() -> void:
	var said := _message.text.strip_edges()
	var id := _picked
	if not said:
		_message.grab_focus()
		return
	_message.clear()
	_drafts.erase(id)
	var why := await _chat.say("dm", said, id)
	_say(why, why != "")
	if why:
		_drafts[id] = said
		if _picked == id and not _message.text:
			_message.text = said
		RCSound.menu("no")
