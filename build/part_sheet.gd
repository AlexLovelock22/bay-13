class_name RCPartSheet
extends Control
## The part being looked at, down the right of the inventory: turning on its stand, and under that its tier and name, whether you can use it, what it's for,
## and how much of everything it has.

const WIDE := 520.0
const EDGE := 36.0
const LONG := 432.0 # how wide what's written is
const QUIET := Color("a4adb4")
const LAMP := Color("ffc872")
const MOST := [3933.0, 60.0, 60.0] # what fills the lines for health, weight and CPU

var _view := RCTurntable.new()
var _about := RCUi.text(18, Color("b4bdc3"))
var _kind := 0
var _amounts := [0.0, 0.0, 0.0]
var _to := [0.0, 0.0, 0.0]
var _says := "" # whether they can use it
var _more := ""
var _icon := ""
var _since := 9.0
var _drawn := []

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_view.bare = true
	_view.size = Vector2(RCTurntable.SHAPE) * 1.12
	_view.position = Vector2((WIDE - _view.size.x) / 2.0 - 4.0, 92)
	add_child(_view)
	_about.position = Vector2(EDGE, 650)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING # or words jump lines as they're written
	add_child(_about)

## `says` is whether it can be used and `more` a quieter word after that. With an icon, it's something to do about it.
func show_part(kind: int, about: String, says: String, more := "", icon := "") -> void:
	_kind = kind
	_says = says
	_more = more
	_icon = icon
	_since = 0.0
	_to = [RCTiers.health(kind), RCTiers.mass(kind), RCTiers.cpu(kind)]
	_view.tint = RCTiers.colour(RCTiers.tier_of(kind))
	_view.show_part(kind, true)
	_about.text = about
	var small := 18
	while small > 13 and RCUi.font(500).get_multiline_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, LONG, small).y > 176.0:
		small -= 1
	_about.add_theme_font_size_override("font_size", small)
	_about.size = Vector2(LONG, 180)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_since += delta
	_about.visible_ratio = clampf((_since - 0.05) / 0.35, 0.0, 1.0)
	for i in 3:
		_amounts[i] = lerpf(_amounts[i], _to[i], 1.0 - exp(-13.0 * delta)) if absf(_amounts[i] - _to[i]) > 0.3 else _to[i]
	var looks := [_kind, _says, _more, minf(_since, 0.4), size, RCGamepad.used, RCKeys.version] + _amounts
	if looks != _drawn:
		_drawn = looks
		queue_redraw()

