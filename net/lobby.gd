class_name RCLobby
extends CanvasLayer
## The BATTLE screen, on N while building: pick a mode (build/modes.gd) and play it. That joins the match on the usual server, or
## the queue for your robot's tier, where you can go on building until its match starts. A board shows how many are in each tier's
## (net/queue_board.gd). There's also Advanced, for joining any other server and starting one
## on this computer. It's always there while the game's being made. In the game people have, it takes the old code: SECRET.

signal paid(pay: PackedInt32Array) ## For the match they're just back from (RCPay).

const FILE := "user://multiplayer.cfg"
const SECRET: Array[Key] = [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT]
const SETTLE := 3.0 # seconds your robot has to have been another tier before you change queues
const SWAPPED := 1.2 # and if you picked another one here. The server won't hear of it sooner (RCServer.AGAIN)
const HOST_PORT := RCLink.PORT + 1 # for one started here, as this computer may have another server running (tools/dev.ps1)
const BOTS: Array[int] = [0, 3, 6, 10] # each side made up to this many
const KILLS := { 10: 25 } # to win, where it's not the usual: with this many it'd be over in no time

static var in_the_making := OS.is_debug_build() ## Not the game that people have: Advanced is hidden there.
static var _server := -1 # the one we started: its process id
static var _served := [] # and what we asked it for
const KEY := "res://builds/dev/match_key.txt" # lets one started here pay into this computer's own accounts. tools/dev.ps1 makes it

var _root := Control.new()
var _back := ColorRect.new() # the chosen mode's picture, out of focus
var _shown := "" # whose that is
var _fade := 1.0
var _page := Control.new() # everything, laid out as if the screen were 1080 high
var _head := Head.new()
var _foot := Foot.new() # what you're bringing, and PLAY
var _cards := RCModeCards.new()
var _play := RCPlayButton.new()
var _leave: Button
var _robot := RCUi.text(26, Color.WHITE, 700)
var _robot_about := RCUi.text(16, RCInventory.QUIET, 600)
var _robot_kind := TextureRect.new()
var _panel := RCPlate.new() # Advanced
var _more: Button
var _typed: Array[Key] = [] # the last few keys, in case they're the code
var _were: Array[int] = [] # and which mode was picked before each, as the arrows change that too
var _address := LineEdit.new()
var _usual: ConfigFile # what server.cfg says
var _says := RCUi.text(18, Color(0.84, 0.88, 0.91))
var _bots := 6
var _bot_buttons: Array[Button] = []
var _play_what := "deathmatch" # what a server we start plays: one of RCModes.LIST
var _mode_buttons: Array[Button] = []
var _go: Array[Button] = []
var _line := RCInventory._text(20, RCInventory.ACCENT) # shown over everything but this screen while in the queue
var _client: RCClient
var _board := RCQueueBoard.new()
var _banner: RCMatchBanner # how the last one went
var _watch: RCWatch
var _signing_in := false
var _asked := false # whether they want to get back into the match they lost the line to
var _changed := 0.0 # seconds your robot's been a different tier from the queue you're in

@onready var _drive: RCDrive = $"../Drive"
@onready var _account: RCAccount = $"../Account"
@onready var _friends: RCFriends = $"../Friends"

func _ready() -> void:
	layer = 19
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.hide()
	_make_back()
	_make_page()
	if in_the_making:
		_make_advanced()
	_line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_line.add_theme_constant_override("outline_size", 6)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.hide()
	add_child(_line)
	_line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_line.offset_top = 150 # under the tabs at home
	var file := ConfigFile.new()
	file.load(FILE)
	_usual = RCLink.config()
	_watch = RCWatch.new(str(_usual.get_value("join", "address", RCLink.USUAL)))
	_watch.changed.connect(func() -> void:
		if not _client:
			_board.trying = _watch.trying
			_board.news = _watch.news)
	add_child(_watch)
	_watch.start()
	_address.text = file.get_value("multiplayer", "address", "127.0.0.1")
	_bots = file.get_value("multiplayer", "fill", 6)
	_play_what = RCModes.called(str(file.get_value("multiplayer", "mode", ""))).key
	_mark()
	_account.changed.connect(_on_account)
	_friends.set_off.connect(_on_set_off)
	_friends.changed.connect(func() -> void:
		if is_open() and not _client:
			_tell())
	_set_busy(false)
	get_viewport().size_changed.connect(_place)

