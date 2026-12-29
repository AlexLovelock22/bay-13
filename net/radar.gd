class_name RCRadar
extends Control
## The ground round you, bottom right, with whichever way you're looking at the top. Your team's always on it; enemies are only
## while one of you could see them, and for a moment after, or for as long as they're spotted. Each is the icon of their kind of weapon,
## and your team's have a point on the side they're facing. The whole map's on M (net/big_map.gd).

const MAP := 400.0 # metres from the middle to the edge of the picture (tools/map_picture.gd), as the map's drawn (RCRiver.bigger)
const PICTURE := preload("res://menus/modes/yard_map.webp")
const RANGE := 110.0 # metres from you to the rim
const ROUND := 118.0 # how big it is, on a screen 1080 tall
const SEE := 260.0 # metres: the furthest off anyone's spotted
const LOOK_EVERY := 0.05 # seconds between looking for one enemy and the next
const REMEMBER := 1.2 # seconds they're shown after they were last seen
const ROUND_STEPS := 48
const YOU := -2
const POINTER: PackedVector2Array = [Vector2(0, -1.1), Vector2(0.8, 0.9), Vector2(0, 0.45), Vector2(-0.8, 0.9)]
const NIB: PackedVector2Array = [Vector2(0, -2.1), Vector2(0.75, -1.1), Vector2(-0.75, -1.1)]

var _client: RCClient
var _look_in := 0.0
var _next := 0
var _seen := {} # number -> [seconds left, where]
var _back := Control.new() # what's under the map and never moves
var _lines := Control.new() # what's over it: only how much you're looking at ever changes
var _dots := Control.new() # everyone
var _fov := 0.0
var _way := Transform2D() # from the rim to the picture
var _marks: Array[Array] = [] # [where on the screen, which way it points or NAN, how big, colour, kind of weapon or YOU] each
var _ways := PackedVector2Array() # round the rim
var _slices := PackedInt32Array() # the triangles that make the map up

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	process_priority = 80 # after the robots and the camera have moved
	for i in ROUND_STEPS:
		_ways.append(Vector2.UP.rotated(i * TAU / ROUND_STEPS))
		if i > 1:
			_slices.append_array([0, i - 1, i])
	for layer: Control in [_back, _lines, _dots]:
		layer.set_anchors_preset(PRESET_FULL_RECT)
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(layer)
	_back.show_behind_parent = true
	_back.draw.connect(_draw_back)
	_lines.draw.connect(_draw_lines)
	_dots.draw.connect(_draw_dots)

const PLACE_EVERY := 1.0 / 90.0 # seconds between moving what's on it
var _place_in := 0.0

func _process(delta: float) -> void:
	visible = _client.arena != null and not _client.over
	if not visible:
		return
	for number: int in _seen.keys():
		_seen[number][0] -= delta
		if _seen[number][0] <= 0.0 or not _client.is_alive(number):
			_seen.erase(number)
	var all := _client.everyone()
	for who in all:
		if _client.spotted.has(who[0]) or _client.watching:
			_seen[who[0]] = [REMEMBER, who[2].middle()]
	_place_in -= delta
	var camera := get_viewport().get_camera_3d()
	if camera and _place_in <= 0.0:
		_place_in = maxf(_place_in + PLACE_EVERY, 0.0)
		_place(camera, all)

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

## How clearly an enemy shows, 0 to 1: it fades once they're out of sight.
func seen(number: int) -> float:
	return clampf(_seen[number][0] / (REMEMBER * 0.5), 0.0, 1.0) if _seen.has(number) else 0.0

## Where an enemy was when last seen.
func last_place(number: int) -> Vector3:
	return _seen[number][1]

func _middle() -> Vector2:
	return size - Vector2.ONE * (ROUND + 20.0) * size.y / 1080.0

