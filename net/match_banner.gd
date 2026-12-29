class_name RCMatchBanner
extends Control
## How the match went and what it paid, on a band that sweeps across the screen once you're back in the bay. It waits for the curtain to be
## gone, and goes by itself, or as soon as they click. The lobby puts one up (net/lobby.gd).

const TOP := 250.0 # on a screen 1080 high
const TALL := 176.0
const WIDE := 1560.0 # what's on it. It's smaller on a screen that isn't as wide as that
const LEAN := 64.0
const IN := 0.75 # seconds to cross
const OUT := 0.55
const STAY := 8.0 # from when it sets off until it starts to go
const COUNT_FROM := 0.7
const COUNT := 1.0 # counting up what you've earned

var _said: Dictionary
var _age := 0.0
var _until := STAY
var _ticks := 0 # how many times the counting's been heard

## What there is to say about a match, taken down before it's gone. {} if there's nothing: they left before doing anything.
static func sum_up(client: RCClient) -> Dictionary:
	var paid := client.pay.size() == RCPay.SIZE and (RCPay.bolts(client.pay) > 0 or client.pay[RCPay.POINTS] > 0)
	if not client.over and not paid:
		return {}
	var rows := client.standings()
	var place := rows.find_custom(func(row: Array) -> bool: return client.is_me(row[0]))
	return { over = client.over, ours = client.score[client.team], theirs = client.score[1 - client.team], bases = client.bases > 0, place = place + 1, of = rows.size(),
		row = rows[place] if place >= 0 else [], streak = client.hud.best_streak(), pay = client.pay.duplicate() if paid else PackedInt32Array(),
		why = "This server doesn't pay into accounts" if client.payless else "A match a bot plays for you isn't paid" if client.stopped else "Damage an enemy or heal someone on your team to be paid" }

func _init(said: Dictionary) -> void:
	_said = said
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _input(event: InputEvent) -> void: # the click still does whatever it was for
	if event is InputEventMouseButton and event.pressed and _age > 0.0:
		_until = minf(_until, _age)

func _process(delta: float) -> void:
	if RCCurtain.is_up():
		return
	if _age == 0.0:
		RCSound.play("menu_slide", RCSound.BAY, 0.8, 0.8)
	_age += minf(delta, 1.0 / 30.0)
	if _age > _until + OUT:
		queue_free()
		return
	var ticks := clampi(ceili((_age - COUNT_FROM) / COUNT * 6.0), 0, 6)
	if ticks > _ticks and _said.pay and _age < _until:
		RCSound.play("menu_set", RCSound.BAY, 0.5, 1.0 + 0.06 * ticks)
	_ticks = ticks
	queue_redraw()

