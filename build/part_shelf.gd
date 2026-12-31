class_name RCPartShelf
extends BoxContainer
## Every part, a row for each with all its tiers along it: what's shown, how it scrolls and how to get about it. How it looks is in build/lockers.gd.
## A tier's always in the same place along the row, and where there isn't one there's a gap.

signal picked(kind: int)
signal looked(kind: int) ## It's being pointed at.
signal looked_away

const Part = RCGrid.Part
## A part that carries on as another (RCTiers.NEXT) is in here once, as the first of them. So is light chassis, whose four shapes are all in one row.
const SECTIONS := {
	"STRUCTURE": [Part.LIGHT, Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER, Part.PLATE, Part.PILOT, Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW],
	"MOVEMENT": [Part.WHEEL, Part.HOVER, Part.LEG, Part.MINI_THRUSTER],
	"WEAPONS": [Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA],
}
const LIGHTS: Array[int] = [Part.LIGHT, Part.LIGHT_WEDGE, Part.LIGHT_CORNER, Part.LIGHT_INNER]
const COLUMNS := RCTiers.COUNT
const ROUND := 8
const NOTCH := 150.0 # how far one click of the mouse wheel goes: most of a row
const GLIDE := 14.0 # how quickly it gets there
const AT_ONCE := 3 # pictures taken a frame

var tiles := {} ## Kind -> its RCPartTile.
var section := ""
var _rail: Control # what sort of part to show
var _room := MarginContainer.new() # the rows. The same size whichever section's shown
var _pages := {} # section -> its rows
var _icons: Callable
var _scroll := ScrollContainer.new()
var _down := 0.0 # how far it's scrolled, in fractions too
var _down_to := 0.0 # and where it's gliding to

## `icons` gives a part's picture. The shop's tiles say what they cost, and it doesn't sell what never runs out.
func _init(icons: Callable, shop := false) -> void:
	_icons = icons
	_rail = _make_rail()
	add_child(_rail)
	_rail.picked.connect(show_section)
	_room.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE # or the tiles change size from one section to another
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.gui_input.connect(_on_wheel)
	add_child(_scroll)
	_scroll.add_child(_room)
	for one: String in SECTIONS:
		var page := VBoxContainer.new()
		page.hide()
		_room.add_child(page)
		_pages[one] = page
		for part: int in SECTIONS[one]:
			if not (shop and RCStash.is_endless(RCTiers.first(part))):
				page.add_child(_row(part, shop))
	show_section(SECTIONS.keys()[0])

## What's in a part's row, left to right: its tiers, or -1 where there isn't one.
static func along(part: int) -> Array:
	return range(COLUMNS).map(func(i: int) -> int: return LIGHTS[i] if i < LIGHTS.size() else -1) if part == Part.LIGHT else range(COLUMNS).map(func(i: int) -> int: return RCTiers.at(part, i + 1))

## Which part's row it's in.
static func row_of(kind: int) -> int:
	return Part.LIGHT if RCTiers.is_light(kind) else RCTiers.head(RCTiers.part_of(kind))

func _has(kind: int) -> bool:
	return tiles.has(kind)

func _make_rail() -> Control:
	return null

func _wire(tile: RCPartTile, kind: int) -> void:
	tile.pressed.connect(func() -> void: picked.emit(kind))
	tile.mouse_entered.connect(func() -> void: looked.emit(kind))
	tile.mouse_exited.connect(func() -> void: looked_away.emit())
	tiles[kind] = tile

func _row(_part: int, _shop: bool) -> Control:
	return null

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
		made.append_array(along(part).filter(_has))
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
		if row_of(kind) in SECTIONS[one]:
			show_section(one)
	if tiles.has(kind) and is_inside_tree():
		await get_tree().process_frame # it isn't laid out till then
		if tiles[kind].is_visible_in_tree():
			var row: Control = tiles[kind].get_parent().get_parent()
			_glide_to(clampf(_down_to, row.position.y + row.size.y + ROUND - _scroll.size.y, row.position.y)) # no further than it has to

## Their shutters open one after another, from this long after.
func roll_up(after: float) -> void:
	for i in SECTIONS[section].size():
		var row := along(SECTIONS[section][i])
		for place in row.size():
			if tiles.has(row[place]):
				tiles[row[place]].roll_up(after + 0.035 * (place + i))

## Lights up the one that's chosen, and only that.
func hold(kind: int) -> void:
	for one: int in tiles:
		tiles[one].held = one == kind
		tiles[one].refresh()

## The next one along the row, or in the row above or below: the nearest tier there is in that. -1 if there's nothing that way.
func beside(kind: int, way: Vector2i) -> int:
	var rows: Array = SECTIONS[section].filter(func(part: int) -> bool: return along(part).any(_has))
	var at := rows.find(row_of(kind))
	if at < 0: # it's in another section
		return _nearest(rows[0], 0)
	var place := along(rows[at]).find(kind)
	if way.y:
		return _nearest(rows[at + way.y], place) if at + way.y >= 0 and at + way.y < rows.size() else -1
	return along(rows[at])[place + way.x] if place + way.x >= 0 and place + way.x < COLUMNS else -1

static func _nearest(part: int, place: int) -> int:
	var row := along(part)
	for off in COLUMNS:
		for to: int in [place - off, place + off]:
			if to >= 0 and to < COLUMNS and row[to] >= 0:
				return row[to]
	return -1
