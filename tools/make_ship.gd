extends SceneTree
## The fighter that goes past Bay 13's window -> hangar/ship.res. 24 m long, nose towards +Z.
## Run from the project folder: godot --headless --path . -s tools/make_ship.gd
##
## Vertex colour's alpha says what it is (build/ship.gdshader): 1 hull, 0.8 glass, 0.5 blinking light, 0.25 steady light.
## The engines' exhaust is a second surface.

const WHITE := Color(0.46, 0.45, 0.42)
const GREY := Color(0.20, 0.21, 0.22)
const DARK := Color(0.045, 0.047, 0.052)
const RED := Color(0.44, 0.028, 0.02)
const GLASS := 0.8
const BLINK := 0.5
const STEADY := 0.25

## z, half width, half height, how far up: the hull from nose to tail.
const HULL := [[13.0, 0.62, 0.30, -0.42], [12.0, 0.78, 0.42, -0.36], [4.0, 1.38, 1.0, -0.05], [0.0, 1.6, 1.25, 0.0], [-7.0, 1.6, 1.25, 0.0], [-9.4, 1.1, 0.8, 0.1]]
const ENGINE := Vector3(2.75, 0.75, 0.0)

var _st := SurfaceTool.new()

func _initialize() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_hull()
	_cockpit()
	for side in [-1.0, 1.0]:
		_engine(side)
		_wings(side)
	var mesh := _st.commit()
	var hull := mesh.get_faces().size() / 3
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		_plume(ENGINE * Vector3(side, 1, 1) + Vector3(0, 0, -10.7), 0.8, 5.5)
	_st.commit(mesh)
	print("ship ", hull, " triangles", " FAILED" if ResourceSaver.save(mesh, "res://hangar/ship.res", ResourceSaver.FLAG_COMPRESS) else "")
	quit()

# --- The parts ---

## The hull's half width, half height and how far up, at this z.
func _hull_at(z: float) -> Vector3:
	for i in HULL.size() - 1:
		if z >= HULL[i + 1][0]:
			var share := inverse_lerp(HULL[i][0], HULL[i + 1][0], z)
			return Vector3(lerpf(HULL[i][1], HULL[i + 1][1], share), lerpf(HULL[i][2], HULL[i + 1][2], share), lerpf(HULL[i][3], HULL[i + 1][3], share))
	return Vector3.ZERO

func _hull() -> void:
	_loft(HULL.slice(0, 2), RED, 0.4) # the nose cap
	_loft(HULL.slice(1), WHITE, 0.4)
	# A red panel down the top of the nose, widening to the cockpit.
	var strip := []
	for z in [11.2, 4.9]:
		var at := _hull_at(z)
		strip.append([z, at.x * 0.52, 0.05, at.z + at.y])
	_loft(strip, RED, 0.3)
	for side in [-1.0, 1.0]:
		_side_plate(side, 9.0, 3.4, -0.30, 0.16, 0.03, DARK) # an open bay of pipework along each side
		for line in 3:
			_side_plate(side, 8.8, 3.7 + line * 0.8, -0.20 + line * 0.14, -0.14 + line * 0.14, 0.09, GREY)
		for i in 5:
			_side_plate(side, 5.5 - i * 0.42, 5.3 - i * 0.42, -0.30, 0.16, 0.12, WHITE * 0.8)
		_side_plate(side, 2.6, 1.9, -0.62, 0.62, 0.04, RED)
		for z in [11.5, 10.9]: # thrusters by the nose
			_side_plate(side, z, z - 0.28, -0.1, 0.1, 0.03, DARK)
		# The intake's cheek, running back into the engine.
		_loft([[2.2, 0.15, 0.4, 0], [0.6, 0.55, 0.75, 0], [-6.5, 0.7, 0.8, 0], [-8.6, 0.3, 0.4, 0]], WHITE * 0.85, 0.35, Vector3(side * 1.75, -0.15, 0))
	_loft([[3.0, 0.5, 0.12, 0], [1.5, 0.8, 0.28, 0], [-6.0, 0.8, 0.28, 0], [-8.0, 0.4, 0.12, 0]], GREY, 0.3, Vector3(0, -1.3, 0)) # keel
	_cone(Vector3(0, 0.1, -9.3), Vector3(0, 0.1, -10.1), 0.55, 0.7, DARK, 14)