# Works out where everything on it goes.
func _place(camera: Camera3D, all: Array[Array]) -> void:
	var s := size.y / 1080.0
	var middle := _middle()
	var far := ROUND * s
	var right := camera.global_basis.x
	var ahead := Vector3.UP.cross(right)
	var me := _client.beside()
	var here := me.middle() if me else camera.global_position
	var on_map := here - _client.arena.position
	var wide := MAP * 2.0 * RCRiver.bigger()
	var across := RANGE / wide
	_way = Transform2D(Vector2(right.x, right.z) * across, Vector2(ahead.x, ahead.z) * -across, Vector2(on_map.x, on_map.z) / wide + Vector2(0.5, 0.5))
	_marks.clear()
	for who in all:
		var ours: bool = who[1] == _client.team
		if who[2] == me or not ours and not _seen.has(who[0]):
			continue
		var robot: RCRobot = who[2]
		var where: Vector3 = robot.middle() if ours else _seen[who[0]][1]
		var off := where - here
		var at := Vector2(off.dot(right), -off.dot(ahead)) / RANGE
		var past := at.length() > 0.94
		at = middle + at.limit_length(0.94) * far
		var color := RCMatchHud.OURS if ours else RCMatchHud.THEIRS
		if past: # beyond the rim
			_marks.append([at, NAN, 7.0 * s, Color(color, 0.75 if ours else 0.75 * seen(who[0])), _client.weapon_of(who[0])])
		else:
			_marks.append([at, _heading(robot, right, ahead) if ours else NAN, 8.5 * s, color if ours else Color(color, seen(who[0])), _client.weapon_of(who[0])])
	if me:
		_marks.append([middle, _heading(me, right, ahead), 9.0 * s, Color.WHITE, YOU])
	queue_redraw()
	_dots.queue_redraw()
	if camera.fov != _fov:
		_fov = camera.fov
		_lines.queue_redraw()

func _draw_back() -> void:
	var s := size.y / 1080.0
	_back.draw_circle(_middle(), (ROUND + 11.0) * s, Color(RCUi.RECESS, 0.75), true, -1.0, true)

# The map, turned. Its triangles are ready made, which draw_colored_polygon would work out again every time.
func _draw() -> void:
	if not _fov: # there's been no camera to look through yet
		return
	var points := Transform2D(0.0, Vector2.ONE * ROUND * size.y / 1080.0, 0.0, _middle()) * _ways
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _slices, points, [Color(0.80, 0.86, 0.92, 0.92)], _way * _ways, [], [], PICTURE.get_rid())

func _draw_lines() -> void:
	var s := size.y / 1080.0
	var middle := _middle()
	var far := ROUND * s
	var half := deg_to_rad(_fov * 0.8)
	for side: float in [-1.0, 1.0]: # how much of it you're looking at
		_lines.draw_line(middle, middle + Vector2.UP.rotated(half * side) * far, Color(1, 1, 1, 0.22), 1.5 * s, true)
	_lines.draw_arc(middle, far / 2.0, 0, TAU, 48, Color(1, 1, 1, 0.12), 1.0 * s, true)
	# Its rim: a ring of the same metal as everything else, lit from above.
	_lines.draw_arc(middle, far + 5.0 * s, 0, TAU, 96, RCUi.FRAME.lightened(0.09), 9.0 * s, true)
	_lines.draw_arc(middle, far + 0.5 * s, 0, TAU, 96, Color(0, 0, 0, 0.8), 2.0 * s, true)
	_lines.draw_arc(middle, far + 10.0 * s, 0, TAU, 96, RCUi.EDGE, 2.0 * s, true)
	_lines.draw_arc(middle, far + 8.0 * s, PI * 1.15, PI * 1.85, 48, Color(1, 1, 1, 0.16), 1.5 * s, true)
	for i in 4:
		RCUi.bolt(_lines, middle + Vector2.from_angle(PI / 4.0 + i * PI / 2.0) * (far + 5.0 * s), 3.0 * s)

func _draw_dots() -> void:
	for mark in _marks:
		if mark[4] == YOU:
			pointer(_dots, mark[0], mark[1], mark[2], mark[3])
		else:
			icon(_dots, mark[0], mark[2], mark[3], mark[4], mark[1])

## You, pointing where you're facing.
static func pointer(on: CanvasItem, at: Vector2, way: float, big: float, color: Color) -> void:
	for layer: Array in [[1.4, Color(0, 0, 0, 0.6)], [1.0, color]]:
		on.draw_colored_polygon(Transform2D(way, Vector2.ONE * big * layer[0], 0.0, at) * POINTER, layer[1])

## Someone else: their kind of weapon, on something dark so it shows up on any ground. The point's on the side they're facing, unless that's NAN.
static func icon(on: CanvasItem, at: Vector2, big: float, color: Color, weapon: int, way := NAN) -> void:
	if not is_nan(way):
		on.draw_colored_polygon(Transform2D(way, Vector2.ONE * big, 0.0, at) * NIB, color)
	on.draw_circle(at, big * 1.35, Color(RCUi.RECESS, 0.8 * color.a), true, -1.0, true)
	var picture: Texture2D = RCMatchHud.CLASSES.get(weapon)
	if picture:
		on.draw_texture_rect(picture, Rect2(at - Vector2.ONE * big, Vector2.ONE * big * 2.0), false, color)
	else: # it has no weapon left to say
		on.draw_circle(at, big * 0.6, color, true, -1.0, true)

static func _heading(robot: RCRobot, right: Vector3, ahead: Vector3) -> float:
	var way := robot.at.basis.z
	return atan2(way.dot(right), way.dot(ahead))
