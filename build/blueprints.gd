class_name RCBlueprints
extends Control
## The tech tree: one big engineering drawing with the pilot seat in the middle and everything else wired to it. What you haven't
## unlocked is only lines. Holding down on something you can afford sends power down its cable, and the drawing fills in with the
## real part. Drag to look round it, wheel to go closer. Each part's tiers branch outwards from it, or with the
## compact tree (a setting) they're lights over its name, and are unlocked one after another from the panel.

signal started_over ## They want to: the garage does it (build/garage_menu.gd).
signal go(tab: String, part: int)

var earns := 1: ## Which tier of tech points their robot would earn.
	set(to):
		if earns != to:
			earns = to
			_points.queue_redraw()

const Part = RCGrid.Part
const COMPACT := { # where each is on the compact drawing
	Part.PILOT: Vector2(0, 0),
	Part.CUBE: Vector2(0, -290), Part.WEDGE: Vector2(-290, -400), Part.CORNER: Vector2(-600, -400), Part.INNER_CORNER: Vector2(-290, -650), Part.PLATE: Vector2(-600, -650),
	Part.ROD_2: Vector2(290, -400), Part.ROD_3: Vector2(600, -400), Part.ROD_4: Vector2(910, -400), Part.ROD_ELBOW: Vector2(290, -650),
	Part.WHEEL: Vector2(-350, -70), Part.LEG: Vector2(-670, -70), Part.HOVER: Vector2(-350, 190), Part.MINI_THRUSTER: Vector2(-670, 190),
	Part.LASER: Vector2(350, 0), Part.PLASMA: Vector2(670, 0), Part.RAIL: Vector2(990, 0),
	Part.NANO: Vector2(350, 310), Part.TESLA: Vector2(670, 310),
}
const COMPACT_SYSTEMS := [["Structure", Vector2(0, -585)], ["Movement", Vector2(-670, 345)], ["Weapons", Vector2(760, 165)], ["Support", Vector2(130, 335)]]
const COMPACT_AREA := Rect2(-1110, -770, 2220, 1210)
## With every tier on it: where each of a part's tiers is, from its first. They curve out from the seat, and there's more room between
## them the further out they are, as that's where the parts that come later start.
const BRANCHES := {
	Part.CUBE: [Vector2(-150, -320), Vector2(-495, -235), Vector2(-955, -225), Vector2(-1320, -245), Vector2(-1690, -255)],
	Part.WEDGE: [Vector2(-440, -520), Vector2(-715, -605), Vector2(-990, -685), Vector2(-1260, -745), Vector2(-1530, -810)],
	Part.CORNER: [Vector2(-330, -790), Vector2(-585, -855), Vector2(-835, -930), Vector2(-1085, -1005), Vector2(-1330, -1090)],
	Part.INNER_CORNER: [Vector2(-730, -380), Vector2(-985, -455), Vector2(-1240, -480), Vector2(-1500, -500), Vector2(-1760, -520)],
	Part.PLATE: [Vector2(-400, -1080), Vector2(-130, -1080), Vector2(140, -1080), Vector2(410, -1075), Vector2(680, -1060)],
	Part.ROD_2: [Vector2(170, -420), Vector2(525, -455), Vector2(880, -490), Vector2(1235, -515), Vector2(1590, -540)],
	Part.ROD_3: [Vector2(440, -690), Vector2(775, -730), Vector2(1115, -765), Vector2(1450, -810)],
	Part.ROD_4: [Vector2(930, -1000), Vector2(1240, -1080)],
	Part.ROD_ELBOW: [Vector2(950, -260), Vector2(1325, -265), Vector2(1700, -270)],
	Part.WHEEL: [Vector2(-390, -20), Vector2(-735, 0), Vector2(-1080, 5), Vector2(-1425, 10), Vector2(-1770, 20)],
	Part.LEG: [Vector2(-1000, 235), Vector2(-1345, 265), Vector2(-1690, 290)],
	Part.HOVER: [Vector2(-320, 280), Vector2(-620, 380), Vector2(-925, 470), Vector2(-1230, 550), Vector2(-1540, 620)],
	Part.MINI_THRUSTER: [Vector2(-190, 560), Vector2(-475, 650), Vector2(-760, 735), Vector2(-1045, 820)],
	Part.THRUSTER: [Vector2(-1330, 900)],
	Part.LASER: [Vector2(390, 40), Vector2(725, 120), Vector2(1065, 200), Vector2(1400, 235), Vector2(1740, 270)],
	Part.PLASMA: [Vector2(290, 320), Vector2(590, 450), Vector2(895, 580), Vector2(1200, 705), Vector2(1510, 815)],
	Part.RAIL: [Vector2(410, 685), Vector2(690, 820), Vector2(975, 960), Vector2(1260, 1090)],
	Part.NANO: [Vector2(1050, -30), Vector2(1405, -15), Vector2(1760, 0)],
	Part.TESLA: [Vector2(1330, 470), Vector2(1660, 540)],
}
const SYSTEMS := [["Structure", Vector2(60, -790)], ["Movement", Vector2(-560, 945)], ["Weapons and support", Vector2(215, 945)]]
const AREA := Rect2(-1868, -1188, 3736, 2376)
const BOX := 196.0 # each part's square. It's a bay that leans inside that
const LEAN := 26.0 # as the lockers do
const FOOT := 40.0 # the strip its name's on
const K := 0.01 # metres to one of those
const EDGE := RCPartSheet.EDGE
const LONG := RCPartSheet.LONG
const PURSE := Vector2(780, 76) # the tech points, along the top
const SLOT := 164.0 # and each tier's of those
const LAMP := Color("ffc872")
const PAPER := Color(0.024, 0.046, 0.060)
const FILLING := 1.15 # seconds for one to fill in
const AT_ONCE := 8 # boxes drawn again in one frame
const COMING_IN := 16 # and as it opens
const GREY := Color(0.36, 0.47, 0.54)

