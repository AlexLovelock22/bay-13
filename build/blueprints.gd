class_name RCBlueprints
extends Control
## The tech tree: one big engineering drawing with the pilot seat in the middle and everything else wired to it. What you haven't
## unlocked is only lines. Holding down on something you can afford sends power down its cable, and the drawing fills in with the
## real part. Drag to look round it, wheel to go closer.

signal go(tab: String, part: int)

const Part = RCGrid.Part
const SPOTS := { # where each is on the drawing
	Part.PILOT: Vector2(0, 0),
	Part.CUBE: Vector2(0, -290), Part.WEDGE: Vector2(-290, -400), Part.CORNER: Vector2(-600, -400), Part.INNER_CORNER: Vector2(-290, -650),
	Part.ROD_2: Vector2(290, -400), Part.ROD_3: Vector2(600, -400), Part.ROD_4: Vector2(910, -400), Part.ROD_ELBOW: Vector2(290, -650),
	Part.WHEEL: Vector2(-350, -70), Part.LEG: Vector2(-670, -70), Part.HOVER: Vector2(-350, 190), Part.MINI_THRUSTER: Vector2(-670, 190), Part.THRUSTER: Vector2(-990, 190),
	Part.LASER: Vector2(350, 0), Part.PLASMA: Vector2(670, 0), Part.RAIL: Vector2(990, 0),
	Part.NANO: Vector2(0, 310), Part.TESLA: Vector2(670, 310),
}
const SYSTEMS := [["STRUCTURE", Vector2(0, -585)], ["MOVEMENT", Vector2(-760, 345)], ["WEAPONS", Vector2(760, 165)], ["SUPPORT", Vector2(215, 335)]]
const AREA := Rect2(-1110, -770, 2220, 1210)
const BOX := 196.0 # each part's square
const K := 0.01 # metres to one of those
const PAPER := Color(0.022, 0.066, 0.094)
const FILLING := 1.15 # seconds for one to fill in
const GREY := Color(0.36, 0.47, 0.54)

var _parts := {} # part -> { turn, metal, lines, moving, state, fill, flash }
var _metal := _studio_of(1)
var _shapes := _studio_of(2)
var _world := World3D.new()
# Each is only drawn again when something on it changes.
var _paper_layer := Control.new()
var _cable_layer := Control.new()
var _box_layer := Control.new()
var _metal_layer := Control.new()
var _line_layer := Control.new()
var _top_layer := Control.new()
var _clamp_layer := Control.new()
var _dirty := 2 # frames left to draw the boxes again for
var _shown := [] # what they were last drawn for
var _cables_in := 0.0
var _panel := RCPlate.new()
var _name := RCUi.text(28, Color.WHITE, 700)
var _where := RCUi.text(15, RCUi.CYAN, 700)
var _about := RCUi.text(16, RCInventory.QUIET)
var _stats: Array[Label] = []
var _hold := RCHold.new()
var _next: Button
var _test := HBoxContainer.new()
var _chosen := Part.PILOT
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
	var shape := ShaderMaterial.new()
	shape.shader = preload("res://build/drawing_shape.gdshader")
	for part: int in SPOTS:
		_add_part(part, shape)
	var lines := ShaderMaterial.new()
	lines.shader = preload("res://build/drawing_lines.gdshader")
	_line_layer.material = lines
	for layer: Array in [[_paper_layer, _draw_paper], [_cable_layer, _draw_cables], [_box_layer, _draw_boxes], [_line_layer, _draw_lines], [_metal_layer, _draw_metal], [_top_layer, _draw_top], [_clamp_layer, _draw_clamps]]:
		add_child(layer[0])
		layer[0].set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		layer[0].mouse_filter = MOUSE_FILTER_IGNORE
		layer[0].draw.connect(layer[1])
	_make_panel()
	resized.connect(_place)