## On the hull's flat side, between these z and these shares of its half height.
func _side_plate(side: float, front: float, back: float, low: float, high: float, proud: float, color: Color) -> void:
	var f := _hull_at(front)
	var b := _hull_at(back)
	var x := Vector2(f.x, b.x) * side
	_slab(Vector3(x.x, f.z + f.y * low, front), Vector3(x.y, b.z + b.y * low, back), Vector3(x.y, b.z + b.y * high, back), Vector3(x.x, f.z + f.y * high, front), proud * 2.0, color)

func _cockpit() -> void:
	var glass := Color(0.02, 0.026, 0.035, GLASS)
	# Flat panes: a raked windscreen, a level top, then the spine running back between the engines.
	var rings: Array[PackedVector3Array] = []
	for s: Array in [[4.7, 0.62, 0.40, 1.0], [2.5, 1.0, 0.62, 2.05], [0.2, 1.08, 0.68, 2.2]]: # z, half width below and above, top
		rings.append(_hood(s, 0.0))
	_skin(rings, glass)
	for s: Array in [[[4.8, 0.62, 0.40, 1.0], [4.45, 0.68, 0.43, 1.15]], [[2.62, 0.98, 0.61, 2.0], [2.4, 1.0, 0.62, 2.06]], [[0.3, 1.08, 0.68, 2.2], [-0.1, 1.08, 0.68, 2.2]]]: # its frame
		var frame: Array[PackedVector3Array] = [_hood(s[0], 0.06), _hood(s[1], 0.06)]
		_skin(frame, WHITE * 0.8)
	var spine: Array[PackedVector3Array] = []
	for s: Array in [[0.0, 1.06, 0.66, 2.16], [-3.0, 1.0, 0.5, 2.0], [-9.0, 0.6, 0.25, 1.1]]:
		spine.append(_hood(s, 0.0))
	_skin(spine, WHITE)
	_loft([[-0.4, 0.34, 0.05, 2.17], [-3.0, 0.28, 0.05, 2.02]], RED, 0.3)

func _hood(s: Array, proud: float) -> PackedVector3Array:
	var foot := 0.75
	return PackedVector3Array([Vector3(s[1] + proud, foot, s[0]), Vector3(s[1] + proud, lerpf(foot, s[3], 0.35) + proud, s[0]), Vector3(s[2] + proud, s[3] + proud, s[0]),
			Vector3(-s[2] - proud, s[3] + proud, s[0]), Vector3(-s[1] - proud, lerpf(foot, s[3], 0.35) + proud, s[0]), Vector3(-s[1] - proud, foot, s[0])])

func _engine(side: float) -> void:
	var at := ENGINE * Vector3(side, 1, 1)
	_round([[0.9, 1.08], [0.5, 1.22], [-0.3, 1.28]], at, RED) # intake lip, its dark mouth and the fan's nose
	_round([[0.95, 0.94], [0.5, 0.94]], at, DARK)
	_round([[1.5, 0.08], [0.9, 0.42]], at, GREY, 12)
	_round([[-0.3, 1.24], [-2.5, 1.38], [-4.4, 1.38]], at, WHITE)
	_round([[-4.4, 1.2], [-5.5, 1.2]], at, DARK) # a gap in the casing, pipes across it
	for i in 14:
		var angle := i * TAU / 14.0
		var out := Vector3(cos(angle), sin(angle), 0) * 1.25
		_pipe(at + out + Vector3(0, 0, -4.35), at + out + Vector3(0, 0, -5.55), 0.07, GREY, 5)
	_round([[-5.5, 1.36], [-6.6, 1.34]], at, WHITE)
	_round([[-6.6, 1.38], [-7.6, 1.34]], at, RED)
	_round([[-7.6, 1.30], [-8.9, 1.18]], at, WHITE)
	_round([[-8.9, 1.02], [-10.5, 1.12]], at, DARK)
	for i in 18: # the nozzle's petals
		var angle := i * TAU / 18.0
		var out := Vector3(cos(angle), sin(angle), 0)
		_pipe(at + out * 1.05 + Vector3(0, 0, -8.8), at + out * 1.14 + Vector3(0, 0, -10.7), 0.10, GREY * 0.8, 5)
	_round([[-10.4, 0.82], [-10.56, 0.82]], at, Color(0.14, 0.27, 0.36, STEADY))
	for z in [-1.4, -3.4]: # vents along the top
		_box(at + Vector3(0, 1.36, z), Vector3(0.7, 0.10, 0.9), GREY)