func _make_back() -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/mode_card.gdshader")
	for one: Array in [["lean", 0.0], ["blur", 5.0], ["lit", 0.55], ["zoom", 1.15]]:
		look.set_shader_parameter(one[0], one[1])
	_back.material = look
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_back)
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.010, 0.016, 0.022, 0.66)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _make_page() -> void:
	_root.add_child(_page)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(_head)
	_leave = RCSettings._button(_page, "Back  (Esc)", close)
	RCSettings._paint(_leave, false)
	_page.add_child(_cards)
	_cards.chosen.connect(func(_mode: int) -> void: _tell())
	_cards.played.connect(_on_play)
	_page.add_child(_board)
	_board.picked.connect(_bring)
	_page.add_child(_foot)
	_foot.add_child(_play)
	_play.pressed.connect(_on_play)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_says.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_says.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_foot.add_child(_says)
	_robot_kind.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_robot_kind.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_robot_kind.modulate = RCUi.CYAN
	for piece: Control in [_robot_kind, _robot, _robot_about]:
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_foot.add_child(piece)

## Joining any server, or starting one here.
func _make_advanced() -> void:
	_page.add_child(_panel)
	_panel.hide()
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	_panel.add_child(rows)
	_field(rows, "Server address", _address)
	var modes := _row(rows, "Gamemode, if you start one")
	for mode in RCModes.LIST:
		_mode_buttons.append(RCSettings._button(modes, mode.name.capitalize(), func() -> void:
			_play_what = mode.key
			_mark()))
		_mode_buttons.back().custom_minimum_size.x = 150
	var row := _row(rows, "Made up with bots to, if you start one")
	for count in BOTS:
		_bot_buttons.append(RCSettings._button(row, "%d v %d" % [count, count] if count else "No bots", func() -> void:
			_bots = count
			_mark()))
	var others := HBoxContainer.new()
	others.add_theme_constant_override("separation", 8)
	others.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(others)
	_go.append(RCSettings._button(others, "Join that server", _join))
	_go.append(RCSettings._button(others, "Start one here and join", _host))
	_more = RCSettings._button(_page, "Advanced", func() -> void: _show_advanced(not _panel.visible))
	for button: Button in _go + [_more]:
		button.custom_minimum_size.x = 190
		RCSettings._paint(button, false)
	_address.text_submitted.connect(func(_text: String) -> void: _join())
	_panel.resized.connect(_place)

# Whether that was the last key of the code.
func _is_secret(key: Key) -> bool:
	_typed.append(key)
	_were.append(_cards.at)
	if _typed.size() > SECRET.size():
		_typed.pop_front()
		_were.pop_front()
	return _typed == SECRET

func _show_advanced(on: bool) -> void:
	_address.release_focus()
	_panel.visible = on
	if on:
		_panel.reset_size()
		_place()
		_panel.arrive()

