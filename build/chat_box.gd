class_name RCChatBox
extends CanvasLayer
## Chat, at home, while building and in matches: loose lines at the bottom left that fade away, and a box to type in while it's open, on Enter. Tab goes between
## the lobby, your platoon, and whichever friend wrote last, or your team and everyone in a match. With it open at home, a click on a name goes to them on the
## FRIENDS page. build/chat.gd hears and says it all, but for what's said in a match, which goes through its server (net/client.gd).

const LEFT := 24.0
const FOOT := 848.0 # where the lines end, if the screen were 1080 high
const WIDE := 520.0
const BOX := 430.0
const AT_HOME := Vector2(132, 122) # and this much further along and down in the garage, in line with what's said about the robot
const HIGHER := 68.0 # it's all this much further up in a match, clear of your robot's health
const SHOWN := 8 # lines at once
const OPEN := 14 # and with it open
const STAYS := 12.0 # seconds
const FADES := 1.5
const PURPLE := Color(0.85, 0.58, 1.0)
const COLOURS := { lobby = Color(0.80, 0.86, 0.92), platoon = RCFriendsPage.GREEN, dm = PURPLE, wrong = RCUi.AMBER }

static var typing := false ## The keys are letters, so nothing else should go by them.

var _page := Control.new() # laid out as if the screen were 1080 high
var _lines := VBoxContainer.new()
var _box := PanelContainer.new()
var _where := RCUi.text(17, Color.WHITE, 700)
var _field := LineEdit.new()
var _hint := Control.new()
var _to := "lobby" # or platoon, or dm
var _friend := {} # who'd be written to: the last one who wrote
var _freed := false # the mouse was the game's, and is to go back to it
var _client: RCClient # the match, if you're in one
var _in_match := false # and whether you were, last frame
var _sent := "" # the last thing said there
var _chat: RCChat
var _friends: RCFriends

@onready var _garage: RCGarageMenu = $"../Garage"
@onready var _builder: RCBuilder = $"../Builder"
@onready var _drive: RCDrive = $"../Drive"
@onready var _camera: Camera3D = $"../Camera"

func _init(chat: RCChat, friends: RCFriends) -> void:
	_chat = chat
	_friends = friends