func _add_part(part: int, shape: Material) -> void:
	var turn := Node3D.new()
	var tilt := Node3D.new()
	tilt.position = Vector3(SPOTS[part].x, -SPOTS[part].y, 0) * K
	tilt.rotation.x = deg_to_rad(26.0)
	tilt.add_child(turn)
	_metal.add_child(tilt)
	turn.rotation.y = deg_to_rad(38.0)
	var one := { turn = turn, metal = Node3D.new(), lines = Node3D.new(), moving = null, state = RCStash.state(part), fill = -1.0, flash = 0.0 }
	for kind: Array in [[one.metal, 1], [one.lines, 2]]:
		var bounds := RCInventory.pieces(part, kind[0])
		var wide := Vector2(bounds.size.x, bounds.size.z).length()
		var grow := minf((1.12 if RCGrid.is_structural(part) and part != Part.PILOT else 1.66) / wide, 1.34 / (bounds.size.y * 0.9 + wide * 0.44)) # as tall as it looks from up here
		kind[0].scale = Vector3.ONE * grow
		kind[0].position = -bounds.get_center() * grow + Vector3(0, 0.20, 0)
		turn.add_child(kind[0])
		for node: MeshInstance3D in kind[0].get_children():
			node.layers = kind[1]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if kind[1] == 2:
				node.material_override = shape
	if RCGrid.is_weapon(part) and not RCGrid.is_blade(part) or part == Part.WHEEL:
		one.moving = one.metal.get_child(1 if RCGrid.is_weapon(part) else 0)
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

func _make_panel() -> void:
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 320
	rows.add_theme_constant_override("separation", 8)
	_panel.add_child(rows)
	rows.add_child(_where)
	rows.add_child(_name)
	_about.custom_minimum_size = Vector2(320, 0)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_about)
	for named: String in ["CPU", "Health", "Weight"]:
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

# --- Coming and going ---

func open(part := -1) -> void:
	_version = -1
	if part >= 0:
		_chosen = part
	show()
	_place()
	_zoom = _zoom_to * 1.55
	_at = SPOTS[_chosen] * 0.6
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
	_test.position = Vector2(22.0 * _by, size.y - 52.0 * _by)
	for studio: SubViewport in [_metal, _shapes]:
		studio.size = Vector2i(size) * (2 if studio == _shapes else 1)
	_fit()
	_redraw_lines = true
	_dirty = 2
	_paper_layer.queue_redraw()

func _view() -> Rect2: # the part of the screen the drawing's looked at in
	return Rect2(0, 70.0 * _by, size.x - 420.0 * _by, size.y - 90.0 * _by)

func _fit() -> void:
	_zoom_to = minf(_view().size.x / AREA.size.x, _view().size.y / AREA.size.y) / _by
	_at_to = AREA.get_center()

func _to(spot: Vector2) -> Vector2:
	return _view().get_center() + (spot - _at) * _zoom * _by

func _from(at: Vector2) -> Vector2:
	return _at + (at - _view().get_center()) / (_zoom * _by)

func _box_of(part: int) -> Rect2:
	var wide := BOX * _zoom * _by
	return Rect2(_to(SPOTS[part]) - Vector2.ONE * wide / 2.0, Vector2.ONE * wide)

# --- Using it ---

func _part_at(at: Vector2) -> int:
	for part: int in SPOTS:
		if _box_of(part).has_point(at):
			return part
	return -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				var under := _from(event.position) # stays under the mouse
				_zoom_to = clampf(_zoom_to * (1.14 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.14), 0.4, 2.2)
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
				_choose(part)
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
	_at_to = _at_to.clamp(AREA.position, AREA.end)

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
	for part: int in SPOTS:
		var gap: Vector2 = SPOTS[part] - SPOTS[_chosen]
		var along := gap.dot(way)
		var off := absf(gap.dot(way.orthogonal()))
		if along > 40.0 and off < along * 1.8 and along + off * 2.0 < least:
			least = along + off * 2.0
			best = part
	if best >= 0:
		RCSound.menu("point")
		_choose(best)
		var there := _box_of(best)
		if not _view().encloses(there):
			_at_to = SPOTS[best]

