class_name RCBigMap
extends Control
## The whole map in the middle of the screen, on M in a match, and off again on M. It shows who the radar does (net/radar.gd), and the towers and
## reactors if there are any. Your side's always on the left, as it is along the top of the screen. You can drive and shoot with it up.

const TOP := 158.0 # how far down it starts, on a screen 1080 tall: under the score
const TALL := 780.0
const PART := Rect2(0.06, 0.10, 0.88, 0.80) # how much of the picture it shows: past that nobody can get to
const ICON := 11.0 # half as wide as a robot's icon
const OPENS := 0.12 # seconds

var _client: RCClient
var _radar: RCRadar
var _open := false
var _shown := 0.0 # 0 to 1

func _init(client: RCClient, radar: RCRadar) -> void:
	_client = client
	_radar = radar
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_priority = 80 # after the robots have moved, and the radar's looked for them
	hide()

func toggle() -> void:
	_open = not _open
	RCSound.menu("open" if _open else "close")

func _process(delta: float) -> void:
	if _client.over:
		_open = false
	_shown = move_toward(_shown, float(_open), delta / OPENS)
	visible = _shown > 0.0 and _client.arena != null and not _client.over
	if visible:
		queue_redraw()

func _draw() -> void:
	var s := size.y / 1080.0
	var big := Vector2(TALL * PART.size.x / PART.size.y, TALL)
	var box := Rect2(Vector2(-big.x / 2.0, TOP), big)
	modulate.a = _shown
	draw_set_transform(Vector2(size.x / 2.0, 0), 0.0, Vector2.ONE * s)
	RCUi.panel(self, box.grow(14.0), RCUi.CYAN, 14.0)
	var over := -1.0 if RCRiver.start_of(_client.team, 0).origin.x > RCRiver.start_of(1 - _client.team, 0).origin.x else 1.0 # turned round, for the side that starts on the right
	var picture := PART.size * Vector2(RCRadar.PICTURE.get_size())
	draw_set_transform(Vector2(size.x / 2.0, box.get_center().y * s), 0.0 if over > 0.0 else PI, Vector2.ONE * s)
	draw_texture_rect_region(RCRadar.PICTURE, Rect2(-big / 2.0, big), Rect2(PART.position * Vector2(RCRadar.PICTURE.get_size()), picture), Color(0.80, 0.86, 0.92, 0.94))
	draw_set_transform(Vector2(size.x / 2.0, 0), 0.0, Vector2.ONE * s)
	draw_rect(box, Color(0, 0, 0, 0.8), false, 3.0) # it's set into the metal
	draw_line(Vector2(box.position.x, box.end.y + 3), box.end + Vector2(0, 3), Color(1, 1, 1, 0.13), 1.5, true)
	var each := over * big.x / (PART.size.x * RCRadar.MAP * 2.0 * RCRiver.bigger()) # a metre
	var spot := func(where: Vector3) -> Vector2:
		var off := where - _client.arena.position
		return (box.get_center() + Vector2(off.x, off.z) * each).clamp(box.position + Vector2.ONE * ICON, box.end - Vector2.ONE * ICON)
	for reactor in _client.arena.reactors:
		_base(reactor, spot.call(reactor.middle()))
	for tower in _client.arena.towers:
		_tower(tower, spot.call(tower.middle()))
	var me := _client.beside()
	for who in _client.everyone():
		var robot: RCRobot = who[2]
		var ours: bool = who[1] == _client.team
		var seen := 1.0 if ours else _radar.seen(who[0])
		if robot == me or seen <= 0.0:
			continue
		var color := Color(RCMatchHud.OURS if ours else RCMatchHud.THEIRS, seen)
		RCRadar.icon(self, spot.call(robot.middle() if ours else _radar.last_place(who[0])), ICON, color, _client.weapon_of(who[0]), _way(robot, over) if ours else NAN)
	if me: # on top
		RCRadar.pointer(self, spot.call(me.middle()), _way(me, over), 13.0, Color.WHITE)
	RCUi.say(self, "%s  close" % RCKeys.mark("map"), Vector2(box.end.x - 10.0, box.end.y - 10.0), 14, Color(RCUi.ARMOUR, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)

# Which way it faces on the map, from straight up.
static func _way(robot: RCRobot, over: float) -> float:
	var way := robot.at.basis.z * over
	return atan2(way.x, -way.z)

func _tint(team: int) -> Color:
	return RCTowerHud.NEUTRAL if team == RCTower.NOBODY else RCMatchHud.OURS if team == _client.team else RCMatchHud.THEIRS

func _tower(tower: RCTower, at: Vector2) -> void:
	var tint := _tint(tower.team)
	var shape := PackedVector2Array()
	for i in 5:
		shape.append(at + Vector2.UP.rotated(i * TAU / 5.0) * 19.0)
	draw_colored_polygon(shape, Color(tint.darkened(0.45), 0.9))
	shape.append(shape[0])
	draw_polyline(shape, tint, 2.0, true)
	RCUi.say(self, tower.letter, at + Vector2(0, 7), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 700)

func _base(reactor: RCReactor, at: Vector2) -> void:
	var tint := _tint(reactor.team)
	var shape := PackedVector2Array()
	for i in 6:
		shape.append(at + Vector2.UP.rotated(i * TAU / 6.0) * 17.0)
	draw_colored_polygon(shape, Color(tint.darkened(0.45), 0.9))
	shape.append(shape[0])
	draw_polyline(shape, tint, 2.0, true)
	draw_circle(at, 7.0, Color.WHITE, true, -1.0, true)
	if reactor.shield.up:
		draw_arc(at, 25.0, 0, TAU, 40, tint, 2.5, true)