func _row(into: Container, named: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	into.add_child(row)
	var label := RCInventory._text(17, Color.WHITE)
	label.text = named
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row

static func style_field(field: LineEdit) -> void:
	field.custom_minimum_size.x = 320
	field.add_theme_font_override("font", RCUi.font(500))
	field.add_theme_font_size_override("font_size", 17)

func _field(into: Container, named: String, field: LineEdit) -> void:
	style_field(field)
	_row(into, named).add_child(field)

func _mark() -> void:
	for i in _bot_buttons.size():
		RCSettings._paint(_bot_buttons[i], BOTS[i] == _bots)
	for i in _mode_buttons.size():
		RCSettings._paint(_mode_buttons[i], RCModes.LIST[i].key == _play_what)

func _place() -> void:
	var view := _root.get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0)
	var wide := view.x / by
	var tall := view.y / by
	_page.scale = Vector2.ONE * by
	_page.size = Vector2(wide, tall)
	_head.size = Vector2(wide, Head.DEEP)
	_leave.size = Vector2(170, 40)
	_leave.position = Vector2(wide - 48 - 170, 40)
	# The first card runs off the left of the screen, and the board off the right.
	_cards.position = Vector2(-RCModeCards.OFF, 112)
	# The board leans with the cards, so it starts where the last one's foot has made room for it.
	_cards.size = Vector2(wide - 48 + RCModeCards.OFF - RCQueueBoard.WIDE + RCModeCards.LEAN - RCModeCards.GAP, tall - 112 - 196)
	_board.position = Vector2(wide - 48 - RCQueueBoard.WIDE, 112)
	_board.size = Vector2(RCQueueBoard.WIDE + 48 + 8, tall - 112 - 196)
	_play.size = _play.custom_minimum_size
	_foot.position = Vector2(0, tall - Foot.TALL)
	_foot.size = Vector2(wide, Foot.TALL)
	_play.position = Vector2(wide - 48 - _play.size.x, 0)
	_foot.step = _play.position.x - 40.0
	_says.size = Vector2(500, 100)
	_says.position = Vector2(_play.position.x - 64 - _says.size.x, 48)
	_robot_kind.size = Vector2(46, 46)
	_robot_kind.position = Vector2(52, 76)
	_robot.position.y = 66 # how far along they are is up to _tell()
	_robot_about.position.y = 101
	if _more:
		_more.size = Vector2(190, 40)
		_more.position = Vector2(wide - 48 - 170 - 200, 40)
		_panel.position = Vector2(wide - 48 - _panel.size.x, 96)

func is_open() -> bool:
	return _root.visible

func open() -> void:
	_root.show()
	_place()
	if _more:
		_show_advanced(false)
	_board.look()
	_cards.arrive()
	RCInventory.bring_in([[_head, Vector2(0, -120)], [_board, Vector2(600, 0)], [_foot, Vector2(0, 190)]])
	$"../Camera".held = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tell()

func _mode() -> Dictionary:
	return RCModes.LIST[_cards.at]

## What's chosen, and what you'd be bringing.
func _tell() -> void:
	var design: RCDesign = $"../Builder".design
	_robot.text = RCGarage.name_of(RCGarage.current())
	_robot_about.text = "T%d    %d / %d CPU    %d parts" % [design.tier(), design.cpu, RCLevels.budget(), design.blocks.size()] if design.seat else "It needs a pilot seat before it can fight"
	_robot_about.add_theme_color_override("font_color", RCInventory.QUIET if design.seat and design.cpu <= RCLevels.budget() else RCUi.RED)
	_robot_kind.texture = RCMatchHud.CLASSES.get(design.weapon_type())
	var x := 116.0 if _robot_kind.texture else 52.0
	_robot.position.x = x
	_robot_about.position.x = x
	_board.tier = design.tier()
	if not _client:
		_says.text = _platoon_says() if _friends.is_together() and _mode().ready else "Your robot's T%d, so it plays T%d matches. Bots fill any gaps, and you can leave whenever you like." % [design.tier(), design.tier()] if _mode().ready else "This one isn't ready to play yet."
	_set_busy(_client != null)
	if _is_stranger() and _mode().ready:
		_on_account()

func _platoon_says() -> String:
	var held := _friends.holds_up()
	return held if held else "Your platoon's ready, and plays T%d matches. Start whenever you like." % _friends.plays() if _friends.is_leading() else "Your platoon's ready. Waiting for %s to start." % _friends.members()[0].name

