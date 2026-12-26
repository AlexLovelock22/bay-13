class_name RCTags
extends Control
## The small tag over each robot: its kind of weapon, its name and how whole it is. Your own team always have theirs. Enemies
## only do while they're spotted, by looking at them and pressing Q or by hitting them, and then they show through walls too.
## Someone who's only watching (net/spectator.gd) sees everyone's.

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
var _tags := {} # number -> its Tag
var _closing: Array[Array] = [] # the marks closing in now: [where, how far out, how solid] each

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	process_priority = 80 # after the robots and the camera have moved

func _process(delta: float) -> void:
	visible = _client.arena != null and not _client.over
	for number: int in _new.keys():
		if not _client.spotted.has(number):
			_new.erase(number)
	for number: int in _client.spotted:
		_new[number] = _new.get(number, -delta) + delta
	var all := _client.everyone()
	for who in all:
		var whole: float = who[2].wholeness()
		_was[who[0]] = maxf(move_toward(_was.get(who[0], whole), whole, delta * 0.5), whole)
		var solid := HIDDEN if _blocked.has(who[0]) else 1.0
		_solid[who[0]] = move_toward(_solid.get(who[0], solid), solid, delta * 4.0)
	_place(all)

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

# Puts everyone's tag where it goes. Only what a tag says is ever drawn again: moving it costs next to nothing.
func _place(all: Array[Array]) -> void:
	var camera := get_viewport().get_camera_3d()
	var tags: Array[Array] = [] # how far off, who, and whether they're ours
	var here := {}
	if camera and visible:
		for who in all:
			var number: int = who[0]
			here[number] = true
			if who[2] != _client.beside() and (who[1] == _client.team or _client.spotted.has(number) or _client.watching) and not camera.is_position_behind(who[2].label_place()):
				tags.append([camera.global_position.distance_to(who[2].middle()), who, who[1] == _client.team])
	tags.sort_custom(func(a: Array, b: Array) -> bool: return a[2] and not b[2] if a[2] != b[2] else a[0] > b[0]) # enemies on top, and nearer ones
	for number: int in _tags.keys():
		if here.has(number):
			_tags[number].hide()
		else:
			_tags[number].free()
			_tags.erase(number)
	var had := not _closing.is_empty()
	_closing.clear()
	for i in tags.size():
		var number: int = tags[i][1][0]
		if not _tags.has(number):
			_tags[number] = Tag.new()
			add_child(_tags[number])
		var tag: Tag = _tags[number]
		if tag.get_index() != i:
			move_child(tag, i)
		_place_tag(tag, camera, number, tags[i][2], tags[i][1][2], tags[i][0])
	if had or _closing:
		queue_redraw()

func _place_tag(tag: Tag, camera: Camera3D, number: int, ours: bool, robot: RCRobot, away: float) -> void:
	var s := size.y / 1080.0
	var looks := away * tan(deg_to_rad(camera.fov) / 2.0) / 0.7 # how far off it looks: nearer through sights
	var seen: float = _solid.get(number, 1.0)
	if ours:
		seen *= 0.85
	else:
		seen *= lerpf(0.25, 1.0, clampf(_client.spotted.get(number, LAST) / LAST if not _client.watching else 1.0, 0.0, 1.0))
		var age: float = _new.get(number, POP)
		if age < POP:
			_close_in(camera, robot, age / POP, s)
	tag.show()
	tag.position = camera.unproject_position(robot.label_place())
	tag.scale = Vector2.ONE * s * lerpf(1.0, SMALL, smoothstep(FAR.x, FAR.y, looks))
	tag.self_modulate.a = seen
	var whole := robot.wholeness()
	tag.say(RCMatchHud.OURS if ours else RCMatchHud.THEIRS, RCMatchHud.CLASSES.get(_client.weapon_of(number)), _client.called(number),
		whole, _was.get(number, whole), snappedf(1.0 - smoothstep(MATES.x, MATES.y, looks), 0.02) if ours else 1.0)

# Four corners closing in on one that's just been spotted.
func _close_in(camera: Camera3D, robot: RCRobot, share: float, s: float) -> void:
	if camera.is_position_behind(robot.middle()):
		return
	var round_ := robot.extent / maxf(camera.global_position.distance_to(robot.middle()), 1.0) / tan(deg_to_rad(camera.fov) / 2.0) * size.y / 2.0
	_closing.append([camera.unproject_position(robot.middle()), clampf(round_, 14.0 * s, 260.0 * s) * lerpf(1.7, 0.8, 1.0 - pow(1.0 - share, 3.0)), 1.0 - share * share])

func _draw() -> void:
	var s := size.y / 1080.0
	for marks in _closing:
		var long := maxf(marks[1] * 0.3, 6.0 * s)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var at: Vector2 = marks[0] + corner * marks[1]
			draw_polyline(PackedVector2Array([at - Vector2(corner.x * long, 0), at, at - Vector2(0, corner.y * long)]), Color(1, 1, 1, marks[2]), 2.0 * s, true)

## One of them, drawn round where it points.
class Tag extends Node2D:
	var _color: Color
	var _icon: Texture2D
	var _called := ""
	var _whole := -1.0
	var _was := -1.0
	var _named := 0.0 # how solid its name is

	func say(color: Color, icon: Texture2D, called: String, whole: float, was: float, named: float) -> void:
		if color == _color and icon == _icon and called == _called and whole == _whole and was == _was and named == _named:
			return
		_color = color
		_icon = icon
		_called = called
		_whole = whole
		_was = was
		_named = named
		queue_redraw()

	func _draw() -> void:
		var left := -(ICON + GAP + BAR.x) / 2.0 # the name can be longer without moving the rest
		if _icon:
			var box := Rect2(left, -ICON, ICON, ICON)
			draw_texture_rect(_icon, box.grow(1.5), false, Color(0, 0, 0, 0.55))
			draw_texture_rect(_icon, box, false, _color.lightened(0.25))
		left += ICON + GAP
		var bar := Rect2(left, -BAR.y, BAR.x, BAR.y)
		_slab(bar.grow(1.5), 0.0, 1.0, Color(0.02, 0.025, 0.03, 0.72))
		_slab(bar, _whole, _was, Color(1, 1, 1, 0.9))
		_slab(bar, 0.0, maxf(_whole, 0.03), _color)
		if _named > 0.01:
			var called := RCMatchHud.fitted(_called, NAME, NAME_WIDE)
			var at := Vector2(left, -BAR.y - 5.0)
			draw_string_outline(RCUi.font(), at, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME, 5, Color(0.02, 0.025, 0.03, 0.8 * _named))
			draw_string(RCUi.font(), at, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME, Color(_color.lightened(0.8), _named))

	# Part of a bar, with slanted ends.
	func _slab(box: Rect2, from: float, to: float, color: Color) -> void:
		if to - from < 0.005:
			return
		var lean := box.size.y * 0.5
		var a := box.position + Vector2(from * box.size.x, 0)
		var b := box.position + Vector2(to * box.size.x, 0)
		var down := Vector2(-lean, box.size.y)
		draw_colored_polygon(PackedVector2Array([a + Vector2(lean, 0), b + Vector2(lean, 0), b + down + Vector2(lean, 0), a + down + Vector2(lean, 0)]), color)
