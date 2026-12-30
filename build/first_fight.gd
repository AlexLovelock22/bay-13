class_name RCFirstFight
extends Control
## The end of the tutorial (build/tutorial.gd): how to drive and shoot, then one bot, then a small match with friends. It's all in this game, with no
## server, so there's nobody to wait for. Winning pays a little, the first time (RCStash.teach). The bots have the robot everyone starts with, and are easy on you (RCWanderer.easy).
## build/drive.gd puts it over the test area's map and steps it.

const DRIVEN := 18.0 # metres
const HOLE := 0.012 # how much of the wall they have to shoot off
const MATES := 2
const FOES := 3
const TO_WIN := 5
const AWAY := 58.0 # metres off that enemies turn up
const BESIDE := 13.0 # and friends
const APART := 9.0 # from anyone else
const REST := 7.0 # seconds the last card's up for
const EDGE := 24.0
const NAMES := ["Rusty", "Bolt", "Sprocket", "Gasket", "Clank"]

signal won ## They've had time to read that they have.

class Bot:
	var entry: RCArena.Entry
	var mind: RCWanderer
	var named := ""
	var there := true # till it's destroyed, so that's counted once

var _drive: RCDrive
var _arena: RCArena
var _mine: RCArena.Entry
var _bots: Array[Bot] = []
var _wall: RCArena.Entry
var _steps: Array[Dictionary] = []
var _at := -1
var _downed := 0 # enemies, in this step
var _driven := 0.0
var _was := Vector3.INF
var _age := 0.0 # seconds of this step
var _over := false
var _paid := false # for this one
var _card := RCPlate.new()
var _pips := RCTutorial.Pips.new()
var _title := RCUi.text(28, Color.WHITE, 700)
var _says := RCUi.text(18, Color(0.80, 0.84, 0.87))
var _keys := RCKeyHints.new()

func _init(drive: RCDrive, mine: RCArena.Entry) -> void:
	_drive = drive
	_arena = drive.arena
	_mine = mine
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_priority = 80 # after the robots and the camera have moved
	RCWays.ready(_arena) # it takes a moment, so while the curtain's up
	_wall = _arena.join(RCArena._wall(), RCArena.FOES, _arena._on_base(RCArena.TARGETS[0], PI), null)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 400
	rows.add_theme_constant_override("separation", 12)
	add_child(_card)
	_card.mouse_filter = MOUSE_FILTER_IGNORE
	_card.add_child(rows)
	_says.custom_minimum_size.x = 400
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_keys.for_pads = true
	for one: Control in [_pips, _title, _says, _keys]:
		rows.add_child(one)
	_make_steps()

func _ready() -> void:
	_go_to(0)

func _make_steps() -> void:
	_steps = [
		{ title = "TAKE IT FOR A DRIVE", hints = [[["ahead", "left", "back", "right"], "Drive"], [["flip"], "Flip upright"]],
			says = "This is the Breaker's Yard, where battles are fought. Look round, and drive about a bit.",
			many = 1, done = func() -> bool: return _driven > DRIVEN },
		{ title = "SHOOT THE WALL", hints = [[["fire"], "Shoot"]],
			says = "Your guns aim at the middle of the screen. Put it on the chequered wall and hold {fire}.\n\nRobots come apart just like that, a block at a time.",
			many = 1, done = func() -> bool: return not _wall.robot or _wall.robot.wholeness() < 1.0 - HOLE },
		{ title = "YOUR FIRST ENEMY", hints = [[["fire"], "Shoot"], [["flip"], "Flip upright"]],
			begin = func() -> void:
				_arena.leave(_wall) # or the bots would go on shooting at it
				_wall = null
				_add(RCArena.FOES),
			says = "It's marked in red. Shoot its guns off and it can't hurt you. Destroy its pilot seat and it's gone.\n\nKeep moving, so you're harder to hit.",
			many = 1, done = func() -> bool: return _downed >= 1 },
		{ title = "NOW A REAL FIGHT", hints = [[["fire"], "Shoot"], [["flip"], "Flip upright"]],
			begin = func() -> void:
				for i in MATES:
					_add(RCArena.YOURS)
				while _bots.filter(func(bot: Bot) -> bool: return bot.entry.team == RCArena.FOES).size() < FOES:
					_add(RCArena.FOES),
			says = "Two friends have joined you, marked in blue. Destroy %d enemies between you to win. Stay close together: two robots on one is an easy win." % TO_WIN,
			many = TO_WIN, done = func() -> bool: return _downed >= TO_WIN },
		{ title = "YOU WON!", hints = [], many = 1,
			says = func() -> String: return "That's how battles go, only with six on each side.\n\n" + ("You've earned %d cores and %d T1 tech points. Back to the garage, to see what they're for." % [RCStash.FIRST_BOLTS, RCStash.FIRST_TECH] if _paid else "Back to the garage."),
			done = func() -> bool: return _age > REST },
	]

func _go_to(step: int) -> void:
	_at = step
	_age = 0.0
	_downed = 0
	var one := _steps[step]
	if one.has("begin"):
		one.begin.call()
	if step == _steps.size() - 1:
		RCSound.menu("open")
		_paid = RCStash.teach() # now, in case they don't stay to read about it
		for bot in _bots:
			bot.entry.controls.firing = false
	_title.text = one.title
	_pips.many = one.many
	_pips.at = 0
	_pips.visible = one.many > 1
	_keys.only = [one.hints] if one.hints else []
	_keys.visible = not one.hints.is_empty()
	_keys._lay_out()
	_fill()
	_card.arrive()

