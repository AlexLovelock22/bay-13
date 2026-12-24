class_name RCBlueprints
extends Control
## The tech tree: one big engineering drawing with the pilot seat in the middle and everything else wired to it. What you haven't
## unlocked is only lines. Holding down on something you can afford sends power down its cable, and the drawing fills in with the
## real part. Drag to look round it, wheel to go closer. Each part's tiers branch outwards from it, or with the
## compact tree (a setting) they're lights over its name, and are unlocked one after another from the panel.

signal go(tab: String, part: int)

var earns := 1: ## Which tier of tech points their robot would earn.
	set(to):
		if earns != to:
			earns = to
			_points.queue_redraw()

const Part = RCGrid.Part
const COMPACT := { # where each is on the compact drawing
	Part.PILOT: Vector2(0, 0),
	Part.CUBE: Vector2(0, -290), Part.WEDGE: Vector2(-290, -400), Part.CORNER: Vector2(-600, -400), Part.INNER_CORNER: Vector2(-290, -650),
	Part.ROD_2: Vector2(290, -400), Part.ROD_3: Vector2(600, -400), Part.ROD_4: Vector2(910, -400), Part.ROD_ELBOW: Vector2(290, -650),
	Part.WHEEL: Vector2(-350, -70), Part.LEG: Vector2(-670, -70), Part.HOVER: Vector2(-350, 190), Part.MINI_THRUSTER: Vector2(-670, 190),
	Part.LASER: Vector2(350, 0), Part.PLASMA: Vector2(670, 0), Part.RAIL: Vector2(990, 0),
	Part.NANO: Vector2(350, 310), Part.TESLA: Vector2(670, 310),
}
const COMPACT_SYSTEMS := [["STRUCTURE", Vector2(0, -585)], ["MOVEMENT", Vector2(-670, 345)], ["WEAPONS", Vector2(760, 165)], ["SUPPORT", Vector2(130, 335)]]
const COMPACT_AREA := Rect2(-1110, -770, 2220, 1210)
## With every tier on it: where each of a part's tiers is, from its first. They curve out from the seat, and there's more room between
## them the further out they are, as that's where the parts that come later start.
const BRANCHES := {
	Part.CUBE: [Vector2(-150, -320), Vector2(-495, -235), Vector2(-955, -225), Vector2(-1320, -245), Vector2(-1690, -255)],
	Part.WEDGE: [Vector2(-440, -520), Vector2(-715, -605), Vector2(-990, -685), Vector2(-1260, -745), Vector2(-1530, -810)],
	Part.CORNER: [Vector2(-330, -790), Vector2(-585, -855), Vector2(-835, -930), Vector2(-1085, -1005), Vector2(-1330, -1090)],
	Part.INNER_CORNER: [Vector2(-730, -380), Vector2(-985, -455), Vector2(-1240, -480), Vector2(-1500, -500), Vector2(-1760, -520)],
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
const SYSTEMS := [["STRUCTURE", Vector2(60, -790)], ["MOVEMENT", Vector2(-560, 945)], ["WEAPONS AND SUPPORT", Vector2(215, 945)]]
const AREA := Rect2(-1868, -1188, 3736, 2376)
const BOX := 196.0 # each part's square
const K := 0.01 # metres to one of those
const POINTS := Vector2(378, 226) # the plate the tech points are on
const PAPER := Color(0.022, 0.066, 0.094)
const FILLING := 1.15 # seconds for one to fill in
const AT_ONCE := 8 # boxes drawn again in one frame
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
var _panel := RCPlate.new()
var _name := RCUi.text(28, Color.WHITE, 700)
var _where := RCUi.text(15, RCUi.CYAN, 700)
var _about := RCUi.text(16, RCInventory.QUIET)
var _stats: Array[Label] = []
var _hold := RCHold.new()
var _next: Button
var _test := HBoxContainer.new()
var _points := Control.new() # how many tech points there are of each tier
var _chosen: int = Part.PILOT # its kind: the part and its tier
var _tiers := RCTierRow.new(58.0)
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
var _boxes := {}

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
	var one := { turn = turn, metal = Node3D.new(), lines = Node3D.new(), moving = null, state = RCStash.state(part), fill = -1.0, flash = 0.0, drawn = maxf(_drawn, 0.1), back = Node2D.new(), top = Node2D.new() }
	for layer: Array in [[_box_layer, one.back, _draw_box], [_top_layer, one.top, _draw_plate]]:
		layer[0].add_child(layer[1])
		layer[1].draw.connect(layer[2].bind(part))
		layer[1].position = _spots[part] - Vector2.ONE * BOX / 2.0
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

func _show_state(part: int) -> void:
	var one: Dictionary = _parts[part]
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
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 320
	rows.add_theme_constant_override("separation", 8)
	_panel.add_child(rows)
	rows.add_child(_where)
	rows.add_child(_name)
	rows.add_child(_tiers)
	_tiers.picked.connect(func(tier: int) -> void:
		_choose(RCTiers.at(RCTiers.part_of(_chosen), tier))
		_look_at(_place_of(_chosen)))
	_about.custom_minimum_size = Vector2(320, 0)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_about)
	for named: String in ["CPU", "Robo ranking", "Health", "Weight"]:
		var row := HBoxContainer.new()
		rows.add_child(row)
		var label := RCUi.text(16, RCInventory.QUIET)
		label.text = named
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(label)
		var says := RCUi.text(16, Color.WHITE, 600)
		row.add_child(says)
		_stats.append(says)
	_hold.kind = RCCoin.TECH
	_hold.done.connect(_learn)
	rows.add_child(_hold)
	_next = RCSettings._button(rows, "", func() -> void: go.emit("forge", _chosen))
	_next.custom_minimum_size.y = 46
	_next.add_theme_font_size_override("font_size", 17)
	RCSettings._paint(_next, true)
	RCForge.make_test_row(self, _test)
	add_child(_points)
	_points.size = POINTS
	_points.mouse_filter = MOUSE_FILTER_IGNORE
	_points.draw.connect(_draw_points)

