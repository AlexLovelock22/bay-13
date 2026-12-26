class_name RCHitMarks
extends Control
## Red marks round the crosshair, on the side each shot that hurt you came from. They stay on whoever it was as you turn.

const FAR := 168.0 # from the crosshair, on a screen 1080 tall
const WIDE := deg_to_rad(30.0)
const STAY := 1.6 # seconds

var _client: RCClient
var _marks: Array[Dictionary] = [] # who, where they were last, how long it has left and how hard it was

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	client.hurt.connect(_on_hurt)
	client.destroyed.connect(func(number: int, _by: int) -> void:
		if client.is_me(number):
			_marks.clear()
			queue_redraw())

func _on_hurt(share: float, from: RCRobot) -> void:
	if not from:
		return
	for mark in _marks:
		if is_same(mark.who, from):
			mark.left = STAY
			mark.hard = minf(mark.hard + share * 12.0, 1.0)
			return
	_marks.append({ who = from, where = from.middle(), left = STAY, hard = clampf(0.35 + share * 12.0, 0.0, 1.0) })

func _process(delta: float) -> void:
	if _marks.is_empty():
		return
	for mark in _marks:
		mark.left -= delta
		if is_instance_valid(mark.who) and mark.who.alive:
			mark.where = mark.who.middle()
	_marks = _marks.filter(func(mark: Dictionary) -> bool: return mark.left > 0.0)
	queue_redraw() # once more when the last has gone, to clear it

func _draw() -> void:
	if _client.watching or not _client.mine or not _client.mine.robot:
		return
	var s := size.y / 1080.0
	for mark in _marks:
		var turn := bearing(get_viewport().get_camera_3d(), _client.mine.robot.middle(), mark.where)
		var seen := clampf(mark.left / STAY * 1.6, 0.0, 1.0)
		var thick: float = lerpf(9.0, 20.0, mark.hard) * s
		for layer: Array in [[1.5, 0.25], [1.0, 0.95]]: # a soft dark edge, then the mark
			_arrow(turn, FAR * s, thick * layer[0], WIDE * (1.0 if layer[0] == 1.0 else 1.08), Color(RCUi.RED if layer[0] == 1.0 else Color.BLACK, layer[1] * seen))

# A crescent, thickest in the middle.
func _arrow(turn: float, far: float, thick: float, wide: float, color: Color) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 13:
		var along := i / 12.0 * 2.0 - 1.0
		var way := Vector2.UP.rotated(turn + along * wide)
		var half := thick * maxf(1.0 - along * along, 0.04) / 2.0
		outer.append(size / 2.0 + way * (far + half * 1.4))
		inner.append(size / 2.0 + way * (far - half * 0.6))
	inner.reverse()
	draw_colored_polygon(outer + inner, color)

## Which way something is from here as the camera sees it: 0 is ahead, and clockwise is to the right.
static func bearing(camera: Camera3D, here: Vector3, there: Vector3) -> float:
	var right := camera.global_basis.x
	var ahead := Vector3.UP.cross(right)
	var way := there - here
	return atan2(way.dot(right), way.dot(ahead))