func _fill() -> void:
	var of: Variant = _steps[_at].says
	var says := RCKeys.fill(of if of is String else of.call()) # which may be a controller's, since
	if not _mine.robot:
		says = "They got you! It happens to everyone.\n\nYou'll be back in a moment, as good as new."
	_keys.visible = _keys.only and _mine.robot
	if says != _says.text:
		_says.text = says
		_card.reset_size()

# --- The bots ---

func _add(team: int) -> void:
	var design := RCDesign.new()
	design.from_data(RCGarage._starter())
	var bot := Bot.new()
	bot.named = NAMES[_bots.size() % NAMES.size()]
	bot.entry = _arena.join(design, team, _place_for(team), RCControls.new())
	bot.mind = RCWanderer.new(bot.entry, _arena)
	bot.mind.easy = true
	_bots.append(bot)

## Somewhere near the player with room for a robot, whichever way that is: straight ahead if it can be, for enemies, and behind for friends.
func _place_for(team: int) -> Transform3D:
	var here := _mine.robot.body.position if _mine.robot else _mine.place.origin
	var facing := _mine.robot.body.basis.z if _mine.robot else _mine.place.basis.z
	if team == RCArena.YOURS:
		facing = -facing
	var ahead := atan2(facing.x, facing.z)
	var far := AWAY if team == RCArena.FOES else BESIDE
	for out: float in [1.0, 1.25, 0.8, 1.6, 2.0]:
		for i in 16:
			var turn := ahead + ceili(i / 2.0) * (1.0 if i % 2 else -1.0) * TAU / 16.0
			var spot := RCWays.stand(_arena, here + Vector3(sin(turn), 0, cos(turn)) * far * out, 12.0)
			if spot.is_finite() and not _arena.entries.any(func(other: RCArena.Entry) -> bool: return other.robot and other.robot.body.position.distance_to(spot) < APART):
				var way := here - spot if team == RCArena.FOES else spot - here
				return Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), spot + Vector3.UP * 0.05)
	return RCArena.start_of(team, _bots.size())

## Every physics step, before the arena's.
func step(delta: float) -> void:
	_age += delta
	if _mine.robot:
		var here := _mine.robot.body.position
		if _was.is_finite():
			_driven += minf(here.distance_to(_was), 1.0) # not if it's been put somewhere else
		_was = here
	var ended := _at == _steps.size() - 1
	for bot in _bots:
		if not bot.entry.robot:
			if bot.there:
				bot.there = false
				if bot.entry.team == RCArena.FOES:
					_downed += 1
					_pips.at = _downed
			if ended:
				bot.entry.wait = 1.0 # it's over
			elif bot.entry.wait <= delta: # it's about to come back, near wherever they are by now
				bot.entry.place = _place_for(bot.entry.team)
		elif not ended:
			bot.there = true
			bot.mind.step(delta)
		else:
			bot.entry.controls.throttle = 0.0
			bot.entry.controls.steer = 0.0
			bot.entry.controls.firing = false
	if _over or not _steps[_at].done.call():
		return
	if _at + 1 < _steps.size():
		RCSound.menu("set")
		_go_to(_at + 1)
	else:
		_over = true
		won.emit()

# --- What's shown ---

func _process(_delta: float) -> void:
	if RCCurtain.is_up():
		_age = 0.0
	visible = not _drive.sky
	_fill()
	var view := get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0)
	_card.scale = Vector2.ONE * by
	_card.position = Vector2(EDGE * by, view.y * 0.42 - _card.size.y * by / 2.0).round()
	queue_redraw()

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var s := size.y / 1080.0
	for bot in _bots:
		if bot.entry.robot and bot.entry.robot.alive:
			_mark(camera, bot, s)

## Over it, with its name and how whole it is, or on the edge of the screen if it's an enemy that's out of sight.
func _mark(camera: Camera3D, bot: Bot, s: float) -> void:
	var foe := bot.entry.team == RCArena.FOES
	var color := RCMatchHud.THEIRS if foe else RCMatchHud.OURS
	var robot := bot.entry.robot
	var top := robot.label_place()
	var at := camera.unproject_position(top)
	var behind := camera.is_position_behind(top)
	if not behind and Rect2(Vector2.ZERO, size).grow(-20.0 * s).has_point(at):
		RCUi.say(self, bot.named, at - Vector2(0, 16) * s, roundi(15 * s), color, HORIZONTAL_ALIGNMENT_CENTER, 700)
		var bar := Rect2(at - Vector2(34, 9) * s, Vector2(68, 5) * s)
		draw_rect(bar.grow(1.5 * s), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * robot.wholeness(), bar.size.y)), color)
		return
	if not foe:
		return
	var there := camera.global_transform.affine_inverse() * top
	var way := Vector2(there.x, -there.y)
	if behind: # it'd be up or down for one straight behind
		way.y = absf(way.y) + 0.3 * absf(there.z)
	way = way.normalized() if way.length() > 0.001 else Vector2.DOWN
	var room := size / 2.0 - Vector2(60, 60) * s
	var tip := size / 2.0 + way * minf(room.x / maxf(absf(way.x), 0.001), room.y / maxf(absf(way.y), 0.001))
	var side := way.orthogonal() * 13.0 * s
	draw_colored_polygon(PackedVector2Array([tip, tip - way * 24.0 * s + side, tip - way * 24.0 * s - side]), color)
