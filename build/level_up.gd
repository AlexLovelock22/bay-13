class_name RCLevelUp
extends CanvasLayer
## LEVEL UP, as loud as it gets: a flash, rings, rays, sparks, and the new level slammed down over the battlefield as the match ends. If there's no
## time for it there, or they've gone up some other way, it's when they're back in the bay, after how the match went (net/match_banner.gd).

const WAIT := 0.9 # seconds after a match ends, so who won is heard first
const STAY := 3.7
const OUT := 0.45
const LAND := 0.42 # when LEVEL UP hits
const SLAM := 0.95 # and the new level
const TELL := 1.35 # and what it's good for
const SPARKS := 70 # each time something hits
const DOWN := 0.44 # how far down the screen the middle of it is
const HOT := Color(1.0, 0.93, 0.72)

var _face := Control.new() # what's solid
var _glow := Control.new() # and what's light, under it
var _level := 0 # what they were last seen at, and who that was
var _whose := ""
var _from := 0 # where they were before what's being said, or is about to be. 0 if nothing is
var _age := 0.0
var _hits := 0 # how many of LAND and SLAM have been
var _sparks: Array[Dictionary] = []
var _held := 0.0 # how long the match has been over
var _paid: RCClient # whose pay's been counted
var _base := 0 # how far they'd climbed before it, and where it'll put them, as the accounts service isn't asked till they're home
var _due := 0

@onready var _drive: RCDrive = $"../Drive"
@onready var _lobby: RCLobby = $"../Lobby"
@onready var _account: RCAccount = get_parent()._account

func _ready() -> void:
	layer = 19 # over the garage, the lobby and the match, under the settings
	var light := CanvasItemMaterial.new()
	light.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = light
	for one: Control in [_glow, _face]:
		one.set_anchors_preset(Control.PRESET_FULL_RECT)
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(one)
	_glow.draw.connect(_draw_light)
	_face.draw.connect(_draw_it)
	hide()

func _input(event: InputEvent) -> void: # the click still does whatever it was for. In a match they may still be shooting
	if visible and not _drive.active and _age > TELL and event is InputEventMouseButton and event.pressed:
		_age = maxf(_age, STAY)

func _process(delta: float) -> void:
	_look()
	_held = _held + delta if _drive.client and _drive.client.over else 0.0
	var was := visible
	visible = _from > 0 and _is_clear()
	if not visible:
		if was: # they've gone before it had
			if _hits > 1:
				_from = 0
			_start()
		return
	if _age == 0.0:
		RCSound.play("level_up", RCSound.BAY, 0.95)
	_age += minf(delta, 1.0 / 30.0)
	if _hits < 2 and _age >= [LAND, SLAM][_hits]:
		_hits += 1
		_burst(1.0 if _hits == 2 else 0.6)
	for spark in _sparks:
		spark.age += delta
		spark.at += spark.going * delta
		spark.going = spark.going * exp(-1.6 * delta) + Vector2(0, 900.0 * delta)
	_sparks = _sparks.filter(func(spark: Dictionary) -> bool: return spark.age < spark.lasts)
	if _age > STAY + OUT:
		_from = 0
		_start()
		hide()
	_glow.queue_redraw()
	_face.queue_redraw()

func _start() -> void:
	_age = 0.0
	_hits = 0
	_sparks.clear()

func _is_clear() -> bool:
	if RCCurtain.is_up() or RCPlayer.is_nobody():
		return false
	return _held > WAIT if _drive.active else not _lobby.has_banner()

func _look() -> void:
	if _whose != RCPlayer.id() or _account.state != RCAccount.IN: # what's on this computer may be behind till they're in
		_whose = RCPlayer.id()
		_level = 0
		_due = 0
		_from = 0
		_start()
	var now := RCLevels.at(maxi(RCStash.climbed, _expect())).x if _level else RCLevels.level()
	if _level and now > _level and not _from:
		_from = _level
	elif now < _level: # they've started over
		_from = 0
		_start()
	_level = now

