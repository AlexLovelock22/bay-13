class_name RCTags
extends Control
## The small tag over each robot: its kind of weapon, its name and how whole it is. Your own team always have theirs. Enemies
## only do while they're spotted, by looking at them and pressing Q or by hitting them, and then they show through walls too.

const BAR := Vector2(58, 4)
const ICON := 17.0
const GAP := 5.0
const NAME := 13 # its size
const NAME_WIDE := 110.0
const FAR := Vector2(20, 150) # metres: they get smaller between these
const SMALL := 0.8
const MATES := Vector2(55, 65) # and your team's names fade between these, which leaves the rest
const HIDDEN := 0.7 # how solid it is with something in the way
const LOOK_EVERY := 0.04 # seconds between looking for one robot and the next
const POP := 0.3 # seconds the marks take to close in on one that's just been spotted
const LAST := 3.0 # seconds before it's gone that it starts to fade

var _client: RCClient
var _look_in := 0.0
var _next := 0
var _blocked := {} # number -> true if you can't see it from here
var _solid := {} # number -> how solid it's drawn
var _was := {} # number -> where the pale part of its bar reaches to: what it's just lost
var _new := {} # number -> seconds since it was spotted

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _process(delta: float) -> void:
	visible = _client.arena != null and not _client.over
	for number: int in _new.keys():
		if not _client.spotted.has(number):
			_new.erase(number)
	for number: int in _client.spotted:
		_new[number] = _new.get(number, -delta) + delta
	for who in _client.everyone():
		var whole: float = who[2].wholeness()
		_was[who[0]] = maxf(move_toward(_was.get(who[0], whole), whole, delta * 0.5), whole)
		var solid := HIDDEN if _blocked.has(who[0]) else 1.0
		_solid[who[0]] = move_toward(_solid.get(who[0], solid), solid, delta * 4.0)
	queue_redraw()

# It asks the world's physics, so it's done in its step.
func _physics_process(delta: float) -> void:
	_look_in -= delta
	var camera := get_viewport().get_camera_3d()
	if _look_in > 0.0 or not visible or not camera:
		return
	_look_in = LOOK_EVERY
	var all := _client.everyone()
	if all:
		_next = (_next + 1) % all.size()
		if _client.arena.clear(camera.global_position, all[_next][2].middle()):
			_blocked.erase(all[_next][0])
		else:
			_blocked[all[_next][0]] = true

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var tags: Array[Array] = [] # how far off, who, and whether they're ours
	for who in _client.everyone():
		var number: int = who[0]
		if not _client.is_me(number) and (who[1] == _client.team or _client.spotted.has(number)) and not camera.is_position_behind(who[2].label_place()):
			tags.append([camera.global_position.distance_to(who[2].middle()), who, who[1] == _client.team])
	tags.sort_custom(func(a: Array, b: Array) -> bool: return a[2] and not b[2] if a[2] != b[2] else a[0] > b[0]) # enemies on top, and nearer ones
	for tag in tags:
		_draw_tag(camera, tag[1][0], tag[2], tag[1][2], tag[0])

func _draw_tag(camera: Camera3D, number: int, ours: bool, robot: RCRobot, away: float) -> void:
	var s := size.y / 1080.0
	var looks := away * tan(deg_to_rad(camera.fov) / 2.0) / 0.7 # how far off it looks: nearer through sights
	var big := s * lerpf(1.0, SMALL, smoothstep(FAR.x, FAR.y, looks))
	var seen: float = _solid.get(number, 1.0)
	var color := RCMatchHud.OURS if ours else RCMatchHud.THEIRS
	if ours:
		seen *= 0.85
	else:
		seen *= lerpf(0.25, 1.0, clampf(_client.spotted[number] / LAST, 0.0, 1.0))
		var age: float = _new.get(number, POP)
		if age < POP:
			_draw_marks(camera, robot, age / POP, s)
	draw_set_transform(camera.unproject_position(robot.label_place()), 0.0, Vector2.ONE * big)
	var left := -(ICON + GAP + BAR.x) / 2.0 # the name can be longer without moving the rest
	var icon: Texture2D = RCMatchHud.CLASSES.get(_client.weapon_of(number))
	if icon:
		var box := Rect2(left, -ICON, ICON, ICON)
		draw_texture_rect(icon, box.grow(1.5), false, Color(0, 0, 0, 0.55 * seen))
		draw_texture_rect(icon, box, false, Color(color.lightened(0.25), seen))
	left += ICON + GAP
	var bar := Rect2(left, -BAR.y, BAR.x, BAR.y)
	_slab(bar.grow(1.5), 0.0, 1.0, Color(0.02, 0.025, 0.03, 0.72 * seen))
	var whole := robot.wholeness()
	_slab(bar, whole, _was.get(number, whole), Color(1, 1, 1, 0.9 * seen))
	_slab(bar, 0.0, maxf(whole, 0.03), Color(color, seen))
	var named := seen * (1.0 - smoothstep(MATES.x, MATES.y, looks) if ours else 1.0)
	if named > 0.01:
		var called := RCMatchHud.fitted(_client.called(number), NAME, NAME_WIDE)
		var at := Vector2(left, -BAR.y - 5.0)
		draw_string_outline(RCUi.font(), at, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME, 5, Color(0.02, 0.025, 0.03, 0.8 * named))
		draw_string(RCUi.font(), at, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME, Color(color.lightened(0.8), named))

# Part of a bar, with slanted ends.
func _slab(box: Rect2, from: float, to: float, color: Color) -> void:
	if to - from < 0.005:
		return
	var lean := box.size.y * 0.5
	var a := box.position + Vector2(from * box.size.x, 0)
	var b := box.position + Vector2(to * box.size.x, 0)
	var down := Vector2(-lean, box.size.y)
	draw_colored_polygon(PackedVector2Array([a + Vector2(lean, 0), b + Vector2(lean, 0), b + down + Vector2(lean, 0), a + down + Vector2(lean, 0)]), color)

# Four corners closing in on it.
func _draw_marks(camera: Camera3D, robot: RCRobot, share: float, s: float) -> void:
	if camera.is_position_behind(robot.middle()):
		return
	draw_set_transform(camera.unproject_position(robot.middle()), 0.0, Vector2.ONE)
	var round_ := robot.extent / maxf(camera.global_position.distance_to(robot.middle()), 1.0) / tan(deg_to_rad(camera.fov) / 2.0) * size.y / 2.0
	var far := clampf(round_, 14.0 * s, 260.0 * s) * lerpf(1.7, 0.8, 1.0 - pow(1.0 - share, 3.0))
	var long := maxf(far * 0.3, 6.0 * s)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at := corner * far
		draw_polyline(PackedVector2Array([at - Vector2(corner.x * long, 0), at, at - Vector2(0, corner.y * long)]), Color(1, 1, 1, 1.0 - share * share), 2.0 * s, true)
