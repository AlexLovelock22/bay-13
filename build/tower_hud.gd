class_name RCTowerHud
extends Control
## The towers and bases on screen. Along the top there's a badge for each tower, with lamps round it for how much of it's left, and either side
## of them how much of each reactor's left and whether its shield's up, yours on the left. There are marks over the real ones with how far off they
## are, and a line when a tower changes hands, a shield goes up or down, or it's all over.

const TOP := 60.0 # how far down the badges are, on a screen 1080 tall
const APART := 104.0
const BIG := 25.0
const SMALL := 15.0
const LAMPS := 12 # round each badge
const NEWS := 3.0 # seconds it stays up
const FADE := 0.5
const BASE_WIDE := 214.0 # each side's part of the plate
const OURS := Color(0.45, 0.75, 1.0) # as RCMatchHud's
const THEIRS := Color(1.0, 0.42, 0.35)
const NEUTRAL := Color(1.0, 0.80, 0.50)

var _arena: RCArena
var _match := false # it's a match, not the test area: net/match_hud.gd's there too, and says who's won
var _was_up := [true, true]
var _news := { left = 0.0, says = "", color = Color.WHITE }

func _init(arena: RCArena, in_match := false) -> void:
	_arena = arena
	_match = in_match
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_priority = 80 # after the camera has moved
	for tower in arena.towers:
		tower.taken.connect(_on_taken.bind(tower))
	for reactor in arena.reactors:
		reactor.fallen.connect(_on_fallen.bind(reactor))

func _on_taken(from: int, tower: RCTower) -> void:
	var theirs := _arena.fx.is_theirs(tower.team)
	var lost := theirs and from != RCTower.NOBODY
	_say("%s %s" % [tower.called, "LOST" if lost else "TAKEN BY THEM" if theirs else "CAPTURED"], theirs)
	RCSound.play("match_low" if theirs else "match_go", RCSound.BAY, 0.7)

func _on_fallen(reactor: RCReactor) -> void:
	if _match:
		return
	var theirs := _arena.fx.is_theirs(reactor.team)
	_say("ENEMY REACTOR DESTROYED: YOU WIN" if theirs else "YOUR REACTOR'S GONE: YOU LOSE", not theirs, RCArena.AGAIN - 1.0)
	RCSound.play("match_won" if theirs else "match_lost", RCSound.BAY, 0.8)

func _say(what: String, bad: bool, time := NEWS) -> void:
	_news = { left = time, says = what, color = THEIRS if bad else OURS }

func _watch_shields() -> void:
	for shield in _arena.shields:
		if shield.up == _was_up[shield.team]:
			continue
		_was_up[shield.team] = shield.up
		if _news.left > NEWS: # it's been won, which matters more
			continue
		var theirs := _arena.fx.is_theirs(shield.team)
		_say("%s SHIELD IS %s" % ["ENEMY" if theirs else "YOUR", "UP" if shield.up else "DOWN" + (": GET THEIR REACTOR" if theirs else ": DEFEND YOUR REACTOR")], theirs == shield.up)

func _process(delta: float) -> void:
	_news.left = maxf(_news.left - delta, 0.0)
	_watch_shields()
	queue_redraw()

func _tint(tower: RCTower) -> Color:
	return NEUTRAL if tower.team == RCTower.NOBODY else THEIRS if _arena.fx.is_theirs(tower.team) else OURS

