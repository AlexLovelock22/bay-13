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
	"STRUCTURE": [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER, Part.PILOT, Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW],
	"MOVEMENT": [Part.WHEEL, Part.HOVER, Part.LEG, Part.MINI_THRUSTER],
	"WEAPONS": [Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA],
}
const TILE := Vector2(146, 118) # in the shop
const WIDER := Vector2(120, 136) # in the inventory, which has the whole screen: at least this, and as wide as there's room for
const NAME := 20.0 # how tall the line with its name is
const UNDER := 3 # and the gap after it
const GAP := 9
const ROWS := 5 # to be seen at once in the shop. Any more, and it scrolls
const ROUND := 8 # room for a tile to swell in, and for the clamps round it
const NOTCH := 150.0 # how far one click of the mouse wheel goes: most of a row
const GLIDE := 14.0 # how quickly it gets there
const AT_ONCE := 3 # pictures taken a frame

var tiles := {} ## Kind -> its RCPartTile.
var section := ""
var _tabs := {} # section -> its button
var _pages := {} # section -> its rows
var _icons: Callable
var _scroll := ScrollContainer.new()
var _down := 0.0 # how far it's scrolled, in fractions too
var _down_to := 0.0 # and where it's gliding to

## `icons` gives a part's picture. The shop's tiles say what they cost, and it doesn't sell pilot seats.
func _init(icons: Callable, shop := false) -> void:
	_icons = icons
	add_theme_constant_override("separation", 16)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	add_child(side)
	var room := MarginContainer.new() # the same size whichever section's shown
	room.size_flags_horizontal = SIZE_EXPAND_FILL
	for edge: String in ["margin_left", "margin_right", "margin_bottom"]:
		room.add_theme_constant_override(edge, ROUND)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE # or the tiles change size from one section to another
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	if shop:
		_scroll.custom_minimum_size.y = ROWS * (NAME + UNDER + TILE.y) + (ROWS - 1) * GAP + ROUND
	var bar := _scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 12
	bar.add_theme_stylebox_override("scroll", RCUi.box(RCUi.RECESS, RCUi.EDGE, 0, 0))
	for look: Array in [["grabber", RCUi.CYAN.darkened(0.45)], ["grabber_highlight", RCUi.CYAN.darkened(0.2)], ["grabber_pressed", RCUi.CYAN]]:
		bar.add_theme_stylebox_override(look[0], RCUi.box(look[1], Color.TRANSPARENT, 0, 4))
	_scroll.gui_input.connect(_on_wheel)
	add_child(_scroll)
	_scroll.add_child(room)
	for one: String in SECTIONS:
		var tab := RCSettings._button(side, one, show_section.bind(one))
		tab.custom_minimum_size = Vector2(134, 56)
		tab.add_theme_font_override("font", RCUi.font(700, 92))
		tab.add_theme_font_size_override("font_size", 17)
		_tabs[one] = tab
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
	var whole := VBoxContainer.new()
	whole.add_theme_constant_override("separation", UNDER)
	whole.add_child(_heading(RCGrid.NAMES[part].to_upper()))
	var big := TILE if shop else WIDER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	whole.add_child(row)
	for tier in range(1, RCTiers.COUNT + 1):
		var kind := RCTiers.at(part, tier)
		if kind < 0:
			var none := Panel.new()
			none.custom_minimum_size = big
			none.size_flags_horizontal = SIZE_EXPAND_FILL
			none.mouse_filter = MOUSE_FILTER_IGNORE
			none.add_theme_stylebox_override("panel", RCUi.box(Color(RCUi.RECESS, 0.35), Color(RCUi.EDGE, 0.25), 0, 14))
			row.add_child(none)
			continue
		var tile := RCPartTile.new(kind, null)
		tile.shop = shop
		tile.custom_minimum_size = big
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		tile.pressed.connect(func() -> void: picked.emit(kind))
		tile.mouse_entered.connect(func() -> void: looked.emit(kind))
		tile.mouse_exited.connect(func() -> void: looked_away.emit())
		row.add_child(tile)
		tiles[kind] = tile
	return whole

## A part's name, and a line that runs out from it.
static func _heading(named: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = NAME
	row.add_theme_constant_override("separation", 12)
	var label := RCUi.text(16, RCUi.CYAN, 700)
	label.text = named
	row.add_child(label)
	var line := ColorRect.new()
	line.color = RCUi.EDGE
	line.custom_minimum_size.y = 2
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(line)
	return row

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
	for one: String in _tabs:
		RCSettings._paint(_tabs[one], one == to)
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
