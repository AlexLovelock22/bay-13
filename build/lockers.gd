class_name RCLockers
extends RCPartShelf
## The parts, for the inventory and the Forge: three bays along the top to say what sort (build/section_bays.gd), and under them a row of lockers for each part, one a tier.

const HEAD := 46.0 # how tall a row's name is
const LOCKER := Vector2(150, 122)

func _init(icons: Callable, shop := false) -> void:
	super(icons, shop)
	vertical = true
	add_theme_constant_override("separation", 0)
	_rail.icons = icons
	_rail.size_flags_vertical = SIZE_FILL
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	for edge: Array in [["left", 52], ["right", 14], ["bottom", 30], ["top", 4]]:
		_room.add_theme_constant_override("margin_" + edge[0], edge[1])
	for page: VBoxContainer in _pages.values():
		page.add_theme_constant_override("separation", 0)
	thin(_scroll.get_v_scroll_bar())

static func thin(bar: VScrollBar) -> void:
	bar.custom_minimum_size.x = 6
	for look: Array in [["scroll", 0.05], ["grabber", 0.22], ["grabber_highlight", 0.4], ["grabber_pressed", 0.6]]:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(1, 1, 1, look[1])
		bar.add_theme_stylebox_override(look[0], flat)

func _make_rail() -> Control:
	return RCSectionBays.new(SECTIONS.keys())

func _row(part: int, shop: bool) -> Control:
	var whole := VBoxContainer.new()
	whole.mouse_filter = MOUSE_FILTER_IGNORE
	whole.add_theme_constant_override("separation", 0)
	var head := Control.new()
	head.custom_minimum_size.y = HEAD
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.draw.connect(func() -> void:
		var named: String = "Light Chassis" if part == Part.LIGHT else RCGrid.NAMES[part]
		head.draw_string(RCUi.font(600), Vector2(0, 36), named, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color.WHITE)
		var x := RCUi.font(600).get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 26.0
		RCIcons.draw(head, "cpu", Vector2(x, 29), 19.0, RCSideRail.QUIET)
		head.draw_string(RCUi.font(550), Vector2(x + 15, 35), str(RCTiers.cpu(RCTiers.first(part))), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RCSideRail.QUIET))
	whole.add_child(head)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", -20) # they lean over each other, all but 6 of it
	whole.add_child(row)
	var kinds := along(part)
	for place in kinds.size():
		var kind: int = kinds[place]
		var one: Control
		if kind < 0:
			one = Control.new()
			one.mouse_filter = MOUSE_FILTER_IGNORE
			one.draw.connect(_draw_none.bind(one, place == 0))
		else:
			one = RCLocker.new(kind, null)
			one.first = place == 0
			one.shop = shop
			_wire(one, kind)
		one.custom_minimum_size = LOCKER
		one.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(one)
	return whole

# Where there's no such tier.
static func _draw_none(on: Control, first: bool) -> void:
	on.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(on.size.x - RCLocker.CUT, 0), on.size, Vector2(0.0 if first else RCLocker.CUT, on.size.y)]), Color(1, 1, 1, 0.025))
