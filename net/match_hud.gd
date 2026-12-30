class_name RCMatchHud
extends Control
## The match on screen: the score and the time left along the top, both sides' players in the top corners with who destroyed whom
## under them, and in the middle whatever's just happened: a round starting, who you destroyed, who destroyed you. All the scores
## show while Tab is held, and with the result when it's over, which has the way back to the hangar on it. What it paid waits for you there (net/match_banner.gd). Your own side is always blue and on the left.
## The marks for who's shooting you (net/hit_marks.gd), the radar (net/radar.gd), the big map (net/big_map.gd) and the tags over robots (net/tags.gd) are on it too.

signal going_home ## They've had enough of looking at the result.

const OURS := Color(0.45, 0.75, 1.0)
const THEIRS := Color(1.0, 0.42, 0.35)
const PALE := RCUi.ARMOUR
const WIDE := 480.0 # each half of the scoreboard
const LIST := Vector2(14, 14) # how far in and down each side's list is
const LIST_WIDE := 232.0
const ROW := 25.0
const NEWS := 6.0 # seconds it stays up
const SLIDE := 0.18 # of them, sliding in
const FADE := 0.8 # and fading out
const BOAST := 2.6 # and who you destroyed
const START := 0.9 # and the word to go
const GAIN := 0.9 # seconds the pay so far lights up for when a good bit more comes in
const LOOK_EVERY := 1.0 / 30.0 # seconds between looking whether what it says has changed
const BIG := 1.5 # how much bigger the result is than the scores on Tab
const RESULT_TOP := 186.0 # how far down it starts, under the word
const FOOT := 980.0 # and what's along the bottom
const HOME := Rect2(66, 17, 410, 62) # the button on that
const STREAK := 3 # destroying this many without being destroyed is worth a mention
## What each player brought, by the kind of weapon on their robot.
const CLASSES := {
	RCGrid.Part.LASER: preload("res://icons/smg.svg"), RCGrid.Part.PLASMA: preload("res://icons/plasma.svg"),
	RCGrid.Part.RAIL: preload("res://icons/rail.svg"), RCGrid.Part.NANO: preload("res://icons/nano.svg"),
	RCGrid.Part.TESLA: preload("res://icons/tesla.svg"),
}

var _client: RCClient
var _behind := ColorRect.new() # the yard out of focus, behind the result
var _size := 1.0 # everything's the same share of the screen at any resolution
var _news: Array[Dictionary] = []
var _boast := { left = 0.0, named = "", weapon = -1 }
var _streak := 0
var _best_streak := 0
var _fallen := {} # who destroyed you, while you wait to come back
var _started := 0.0 # seconds left of the word to go
var _joined := 0.0 # and of what's being played, for someone who came in halfway
var _counted := 0 # the last number counted out loud
var _over_for := 0.0
var _earned := 0 # bolts so far, as last seen
var _gained := 0.0 # seconds left of lighting up
var _home := Button.new()
var _marks: RCHitMarks
var _radar: RCRadar
var map: RCBigMap
var _tags: RCTags
var _look_in := 0.0
var _was_moving := false
var _shown := [] # what it said when it was last drawn

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_behind.set_anchors_preset(PRESET_FULL_RECT)
	_behind.mouse_filter = MOUSE_FILTER_IGNORE
	_behind.show_behind_parent = true
	_behind.material = ShaderMaterial.new()
	_behind.material.shader = preload("res://build/backdrop.gdshader")
	_behind.material.set_shader_parameter("light", 0.5)
	_behind.hide()
	add_child(_behind)
	_marks = RCHitMarks.new(client)
	_radar = RCRadar.new(client)
	_tags = RCTags.new(client)
	add_child(_tags)
	add_child(_marks)
	add_child(_radar)
	map = RCBigMap.new(client, _radar)
	add_child(map)
	_make_home()
	client.destroyed.connect(_on_destroyed)
	client.round_begun.connect(_on_round_begun)
	client.round_over.connect(func() -> void:
		_over_for = 0.0
		_fallen = {}
		_boast.left = 0.0
		RCSound.play("match_won" if _ours() > _theirs() else "match_lost", RCSound.BAY, 0.8))

