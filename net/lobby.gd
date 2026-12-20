class_name RCLobby
extends CanvasLayer
## The multiplayer menu, on N while building. Play joins the match on the server in server.cfg, or its queue, where you can
## go on building until there's room. Under Advanced are joining any other server, and starting one on this computer.

const FILE := "user://multiplayer.cfg"
const BOTS: Array[int] = [0, 3, 6] # each side made up to this many

static var _server := -1 # the one we started: its process id

var _root := Control.new()
var _panel := PanelContainer.new()
var _name := LineEdit.new()
var _address := LineEdit.new()
var _password := LineEdit.new()
var _usual: ConfigFile # what server.cfg says
var _says := RCInventory._text(16, RCInventory.QUIET)
var _bots := 6
var _bot_buttons: Array[Button] = []
var _go: Array[Button] = []
var _play: Button
var _advanced := VBoxContainer.new()
var _line := RCInventory._text(20, RCInventory.ACCENT) # shown over everything while in the queue
var _client: RCClient

@onready var _drive: RCDrive = $"../Drive"

func _ready() -> void:
	layer = 19
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.hide()
	_panel.add_theme_stylebox_override("panel", RCInventory._box(Color(0.03, 0.045, 0.075, 0.94), Color(0.25, 0.45, 0.65, 0.7), 26))
	_root.add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	_panel.add_child(rows)
	var title := RCInventory._text(28, RCInventory.ACCENT)
	title.text = "MULTIPLAYER"
	rows.add_child(title)
	_name.max_length = RCLink.NAME_LENGTH
	_field(rows, "Your name", _name)
	_play = RCSettings._button(rows, "PLAY", _on_play)
	_play.custom_minimum_size = Vector2(640, 72)
	RCSettings._paint(_play, true)
	_play.add_theme_font_size_override("font_size", 32)
	_says.custom_minimum_size = Vector2(640, 46)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_says)
	_advanced.add_theme_constant_override("separation", 12)
	_advanced.hide()
	rows.add_child(_advanced)
	_field(_advanced, "Server address", _address)
	_password.max_length = RCLink.PASSWORD_LENGTH
	_password.secret = true
	_field(_advanced, "Password, if it has one", _password)
	var row := _row(_advanced, "Bots make up each side to, if you start one")
	for count in BOTS:
		_bot_buttons.append(RCSettings._button(row, str(count) if count else "None", func() -> void:
			_bots = count
			_mark()))
	var others := HBoxContainer.new()
	others.add_theme_constant_override("separation", 8)
	others.alignment = BoxContainer.ALIGNMENT_END
	_advanced.add_child(others)
	_go.append(RCSettings._button(others, "Join that server", _join))
	_go.append(RCSettings._button(others, "Start one here and join", _host))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(bottom)
	var more := RCSettings._button(bottom, "Advanced", func() -> void:
		_advanced.visible = not _advanced.visible
		_panel.reset_size())
	for button: Button in _go + [more, RCSettings._button(bottom, "Back  (Esc)", close)]:
		button.custom_minimum_size.x = 190
		RCSettings._paint(button, false)
	_line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_line.add_theme_constant_override("outline_size", 6)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.hide()
	add_child(_line)
	_line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_line.offset_top = 40
	_name.text_submitted.connect(func(_text: String) -> void: _on_play())
	for field: LineEdit in [_address, _password]:
		field.text_submitted.connect(func(_text: String) -> void: _join())
	var file := ConfigFile.new()
	file.load(FILE)
	_name.text = RCPlayer.named()
	_usual = RCLink.config()
	_address.text = file.get_value("multiplayer", "address", "127.0.0.1")
	_password.text = file.get_value("multiplayer", "password", "")
	_bots = file.get_value("multiplayer", "fill", 6)
	_mark()
	_panel.resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)

