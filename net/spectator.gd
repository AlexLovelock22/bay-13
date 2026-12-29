class_name RCSpectator
extends Control
## Watching a match instead of playing in it: the old code (RCLobby.SECRET), typed during one, hands your robot to a bot
## (net/wanderer.gd) and lets the camera go. It follows whichever robot you like, or flies free. The code again hands it back.
## The server isn't told. Your own computer drives your robot whoever's at the controls, so to everyone else nothing's changed.
## It pays nothing: from then until the round's over your pay stays as it was (net/client.gd).

const WIDE := 560.0
const TALL := 108.0
const FAR := 40.0 # m/s the camera flies at, until the wheel says otherwise

var on := false
var speed := FAR
var _drive: RCDrive
var _client: RCClient
var _bot: RCWanderer
var _for: RCArena.Entry # whose controls it has
var _typed: Array[Key] = [] # the last few keys, in case they're the code

func _init(drive: RCDrive, client: RCClient) -> void:
	_drive = drive
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_priority = 80 # after the robots and the camera have moved
	hide()

## Whether that was the last key of the code.
func is_code(key: Key) -> bool:
	_typed.append(key)
	if _typed.size() > RCLobby.SECRET.size():
		_typed.pop_front()
	return _typed == RCLobby.SECRET

func begin() -> void:
	on = true
	_for = _client.mine
	_bot = RCWanderer.new(_for, _client.arena)
	_bot.gives_up = false # only the server can say a robot's destroyed
	_client.watching = true
	_client.watched = -1
	next(1)
	show()

func end() -> void:
	on = false
	_bot = null
	_client.watching = false
	_client.watched = -1
	hide()

## The robot being followed. Null while it's destroyed, or the camera's flying free.
func robot() -> RCRobot:
	return _client.beside() if on else null

## The next robot along, your own side's first, or the one before.
func next(way: int) -> void:
	var all := _client.everyone()
	if not all:
		return
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[1] == b[1] else a[1] == _client.team)
	var numbers := all.map(func(who: Array) -> int: return who[0])
	var at := numbers.find(_client.watched)
	if at < 0: # it's destroyed, or this is the first
		at = maxi(numbers.find(_client._number), 0) if _client.watched < 0 else 0
	else:
		at = posmod(at + way, numbers.size())
	_client.watched = numbers[at]

## Lets go of it, to fly round, or goes back to the nearest one.
func fly(free: bool) -> void:
	if free:
		_client.watched = -1
		return
	var here := get_viewport().get_camera_3d().global_position
	var nearest := INF
	for who in _client.everyone():
		var away: float = who[2].middle().distance_to(here)
		if away < nearest:
			nearest = away
			_client.watched = who[0]

## Every physics step: the bot drives your robot.
func step(delta: float) -> void:
	var controls := _for.controls
	if _client.is_held():
		controls.throttle = 0.0
		controls.steer = 0.0
		controls.climb = 0.0
		controls.firing = false
		return
	var asked := controls.reload
	_bot.step(delta)
	var guns := _for.robot.guns if _for.robot else null
	if not guns:
		controls.firing = false
	elif controls.reload and not asked and guns.has_rails() and not guns.reloading(): # the bot's just decided to: the server has to know
		_client.reloaded()

func _process(_delta: float) -> void:
	if not on or not _drive.client:
		return
	if _client.watched >= 0 and not _client.is_here(_client.watched): # it's gone: bots change with every round
		next(1)
	queue_redraw()

func _draw() -> void:
	if not on or not _drive.client or _client.over:
		return
	var s := size.y / 1080.0
	draw_set_transform(Vector2(size.x / 2.0, size.y - (TALL + 14.0) * s), 0.0, Vector2.ONE * s)
	var half := WIDE / 2.0 + 8.0 # it stands on the bottom of the screen
	RCUi.metal(self, PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half + 60, TALL + 18), Vector2(-half - 60, TALL + 18)]))
	RCUi.lamp(self, Vector2(4 - half, 0), Vector2(half - 4, 0), RCUi.CYAN)
	var number := _client.watched
	if number < 0:
		RCUi.say(self, "FLYING FREE", Vector2(0, 38), 26, RCUi.ARMOUR, HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		RCUi.say(self, "%s  move    %s / %s  up, down    %s%d m/s" % [RCKeys.mark("fly_ahead") if RCGamepad.used else RCKeys.say_all(["fly_ahead", "fly_left", "fly_back", "fly_right"]), RCKeys.mark("fly_up"), RCKeys.mark("fly_down"),
			"" if RCGamepad.used else "wheel  ", roundi(_drive.fly_speed())],
			Vector2(0, 64), 15, Color(RCUi.ARMOUR, 0.8))
	else:
		_draw_watched(number, RCMatchHud.OURS if _client.team_of(number) == _client.team else RCMatchHud.THEIRS)
	draw_rect(Rect2(-WIDE / 2.0 + 20.0, 79, WIDE - 40.0, 1), Color(RCUi.EDGE, 0.8))
	RCUi.say(self, RCKeys.fill("{^fire} / {second}: next / previous    %s: %s    {leave}: leave    Code: play again" % [RCPadIcons.of(JOY_BUTTON_Y) if RCGamepad.used else RCKeys.says("sky"), "follow a robot" if number < 0 else "fly free"], true),
		Vector2(0, 98), 13, Color(RCUi.ARMOUR, 0.75))

# Its name, how whole it is and what it's doing, so there's something to go by when you say what bots do badly.
func _draw_watched(number: int, color: Color) -> void:
	var left := -WIDE / 2.0 + 20.0
	var icon: Texture2D = RCMatchHud.CLASSES.get(_client.weapon_of(number))
	if icon:
		draw_texture_rect(icon, Rect2(left, 14, 30, 30), false, color.lightened(0.3))
	RCUi.say(self, RCMatchHud.fitted(_client.called(number), 26, 290, 700), Vector2(left + 42, 39), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 700)
	var right := WIDE / 2.0 - 20.0
	var entry := _client._entry(number)
	if not entry or not entry.robot:
		RCUi.say(self, "DESTROYED", Vector2(right, 39), 22, RCUi.RED, HORIZONTAL_ALIGNMENT_RIGHT, 700)
		return
	var who := entry.robot
	var whole := who.wholeness()
	RCUi.say(self, "%d%%" % clampi(ceili(whole * 100.0), 1, 100), Vector2(right, 39), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 700)
	RCUi.lamps(self, Rect2(right - 172, 24, 108, 12), 12, whole, color)
	var guns := who.weapons.size() + who.blades.size()
	var had := entry.design.weapons.size()
	RCUi.say(self, "T%d    %d of %d guns    %d m/s    %s" % [entry.design.tier(), guns, maxi(had, guns), roundi(who.body.linear_velocity.length()), doing(entry)], Vector2(left, 68), 16, Color(RCUi.ARMOUR, 0.9), HORIZONTAL_ALIGNMENT_LEFT)

## What it's trying to do, from what it's doing with the controls.
static func doing(entry: RCArena.Entry) -> String:
	var controls := entry.controls
	var going := "backing up" if controls.throttle < -0.1 else "standing still" if absf(controls.throttle) < 0.1 and absf(controls.steer) < 0.1 else "turning hard" if absf(controls.steer) > 0.9 else "driving on"
	return going + (", shooting" if controls.firing else "")
