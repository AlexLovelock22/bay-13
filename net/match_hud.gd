class_name RCMatchHud
extends Control
## The match on screen: the score and the time left along the top, both sides' players in the top corners with who destroyed whom
## under them, and in the middle whatever's just happened: a round starting, who you destroyed, who destroyed you. All the scores
## show while Tab is held, and with the result when a round ends. Your own side is always blue and on the left.
## The marks for who's shooting you (net/hit_marks.gd), the radar (net/radar.gd), the big map (net/big_map.gd) and the tags over robots (net/tags.gd) are on it too.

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
const PAY_FROM := 1.0 # seconds after a round ends that what you're paid starts to show
const PAY_EACH := 0.4 # between one part of it and the next
const PAY_COUNT := 1.1 # and counting it in to what you have
const STREAK := 3 # destroying this many without being destroyed is worth a mention
## What each player brought, by the kind of weapon on their robot.
const CLASSES := {
	RCGrid.Part.LASER: preload("res://icons/smg.svg"), RCGrid.Part.PLASMA: preload("res://icons/plasma.svg"),
	RCGrid.Part.RAIL: preload("res://icons/rail.svg"), RCGrid.Part.NANO: preload("res://icons/nano.svg"),
	RCGrid.Part.TESLA: preload("res://icons/tesla.svg"),
}

var _client: RCClient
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
var _paid_out := 0 # how much of the pay has been shown
var _marks: RCHitMarks
var _radar: RCRadar
var map: RCBigMap
var _tags: RCTags
var _shown := [] # what it said when it was last drawn

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_marks = RCHitMarks.new(client)
	_radar = RCRadar.new(client)
	_tags = RCTags.new(client)
	add_child(_tags)
	add_child(_marks)
	add_child(_radar)
	map = RCBigMap.new(client, _radar)
	add_child(map)
	client.destroyed.connect(_on_destroyed)
	client.round_begun.connect(_on_round_begun)
	client.round_over.connect(func() -> void:
		_over_for = 0.0
		_paid_out = 0
		_fallen = {}
		_boast.left = 0.0
		RCSound.play("match_won" if _ours() > _theirs() else "match_lost", RCSound.BAY, 0.8))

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
		var entry := _client._entry(by)
		_fallen = { named = named, weapon = _client.weapon_of(by), left = RCArena.RESPAWN, whole = entry.robot.wholeness() if entry and entry.robot else 0.0 }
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
	if _client.over:
		_over_for += delta
		var out := clampi(floori((_over_for - PAY_FROM) / PAY_EACH) + 1, 0, 5)
		if out > _paid_out and _client.pay and RCPay.bolts(_client.pay):
			RCSound.play("menu_set", RCSound.BAY, 0.6, 1.0 + 0.06 * out)
		_paid_out = out
	if _fallen:
		_fallen.left = maxf(_fallen.left - delta, 0.0)
		if _client.mine and _client.mine.robot:
			_fallen = {}
	_count_down()
	# Drawing all this lettering takes longer than moving the robots, so it's only done when it'd look different.
	var moving := _is_moving()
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
		Engine.get_frames_per_second(), _client.ping(), RCKeys.says("spot"), RCKeys.says("scores"), RCKeys.says("map"), _client.lineup()]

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

func _list_tall() -> float:
	return ROW * RCServer.TEAM + 14.0