func _make_home() -> void:
	_home.text = "RETURN TO HANGAR"
	_home.size = HOME.size
	_home.focus_mode = FOCUS_NONE
	_home.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for look: Array in [["normal", Color(0.95, 0.65, 0.16)], ["hover", Color(1.0, 0.78, 0.32)], ["pressed", Color(0.80, 0.50, 0.08)]]:
		_home.add_theme_stylebox_override(look[0], RCUi.box(look[1], Color(0.45, 0.25, 0.02)))
	for ink: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_home.add_theme_color_override(ink, RCUi.INK)
	_home.add_theme_font_override("font", RCUi.font(700))
	_home.add_theme_font_size_override("font_size", 28)
	RCUi.enliven(_home)
	_home.pressed.connect(going_home.emit)
	_home.draw.connect(func() -> void:
		if RCGamepad.used:
			RCPadIcons.draw(_home, JOY_BUTTON_A, Vector2(14.0, _home.size.y / 2.0), 28.0, RCUi.INK))
	_home.hide()
	add_child(_home)

func best_streak() -> int:
	return _best_streak

func _on_round_begun() -> void:
	_streak = 0
	_best_streak = 0
	_news.clear()
	_fallen = {}
	_counted = 0
	_joined = 0.0 if _client.is_held() else 4.0

func _on_destroyed(number: int, by: int) -> void:
	var named := _client.called(by) if by >= 0 else ""
	_news.push_front({ by = named, team = _client.team_of(by), weapon = _client.weapon_of(by), whom = _client.called(number), whom_team = _client.team_of(number),
		mine = _client.is_me(by) or _client.is_me(number), age = 0.0 })
	_news = _news.slice(0, 6)
	if _client.watching: # it's the bot's doing
		_fallen = {}
		_streak = 0
	elif _client.is_me(number):
		_fallen = { named = named, by = by, weapon = _client.weapon_of(by), left = RCArena.RESPAWN }
		_streak = 0
	elif _client.is_me(by):
		_streak += 1
		_best_streak = maxi(_best_streak, _streak)
		_boast = { left = BOAST, named = _client.called(number), weapon = _client.weapon_of(number) }
		RCSound.play("match_kill", RCSound.BAY, 0.75, 1.0 + 0.04 * mini(_streak - 1, 6))

func _process(delta: float) -> void:
	for item in _news:
		item.age += delta
	while _news and _news.back().age > NEWS:
		_news.pop_back()
	_boast.left = maxf(_boast.left - delta, 0.0)
	_started = maxf(_started - delta, 0.0)
	_joined = maxf(_joined - delta, 0.0)
	_gained = maxf(_gained - delta, 0.0)
	var earned := RCPay.bolts(_client.pay) if _client.pay else 0
	if earned >= _earned + 5: # not for the time, which is always going up a little
		_gained = GAIN
	_earned = earned
	_behind.visible = _client.over
	if _client.over:
		_over_for += delta
		_behind.modulate.a = clampf(_over_for / 0.5, 0.0, 1.0)
		if _client.inside: # there's something to click
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var s := size.y / 1080.0
		_home.scale = Vector2.ONE * s
		_home.position = Vector2(size.x / 2.0, (FOOT + 100.0 * _to_come(0.4)) * s) + HOME.position * s
	_home.visible = _client.over
	if _fallen:
		_fallen.left = maxf(_fallen.left - delta, 0.0)
		if _client.mine and _client.mine.robot:
			_fallen = {}
	_count_down()
	# Drawing all this lettering takes longer than moving the robots, so it's only done when it'd look different. Even looking whether it would isn't done every frame.
	var moving := _is_moving()
	_look_in -= delta
	if not moving and not _was_moving and _look_in > 0.0:
		return
	_was_moving = moving
	_look_in = LOOK_EVERY
	var showing := _showing()
	showing.append(moving) # so it's drawn once more when it stops
	if moving or showing != _shown:
		_shown = showing
		queue_redraw()

# Whether anything on it is sliding, fading or counting down smoothly.
func _is_moving() -> bool:
	return _client.over or _client.is_held() or _started > 0.0 or _joined > 0.0 or _gained > 0.0 or not _fallen.is_empty() or _boast.left > 0.0 \
		or _news.any(func(item: Dictionary) -> bool: return item.age < SLIDE + 0.1 or item.age > NEWS - FADE - 0.1)

