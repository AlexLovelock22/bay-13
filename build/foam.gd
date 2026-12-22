class_name RCFoam
## Finds what stands in the river, for maps/river_water.gdshader to foam round: a picture of how far each spot on the water is from
## the nearest solid thing cutting its surface. Worked out from what's solid as a map's made, so whatever is built in the water
## gets foam without being listed anywhere. Boulders aren't in it: the river's own map has those (tools/build_canyon.gd).

const SIZE := 1024.0 # metres across, as the river's map
const DOTS := 2048
const REACH := 4.0 # how far off it's worked out, and INSIDE how far in: the shader has the same
const INSIDE := 1.0

static func find(arena: Node3D, solid: Node) -> void:
	if not RCRiver.water_look:
		return
	var dots := PackedByteArray()
	dots.resize(DOTS * DOTS)
	dots.fill(255)
	for node in solid.get_children():
		if node is CollisionShape3D:
			if node.shape is BoxShape3D and node.shape.size.y >= RCArena.WALL_HEIGHT:
				continue # an invisible wall round the edge
			var cut := slice(node.shape, node.transform, RCRiver.WATER)
			if cut.size() > 2:
				_draw(dots, cut)
	RCRiver.water_look.set_shader_parameter("standing", ImageTexture.create_from_image(Image.create_from_data(DOTS, DOTS, false, Image.FORMAT_R8, dots)))

## The outline of a solid shape where it goes through a level, x and z. Nothing if it doesn't, or if it's ground.
static func slice(shape: Shape3D, at: Transform3D, level: float) -> PackedVector2Array:
	var points := PackedVector3Array()
	if shape is BoxShape3D:
		for i in 8:
			points.append((shape as BoxShape3D).size * (Vector3(i & 1, i >> 1 & 1, i >> 2 & 1) - Vector3.ONE * 0.5))
	elif shape is ConvexPolygonShape3D:
		points = (shape as ConvexPolygonShape3D).points
	elif shape is CylinderShape3D:
		for i in 16:
			var out := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * (shape as CylinderShape3D).radius
			for end: float in [-0.5, 0.5]:
				points.append(out + Vector3.UP * (shape as CylinderShape3D).height * end)
	points = at * points
	var over := PackedVector3Array()
	var under := PackedVector3Array()
	for point in points:
		if point.y > level:
			over.append(point)
		else:
			under.append(point)
	var cut := PackedVector2Array()
	for a in over:
		for b in under:
			var p := a.lerp(b, (a.y - level) / (a.y - b.y))
			cut.append(Vector2(p.x, p.z))
	return Geometry2D.convex_hull(cut) if cut.size() > 2 else cut

static func _draw(dots: PackedByteArray, cut: PackedVector2Array) -> void:
	var wet := false
	var box := Rect2(cut[0], Vector2.ZERO)
	for i in cut.size() - 1:
		box = box.expand(cut[i])
		var side := cut[i + 1] - cut[i]
		for k in ceili(side.length() / 4.0): # is any of its edge out in the river, not under the ground?
			var p := cut[i] + side * k / ceilf(side.length() / 4.0)
			wet = wet or RCRiver.ground(p.x, p.y) < RCRiver.WATER
	if not wet:
		return
	box = box.grow(REACH)
	var dot := SIZE / DOTS
	var from := Vector2i(((box.position + Vector2.ONE * SIZE / 2.0) / dot).floor()).clampi(0, DOTS)
	var to := Vector2i(((box.end + Vector2.ONE * SIZE / 2.0) / dot).ceil()).clampi(0, DOTS)
	for j in range(from.y, to.y):
		for i in range(from.x, to.x):
			var p := Vector2(i + 0.5, j + 0.5) * dot - Vector2.ONE * SIZE / 2.0
			var near := INF
			for k in cut.size() - 1:
				near = minf(near, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, cut[k], cut[k + 1])))
			near = sqrt(near)
			if near < REACH:
				var off := -minf(near, INSIDE) if Geometry2D.is_point_in_polygon(p, cut) else near
				var shown := roundi((off + INSIDE) / (REACH + INSIDE) * 255.0)
				dots[j * DOTS + i] = mini(dots[j * DOTS + i], shown)