func _wings(side: float) -> void:
	# Leading and trailing edge at the root, then at the tip, then how thick at each.
	var wing := [Vector3(side * 2.4, -0.35, -0.6), Vector3(side * 2.4, -0.35, -9.2), Vector3(side * 8.2, -1.35, -6.6), Vector3(side * 8.2, -1.35, -10.2), 0.62, 0.2]
	_wing(wing, WHITE)
	_wing(wing, RED, 0.70, 0.84, 0.025)
	_wing([wing[1].lerp(wing[0], 0.22), wing[1] + Vector3(0, 0, -0.15), wing[3].lerp(wing[2], 0.22), wing[3] + Vector3(0, 0, -0.15), 0.36, 0.2], GREY, 0.12, 0.62) # flap
	var tip := Vector3(side * 8.25, -1.36, 0)
	_round([[-5.6, 0.06], [-6.4, 0.2], [-10.6, 0.2], [-11.2, 0.1]], tip, WHITE * 0.8, 10)
	_round([[-11.15, 0.12], [-11.35, 0.12]], tip, Color(0.05, 0.5, 0.14, BLINK) if side > 0 else Color(0.5, 0.03, 0.02, BLINK), 8)
	var gun := Vector3(side * 4.7, -0.80, 0) # a gun on each wing
	_loft([[-1.2, 0.24, 0.24, 0], [-2.2, 0.38, 0.36, 0], [-5.6, 0.38, 0.36, 0], [-7.0, 0.2, 0.2, 0]], WHITE * 0.85, 0.35, gun)
	_round([[2.2, 0.10], [-1.3, 0.10]], gun, GREY, 10)
	_round([[0.1, 0.19], [-1.3, 0.19]], gun, DARK, 10)
	for i in 4:
		_round([[2.3 - i * 0.34, 0.17], [2.12 - i * 0.34, 0.17]], gun, GREY, 10)
	# Tail fins on the engines, leaning out.
	var fin := [Vector3(side * 3.1, 1.85, -4.6), Vector3(side * 3.1, 1.75, -9.0), Vector3(side * 4.5, 4.7, -8.4), Vector3(side * 4.5, 4.7, -10.6), 0.36, 0.14]
	_wing(fin, WHITE)
	_wing(fin, RED, 0.62, 0.86, 0.025)

# --- The shapes ---

## Through sections of z, half width, half height and how far up: eight-sided, the corners cut by this share. Hollow ones
## are open-ended, with an inside.
func _loft(sections: Array, color: Color, cut: float, offset := Vector3.ZERO, hollow := false) -> void:
	var rings: Array[PackedVector3Array] = []
	for s: Array in sections:
		var ring := PackedVector3Array()
		var c := minf(s[1], s[2]) * cut
		for p: Vector2 in [Vector2(s[1], -s[2] + c), Vector2(s[1], s[2] - c), Vector2(s[1] - c, s[2]), Vector2(-s[1] + c, s[2]), Vector2(-s[1], s[2] - c), Vector2(-s[1], -s[2] + c), Vector2(-s[1] + c, -s[2]), Vector2(s[1] - c, -s[2])]:
			ring.append(offset + Vector3(p.x, p.y + s[3], s[0]))
		rings.append(ring)
	_skin(rings, color, hollow)

func _skin(rings: Array[PackedVector3Array], color: Color, hollow := false) -> void:
	var count := rings[0].size()
	var middles := PackedVector3Array()
	for ring in rings:
		var sum := Vector3.ZERO
		for p in ring:
			sum += p / count
		middles.append(sum)
	for r in rings.size() - 1:
		var inside := (middles[r] + middles[r + 1]) / 2.0
		for i in count:
			var j := (i + 1) % count
			_quad(rings[r][i], rings[r][j], rings[r + 1][j], rings[r + 1][i], inside, color)
			if hollow: # its inner face and rims
				var a := rings[r][i].lerp(middles[r], 0.12)
				var b := rings[r][j].lerp(middles[r], 0.12)
				var c := rings[r + 1][j].lerp(middles[r + 1], 0.12)
				var d := rings[r + 1][i].lerp(middles[r + 1], 0.12)
				_quad(a, b, c, d, (a + c) - inside, color * 0.6)
				_quad(rings[r][i], rings[r][j], b, a, inside, color)
				_quad(rings[r + 1][i], rings[r + 1][j], c, d, inside, color)
	if not hollow:
		for end: int in [0, rings.size() - 1]:
			for i in count:
				_tri(middles[end], rings[end][i], rings[end][(i + 1) % count], middles[1 if end == 0 else end - 1], color)

