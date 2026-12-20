class_name RCMatchHud
extends Control
## The match on screen: the score and the time left along the top, both sides' players in the top corners, all their scores while Tab is held, and the result when a
## round ends. Your own side is always blue and on the left.

const OURS := Color(0.45, 0.75, 1.0)
const THEIRS := Color(1.0, 0.42, 0.35)
const DRAW := Color(0.9, 0.92, 0.95)
const WIDE := 480.0 # each half of the scoreboard
const LIST := Rect2(14, 14, 320, 34) # each side's list: how far in and down, how wide, and how tall its heading is
const ROW := 30.0
## What each player brought, by the kind of weapon on their robot.
const CLASSES := {
	RCGrid.Part.LASER: preload("res://icons/smg.svg"), RCGrid.Part.PLASMA: preload("res://icons/plasma.svg"),
	RCGrid.Part.RAIL: preload("res://icons/rail.svg"), RCGrid.Part.NANO: preload("res://icons/nano.svg"),
}

var _client: RCClient
var _size := 1.0 # everything's the same share of the screen at any resolution

func _init(client: RCClient) -> void:
	_client = client
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()
	_client.feed.offset_top = list_bottom() + 10.0 # who destroyed whom goes under the enemies' list
	_client.feed.offset_bottom = _client.feed.offset_top

## Where the lists in the corners end, in pixels.
func list_bottom() -> float:
	return (LIST.position.y + LIST.size.y + ROW * RCServer.TEAM + 6.0) * size.y / 1080.0 if _client.limit else 0.0

func _draw() -> void:
	if not _client.limit:
		return
	_size = size.y / 1080.0
	draw_set_transform(Vector2(size.x / 2.0, 0), 0.0, Vector2.ONE * _size)
	var ours := _client.score[_client.team]
	var theirs := _client.score[1 - _client.team]
	_draw_top(ours, theirs)
	_draw_lists()
	if _client.over:
		var won := ours > theirs
		_write("VICTORY" if won else "DEFEAT", Vector2(0, 235), 84, OURS if won else THEIRS)
		_write("%d - %d      Next round in %d" % [ours, theirs, ceili(_client.left)], Vector2(0, 290), 26, DRAW)
	if _client.over or Input.is_physical_key_pressed(KEY_TAB):
		_draw_table(330.0)

func _draw_top(ours: int, theirs: int) -> void:
	_back(Rect2(-190, 14, 380, 62), 0.62)
	for side: Array in [[ours, -1, OURS], [theirs, 1, THEIRS]]:
		_write(str(side[0]), Vector2(side[1] * 125, 57), 38, side[2])
		# How near each is to winning.
		var reach := 182.0 * minf(side[0] / float(_client.limit), 1.0)
		draw_rect(Rect2(-188 if side[1] < 0 else 188 - reach, 70, reach, 4), side[2])
	if _client.over:
		_write("OVER", Vector2(0, 52), 24, DRAW)
	elif _client.left <= 0.0:
		_write("NEXT KILL WINS", Vector2(0, 50), 17, Color(1.0, 0.8, 0.35))
	else:
		_write("%d:%02d" % [ceili(_client.left) / 60, ceili(_client.left) % 60], Vector2(0, 46), 26, Color(1.0, 0.8, 0.35) if _client.left < 60.0 else DRAW)
		_write("first to %d" % _client.limit, Vector2(0, 65), 13, Color(DRAW, 0.65))

## Who's on each side, best first: their weapon, their name and their kills. Faded while they're destroyed.
func _draw_lists() -> void:
	var rows := _client.standings()
	for side in 2:
		var left := -size.x / 2.0 / _size + LIST.position.x if side == 0 else size.x / 2.0 / _size - LIST.position.x - LIST.size.x
		var color := OURS if side == 0 else THEIRS
		var team := _client.team if side == 0 else 1 - _client.team
		var mates := rows.filter(func(row: Array) -> bool: return row[2] == team)
		var y := LIST.position.y
		_back(Rect2(left, y, LIST.size.x, LIST.size.y + ROW * RCServer.TEAM + 6.0), 0.55)
		draw_rect(Rect2(left, y, LIST.size.x, 3), color)
		y += 24.0
		_write("YOUR TEAM" if side == 0 else "ENEMIES", Vector2(left + 12, y), 15, color, HORIZONTAL_ALIGNMENT_LEFT)
		_write("KILLS", Vector2(left + LIST.size.x - 32, y), 13, Color(DRAW, 0.6))
		for row: Array in mates:
			y += ROW
			if _client.is_me(row[0]):
				draw_rect(Rect2(left + 4, y - 20, LIST.size.x - 8, ROW - 2), Color(color, 0.22))
			var seen := 1.0 if _client.is_alive(row[0]) else 0.4
			var icon: Texture2D = CLASSES.get(_client.weapon_of(row[0]))
			if icon:
				draw_texture_rect(icon, Rect2(left + 12, y - 17, 22, 22), false, Color(color.lightened(0.35), seen))
			_write(_fitted(row[1], 18, LIST.size.x - 114), Vector2(left + 46, y), 18, Color(1, 1, 1, seen), HORIZONTAL_ALIGNMENT_LEFT)
			_write(str(row[3]), Vector2(left + LIST.size.x - 32, y), 19, Color(1, 1, 1, seen))

# Cut short if it's too wide.
func _fitted(text: String, big: int, wide: float) -> String:
	var font := get_theme_default_font()
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x <= wide:
		return text
	while text and font.get_string_size(text + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > wide:
		text = text.left(-1)
	return text + "..."

func _draw_table(top: float) -> void:
	var rows := _client.standings()
	for side in 2:
		var left := -WIDE - 8.0 if side == 0 else 8.0
		var color := OURS if side == 0 else THEIRS
		var team := _client.team if side == 0 else 1 - _client.team
		var mates := rows.filter(func(row: Array) -> bool: return row[2] == team)
		_back(Rect2(left, top, WIDE, 52.0 + 34.0 * maxi(mates.size(), 6)), 0.78)
		draw_rect(Rect2(left, top, WIDE, 3), color)
		var y := top + 30.0
		_write("YOUR TEAM" if side == 0 else "ENEMIES", Vector2(left + 16, y), 17, color, HORIZONTAL_ALIGNMENT_LEFT)
		for column: Array in [["Kills", 270], ["Deaths", 345], ["Healed", 430]]:
			_write(column[0], Vector2(left + column[1], y), 14, Color(DRAW, 0.6))
		for row: Array in mates:
			y += 34.0
			if _client.is_me(row[0]):
				draw_rect(Rect2(left + 6, y - 23, WIDE - 12, 32), Color(color, 0.22))
			_write(row[1], Vector2(left + 16, y), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
			_write(str(row[3]), Vector2(left + 270, y), 19, Color.WHITE)
			_write(str(row[4]), Vector2(left + 345, y), 19, Color.WHITE)
			_write(str(row[5]) if row[5] else "-", Vector2(left + 430, y), 19, Color.WHITE)

func _back(box: Rect2, dark: float) -> void:
	draw_rect(box, Color(0.03, 0.045, 0.075, dark))

func _write(text: String, at: Vector2, big: int, color: Color, side := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := get_theme_default_font()
	if side == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x / 2.0
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color(0, 0, 0, 0.55))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, color)