var _full := true # every tier has a box, or only every part
var _spots := {} # what has a box -> where it is. A kind (RCTiers), so in the compact tree that's only the first of each part
var _parts := {} # the same -> { turn, metal, lines, moving, state, fill, flash }
var _shape := ShaderMaterial.new()
var _metal := _studio_of(1)
var _shapes := _studio_of(2)
var _world := World3D.new()
# The wires, boxes and names are drawn once, at the size they were first wanted (_drawn), and then slid and stretched about as you look
# round. Drawing them all is slow, so each box is only drawn again when something about it changes. They're not Controls, as those
# aren't drawn while their own corner's off the screen.
var _paper_layer := Control.new()
var _wire_layer := Node2D.new() # what doesn't move of the cables
var _cable_layer := Node2D.new() # and what does
var _box_layer := Node2D.new()
var _metal_layer := Control.new()
var _line_layer := Control.new()
var _top_layer := Node2D.new()
var _clamp_layer := Node2D.new()
var _dirty := 2 # frames left to draw the models again for
var _drawn := 0.0 # pixels to one of the drawing's, when it was last drawn
var _lit := -1 # the box that's drawn as pointed at
var _cables_in := 0.0
var _panel := Control.new() # down the side, as in the inventory and the Forge
var _foot := RCForge.Bench.new()
var _model := RCTurntable.new()
var _about := RCUi.text(17, Color("b4bdc3"))
var _hold := RCForge.Plate.new()
var _next := RCForge.Way.new("forge", "Print it in the Forge")
var _either := "" # whose points will do
var _since := 9.0 # it's been this one that's chosen
var _looked := []
var _points := Control.new() # how many tech points there are of each tier
var _chosen: int = Part.PILOT # its kind: the part and its tier
var _tiers := RCTierRow.new(82.0)
var _over := -1
var _at := Vector2.ZERO # the middle of the view, on the drawing
var _at_to := Vector2.ZERO
var _zoom := 1.0
var _zoom_to := 1.0
var _by := 1.0 # the screen's size next to 1080
var _dragging := false
var _pressed := Vector2.ZERO
var _moved := 0.0
var _time := 0.0
var _version := -1
var _seen := Vector3.INF # where it was looked at from when it was last drawn
var _redraw_lines := true

static func _studio_of(layer: int) -> SubViewport:
	var made := RCInventory.studio(Vector2i(64, 64), AABB(-Vector3.ONE, Vector3.ONE * 2.0), Vector3(0, 0, 1), 1.0)
	made.own_world_3d = false
	made.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var camera: Camera3D = made.get_child(-1)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.cull_mask = layer
	camera.near = 0.1
	camera.far = 30.0
	if layer == 2:
		made.msaa_3d = Viewport.MSAA_DISABLED # its colours aren't colours
		camera.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		camera.environment.ambient_light_energy = 0.0
		for lamp in [made.get_child(0), made.get_child(1)]: # the other one's light them all
			made.remove_child(lamp)
			lamp.free()
	return made

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	for studio: SubViewport in [_metal, _shapes]:
		studio.world_3d = _world
		add_child(studio)
	_shape.shader = preload("res://build/drawing_shape.gdshader")
	_lay_out()
	var lines := ShaderMaterial.new()
	lines.shader = preload("res://build/drawing_lines.gdshader")
	_line_layer.material = lines
	for layer: Array in [[_paper_layer, _draw_paper], [_wire_layer, _draw_wires], [_cable_layer, _draw_cables], [_box_layer, Callable()], [_line_layer, _draw_lines], [_metal_layer, _draw_metal], [_top_layer, Callable()], [_clamp_layer, _draw_clamps]]:
		add_child(layer[0])
		if layer[0] is Control:
			layer[0].set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			layer[0].mouse_filter = MOUSE_FILTER_IGNORE
		if layer[1]:
			layer[0].draw.connect(layer[1])
	_make_panel()
	resized.connect(_place)

## Puts everything on the drawing, the way the settings say.
func _lay_out() -> void:
	_full = RCSettings.value("tree") == "full"
	for part: int in _parts:
		_parts[part].turn.get_parent().free()
		_parts[part].back.free()
		_parts[part].top.free()
	_parts.clear()
	_spots.clear()
	if not _full:
		for part: int in COMPACT:
			_spots[RCTiers.first(part)] = COMPACT[part]
	else:
		_spots[Part.PILOT] = Vector2.ZERO
		for part: int in BRANCHES:
			for i: int in BRANCHES[part].size():
				_spots[RCTiers.first(part) + RCTiers.STEP * i] = BRANCHES[part][i]
	_over = -1
	_lit = -1
	for part: int in _spots:
		_add_part(part, _shape)

func _area() -> Rect2:
	return AREA if _full else COMPACT_AREA

## Which box a part and tier is in.
func _place_of(kind: int) -> int:
	return kind if _full else RCTiers.first(RCTiers.head(RCTiers.part_of(kind)))

func _add_part(part: int, shape: Material) -> void:
	var type := RCTiers.part_of(part)
	var turn := Node3D.new()
	var tilt := Node3D.new()
	tilt.position = Vector3(_spots[part].x, -_spots[part].y, 0) * K
	tilt.rotation.x = deg_to_rad(26.0)
	tilt.add_child(turn)
	_metal.add_child(tilt)
	turn.rotation.y = deg_to_rad(38.0)
	var one := { turn = turn, metal = Node3D.new(), lines = Node3D.new(), moving = null, state = RCStash.state(part), fill = -1.0, flash = 0.0, says = [], drawn = maxf(_drawn, 0.1), back = Node2D.new(), top = Node2D.new() }
	for layer: Array in [[_box_layer, one.back, _draw_box], [_top_layer, one.top, _draw_plate]]:
		layer[0].add_child(layer[1])
		layer[1].draw.connect(layer[2].bind(part))
		layer[1].position = _spots[part] - Vector2.ONE * BOX / 2.0
		layer[1].hide() # till it's its turn to be drawn (_slide)
	_size_box(one)
	for kind: Array in [[one.metal, 1], [one.lines, 2]]:
		var bounds := RCInventory.pieces(part, kind[0])
		var wide := Vector2(bounds.size.x, bounds.size.z).length()
		var grow := minf((1.12 if RCGrid.is_structural(type) and type != Part.PILOT else 1.66) / wide, 1.34 / (bounds.size.y * 0.9 + wide * 0.44)) # as tall as it looks from up here
		if _full:
			grow *= 0.80 + 0.07 * (RCTiers.tier_of(part) - 1) # they get bigger along the row
		kind[0].scale = Vector3.ONE * grow
		kind[0].position = -bounds.get_center() * grow + Vector3(0, 0.20, 0)
		turn.add_child(kind[0])
		for node: MeshInstance3D in kind[0].get_children():
			node.layers = kind[1]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if kind[1] == 2:
				node.material_override = shape
	if RCGrid.is_weapon(type) and not RCGrid.is_blade(type) or type == Part.WHEEL:
		one.moving = one.metal.get_child(1 if RCGrid.is_weapon(type) else 0)
	_parts[part] = one
	_show_state(part)

