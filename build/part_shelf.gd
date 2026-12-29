class_name RCPartShelf
extends HBoxContainer
## Every part, for the inventory and the Forge: what sort they are down the side, and then a row for each part, under its name, with all its tiers along it.
## A tier's always in the same place along the row, and where there isn't one there's an empty locker.

signal picked(kind: int)
signal looked(kind: int) ## It's being pointed at.
signal looked_away

const Part = RCGrid.Part
## A part that carries on as another (RCTiers.NEXT) is in here once, as the first of them.
const SECTIONS := {
	"STRUCTURE": [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER, Part.PLATE, Part.PILOT, Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW],
	"MOVEMENT": [Part.WHEEL, Part.HOVER, Part.LEG, Part.MINI_THRUSTER],
	"WEAPONS": [Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA],
}
const TILE := Vector2(132, 136) # at least this, and as wide as there's room for
const NAME := 24.0 # how tall the tab with its name is
const RIM := 5.0 # the housing round the tiles, and between them
const GAP := 11
const ROUND := 8
const NOTCH := 150.0 # how far one click of the mouse wheel goes: most of a row
const GLIDE := 14.0 # how quickly it gets there
const AT_ONCE := 3 # pictures taken a frame

var tiles := {} ## Kind -> its RCPartTile.
var section := ""
var _rail := RCPartRail.new(SECTIONS.keys())
var _pages := {} # section -> its rows
var _icons: Callable
var _scroll := ScrollContainer.new()
var _down := 0.0 # how far it's scrolled, in fractions too
var _down_to := 0.0 # and where it's gliding to

## `icons` gives a part's picture. The shop's tiles say what they cost, and it doesn't sell pilot seats.
func _init(icons: Callable, shop := false) -> void:
	_icons = icons
	add_theme_constant_override("separation", 16)
	add_child(_rail)
	_rail.picked.connect(show_section)
	var room := MarginContainer.new() # the same size whichever section's shown
	room.size_flags_horizontal = SIZE_EXPAND_FILL
	for edge: String in ["margin_left", "margin_right", "margin_bottom"]:
		room.add_theme_constant_override(edge, ROUND)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE # or the tiles change size from one section to another
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	var bar := _scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 12
	bar.add_theme_stylebox_override("scroll", RCUi.box(RCUi.RECESS, RCUi.EDGE, 0, 0))
	for look: Array in [["grabber", RCUi.CYAN.darkened(0.45)], ["grabber_highlight", RCUi.CYAN.darkened(0.2)], ["grabber_pressed", RCUi.CYAN]]:
		bar.add_theme_stylebox_override(look[0], RCUi.box(look[1], Color.TRANSPARENT, 0, 4))
	_scroll.gui_input.connect(_on_wheel)
	add_child(_scroll)
	_scroll.add_child(room)
	for one: String in SECTIONS:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", GAP)
		page.hide()
		room.add_child(page)
		_pages[one] = page
		for part: int in SECTIONS[one]:
			if not (shop and part == Part.PILOT):
				page.add_child(_row(part, shop))
	show_section(SECTIONS.keys()[0])

func _row(part: int, shop: bool) -> Control:
	var whole := Rack.new(RCGrid.NAMES[part].to_upper())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(RIM - RCPartTile.LEAN))
	whole.add_child(row)
	for tier in range(1, RCTiers.COUNT + 1):
		var kind := RCTiers.at(part, tier)
		if kind < 0:
			var none := Control.new()
			none.custom_minimum_size = TILE
			none.size_flags_horizontal = SIZE_EXPAND_FILL
			none.mouse_filter = MOUSE_FILTER_IGNORE
			none.draw.connect(_draw_blank.bind(none))
			row.add_child(none)
			continue
		var tile := RCPartTile.new(kind, null)
		tile.shop = shop
		tile.custom_minimum_size = TILE
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		tile.pressed.connect(func() -> void: picked.emit(kind))
		tile.mouse_entered.connect(func() -> void: looked.emit(kind))
		tile.mouse_exited.connect(func() -> void: looked_away.emit())
		row.add_child(tile)
		tiles[kind] = tile
	return whole

## Where there isn't that tier of it: a plate over the hole.
static func _draw_blank(on: Control) -> void:
	var lean := RCPartTile.LEAN
	var wide := on.size.x - lean
	var tall := on.size.y
	for groove: Array in [[4.0, Color(0, 0, 0, 0.45), 2.0], [5.5, Color(1, 1, 1, 0.05), 1.0]]:
		var off: float = groove[0]
		on.draw_polyline(PackedVector2Array([Vector2(lean + off, off), Vector2(lean + wide - off, off), Vector2(wide - off, tall - off), Vector2(off, tall - off), Vector2(lean + off, off)]), groove[1], groove[2], true)
	for at: Vector2 in [Vector2(lean + 16, 16), Vector2(lean + wide - 19, 16), Vector2(17, tall - 16), Vector2(wide - 16, tall - 16)]:
		RCUi.bolt(on, at, 2.5)