# --- Coming and going ---

func open(part := -1) -> void:
	_version = -1
	if part >= 0:
		_chosen = part
	show()
	_place()
	_zoom = _zoom_to * 1.55
	_at = _spots[_place_of(_chosen)] * 0.6
	modulate.a = 0.0
	RCUi.move(self, Tween.TRANS_LINEAR).tween_property(self, "modulate:a", 1.0, 0.16)
	_choose(_chosen, true)
	_panel.arrive()

func close() -> void:
	_hold.let_go()
	_dragging = false
	for part: int in _parts: # whatever was filling in is done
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
	_panel.scale = Vector2.ONE * _by
	_panel.position = Vector2(size.x - (_panel.size.x + 22.0) * _by, 112.0 * _by)
	_test.scale = Vector2.ONE * _by
	_test.position = Vector2(_panel.position.x if _full else 22.0 * _by, size.y - 52.0 * _by) # clear of the boxes
	_points.scale = Vector2.ONE * _by
	_points.position = Vector2(size.x - (POINTS.x + 22.0) * _by, size.y - (POINTS.y + 66.0) * _by)
	for studio: SubViewport in [_metal, _shapes]:
		studio.size = Vector2i(size) * (2 if studio == _shapes else 1)
	_fit()
	_redraw_lines = true
	_dirty = 2
	_paper_layer.queue_redraw()

func _view() -> Rect2: # the part of the screen the drawing's looked at in
	return Rect2(0, 70.0 * _by, size.x - 420.0 * _by, size.y - 90.0 * _by)

func _fit() -> void:
	_zoom_to = minf(_view().size.x / _area().size.x, _view().size.y / _area().size.y) / _by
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
	var left := AT_ONCE
	for part: int in _parts:
		var one: Dictionary = _parts[part]
		if one.drawn != _drawn and left > 0:
			left -= 1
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
				_zoom_to = clampf(_zoom_to * (1.14 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.14), 0.3, 2.2)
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
	_hold.let_go()
	_tell()