func _choose(part: int, again := false) -> void:
	if part == _chosen and not again:
		return
	_chosen = part
	_hold.let_go()
	_tell()

func _tell() -> void:
	var part := _chosen
	var state: int = RCStash.state(part)
	_where.text = ["UNLOCKED", "UNLOCKED", "READY TO UNLOCK", "LOCKED"][state]
	_where.add_theme_color_override("font_color", [RCUi.CYAN, RCUi.HAZARD, RCUi.AMBER, GREY][state])
	_name.text = RCGrid.NAMES[part].to_upper()
	_about.text = RCKeys.fill(RCInventory.ABOUT[part])
	_stats[0].text = str(RCGrid.CPU[part])
	_stats[1].text = str(int(RCGrid.HEALTH[part]))
	_stats[2].text = "%d kg" % RCGrid.MASS[part]
	_hold.visible = state in [RCStash.OPEN, RCStash.SHUT]
	_hold.amount = RCStash.tech_cost(part)
	_hold.enough = state == RCStash.OPEN and RCStash.tech >= RCStash.tech_cost(part)
	_hold.says = "HOLD TO UNLOCK" if _hold.enough else "NOT ENOUGH"
	if state == RCStash.SHUT:
		_hold.says = "NEEDS " + RCGrid.NAMES[RCStash.after(part)].to_upper()
	_next.visible = state in [RCStash.KNOWN, RCStash.MADE] and not RCStash.is_endless(part)
	_next.text = "PRINT IT IN THE FORGE"
	_panel.reset_size()

func _learn() -> void:
	var part := _chosen
	if not RCStash.learn(part):
		return
	_parts[part].fill = 0.0
	_show_state(part)
	RCSound.play("nano_grow_1", RCSound.BAY, 0.5, 0.8)

# --- Moving ---

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	delta = minf(delta, 0.05)
	_time += delta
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
	var now := [_over, _chosen, _hold.charge > 0.0]
	if now != _shown:
		_shown = now
		_dirty = 2
	if _dirty > 0:
		_dirty -= 1
		for layer: CanvasItem in [_box_layer, _line_layer, _metal_layer, _top_layer]:
			layer.queue_redraw()
	_cables_in -= delta
	if _cables_in <= 0.0 or _dirty > 0:
		_cables_in = 1.0 / 60.0
		_cable_layer.queue_redraw()
		_clamp_layer.queue_redraw()

func _move_part(part: int, delta: float) -> void:
	var one: Dictionary = _parts[part]
	if one.flash > 0.0 or one.fill >= 0.0:
		_dirty = 2
	one.flash = move_toward(one.flash, 0.0, delta * 1.2)
	var looked := part == _over or part == _chosen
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
		if part == Part.WHEEL: # it rolls round its axle: the way it's thinnest
			var box := piece.mesh.get_aabb()
			var axle := Vector3.ZERO
			axle[box.size.min_axis_index()] = 1.0
			var turned := Basis(axle, _time * 1.6)
			piece.transform = Transform3D(turned, box.get_center() - turned * box.get_center())
		else:
			piece.rotation = Vector3(-0.22 + 0.22 * sin(_time * 0.9 + part), 0.75 * sin(_time * 0.6 + part * 2.0), 0)

# --- Drawing ---

func _draw_cables() -> void:
	for part: int in SPOTS:
		if RCStash.after(part) >= 0:
			_draw_cable(part)

func _draw_boxes() -> void:
	for part: int in SPOTS:
		_draw_box(part)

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
	for system: Array in SYSTEMS:
		var big := roundi(44.0 * z)
		if big > 6:
			on.draw_string(RCUi.font(700), _to(system[1]) - Vector2(400.0 * z, 0), system[0], HORIZONTAL_ALIGNMENT_CENTER, 800.0 * z, big, Color(RCUi.CYAN, 0.24))