func _row(into: Container, named: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	into.add_child(row)
	var label := RCInventory._text(17, Color.WHITE)
	label.text = named
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row

func _field(into: Container, named: String, field: LineEdit) -> void:
	field.custom_minimum_size.x = 320
	field.add_theme_font_size_override("font_size", 17)
	_row(into, named).add_child(field)

func _mark() -> void:
	for i in BOTS.size():
		RCSettings._paint(_bot_buttons[i], BOTS[i] == _bots)

func _centre() -> void:
	var view := _root.get_viewport_rect().size
	_panel.scale = Vector2.ONE * minf(view.y / 1080.0, view.x / (_panel.size.x + 40.0))
	_panel.position = (view - _panel.size * _panel.scale) / 2.0

func is_open() -> bool:
	return _root.visible

func open() -> void:
	_root.show()
	_centre()
	$"../Camera".held = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not waiting():
		_says.text = "Team deathmatch, 6 against 6. Bots fill any gaps, and you can leave whenever you like."

func waiting() -> bool:
	return _client and _client.waiting

## Gives up on joining, too, but stays in the queue.
func close() -> void:
	if _client and not waiting():
		var leaving := _client
		_client = null
		leaving.leave()
	_hide()

func _hide() -> void:
	_root.hide()
	_set_busy(waiting())
	$"../Camera".held = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	if is_open():
		if key.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
	elif key.keycode == KEY_N and not (key.ctrl_pressed or key.alt_pressed) and not _drive.active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		open()
		get_viewport().set_input_as_handled()

# --- Getting in ---

func _on_play() -> void:
	if _client:
		var leaving := _client
		leaving.leave()
	elif _usual.has_section_key("join", "address"):
		_connect_to(str(_usual.get_value("join", "address")), str(_usual.get_value("join", "password", "")))
	else:
		_says.text = "There's no server.cfg next to the game to say which server to play on. Use Advanced instead."

# There's no room, or there is now.
func _on_queued(position: int) -> void:
	var builder: RCBuilder = $"../Builder"
	_line.visible = position > 0
	if position == 0:
		if builder.design.seat:
			_client.design = builder.design.connected() # it may have changed since
		_client.come_in()
		return
	_line.text = "Queue: %d%s in line" % [position, "th" if position / 10 % 10 == 1 else { 1: "st", 2: "nd", 3: "rd" }.get(position % 10, "th")]
	_says.text = "The match is full, so you're in the queue. Close this and keep building: you'll be taken in, with the robot you have then, as soon as there's room."
	_set_busy(true)

func _host() -> void:
	if _client:
		return
	if _server < 0 or not OS.is_process_running(_server):
		# The same program, with no window. It closes by itself once everyone has gone.
		var project := PackedStringArray() if OS.has_feature("template") else PackedStringArray(["--path", ProjectSettings.globalize_path("res://")])
		_server = OS.create_process(OS.get_executable_path(), PackedStringArray(["--headless"]) + project + PackedStringArray(["--", "--serve", "--until-empty", "--port=%d" % RCLink.PORT, "--password=", "--fill=%d" % _bots]))
		if _server < 0:
			_says.text = "Couldn't start a server."
			return
	_connect_to("127.0.0.1", "")

func _join() -> void:
	_connect_to(_address.text, _password.text)

func _connect_to(address: String, password: String) -> void:
	if _client:
		return
	var builder: RCBuilder = $"../Builder"
	if not builder.design.seat:
		_says.text = "Your robot needs a pilot seat first."
		return
	var file := ConfigFile.new()
	RCPlayer.set_named(_name.text)
	for setting: Array in [["address", _address.text], ["password", _password.text], ["fill", _bots]]:
		file.set_value("multiplayer", setting[0], setting[1])
	file.save(FILE)
	_set_busy(true)
	_says.text = "Joining..."
	_client = RCClient.new()
	_client.begun.connect(_on_begun)
	_client.ended.connect(_on_ended)
	add_child(_client)
	_client.password = password
	_client.queued.connect(_on_queued)
	_client.go(address, _name.text, builder.design.connected())

func _set_busy(on: bool) -> void:
	_play.text = "LEAVE THE QUEUE" if waiting() else "CANCEL" if on else "PLAY"
	for button in _go:
		button.disabled = on

func _on_begun() -> void:
	_line.hide()
	var settings: RCSettings = $".."._settings
	if settings.is_open():
		settings.close()
	$"../Garage".close()
	if _drive.active: # passing the time in the test area
		_drive.stop()
	_hide()
	if $"../Builder".has_seat():
		_drive.start(_client)
	else:
		_client.leave("Your robot needs a pilot seat to play.")

func _on_ended(why: String) -> void:
	_client = null
	_line.hide()
	_set_busy(false)
	if _drive.active and _drive.client:
		_drive.stop()
		$"../Builder".say(why)
	elif is_open():
		_says.text = why
	elif why:
		$"../Builder".say(why)