func _tell() -> void:
	var part := _chosen
	_tiers.show_tier(RCTiers.tier_of(part), func(tier: int) -> bool: return RCStash.is_known(RCTiers.at(RCTiers.part_of(part), tier)), RCTiers.part_of(part))
	var state: int = RCStash.state(part)
	_where.text = ["UNLOCKED", "UNLOCKED", "READY TO UNLOCK", "LOCKED"][state]
	_where.add_theme_color_override("font_color", [RCUi.CYAN, RCUi.HAZARD, RCUi.AMBER, GREY][state])
	_name.text = RCTiers.named(part).to_upper()
	_about.text = RCInventory.about(part)
	_stats[0].text = str(RCTiers.cpu(part))
	_stats[1].text = "+" + RCTiers.says_rank(RCTiers.rank(part))
	_stats[2].text = str(roundi(RCTiers.health(part)))
	_stats[3].text = "%d kg" % RCTiers.mass(part)
	_hold.visible = state in [RCStash.OPEN, RCStash.SHUT]
	_hold.amount = RCStash.tech_cost(part)
	_hold.tier = RCTiers.tier_of(part)
	_hold.enough = state == RCStash.OPEN and RCStash.can_pay(part)
	_hold.says = "HOLD TO UNLOCK" if _hold.enough else "NOT ENOUGH T%d" % _hold.tier
	if state == RCStash.SHUT:
		_hold.says = "NEEDS " + RCTiers.named(RCStash.after(part)).to_upper()
	_next.visible = state in [RCStash.KNOWN, RCStash.MADE] and not RCStash.is_endless(part)
	_next.text = "PRINT IT IN THE FORGE"
	_panel.reset_size()
	_points.queue_redraw()

func _learn() -> void:
	if not RCStash.learn(_chosen):
		return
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
	if _full != (RCSettings.value("tree") == "full"): # they've just changed it
		_lay_out()
		_place()
		_tell()
	if _version != RCStash.version:
		_version = RCStash.version
		for part: int in _parts:
			var was: int = _parts[part].state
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
	on.draw_multiline(thin, Color(RCUi.CYAN, 0.050))
	on.draw_multiline(bold, Color(RCUi.CYAN, 0.115))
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
			on.draw_string(RCUi.font(700), _to(system[1]) - Vector2(400.0 * z, 0), system[0], HORIZONTAL_ALIGNMENT_CENTER, 800.0 * z, big, Color(RCUi.CYAN, 0.24))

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

func _style(back: Color, border: Color, wide: float) -> StyleBoxFlat:
	var key := [back, border, roundi(wide)]
	if not _boxes.has(key):
		if _boxes.size() > 60:
			_boxes.clear()
		var made := RCUi.box(back, border, 0, roundi(wide * 0.11))
		made.set_border_width_all(maxi(roundi(wide * 0.011), 1))
		if back.a > 0.0:
			made.shadow_color = Color(0, 0, 0, 0.35)
			made.shadow_size = roundi(wide * 0.05)
		_boxes[key] = made
	return _boxes[key]

