class_name RCCrosshair
extends Control
## RC26's sights in the test area: a cross for SMGs, the filling reload bars for plasma,
## shots left and where the gun points for rail guns, and red marks when a shot hits.

const HIT := Color(1.0, 0.22, 0.16)

var drive: RCDrive
var _hit := 0.0       # fades from 1
var _broke := false
var _ready_flash := 0.0
var _was_charged := true

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func show_hit(destroyed: bool) -> void:
	_hit = 1.0
	_broke = destroyed

func _process(delta: float) -> void:
	_hit = maxf(_hit - delta / 0.25, 0.0)
	_ready_flash = maxf(_ready_flash - delta / 0.3, 0.0)
	if visible:
		queue_redraw()

func _draw() -> void:
	if not drive.active:
		return
	var weapons := drive.robot.weapons
	var tint := Color.WHITE.lerp(HIT, _hit)
	var c := size / 2.0
	if weapons and weapons[0].block.type == RCGrid.Part.PLASMA:
		_plasma_sight(c, tint)
	elif drive.weapons.has_rails():
		_rail_sight(c, tint)
	elif drive.weapons.has_nano():
		_nano_sight(c)
	else:
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_line(c + dir * 5, c + dir * 14, tint, 1.5)
	if weapons and not drive.weapons.has_nano() and not drive.weapons.can_reach(): # no weapon can turn that far
		draw_arc(c, 20, 0, TAU, 32, Color(1.0, 0.6, 0.2, 0.8), 1.5, true)
	if _hit > 0.0:
		var out := 20.0 if _broke else 14.0
		for dir: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_line(c + dir * 7, c + dir * out, Color(HIT, _hit), 3.0 if _broke else 2.0, true)

func _line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	draw_line(from + Vector2(1, 1), to + Vector2(1, 1), Color(0, 0, 0, 0.35), width + 1.0, true)
	draw_line(from, to, color, width, true)

# A fine cross, a ring where the next gun is really pointing (it lags behind: wait for the two to meet), and a mark for
# each shot underneath, which becomes a bar while reloading.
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
	var full := guns.full_load()
	var wide := 22.0 * s
	var left := c + Vector2(-wide * full / 2.0, 62 * s)
	if guns.reloading():
		var across := wide * 6
		var from := c + Vector2(-across / 2.0, 66 * s)
		_line(from, from + Vector2(across, 0), Color(1, 1, 1, 0.3), 4 * s)
		draw_line(from, from + Vector2(across * guns.charge(), 0), blue, 4 * s)
		_say("%.0f" % ceilf(drive.rail_reload * (1.0 - guns.charge())), c + Vector2(0, 92 * s), 17 * s, Color.WHITE)
		return
	for i in full:
		var box := Rect2(left + Vector2(i * wide + 3 * s, 0), Vector2(wide - 6 * s, 7 * s))
		draw_rect(box.grow(1), Color(0, 0, 0, 0.35))
		draw_rect(box, blue if i < guns.shots() else Color(1, 1, 1, 0.22))
	if guns.shots() == 0:
		_say("R: reload", c + Vector2(0, 94 * s), 17 * s, Color(1.0, 0.6, 0.2))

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
		var share := ally.wholeness()
		var color := Color(1.0, 0.45, 0.2).lerp(green, share)
		var box := Rect2(at - Vector2(wide / 2.0, 0), Vector2(wide, 6 * s))
		draw_rect(box.grow(1.5 * s), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(box.position, Vector2(wide * share, box.size.y)), color)
		_say("%d%%" % floori(share * 100.0), at - Vector2(0, 6 * s), 15 * s, color)
		for i in beams:
			draw_circle(at + Vector2((i - (beams - 1) / 2.0) * 9 * s, 14 * s), 3 * s, green)
	var tint := green if busy else Color.WHITE
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var corner := c + Vector2(x, y) * 15 * s
			_line(corner, corner - Vector2(x * 7 * s, 0), tint, 1.5 * s)
			_line(corner, corner - Vector2(0, y * 7 * s), tint, 1.5 * s)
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
	var frame := (fill if full else Color(1, 1, 1, 0.7)).lerp(HIT, _hit)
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