# How far the match that's just ended will have taken them, if that's not in yet. 0 if there's nothing to come.
func _expect() -> int:
	var client := _drive.client
	if client and client != _paid and client.over and client.accounted and not client.stopped and client.pay.size() == RCPay.SIZE and client.pay[RCPay.POINTS] > 0:
		_paid = client
		_base = RCStash.climbed
		_due = _base + RCLevels.step(_base, client.pay[RCPay.WON] > 0)
	if _due and RCStash.climbed != _base: # it's in, or they've started over
		_due = 0
	return _due

func _burst(big: float) -> void:
	for i in roundi(SPARKS * big):
		var way := Vector2.from_angle(randf() * TAU)
		var from := way * Vector2(260, 60) * randf()
		_sparks.append({ at = from + Vector2(0, -150.0 if _hits == 1 else 40.0), going = (way * Vector2(1.3, 1.0) + Vector2(0, -0.45)) * randf_range(350.0, 1500.0) * big, age = 0.0, lasts = randf_range(0.5, 1.4),
			wide = randf_range(2.0, 5.0), color = [HOT, RCUi.AMBER, RCUi.CYAN].pick_random() })
	if _drive.active:
		_drive.shake(2.6 * big, 0.55)

# 0 to 1 over that long, from then.
func _since(when: float, long: float) -> float:
	return clampf((_age - when) / long, 0.0, 1.0)

func _leaving() -> float:
	return 1.0 - _since(STAY, OUT)

# Everything's drawn from the middle of it, as if the screen were 1080 high, and thrown about when something hits.
func _aim(on: Control, at := Vector2.ZERO, big := Vector2.ONE) -> void:
	var s := minf(on.size.y / 1080.0, on.size.x / 1100.0)
	var left := maxf(1.0 - _since(LAND, 0.35), 0.0) * 14.0 if _hits == 1 else (1.0 - _since(SLAM, 0.5)) * 30.0 if _hits > 1 else 0.0
	var thrown := Vector2(sin(_age * 97.0), cos(_age * 83.0)) * left
	on.draw_set_transform(Vector2(on.size.x / 2.0, on.size.y * DOWN) + (at + thrown) * s, 0.0, big * s)

func _draw_light() -> void:
	var on := _glow
	var here := _leaving()
	for hit: Array in [[LAND, 0.22], [SLAM, 0.5]]: # the flash
		var lit: float = pow(1.0 - _since(hit[0], 0.3), 2.0) * hit[1] if _age >= hit[0] else 0.0
		if lit > 0.0:
			on.draw_rect(Rect2(Vector2.ZERO, on.size), Color(HOT * lit, 1.0))
	_aim(on)
	# Rays, turning
	var out := ease(_since(LAND, 0.5), 0.3) * (0.7 + 0.3 * ease(_since(SLAM, 0.3), 0.3))
	if out > 0.0:
		for i in 22:
			var turn := i * TAU / 22.0 + _age * (0.22 if i % 2 else -0.13)
			var wide := 0.05 + 0.025 * sin(i * 2.4 + _age * 3.0)
			var far := (900.0 + 260.0 * sin(i * 1.7)) * out
			var color := RCUi.AMBER if i % 3 else RCUi.CYAN
			on.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(turn - wide) * far, Vector2.from_angle(turn + wide) * far]),
					PackedColorArray([Color(color * 0.34 * here, 1.0), Color.BLACK, Color.BLACK]))
	# Arrows, streaming up both sides
	var rush := _since(0.05, 0.3) * here
	for i in 26:
		var x := (330.0 + fmod(i * 173.0, 560.0)) * (1 if i % 2 else -1)
		var up := fmod(_age * (1.1 + fmod(i * 0.37, 0.9)) + i * 0.618, 1.0)
		var at := Vector2(x, lerpf(640.0, -640.0, up))
		var lit := rush * sin(up * PI) * 0.6
		var big := 16.0 + fmod(i * 7.0, 22.0)
		on.draw_polyline(PackedVector2Array([at + Vector2(-big, big), at, at + Vector2(big, big)]), Color((RCUi.CYAN if i % 3 else RCUi.AMBER) * lit, 1.0), big * 0.28)
	# Rings
	for hit: Array in [[LAND, 0.55, 900.0, 14.0], [SLAM, 0.7, 1300.0, 26.0], [SLAM + 0.1, 0.8, 1000.0, 10.0]]:
		var gone := _since(hit[0], hit[1])
		if gone > 0.0 and gone < 1.0:
			on.draw_arc(Vector2.ZERO, ease(gone, 0.35) * hit[2], 0.0, TAU, 96, Color(HOT * pow(1.0 - gone, 1.5), 1.0), maxf(hit[3] * (1.0 - gone), 1.0))
	for spark in _sparks:
		var lit: float = (1.0 - spark.age / spark.lasts) * here
		on.draw_line(spark.at, spark.at - spark.going * 0.035, Color(spark.color * lit, 1.0), spark.wide)

