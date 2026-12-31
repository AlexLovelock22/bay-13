class_name RCLocker
extends RCPartTile
## One tier of a part in the inventory or the Forge (build/lockers.gd): a locker with the part in it, leaning as BATTLE and Build do, with its tier's colour along its
## foot. The shutter stays half down on what you can't use yet.

const CUT := 26.0 # how much further along its foot is than its top
const HELD := Color("ffc872")

var first := false ## At the start of its row, where its side's upright.

func _init(of: int, icon_: Texture2D) -> void:
	super(of, icon_)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND

## Its sides, this far down it.
func _from(y: float) -> float:
	return 0.0 if first else CUT * y / size.y

func _to(y: float) -> float:
	return size.x - CUT + CUT * y / size.y

func _band(top: float, bottom: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(_from(top), top), Vector2(_to(top), top), Vector2(_to(bottom), bottom), Vector2(_from(bottom), bottom)])

func _has_point(at: Vector2) -> bool:
	return at.y >= 0.0 and at.y <= size.y and at.x >= _from(at.y) and at.x <= _to(at.y)

func _slide_shutter() -> void:
	var up := size.y * (1.0 - minf(_shut, 1.0))
	_door.position = Vector2(-CUT * up / maxf(size.y, 1.0), -up)
	_door.visible = size.y - up >= 4.0

func _draw() -> void:
	var tier := RCTiers.colour(RCTiers.tier_of(part))
	var lit := maxf(_lit, _over)
	draw_polygon(_band(0, size.y), RCUi.shade(Color("12161a"), Color("14181c").lerp(tier, 0.17)))
	var round_ := Vector2(size.x * 0.86, size.y * 1.1)
	draw_texture_rect(glow(), Rect2(Vector2(size.x * 0.51, size.y * 0.56) - round_ / 2.0, round_), false, Color(tier, lerpf(0.16, 0.44, lit) * (0.6 if locked else 1.0)))
	if picture:
		var big := 112.0 * (1.0 if locked else 1.0 + 0.12 * _over)
		draw_texture_rect(picture, Rect2(size / 2.0 - Vector2.ONE * big / 2.0 + Vector2(1, -2.0 * _over), Vector2.ONE * big), false, Color(1, 1, 1, 0.42) if locked else Color.WHITE)
	if _press > 0.0:
		draw_colored_polygon(_band(0, size.y), Color(1, 1, 1, 0.16 * _press))

func _draw_front() -> void:
	var tier := RCTiers.colour(RCTiers.tier_of(part))
	var lit := maxf(_lit, _over)
	_front.draw_colored_polygon(_band(size.y - lerpf(3.0, 6.0, lit), size.y), Color(tier, lerpf(0.55, 1.0, lit)))
	if _lit > 0.01:
		_front.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(5, 0), Vector2(_from(size.y) + 5, size.y), Vector2(_from(size.y), size.y)]), Color(HELD, _lit))
	_front.draw_string(RCUi.font(750), Vector2(14 if first else 22, 28), str(RCTiers.tier_of(part)), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(tier, 0.75 if locked else 1.0))
	if shop:
		_draw_price()
		return
	var own := RCTiers.cpu(part)
	if own != RCTiers.cpu(RCTiers.first(RCTiers.head(RCTiers.part_of(part)))): # it isn't what the row says
		_front.draw_string(RCUi.font(550), Vector2(0, 26), str(own), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 42.0, 16, Color("c0c8cd"))
		var long := RCUi.font(550).get_string_size(str(own), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		RCIcons.draw(_front, "cpu", Vector2(size.x - 54.0 - long, 20), 17.0, Color("c0c8cd"))
	var quiet := Color("8f999f")
	if not left and not RCStash.is_known(part) or RCStash.is_endless(part) and not RCStash.is_known(part):
		RCIcons.draw(_front, "lock", Vector2(size.x - 45, size.y - 21), 23.0, quiet)
	elif left < RCStash.MOST:
		var at := Vector2(0, size.y - 12)
		_front.draw_string_outline(RCUi.font(650), at, str(left), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 32.0, 25, 6, Color(0, 0, 0, 0.45))
		_front.draw_string(RCUi.font(650), at, str(left), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 32.0, 25, quiet if locked else Color.WHITE)

# In the Forge: what one costs, and how many there are to spare, or only that for what's being salvaged.
func _draw_price() -> void:
	var spare := RCStash.spare(part) # what's on a robot isn't in here
	var quiet := Color("8f999f")
	var bold := RCUi.font(650)
	var y := size.y - 20.0
	if selling:
		if spare:
			_front.draw_string(bold, Vector2(0, y + 8), str(spare), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 32.0, 25, Color.WHITE)
		return
	if RCStash.is_known(part):
		var says := RCCoin.spaced(RCStash.bolt_cost(part))
		var long := bold.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var at := Vector2(size.x - 32.0 - long, y + 7)
		_front.draw_string_outline(bold, at, says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0, 0, 0, 0.45))
		_front.draw_string(bold, at, says, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE if RCStash.bolts >= RCStash.bolt_cost(part) else Color("ff9a8c"))
		RCCoin.draw(_front, RCCoin.BOLTS, Vector2(at.x - 16, y), 10.0)
	else:
		RCIcons.draw(_front, "lock", Vector2(size.x - 45, y - 1), 23.0, quiet)
	if spare:
		_front.draw_string(RCUi.font(600), Vector2(0, 27), "x%d" % spare, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 40.0, 18, Color("c0c8cd"))

func _draw_shutter() -> void:
	slats(_door, _band, size.y)

## Slats, this far down whatever `band` gives the shape of, with an amber edge along the bottom.
static func slats(on: CanvasItem, band: Callable, down: float) -> void:
	on.draw_colored_polygon(band.call(0.0, down), Color("1b2024"))
	var y := down - 3.0
	while y > 3.0:
		on.draw_colored_polygon(band.call(y - 2.5, y), Color("0f1215"))
		on.draw_colored_polygon(band.call(y, y + 1.2), Color("2b3136"))
		y -= 15.0
	on.draw_colored_polygon(band.call(maxf(down - 3.0, 0.0), down), Color("c08a2c"))
