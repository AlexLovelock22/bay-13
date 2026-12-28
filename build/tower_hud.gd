class_name RCTowerHud
extends Control
## The towers and bases on screen. Along the top there's a badge for each tower, with lamps round it for how much of it's left, and either side
## of them how much of each reactor's left and whether its shield's up, yours on the left. There are marks over the real ones with how far off they
## are, and a line when a tower changes hands, a shield goes up or down, or it's all over.
## Drawing it all took 2 ms a frame, so it's in pieces: each is only drawn again when it'd look different, and the marks are just moved about.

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

## A piece of it, and what it said when it was last drawn.
class Piece extends Control:
	var _paint: Callable
	var _said := []

	func _init(paint: Callable) -> void:
		_paint = paint
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		_paint.call(self)

	func says(what: Array) -> void:
		if what != _said:
			_said = what
			queue_redraw()

var _arena: RCArena
var _plate := Piece.new(_draw_plate)
var _line := Piece.new(_draw_news)
var _badges: Array[Piece] = []
var _bases: Array[Piece] = []
var _marks: Array[Piece] = [] # over the towers and then the reactors, as RCArena.cells
var _far: Array[Piece] = [] # how far off each of those is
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
	for one in arena.cells:
		var mark := Piece.new(_draw_badge.bind(one, SMALL) if one is RCTower else _draw_base_mark.bind(one))
		var far := Piece.new(_draw_far.bind(one))
		mark.add_child(far)
		add_child(mark)
		_marks.append(mark)
		_far.append(far)
	add_child(_plate) # over the marks
	for tower in arena.towers:
		_badges.append(Piece.new(_draw_badge.bind(tower, BIG)))
		_plate.add_child(_badges[-1])
	for reactor in arena.reactors:
		_bases.append(Piece.new(_draw_base.bind(reactor)))
		_plate.add_child(_bases[-1])
	_plate.add_child(_line)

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
	var s := size.y / 1080.0
	var camera := get_viewport().get_camera_3d()
	for i in _marks.size():
		_put_mark(i, camera, s)
	_plate.visible = not (_match and RCMatchHud._in_settings())
	if not _plate.visible:
		return
	_plate.position = Vector2(size.x / 2.0, 0)
	_plate.scale = Vector2.ONE * s
	for i in _badges.size():
		_badges[i].position = Vector2((i - (_badges.size() - 1) / 2.0) * APART, TOP)
		_badges[i].says(_state(_arena.towers[i]))
	for i in _bases.size():
		_bases[i].says(_state(_arena.reactors[i]))
	_line.says([_news.says, _news.color, snappedf(minf(_news.left / FADE, 1.0), 0.02)] if _news.left > 0.0 else [])

# All that how one's drawn goes by.
func _state(one: RCCells) -> Array:
	return [_tint(one), ceili(one.wholeness() * 100.0), snappedf(one.wholeness(), 0.004), _beat(one), one is RCReactor and one.shield.up]

# How far through a flash it is, 0 to 1, as it's being shot at. In steps, so it isn't drawn again every frame.
static func _beat(one: RCCells) -> float:
	return snappedf(0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012), 0.125) if one.is_pressed() and (one is RCReactor or not one.is_safe()) else 0.0

# Over the tower or reactor itself. It fades where you're aiming, so it's never in the way of a shot.
func _put_mark(i: int, camera: Camera3D, s: float) -> void:
	var one := _arena.cells[i]
	var mark := _marks[i]
	var top := one.global_position + Vector3.UP * (one.top + 1.5)
	mark.visible = camera != null and not camera.is_position_behind(top)
	if not mark.visible:
		return
	mark.position = camera.unproject_position(top) - Vector2(0, 30.0 * s)
	mark.scale = Vector2.ONE * s
	mark.modulate.a = lerpf(0.35, 1.0, smoothstep(40.0, 140.0, mark.position.distance_to(size / 2.0) / s))
	mark.says(_state(one))
	_far[i].says([roundi(camera.global_position.distance_to(one.middle()))])

func _tint(one: RCCells) -> Color:
	return NEUTRAL if one.team == RCCells.NOBODY else THEIRS if _arena.fx.is_theirs(one.team) else OURS

func _middle() -> float:
	return APART * _arena.towers.size() + 24.0

