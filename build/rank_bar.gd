class_name RCRankBar
extends Control
## The line along the bottom while building: how far through its tier the robot is. The tier it's in takes up most of the line, so that
## a gun moves it a good way, and the others share the rest. What a part has just added lights up at once, and the line slides up to it.

signal climbed(tier: int) ## They've built their way into it, and the line has just got there.

const TALL := 26.0
const MOST := 0.7 # how much of the line the robot's own tier takes up
const LEAN := 8.0
const DARK := Color(0.10, 0.12, 0.14, 0.94)
const FLASH := 0.9 # seconds
const ADDED := 1.6 # seconds the last change is written up for

var _ranking := 0 # in tenths, as in RCTiers
var _held := 0 # what the part they're holding would add
var _to := 0.0 # places along the line: whole tiers done, and how much of the next
var _at := 0.0
var _wide: Array[float] = [] # each tier's share of the line
var _tier := 1 # the one the line has got to
var _quiet := true # it's only catching up with a robot that was built already
var _change := 0
var _change_left := 0.0
var _flash := 0.0

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.y = TALL
	for i in RCTiers.COUNT:
		_wide.append(_share(i))

## Another robot, or they've just come in. The line runs up from nothing, without making a fuss about it.
func start_over() -> void:
	_quiet = true
	_at = 0.0
	_tier = 1
	_change_left = 0.0
	_flash = 0.0
	for i in _wide.size():
		_wide[i] = _share(i)
	queue_redraw()

func show_rank(ranking: int, held: int) -> void:
	if ranking == _ranking and held == _held:
		return
	if ranking != _ranking and not _quiet:
		_change = ranking - _ranking + (_change if _change_left > ADDED * 0.5 else 0) # several put on quickly count as one
		_change_left = ADDED
	_ranking = ranking
	_held = held
	_to = place_of(ranking)
	queue_redraw()

static func _starts(tier: int) -> int:
	return RCTiers.MARKS[tier - 2] * 10 if tier > 1 else 0

## The last tier has no end, so its share of the line is filled by about as much as a whole robot can come to.
static func _ends(tier: int) -> int:
	return RCTiers.MARKS[tier - 1] * 10 if tier < RCTiers.COUNT else _starts(tier) * RCTiers.RANK_STEP

static func place_of(ranking: int) -> float:
	var tier := RCTiers.of_rank(ranking)
	return tier - 1 + minf(inverse_lerp(_starts(tier), _ends(tier), ranking), 1.0)

func _share(i: int) -> float:
	return MOST if i == _tier - 1 else (1.0 - MOST) / (RCTiers.COUNT - 1)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var moving := _change_left > 0.0 or _flash > 0.0
	_change_left = maxf(_change_left - delta, 0.0)
	_flash = maxf(_flash - delta / FLASH, 0.0)
	if _at != _to:
		moving = true
		_at = lerpf(_at, _to, 1.0 - exp(-5.0 * delta))
		if absf(_at - _to) < 0.0004:
			_at = _to
		var tier := clampi(floori(_at) + 1, 1, RCTiers.COUNT)
		if tier != _tier:
			if tier > _tier and not _quiet:
				_flash = 1.0
				climbed.emit(tier)
			_tier = tier
	if absf(_at - _to) < 0.01:
		_quiet = false
	for i in _wide.size():
		var share := _share(i)
		if _wide[i] != share:
			moving = true
			_wide[i] = lerpf(_wide[i], share, 1.0 - exp(-7.0 * delta))
			if absf(_wide[i] - share) < 0.0003:
				_wide[i] = share
	if moving:
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, size.x, TALL), Color(RCUi.FRAME, 0.94))
	var x := 0.0
	var after := place_of(_ranking + _held)
	for i in _wide.size():
		var wide := size.x * _wide[i]
		var color := RCTiers.colour(i + 1)
		var mine := i == _tier - 1
		_slab(x, wide, 0.0, 1.0, DARK)
		if _held:
			_slab(x, wide, _to - i, after - i, Color(color, 0.22))
		_slab(x, wide, 0.0, _at - i, color.darkened(0.25 if mine else 0.45).lerp(Color.WHITE, _flash * 0.6 if mine else 0.0))
		if _to > _at: # just added, or just taken off
			_slab(x, wide, _at - i, _to - i, color.lightened(0.3))
		elif _to < _at:
			_slab(x, wide, _to - i, _at - i, RCUi.RED)
		var y := TALL - 7.0
		RCUi.say(self, "T%d" % (i + 1), Vector2(x + 18, y), 17, Color.WHITE if mine else color.lerp(Color.WHITE, 0.25) if i < _tier else Color(color, 0.75), HORIZONTAL_ALIGNMENT_LEFT, 700)
		if mine:
			var says := RCTiers.says_far(_ranking, _tier) # it can be past the end for a moment, until the line gets there
			RCUi.say(self, says, Vector2(x + 52, y), 16, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 700)
			if _change_left > 0.0:
				_write_change(x, wide, x + 52 + RCUi.font(700).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 16.0, y)
		x += wide

## Just past the end of the line, or before it if there's no room there.
func _write_change(x: float, wide: float, clear: float, y: float) -> void:
	var text := ("+" if _change >= 0 else "-") + RCTiers.says_rank(absi(_change))
	var color := Color(Color.WHITE if _change >= 0 else RCUi.RED.lightened(0.35), minf(_change_left / 0.5, 1.0))
	var end := x + wide * clampf(maxf(_at, _to) - (_tier - 1), 0.0, 1.0)
	if end + 90.0 < x + wide:
		RCUi.say(self, text, Vector2(maxf(end + 14.0, clear), y), 17, color, HORIZONTAL_ALIGNMENT_LEFT, 700)
	else:
		RCUi.say(self, text, Vector2(end - 14.0, y), 17, color, HORIZONTAL_ALIGNMENT_RIGHT, 700)

## Part of a tier's piece of the line, from one share of it to another. They all lean the same way.
func _slab(x: float, wide: float, from: float, to: float, color: Color) -> void:
	from = clampf(from, 0.0, 1.0)
	to = clampf(to, 0.0, 1.0)
	var room := wide - 3.0
	if (to - from) * room < 0.3:
		return
	var a := x + from * room
	var b := x + to * room
	draw_colored_polygon(PackedVector2Array([Vector2(a + LEAN, 3), Vector2(b + LEAN, 3), Vector2(b, TALL), Vector2(a, TALL)]), color)