## Whatever its box goes by, other than how it's lit.
func _what_it_says(part: int) -> Array:
	var says := [RCStash.spare(part), RCStash.is_endless(part)]
	for tier in range(1, RCTiers.COUNT + 1):
		says.append(RCStash.state(RCTiers.at(RCTiers.part_of(part), tier)) if RCTiers.at(RCTiers.part_of(part), tier) >= 0 else -1)
	return says

func _show_state(part: int) -> void:
	var one: Dictionary = _parts[part]
	one.says = _what_it_says(part)
	one.state = RCStash.state(part)
	var known: bool = one.state in [RCStash.MADE, RCStash.KNOWN]
	one.metal.visible = known
	one.lines.visible = not known or one.fill >= 0.0
	_redraw_lines = true
	_dirty = 2
	_redraw(one)
	_wire_layer.queue_redraw()

func _size_box(one: Dictionary) -> void:
	one.back.scale = Vector2.ONE / one.drawn
	one.top.scale = one.back.scale

func _redraw(one: Dictionary) -> void:
	one.back.queue_redraw()
	one.top.queue_redraw()

func _make_panel() -> void:
	add_child(_panel)
	_panel.draw.connect(_draw_panel)
	_panel.mouse_entered.connect(func() -> void: _over = -1) # it covers whatever's behind it
	_model.bare = true
	_model.size = Vector2(RCTurntable.SHAPE) * 1.12
	_model.position = Vector2((RCPartSheet.WIDE - _model.size.x) / 2.0 - 4.0, 92)
	_panel.add_child(_model)
	_tiers.position = Vector2(EDGE, 654)
	_tiers.picked.connect(func(tier: int) -> void:
		_choose(RCTiers.at(RCTiers.part_of(_chosen), tier))
		_look_at(_place_of(_chosen)))
	_panel.add_child(_tiers)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.max_lines_visible = 4
	_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_panel.add_child(_about)
	_hold.kind = RCCoin.TECH
	_hold.done.connect(_learn)
	_next.pressed.connect(func() -> void: go.emit("forge", _chosen))
	for button: Control in [_hold, _next]:
		button.position = Vector2(EDGE, 912)
		button.size = Vector2(LONG, 80)
		_panel.add_child(button)
	add_child(_points)
	_points.size = PURSE
	_points.draw.connect(_draw_points)
	_points.mouse_entered.connect(func() -> void: _over = -1)
	add_child(_foot)
	_foot.mouse_filter = MOUSE_FILTER_STOP
	RCForge.add_tests(_foot, started_over.emit)

func _draw_panel() -> void:
	var dark := Color("0e1113", 0.97) # solid, as there's a drawing behind it
	var clear := Color(dark, 0.0)
	var tall := _panel.size.y
	_panel.draw_polygon(PackedVector2Array([Vector2(-22, 0), Vector2(12, 0), Vector2(12, tall), Vector2(-22, tall)]), PackedColorArray([clear, dark, dark, clear]))
	_panel.draw_rect(Rect2(12, 0, RCPartSheet.WIDE - 12.0, tall), dark)
	RCPartSheet.draw_name(_panel, _chosen, 543.0, _since)
	var state: int = RCStash.state(_chosen)
	var bold := RCUi.font(600)
	var x := EDGE
	if state in [RCStash.OPEN, RCStash.SHUT]:
		RCIcons.draw(_panel, "lock", Vector2(x + 12, 625), 24.0, LAMP if state == RCStash.OPEN else RCPartSheet.QUIET)
		x += 34.0
	_panel.draw_string(bold, Vector2(x, 632), ["Unlocked", "Unlocked", "Ready to unlock", "Locked"][state], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, [Color.WHITE, Color.WHITE, LAMP, RCPartSheet.QUIET][state])
	x = EDGE
	for one: Array in [["health", RCCoin.spaced(roundi(RCTiers.health(_chosen))), Color.WHITE], ["weight", "%d kg" % RCTiers.mass(_chosen), Color.WHITE], ["cpu", str(RCTiers.cpu(_chosen)), Color.WHITE],
			["win", "+" + RCTiers.says_rank(RCTiers.rank(_chosen)), RCTiers.colour(RCTiers.tier_of(_chosen))]]:
		RCIcons.draw(_panel, one[0], Vector2(x + 11, 838), 22.0, RCPartSheet.QUIET)
		_panel.draw_string(bold, Vector2(x + 28, 845), one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, one[2])
		x += 112.0
	if _either:
		_panel.draw_string(RCUi.font(500), Vector2(EDGE, 894), _either, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RCPartSheet.QUIET)
	if not RCGamepad.used: # a controller has its own row of them here
		RCPartSheet.draw_way_back(_panel, "garage", "Back to the garage")

# --- Coming and going ---

func open(part := -1) -> void:
	RCStash.count_needs()
	_version = -1
	if part >= 0:
		_chosen = part
	for one: Dictionary in _parts.values(): # anything that's shown is drawn again, and all of them in one frame can be felt
		one.back.hide()
		one.top.hide()
	show()
	_place()
	_zoom = _zoom_to * 1.55
	_at = _spots[_place_of(_chosen)] * 0.6
	modulate.a = 0.0
	RCUi.move(self, Tween.TRANS_LINEAR).tween_property(self, "modulate:a", 1.0, 0.16)
	_choose(_chosen, true)
	_model.show_part(_chosen, true)
	RCInventory.bring_in([[_panel, Vector2(660, 0)], [_foot, Vector2(0, 110)], [_points, Vector2(0, -130)]])