func _draw_plate(on: Piece) -> void:
	var wide := _middle() + (BASE_WIDE * 2.0 if _arena.reactors else 0.0)
	RCUi.metal(on, RCUi.hung(wide / 2.0 + 46.0, 108.0, 46.0))
	if _arena.reactors:
		for side: Array in [[-1.0, OURS], [1.0, THEIRS]]:
			RCUi.lamp(on, Vector2(side[0] * 84.0, 108), Vector2(side[0] * (wide / 2.0 - 4.0), 108), side[1])

func _draw_news(on: Piece) -> void:
	if _news.left > 0.0:
		RCUi.say(on, _news.says, Vector2(0, 330 if _match else 162), 30, Color(_news.color, minf(_news.left / FADE, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 700)

func _draw_far(on: Piece, one: RCCells) -> void:
	if on._said:
		RCUi.say(on, "%d m" % on._said[0], Vector2(0, SMALL + (24.0 if one is RCTower else 18.0)), 14, Color(RCUi.ARMOUR, 0.85))

# One side's half of the plate.
func _draw_base(on: Piece, reactor: RCReactor) -> void:
	var from := _middle() / 2.0
	var theirs := _arena.fx.is_theirs(reactor.team)
	var tint := _tint(reactor)
	var way := 1.0 if theirs else -1.0
	var near := way * (from + 2.0)
	var far := way * (from + BASE_WIDE - 18.0)
	var inner := HORIZONTAL_ALIGNMENT_LEFT if theirs else HORIZONTAL_ALIGNMENT_RIGHT
	var outer := HORIZONTAL_ALIGNMENT_RIGHT if theirs else HORIZONTAL_ALIGNMENT_LEFT
	var whole := reactor.wholeness()
	var beat := _beat(reactor)
	RCUi.say(on, "THEIR REACTOR" if theirs else "YOUR REACTOR", Vector2(far, 38), 15, Color(RCUi.ARMOUR, 0.85), outer)
	RCUi.say(on, "%d%%" % ceili(whole * 100.0), Vector2(near, 40), 22, tint.lerp(Color.WHITE, beat), inner, 700)
	RCUi.lamps(on, Rect2(minf(near, far), 48, absf(far - near), 12), 16, whole, tint.lerp(Color.WHITE, 0.6 * beat), not theirs)
	var up := reactor.shield.up
	RCUi.say(on, "SHIELD UP" if up else "SHIELD DOWN", Vector2(far, 84), 15, tint if up else RCUi.AMBER, outer, 700)

func _draw_base_mark(on: Piece, reactor: RCReactor) -> void:
	var tint := _tint(reactor)
	var shape := PackedVector2Array()
	for i in 7:
		shape.append(Vector2.UP.rotated(i * TAU / 6.0) * SMALL)
	on.draw_colored_polygon(shape.slice(0, 6), Color(tint.darkened(0.45), 0.9))
	on.draw_polyline(shape, tint, 1.6, true)
	on.draw_circle(Vector2.ZERO, SMALL * 0.42, Color.WHITE, true, -1.0, true)
	if reactor.shield.up:
		on.draw_arc(Vector2.ZERO, SMALL * 1.5, PI, TAU, 24, tint, 2.5, true)

func _draw_badge(on: Piece, tower: RCTower, big: float) -> void:
	var tint := _tint(tower)
	var shape := PackedVector2Array()
	for i in 5:
		shape.append(Vector2.UP.rotated(i * TAU / 5.0) * big)
	on.draw_colored_polygon(shape, Color(tint.darkened(0.45).lerp(Color.WHITE, 0.5 * _beat(tower)), 0.9))
	shape.append(shape[0])
	on.draw_polyline(shape, tint, big * 0.09, true)
	RCUi.say(on, tower.letter, Vector2(0, big * 0.36), roundi(big), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 700)
	var each := TAU / LAMPS
	var left := tower.wholeness() * LAMPS
	for i in LAMPS:
		var whole := clampf(left - i, 0.0, 1.0)
		var from := i * each - PI / 2.0 + each * 0.12
		on.draw_arc(Vector2.ZERO, big * 1.45, from, from + each * 0.76, 5, Color(RCUi.RECESS, 0.8), big * 0.24, true)
		if whole > 0.0:
			on.draw_arc(Vector2.ZERO, big * 1.45, from, from + each * 0.76, 5, Color(tint, lerpf(0.35, 1.0, whole)), big * 0.17, true)
