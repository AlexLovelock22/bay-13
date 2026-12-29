class_name RCCrosshair
extends Control
## RC26's sights in the test area: a cross for SMGs, the filling reload bars for plasma,
## shots left and where the gun points for rail guns, and red marks when a shot hits, or blue ones when it hits a shield.

const HIT := Color(1.0, 0.22, 0.16)
const SHIELD := Color(0.16, 0.62, 1.0)

var drive: RCDrive
var _hit := 0.0       # fades from 1
var _broke := false
var _hue := HIT
var _ready_flash := 0.0
var _was_charged := true
var _went_in: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0] # rail shots, fading from 1 as each is loaded
var _had := 0 # how many there were
var _whose: RCRobot
var _scope := ColorRect.new()
var _sway := Vector2.ZERO
var _was_turned := Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/scope.gdshader")
	_scope.material = look
	_scope.show_behind_parent = true
	_scope.mouse_filter = MOUSE_FILTER_IGNORE
	_scope.hide()
	add_child(_scope)
	_scope.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func show_hit(destroyed: bool, shielded := false) -> void:
	_hit = 1.0
	_hue = SHIELD if shielded else HIT
	_broke = destroyed

func _process(delta: float) -> void:
	_hit = maxf(_hit - delta / 0.25, 0.0)
	_ready_flash = maxf(_ready_flash - delta / 0.3, 0.0)
	var turned := Vector2(drive._camera._yaw, drive._camera._pitch)
	var swing := Vector2(angle_difference(deg_to_rad(_was_turned.x), deg_to_rad(turned.x)), deg_to_rad(turned.y - _was_turned.y)) / maxf(delta, 0.001)
	_was_turned = turned
	_sway = _sway.lerp((swing * 0.35).limit_length(0.12), 1.0 - exp(-9.0 * delta))
	if drive.robot and drive.weapons and drive.weapons.has_rails():
		_watch_rails(delta)
	if visible:
		queue_redraw()
		var look: ShaderMaterial = _scope.material
		_scope.visible = drive.robot != null and drive.scoped() > 0.0
		if _scope.visible:
			look.set_shader_parameter("shown", drive.scoped())
			look.set_shader_parameter("round_one", float(drive.weapons.has_rails()))
			look.set_shader_parameter("screen", size)
			look.set_shader_parameter("bearing", -drive._camera._yaw)
			look.set_shader_parameter("sway", _sway)

func _draw() -> void:
	if not drive.robot:
		return
	var weapons := drive.robot.weapons
	var tint := Color.WHITE.lerp(_hue, _hit)
	var c := size / 2.0
	var s := size.y / 1080.0
	var smg := false
	if weapons and weapons[0].block.type == RCGrid.Part.PLASMA:
		_plasma_sight(c, tint)
	elif drive.weapons.has_rails():
		if drive.scoped() > 0.5:
			_rail_scope(c)
		else:
			_rail_sight(c, tint)
	elif drive.weapons.has_nano():
		_nano_sight(c)
	elif not weapons and drive.weapons.has_blades():
		_blade_sight(c, tint)
	else:
		smg = true
		var astray := tan(deg_to_rad(drive.weapons.spread())) / tan(deg_to_rad(get_viewport().get_camera_3d().fov) / 2.0) * c.y # opens out to where shots can go
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_spike(c + dir * (8 * s + astray), c + dir * (30 * s + astray), tint, 2.6 * s)
	if weapons and not drive.weapons.has_nano() and not drive.weapons.can_reach(): # no weapon can turn that far
		draw_arc(c, 34 * s if smg else 20.0, 0, TAU, 32, Color(1.0, 0.6, 0.2, 0.8), 1.5, true)
	if drive.scoped() > 0.0 and not drive.weapons.has_rails():
		_scope_marks(c)
	if _hit > 0.0 and smg: # they come so fast that they have to be plain to see
		var seen := Color(_hue, minf(_hit * 2.0, 1.0))
		for dir: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_spike(c + dir * 8 * s, c + dir * (27.0 if _broke else 21.0) * s, seen, (3.4 if _broke else 2.6) * s)
	elif _hit > 0.0:
		var out := 20.0 if _broke else 14.0
		for dir: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_line(c + dir * 7, c + dir * out, Color(_hue, _hit), 3.0 if _broke else 2.0, true)

# Through an SMG's or plasma cannon's sights: four brackets, how far off what you're aiming at is, and the zoom.
func _scope_marks(c: Vector2) -> void:
	var s := size.y / 1080.0
	var shown := drive.scoped()
	var blue := Color(0.45, 0.85, 1.0, shown)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var corner := c + Vector2(x * 250, y * 170) * s * lerpf(1.35, 1.0, shown)
			_line(corner, corner - Vector2(x * 34 * s, 0), blue, 2.0 * s)
			_line(corner, corner - Vector2(0, y * 34 * s), blue, 2.0 * s)
	_say(_range(), c + Vector2(190, 150) * s, 18 * s, blue)
	_say("%.1fx" % drive.zoom(), c + Vector2(-190, 150) * s, 18 * s, blue)