func close() -> void:
	_hold.let_go()
	_dragging = false
	for part: int in _parts: # whatever was filling in is done
		if _parts[part].fill >= 0.0:
			_parts[part].fill = -1.0
			_show_state(part)
	for studio: SubViewport in [_metal, _shapes]:
		studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	hide()

## Whether it's all there is to see, so the bay behind needn't be drawn.
func covers() -> bool:
	return visible and modulate.a >= 1.0

func _place() -> void:
	if size.x < 10.0:
		return
	_by = minf(size.y / 1080.0, size.x / 1500.0)
	for piece: Control in [_panel, _foot, _points]:
		piece.scale = Vector2.ONE * _by
	var all := size / _by
	var wide := all.x - RCSideRail.WIDE - RCPartSheet.WIDE - 34.0
	_panel.position = Vector2(all.x - RCPartSheet.WIDE, 0) * _by
	_panel.size = Vector2(RCPartSheet.WIDE, all.y)
	_foot.position = Vector2(RCSideRail.WIDE, all.y - RCForge.Bench.TALL) * _by
	_foot.size = Vector2(wide, RCForge.Bench.TALL)
	_points.position = Vector2(RCSideRail.WIDE, 0) * _by
	for studio: SubViewport in [_metal, _shapes]:
		studio.size = Vector2i(size) * (2 if studio == _shapes else 1)
	_fit()
	_redraw_lines = true
	_dirty = 2
	_paper_layer.queue_redraw()

func _view() -> Rect2: # the part of the screen the drawing's looked at in
	var from := Vector2(RCSideRail.WIDE + 6.0, PURSE.y + 6.0)
	return Rect2(from * _by, size - (from + Vector2(RCPartSheet.WIDE + 12.0, RCForge.Bench.TALL + 4.0)) * _by)

## Zoomed out until it all fits.
func _whole() -> float:
	return minf(_view().size.x / _area().size.x, _view().size.y / _area().size.y) / _by

## As far out as it goes.
func furthest() -> float:
	return minf(_whole(), 0.3)

func _fit() -> void:
	_zoom_to = _whole()
	_at_to = _area().get_center()

func _to(spot: Vector2) -> Vector2:
	return _view().get_center() + (spot - _at) * _zoom * _by

func _from(at: Vector2) -> Vector2:
	return _at + (at - _view().get_center()) / (_zoom * _by)

func _box_of(part: int) -> Rect2:
	var wide := BOX * _zoom * _by
	return Rect2(_to(_spots[part]) - Vector2.ONE * wide / 2.0, Vector2.ONE * wide)

# The same on the layers that are only slid about.
func _drawn_box(part: int) -> Rect2:
	return Rect2((_spots[part] - Vector2.ONE * BOX / 2.0) * _drawn, Vector2.ONE * BOX * _drawn)

## Slides the drawing to where it's looked at from. It's drawn again once the zoom's settled, so the names are sharp: a few boxes a
## frame, as all of them at once would show.
func _slide() -> void:
	var now := _zoom * _by
	if not is_equal_approx(_drawn, now) and (absf(_zoom - _zoom_to) < 0.002 * _zoom or now > _drawn * 1.6 or now < _drawn / 1.6):
		_drawn = now
		_wire_layer.queue_redraw()
		_cables_in = 0.0
	var left := COMING_IN if _parts.values().any(func(one: Dictionary) -> bool: return not one.back.visible) else AT_ONCE
	for part: int in _parts:
		var one: Dictionary = _parts[part]
		if (one.drawn != _drawn or not one.back.visible) and left > 0:
			left -= 1
			one.back.show()
			one.top.show()
			one.drawn = _drawn
			_redraw(one)
			_size_box(one)
	for layer: Node2D in [_wire_layer, _cable_layer, _box_layer, _top_layer, _clamp_layer]:
		layer.position = _to(Vector2.ZERO)
		layer.scale = Vector2.ONE * (now if layer in [_box_layer, _top_layer] else now / _drawn)

# --- Using it ---