## Along, then on the slant, then along again, like the wiring in the walls.
func _path(part: int) -> PackedVector2Array:
	var a: Vector2 = SPOTS[RCStash.after(part)]
	var b: Vector2 = SPOTS[part]
	var gap := b - a
	var path := PackedVector2Array([a])
	if absf(gap.x) > 1.0 and absf(gap.y) > 1.0:
		var slant := minf(absf(gap.x), absf(gap.y))
		var straight := gap - gap.sign() * slant
		var first := 0.62 # most of it before the bend, so it's clear of the box it came from
		path.append(a + straight * first)
		path.append(a + straight * first + gap.sign() * slant)
	path.append(b)
	for i in path.size():
		path[i] = _to(path[i])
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
	var z := _zoom * _by
	if one.state == RCStash.SHUT:
		var many := maxi(int(_length(path) / (18.0 * z)), 1)
		for i in many:
			var dash := _stretch(path, (i + 0.0) / many, (i + 0.5) / many)
			if dash:
				_cable_layer.draw_polyline(dash, Color(GREY, 0.42), 1.5 * _by, true)
		return
	_cable_layer.draw_polyline(path, Color(0, 0, 0, 0.5), 17.0 * z, true)
	_cable_layer.draw_polyline(path, Color(0.15, 0.18, 0.205), 13.0 * z, true)
	_cable_layer.draw_polyline(path, Color(0.04, 0.05, 0.06), 6.5 * z, true)
	if one.state == RCStash.OPEN:
		var charge := _hold.charge if part == _chosen else 0.0
		_cable_layer.draw_polyline(path, Color(RCUi.AMBER, 0.50 + 0.16 * sin(_time * 3.0) + 0.6 * one.flash), 2.2 * z, true)
		var full := _stretch(path, 0.0, charge) if charge > 0.0 else PackedVector2Array()
		if full:
			_cable_layer.draw_polyline(full, Color(RCUi.CYAN, 0.35), 15.0 * z, true)
			_cable_layer.draw_polyline(full, RCUi.CYAN.lightened(0.5), 5.0 * z, true)
		return
	_cable_layer.draw_polyline(path, Color(RCUi.CYAN, 0.12), 20.0 * z, true)
	_cable_layer.draw_polyline(path, Color(RCUi.CYAN, 0.62), 4.0 * z, true)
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
	var box := _box_of(part)
	if not box.grow(20).intersects(Rect2(Vector2.ZERO, size)):
		return
	var known: bool = one.state in [RCStash.MADE, RCStash.KNOWN]
	var border: Color = Color(RCUi.CYAN, 0.8) if known else RCUi.AMBER.darkened(0.15) if one.state == RCStash.OPEN else Color(GREY, 0.45)
	var back := Color(0.050, 0.072, 0.088) if known else Color(0.022, 0.056, 0.080)
	_box_layer.draw_style_box(_style(back, border, box.size.x), box)
	var glow := 0.16 if known else 0.05 if one.state == RCStash.OPEN else 0.0
	glow += 0.5 * one.flash + 0.10 * float(part == _over)
	if glow > 0.0: # light coming up from the name plate
		var tint := RCUi.CYAN if known else RCUi.AMBER
		var low := box.end.y - box.size.y * 0.23
		_box_layer.draw_polygon(PackedVector2Array([Vector2(box.position.x + 2, box.position.y + box.size.y * 0.2), Vector2(box.end.x - 2, box.position.y + box.size.y * 0.2), Vector2(box.end.x - 2, low), Vector2(box.position.x + 2, low)]),
			PackedColorArray([Color(tint, 0), Color(tint, 0), Color(tint, glow), Color(tint, glow)]))