func _process(delta: float) -> void:
	if _friends.platoon:
		var design: RCDesign = $"../Builder".design
		_friends.bring(design.tier() if design.seat else 0)
	if waiting():
		_keep_place(delta)
	if not _asked and not _client and not is_open():
		_ask_back()
	if not is_open():
		return
	var look: ShaderMaterial = _back.material
	look.set_shader_parameter("size", _back.size)
	if _shown != _mode().key: # the last one's fades into this one's
		look.set_shader_parameter("one", RCModes.pictures(_mode())[0] if not _shown else look.get_shader_parameter("two"))
		look.set_shader_parameter("two", RCModes.pictures(_mode())[0])
		_shown = _mode().key
		_fade = 0.0
	_fade = minf(_fade + delta / 0.5, 1.0)
	look.set_shader_parameter("blend", _fade)
	if _board.news:
		_board.queue_redraw() # it counts down

# The server's only keeping their place for so long.
func _ask_back() -> void:
	var garage: RCGarageMenu = $"../Garage"
	if not garage.can_ask() or _is_stranger() or $"../Tutorial".is_running():
		return
	_asked = true
	var there := RCWayBack.address()
	if there:
		garage.ask("Get back into your match?", "You lost the line to it. A bot has your robot for now, and your score's as you left it.", func() -> void:
			if RCWayBack.address():
				open() # which shows how it's going
				_connect_to(there, true, true)
			else:
				$"../Builder".say("It couldn't wait any longer."), RCWayBack.drop, ["Not now", "Get back in"])

## Brings another robot from the garage.
func _bring(key: String) -> void:
	$"../Garage".bring(key)
	_changed = SETTLE - SWAPPED
	_board.show_tier($"../Builder".design.tier())
	_tell()

# In the queue, which has to be the one for the robot that's out now.
func _keep_place(delta: float) -> void:
	var design: RCDesign = $"../Builder".design
	var tier := _client.design.tier()
	_changed = _changed + delta if design.seat and design.tier() != tier else 0.0
	if _changed > SETTLE:
		_changed = 0.0
		_client.design = design.connected()
		tier = _client.design.tier()
		_client.come_in()
	_line.visible = not is_open() # the board says it there
	tier = _queue_tier()
	var news := _board.news
	var many := news.queued(tier) if news else 0
	_line.text = "T%d queue" % tier + (": %d waiting    %s" % [many, news.says(tier)] if many else "")

# A platoon waits in the queue for its best robot.
func _queue_tier() -> int:
	return maxi(_client.design.tier(), _friends.plays())

func waiting() -> bool:
	return _client and _client.waiting

## Gives up on joining, too, but stays in the queue.
func close() -> void:
	if _client and not waiting():
		_client.leave()
	RCSound.menu("close")
	_hide()

## Out of the queue as well: nobody's signed in any more.
func give_up() -> void:
	if _client:
		_client.leave()
	_hide()

func _hide() -> void:
	_root.hide()
	_set_busy(waiting())
	$"../Camera".held = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if is_open():
		var key := event as InputEventKey
		if not key or $".."._settings.is_open():
			return
		if _is_secret(key.keycode):
			if not _more:
				_make_advanced()
				_mark()
				_set_busy(_client != null)
			_cards.pick(_were[0])
			_show_advanced(true)
			RCSound.menu("open")
		elif key.keycode == KEY_ESCAPE:
			if _more and _panel.visible:
				_show_advanced(false)
			else:
				close()
		elif _more and _address.has_focus():
			return
		elif key.keycode == KEY_LEFT or RCKeys.is_it(key, "fly_left"):
			_cards.pick(_cards.at - 1)
		elif key.keycode == KEY_RIGHT or RCKeys.is_it(key, "fly_right"):
			_cards.pick(_cards.at + 1)
		elif key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_on_play()
		else:
			return
		get_viewport().set_input_as_handled()
	elif RCKeys.is_it(event, "multiplayer") and not _drive.active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		open()
		get_viewport().set_input_as_handled()

