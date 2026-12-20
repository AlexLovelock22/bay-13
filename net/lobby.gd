class_name RCLobby
extends CanvasLayer
## The multiplayer menu, on N while building: join a server, or start one on this computer and join that.

const FILE := "user://multiplayer.cfg"
const BOTS: Array[int] = [0, 2, 6]

static var _server := -1 # the one we started: its process id

var _root := Control.new()
var _panel := PanelContainer.new()
var _name := LineEdit.new()
var _address := LineEdit.new()
var _password := LineEdit.new()
var _usual: ConfigFile # what server.cfg says
var _says := RCInventory._text(16, RCInventory.QUIET)
var _bots := 2
var _bot_buttons: Array[Button] = []
var _go: Array[Button] = []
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
	_field(rows, "Server address", _address)
	_password.max_length = RCLink.PASSWORD_LENGTH
	_password.secret = true
	_field(rows, "Password, if it has one", _password)
	var row := _row(rows, "Bots, if you start the server")
	for count in BOTS:
		_bot_buttons.append(RCSettings._button(row, str(count) if count else "None", func() -> void:
			_bots = count
			_mark()))
	_says.custom_minimum_size = Vector2(640, 46)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_says)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(bottom)
	_go.append(RCSettings._button(bottom, "Join that server", _join))
	_go.append(RCSettings._button(bottom, "Start one here and join", _host))
	for button: Button in _go + [RCSettings._button(bottom, "Back  (Esc)", close)]:
		button.custom_minimum_size.x = 190
		RCSettings._paint(button, false)
	for field: LineEdit in [_address, _password]:
		field.text_submitted.connect(func(_text: String) -> void: _join())
	var file := ConfigFile.new()
	file.load(FILE)
	_name.text = file.get_value("multiplayer", "name", "Player")
	_usual = RCLink.config()
	# What was typed last time, unless server.cfg has been changed since.
	for field: Array in [["address", _address, "127.0.0.1"], ["password", _password, ""]]:
		var usual := str(_usual.get_value("join", field[0], field[2]))
		var same: bool = str(file.get_value("multiplayer", "usual_" + field[0], field[2])) == usual
		field[1].text = str(file.get_value("multiplayer", field[0], usual)) if same else usual
	_bots = file.get_value("multiplayer", "bots", 2)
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
	_says.text = "Others can join you at this computer's address if UDP port %d is let through to it." % RCLink.PORT

## Gives up on joining, too.
func close() -> void:
	if _client:
		var leaving := _client
		_client = null
		leaving.leave()
	_hide()

func _hide() -> void:
	_root.hide()
	_set_busy(false)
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

func _host() -> void:
	if _client:
		return
	if _server < 0 or not OS.is_process_running(_server):
		# The same program, with no window. It closes by itself once everyone has gone.
		var project := PackedStringArray() if OS.has_feature("template") else PackedStringArray(["--path", ProjectSettings.globalize_path("res://")])
		_server = OS.create_process(OS.get_executable_path(), PackedStringArray(["--headless"]) + project + PackedStringArray(["--", "--serve", "--until-empty", "--port=%d" % RCLink.PORT, "--password=", "--bots=%d" % _bots]))
		if _server < 0:
			_says.text = "Couldn't start a server."
			return
	_connect_to("127.0.0.1")

func _join() -> void:
	_connect_to(_address.text)

func _connect_to(address: String) -> void:
	if _client:
		return
	var builder: RCBuilder = $"../Builder"
	if not builder.design.seat:
		_says.text = "Your robot needs a pilot seat first."
		return
	var file := ConfigFile.new()
	for setting: Array in [["name", _name.text], ["address", _address.text], ["password", _password.text], ["bots", _bots],
			["usual_address", _usual.get_value("join", "address", "127.0.0.1")], ["usual_password", _usual.get_value("join", "password", "")]]:
		file.set_value("multiplayer", setting[0], setting[1])
	file.save(FILE)
	_set_busy(true)
	_says.text = "Joining..."
	_client = RCClient.new()
	_client.begun.connect(_on_begun)
	_client.ended.connect(_on_ended)
	add_child(_client)
	_client.password = _password.text
	_client.go(address, _name.text, builder.design.connected())

func _set_busy(on: bool) -> void:
	for button in _go:
		button.disabled = on

func _on_begun() -> void:
	_hide()
	_drive.start(_client)

func _on_ended(why: String) -> void:
	_client = null
	if _drive.active:
		_drive.stop()
		$"../Builder".say(why)
	elif is_open():
		_set_busy(false)
		_says.text = why