func _draw_box(part: int) -> void:
	var one: Dictionary = _parts[part]
	var box := Rect2(Vector2.ZERO, Vector2.ONE * BOX * one.drawn) # it's where its box is already
	var known: bool = one.state in [RCStash.MADE, RCStash.KNOWN]
	var own := RCTiers.colour(RCTiers.tier_of(part)) if _full and part >= RCTiers.STEP else RCUi.CYAN # its tier's
	var border: Color = Color(own, 0.8) if known else RCUi.AMBER.darkened(0.15) if one.state == RCStash.OPEN else Color(GREY, 0.45)
	var back := Color(0.050, 0.072, 0.088) if known else Color(0.022, 0.056, 0.080)
	one.back.draw_style_box(_style(back, border, box.size.x), box)
	var glow := 0.16 if known else 0.05 if one.state == RCStash.OPEN else 0.0
	glow += 0.5 * one.flash + 0.10 * float(part == _over)
	if glow > 0.0: # light coming up from the name plate
		var tint := own if known else RCUi.AMBER
		var low := box.end.y - box.size.y * 0.23
		one.back.draw_polygon(PackedVector2Array([Vector2(box.position.x + 2, box.position.y + box.size.y * 0.2), Vector2(box.end.x - 2, box.position.y + box.size.y * 0.2), Vector2(box.end.x - 2, low), Vector2(box.position.x + 2, low)]),
			PackedColorArray([Color(tint, 0), Color(tint, 0), Color(tint, glow), Color(tint, glow)]))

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
	var box := Rect2(Vector2.ZERO, Vector2.ONE * BOX * one.drawn) # it's where its box is already
	var z := box.size.x / BOX
	var its_tier := RCTiers.tier_of(part)
	var known: bool = one.state in [RCStash.MADE, RCStash.KNOWN]
	if one.fill >= 0.0: # the line it's filled in up to
		var y: float = box.position.y + box.size.y * 0.80 * (1.0 - one.fill)
		on.draw_rect(Rect2(box.position.x - 5 * z, y - 1.5 * z, box.size.x + 10 * z, 3 * z), RCUi.CYAN.lightened(0.6))
		on.draw_polygon(PackedVector2Array([Vector2(box.position.x, y), Vector2(box.end.x, y), Vector2(box.end.x, y + 34 * z), Vector2(box.position.x, y + 34 * z)]), PackedColorArray([Color(RCUi.CYAN, 0.5), Color(RCUi.CYAN, 0.5), Color(RCUi.CYAN, 0), Color(RCUi.CYAN, 0)]))
	# Its name: on armour once it's unlocked, only written till then.
	var plate := Rect2(box.position.x + 2 * z, box.end.y - 41 * z, box.size.x - 4 * z, 39 * z)
	var cut := 19.0 * z
	var shape := PackedVector2Array([plate.position, Vector2(plate.end.x, plate.position.y), Vector2(plate.end.x, plate.end.y - cut), plate.end - Vector2(cut, 0), Vector2(plate.position.x, plate.end.y)])
	on.draw_colored_polygon(shape, RCUi.ARMOUR.darkened(0.06) if known else Color(0.04, 0.075, 0.10))
	on.draw_line(plate.position, Vector2(plate.end.x, plate.position.y), (RCTiers.colour(its_tier) if _full and its_tier > 1 else RCUi.CYAN) if known else Color(RCUi.AMBER, 0.6) if one.state == RCStash.OPEN else Color(GREY, 0.4), 2.0 * z)
	var ink := RCUi.INK if known else Color(0.86, 0.93, 0.96) if one.state == RCStash.OPEN else Color(0.50, 0.60, 0.66)
	var type := RCTiers.part_of(part)
	var named: String = RCGrid.NAMES[type].to_upper() if part == RCTiers.first(RCTiers.head(type)) else "T%d" % its_tier # the first of the row says what they all are
	var big := maxi(roundi((22.0 if _full else 19.0) * z), 9)
	var price: int = RCStash.tech_cost(part)
	var room := plate.size.x - 16 * z
	if not known:
		var wide := RCCoin.price_width(price, big)
		RCCoin.price(on, RCCoin.TECH, price, Vector2(plate.end.x - wide - 15 * z, plate.get_center().y), big, RCUi.AMBER.lightened(0.2) if one.state == RCStash.OPEN else ink, 1.0 if one.state == RCStash.OPEN else 0.25, its_tier)
		room -= wide + 12 * z
	while big > 7 and RCUi.font(700, 88).get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > room:
		big -= 1
	on.draw_string(RCUi.font(700, 88), Vector2(plate.position.x + 9 * z, plate.get_center().y + big * 0.36), named, HORIZONTAL_ALIGNMENT_LEFT, -1, big, ink)
	if one.state == RCStash.KNOWN and one.fill < 0.0: # but there are none
		var tag := "NONE YET"
		var small := maxi(roundi(13.0 * z), 8)
		var wide := RCUi.font(700).get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 16 * z
		on.draw_colored_polygon(PackedVector2Array([Vector2(box.end.x - wide, box.position.y), Vector2(box.end.x, box.position.y), Vector2(box.end.x, box.position.y + 22 * z), Vector2(box.end.x - wide + 11 * z, box.position.y + 22 * z)]), RCUi.HAZARD)
		on.draw_string(RCUi.font(700), Vector2(box.end.x - wide + 11 * z, box.position.y + 11 * z + small * 0.36), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, small, RCUi.INK)
	elif one.state == RCStash.MADE and one.fill < 0.0:
		RCUi.bolt(on, Vector2(box.end.x - 13 * z, box.position.y + 13 * z), 4.5 * z)
	if known and one.fill < 0.0 and not _full and part != Part.PILOT: # its tiers: lit once they're unlocked, and the next one's outlined
		for tier in range(its_tier, RCTiers.COUNT + 1):
			var state := RCStash.state(RCTiers.at(type, tier))
			var light := Rect2(plate.position + Vector2((9 + 20 * (tier - 1)) * z, -13 * z), Vector2(16, 7) * z)
			on.draw_rect(light.grow(1.5 * z), Color(0, 0, 0, 0.6))
			on.draw_rect(light, RCTiers.colour(tier) if state in [RCStash.MADE, RCStash.KNOWN] else Color(0.13, 0.17, 0.20))
			if state == RCStash.OPEN:
				on.draw_rect(light, RCTiers.colour(tier), false, maxf(1.5 * z, 1.0))
	if its_tier > 1 and part == RCTiers.first(RCTiers.head(type)) and not (known and not _full): # it's not there from the start, so its name isn't enough
		on.draw_string(RCUi.font(700), plate.position + Vector2(9, -9) * z, "T%d" % its_tier, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(22.0 * z), 9), RCTiers.colour(its_tier) if one.state != RCStash.SHUT else ink)
	if one.flash > 0.0:
		on.draw_style_box(_style(Color.TRANSPARENT, Color(RCUi.CYAN if known else RCUi.AMBER, one.flash), box.size.x), box.grow((1.0 - one.flash) * 34.0 * z))

