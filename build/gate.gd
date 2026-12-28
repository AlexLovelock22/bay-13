class_name RCGate
extends CanvasLayer
## What there is until somebody's signed in: the empty bay, and a way to sign in. Everything anyone has belongs to an account, so till then nothing's
## loaded, and no key or click gets past this but the settings'. Where there's no accounts service to sign in to, it never shows (RCPlayer.is_nobody).

var _root := Control.new()
var _shade := ColorRect.new()
var _plate := RCPlate.new()
var _title := RCUi.text(40, Color.WHITE, 700)
var _says := RCInventory._text(19, RCInventory.QUIET)
var _code := RCUi.text(54, RCUi.AMBER, 700)
var _trouble := RCInventory._text(17, RCUi.AMBER)
var _go: Button

@onready var _account: RCAccount = $"../Account"
@onready var _garage: RCGarageMenu = $"../Garage"
@onready var _lobby: RCLobby = $"../Lobby"
@onready var _builder: RCBuilder = $"../Builder"
@onready var _drive: RCDrive = $"../Drive"
@onready var _camera: Camera3D = $"../Camera"

func _ready() -> void:
	layer = 19 # over the garage and the lobby, under the settings
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_shade)
	_shade.color = Color(0.01, 0.02, 0.03, 0.62)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_plate)
	_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 620
	rows.add_theme_constant_override("separation", 18)
	_plate.add_child(rows)
	rows.add_child(_title)
	for one: Label in [_says, _trouble]:
		one.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		one.custom_minimum_size.x = 620
	rows.add_child(_says)
	_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_code)
	rows.add_child(_trouble)
	_go = RCSettings._button(rows, "", _on_go)
	_go.custom_minimum_size.y = 58
	_go.add_theme_font_size_override("font_size", 22)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	foot.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(foot)
	for button: Button in [RCSettings._button(foot, "Settings", func() -> void: get_parent()._settings.open()), RCSettings._button(foot, "Quit game", func() -> void: get_tree().quit())]:
		button.custom_minimum_size = Vector2(150, 38)
		RCSettings._paint(button, false)
	_plate.resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)
	_account.changed.connect(_tell)
	hide()
	_look()

func is_open() -> bool:
	return visible

func _process(_delta: float) -> void:
	_look()
	if visible and not _is_covered(): # whatever was over it has just closed
		_camera.held = true
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _is_covered() -> bool:
	return get_parent()._settings.is_open()

# Up as soon as there's nobody here, but never in the middle of a match.
func _look() -> void:
	var up := RCPlayer.is_nobody() and not _drive.active
	if up == visible:
		return
	visible = up
	if not up:
		return
	_builder.show_inventory(false)
	if _lobby.is_open() or _lobby.waiting():
		_lobby.give_up()
	_garage.show_page("garage")
	_garage.open(true) # for its view of the bay. What's on it is hidden
	_tell()
	_plate.reset_size()
	_centre()
	_plate.arrive()

func _tell() -> void:
	if not visible:
		return
	var state := _account.state
	var busy := state in [RCAccount.ASKING, RCAccount.WAITING]
	_title.text = "BAY 13"
	_code.visible = state == RCAccount.WAITING
	_code.text = _account.code
	match state:
		RCAccount.ASKING:
			_says.text = "One moment"
		RCAccount.WAITING:
			_says.text = "Sign in on the page that's opened in your web browser. It should show the same code as here:"
		RCAccount.ARRIVING:
			_says.text = "Getting your robots"
		_:
			_says.text = "Sign in to get to your garage. Your robots, parts and bolts are kept in your account, on any computer you play on."
	_trouble.text = _account.trouble
	_trouble.visible = _trouble.text != ""
	_go.visible = state != RCAccount.ARRIVING
	_go.text = "Cancel" if busy else "Sign in with Steam"
	RCSettings._paint(_go, not busy)
	_plate.reset_size()

func _on_go() -> void:
	if _account.state in [RCAccount.ASKING, RCAccount.WAITING]:
		_account.cancel()
	else:
		_account.start()

func _centre() -> void:
	var view := _root.get_viewport_rect().size
	_plate.scale = Vector2.ONE * minf(view.y / 1080.0, view.x / 900.0)
	_plate.position = (view - _plate.size * _plate.scale) / 2.0

func _input(event: InputEvent) -> void:
	if not visible or _is_covered() or not (event is InputEventKey or event is InputEventJoypadButton) or RCKeys.is_it(event, "fullscreen"):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _go.visible:
		if not _account.state in [RCAccount.ASKING, RCAccount.WAITING]:
			_on_go()
	get_viewport().set_input_as_handled()