# --- Getting in ---

func _on_play() -> void:
	if _client:
		var leaving := _client
		leaving.leave()
	elif not _mode().ready:
		_cards.refuse()
		RCSound.menu("no")
	elif _is_stranger() and _account.state in [RCAccount.ASKING, RCAccount.WAITING]:
		_account.cancel()
	elif _friends.is_together():
		var why := await play_together()
		if why:
			_says.text = why
			RCSound.menu("no")
	else:
		_connect_to(str(_usual.get_value("join", "address", RCLink.USUAL)))

## Whoever leads the platoon starts it, and everyone else says whether they're ready. Returns what went wrong, or "".
func play_together() -> String:
	if _client:
		_client.leave()
		return ""
	if not $"../Builder".design.seat:
		return "Your robot needs a pilot seat first."
	if RCLevels.too_big($"../Builder".design.cpu):
		return RCLevels.too_big($"../Builder".design.cpu)
	return await _friends.go() if _friends.is_leading() else await _friends.be_ready(not _friends.mine().get("ready", false))

func _on_set_off() -> void:
	if _drive.active and _drive.client or $"../Tutorial".is_running():
		return
	if _client:
		_client.leave()
	_connect_to(str(_usual.get_value("join", "address", RCLink.USUAL)))
	if _client and not is_open():
		$"../Builder".say("Your platoon's off to a match")

# Nobody plays without signing in, wherever there's an accounts service to sign in to.
func _is_stranger() -> bool:
	return RCAccount.is_offered() and _account.state != RCAccount.IN

func _on_account() -> void:
	if _client or not is_open():
		return
	_set_busy(false)
	match _account.state:
		RCAccount.ASKING:
			_says.text = "One moment"
		RCAccount.WAITING:
			_says.text = "Sign in on the page that's opened in your web browser. It should show this code:  %s" % _account.code
		RCAccount.ARRIVING:
			_says.text = "Go back to your garage to finish signing in." if _drive.active else "Getting what's yours"
		RCAccount.IN:
			if _signing_in:
				_says.text = "You're signed in as %s." % RCPlayer.named()
		_:
			_says.text = _account.trouble if _account.trouble else "Sign in with Steam to play."
	_signing_in = _account.state in [RCAccount.ASKING, RCAccount.WAITING, RCAccount.ARRIVING]

# There's no match to go straight into, or there is now.
func _on_queued(position: int) -> void:
	var builder: RCBuilder = $"../Builder"
	if position == 0:
		_line.hide()
		var client := _client
		if RCPlayer.is_signed_in():
			await _account.settle()
			if not is_instance_valid(client) or client != _client: # they've left the queue
				return
		if builder.design.seat:
			_client.design = builder.design.connected() # it may have changed since
		_client.come_in()
		return
	var tier := _queue_tier()
	_says.text = "You're in the T%d queue. Bots fill any gaps when it starts. Close this and keep building if you like: you'll be taken in with the robot you have then." % tier
	_set_busy(true)

func _host() -> void:
	if _client:
		return
	var key := _dev_key()
	var wanted := [_play_what, _bots, key]
	var running := _server >= 0 and OS.is_process_running(_server)
	if running and _served != wanted: # it can't change what it's playing
		OS.kill(_server)
		running = false
	if not running:
		_served = wanted
		# The same program, with no window. It closes by itself once everyone has gone.
		var project := PackedStringArray() if OS.has_feature("template") else PackedStringArray(["--path", ProjectSettings.globalize_path("res://")])
		if key: # not on its command line, where anything could read it
			OS.set_environment("BAY13_ACCOUNTS", RCPlayer.accounts())
			OS.set_environment("BAY13_MATCH_KEY", key)
		_server = OS.create_process(OS.get_executable_path(), PackedStringArray(["--headless"]) + project + PackedStringArray(["--", "--serve", "--until-empty", "--port=%d" % HOST_PORT, "--mode=" + _play_what, "--fill=%d" % _bots, "--kills=%d" % KILLS.get(_bots, 15), "--wait=5"]))
		if key:
			OS.unset_environment("BAY13_ACCOUNTS")
			OS.unset_environment("BAY13_MATCH_KEY")
		if _server < 0:
			_says.text = "Couldn't start a server."
			return
	_connect_to("127.0.0.1:%d" % HOST_PORT, key != "")