func _part_at(at: Vector2) -> int:
	for part: int in _spots:
		if _box_of(part).has_point(at):
			return part
	return -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				var under := _from(event.position) # stays under the mouse
				_zoom_to = clampf(_zoom_to * (1.14 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.14), furthest(), 2.2)
				_at_to = under - (event.position - _view().get_center()) / (_zoom_to * _by)
				_keep_near()
			return
		if not event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			return
		_dragging = event.pressed
		_moved = 0.0
		if event.button_index == MOUSE_BUTTON_LEFT:
			var part := _part_at(event.position)
			if event.pressed and part >= 0:
				_pick(part)
				if _parts[part].state == RCStash.OPEN:
					_hold.held = _hold.press()
			elif not event.pressed:
				_hold.held = false
	elif event is InputEventMouseMotion:
		if _dragging:
			_moved += event.relative.length()
			if _moved > 9.0 * _by:
				_hold.held = false
				_at_to -= event.relative / (_zoom * _by)
				_keep_near()
				_at = _at_to
		var over := _part_at(event.position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if over >= 0 else CURSOR_ARROW
			if over >= 0:
				RCSound.menu("point")

func _keep_near() -> void:
	_at_to = _at_to.clamp(_area().position, _area().end)

## The keys that are for this page. False if it's for something else.
func key(event: InputEventKey) -> bool:
	for way: Array in [["fly_left", KEY_LEFT, Vector2.LEFT], ["fly_right", KEY_RIGHT, Vector2.RIGHT], ["fly_ahead", KEY_UP, Vector2.UP], ["fly_back", KEY_DOWN, Vector2.DOWN]]:
		if event.keycode == way[1] or RCKeys.is_it(event, way[0]):
			_step(way[2])
			return true
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if not event.echo:
			if _hold.visible:
				_hold.held = _hold.press()
			elif _next.visible:
				go.emit("forge", _chosen)
		return true
	return false

func _input(event: InputEvent) -> void: # a key that was holding the button's been let go
	if event is InputEventKey and not event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_hold.held = false

## To the nearest one that way.
func _step(way: Vector2) -> void:
	var best := -1
	var least := INF
	for part: int in _spots:
		var gap: Vector2 = _spots[part] - _spots[_place_of(_chosen)]
		var along := gap.dot(way)
		var off := absf(gap.dot(way.orthogonal()))
		if along > 40.0 and off < along * 1.8 and along + off * 2.0 < least:
			least = along + off * 2.0
			best = part
	if best >= 0:
		RCSound.menu("point")
		_pick(best)
		_look_at(best)

## Goes there, if it's off the edge.
func _look_at(part: int) -> void:
	if not _view().encloses(_box_of(part)):
		_at_to = _spots[part]

## Chooses a box. In the compact tree that's the best tier they have of what's in it.
func _pick(part: int) -> void:
	if part != _place_of(_chosen):
		_choose(part if _full else RCStash.best(RCTiers.part_of(part)) if RCStash.is_known(part) else part)

func _choose(part: int, again := false) -> void:
	if part == _chosen and not again:
		return
	_chosen = part
	_since = 0.0
	_hold.let_go()
	_tell()

func _tell() -> void:
	var part := _chosen
	_model.tint = RCTiers.colour(RCTiers.tier_of(part))
	_model.show_part(part)
	_tiers.show_tier(RCTiers.tier_of(part), func(tier: int) -> bool: return RCStash.is_known(RCTiers.at(RCTiers.part_of(part), tier)), RCTiers.part_of(part))
	var state: int = RCStash.state(part)
	_about.text = RCInventory.about(part)
	var small := 17
	while small > 15 and RCUi.font(500).get_multiline_string_size(_about.text, HORIZONTAL_ALIGNMENT_LEFT, LONG, small).y > 92.0:
		small -= 1
	_about.add_theme_font_size_override("font_size", small)
	_about.position = Vector2(EDGE, 712 if _tiers.visible else 656)
	_about.size = Vector2(LONG, 100)
	_hold.visible = state in [RCStash.OPEN, RCStash.SHUT]
	var tier := RCTiers.tier_of(part)
	var from := RCStash.split(part)
	_hold.tier = tier if from[1] else tier - 1
	_hold.amount = RCStash.tech_cost(part)
	_hold.enough = state == RCStash.OPEN and RCStash.can_pay(part)
	_hold.says = "Hold to unlock" if _hold.enough else "Not enough points"
	if state == RCStash.SHUT:
		_hold.says = "Needs " + RCTiers.named(RCStash.after(part))
	_either = "Tier %d or tier %d points will do" % [tier - 1, tier] if _hold.visible and tier > 1 else ""
	_next.visible = state in [RCStash.KNOWN, RCStash.MADE] and not RCStash.is_endless(part)
	_points.queue_redraw()
	_panel.queue_redraw()

func _learn() -> void:
	var more: Array = RCStash.WITH.get(_chosen, []) if RCStash.sealed.has(_chosen) else []
	if not RCStash.learn(_chosen):
		return
	for one: int in more:
		_parts[one].fill = 0.0
		_show_state(one)
	var place := _place_of(_chosen)
	if place == _chosen:
		_parts[place].fill = 0.0
	else: # it's drawn already
		_parts[place].flash = 1.0
		RCSound.menu("set")
	_show_state(place)
	RCSound.play("nano_grow_1", RCSound.BAY, 0.5, 0.8)

# --- Moving ---

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	delta = minf(delta, 0.05)
	_time += delta
	_since += delta
	var looks := [minf(_since, 0.4), RCGamepad.used, RCKeys.version]
	if looks != _looked:
		_looked = looks
		_panel.queue_redraw()
	if _full != (RCSettings.value("tree") == "full"): # they've just changed it
		_lay_out()
		_place()
		_tell()
	if _version != RCStash.version:
		_version = RCStash.version
		for part: int in _parts:
			var was: int = _parts[part].state
			if _parts[part].says != _what_it_says(part): # drawing them all at once is slow
				_show_state(part)
			if was == RCStash.SHUT and _parts[part].state == RCStash.OPEN:
				_parts[part].flash = 1.0
		_tell()
	var soon := 1.0 - exp(-9.0 * delta)
	_at = _at.lerp(_at_to, soon)
	_zoom = lerpf(_zoom, _zoom_to, soon)
	var view := Vector3(_at.x, _at.y, _zoom)
	if _seen.distance_to(view) > 0.0002 or not _seen.is_finite():
		_seen = view
		_redraw_lines = true
		_dirty = 2
		_paper_layer.queue_redraw()
	for studio: SubViewport in [_metal, _shapes]:
		var camera := studio.get_camera_3d()
		camera.size = size.y / (_zoom * _by) * K
		var middle := _from(size / 2.0)
		camera.transform = Transform3D(Basis(), Vector3(middle.x * K, -middle.y * K, 10.0))
	for part: int in _parts:
		_move_part(part, delta)
	_metal.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_shapes.render_target_update_mode = SubViewport.UPDATE_ONCE if _redraw_lines else SubViewport.UPDATE_DISABLED
	_redraw_lines = false
	_slide()
	if _over != _lit:
		for part: int in [_over, _lit]:
			if part >= 0:
				_parts[part].back.queue_redraw()
		_lit = _over
	if _dirty > 0:
		_dirty -= 1
		_line_layer.queue_redraw()
		_metal_layer.queue_redraw()
	_cables_in -= delta
	if _cables_in <= 0.0:
		_cables_in = 1.0 / 60.0
		_cable_layer.queue_redraw()
		_clamp_layer.queue_redraw()

func _move_part(part: int, delta: float) -> void:
	var one: Dictionary = _parts[part]
	if one.flash > 0.0 or one.fill >= 0.0:
		_dirty = 2
		_redraw(one)
	one.flash = move_toward(one.flash, 0.0, delta * 1.2)
	var looked := part == _over or part == _place_of(_chosen)
	if one.metal.visible or looked: # the drawings only turn when they're looked at
		one.turn.rotation.y += delta * (0.9 if looked else 0.28)
		if one.lines.visible:
			_redraw_lines = true
	if one.fill >= 0.0:
		one.fill += delta / FILLING
		if one.fill >= 1.0:
			one.fill = -1.0
			one.flash = 1.0
			_show_state(part)
			RCSound.menu("set")
			RCSound.play("build_place_1", RCSound.BAY, 0.6, 0.7)
	var piece: MeshInstance3D = one.moving
	if piece and one.metal.visible:
		if RCTiers.part_of(part) == Part.WHEEL: # it rolls round its axle: the way it's thinnest
			var box := piece.mesh.get_aabb()
			var axle := Vector3.ZERO
			axle[box.size.min_axis_index()] = 1.0
			var turned := Basis(axle, _time * 1.6)
			piece.transform = Transform3D(turned, box.get_center() - turned * box.get_center())
		else:
			piece.rotation = Vector3(-0.22 + 0.22 * sin(_time * 0.9 + part), 0.75 * sin(_time * 0.6 + part * 2.0), 0)

# --- Drawing ---

func _draw_cables() -> void:
	for part: int in _spots:
		if RCStash.after(part) >= 0 and _parts[part].state != RCStash.SHUT:
			_draw_cable(part)

func _draw_wires() -> void:
	var dashes := PackedVector2Array()
	var long := 18.0 * _drawn
	var z := _drawn
	for part: int in _spots:
		if RCStash.after(part) < 0:
			continue
		var path := _path(part)
		if _parts[part].state != RCStash.SHUT:
			_wire_layer.draw_polyline(path, Color(0, 0, 0, 0.5), 17.0 * z, true)
			_wire_layer.draw_polyline(path, Color(0.15, 0.18, 0.205), 13.0 * z, true)
			_wire_layer.draw_polyline(path, Color(0.04, 0.05, 0.06), 6.5 * z, true)
			if _parts[part].state != RCStash.OPEN:
				_wire_layer.draw_polyline(path, Color(RCUi.CYAN, 0.12), 20.0 * z, true)
				_wire_layer.draw_polyline(path, Color(RCUi.CYAN, 0.62), 4.0 * z, true)
			continue
		var many := maxi(int(_length(path) / long), 1)
		for i in many:
			var dash := _stretch(path, (i + 0.0) / many, (i + 0.5) / many)
			for j in dash.size() - 1:
				dashes.append_array([dash[j], dash[j + 1]])
	if dashes:
		_wire_layer.draw_multiline(dashes, Color(GREY, 0.42), 1.5 * _by, true)

func _draw_paper() -> void:
	var on := _paper_layer
	on.draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var step := 50.0
	var from := (_from(Vector2.ZERO) / step).floor()
	var to := (_from(size) / step).ceil()
	var thin := PackedVector2Array()
	var bold := PackedVector2Array()
	for x in range(int(from.x), int(to.x) + 1):
		var into := bold if x % 5 == 0 else thin
		into.append_array([Vector2(_to(Vector2(x * step, 0)).x, 0), Vector2(_to(Vector2(x * step, 0)).x, size.y)])
		if x % 5 == 0: bold = into
		else: thin = into
	for y in range(int(from.y), int(to.y) + 1):
		var into := bold if y % 5 == 0 else thin
		into.append_array([Vector2(0, _to(Vector2(0, y * step)).y), Vector2(size.x, _to(Vector2(0, y * step)).y)])
		if y % 5 == 0: bold = into
		else: thin = into
	on.draw_multiline(thin, Color(RCUi.CYAN, 0.035))
	on.draw_multiline(bold, Color(RCUi.CYAN, 0.080))
	# Circles struck from the seat, as if it were all drawn round it.
	var middle := _to(Vector2.ZERO)
	var z := _zoom * _by
	for ring: Array in [[165.0, 0.42], [235.0, 0.20], [520.0, 0.18], [830.0, 0.14]]:
		var r: float = ring[0] * z
		on.draw_arc(middle, r, 0.0, TAU, 128, Color(RCUi.CYAN, ring[1]), 1.2, true)
		var ticks := PackedVector2Array()
		for i in 72:
			var way := Vector2.from_angle(TAU * i / 72.0)
			ticks.append(middle + way * r)
			ticks.append(middle + way * (r + (11.0 if i % 6 == 0 else 5.0) * z))
		on.draw_multiline(ticks, Color(RCUi.CYAN, ring[1] * 1.3))
	for system: Array in SYSTEMS if _full else COMPACT_SYSTEMS:
		var big := roundi(44.0 * z)
		if big > 6:
			var wide := RCUi.font(650).get_string_size(system[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
			var at := _to(system[1]) - Vector2(wide / 2.0, 0)
			on.draw_rect(Rect2(at - Vector2(24, 33) * z, Vector2(8, 34) * z), RCUi.AMBER)
			on.draw_string(RCUi.font(650), at, system[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(0.72, 0.78, 0.82))
	# It's darker towards the edges.
	var dark := Color(0, 0, 0, 0.42)
	var clear := Color(0, 0, 0, 0)
	var edge := 210.0 * _by
	on.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, edge), Vector2(0, edge)]), RCUi.shade(dark, clear))
	on.draw_polygon(PackedVector2Array([Vector2(0, size.y - edge), Vector2(size.x, size.y - edge), size, Vector2(0, size.y)]), RCUi.shade(clear, dark))