func _draw() -> void:
	if not _client.limit:
		return
	_size = size.y / 1080.0
	draw_set_transform(Vector2(size.x / 2.0, 0), 0.0, Vector2.ONE * _size)
	_draw_top()
	if _client.over: # it has everyone in it
		_draw_result()
		return
	if not _client.watching:
		_draw_earned()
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
	if _client.bases: # build/tower_hud.gd has how each side's doing, so this is only the time, under it
		if _client.over:
			return
		RCUi.plate(self, Rect2(-70, 112, 140, 32), Color(RCUi.RECESS, 0.72), RCUi.EDGE, 8)
		var late := _client.left <= 0.0
		var time := "NEXT LEAD WINS" if late else "%d:%02d" % [ceili(_client.left) / 60, ceili(_client.left) % 60]
		RCUi.say(self, time, Vector2(0, 135), 16 if late else 22, RCUi.AMBER if _client.left < 60.0 else PALE, HORIZONTAL_ALIGNMENT_CENTER, 700)
		return
	RCUi.plate(self, Rect2(-206, 12, 412, 70), Color(RCUi.RECESS, 0.72), RCUi.EDGE, 14)
	for side: Array in [[_ours(), -1, OURS], [_theirs(), 1, THEIRS]]:
		RCUi.say(self, str(side[0]), Vector2(side[1] * 134, 56), 42, side[2], HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		# How near each is to winning.
		RCUi.lamps(self, Rect2(-194 if side[1] < 0 else 72, 65, 122, 8), 15, minf(side[0] / float(_client.limit), 1.0), side[2], side[1] > 0)
	if _client.over:
		RCUi.say(self, "OVER", Vector2(0, 55), 26, PALE, HORIZONTAL_ALIGNMENT_CENTER, 700)
	elif _client.left <= 0.0:
		RCUi.say(self, "NEXT KILL", Vector2(0, 42), 18, RCUi.AMBER, HORIZONTAL_ALIGNMENT_CENTER, 700)
		RCUi.say(self, "WINS", Vector2(0, 63), 18, RCUi.AMBER, HORIZONTAL_ALIGNMENT_CENTER, 700)
	else:
		RCUi.say(self, "%d:%02d" % [ceili(_client.left) / 60, ceili(_client.left) % 60], Vector2(0, 48), 28, RCUi.AMBER if _client.left < 60.0 else PALE)
		RCUi.say(self, "FIRST TO %d" % _client.limit, Vector2(0, 70), 12, Color(PALE, 0.6))

func _due() -> int:
	return _client.pay[RCPay.DUE] if _client.pay else 0

## What you've earned so far, under the score: the bolts are yours already, and the tech points are what you'd get if it ended now.
func _draw_earned() -> void:
	var big := 17
	var bolts := RCCoin.price_width(_earned, big)
	var wide := bolts + 22.0 + RCCoin.price_width(_due(), big)
	var y := 162.0 if _client.bases else 101.0
	RCUi.plate(self, Rect2(-wide / 2.0 - 14, y - 14, wide + 28, 28), Color(RCUi.RECESS, 0.6), Color(RCUi.EDGE, 0.4), 8)
	var lit := _gained / GAIN
	RCCoin.price(self, RCCoin.BOLTS, _earned, Vector2(-wide / 2.0, y), big, PALE.lerp(RCUi.AMBER, lit), 1.0 + 0.5 * lit)
	RCCoin.price(self, RCCoin.TECH, _due(), Vector2(-wide / 2.0 + bolts + 22.0, y), big, Color(PALE, 1.0 if _due() else 0.5), 1.0 if _due() else 0.2, _client.pay[RCPay.TIER] if _client.pay else 0)

## Who's on each side, best first: their weapon, their name and their kills. Faded while they're destroyed.
func _draw_lists() -> void:
	var rows := _client.standings()
	for side in 2:
		var left := -size.x / 2.0 / _size + LIST.x if side == 0 else size.x / 2.0 / _size - LIST.x - LIST_WIDE
		var color := OURS if side == 0 else THEIRS
		var team := _client.team if side == 0 else 1 - _client.team
		RCUi.plate(self, Rect2(left, LIST.y, LIST_WIDE, _list_tall()), Color(RCUi.RECESS, 0.5), Color(RCUi.EDGE, 0.35))
		draw_rect(Rect2(left if side == 0 else left + LIST_WIDE - 3, LIST.y + 10, 3, _list_tall() - 20), color)
		var y := LIST.y + 1.0
		for row: Array in rows.filter(func(r: Array) -> bool: return r[2] == team):
			y += ROW
			if row[0] == _client.watched if _client.watching else _client.is_me(row[0]):
				draw_rect(Rect2(left + 6, y - 17, LIST_WIDE - 12, ROW - 2), Color(color, 0.22))
			var seen := 1.0 if _client.is_alive(row[0]) else 0.35
			_icon(_client.weapon_of(row[0]), Vector2(left + 20, y - 6), 17, Color(color.lightened(0.35), seen))
			RCUi.say(self, fitted(row[1], 15, LIST_WIDE - 78), Vector2(left + 36, y), 15, Color(1, 1, 1, seen), HORIZONTAL_ALIGNMENT_LEFT)
			RCUi.say(self, str(row[3]), Vector2(left + LIST_WIDE - 14, y), 16, Color(1, 1, 1, seen), HORIZONTAL_ALIGNMENT_RIGHT, 700)

	var corner := Vector2(-size.x / 2.0 / _size + LIST.x + 2, LIST.y + _list_tall() + 20.0)
	RCUi.say(self, "%d FPS    %d ms    %s spot    %s scores    %s map    ESC settings" % [Engine.get_frames_per_second(), _client.ping(), RCKeys.says("spot"), RCKeys.says("scores"), RCKeys.says("map")], corner, 14, Color(PALE, 0.95), HORIZONTAL_ALIGNMENT_LEFT)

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
		RCUi.plate(self, Rect2(x, y - 18, wide, 25), Color(RCUi.RECESS, 0.86 if item.mine else 0.5) * Color(1, 1, 1, snappedf(seen, 0.1)), Color(RCUi.AMBER if item.mine else RCUi.EDGE, snappedf(seen, 0.1) * (0.9 if item.mine else 0.3)), 6)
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
		RCUi.plate(self, Rect2(-300, 196, 600, 92), Color(RCUi.RECESS, 0.8 * snappedf(seen, 0.1)), Color(RCUi.EDGE, snappedf(seen, 0.1)), 16)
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

func _draw_fallen() -> void:
	RCUi.plate(self, Rect2(-250, 392, 500, 190), Color(RCUi.RECESS, 0.93), RCUi.EDGE, 18)
	RCUi.hazard(self, Rect2(-232, 404, 464, 9), 0.0, RCUi.RED.darkened(0.15))
	RCUi.say(self, "DESTROYED", Vector2(0, 466), 50, RCUi.RED, HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
	if _fallen.named:
		var by := fitted(_fallen.named, 24, 300)
		var wide := RCUi.font(600).get_string_size(by, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 34.0
		_icon(_fallen.weapon, Vector2(-wide / 2.0 + 12, 492), 26, THEIRS)
		RCUi.say(self, by, Vector2(-wide / 2.0 + 34, 501), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		var what: String = RCGrid.NAMES.get(_fallen.weapon, "")
		RCUi.say(self, "%s    %s" % [what, "%d%% of their robot left" % maxi(floori(_fallen.whole * 100.0), 1) if _fallen.whole > 0.0 else "destroyed too"], Vector2(0, 526), 15, Color(PALE, 0.7))
	else:
		RCUi.say(self, "Nobody else had a hand in it", Vector2(0, 503), 18, Color(PALE, 0.8))
	RCUi.lamps(self, Rect2(-120, 541, 240, 10), 24, 1.0 - _fallen.left / RCArena.RESPAWN, RCUi.CYAN)
	RCUi.say(self, "Back in %d" % maxi(ceili(_fallen.left), 1), Vector2(0, 572), 15, PALE)

func _draw_result() -> void:
	var won := _ours() > _theirs()
	var color := OURS if won else THEIRS
	var land := 1.0 - pow(1.0 - clampf(_over_for / 0.25, 0.0, 1.0), 3.0) # the word drops in
	RCUi.say(self, "VICTORY" if won else "DEFEAT", Vector2(0, 196), roundi(lerpf(150, 96, land)), Color(color, land), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
	var score := "%d - %d" % [_ours(), _theirs()]
	if _client.bases:
		score = "REACTORS  %d%% - %d%%    TOWERS  %d - %d" % [_ours() / RCMatch.BASE, _theirs() / RCMatch.BASE, _ours() % RCMatch.BASE, _theirs() % RCMatch.BASE]
	RCUi.say(self, score, Vector2(0, 240), 30, PALE, HORIZONTAL_ALIGNMENT_CENTER, 700)
	var rows := _client.standings()
	var place := rows.find_custom(func(row: Array) -> bool: return _client.is_me(row[0]))
	if rows:
		_card(Rect2(-WIDE - 8, 268, WIDE, 104), "BEST PLAYER", rows[0], OURS if rows[0][2] == _client.team else THEIRS, [["KILLS", rows[0][3]], ["DEATHS", rows[0][4]], ["HEALED", rows[0][5]]])
	if place >= 0:
		_card(Rect2(8, 268, WIDE, 104), "YOU CAME %s OF %d" % [_nth(place + 1), rows.size()], rows[place], RCUi.CYAN, [["KILLS", rows[place][3]], ["DEATHS", rows[place][4]], ["IN A ROW", _best_streak]])
	_draw_table(386.0)
	RCUi.lamps(self, Rect2(-180, 668, 360, 10), 36, _client.left / RCServer.RESULT, RCUi.CYAN)
	RCUi.say(self, "Next round in %d" % ceili(_client.left), Vector2(0, 702), 18, PALE)
	_draw_pay(722.0)

## What you earned, one thing at a time, and then all of it going in with what you had.
func _draw_pay(top: float) -> void:
	var pay := _client.pay
	if not pay and not _client.stopped:
		return
	RCUi.plate(self, Rect2(-WIDE - 8, top, WIDE * 2.0 + 16, 104), Color(RCUi.FRAME, 0.94), Color(RCUi.AMBER, 0.7), 14)
	var whole := RCPay.bolts(pay) if pay else 0
	if not whole:
		RCUi.say(self, "NO PAY THIS TIME", Vector2(0, top + 48), 26, PALE, HORIZONTAL_ALIGNMENT_CENTER, 700)
		RCUi.say(self, "A round a bot plays for you isn't paid" if _client.stopped else "Damage an enemy or heal someone on your team to be paid for a match", Vector2(0, top + 76), 16, Color(PALE, 0.7))
		return
	@warning_ignore("integer_division")
	var kills := pay[RCPay.KILLS] / RCPay.KILL
	var parts := [["%d:%02d PLAYED" % [pay[RCPay.SECONDS] / 60, pay[RCPay.SECONDS] % 60], pay[RCPay.TIME], pay[RCPay.FOR_TIME]], ["%d KILL%s" % [kills, "" if kills == 1 else "S"], pay[RCPay.KILLS], pay[RCPay.FOR_KILLS]],
		["DAMAGE, HEALING", pay[RCPay.WORK], pay[RCPay.FOR_WORK]], ["VICTORY", pay[RCPay.WON], pay[RCPay.FOR_WIN]]]
	var tier := pay[RCPay.TIER]
	for i in parts.size():
		var seen := clampf((_over_for - PAY_FROM - i * PAY_EACH) / 0.2, 0.0, 1.0)
		if seen <= 0.0:
			break
		var x := -WIDE + 72.0 + i * 146.0
		RCUi.say(self, "+%d" % parts[i][1] if parts[i][1] else "-", Vector2(x, top + 42), 30, Color(RCUi.AMBER if parts[i][1] else PALE, seen), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		if parts[i][2]: # and the tech points for the same thing
			RCCoin.price(self, RCCoin.TECH, parts[i][2], Vector2(x - RCCoin.price_width(parts[i][2], 17) / 2.0, top + 62), 17, Color(Color.WHITE, seen), seen, tier)
		RCUi.say(self, parts[i][0], Vector2(x, top + 90), 12, Color(PALE, 0.7 * seen))
	draw_rect(Rect2(122, top + 18, 2, 68), Color(RCUi.EDGE, 0.8))
	var counted := clampf((_over_for - PAY_FROM - parts.size() * PAY_EACH) / PAY_COUNT, 0.0, 1.0)
	var y := top + 36.0
	for one: Array in [[RCCoin.BOLTS, RCStash.bolts, whole, 0], [RCCoin.TECH, RCStash.points(tier), pay[RCPay.POINTS], tier]]:
		var left: int = one[2] - roundi(one[2] * counted) # still to go in
		RCCoin.price(self, one[0], one[1] - left, Vector2(146, y), 26, Color.WHITE, 1.0 + 0.5 * sin(counted * PI), one[3])
		if one[3]:
			RCUi.say(self, "T%d" % one[3], Vector2(154 + RCCoin.price_width(one[1] - left, 26), y + 8), 16, RCTiers.colour(one[3]), HORIZONTAL_ALIGNMENT_LEFT, 700)
		if counted > 0.0:
			var most: bool = one[3] and RCPay.is_most(pay)
			if most:
				RCUi.say(self, "THE MOST A MATCH GIVES", Vector2(WIDE - 14, y + 24), 11, Color(PALE, 0.7 * counted), HORIZONTAL_ALIGNMENT_RIGHT)
			RCUi.say(self, "+%d" % one[2], Vector2(WIDE - 14, y + 8), 22, Color(RCUi.AMBER, counted), HORIZONTAL_ALIGNMENT_RIGHT, 700)
		y += 36.0

func _card(box: Rect2, title: String, row: Array, color: Color, numbers: Array) -> void:
	RCUi.plate(self, box, Color(RCUi.FRAME, 0.94), Color(color, 0.7), 14)
	RCUi.say(self, title, box.position + Vector2(20, 28), 15, color, HORIZONTAL_ALIGNMENT_LEFT, 700)
	_icon(_client.weapon_of(row[0]), box.position + Vector2(36, 66), 34, color.lightened(0.3))
	RCUi.say(self, fitted(row[1], 28, 190, 700), box.position + Vector2(62, 76), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 700)
	for i in numbers.size():
		var x := box.position.x + 300 + i * 68
		RCUi.say(self, str(numbers[i][1]), Vector2(x, box.position.y + 66), 30, PALE, HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		RCUi.say(self, numbers[i][0], Vector2(x, box.position.y + 86), 11, Color(PALE, 0.6))

static func _nth(number: int) -> String:
	return str(number) + ("TH" if number / 10 % 10 == 1 else { 1: "ST", 2: "ND", 3: "RD" }.get(number % 10, "TH"))

func _draw_table(top: float) -> void:
	var rows := _client.standings()
	for side in 2:
		var left := -WIDE - 8.0 if side == 0 else 8.0
		var color := OURS if side == 0 else THEIRS
		var team := _client.team if side == 0 else 1 - _client.team
		RCUi.plate(self, Rect2(left, top, WIDE, 52.0 + 34.0 * RCServer.TEAM), Color(RCUi.RECESS, 0.86), RCUi.EDGE, 14)
		draw_rect(Rect2(left + 14, top, WIDE - 28, 3), color)
		var y := top + 30.0
		RCUi.say(self, "YOUR TEAM" if side == 0 else "ENEMIES", Vector2(left + 18, y), 17, color, HORIZONTAL_ALIGNMENT_LEFT, 700)
		for column: Array in [["KILLS", 290], ["DEATHS", 362], ["HEALED", 436]]:
			RCUi.say(self, column[0], Vector2(left + column[1], y), 12, Color(PALE, 0.6))
		for row: Array in rows.filter(func(r: Array) -> bool: return r[2] == team):
			y += 34.0
			if _client.is_me(row[0]):
				draw_rect(Rect2(left + 8, y - 23, WIDE - 16, 32), Color(color, 0.22))
			_icon(_client.weapon_of(row[0]), Vector2(left + 30, y - 7), 22, color.lightened(0.35))
			RCUi.say(self, fitted(row[1], 19, 200), Vector2(left + 52, y), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
			for column: Array in [[str(row[3]), 290], [str(row[4]), 362], [str(row[5]) if row[5] else "-", 436]]:
				RCUi.say(self, column[0], Vector2(left + column[1], y), 19, Color.WHITE)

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