## A part's piece of a studio's picture. `cut` keeps what's above or below that share of it.
func _draw_piece(on: Control, studio: SubViewport, part: int, color: Color, top := 0.0, bottom := 1.0) -> void:
	var box := _box_of(part)
	var piece := Rect2(box.position + Vector2(2, 2 + box.size.y * 0.80 * top), Vector2(box.size.x - 4, maxf(box.size.y * 0.80 * (bottom - top) - 2, 0.0))).intersection(Rect2(Vector2.ZERO, size))
	if piece.has_area():
		on.draw_texture_rect_region(studio.get_texture(), piece, Rect2(piece.position * studio.size.x / size.x, piece.size * studio.size.x / size.x), color)

func _draw_lines() -> void:
	for part: int in SPOTS:
		var one: Dictionary = _parts[part]
		if one.lines.visible:
			var open: bool = one.state == RCStash.OPEN
			var color := Color(0.62, 0.90, 1.0, 0.95) if open or one.fill >= 0.0 else Color(0.40, 0.58, 0.68, 0.62)
			_draw_piece(_line_layer, _shapes, part, color, 0.0, 1.0 - one.fill if one.fill >= 0.0 else 1.0)

func _draw_metal() -> void:
	for part: int in SPOTS:
		var one: Dictionary = _parts[part]
		if one.metal.visible:
			_draw_piece(_metal_layer, _metal, part, Color.WHITE, 1.0 - one.fill if one.fill >= 0.0 else 0.0, 1.0)

func _draw_top() -> void:
	for part: int in SPOTS:
		_draw_plate(part)

func _draw_plate(part: int) -> void:
	var one: Dictionary = _parts[part]
	var on := _top_layer
	var box := _box_of(part)
	if not box.grow(20).intersects(Rect2(Vector2.ZERO, size)):
		return
	var z := box.size.x / BOX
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
	on.draw_line(plate.position, Vector2(plate.end.x, plate.position.y), RCUi.CYAN if known else Color(RCUi.AMBER, 0.6) if one.state == RCStash.OPEN else Color(GREY, 0.4), 2.0 * z)
	var ink := RCUi.INK if known else Color(0.86, 0.93, 0.96) if one.state == RCStash.OPEN else Color(0.50, 0.60, 0.66)
	var named: String = RCGrid.NAMES[part].to_upper()
	var big := maxi(roundi(19.0 * z), 9)
	var price: int = RCStash.tech_cost(part)
	var room := plate.size.x - 16 * z
	if not known:
		var wide := RCCoin.price_width(price, big)
		RCCoin.price(on, RCCoin.TECH, price, Vector2(plate.end.x - wide - 15 * z, plate.get_center().y), big, RCUi.AMBER.lightened(0.2) if one.state == RCStash.OPEN else ink, 1.0 if one.state == RCStash.OPEN else 0.25)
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
	if one.flash > 0.0:
		on.draw_style_box(_style(Color.TRANSPARENT, Color(RCUi.CYAN if known else RCUi.AMBER, one.flash), box.size.x), box.grow((1.0 - one.flash) * 34.0 * z))
## Clamps round the chosen one, as in the inventory.
func _draw_clamps() -> void:
	for part: int in [_chosen] if _over == _chosen else [_chosen, _over]:
		if part >= 0:
			_draw_clamp(part)

func _draw_clamp(part: int) -> void:
	var on := _clamp_layer
	var box := _box_of(part)
	var z := box.size.x / BOX
	var hold := 1.0 if part == _chosen else 0.5 if part == _over else 0.0
	if hold > 0.0:
		var out := lerpf(20.0, 8.0, hold) * z + (3.0 * sin(_time * 4.0) * z if part == _chosen else 0.0) - _hold.charge * 6.0 * z * float(part == _chosen)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var into := Vector2(1, 1) - corner * 2.0
			var at := box.position + box.size * corner - into * out
			on.draw_polyline(PackedVector2Array([at + Vector2(into.x * 24 * z, 0), at, at + Vector2(0, into.y * 24 * z)]), Color(RCUi.HAZARD if part == _chosen else RCUi.CYAN, hold), 3.5 * z)