func _range() -> String:
	var away := drive.robot.middle().distance_to(drive.weapons.aim_point)
	return "%.0f m" % away if away < RCWeapons.REACH * 0.95 else "---"

# What's etched and lit up on a rail gun's scope. build/scope.gdshader draws the glass, its compass and the ring.
func _rail_scope(c: Vector2) -> void:
	var s := size.y / 1080.0
	var shown := smoothstep(0.5, 1.0, drive.scoped())
	var guns := drive.weapons
	var blue := Color(0.45, 0.85, 1.0, shown)
	var amber := Color(1.0, 0.62, 0.22, shown)
	var etched := Color(0.80, 0.94, 1.0, 0.75 * shown)
	var foe := guns.target != null and not drive.robot.same_side(guns.target)
	var middle := Color(_hue if _hit > 0.0 else HIT, shown) if foe or _hit > 0.0 else etched

	# Hairs that thicken outwards, with an open middle; the lower one has drop marks, each narrower than the last
	for dir: Vector2 in [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var side := dir.orthogonal()
		_line(c + dir * 34 * s, c + dir * 206 * s, etched, 1.0 * s)
		draw_colored_polygon(PackedVector2Array([c + dir * 206 * s, c + (dir * 220 + side * 2.5) * s, c + (dir * 280 + side * 2.5) * s, c + (dir * 280 - side * 2.5) * s, c + (dir * 220 - side * 2.5) * s]), etched)
		for i in range(1, 5):
			var at := c + dir * (34 + 36 * i) * s
			var half := (24.0 - 4.5 * i if dir == Vector2.DOWN else 5.0 if i % 2 else 8.0) * s
			_line(at - side * half, at + side * half, etched, 1.0 * s)
	# A chevron whose point is the aim point
	for x: float in [-1.0, 1.0]:
		_line(c + Vector2(x * 1.0, 1.0) * s, c + Vector2(x * 13, 15) * s, middle, 2.0 * s)

	# Four corners that close on the middle as the gun swings on to it, and a diamond where it points until then
	var next := guns.next_gun
	if next:
		var gun := drive.robot.at * drive.robot.gun(next)
		var off := gun.basis.z.angle_to(guns.aim_point - gun.origin)
		var ready := off <= RCWeapons.FORGIVE
		var gap := (30.0 + 55.0 * clampf(rad_to_deg(off) / 40.0, 0.0, 1.0)) * s
		var tint := blue if ready else amber
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				var corner := c + Vector2(x, y) * gap
				_line(corner, corner - Vector2(x * 10 * s, 0), tint, 2.0 * s)
				_line(corner, corner - Vector2(0, y * 10 * s), tint, 2.0 * s)
		if not ready:
			var at := gun.origin + gun.basis.z.normalized() * gun.origin.distance_to(guns.aim_point)
			var camera := get_viewport().get_camera_3d()
			var seen := camera.unproject_position(at) - c
			if camera.is_position_behind(at):
				seen = -seen
			seen = seen.limit_length(370 * s) + c # at the edge of the glass if it's beyond it
			for i in 4:
				_line(seen + Vector2.from_angle(i * PI / 2.0) * 9 * s, seen + Vector2.from_angle((i + 1) * PI / 2.0) * 9 * s, amber, 2.0 * s)

	# The shots left, up the left of the glass. While it reloads the next one fills as they charge, and then as each goes in.
	var full := guns.full_load()
	for i in full:
		var from := PI - deg_to_rad(-2.0 - (i - full / 2.0) * 9.0)
		var bar := [from - deg_to_rad(7.6), from]
		var lit := float(i < guns.shots())
		if guns.reloading() and i == guns.shots():
			lit = guns.loading()
		draw_arc(c, 392 * s, bar[0], bar[1], 12, Color(0, 0, 0, 0.45 * shown), 11 * s, true)
		draw_arc(c, 392 * s, bar[0], bar[1], 12, Color(1, 1, 1, 0.16 * shown), 7 * s, true)
		if lit > 0.0:
			draw_arc(c, 392 * s, bar[0], lerpf(bar[0], bar[1], lit), 12, amber if i >= guns.shots() else blue.lerp(Color(1, 1, 1, shown), _went_in[i]), 7 * s, true)
	var note := c + Vector2(-344, 8) * s
	if guns.reloading():
		_say("%.0f" % ceilf(drive.tune.rail_reload * (1.0 - guns.charge())), note, 24 * s, amber)
	elif guns.shots() == 0:
		_say("R", note, 24 * s, amber)
	else:
		_say(str(guns.shots()), note, 24 * s, blue)

	_say("RANGE", c + Vector2(344, -16) * s, 11 * s, Color(blue, 0.6 * shown))
	_say(_range(), c + Vector2(344, 8) * s, 24 * s, middle if foe else blue)
	_say("%03.0f" % fposmod(roundf(-drive._camera._yaw), 360.0), c + Vector2(0, -366) * s, 17 * s, blue)
	_say("%.1fx" % drive.zoom(), c + Vector2(0, 386) * s, 15 * s, Color(blue, 0.75 * shown))

# Widest where it starts, and narrowing to a point.
func _spike(from: Vector2, to: Vector2, color: Color, wide: float) -> void:
	var side := (to - from).normalized().orthogonal() * wide / 2.0
	draw_line(from + Vector2(1, 1), from.lerp(to, 0.8) + Vector2(1, 1), Color(0, 0, 0, 0.35 * color.a), wide, true)
	draw_colored_polygon(PackedVector2Array([from - side, from + side, to]), color)
	draw_polyline(PackedVector2Array([from - side, to, from + side]), Color(color, color.a * 0.6), 0.75, true) # softens its edges

func _line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	draw_line(from + Vector2(1, 1), to + Vector2(1, 1), Color(0, 0, 0, 0.35), width + 1.0, true)
	draw_line(from, to, color, width, true)

# A fine cross, and a ring where the next gun is really pointing (it lags behind: wait for the two to meet). Round them, a thin bar on the left
# that fills as they charge, and then again for each shot that goes in, and on the right a mark for each shot.
func _rail_sight(c: Vector2, tint: Color) -> void:
	var s := size.y / 1080.0
	var guns := drive.weapons
	var blue := Color(0.45, 0.85, 1.0)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_line(c + dir * 6 * s, c + dir * 26 * s, tint, 1.25 * s)
	draw_circle(c, 1.5 * s + 1.0, Color(0, 0, 0, 0.35))
	draw_circle(c, 1.5 * s, tint)
	var next := guns.next_gun
	if next:
		var camera := get_viewport().get_camera_3d()
		var gun := drive.robot.at * drive.robot.gun(next)
		var at := gun.origin + gun.basis.z.normalized() * gun.origin.distance_to(guns.aim_point)
		var ready := gun.basis.z.angle_to(guns.aim_point - gun.origin) <= RCWeapons.FORGIVE
		if ready:
			draw_arc(c, 11 * s, 0, TAU, 32, blue, 2 * s, true)
		elif not camera.is_position_behind(at):
			draw_arc(camera.unproject_position(at), 11 * s, 0, TAU, 32, Color(1.0, 0.6, 0.2, 0.9), 2 * s, true)
	const FOOT := 0.16 # radians between the bottom and where both sides start
	const SPAN := 1.42 # and how far up they go
	var out := 78.0 * s
	var busy := guns.reloading()
	var full := guns.full_load()
	var foot := PI / 2.0 + FOOT
	_arc(c, out, foot, foot + SPAN, Color(1, 1, 1, 0.14), 3.0 * s)
	var bar := guns.loading() if busy else float(guns.shots() > 0)
	if bar > 0.0:
		var bright := Color(1, 1, 1, 0.95 if busy else 0.35 + 0.6 * _ready_flash)
		draw_arc(c, out, foot, foot + SPAN * bar, 32, bright, (3.5 if busy else 2.5) * s, true)
	var each := SPAN / full
	for i in full:
		var from := PI / 2.0 - FOOT - i * each
		var to := from - each + 0.05
		_arc(c, out, to, from, Color(1, 1, 1, 0.14), 4.0 * s)
		if i < guns.shots():
			var lit := _went_in[i]
			draw_arc(c, out, to, from, 8, blue.lerp(Color.WHITE, lit), (4.0 + 4.0 * lit) * s, true)
	if guns.shots() == 0 and not busy:
		_say("R: reload", c + Vector2(0, 108 * s), 17 * s, Color(1.0, 0.6, 0.2))

# With a dark edge, so it shows against the sky.
func _arc(c: Vector2, out: float, from: float, to: float, color: Color, wide: float) -> void:
	draw_arc(c, out, from, to, 24, Color(0, 0, 0, 0.35), wide + 2.0, true)
	draw_arc(c, out, from, to, 24, color, wide, true)

# Lights each shot up as it goes in, and the bar once they all have.
func _watch_rails(delta: float) -> void:
	var guns := drive.weapons
	for i in _went_in.size():
		_went_in[i] = maxf(_went_in[i] - delta / 0.3, 0.0)
	var shots := guns.shots()
	if drive.robot == _whose:
		for i in range(_had, shots):
			_went_in[i] = 1.0
		if shots > _had and shots >= guns.full_load():
			_ready_flash = 1.0
	_whose = drive.robot
	_had = shots

# A dot in four brackets, and how whole each ally in range is, with a pip for every beam on it.
func _nano_sight(c: Vector2) -> void:
	var s := size.y / 1080.0
	var green := Color(0.35, 1.0, 0.55)
	var nano := drive.weapons.nano
	var camera := get_viewport().get_camera_3d()
	var busy := false
	for ally in nano.in_range():
		var beams := nano.beams_on(ally)
		busy = busy or beams > 0
		var top := ally.middle() + Vector3.UP * (ally.extent * 0.7 + 0.6)
		if camera.is_position_behind(top):
			continue
		var at := camera.unproject_position(top)
		var wide := 70.0 * s
		var share := ally.soundness()
		var color := Color(1.0, 0.45, 0.2).lerp(green, share)
		var box := Rect2(at - Vector2(wide / 2.0, 0), Vector2(wide, 6 * s))
		draw_rect(box.grow(1.5 * s), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(box.position, Vector2(wide * share, box.size.y)), color)
		_say("%d%%" % floori(share * 100.0), at - Vector2(0, 6 * s), 15 * s, color)
		for i in beams:
			draw_circle(at + Vector2((i - (beams - 1) / 2.0) * 9 * s, 14 * s), 3 * s, green)
	var tint := HIT if nano.attacking else green if busy else Color.WHITE
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var corner := c + Vector2(x, y) * 15 * s
			_line(corner, corner - Vector2(x * 7 * s, 0), tint, 1.5 * s)
			_line(corner, corner - Vector2(0, y * 7 * s), tint, 1.5 * s)
	draw_circle(c, 1.5 * s + 1.0, Color(0, 0, 0, 0.35))
	draw_circle(c, 1.5 * s, tint)

# A dot, and an arc in front of it like the blade's own.
func _blade_sight(c: Vector2, tint: Color) -> void:
	var s := size.y / 1080.0
	draw_arc(c + Vector2(0, 14 * s) + Vector2.ONE, 30 * s, PI * 1.25, PI * 1.75, 20, Color(0, 0, 0, 0.35), 3.0 * s, true)
	draw_arc(c + Vector2(0, 14 * s), 30 * s, PI * 1.25, PI * 1.75, 20, tint, 2.0 * s, true)
	draw_circle(c, 1.5 * s + 1.0, Color(0, 0, 0, 0.35))
	draw_circle(c, 1.5 * s, tint)

func _say(text: String, at: Vector2, tall: float, color: Color) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(tall)).x
	draw_string(font, at - Vector2(wide / 2.0 - 1, -1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(tall), Color(0, 0, 0, 0.6))
	draw_string(font, at - Vector2(wide / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(tall), color)

# Two tall bars either side of the aim point that fill upward as the cannons recharge, with a wing at the top of each.
func _plasma_sight(c: Vector2, tint: Color) -> void:
	var s := size.y / 1080.0 * 0.85
	var charge := drive.weapons.charge()
	var full := charge >= 0.999
	if full and not _was_charged:
		_ready_flash = 1.0
	_was_charged = full
	var fill := Color(0.46, 0.67, 0.95).lerp(Color(0.73, 0.91, 1.0), charge).lerp(Color.WHITE, _ready_flash * 0.5)
	var dim := Color(1, 1, 1, 0.3)
	var frame := (fill if full else Color(1, 1, 1, 0.7)).lerp(_hue, _hit)
	var top := c.y - 2 * s
	var bottom := top + 120 * s
	for side: float in [-1.0, 1.0]:
		var x := c.x + side * 30 * s
		_line(Vector2(x, top), Vector2(x, bottom), dim, 2 * s)
		var level := lerpf(bottom, top, charge)
		draw_line(Vector2(x, level), Vector2(x, bottom), fill, 2.5 * s)
		if not full:
			draw_line(Vector2(x - 4 * s, level), Vector2(x + 4 * s, level), Color(0.95, 0.98, 1.0), 2 * s)
		for tick in range(1, 4):
			var y := bottom - 30 * tick * s
			_line(Vector2(x + side * 4 * s, y), Vector2(x + side * (8 + 4 * tick) * s, y), fill if charge >= tick / 4.0 else dim, 1.25 * s)
		_line(Vector2(x, top), Vector2(x + side * 10 * s, top - 10 * s), frame, 1.25 * s)
		_line(Vector2(x + side * 10 * s, top - 10 * s), Vector2(x + side * 36 * s, top - 10 * s), frame, 1.25 * s)
		_line(Vector2(x, bottom), Vector2(x - side * 6 * s, bottom), frame, 1.25 * s)
	draw_circle(c, 1.5 * s + 1.0, Color(0, 0, 0, 0.35))
	draw_circle(c, 1.5 * s, tint)