# Everything else that _draw() shows.
func _showing() -> Array:
	return [_client.limit, _earned, _due(), _client.score, _client.table, ceili(_client.left), _client.left < 60.0, _news.size(), RCKeys.held("scores"),
		Engine.get_frames_per_second() if RCSettings.value("fps") else 0.0, _client.ping(), RCKeys.version, _client.lineup(), _in_settings(), _client.notice()]

## Their tabs go where the score is. There's only a pointer in a match while they're open.
static func _in_settings() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_VISIBLE

func _count_down() -> void:
	var left := ceili(_client.until_start())
	if left != _counted:
		if left == 0:
			_started = START
			RCSound.play("match_go", RCSound.BAY, 0.7)
		elif left <= 3:
			RCSound.play("match_count", RCSound.BAY, 0.6)
		_counted = left

## Points out the enemy you're looking at to your team.
func spot() -> void:
	if _client.over or not _client.mine or not _client.mine.robot:
		return
	if _client.spot(get_viewport().get_camera_3d()):
		RCSound.play("match_spot", RCSound.BAY, 0.7)
	else:
		RCSound.play("menu_no", RCSound.BAY, 0.3)

func _ours() -> int:
	return _client.score[_client.team]

func _theirs() -> int:
	return _client.score[1 - _client.team]

# How many rows each side's list has: enough for the bigger side.
func _rows() -> int:
	var sides := [0, 0]
	for row in _client.standings():
		sides[row[2]] += 1
	return maxi(RCServer.TEAM, sides.max())

func _list_tall() -> float:
	return ROW * _rows() + 14.0

func _table_tall() -> float:
	return 52.0 + 34.0 * _rows()

func _draw() -> void:
	if not _client.limit:
		return
	_size = size.y / 1080.0
	if _client.over: # it has everyone in it
		_draw_result()
		return
	_look_from(Vector2.ZERO)
	if not _in_settings():
		_draw_top()
		if not _client.watching:
			_draw_earned()
	if not _in_settings():
		_draw_notice()
	_draw_lists()
	_draw_news()
	if RCKeys.held("scores"):
		_draw_table(330.0)
	elif _client.is_held() or _started > 0.0 or _joined > 0.0:
		_draw_start()
	elif _fallen and not _client.watching:
		_draw_fallen()
	if _boast.left > 0.0 and not _client.watching and not RCKeys.held("scores"):
		_draw_boast()