func _draw() -> void:
	if _age <= 0.0:
		return
	var s := size.y / 1080.0
	var edge := size.x / s / 2.0 + LEAN + 20.0
	draw_set_transform(Vector2(size.x / 2.0, TOP * s), 0.0, Vector2.ONE * s)
	var front := lerpf(-edge, edge, 1.0 - pow(1.0 - clampf(_age / IN, 0.0, 1.0), 2.4))
	var back := lerpf(-edge, edge, pow(clampf((_age - _until) / OUT, 0.0, 1.0), 2.2))
	if front - back < 4.0:
		return
	var won: bool = _said.ours > _said.theirs
	var color := RCUi.CYAN if not _said.over else RCMatchHud.OURS if won else RCMatchHud.THEIRS
	for trail: Array in [[46.0, RCUi.AMBER], [20.0, RCUi.ARMOUR]]: # thin sheets that run ahead of it, as on the curtain
		draw_colored_polygon(_sheet(back - trail[0], front + trail[0]), trail[1])
	RCUi.metal(self, _sheet(back, front))
	RCUi.lamp(self, Vector2(back + LEAN, 0), Vector2(front + LEAN, 0), color)
	RCUi.lamp(self, Vector2(back, TALL), Vector2(front, TALL), color)

	var big := minf(1.0, size.x / s / WIDE)
	draw_set_transform(Vector2(size.x / 2.0, (TOP + TALL * (1.0 - big) / 2.0) * s), 0.0, Vector2.ONE * s * big)
	front /= big
	back /= big
	var seen := func(x: float) -> float: return clampf((front - x) / 140.0 - 0.4, 0.0, 1.0) * clampf((x - back) / 140.0 - 0.4, 0.0, 1.0)
	var lit: float = seen.call(-560.0)
	RCUi.say(self, "LEFT EARLY" if not _said.over else "VICTORY" if won else "DEFEAT", Vector2(-740, 92), 76, Color(color, lit), HORIZONTAL_ALIGNMENT_LEFT, 700, 88)
	RCUi.say(self, _score(), Vector2(-736, 134), 20, Color(RCUi.ARMOUR, lit), HORIZONTAL_ALIGNMENT_LEFT, 700)
	var numbers := [["KILLS", _said.row[3]], ["DEATHS", _said.row[4]], ["IN A ROW", _said.streak], ["HEALED", _said.row[5]]] if _said.row else []
	for i in numbers.size():
		var x := -310.0 + i * 120.0
		lit = seen.call(x)
		RCUi.say(self, RCCoin.spaced(numbers[i][1]), Vector2(x, 94), 46, Color(Color.WHITE, lit), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
		RCUi.say(self, numbers[i][0], Vector2(x, 126), 15, Color(RCUi.ARMOUR, 0.7 * lit))
	lit = seen.call(150.0)
	draw_line(Vector2(158, 34), Vector2(134, TALL - 34), Color(RCUi.EDGE, lit), 2.0, true)
	_draw_pay(seen)

func _draw_pay(seen: Callable) -> void:
	var pay: PackedInt32Array = _said.pay
	if not pay:
		var there: float = seen.call(460.0)
		RCUi.say(self, "NO PAY THIS TIME", Vector2(460, 86), 32, Color(RCUi.ARMOUR, there), HORIZONTAL_ALIGNMENT_CENTER, 700)
		RCUi.say(self, _said.why, Vector2(460, 118), 17, Color(RCUi.ARMOUR, 0.7 * there))
		return
	var counted := 1.0 - pow(1.0 - clampf((_age - COUNT_FROM) / COUNT, 0.0, 1.0), 2.0)
	var glow := 1.0 + 0.5 * sin(counted * PI)
	var tier := pay[RCPay.TIER]
	for one: Array in [[RCCoin.BOLTS, RCPay.bolts(pay), 210.0, "BOLTS EARNED", 0], [RCCoin.TECH, pay[RCPay.POINTS], 490.0, "T%d TECH POINTS EARNED" % tier, tier]]:
		var lit: float = seen.call(one[2] + 90.0)
		if lit <= 0.0: # coins don't fade
			continue
		RCCoin.price(self, one[0], roundi(one[1] * counted), Vector2(one[2], 74), 50, Color(RCUi.AMBER if one[1] else RCUi.ARMOUR, lit), glow if one[1] else 0.2, one[4])
		RCUi.say(self, one[3], Vector2(one[2] + 2.0, 126), 15, Color(RCUi.ARMOUR, 0.7 * lit), HORIZONTAL_ALIGNMENT_LEFT)

func _score() -> String:
	var says := "%d - %d" % [_said.ours, _said.theirs]
	if _said.bases:
		@warning_ignore("integer_division")
		says = "%d%% - %d%%" % [_said.ours / RCMatch.BASE, _said.theirs / RCMatch.BASE]
	return says + ("    YOU CAME %s OF %d" % [RCMatchHud._nth(_said.place), _said.of] if _said.place and _said.over else "")

static func _sheet(from: float, to: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(from + LEAN, 0), Vector2(to + LEAN, 0), Vector2(to, TALL), Vector2(from, TALL)])