## One part's housing: its name on a tab that stands up from it, and its tiles cut in.
class Rack extends MarginContainer:
	var _named := ""
	var beside := "": ## Said after its name, more quietly.
		set(to):
			beside = to
			queue_redraw()

	func _init(named: String) -> void:
		_named = named
		mouse_filter = MOUSE_FILTER_IGNORE
		for edge: Array in [["left", RIM + 4.0], ["right", RIM + 4.0], ["top", NAME + RIM], ["bottom", RIM]]:
			add_theme_constant_override("margin_" + edge[0], int(edge[1]))

	func _draw() -> void:
		var lean := RCPartTile.LEAN
		var long := RCUi.spaced(700).get_string_size(_named, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var more := RCUi.font(600).get_string_size(beside, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 14.0 if beside else 0.0
		var foot := lean + long + more + 60.0
		RCUi.metal(self, PackedVector2Array([Vector2(lean + 14, 0), Vector2(foot, 0), Vector2(foot + NAME, NAME), Vector2(size.x, NAME), Vector2(size.x - lean - 3, size.y), Vector2(0, size.y), Vector2(lean + 3, NAME)]))
		draw_rect(Rect2(lean + 22, 8, 4, 13), RCUi.AMBER)
		draw_string(RCUi.spaced(700), Vector2(lean + 34, 20), _named, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		if beside:
			draw_string(RCUi.font(600), Vector2(lean + 48 + long, 20), beside, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, RCInventory.QUIET)

# In place of the container's own, which jumps.
func _on_wheel(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			var by: float = NOTCH * (event.factor if event.factor else 1.0)
			_glide_to(_down_to + (by if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -by))
		_scroll.accept_event()

func _glide_to(to: float) -> void:
	var bar := _scroll.get_v_scroll_bar()
	_down_to = clampf(to, 0.0, maxf(bar.max_value - bar.page, 0.0))

func _glide(delta: float) -> void:
	if _scroll.scroll_vertical != roundi(_down): # the bar's been dragged
		_down = _scroll.scroll_vertical
		_down_to = _down
	if _down == _down_to:
		return
	_down = lerpf(_down, _down_to, 1.0 - exp(-GLIDE * delta))
	if absf(_down - _down_to) < 0.5:
		_down = _down_to
	_scroll.scroll_vertical = roundi(_down)

# Pictures are only taken once they're wanted, and a few at a time: each is a little studio of its own.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_glide(delta)
	var left := AT_ONCE
	for kind: int in _kinds():
		if not tiles[kind].picture:
			tiles[kind].show_picture(_icons.call(kind))
			left -= 1
			if not left:
				return

## The ones in the section that's shown, row by row.
func _kinds() -> Array:
	var made := []
	for part: int in SECTIONS[section]:
		for tier in range(1, RCTiers.COUNT + 1):
			if tiles.has(RCTiers.at(part, tier)):
				made.append(RCTiers.at(part, tier))
	return made

func show_section(to: String) -> void:
	if to == section:
		return
	section = to
	_scroll.scroll_vertical = 0
	_down = 0.0
	_down_to = 0.0
	_rail.here = to
	for one: String in _pages:
		_pages[one].visible = one == to
	roll_up(0.0)

## Goes to the section that part's in, and to its row.
func show_part(kind: int) -> void:
	for one: String in SECTIONS:
		if RCTiers.head(RCTiers.part_of(kind)) in SECTIONS[one]:
			show_section(one)
	if tiles.has(kind) and is_inside_tree():
		await get_tree().process_frame # it isn't laid out till then
		if tiles[kind].is_visible_in_tree():
			var row: Control = tiles[kind].get_parent().get_parent()
			_glide_to(clampf(_down_to, row.position.y + row.size.y + ROUND - _scroll.size.y, row.position.y)) # no further than it has to

## Their shutters open one after another, from this long after.
func roll_up(after: float) -> void:
	for i in SECTIONS[section].size():
		for tier in range(1, RCTiers.COUNT + 1):
			var kind := RCTiers.at(SECTIONS[section][i], tier)
			if tiles.has(kind):
				tiles[kind].roll_up(after + 0.035 * (tier - 1 + i))

## Lights up the one that's chosen, and only that.
func hold(kind: int) -> void:
	for one: int in tiles:
		tiles[one].held = one == kind
		tiles[one].refresh()

## The next one along the row, or in the row above or below: the nearest tier there is in that. -1 if there's nothing that way.
func beside(kind: int, way: Vector2i) -> int:
	var rows: Array = SECTIONS[section].filter(func(part: int) -> bool: return tiles.has(RCTiers.at(part, RCTiers.tier_of(RCTiers.first(part)))))
	var at := rows.find(RCTiers.head(RCTiers.part_of(kind)))
	if at < 0: # it's in another section
		return _nearest(rows[0], 1)
	if way.y:
		return _nearest(rows[at + way.y], RCTiers.tier_of(kind)) if at + way.y >= 0 and at + way.y < rows.size() else -1
	return RCTiers.at(rows[at], RCTiers.tier_of(kind) + way.x)

static func _nearest(part: int, tier: int) -> int:
	for off in RCTiers.COUNT:
		for to: int in [tier - off, tier + off]:
			if to >= 1 and to <= RCTiers.COUNT and RCTiers.at(part, to) >= 0:
				return RCTiers.at(part, to)
	return -1