func _ready() -> void:
	layer = 18 # with home, under the menus that open over it
	typing = false
	add_child(_page)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for piece: Control in [_lines, _box, _hint]:
		_page.add_child(piece)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_theme_constant_override("separation", 3)
	_lines.minimum_size_changed.connect(_settle)
	_box.position = Vector2(LEFT, 858)
	_box.size = Vector2(BOX, 46)
	var plate := RCUi.box(Color(RCUi.RECESS, 0.95), RCUi.CYAN, 6, 0)
	plate.content_margin_left = 14
	_box.add_theme_stylebox_override("panel", plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	row.add_child(_where)
	RCLobby.style_field(_field)
	for state: String in ["normal", "focus"]:
		_field.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_field.custom_minimum_size.x = 0
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.max_length = RCChat.LONGEST
	_field.context_menu_enabled = false
	_field.text_submitted.connect(_send)
	row.add_child(_field)
	_box.hide()
	_hint.position = Vector2(LEFT, 917)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.draw.connect(_draw_hint)
	_chat.heard.connect(_on_heard)
	_chat.changed.connect(_on_changed)
	get_viewport().size_changed.connect(_settle)
	_settle()

func _exit_tree() -> void:
	typing = false

func _settle() -> void:
	_page.scale = Vector2.ONE * _page.get_viewport_rect().size.y / 1080.0
	var home := _garage._open and not _drive.active
	_page.position = AT_HOME * _page.scale if home else Vector2(0, -HIGHER * _page.scale.y if _drive.active else 0.0)
	_box.size.x = clampf(_page.get_viewport_rect().size.x / _page.scale.x - AT_HOME.x - LEFT - RCBayWheel.BIG, 250.0, BOX) if home else BOX
	_lines.size = Vector2(WIDE, 0)
	_lines.position = Vector2(LEFT, FOOT - _lines.get_combined_minimum_size().y)

## In a match, or at home, building or in the test area with nothing over them.
func _can_show() -> bool:
	var main := get_parent()
	if RCCurtain.is_up() or _builder.bare or main._settings.is_open():
		return false
	if _client:
		return _client.inside
	if RCPlayer.is_nobody() or not _chat.works or main.get_node("Lobby").is_open() or main.get_node("Tutorial").is_running():
		return false
	if _drive.active:
		return typing or not _camera.held # or one of its menus is open
	if _garage._open:
		return _garage._page == "garage" and not _garage._sure.visible and not _garage._accents.is_open() and not _garage._all.is_open()
	return not _garage.is_open() and _builder.active and not _builder._hud.inventory.is_open() and not _builder._hud.accents.is_open()

# Whether there's a match, and whose words to listen for.
func _look_for_match() -> void:
	var now: RCClient = _drive.client if _drive.active and is_instance_valid(_drive.client) else null
	if not now and not _in_match or now and is_instance_valid(_client) and now == _client:
		return
	close()
	_client = now
	_in_match = now != null
	for line in _lines.get_children(): # the last one's
		if line.get_meta("kind") in ["team", "game"]:
			_lines.remove_child(line)
			line.queue_free()
	if _client:
		_client.words_heard.connect(_on_words)

func _process(delta: float) -> void:
	_look_for_match()
	_settle()
	visible = _can_show()
	for piece: Control in [_lines, _hint]: # the challenges come out over them
		piece.modulate.a = 1.0 - _garage._day.slid() if _garage._open and not typing else 1.0
	if typing and (not visible or not _field.has_focus()):
		close()
	for line: Control in _lines.get_children():
		var left: float = line.get_meta("left") - delta
		line.set_meta("left", left)
		line.modulate.a = 1.0 if typing else clampf(left / FADES, 0.0, 1.0)
	_sort()
	if visible:
		_hint.queue_redraw()

# Which of them there's room for. They keep their places while they fade, so none jump.
func _sort() -> void:
	var room := OPEN if typing else SHOWN
	var all := _lines.get_children()
	for i in all.size():
		var on: bool = i >= all.size() - room and not (_client and all[i].get_meta("kind") == "lobby") and (typing or all[i].get_meta("left") > 0.0)
		if all[i].visible != on:
			all[i].visible = on
		all[i].mouse_filter = Control.MOUSE_FILTER_PASS if typing else Control.MOUSE_FILTER_IGNORE

# --- What's been said ---

func _on_heard(line: Dictionary, old: bool) -> void:
	var mine := _chat.is_mine(line)
	var who: String = line.name
	var before := "[%s] " % line.kind.capitalize()
	if line.kind == "dm":
		before = "[To] " if mine else "[From] "
		if mine:
			who = _name_of(line.to)
		else:
			_friend = { id = line.by, name = who }
	_add(line.kind, before, who, line.said, 0 if mine and line.kind != "dm" else line.to if mine else line.by, 0.0 if old else STAYS)

# Everyone is to the whole match. -1 is the server, saying why it wouldn't pass yours on.
func _on_words(number: int, everyone: bool, said: String) -> void:
	if number < 0:
		_add("wrong", "", "", said, 0, STAYS)
		if not typing and not _field.text:
			_field.text = _sent # to try again
		return
	var ours := _client.team_of(number) == _client.team
	_add("game" if everyone else "team", "[Game] " if everyone else "[Team] ", _client.called(number), said, 0, STAYS, RCMatchHud.OURS if ours else RCMatchHud.THEIRS)

func _name_of(id: int) -> String:
	for one: Dictionary in _friends.friends:
		if one.id == id:
			return one.name
	return "a friend"

# It's put together a piece at a time, so whatever they've typed is only ever letters.
func _add(kind: String, before: String, who: String, said: String, id: int, stays: float, colour: Color = COLOURS.get(kind, Color.WHITE)) -> void:
	var line := RichTextLabel.new()
	line.bbcode_enabled = false
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = WIDE
	line.meta_underlined = false
	line.add_theme_font_override("normal_font", RCUi.font(600))
	line.add_theme_font_size_override("normal_font_size", 18)
	line.add_theme_color_override("default_color", Color.WHITE)
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	line.add_theme_constant_override("outline_size", 5)
	line.push_color(colour)
	line.add_text(before)
	if who:
		if id:
			line.push_meta(id)
		line.push_color(colour.lightened(0.25))
		line.add_text(who)
		line.pop()
		if id:
			line.pop()
		line.pop()
		line.add_text(" ")
	line.add_text(said)
	line.set_meta("left", stays)
	line.set_meta("by", id)
	line.set_meta("kind", kind)
	line.visible = typing or stays > 0.0
	line.meta_clicked.connect(_on_name)
	_lines.add_child(line)
	if _lines.get_child_count() > OPEN * 2:
		var first := _lines.get_child(0)
		_lines.remove_child(first)
		first.queue_free()

func _on_changed() -> void:
	for line in _lines.get_children():
		if not _chat.lines and not line.get_meta("kind") in ["team", "game"] or _chat.muted.has(line.get_meta("by")):
			_lines.remove_child(line)
			line.queue_free()
	if not _chat.lines: # they've signed out
		_friend = {}
		_field.clear()

func _on_name(id: Variant) -> void:
	if _drive.active: # home isn't there to go to
		return
	close()
	_garage.show_person(int(id))

# --- Typing ---

func open() -> void:
	typing = true
	_freed = not _camera.held and not _client # in a match you can still look round
	if _freed:
		_camera.held = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not _to in _places():
		_to = _places()[0]
	_box.show()
	_mark()
	_field.grab_focus()
	_field.caret_column = _field.text.length()
	_sort()

func close() -> void:
	if not typing:
		return
	typing = false
	_field.release_focus()
	_box.hide()
	if _freed and not get_parent()._settings.is_open() and not get_parent().get_node("Lobby").is_open(): # those see to it when they close
		_camera.held = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_sort()

func _places() -> Array:
	var all := ["lobby"] if not _client else ["team", "game"]
	if not _client and _friends.is_together():
		all.append("platoon")
	if _friend and _friends.friends.any(func(one: Dictionary) -> bool: return one.id == _friend.id):
		all.append("dm")
	return all

func _mark() -> void:
	_where.text = RCMatchHud.fitted("TO " + _friend.name, 17, 180.0, 700) if _to == "dm" else _to.to_upper()
	_where.add_theme_color_override("font_color", COLOURS.get(_to, RCMatchHud.OURS))

func _send(said: String) -> void:
	said = said.strip_edges()
	var to := _to
	var id: int = _friend.get("id", 0) if to == "dm" else 0
	_field.clear()
	close()
	if not said:
		return
	if to in ["team", "game"]:
		if _client:
			_sent = said
			_client.say(to == "game", said)
		return
	var why := await _chat.say(to, said, id)
	if why:
		_add("wrong", "", "", why, 0, STAYS)
		if not typing and not _field.text:
			_field.text = said # to try again
		RCSound.menu("no")

func _input(event: InputEvent) -> void:
	if not typing:
		if visible and event is InputEventKey and not event.is_echo() and RCKeys.is_it(event, "chat") and not _garage.is_busy() and (_garage._open or _client or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
			open()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed: # they've picked up a controller
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not _is_over(event.position):
		var was_ours := _freed or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		close()
		if was_ours: # or it'd put a part down, or shoot
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		var places := _places()
		_to = places[posmod(places.find(_to) + (-1 if event.shift_pressed else 1), places.size())]
		_mark()
		get_viewport().set_input_as_handled()

func _is_over(at: Vector2) -> bool:
	return [_lines, _box].any(func(piece: Control) -> bool: return piece.get_global_rect().has_point(at))

func _draw_hint() -> void:
	var says := [[RCKeys.badge("chat"), "chat"]] if not typing else [["ENTER", "send"], ["ESC", "close"]]
	if typing and _places().size() > 1:
		says.push_front(["TAB", "switch"])
	elif not typing and (RCGamepad.used or not _garage._open): # it'd only be in the way of building
		return
	var x := 0.0
	for one: Array in says:
		if not one[0]:
			continue
		RCUi.key_cap(_hint, one[0], Vector2(x, 0), Color(1, 1, 1, 0.75))
		x += RCUi.cap_width(one[0]) + 6.0
		RCUi.say(_hint, one[1], Vector2(x, 5), 15, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_LEFT)
		x += RCUi.font(600).get_string_size(one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 14.0