## Straight there, or in the compact tree along, then on the slant, then along again, like the wiring in the walls.
func _path(part: int) -> PackedVector2Array:
	var a: Vector2 = _spots[_place_of(RCStash.after(part))]
	var b: Vector2 = _spots[part]
	var gap := b - a
	var path := PackedVector2Array([a])
	if not _full and absf(gap.x) > 1.0 and absf(gap.y) > 1.0:
		var slant := minf(absf(gap.x), absf(gap.y))
		var straight := gap - gap.sign() * slant
		var first := 0.62 # most of it before the bend, so it's clear of the box it came from
		path.append(a + straight * first)
		path.append(a + straight * first + gap.sign() * slant)
	path.append(b)
	for i in path.size():
		path[i] *= _drawn
	return path

static func _length(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	return total

## The stretch of it between two shares of its length.
static func _stretch(path: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	var whole := _length(path)
	var a := clampf(from, 0.0, 1.0) * whole
	var b := clampf(to, 0.0, 1.0) * whole
	var made := PackedVector2Array()
	var done := 0.0
	for i in path.size() - 1:
		var long := path[i].distance_to(path[i + 1])
		if long > 0.01 and done + long > a and done < b:
			if made.is_empty():
				made.append(path[i].lerp(path[i + 1], clampf((a - done) / long, 0.0, 1.0)))
			made.append(path[i].lerp(path[i + 1], clampf((b - done) / long, 0.0, 1.0)))
		done += long
	return made if made.size() > 1 and _length(made) > 0.5 else PackedVector2Array()

func _draw_cable(part: int) -> void:
	var one: Dictionary = _parts[part]
	var path := _path(part)
	var z := _drawn
	if one.state == RCStash.OPEN:
		var charge := _hold.charge if part == _place_of(_chosen) else 0.0
		_cable_layer.draw_polyline(path, Color(RCUi.AMBER, 0.50 + 0.16 * sin(_time * 3.0) + 0.6 * one.flash), 2.2 * z, true)
		var full := _stretch(path, 0.0, charge) if charge > 0.0 else PackedVector2Array()
		if full:
			_cable_layer.draw_polyline(full, Color(RCUi.CYAN, 0.35), 15.0 * z, true)
			_cable_layer.draw_polyline(full, RCUi.CYAN.lightened(0.5), 5.0 * z, true)
		return
	for i in 2: # power going out along it
		var at := fposmod(_time * 0.34 + i * 0.5 + part * 0.137, 1.0) * 1.12
		var pulse := _stretch(path, at - 0.12, at)
		if pulse:
			_cable_layer.draw_polyline(pulse, Color(0.85, 0.98, 1.0, 0.95), 5.0 * z, true)

## A place in a box, by how far along and down it is: they lean.
static func _spot(x: float, y: float) -> Vector2:
	return Vector2(x + LEAN * y / BOX, y)

static func _bay(from: float, to: float, top: float, bottom: float, z: float) -> PackedVector2Array:
	return PackedVector2Array([_spot(from, top) * z, _spot(to, top) * z, _spot(to, bottom) * z, _spot(from, bottom) * z])

## What its lights are: its tier's colour once it's unlocked, amber if it could be.
func _light_of(part: int) -> Color:
	var state: int = _parts[part].state
	if state == RCStash.OPEN:
		return RCUi.AMBER
	return GREY if state == RCStash.SHUT else RCTiers.colour(RCTiers.tier_of(part)) if _full else RCUi.CYAN

func _draw_box(part: int) -> void:
	var one: Dictionary = _parts[part]
	var on: Node2D = one.back
	var z: float = one.drawn
	var paint := _light_of(part)
	var known: bool = one.state in [RCStash.MADE, RCStash.KNOWN]
	var lit: float = (0.22 if known else 0.13 if one.state == RCStash.OPEN else 0.05) + 0.20 * float(part == _over) + 0.5 * one.flash
	on.draw_colored_polygon(_bay(-6.0, BOX - LEAN + 6.0, -6.0, BOX + 6.0, z), Color("0a0f13")) # so the cables stop short of it
	on.draw_polygon(_bay(0, BOX - LEAN, 0, BOX, z), RCUi.shade(Color("12161a"), Color("14181c").lerp(paint, lit)))
	on.draw_texture_rect(RCPartTile.glow(), Rect2(Vector2(4, 4) * z, Vector2(BOX - 8.0, BOX - FOOT - 6.0) * z), false, Color(paint, lit * 1.3))

## A part's piece of a studio's picture. `cut` keeps what's above or below that share of it.
func _draw_piece(on: Control, studio: SubViewport, part: int, color: Color, top := 0.0, bottom := 1.0) -> void:
	var box := _box_of(part)
	var piece := Rect2(box.position + Vector2(2, 2 + box.size.y * 0.80 * top), Vector2(box.size.x - 4, maxf(box.size.y * 0.80 * (bottom - top) - 2, 0.0))).intersection(Rect2(Vector2.ZERO, size))
	if piece.has_area():
		on.draw_texture_rect_region(studio.get_texture(), piece, Rect2(piece.position * studio.size.x / size.x, piece.size * studio.size.x / size.x), color)

func _draw_lines() -> void:
	for part: int in _spots:
		var one: Dictionary = _parts[part]
		if one.lines.visible:
			var open: bool = one.state == RCStash.OPEN
			var color := Color(0.62, 0.90, 1.0, 0.95) if open or one.fill >= 0.0 else Color(0.40, 0.58, 0.68, 0.62)
			_draw_piece(_line_layer, _shapes, part, color, 0.0, 1.0 - one.fill if one.fill >= 0.0 else 1.0)

func _draw_metal() -> void:
	for part: int in _spots:
		var one: Dictionary = _parts[part]
		if one.metal.visible:
			_draw_piece(_metal_layer, _metal, part, Color.WHITE, 1.0 - one.fill if one.fill >= 0.0 else 0.0, 1.0)

func _draw_plate(part: int) -> void:
	var one: Dictionary = _parts[part]
	var on: Node2D = one.top
	var z: float = one.drawn
	var wide := BOX - LEAN
	var floor_ := BOX - FOOT
	var type := RCTiers.part_of(part)
	var tier := RCTiers.tier_of(part)
	var known: bool = one.state in [RCStash.MADE, RCStash.KNOWN]
	var open: bool = one.state == RCStash.OPEN
	var paint := _light_of(part)
	if one.fill >= 0.0: # the line it's filled in up to
		var y: float = floor_ * (1.0 - one.fill)
		on.draw_polygon(_bay(0, wide, y, minf(y + 34.0, floor_), z), RCUi.shade(Color(RCUi.CYAN, 0.5), Color(RCUi.CYAN, 0)))
		on.draw_line(_spot(-5, y) * z, _spot(wide + 5, y) * z, RCUi.CYAN.lightened(0.6), 3.0 * z)
	# Its foot: which tier it is, and what it costs or how many there are.
	on.draw_polygon(_bay(0, wide, floor_, BOX, z), RCUi.shade(Color(0.03, 0.038, 0.046, 0.94), Color(0.045, 0.055, 0.066, 0.94).lerp(paint, 0.16)))
	var middle := (floor_ + BOX) / 2.0 - 1.0
	var end := _spot(wide - 12.0, middle).x
	var near := not _full or z > 0.7 # far off only the first of a row says what they all are
	var first := part == RCTiers.first(RCTiers.head(type))
	var big := maxi(roundi((21.0 if near else 26.0) * z), 7)
	if not known:
		var price: int = RCStash.tech_cost(part)
		var long := RCCoin.price_width(price, big)
		RCCoin.price(on, RCCoin.TECH, price, Vector2(end * z - long, middle * z), big, RCUi.AMBER.lightened(0.2) if open else Color(0.50, 0.58, 0.63), 1.0 if open else 0.25, tier)
	elif one.fill < 0.0 and _full and not RCStash.is_endless(part):
		var spare := RCStash.spare(part) # what's on a robot doesn't count
		var says := "x%d" % spare
		var long := RCUi.font(700).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		on.draw_string(RCUi.font(700), Vector2(end * z - long, middle * z + big * 0.36), says, HORIZONTAL_ALIGNMENT_LEFT, -1, big, RCUi.CYAN if spare else RCUi.AMBER)
	if (_full or tier > 1 and not known) and part != Part.PILOT:
		on.draw_string(RCUi.font(750), Vector2(_spot(13.0, middle).x * z, middle * z + big * 0.36), str(tier), HORIZONTAL_ALIGNMENT_LEFT, -1, big, RCTiers.colour(tier).lightened(0.15) if known or open else RCTiers.colour(tier).darkened(0.2))
	if known and one.fill < 0.0 and not _full and part != Part.PILOT: # its tiers: lit once they're unlocked, and the next one's outlined
		for its in range(tier, RCTiers.COUNT + 1):
			var state := RCStash.state(RCTiers.at(type, its))
			var from := 14.0 + 28.0 * (its - 1)
			var light := _bay(from, from + 22.0, middle - 5.0, middle + 5.0, z)
			on.draw_colored_polygon(light, RCTiers.colour(its) if state in [RCStash.MADE, RCStash.KNOWN] else Color(0.13, 0.17, 0.20))
			if state == RCStash.OPEN:
				light.append(light[0])
				on.draw_polyline(light, RCTiers.colour(its), maxf(1.5 * z, 1.0), true)
	if near or first: # and its name along the top
		var named: String = RCGrid.NAMES[type]
		var size_ := maxi(roundi((22.0 if near else 28.0) * z), 7)
		while size_ > 6 and RCUi.font(600).get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x > (wide - 18.0) * z:
			size_ -= 1
		on.draw_string(RCUi.font(600), _spot(12, 29) * z, named, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, Color.WHITE if known or open else Color(0.62, 0.69, 0.74))
	# The light along it, and its edge.
	var shine := 0.35 if one.state == RCStash.SHUT else 0.8
	on.draw_colored_polygon(_bay(0, wide, BOX - 5.0, BOX, z), Color(paint, shine))
	if open:
		var edge := _bay(0, wide, 0, BOX, z)
		edge.append(edge[0])
		on.draw_polyline(edge, Color(RCUi.AMBER, 0.75), 2.5 * z, true)
	if one.flash > 0.0:
		var out: float = 7.0 + (1.0 - one.flash) * 34.0
		var ring := _bay(-out, wide + out, -out, BOX + out, z)
		ring.append(ring[0])
		on.draw_polyline(ring, Color(RCUi.CYAN if known else RCUi.AMBER, one.flash), 3.0 * z, true)

## How many tech points they have of each tier, along the top. The two that what's chosen can be paid for with are lit, and the one their robot earns says so.
func _draw_points() -> void:
	var cut := 17.0
	var long := (SLOT - 11.0) * RCTiers.COUNT + 11.0
	_points.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(long - cut, 0), Vector2(long, PURSE.y), Vector2(0, PURSE.y)]), Color("0a0f13"))
	for tier in range(1, RCTiers.COUNT + 1):
		var x := (SLOT - 11.0) * (tier - 1)
		var color := RCTiers.colour(tier)
		var many := RCStash.points(tier)
		var chosen := RCTiers.tier_of(_chosen) - tier in [0, 1]
		var band := func(top: float, bottom: float) -> PackedVector2Array:
			var a := cut * top / PURSE.y
			var b := cut * bottom / PURSE.y
			var first := float(tier > 1)
			return PackedVector2Array([Vector2(x + a * first, top), Vector2(x + SLOT - cut + a, top), Vector2(x + SLOT - cut + b, bottom), Vector2(x + b * first, bottom)])
		_points.draw_polygon(band.call(0.0, PURSE.y), RCUi.shade(Color("12161a"), Color("171c20").lerp(color, 0.30 if chosen else 0.05)))
		_points.draw_colored_polygon(band.call(PURSE.y - (5.0 if chosen else 3.0), PURSE.y), Color(color, 1.0 if chosen else 0.4))
		RCCoin.draw(_points, RCCoin.TECH, Vector2(x + 48, 37), 19.0, 1.0 if many else 0.3, tier) # its tier's number is on it
		var says := RCCoin.spaced(many)
		var big := 25
		while big > 11 and RCUi.font(650).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > 66.0:
			big -= 1
		var up := 8.0 if tier == earns else 0.0
		_points.draw_string(RCUi.font(650), Vector2(x + 79, 37 - up + big * 0.36), says, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(1, 1, 1, 1.0 if many else 0.45))
		if tier == earns:
			_points.draw_string(RCUi.font(550), Vector2(x + 79, 58), "Earning", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, LAMP)

## The edge of the chosen one lit up, and of what's pointed at a little.
func _draw_clamps() -> void:
	var here := _place_of(_chosen)
	if _over >= 0 and _over != here:
		_draw_edge(_over, 0.45)
	_draw_edge(here, 0.88 + 0.12 * sin(_time * 4.0))

func _draw_edge(part: int, lit: float) -> void:
	var box := _drawn_box(part)
	var z := box.size.x / BOX
	var edge := _bay(-2.0, BOX - LEAN + 2.0, -2.0, BOX + 2.0, z)
	edge.append(edge[0])
	for i in edge.size():
		edge[i] += box.position
	_clamp_layer.draw_polyline(edge, Color(1, 1, 1, 0.9 * lit), 5.0 * z, true) # amber's for what could be unlocked