func _draw() -> void:
	draw_back(self)
	draw_name(self, _kind, 543.0, _since)
	var color := RCTiers.colour(RCTiers.tier_of(_kind))
	var x := EDGE
	if _icon:
		RCIcons.draw(self, _icon, Vector2(x + 12, 625), 24.0, LAMP)
		x += 34.0
	var size_ := 21
	while size_ > 14 and x + RCUi.font(600).get_string_size(_says, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x > EDGE + LONG:
		size_ -= 1
	draw_string(RCUi.font(600), Vector2(x, 632), _says, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, LAMP if _icon else Color.WHITE)
	if _more:
		x += RCUi.font(600).get_string_size(_says, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x + 16.0
		draw_string(RCUi.font(500), Vector2(x, 632), _more, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, QUIET)
	for i in 3:
		var y := 858.0 + 38.0 * i
		RCIcons.draw(self, ["health", "weight", "cpu"][i], Vector2(EDGE + 12, y), 24.0, QUIET)
		blocks(self, Rect2(EDGE + 40, y - 5, LONG - 134, 10), 19.0, clampf(pow(_amounts[i] / MOST[i], 0.6 if i == 0 else 1.0), 0.02, 1.0), [Color("8fdcff"), Color("e3e7ea"), LAMP][i])
		draw_string(RCUi.font(600), Vector2(EDGE, y + 8), RCCoin.spaced(roundi(_amounts[i])) + (" kg" if i == 1 else ""), HORIZONTAL_ALIGNMENT_RIGHT, LONG, 21, Color.WHITE)
	RCIcons.draw(self, "win", Vector2(EDGE + 12, 972), 24.0, QUIET)
	draw_string(RCUi.font(500), Vector2(EDGE + 40, 979), "Robo ranking", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, QUIET)
	draw_string(RCUi.font(600), Vector2(EDGE, 980), "+" + RCTiers.says_rank(RCTiers.rank(_kind)), HORIZONTAL_ALIGNMENT_RIGHT, LONG, 21, color)
	if not RCGamepad.used: # a controller has its own row of them here
		draw_way_back(self, "inventory", "Back to building")

# --- For the Forge's as well (build/forge.gd) ---

## It's dark behind it, and fades out towards the lockers.
static func draw_back(on: Control) -> void:
	var dark := Color("0e1113")
	var tall := on.size.y
	for part: Array in [[0.0, 156.0, 0.0, 0.85], [156.0, WIDE, 0.85, 0.96]]:
		on.draw_polygon(PackedVector2Array([Vector2(part[0], 0), Vector2(part[1], 0), Vector2(part[1], tall), Vector2(part[0], tall)]), PackedColorArray([Color(dark, part[2]), Color(dark, part[3]), Color(dark, part[3]), Color(dark, part[2])]))

## Its tier and what it's called, this far down. They slide in for this long after it's been picked.
static func draw_name(on: Control, kind: int, y: float, since: float) -> void:
	var tier := RCTiers.tier_of(kind)
	var late := pow(1.0 - minf(since / 0.3, 1.0), 3.0)
	on.draw_set_transform(Vector2(-26.0 * late, 0))
	on.draw_colored_polygon(RCUi.cut(Rect2(EDGE, y, 58, 50), 9.0), Color(RCTiers.colour(tier), 1.0 - late))
	on.draw_string(RCUi.font(750), Vector2(EDGE, y + 37), str(tier), HORIZONTAL_ALIGNMENT_CENTER, 58, 34, Color(RCUi.INK, 1.0 - late))
	var named: String = RCGrid.NAMES[RCTiers.part_of(kind)]
	var big := 50
	while big > 24 and RCUi.font(600).get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > LONG - 78.0:
		big -= 2
	on.draw_string(RCUi.font(600), Vector2(EDGE + 78, y + 25 + big * 0.35), named, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(1, 1, 1, 1.0 - late))
	on.draw_set_transform(Vector2.ZERO)

## In the corner: the key that leaves, and where to.
static func draw_way_back(on: Control, does: String, says: String) -> void:
	var key := RCKeys.badge(does)
	var from := EDGE + LONG - RCUi.font(500).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	RCUi.key_cap(on, key, Vector2(from - RCUi.cap_width(key) - 10.0, on.size.y - 32), Color(QUIET, 0.8))
	on.draw_string(RCUi.font(500), Vector2(EDGE, on.size.y - 26), says, HORIZONTAL_ALIGNMENT_RIGHT, LONG, 16, Color(QUIET, 0.8))

## A line of blocks, this full. What comes on top of that is in another colour.
static func blocks(on: CanvasItem, room: Rect2, each: float, full: float, color: Color, more := 0.0, and_color := Color.WHITE) -> void:
	var count := floori((room.size.x + 3.0) / each)
	for i in count:
		var box := Rect2(room.position + Vector2(i * each, 0), Vector2(each - 3.0, room.size.y))
		on.draw_rect(box, Color(1, 1, 1, 0.11))
		var from := 0.0
		for part: Array in [[full, color], [minf(full + more, 1.0), and_color]]:
			var to := clampf(part[0] * count - i, 0.0, 1.0)
			if to > from:
				on.draw_rect(Rect2(box.position + Vector2(box.size.x * from, 0), Vector2(box.size.x * (to - from), box.size.y)), part[1])
				from = to