# "" if there are no accounts on this computer, and never in the game people have.
static func _dev_key() -> String:
	if OS.has_feature("template") or not RCPlayer.accounts().begins_with("http://localhost:") or not FileAccess.file_exists(KEY):
		return ""
	return FileAccess.get_file_as_string(KEY).strip_edges()

func _join() -> void:
	_connect_to(_address.text)

# Ours is one we started, that knows about accounts.
func _connect_to(address: String, ours := false, returning := false) -> void:
	if _client:
		return
	var builder: RCBuilder = $"../Builder"
	if not builder.design.seat:
		_says.text = "Your robot needs a pilot seat first."
		return
	if _is_stranger():
		_account.start()
		return
	if not returning and RCLevels.too_big(builder.design.cpu):
		_says.text = RCLevels.too_big(builder.design.cpu)
		RCSound.menu("no")
		return
	var file := ConfigFile.new()
	for setting: Array in [["address", _address.text], ["fill", _bots], ["mode", _play_what]]:
		file.set_value("multiplayer", setting[0], setting[1])
	file.save(FILE)
	_set_busy(true)
	_says.text = "Getting back into your match..." if returning else "Joining..."
	_watch.stop() # there's only the one line
	_client = RCClient.new()
	_client.returning = returning
	_client.begun.connect(_on_begun)
	_client.ended.connect(_on_ended)
	add_child(_client)
	_client.queued.connect(_on_queued)
	_client.news_heard.connect(func(numbers: PackedInt32Array) -> void: _board.news = RCNews.read(numbers))
	_client.banked.connect(_account.look_soon)
	_client.warned.connect(func() -> void:
		if not waiting() or not _client.notice(): # it's on the match's own screen
			return
		if is_open():
			_says.text = _client.notice()
		else:
			$"../Builder".say(_client.notice()))
	if RCPlayer.is_signed_in() and (ours or address == str(_usual.get_value("join", "address", RCLink.USUAL))): # nobody else's server gets to say it's you
		var client := _client
		var shows := await _account.bring_pass()
		if not is_instance_valid(client) or client != _client: # they've thought better of it
			return
		if not shows:
			_client.leave("Can't get into your account. " + _account.trouble)
			return
		_client.pass_ = shows
	_client.go(address, RCPlayer.named(), builder.design.connected())

func _set_busy(on: bool) -> void:
	_play.busy = on
	_play.ready_ = _mode().ready
	_play.says = "LEAVE THE QUEUE" if waiting() else "CANCEL" if on or _is_stranger() and _account.state in [RCAccount.ASKING, RCAccount.WAITING] else "SIGN IN TO PLAY" if _is_stranger() and _mode().ready else "PLAY" if _mode().ready else "NOT READY YET"
	if not on and _friends.is_together() and _mode().ready and not _is_stranger():
		var ready_: bool = _friends.mine().get("ready", false)
		_play.says = "PLAY" if _friends.is_leading() else "YOU'RE READY" if ready_ else "READY"
		_play.ready_ = _friends.holds_up() == "" if _friends.is_leading() else not ready_
	_play.under = "" if on or not _mode().ready else "ENTER"
	for button in _go:
		button.disabled = on

func _on_begun() -> void:
	if $"../Builder".has_seat():
		_drive.go(_client, _clear_the_way)
	else:
		_clear_the_way()
		_client.leave("Your robot needs a pilot seat to play.")