func _draw_it() -> void:
	var on := _face
	var here := _leaving()
	on.modulate.a = here
	on.draw_set_transform(Vector2.ZERO)
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Color(0.01, 0.02, 0.03, 0.62 * _since(0.0, 0.25)))
	# LEVEL UP comes at them from in front, and hits
	var near := _since(LAND - 0.2, 0.2)
	if near > 0.0:
		var big := lerpf(4.2, 1.0, near * near) + 0.10 * sin(_since(LAND, 0.3) * PI)
		_aim(on, Vector2(0, -150), Vector2.ONE * big)
		RCUi.say(on, "LEVEL UP!", Vector2(0, 0), 124, Color(RCUi.AMBER.lerp(Color.WHITE, 1.0 - _since(LAND, 0.35)), near), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
	# The old one's knocked away by the new one
	if _age >= LAND and _age < SLAM + 0.5:
		var off := maxf(_age - SLAM, 0.0)
		_aim(on, Vector2(off * 700.0, 130.0 + off * 2200.0 * (off - 0.25)), Vector2.ONE * (0.6 + 0.4 * ease(_since(LAND, 0.2), 0.3)))
		RCUi.say(on, str(_from), Vector2.ZERO, 200, Color(RCUi.ARMOUR, 0.55 * (1.0 - _since(SLAM, 0.5))), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
	near = _since(SLAM - 0.16, 0.16)
	if near > 0.0:
		var big := lerpf(5.0, 1.0, near * near) + 0.16 * sin(_since(SLAM, 0.35) * PI) + 0.015 * sin(maxf(_age - SLAM, 0.0) * 7.0)
		_aim(on, Vector2(0, 130), Vector2.ONE * big)
		RCUi.say(on, str(_level), Vector2.ZERO, 260, Color(HOT.lerp(Color.WHITE, 1.0 - _since(SLAM, 0.5)), near), HORIZONTAL_ALIGNMENT_CENTER, 700, 88)
	var told := ease(_since(TELL, 0.3), 0.3)
	if told > 0.0:
		var more := RCLevels.cpu(_level) - RCLevels.cpu(_from)
		_aim(on, Vector2(0, 205.0 + 60.0 * (1.0 - told)))
		RCUi.panel(on, Rect2(-250, -36, 500, 86), RCUi.CYAN, 16.0, told)
		RCUi.say(on, "+%d CPU" % roundi(more * _since(TELL, 0.6)), Vector2(-20, 24), 46, Color(RCUi.CYAN, told), HORIZONTAL_ALIGNMENT_RIGHT, 700, 88)
		RCUi.say(on, "THE TOP LEVEL" if _level == RCLevels.MOST else "%d TO BUILD WITH" % RCLevels.cpu(_level), Vector2(6, 19), 23, Color(Color.WHITE, told), HORIZONTAL_ALIGNMENT_LEFT, 700)