## How many tech points they have of each tier. The one that what's chosen costs is lit, and it says which their robot earns.
func _draw_points() -> void:
	RCUi.plate(_points, Rect2(Vector2.ZERO, POINTS), Color(RCUi.FRAME, 0.94), RCUi.EDGE, 16)
	RCUi.say(_points, "TECH POINTS", Vector2(24, 32), 15, RCInventory.QUIET, HORIZONTAL_ALIGNMENT_LEFT, 700)
	for tier in range(1, RCTiers.COUNT + 1):
		var y := 28.0 + 35.0 * tier
		var color := RCTiers.colour(tier)
		var many := RCStash.points(tier)
		var chosen := tier == RCTiers.tier_of(_chosen)
		if chosen:
			_points.draw_rect(Rect2(12, y - 16, POINTS.x - 24, 32), Color(color, 0.18))
			_points.draw_rect(Rect2(12, y - 16, 3, 32), color)
		RCUi.say(_points, "T%d" % tier, Vector2(26, y + 7), 19, color, HORIZONTAL_ALIGNMENT_LEFT, 700)
		RCCoin.price(_points, RCCoin.TECH, many, Vector2(66, y), 20, Color(1, 1, 1, 1.0 if many else 0.45), 1.0 if many else 0.3, tier)
		if tier == earns:
			RCUi.say(_points, "YOUR ROBOT EARNS THESE", Vector2(POINTS.x - 24, y + 5), 13, RCUi.AMBER, HORIZONTAL_ALIGNMENT_RIGHT, 700)

## Clamps round the chosen one, as in the inventory.
func _draw_clamps() -> void:
	for part: int in [_place_of(_chosen)] if _over == _place_of(_chosen) else [_place_of(_chosen), _over]:
		if part >= 0:
			_draw_clamp(part)

func _draw_clamp(part: int) -> void:
	var on := _clamp_layer
	var box := _drawn_box(part)
	var z := box.size.x / BOX
	var chosen := part == _place_of(_chosen)
	var hold := 1.0 if chosen else 0.5 if part == _over else 0.0
	if hold > 0.0:
		var out := lerpf(20.0, 8.0, hold) * z + (3.0 * sin(_time * 4.0) * z if chosen else 0.0) - _hold.charge * 6.0 * z * float(chosen)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var into := Vector2(1, 1) - corner * 2.0
			var at := box.position + box.size * corner - into * out
			on.draw_polyline(PackedVector2Array([at + Vector2(into.x * 24 * z, 0), at, at + Vector2(0, into.y * 24 * z)]), Color(RCUi.HAZARD if chosen else RCUi.CYAN, hold), 3.5 * z)