func _draw() -> void:
	var s := size.y / 1080.0
	var towers := _arena.towers
	var camera := get_viewport().get_camera_3d()
	if camera:
		for tower in towers:
			_mark(tower, camera, s)
		for reactor in _arena.reactors:
			_mark_base(reactor, camera, s)
	if _match and RCMatchHud._in_settings():
		return
	var middle := APART * towers.size() + 24.0
	var wide := middle + (BASE_WIDE * 2.0 if _arena.reactors else 0.0)
	draw_set_transform(Vector2(size.x / 2.0, 0), 0.0, Vector2.ONE * s)
	RCUi.metal(self, RCUi.hung(wide / 2.0 + 46.0, 108.0, 46.0))
	if _arena.reactors:
		for side: Array in [[-1.0, OURS], [1.0, THEIRS]]:
			RCUi.lamp(self, Vector2(side[0] * 84.0, 108), Vector2(side[0] * (wide / 2.0 - 4.0), 108), side[1])
	for i in towers.size():
		_badge(towers[i], Vector2((i - (towers.size() - 1) / 2.0) * APART, TOP), BIG, 1.0)
	for reactor in _arena.reactors:
		_base(reactor, middle / 2.0)
	if _news.left > 0.0:
		RCUi.say(self, _news.says, Vector2(0, 330 if _match else 162), 30, Color(_news.color, minf(_news.left / FADE, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 700)

# Over the tower itself. It fades where you're aiming, so it's never in the way of a shot.
func _mark(tower: RCTower, camera: Camera3D, s: float) -> void:
	var top := tower.global_position + Vector3.UP * (tower.top + 1.5)
	if camera.is_position_behind(top):
		return
	var at := camera.unproject_position(top) - Vector2(0, 30.0 * s)
	var shown := lerpf(0.35, 1.0, smoothstep(40.0, 140.0, at.distance_to(size / 2.0) / s))
	draw_set_transform(at, 0.0, Vector2.ONE * s)
	_badge(tower, Vector2.ZERO, SMALL, shown)
	RCUi.say(self, "%d m" % roundi(camera.global_position.distance_to(tower.middle())), Vector2(0, SMALL + 24.0), 14, Color(RCUi.ARMOUR, 0.85 * shown))

# One side's half of the plate, out from this far across.
func _base(reactor: RCReactor, from: float) -> void:
	var theirs := _arena.fx.is_theirs(reactor.team)
	var tint := THEIRS if theirs else OURS
	var way := 1.0 if theirs else -1.0
	var near := way * (from + 2.0)
	var far := way * (from + BASE_WIDE - 18.0)
	var inner := HORIZONTAL_ALIGNMENT_LEFT if theirs else HORIZONTAL_ALIGNMENT_RIGHT
	var outer := HORIZONTAL_ALIGNMENT_RIGHT if theirs else HORIZONTAL_ALIGNMENT_LEFT
	var whole := reactor.wholeness()
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012) if reactor.is_pressed() else 0.0
	RCUi.say(self, "THEIR REACTOR" if theirs else "YOUR REACTOR", Vector2(far, 38), 15, Color(RCUi.ARMOUR, 0.85), outer)
	RCUi.say(self, "%d%%" % ceili(whole * 100.0), Vector2(near, 40), 22, tint.lerp(Color.WHITE, beat), inner, 700)
	RCUi.lamps(self, Rect2(minf(near, far), 48, absf(far - near), 12), 16, whole, tint.lerp(Color.WHITE, 0.6 * beat), not theirs)
	var up := reactor.shield.up
	RCUi.say(self, "SHIELD UP" if up else "SHIELD DOWN", Vector2(far, 84), 15, tint if up else RCUi.AMBER, outer, 700)

func _mark_base(reactor: RCReactor, camera: Camera3D, s: float) -> void:
	var top := reactor.global_position + Vector3.UP * (reactor.top + 1.5)
	if camera.is_position_behind(top):
		return
	var at := camera.unproject_position(top) - Vector2(0, 30.0 * s)
	var theirs := _arena.fx.is_theirs(reactor.team)
	var shown := lerpf(0.35, 1.0, smoothstep(40.0, 140.0, at.distance_to(size / 2.0) / s))
	var tint := Color(THEIRS if theirs else OURS, shown)
	draw_set_transform(at, 0.0, Vector2.ONE * s)
	var shape := PackedVector2Array()
	for i in 7:
		shape.append(Vector2.UP.rotated(i * TAU / 6.0) * SMALL)
	draw_colored_polygon(shape.slice(0, 6), Color(tint.darkened(0.45), 0.9 * shown))
	draw_polyline(shape, tint, 1.6, true)
	draw_circle(Vector2.ZERO, SMALL * 0.42, Color(1, 1, 1, shown), true, -1.0, true)
	if reactor.shield.up:
		draw_arc(Vector2.ZERO, SMALL * 1.5, PI, TAU, 24, tint, 2.5, true)
	RCUi.say(self, "%d m" % roundi(camera.global_position.distance_to(reactor.middle())), Vector2(0, SMALL + 18.0), 14, Color(RCUi.ARMOUR, 0.85 * shown))

func _badge(tower: RCTower, at: Vector2, big: float, shown: float) -> void:
	var tint := _tint(tower)
	var pressed := tower.is_pressed() and not tower.is_safe()
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012) if pressed else 0.0
	var shape := PackedVector2Array()
	for i in 5:
		shape.append(at + Vector2.UP.rotated(i * TAU / 5.0) * big)
	draw_colored_polygon(shape, Color(tint.darkened(0.45).lerp(Color.WHITE, 0.5 * beat), 0.9 * shown))
	shape.append(shape[0])
	draw_polyline(shape, Color(tint, shown), big * 0.09, true)
	RCUi.say(self, tower.letter, at + Vector2(0, big * 0.36), roundi(big), Color(1, 1, 1, shown), HORIZONTAL_ALIGNMENT_CENTER, 700)
	var each := TAU / LAMPS
	var left := tower.wholeness() * LAMPS
	for i in LAMPS:
		var whole := clampf(left - i, 0.0, 1.0)
		var from := i * each - PI / 2.0 + each * 0.12
		draw_arc(at, big * 1.45, from, from + each * 0.76, 5, Color(RCUi.RECESS, 0.8 * shown), big * 0.24, true)
		if whole > 0.0:
			draw_arc(at, big * 1.45, from, from + each * 0.76, 5, Color(tint, shown * lerpf(0.35, 1.0, whole)), big * 0.17, true)