func _cone(from: Vector3, to: Vector3, start: float, end: float, color: Color, sides := 10) -> void:
	var way := (to - from).normalized()
	var u := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := way.cross(u)
	var rings: Array[PackedVector3Array] = []
	for r: Array in [[from, start], [to, end]]:
		var ring := PackedVector3Array()
		for i in sides:
			var angle := (i + 0.5) * TAU / sides
			ring.append(r[0] + (u * cos(angle) + v * sin(angle)) * r[1])
		rings.append(ring)
	_skin(rings, color)

func _pipe(from: Vector3, to: Vector3, radius: float, color: Color, sides := 10) -> void:
	_cone(from, to, radius, radius, color, sides)

## Round, through these [z, radius] about a line along z.
func _round(profile: Array, middle: Vector3, color: Color, sides := 22) -> void:
	var rings: Array[PackedVector3Array] = []
	for p: Array in profile:
		var ring := PackedVector3Array()
		for i in sides:
			var angle := (i + 0.5) * TAU / sides
			ring.append(middle + Vector3(cos(angle) * p[1], sin(angle) * p[1], p[0]))
		rings.append(ring)
	_skin(rings, color)

## A wing or fin between its root and tip edges, sharp at the front and back; only this much of its span, and this much
## thicker (for a painted band).
func _wing(w: Array, color: Color, from := 0.0, to := 1.0, proud := 0.0) -> void:
	var out: Vector3 = (w[2] - w[0]).normalized()
	var up := out.cross(w[1] - w[0]).normalized()
	var rings: Array[PackedVector3Array] = []
	for share: float in [from, to]:
		var lead: Vector3 = w[0].lerp(w[2], share)
		var back: Vector3 = w[1].lerp(w[3], share)
		var chord := (back - lead).normalized() * proud
		var half: Vector3 = up * (lerpf(w[4], w[5], share) / 2.0 + proud)
		rings.append(PackedVector3Array([lead - chord, lead.lerp(back, 0.22) + half, lead.lerp(back, 0.8) + half, back + chord + half * 0.3,
				back + chord - half * 0.3, lead.lerp(back, 0.8) - half, lead.lerp(back, 0.22) - half]))
	_skin(rings, color)

func _box(middle: Vector3, size: Vector3, color: Color) -> void:
	var h := size / 2.0
	var rings: Array[PackedVector3Array] = []
	for z in [-h.z, h.z]:
		rings.append(PackedVector3Array([middle + Vector3(-h.x, -h.y, z), middle + Vector3(h.x, -h.y, z), middle + Vector3(h.x, h.y, z), middle + Vector3(-h.x, h.y, z)]))
	_skin(rings, color)

## A flat plate with these corners.
func _slab(a: Vector3, b: Vector3, c: Vector3, d: Vector3, thick: float, color: Color) -> void:
	var up := (b - a).cross(d - a).normalized() * thick / 2.0
	_skin([PackedVector3Array([a - up, b - up, c - up, d - up]), PackedVector3Array([a + up, b + up, c + up, d + up])], color)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, color: Color) -> void:
	_tri(a, b, c, inside, color)
	_tri(a, c, d, inside, color)

func _tri(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	if not normal:
		return
	var order: Array[Vector3] = [a, b, c]
	if normal.dot((a + b + c) / 3.0 - inside) > 0.0: # Godot draws the side the corners go round clockwise on
		order = [a, c, b]
	else:
		normal = -normal
	for p in order:
		_st.set_color(color if color.a in [1.0] else Color(color.r, color.g, color.b, _kind(color.a)))
		_st.set_normal(normal)
		_st.add_vertex(p)

# Darkening a colour darkens its alpha as well: back to the nearest kind there is.
static func _kind(alpha: float) -> float:
	return GLASS if absf(alpha - GLASS) < 0.04 else BLINK if absf(alpha - BLINK) < 0.02 else STEADY if absf(alpha - STEADY) < 0.02 else 1.0

func _plume(from: Vector3, radius: float, length: float) -> void:
	const SIDES := 16
	for i in SIDES:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var angle := (i + corner.x) * TAU / SIDES
			var out := Vector3(cos(angle), sin(angle), 0)
			_st.set_color(Color.WHITE)
			_st.set_normal(out)
			_st.set_uv(Vector2(0, corner.y))
			_st.add_vertex(from + out * radius * lerpf(1.0, 0.25, corner.y) + Vector3(0, 0, -length * corner.y))