func _draw_top() -> void:
	var late := _client.left <= 0.0
	var time := "%d:%02d" % [ceili(_client.left) / 60, ceili(_client.left) % 60]
	var ink := RCUi.AMBER if _client.left < 60.0 else PALE
	if _client.bases: # build/tower_hud.gd has how each side's doing, so this is only the time, hung under it
		RCUi.metal(self, PackedVector2Array([Vector2(-84, 104), Vector2(84, 104), Vector2(68, 146), Vector2(-68, 146)]), RCUi.FRAME.lightened(0.2), RCUi.FRAME)
		RCUi.say(self, "NEXT LEAD WINS" if late else time, Vector2(0, 133), 16 if late else 24, ink, HORIZONTAL_ALIGNMENT_CENTER, 700)
		return
	RCUi.metal(self, RCUi.hung(238.0, 82.0, 46.0))
	for side: Array in [[_ours(), -1, OURS], [_theirs(), 1, THEIRS]]:
		RCUi.say(self, str(side[0]), Vector2(side[1] * 138, 49), 42, side[2], HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		# How near each is to winning.
		RCUi.lamps(self, Rect2(-190 if side[1] < 0 else 86, 60, 104, 8), 13, minf(side[0] / float(_client.limit), 1.0), side[2], side[1] > 0)
		RCUi.lamp(self, Vector2(side[1] * 76, 82), Vector2(side[1] * 188, 82), side[2])
	RCUi.metal(self, RCUi.hung(88.0, 92.0, 16.0), RCUi.FRAME.lightened(0.24), RCUi.FRAME.darkened(0.05))
	if late:
		RCUi.say(self, "NEXT KILL", Vector2(0, 42), 18, RCUi.AMBER, HORIZONTAL_ALIGNMENT_CENTER, 700)
		RCUi.say(self, "WINS", Vector2(0, 63), 18, RCUi.AMBER, HORIZONTAL_ALIGNMENT_CENTER, 700)
	else:
		RCUi.say(self, time, Vector2(0, 48), 32, ink, HORIZONTAL_ALIGNMENT_CENTER, 700)
		RCUi.say(self, "FIRST TO %d" % _client.limit, Vector2(0, 72), 12, Color(PALE, 0.7))

# The server's going to restart.
func _draw_notice() -> void:
	var says := _client.notice()
	if not says:
		return
	var y := 212.0 if _client.bases else 160.0
	RCUi.panel(self, Rect2(-390, y - 17, 780, 34), RCUi.AMBER, 9.0, 0.92)
	RCUi.say(self, says, Vector2(0, y + 6), 18, RCUi.AMBER, HORIZONTAL_ALIGNMENT_CENTER, 600, 760)

func _due() -> int:
	return _client.pay[RCPay.DUE] if _client.pay else 0

## What you've earned so far, under the score: the bolts are yours already, and the tech points are what you'd get if it ended now.
func _draw_earned() -> void:
	var big := 17
	var bolts := RCCoin.price_width(_earned, big)
	var wide := bolts + 22.0 + RCCoin.price_width(_due(), big)
	var y := 170.0 if _client.bases else 118.0
	RCUi.panel(self, Rect2(-wide / 2.0 - 16, y - 15, wide + 32, 30), Color.TRANSPARENT, 9.0, 0.88)
	var lit := _gained / GAIN
	RCCoin.price(self, RCCoin.BOLTS, _earned, Vector2(-wide / 2.0, y), big, PALE.lerp(RCUi.AMBER, lit), 1.0 + 0.5 * lit)
	RCCoin.price(self, RCCoin.TECH, _due(), Vector2(-wide / 2.0 + bolts + 22.0, y), big, Color(PALE, 1.0 if _due() else 0.5), 1.0 if _due() else 0.2, _client.pay[RCPay.TIER] if _client.pay else 0)

## Who's on each side, best first: their weapon, their name and their kills. Faded while they're destroyed.
func _draw_lists() -> void:
	var rows := _client.standings()
	var words: Array[Array] = [] # written last, all the same kind together, which is far quicker to draw
	var scores: Array[Array] = []
	for side in 2:
		var left := -size.x / 2.0 / _size + LIST.x if side == 0 else size.x / 2.0 / _size - LIST.x - LIST_WIDE
		var color := OURS if side == 0 else THEIRS
		var team := _client.team if side == 0 else 1 - _client.team
		var foot := LIST.y + _list_tall()
		var shape := PackedVector2Array([Vector2(left - 20, LIST.y), Vector2(left + LIST_WIDE - 12, LIST.y), Vector2(left + LIST_WIDE + 4, LIST.y + 16), Vector2(left + LIST_WIDE + 4, foot - 16), Vector2(left + LIST_WIDE - 12, foot), Vector2(left - 20, foot)])
		if side == 1: # out of the other edge of the screen
			shape = PackedVector2Array([Vector2(left + 12, LIST.y), Vector2(left + LIST_WIDE + 20, LIST.y), Vector2(left + LIST_WIDE + 20, foot), Vector2(left + 12, foot), Vector2(left - 4, foot - 16), Vector2(left - 4, LIST.y + 16)])
		RCUi.metal(self, shape, RCUi.FRAME.lightened(0.11), RCUi.FRAME.darkened(0.22), 10.0, 0.86)
		var inner := left + LIST_WIDE + 4 if side == 0 else left - 4
		RCUi.lamp(self, Vector2(inner, LIST.y + 19), Vector2(inner, foot - 19), color)
		var y := LIST.y + 1.0
		for row: Array in rows.filter(func(r: Array) -> bool: return r[2] == team):
			y += ROW
			if row[0] == _client.watched if _client.watching else _client.is_me(row[0]):
				_strip(Rect2(left + 4, y - 18, LIST_WIDE - 8, ROW - 1), color)
			var seen := 1.0 if _client.is_alive(row[0]) else 0.35
			_icon(_client.weapon_of(row[0]), Vector2(left + 20, y - 6), 17, Color(color.lightened(0.35), seen))
			words.append([fitted(row[1], 15, LIST_WIDE - 78), Vector2(left + 36, y), Color(1, 1, 1, seen)])
			scores.append([str(row[3]), Vector2(left + LIST_WIDE - 14, y), Color(1, 1, 1, seen)])
	RCUi.say_all(self, words, 15, HORIZONTAL_ALIGNMENT_LEFT)
	RCUi.say_all(self, scores, 16, HORIZONTAL_ALIGNMENT_RIGHT, 700)

	var corner := Vector2(-size.x / 2.0 / _size + LIST.x + 2, LIST.y + _list_tall() + 20.0)
	RCUi.say(self, ("%d FPS    " % Engine.get_frames_per_second() if RCSettings.value("fps") else "") + "%d ms    %s spot    %s scores    %s map    %s settings" % [_client.ping(), RCKeys.mark("spot"), RCKeys.mark("scores"), RCKeys.mark("map"), RCKeys.mark_menu()], corner, 14, Color(PALE, 0.95), HORIZONTAL_ALIGNMENT_LEFT)

## Who destroyed whom, newest first, under the enemies.
func _draw_news() -> void:
	var edge := size.x / 2.0 / _size - LIST.x
	var y := LIST.y + _list_tall() + 32.0
	var font := RCUi.font(600)
	for item in _news:
		var seen := clampf((NEWS - item.age) / FADE, 0.0, 1.0)
		var slide := pow(1.0 - clampf(item.age / SLIDE, 0.0, 1.0), 2.0) * 40.0
		var whom := fitted(item.whom, 16, 170)
		var by := fitted(item.by, 16, 170)
		var whom_wide := font.get_string_size(whom, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var by_wide := font.get_string_size(by, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x if by else 0.0
		var wide := whom_wide + by_wide + 58.0
		var x := edge - wide + slide
		var tint := 0.30 if item.mine else 0.0
		RCUi.metal(self, PackedVector2Array([Vector2(x + 5, y - 18), Vector2(x + wide + 5, y - 18), Vector2(x + wide - 5, y + 8), Vector2(x - 5, y + 8)]),
			RCUi.FRAME.lightened(0.11).lerp(RCUi.AMBER, tint), RCUi.FRAME.darkened(0.2).lerp(RCUi.AMBER, tint * 0.5), 0.0, seen * (1.0 if item.mine else 0.82))
		if by:
			RCUi.say(self, by, Vector2(x + 11, y), 16, Color(OURS if item.team == _client.team else THEIRS, seen), HORIZONTAL_ALIGNMENT_LEFT)
			_icon(item.weapon, Vector2(x + by_wide + 29, y - 6), 18, Color(PALE, seen))
		else: # it was nobody's doing
			RCUi.say(self, "x", Vector2(x + 29, y - 1), 16, Color(PALE, 0.7 * seen))
		RCUi.say(self, whom, Vector2(edge + slide - 11, y), 16, Color(OURS if item.whom_team == _client.team else THEIRS, seen), HORIZONTAL_ALIGNMENT_RIGHT)
		y += 30.0

func _draw_start() -> void:
	var left := _client.until_start()
	var seen := clampf(maxf(_joined, left) * 2.0, 0.0, 1.0)
	if seen > 0.0:
		var mode: Dictionary = _client.mode()
		RCUi.panel(self, Rect2(-310, 196, 620, 94), RCUi.AMBER, 20.0, seen)
		RCUi.say(self, mode.name, Vector2(0, 244), 42, Color(PALE, seen), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		RCUi.say(self, "%s    %s" % ["TAKE ALL THREE TOWERS, THEN THEIR REACTOR" if _client.bases else "FIRST TO %d" % _client.limit, mode.facts.back()], Vector2(0, 272), 17, Color(RCUi.AMBER, seen))
	if left > 0.0:
		var beat := 1.0 - fposmod(left, 1.0) # how far into this second it is
		var number := ceili(left)
		if number <= 3:
			RCUi.say(self, str(number), Vector2(0, 412 + 14.0 * (1.0 - beat)), roundi(lerpf(118, 92, minf(beat * 4.0, 1.0))), Color(1, 1, 1, 1.0 - beat * 0.5), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		else:
			RCUi.say(self, "GET READY", Vector2(0, 390), 40, PALE, HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
	elif _started > 0.0:
		RCUi.say(self, "GO", Vector2(0, 412), roundi(lerpf(150, 110, _started / START)), Color(RCUi.CYAN, _started / START), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)

func _draw_boast() -> void:
	var age: float = BOAST - _boast.left
	var seen := clampf(_boast.left / 0.5, 0.0, 1.0)
	var big := lerpf(1.35, 1.0, 1.0 - pow(1.0 - clampf(age / 0.16, 0.0, 1.0), 3.0))
	RCUi.say(self, "DESTROYED", Vector2(0, 700), 17, Color(RCUi.AMBER, seen), HORIZONTAL_ALIGNMENT_CENTER, 700)
	RCUi.say(self, fitted(_boast.named, 34, 420), Vector2(0, 736), roundi(34 * big), Color(1, 1, 1, seen), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
	if _streak >= STREAK:
		RCUi.say(self, "%d IN A ROW" % _streak, Vector2(0, 762), 17, Color(RCUi.CYAN, seen), HORIZONTAL_ALIGNMENT_CENTER, 700)

## Along the bottom, out of the way of whoever you're being shown (net/kill_cam.gd): who destroyed you, then which of your team it is.
func _draw_fallen() -> void:
	var who := _client.following
	var mate: bool = who >= 0 and _client.team_of(who) == _client.team and who != _fallen.by
	_look_from(Vector2(0, 948))
	var color := OURS if mate else THEIRS
	RCUi.metal(self, PackedVector2Array([Vector2(-288, 0), Vector2(288, 0), Vector2(350, 132), Vector2(-350, 132)]), RCUi.FRAME.lightened(0.11).lerp(RCUi.RED, 0.0 if mate else 0.2), RCUi.FRAME.darkened(0.22))
	RCUi.lamp(self, Vector2(-284, 0), Vector2(284, 0), color)
	var named: String = _client.called(who) if mate else _fallen.named
	if named:
		var weapon: int = _client.weapon_of(who) if mate else _fallen.weapon
		RCUi.say(self, "WATCHING" if mate else "DESTROYED BY", Vector2(-262, 27), 15, color, HORIZONTAL_ALIGNMENT_LEFT, 700)
		_icon(weapon, Vector2(-248, 48), 28, color.lightened(0.3))
		RCUi.say(self, fitted(named, 28, 320), Vector2(-224, 58), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 700)
		var entry := _client._entry(who if mate else _fallen.by)
		var whole := entry.robot.wholeness() if entry and entry.robot else 0.0
		RCUi.say(self, "%d%% LEFT" % maxi(floori(whole * 100.0), 1) if whole > 0.0 else "DESTROYED TOO", Vector2(262, 27), 15, Color(PALE, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, 700)
		RCUi.lamps(self, Rect2(122, 42, 140, 12), 14, whole, color)
	else:
		RCUi.say(self, "DESTROYED", Vector2(0, 34), 28, RCUi.RED, HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		RCUi.say(self, "Nobody else had a hand in it", Vector2(0, 58), 16, Color(PALE, 0.8))
	RCUi.lamps(self, Rect2(-262, 74, 524, 9), 40, 1.0 - _fallen.left / RCArena.RESPAWN, RCUi.CYAN)
	RCUi.say(self, "Back in %d" % maxi(ceili(_fallen.left), 1) + (RCKeys.fill("      {^fire} / {second}: next / previous", true) if mate else ""), Vector2(0, 108), 15, PALE)

# How far a piece of the result still has to come, 1 to 0. Late is how long after the round ends it sets off.
func _to_come(late: float) -> float:
	return pow(1.0 - clampf((_over_for - late) / 0.4, 0.0, 1.0), 3.0)

## The whole screen, in the same pieces as the menus at home. Each comes in from its own edge.
func _draw_result() -> void:
	_look_from(Vector2(0, -170.0 * _to_come(0.0)))
	_draw_word()
	var big := minf(minf(BIG, size.x / _size / (WIDE * 2.0 + 50.0)), (FOOT - 16.0 - RESULT_TOP) / (118.0 + _table_tall())) # smaller if there are more than usual, to fit over what's along the bottom
	_look_from(Vector2(0, RESULT_TOP), big)
	var out := size.x / _size * 0.6 * _to_come(0.15)
	var rows := _client.standings()
	var place := rows.find_custom(func(row: Array) -> bool: return _client.is_me(row[0]))
	if rows:
		_card(Rect2(-WIDE - 8 - out, 0, WIDE, 104), "BEST PLAYER", rows[0], OURS if rows[0][2] == _client.team else THEIRS, [["KILLS", rows[0][3]], ["DEATHS", rows[0][4]], ["HEALED", rows[0][5]]])
	if place >= 0:
		_card(Rect2(8 + out, 0, WIDE, 104), "YOU CAME %s OF %d" % [_nth(place + 1), rows.size()], rows[place], RCUi.CYAN, [["KILLS", rows[place][3]], ["DEATHS", rows[place][4]], ["IN A ROW", _best_streak]])
	_draw_table(118.0, size.x / _size * 0.6 * _to_come(0.25))
	_look_from(Vector2(0, FOOT + 100.0 * _to_come(0.4)))
	RCUi.metal(self, PackedVector2Array([Vector2(-510, 0), Vector2(510, 0), Vector2(600, 104), Vector2(-600, 104)]))
	RCUi.lamp(self, Vector2(-506, 0), Vector2(506, 0), RCUi.CYAN)
	RCUi.say(self, "RETURNING TO HANGAR IN %d" % ceili(_client.left), Vector2(-476, 45), 24, PALE, HORIZONTAL_ALIGNMENT_LEFT, 700)
	RCUi.lamps(self, Rect2(-476, 60, 480, 11), 40, _client.left / RCServer.RESULT, RCUi.CYAN)

## Who won, where BATTLE is at home, with the score either side.
func _draw_word() -> void:
	var won := _ours() > _theirs()
	var color := OURS if won else THEIRS
	RCUi.metal(self, RCUi.hung(660.0, 80.0, 72.0))
	for side: Array in [[_ours(), -1, OURS, "YOUR TEAM"], [_theirs(), 1, THEIRS, "ENEMIES"]]:
		var says := str(side[0])
		var under: String = side[3]
		var share := minf(side[0] / float(_client.limit), 1.0)
		if _client.bases:
			@warning_ignore("integer_division")
			var whole: int = side[0] / RCMatch.BASE
			var towers: int = side[0] % RCMatch.BASE
			says = "%d%%" % whole
			under = "%d TOWER%s" % [towers, "" if towers == 1 else "S"]
			share = whole / 100.0
		RCUi.say(self, says, Vector2(side[1] * 382, 47), 42, side[2], HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		RCUi.say(self, under, Vector2(side[1] * 520, 42), 17, Color(PALE, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 700)
		RCUi.lamps(self, Rect2(-572 if side[1] < 0 else 332, 58, 240, 9), 30, share, side[2], side[1] > 0)
		RCUi.lamp(self, Vector2(side[1] * 300, 80), Vector2(side[1] * 584, 80), side[2])
	RCUi.metal(self, RCUi.hung(330.0, 132.0, 72.0), RCUi.FRAME.lightened(0.24), RCUi.FRAME.darkened(0.05), 16.0)
	var inset := PackedVector2Array([Vector2(-308, 9), Vector2(308, 9), Vector2(248, 122), Vector2(-248, 122)])
	draw_polygon(inset, RCTopBar._shade(color.lightened(0.18), color.darkened(0.32)))
	draw_line(inset[0] + Vector2(4, 1.5), inset[1] + Vector2(-4, 1.5), Color(1, 1, 1, 0.7), 1.5, true)
	draw_string(RCUi.font(700, 88), Vector2(-300, 95), "VICTORY" if won else "DEFEAT", HORIZONTAL_ALIGNMENT_CENTER, 600, 82, RCUi.INK)

func _card(box: Rect2, title: String, row: Array, color: Color, numbers: Array) -> void:
	RCUi.panel(self, box, color)
	RCUi.say(self, title, box.position + Vector2(20, 28), 15, color, HORIZONTAL_ALIGNMENT_LEFT, 700)
	_icon(_client.weapon_of(row[0]), box.position + Vector2(36, 66), 34, color.lightened(0.3))
	RCUi.say(self, fitted(row[1], 28, 190, 700), box.position + Vector2(62, 76), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 700)
	for i in numbers.size():
		var x := box.position.x + 300 + i * 68
		RCUi.say(self, str(numbers[i][1]), Vector2(x, box.position.y + 66), 30, PALE, HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		RCUi.say(self, numbers[i][0], Vector2(x, box.position.y + 86), 11, Color(PALE, 0.6))

static func _nth(number: int) -> String:
	return str(number) + ("TH" if number / 10 % 10 == 1 else { 1: "ST", 2: "ND", 3: "RD" }.get(number % 10, "TH"))

## Out is how far off to the sides its halves still are, as they come in.
func _draw_table(top: float, out := 0.0) -> void:
	var rows := _client.standings()
	for side in 2:
		var left := -WIDE - 8.0 - out if side == 0 else 8.0 + out
		var color := OURS if side == 0 else THEIRS
		var team := _client.team if side == 0 else 1 - _client.team
		RCUi.panel(self, Rect2(left, top, WIDE, _table_tall()), color)
		for i in range(0, _rows(), 2): # every other row's a shade darker
			draw_rect(Rect2(left + 8, top + 41.0 + 34.0 * i, WIDE - 16, 33), Color(RCUi.RECESS, 0.5))
		var y := top + 30.0
		RCUi.say(self, "YOUR TEAM" if side == 0 else "ENEMIES", Vector2(left + 18, y), 17, color, HORIZONTAL_ALIGNMENT_LEFT, 700)
		for column: Array in [["KILLS", 290], ["DEATHS", 362], ["HEALED", 436]]:
			RCUi.say(self, column[0], Vector2(left + column[1], y), 12, Color(PALE, 0.6))
		for row: Array in rows.filter(func(r: Array) -> bool: return r[2] == team):
			y += 34.0
			if _client.is_me(row[0]):
				_strip(Rect2(left + 8, y - 23, WIDE - 16, 33), color)
			_icon(_client.weapon_of(row[0]), Vector2(left + 30, y - 7), 22, color.lightened(0.35))
			RCUi.say(self, fitted(row[1], 19, 200), Vector2(left + 52, y), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
			for column: Array in [[str(row[3]), 290], [str(row[4]), 362], [str(row[5]) if row[5] else "-", 436]]:
				RCUi.say(self, column[0], Vector2(left + column[1], y), 19, Color.WHITE)

## A row that's lit: yours.
func _strip(box: Rect2, color: Color) -> void:
	var a := box.position
	var b := box.end
	draw_polygon(PackedVector2Array([a + Vector2(6, 0), Vector2(b.x, a.y), b - Vector2(6, 0), Vector2(a.x, b.y)]), PackedColorArray([Color(color, 0.42), Color(color, 0.12), Color(color, 0.12), Color(color, 0.42)]))

## Draws from here on as if the screen were 1080 high, with this for its middle at the top.
func _look_from(where: Vector2, big := 1.0) -> void:
	draw_set_transform(Vector2(size.x / 2.0, 0) + where * _size, 0.0, Vector2.ONE * _size * big)

func _icon(weapon: int, middle: Vector2, big: float, color: Color) -> void:
	var icon: Texture2D = CLASSES.get(weapon)
	if icon:
		draw_texture_rect(icon, Rect2(middle - Vector2.ONE * big / 2.0, Vector2.ONE * big), false, color)

# Cut short if it's too wide.
static func fitted(text: String, big: int, wide: float, weight := 600) -> String:
	var font := RCUi.font(weight)
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x <= wide:
		return text
	while text and font.get_string_size(text + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > wide:
		text = text.left(-1)
	return text + "..."
