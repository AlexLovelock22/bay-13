class_name RCGamepad
extends Node
## What a controller's sticks, triggers and buttons are doing. Which button does what is in build/keys.gd, with the keys.
## A trigger's a button here too, with a number of its own, so nothing else has to know that Godot thinks it's a stick.

const LT := 100 as JoyButton
const RT := 101 as JoyButton
const TRIGGERS := { LT: JOY_AXIS_TRIGGER_LEFT, RT: JOY_AXIS_TRIGGER_RIGHT }
const PULLED := 0.35 # how far in a trigger counts as pressed
const LET_GO := 0.25 # and as let go again, so it doesn't flicker between the two
const FULL := 0.95 # sticks don't always get all the way to 1
const STRAIGHT := 0.18 # how far off straight ahead, or straight to the side, still counts as straight

## Turning, in degrees a second.
const TURN := 170.0
const TIP := 0.6 # up and down, next to that
const CURVE := 2.0 # over 1 is finer near the middle
const RUSH := 0.7 # how much faster it gets with the stick held right over, so turning round doesn't take long
const RUSH_AFTER := 0.1 # seconds
const RUSH_OVER := 0.35

static var used := false ## The last thing touched was a controller, not the keyboard or mouse.
static var make := "xbox" ## Whose names and pictures its buttons have: "xbox", "sony" or "nintendo" (build/pad_icons.gd).
static var faking := false ## A click or key that's going round now is a menu's, for the controller (build/pad_menus.gd).
static var _pointed := 0 # when that last put the pointer somewhere
static var _away := false # in another window, where a controller's still heard
static var _last := 0 # the one that was used last
static var _pulled := {} # controller -> its triggers that are pressed

func _init() -> void:
	name = "Gamepad"
	process_mode = PROCESS_MODE_ALWAYS

func _ready() -> void:
	Input.joy_connection_changed.connect(_on_plugged)

func _exit_tree() -> void:
	Input.joy_connection_changed.disconnect(_on_plugged)

func _on_plugged(which: int, _on: bool) -> void:
	_pulled.erase(which)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = true
		stop_buzz()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_away = false

func _input(event: InputEvent) -> void:
	if faking or event is InputEventMouseMotion and Time.get_ticks_msec() - _pointed < 150:
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		if not _away:
			_swap(true, event.device)
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion and event.relative.length() > 2.0:
		_swap(false, _last)

# From the keyboard to a controller or back, or to another controller.
static func _swap(on: bool, which: int) -> void:
	if on == used and which == _last:
		return
	used = on
	_last = which
	if on:
		make = _make_of(which)
	RCKeys.swapped()

static func _make_of(which: int) -> String:
	var named := Input.get_joy_name(which).to_lower()
	for one: Array in [["sony", ["ps3", "ps4", "ps5", "playstation", "dualshock", "dualsense", "sony"]], ["nintendo", ["nintendo", "switch", "joy-con"]]]:
		if one[1].any(func(part: String) -> bool: return named.contains(part)):
			return one[0]
	return "xbox"

func _process(_delta: float) -> void:
	for which: int in Input.get_connected_joypads():
		var pulled: Array = _pulled.get_or_add(which, [])
		for button: JoyButton in TRIGGERS:
			var was := button in pulled
			var now := Input.get_joy_axis(which, TRIGGERS[button]) > (LET_GO if was else PULLED)
			if now == was:
				continue
			if now:
				pulled.append(button)
			else:
				pulled.erase(button)
			var event := InputEventJoypadButton.new()
			event.device = which
			event.button_index = button
			event.pressed = now
			Input.parse_input_event(event)

## The pointer's about to be put somewhere, which isn't someone moving the mouse.
static func is_pointing() -> void:
	_pointed = Time.get_ticks_msec()

static func is_away() -> bool:
	return _away

## Whether an event is one of these buttons being pressed.
static func is_press(event: InputEvent, buttons: Array) -> bool:
	return not _away and event is InputEventJoypadButton and event.pressed and event.button_index in buttons

static func any_down(buttons: Array) -> bool:
	if _away or buttons.is_empty():
		return false
	for which: int in Input.get_connected_joypads():
		for button: JoyButton in buttons:
			if button in _pulled.get(which, []) if TRIGGERS.has(button) else Input.is_joy_button_pressed(which, button):
				return true
	return false

## Whether an event's a controller being picked up again: a button, or a stick pushed well over.
static func is_touch(event: InputEvent) -> bool:
	return not _away and (event is InputEventJoypadButton and event.pressed or event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)

## The left stick, up to 1 each way. Corners count as all the way both ways, as two keys at once do.
static func left() -> Vector2:
	var at := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, RCSettings.value("pad_dead_left"))
	if not at:
		return at
	at *= at.length() / maxf(absf(at.x), absf(at.y))
	return Vector2(_past(at.x, STRAIGHT), _past(at.y, STRAIGHT))

static func right() -> Vector2:
	return _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, RCSettings.value("pad_dead_right"))

# Whichever controller's is furthest over, from 0 at the edge of its dead zone to 1.
static func _stick(x: JoyAxis, y: JoyAxis, dead: float) -> Vector2:
	var most := Vector2.ZERO
	if _away:
		return most
	for which: int in Input.get_connected_joypads():
		var at := Vector2(Input.get_joy_axis(which, x), Input.get_joy_axis(which, y))
		if at.length() > most.length():
			most = at
	var far := most.length()
	return most / far * clampf((far - dead) / (FULL - dead), 0.0, 1.0) if far > dead else Vector2.ZERO

static func _past(much: float, dead: float) -> float:
	return signf(much) * maxf(absf(much) - dead, 0.0) / (1.0 - dead)

## How many degrees to turn for the right stick, held as it is for that long. `over` is how long it's been right over.
static func turn(delta: float, over: float) -> Vector2:
	var at := right()
	var far := at.length()
	if not far:
		return at
	var rush := 1.0 + RUSH * clampf((over - RUSH_AFTER) / RUSH_OVER, 0.0, 1.0)
	return at / far * pow(far, CURVE) * Vector2(TURN, TURN * TIP) * rush * delta

## Shakes the controller, if it's what's being played with.
static func buzz(light: float, heavy: float, time: float) -> void:
	if used and not _away and RCSettings.value("pad_buzz"):
		Input.start_joy_vibration(_last, clampf(light, 0.0, 1.0), clampf(heavy, 0.0, 1.0), time)

static func stop_buzz() -> void:
	Input.stop_joy_vibration(_last)