# Everything that's open closes.
func _clear_the_way() -> void:
	_put_away_banner()
	_line.hide()
	var settings: RCSettings = $".."._settings
	if settings.is_open():
		settings.close()
	$"../Garage".close()
	if _drive.active: # passing the time in the test area
		_drive.stop()
	_hide()

## Whether how the last match went is still being said.
func has_banner() -> bool:
	return is_instance_valid(_banner)

func _put_away_banner() -> void:
	if is_instance_valid(_banner):
		_banner.queue_free()
	_banner = null

func _on_ended(why: String) -> void:
	var said := RCMatchBanner.sum_up(_client) if _client else {}
	if said:
		_put_away_banner()
		_banner = RCMatchBanner.new(said)
		add_child(_banner)
		if said.pay:
			paid.emit(said.pay)
	if _client and _client.returning and why.begins_with("No answer"):
		why = "Couldn't get back in: the server isn't answering. It may have stopped."
		if _client.is_near(): # it's not the line, then: it's gone
			RCWayBack.drop()
	_client = null
	_asked = false
	_account.look_soon(2.0) # you're paid for a match you leave, too
	_watch.start()
	_line.hide()
	_set_busy(false)
	if _drive.active and _drive.client:
		_drive.client = null # it's about to go, before the drive's over
		_drive.back($"../Builder".say.bind(why))
	elif is_open():
		_says.text = why
		if not why:
			_tell()
	elif why:
		$"../Builder".say(why)

## Hung along the top, the same shape as the bar at home, with the screen's name on it.
class Head extends Control:
	const DEEP := 78.0
	const RAIL := 12.0
	const HALF := 250.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size.x / 2.0
		RCUi.metal(self, PackedVector2Array([Vector2(-4, -4), Vector2(size.x + 4, -4), Vector2(size.x + 4, RAIL), Vector2(c + HALF + DEEP - RAIL, RAIL), Vector2(c + HALF, DEEP),
			Vector2(c - HALF, DEEP), Vector2(c - HALF - DEEP + RAIL, RAIL), Vector2(-4, RAIL)]))
		for side: float in [-1.0, 1.0]:
			RCUi.hazard(self, Rect2(c + side * (HALF + DEEP + 60.0) - 50.0, 3, 100, 5), 0.0, RCUi.HAZARD.darkened(0.15))
			RCUi.bolt(self, Vector2(c + side * (HALF + 8.0), 24), 3.5)
		RCUi.lamp(self, Vector2(c - HALF + 6, DEEP), Vector2(c + HALF - 6, DEEP), RCUi.AMBER)
		draw_string(RCUi.font(700, 88), Vector2(c - HALF, 57), "BATTLE", HORIZONTAL_ALIGNMENT_CENTER, HALF * 2.0, 50, Color.WHITE)

## Standing along the bottom. It steps up under PLAY.
class Foot extends Control:
	const TALL := 160.0
	const LOW := 48.0 # how far down it its top is, but for the step
	const HIGH := 20.0

	var step := 1000.0: # how far along that is
		set(to):
			step = to
			queue_redraw()

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		RCUi.metal(self, PackedVector2Array([Vector2(-4, LOW), Vector2(step - 28, LOW), Vector2(step, HIGH), Vector2(size.x + 4, HIGH), Vector2(size.x + 4, size.y + 4), Vector2(-4, size.y + 4)]))
		RCUi.lamp(self, Vector2(0, LOW), Vector2(step - 32, LOW), RCUi.CYAN)
		RCUi.hazard(self, Rect2(step + 40, size.y - 12, 100, 5), 0.0, RCUi.HAZARD.darkened(0.15))
		RCUi.bolt(self, Vector2(size.x - 16, HIGH + 14), 3.5)
		RCUi.bolt(self, Vector2(18, size.y - 14), 3.5)
