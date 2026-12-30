class_name RCFriendsPage
extends Control
## The FRIENDS page, over the whole screen: your platoon on the left, your friends and whoever wants to be one in the middle, and whoever you've
## picked on the right, with what you've said to each other. build/friends.gd knows who they are, and build/chat.gd what's been said.

const TOP := 104.0
const EDGE := 18.0
const PAD := 24.0
const TITLE := 74.0 # as much as that takes, with the room under it
const GREEN := Color(0.45, 0.95, 0.55)
const MOST := 4 # in a platoon (accounts/Platoons.cs)
const COLUMNS: Array[float] = [0.28, 0.34, 0.38] # how the width's shared out

## Somebody. Click it to pick them, and there can be buttons on its right.
class Row extends Button:
	var named := ""
	var about := ""
	var lamp := Color.TRANSPARENT
	var chosen := false
	var unread := 0
	var _buttons := HBoxContainer.new()
	var _made := []

	func _init() -> void:
		custom_minimum_size.y = 58
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_PASS # so the wheel gets to the list
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		_buttons.alignment = BoxContainer.ALIGNMENT_END
		_buttons.add_theme_constant_override("separation", 8)
		_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_buttons)
		_buttons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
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
				var button := RCSettings._button(_buttons, one[0], one[1])
				button.custom_minimum_size = Vector2(76, 34)
				button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				RCSettings._paint(button, one[2])
		queue_redraw()

	func _draw() -> void:
		var over := is_hovered() and not disabled
		draw_style_box(RCUi.box(RCUi.RECESS.lerp(RCUi.CYAN, 0.13 if chosen else 0.05 if over else 0.0), RCUi.CYAN if chosen else Color(RCUi.CYAN, 0.45) if over else RCUi.EDGE.darkened(0.35), 0, 7), Rect2(Vector2.ZERO, size))
		var x := 16.0
		if lamp.a > 0.0:
			draw_circle(Vector2(22, size.y / 2.0), 5.5, lamp, true, -1.0, true)
			x = 42.0
		var room := size.x - x - 20.0 - _buttons.get_combined_minimum_size().x
		var called := RCMatchHud.fitted(named, 19, room - (34.0 if unread else 0.0))
		draw_string(RCUi.font(600), Vector2(x, 26 if about else 35), called, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)
		if unread:
			var at := Vector2(x + RCUi.font(600).get_string_size(called, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 20.0, 20)
			draw_circle(at, 10.0, RCUi.AMBER, true, -1.0, true)
			draw_string(RCUi.font(700), at + Vector2(-10, 5), str(unread) if unread < 10 else "9+", HORIZONTAL_ALIGNMENT_CENTER, 20, 13, RCUi.INK)
		draw_string(RCUi.font(500), Vector2(x, 46), RCMatchHud.fitted(about, 14, room, 500), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RCInventory.QUIET)

var _friends: RCFriends
var _chat: RCChat
var _panel := Control.new()
var _title := RCUi.Title.new("FRIENDS")
var _left := VBoxContainer.new()
var _middle := VBoxContainer.new()
var _right := VBoxContainer.new()
var _platoon := VBoxContainer.new()
var _platoon_rows := {}
var _platoon_says: Label
var _go: Button
var _quit: Button
var play: Callable ## What BATTLE and Ready do (RCLobby.play_together). Returns what went wrong, or "".
var waiting := false: ## In the queue.
	set(to):
		if waiting != to:
			waiting = to
			_tell()
var _on := RCUi.text(16, RCInventory.QUIET, 700) # how many of them are
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _rows := {} # what it's for -> the row, or heading
var _field := LineEdit.new()
var _add: Button
var _code := RCUi.text(17, Color.WHITE, 700)
var _copy: Button
var _says := RCUi.text(16, RCInventory.QUIET, 600)
var _who := RCUi.text(26, Color.WHITE, 700)
var _doing := RCUi.text(17, RCInventory.QUIET, 600)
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

func _init(friends: RCFriends, chat: RCChat) -> void:
	_friends = friends
	_chat = chat

func _ready() -> void:
	hide()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	_panel.draw.connect(_draw_panel)
	for piece: Control in [_title, _left, _middle, _right]:
		_panel.add_child(piece)
	for column: VBoxContainer in [_left, _middle, _right]:
		column.add_theme_constant_override("separation", 8)
	_heading(_left, "YOUR PLATOON")
	_platoon.add_theme_constant_override("separation", 6)
	_left.add_child(_platoon)
	_platoon_says = _note(_left)
	var orders := HBoxContainer.new()
	orders.add_theme_constant_override("separation", 8)
	_left.add_child(orders)
	_go = _button(orders, "BATTLE", func() -> void: _try(play), true)
	_go.custom_minimum_size = Vector2(170, 46)
	_quit = _button(orders, "Leave platoon", func() -> void: _try(_friends.leave), false)
	_quit.custom_minimum_size = Vector2(140, 46)
	_heading(_middle, "FRIENDS").add_child(_on)
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	_middle.add_child(_scroll)
	_scroll.add_child(_list)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_middle.add_child(_says)
	var line := HBoxContainer.new()
	_middle.add_child(line)
	RCLobby.style_field(_field)
	_field.placeholder_text = "Add by friend code"
	_field.max_length = 20
	_field.custom_minimum_size = Vector2(0, 46)
	_field.size_flags_horizontal = SIZE_EXPAND_FILL
	_field.text_submitted.connect(func(_text: String) -> void: _on_add())
	line.add_child(_field)
	_add = _button(line, "Add", _on_add, true)
	var mine := HBoxContainer.new()
	mine.add_theme_constant_override("separation", 10)
	_middle.add_child(mine)
	var yours := RCUi.text(16, RCInventory.QUIET, 600)
	yours.text = "Your code"
	mine.add_child(yours)
	mine.add_child(_code)
	_copy = _button(mine, "Copy", func() -> void:
		DisplayServer.clipboard_set(_code.text)
		_say("Copied. Send it to a friend, and they can add you with it."), false)
	_right.add_child(_who)
	_right.add_child(_doing)
	_does.add_theme_constant_override("separation", 8)
	_right.add_child(_does)
	_talk.bbcode_enabled = false # what they've typed is only ever letters
	_talk.size_flags_vertical = SIZE_EXPAND_FILL
	_talk.scroll_following = true
	_talk.focus_mode = FOCUS_NONE
	_talk.add_theme_constant_override("line_separation", 6)
	_talk.add_theme_font_override("normal_font", RCUi.font(600))
	_talk.add_theme_font_size_override("normal_font_size", 18)
	_talk.add_theme_color_override("default_color", Color.WHITE)
	_right.add_child(_talk)
	RCLobby.style_field(_message)
	_message.max_length = RCChat.LONGEST
	_message.custom_minimum_size = Vector2(0, 46)
	_message.size_flags_horizontal = SIZE_EXPAND_FILL
	_message.text_submitted.connect(func(_text: String) -> void: _on_send())
	_message.text_changed.connect(func(text: String) -> void: _drafts[_picked] = text)
	_write.add_child(_message)
	_button(_write, "Send", _on_send, true)
	_right.add_child(_write)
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

func _heading(into: Control, says: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := RCUi.text(16, RCInventory.QUIET, 700)
	label.text = says
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	into.add_child(row)
	return row

func _note(into: Control) -> Label:
	var note := RCUi.text(16, RCInventory.QUIET)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	into.add_child(note)
	return note

func _button(into: Control, says: String, does: Callable, main: bool) -> Button:
	var button := RCSettings._button(into, says, does)
	button.custom_minimum_size = Vector2(90, 34)
	RCSettings._paint(button, main)
	return button

# --- Opening it ---

## Part is only there for the other pages.
func open(_part := -1) -> void:
	show()
	_place()
	_sure = ""
	_say("")
	_tell()
	_friends.look_on_steam()
	_scroll.scroll_vertical = 0
	RCInventory.bring_in([[_panel, Vector2(0, 60)]])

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

func _place() -> void:
	if size.x < 10.0:
		return
	var by := minf(size.y / 1080.0, size.x / 1500.0)
	_panel.scale = Vector2.ONE * by
	_panel.position = Vector2(EDGE, TOP) * by
	_panel.size = size / by - Vector2(EDGE * 2.0, TOP + EDGE)
	_title.position = Vector2(PAD, PAD)
	_title.size = Vector2(_panel.size.x - PAD * 2.0, 46)
	var x := PAD
	var columns := [_left, _middle, _right]
	for i in 3:
		var wide := (_panel.size.x - PAD * 6.0) * COLUMNS[i]
		columns[i].position = Vector2(x, PAD + TITLE)
		columns[i].size = Vector2(wide, _panel.size.y - PAD * 2.0 - TITLE)
		x += wide + PAD * 2.0
	_panel.queue_redraw()

func _draw_panel() -> void:
	RCUi.panel(_panel, Rect2(Vector2.ZERO, _panel.size), RCUi.CYAN, 22.0)
	for column: Control in [_middle, _right]: # a groove before each: a dark side and a lit one
		var from := column.position - Vector2(PAD, 0)
		var to := Vector2(from.x, _panel.size.y - PAD)
		_panel.draw_line(from, to, RCUi.RECESS, 3.0)
		_panel.draw_line(from + Vector2(2, 0), to + Vector2(2, 0), Color(1, 1, 1, 0.1), 1.0)

# --- What's on it ---

func _say(what: String, wrong := false) -> void:
	_says.text = what
	_says.visible = what != ""
	_says.add_theme_color_override("font_color", RCUi.AMBER if wrong else RCInventory.QUIET)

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
	return GREEN if one.doing == "garage" else RCUi.AMBER if RCFriends.is_on(one) else RCUi.EDGE

func _tell() -> void:
	if not visible:
		return
	_tell_platoon()
	_code.text = "%s-%s" % [_friends.code.left(4), _friends.code.substr(4)] if _friends.code else ""
	_copy.visible = _friends.code != ""
	var on := _friends.friends.filter(RCFriends.is_on)
	_on.text = "%d on" % on.size() if _friends.friends else ""
	var wanted: Array[Array] = [] # key, then what fill() takes, or only a heading's words
	for one: Dictionary in _friends.asking:
		wanted.append(["asking %d" % one.id, one, "Wants to be friends", RCUi.AMBER, [["Yes", _try.bind(_friends.add.bind("", one.id)), true], ["No", _try.bind(_friends.remove.bind(one.id)), false]]])
	for one: Dictionary in on + _friends.friends.filter(func(one: Dictionary) -> bool: return not RCFriends.is_on(one)):
		wanted.append(["friend %d" % one.id, one, RCFriends.says(one), _lamp_of(one), [["Invite", _try.bind(_friends.invite.bind(one.id)), false]] if _can_invite(one) else [], one.unread])
	for one: Dictionary in _friends.asked:
		wanted.append(["asked %d" % one.id, one, "Hasn't answered yet", RCUi.EDGE, [["Never mind", _try.bind(_friends.remove.bind(one.id)), false]]])
	if not wanted:
		wanted.append(["none", "", "Nobody yet. Give a friend your code from the bottom of this page, or type in theirs." if _friends.heard else _friends.trouble if _friends.trouble else "One moment"])
	var steam_says: String = {
		ok = "None of your Steam friends play this yet." if not _friends._on_steam else "",
		private = "Your friends list is private on Steam, so we can't see who plays. You can change that in your Steam profile's privacy settings, or use friend codes.",
		down = "Can't ask Steam just now." if not _friends.steam else "",
	}.get(_friends.steam_says, "")
	if steam_says:
		wanted.append(["STEAM FRIENDS WHO PLAY", "STEAM FRIENDS WHO PLAY", ""])
		wanted.append(["steam says", "", steam_says])
	for list: Array in [["STEAM FRIENDS WHO PLAY", _friends.steam, "On your Steam friends list", "Add", func(id: int) -> Callable: return _friends.add.bind("", id)], ["PLAYED WITH LATELY", _friends.lately, "", "Add", func(id: int) -> Callable: return _friends.add.bind("", id)], ["TALKED LATELY", _strangers(), "", "Add", func(id: int) -> Callable: return _friends.add.bind("", id)], ["BLOCKED", _friends.blocked, "They can't reach you", "Unblock", func(id: int) -> Callable: return _friends.unblock.bind(id)]]:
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
	var wanted: Array[Array] = []
	for one: Dictionary in _friends.invited:
		wanted.append(["invited " + one.platoon, one, "Wants you in their platoon", RCUi.AMBER, [["Join", _try.bind(_friends.answer.bind(one.platoon, true)), true], ["No", _try.bind(_friends.answer.bind(one.platoon, false)), false]]])
	var leading := _friends.is_leading()
	for one: Dictionary in _friends.platoon.get("members", []):
		if one.doing == "asked":
			wanted.append(["asked %d" % one.id, one, "Hasn't answered yet", RCUi.EDGE, [["Never mind", _try.bind(_friends.dismiss.bind(one.id)), false]] if leading else []])
			continue
		var leads: bool = one.id == _friends.platoon.leader
		var robot := "Tier %d robot" % one.tier if one.tier else "No robot that can fight"
		var does := "leading" if leads else "in a match" if one.doing == "match" else "ready" if one.ready else "not ready yet"
		wanted.append(["in %d" % one.id, one, "%s, %s" % [robot, does], GREEN if leads or one.ready else RCUi.AMBER, [["Send away", _try.bind(_friends.dismiss.bind(one.id)), false]] if leading and not leads else []])
	if not _friends.platoon:
		wanted.append(["alone", { id = 0, name = RCPlayer.named() }, "Tier %d robot" % _tier, GREEN, []])
	_fill(_platoon, _platoon_rows, wanted)
	var together := _friends.is_together()
	var held := _friends.holds_up() if together else ""
	_platoon_says.text = "Up to %d friends who always fight on the same team. Press Invite by a friend who's on." % MOST if not together else "In the queue for a tier %d match." % _friends.plays() if waiting else held if held else "Everyone's ready." if leading else "Waiting for %s to start." % _friends.members()[0].name
	_go.visible = together
	_quit.visible = not _friends.platoon.is_empty()
	var ready_: bool = _friends.mine().get("ready", false)
	_go.text = "Leave the queue" if waiting else "BATTLE" if leading else "Not ready" if ready_ else "Ready"
	RCSettings._paint(_go, not waiting and (held == "" if leading else not ready_))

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
				var label := RCUi.text(16, RCInventory.QUIET, 700)
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if one[1]:
					label.custom_minimum_size.y = 42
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
	_who.text = RCMatchHud.fitted(who.name, 26, _right.size.x, 700) if who else ""
	_doing.text = { friend = RCFriends.says(who) if who else "", asking = "Wants to be friends", asked = "Hasn't answered yet", lately = "You've played together lately", steam = "On your Steam friends list", talked = "Said something in the lobby", blocked = "Blocked: they can't reach you, and aren't told" }.get(kind, "Pick somebody to see more about them.")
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
		var button := _button(_does, says, func() -> void:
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
				_tell_picked(), false)
		button.custom_minimum_size.x = 140 if says == "Remove friend" else 100
		if not says in ["Mute", "Unmute"]:
			RCConfirm.redden(button, 1.0 if _sure == says else 0.4)

# --- What's been said ---

func _tell_talk(kind: String, who: Dictionary) -> void:
	_write.visible = kind == "friend"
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
			_talk.push_color(RCInventory.QUIET)
			_talk.add_text(_day(day))
			_talk.pop()
			_talk.pop()
		var mine: bool = line.by == _friends.me
		_talk_line("You " if mine else _who.text + " ", RCInventory.QUIET if mine else RCChatBox.PURPLE, line.said)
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
