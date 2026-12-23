class_name RCRadar
extends Control
## The ground round you, bottom right, with whichever way you're looking at the top. Your team's always on it; enemies are only
## while one of you could see them, and for a moment after, or for as long as they're spotted.

const MAP := 340.0 # metres from the middle to the edge of the picture (tools/map_picture.gd)
const PICTURE := preload("res://menus/modes/yard_map.webp")
const RANGE := 110.0 # metres from you to the rim
const ROUND := 118.0 # how big it is, on a screen 1080 tall
const SEE := 260.0 # metres: the furthest off anyone's spotted
const LOOK_EVERY := 0.05 # seconds between looking for one enemy and the next
const REMEMBER := 1.2 # seconds they're shown after they were last seen

var _client: RCClient
var _look_in := 0.0
var _next := 0
var _seen := {} # number -> [seconds left, where]

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED

func _process(delta: float) -> void:
	visible = _client.arena != null and not _client.over
	if not visible:
		return
	for number: int in _seen.keys():
		_seen[number][0] -= delta
		if _seen[number][0] <= 0.0 or not _client.is_alive(number):
			_seen.erase(number)
	for who in _client.everyone():
		if _client.spotted.has(who[0]):
			_seen[who[0]] = [REMEMBER, who[2].middle()]
	queue_redraw()

# It asks the world's physics, so it's done in its step.
func _physics_process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0 or not visible:
		return
	_look_in = LOOK_EVERY
	var foes := _client.everyone().filter(func(who: Array) -> bool: return who[1] != _client.team)
	if foes:
		_next = (_next + 1) % foes.size()
		if _is_seen(foes[_next][2]):
			_seen[foes[_next][0]] = [REMEMBER, foes[_next][2].middle()]

func _is_seen(foe: RCRobot) -> bool:
	var there := foe.middle()
	for who in _client.everyone():
		if who[1] == _client.team:
			var here: Vector3 = who[2].label_place()
			if here.distance_to(there) < SEE and _client.arena.clear(here, there):
				return true
	return false

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var s := size.y / 1080.0
	var middle := size - Vector2.ONE * (ROUND + 20.0) * s
	var far := ROUND * s
	var right := camera.global_basis.x
	var ahead := Vector3.UP.cross(right)
	var here := _client.mine.robot.middle() if _client.mine and _client.mine.robot else camera.global_position
	var on_map := here - _client.arena.position
	draw_circle(middle, far + 5.0 * s, Color(RCUi.RECESS, 0.75), true, -1.0, true)
	var points := PackedVector2Array()
	var places := PackedVector2Array()
	for i in 48:
		var way := Vector2.UP.rotated(i * TAU / 48.0)
		var spot := on_map + (right * way.x - ahead * way.y) * RANGE
		points.append(middle + way * far)
		places.append(Vector2(spot.x, spot.z) / (MAP * 2.0) + Vector2(0.5, 0.5))
	draw_colored_polygon(points, Color(0.80, 0.86, 0.92, 0.92), places, PICTURE)
	var half := deg_to_rad(camera.fov * 0.8)
	for side: float in [-1.0, 1.0]: # how much of it you're looking at
		draw_line(middle, middle + Vector2.UP.rotated(half * side) * far, Color(1, 1, 1, 0.22), 1.5 * s, true)
	draw_arc(middle, far / 2.0, 0, TAU, 48, Color(1, 1, 1, 0.12), 1.0 * s, true)
	draw_arc(middle, far + 2.0 * s, 0, TAU, 64, RCUi.EDGE, 3.0 * s, true)
	for who in _client.everyone():
		var ours: bool = who[1] == _client.team
		if _client.is_me(who[0]) or not ours and not _seen.has(who[0]):
			continue
		var robot: RCRobot = who[2]
		var where: Vector3 = robot.middle() if ours else _seen[who[0]][1]
		var off := where - here
		var at := Vector2(off.dot(right), -off.dot(ahead)) / RANGE
		var past := at.length() > 0.94
		at = middle + at.limit_length(0.94) * far
		var color := RCMatchHud.OURS if ours else RCMatchHud.THEIRS
		if past: # beyond the rim
			draw_circle(at, 3.5 * s, Color(color, 0.75), true, -1.0, true)
		elif ours:
			_pointer(at, _heading(robot, right, ahead), 7.0 * s, color)
		else:
			var fade := clampf(_seen[who[0]][0] / (REMEMBER * 0.5), 0.0, 1.0)
			draw_circle(at, 7.0 * s, Color(0, 0, 0, 0.55 * fade), true, -1.0, true)
			draw_circle(at, 5.2 * s, Color(color, fade), true, -1.0, true)
	if _client.mine and _client.mine.robot:
		_pointer(middle, _heading(_client.mine.robot, right, ahead), 9.0 * s, Color.WHITE)

static func _heading(robot: RCRobot, right: Vector3, ahead: Vector3) -> float:
	var way := robot.at.basis.z
	return atan2(way.dot(right), way.dot(ahead))

func _pointer(at: Vector2, turn: float, big: float, color: Color) -> void:
	for layer: Array in [[1.4, Color(0, 0, 0, 0.6)], [1.0, color]]:
		var shape := PackedVector2Array()
		for point: Vector2 in [Vector2(0, -1.1), Vector2(0.8, 0.9), Vector2(0, 0.45), Vector2(-0.8, 0.9)]:
			shape.append(at + (point * big * layer[0]).rotated(turn))
		draw_colored_polygon(shape, layer[1])
