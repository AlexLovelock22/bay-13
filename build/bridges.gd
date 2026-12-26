class_name RCBridges
## The river map's bridges, built from the modular kit in maps/bridge (tools/make_bridge.py, bake_bridge.py, export_bridge.py).
## Each follows a gentle curve, and rises and falls smoothly from the lie of the land at one end to the other. From each bank:
## an end piece, then plain links, a big span on a pier, links, and so on. maps/bridge/bend.gdshaderinc bends the pieces.
## tools/build_canyon.gd works out how high each road is (survey) from the bare canyon, keeps that (kept_in), and shapes the
## ground to meet it (see shaped). So after changing LINES, run "Update map.bat" too.

const KIT := "res://maps/bridge/bridge.glb"
const SPAN := 24.0
const LINK := 12.0 # about: they stretch or squash a little to fit
const PIER_APART := 62.0 # metres, about, from one pier to the next
const BACK := 14.0 # how far an end piece reaches back onto its bank
const WIDTH := 10.8 # half the bridge's width, out to the collars
const ROAD := 8.0 # half the road's, between the side beams
const DEEP := 3.4 # how far the solid part goes down from the road at a span
const LINK_DEEP := 2.45 # and at a link
const PIER_ROOM := 9.2 # no pier where the ground's nearer the road than this: its struts wouldn't fit
const COLUMN_END := 24.1 # how far under the road a column's lower end is
const COLUMN_STEP := 17.6 # four of its sections: how much lower another goes to carry on from it, under a high road
const FOOT_ROOM := 13.4 # how far under the road a footing has to be to clear the struts. In shallow places it's sunk into the bed
const SHOWN := 11.0 # how high over the river the middle of a road should be, for its piers to show, if that doesn't make it steep
const SOLID_STEP := 4.0 # metres: what robots bump into is made of straight lengths of this

# Where the bridges go, in map metres (x east, z south): from, to, and how far the middle bows out to the right of the way there
# (to the left if it's less than 0). Not mirrored on purpose.
const LINES := [
	[Vector2(-62, -361), Vector2(32, -377), -11.0], # north
	[Vector2(-50, -248), Vector2(9, -204), 9.0], # to the west island
	[Vector2(52, -217), Vector2(82, -282), 10.0], # to the east island
	[Vector2(-125, -207), Vector2(-216, -150), 4.0], # the long west one
	[Vector2(95, -180), Vector2(191, -125), 11.0], # the long east one
	[Vector2(-81, 369), Vector2(64, 369), -8.0], # the south one
]

## One bridge's road. Distances along it, s, are in metres from its first end; less than 0 or more than long is out on the land.
class Road:
	var long := 0.0
	var ends := [0.0, 0.0] # how high the road is there
	var grades := [0.0, 0.0] # how much it climbs a metre there, going from the first end to the second
	var lift := 0.0 # how much higher its middle is than that alone would make it
	var _spots := PackedVector2Array() # evenly spaced along it
	var _apart := 1.0

	func _init(line: Array) -> void:
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		var bend: Vector2 = (a + b) / 2.0 + (b - a).normalized().orthogonal() * -2.0 * float(line[2])
		var fine := PackedVector2Array()
		var far := PackedFloat32Array([0.0])
		for i in 401:
			fine.append(a.lerp(bend, i / 400.0).lerp(bend.lerp(b, i / 400.0), i / 400.0))
			if i:
				far.append(far[i - 1] + fine[i].distance_to(fine[i - 1]))
		long = far[400]
		_apart = long / 200.0
		var k := 0
		for i in 201:
			while k < 399 and far[k + 1] < i * _apart:
				k += 1
			_spots.append(fine[k].lerp(fine[k + 1], (i * _apart - far[k]) / (far[k + 1] - far[k])))

	## Which way it runs there, level.
	func way(s: float) -> Vector2:
		var i := clampf(s / _apart - 0.5, 0.0, 198.999)
		var k := int(i)
		return (_spots[k + 1] - _spots[k]).lerp(_spots[k + 2] - _spots[k + 1], i - k).normalized()

	func flat(s: float) -> Vector2:
		if s < 0.0:
			return _spots[0] + way(0.0) * s
		if s > long:
			return _spots[200] + way(long) * (s - long)
		var i := minf(s / _apart, 199.999)
		return _spots[int(i)].lerp(_spots[int(i) + 1], i - int(i))

	func height(s: float) -> float:
		if s < 0.0:
			return ends[0] + grades[0] * s
		if s > long:
			return ends[1] + grades[1] * (s - long)
		var u := s / long
		var swell := sin(PI * u)
		return ends[0] * (1.0 + 2.0 * u) * (1.0 - u) * (1.0 - u) + grades[0] * long * u * (1.0 - u) * (1.0 - u) \
			+ ends[1] * u * u * (3.0 - 2.0 * u) + grades[1] * long * u * u * (u - 1.0) + lift * swell * swell

	func grade(s: float) -> float:
		return (height(s + 0.05) - height(s - 0.05)) / 0.1

	func at(s: float) -> Vector3:
		var p := flat(s)
		return Vector3(p.x, height(s), p.y)

	## Which way it runs there, climbing: a metre along, on the level.
	func run(s: float) -> Vector3:
		var w := way(s)
		return Vector3(w.x, grade(s), w.y)

	## The nearest place on it to a spot, as how far along that is and how far off to the side.
	func nearest(spot: Vector2) -> Vector2:
		var best := INF
		var k := 0
		for i in range(0, 201, 2):
			var off := spot.distance_squared_to(_spots[i])
			if off < best:
				best = off
				k = i
		var s := k * _apart
		for i in 3:
			s += (spot - flat(s)).dot(way(s))
		return Vector2(s, (spot - flat(s)).dot(way(s).orthogonal() * -1.0))

static var _pieces := {}

## The map's, and where how high they are is kept.
static func lines() -> Array:
	return RCYard.LINES if RCRiver.site == "yard" else LINES

static func kept_in() -> String:
	return "res://maps/yard_roads.json" if RCRiver.site == "yard" else "res://maps/bridge_roads.json"

## Works out how high the roads are, given how high the bare ground is at a spot.
static func survey(ground: Callable) -> Array:
	var all := []
	for line: Array in lines():
		var road := Road.new(line)
		for e in 2:
			var here := _average(road, ground, e, -5.0)
			var behind := _average(road, ground, e, -22.0)
			road.ends[e] = here + 0.05
			road.grades[e] = clampf((here - behind) / 17.0, -0.09, 0.09) * (1.0 if e == 0 else -1.0)
		road.lift = road.long * 0.009 # a slight crown
		for _try in 80: # and over whatever's in the way
			var poke := -INF
			var s := BACK * 2.0
			while s < road.long - BACK * 2.0:
				var p := road.flat(s)
				poke = maxf(poke, float(ground.call(p.x, p.y)) - road.height(s))
				s += 1.0
			if poke < -0.5:
				break
			road.lift += 0.1
		while road.height(road.long / 2.0) < RCRiver.WATER + SHOWN and road.lift < road.long * 0.028: # and its piers out of the river
			road.lift += 0.1
		all.append([road.ends[0], road.ends[1], road.grades[0], road.grades[1], road.lift])
	return all

# How high the ground is on average across the road, about there: how far in from its end, or out if it's less than 0.
static func _average(road: Road, ground: Callable, e: int, far: float) -> float:
	var sum := 0.0
	for i in 5:
		for j in 9:
			var s := far + (i - 2) * 1.5
			s = s if e == 0 else road.long - s
			var p := road.flat(s) + road.way(s).orthogonal() * (j - 4) * 2.0
			sum += float(ground.call(p.x, p.y))
	return sum / 45.0

static func roads(found: Array) -> Array[Road]:
	var all: Array[Road] = []
	for i in lines().size():
		var road := Road.new(lines()[i])
		road.ends = [float(found[i][0]), float(found[i][1])]
		road.grades = [float(found[i][2]), float(found[i][3])]
		road.lift = float(found[i][4])
		all.append(road)
	return all

## The ground at a spot, once it's been made to meet a road: how high it is, and how much of that is the road's doing, 0 to 1.
## Out in front of an end it runs smoothly up to the road. Under the end piece it's banked up to the deck. Further on it's only cut
## away where it would come up through.
static func shaped(road: Road, spot: Vector2, height: float) -> Vector2:
	var near := road.nearest(spot)
	var inward := near.x if near.x < road.long / 2.0 else road.long - near.x
	var aside := maxf(absf(near.y) - WIDTH, 0.0)
	if inward < -34.0 or aside > 18.0:
		return Vector2(height, 0.0)
	var under := 0.03 + 0.47 * smoothstep(0.6, 2.2, inward) + 0.9 * smoothstep(BACK - 3.0, BACK + 5.0, inward)
	var wanted := road.height(near.x) - under
	var much := (1.0 - smoothstep(0.0, 18.0, aside)) * smoothstep(-34.0, -4.0, inward)
	if wanted > height:
		much *= 1.0 - smoothstep(5.0, BACK, inward)
	elif inward > BACK: # hills beside it stay nearer to it
		much *= 1.0 - smoothstep(0.0, lerpf(18.0, 9.0, smoothstep(BACK, BACK + 10.0, inward)), aside)
	return Vector2(lerpf(height, wanted, much), much)

static func build(arena: Node3D, solid: StaticBody3D, looks: bool) -> void:
	if looks:
		_load_kit()
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(kept_in())) if FileAccess.file_exists(kept_in()) else null
	if not (found is Array and found.size() == lines().size()):
		push_error("%s doesn't go with RCBridges.LINES: run \"Update map.bat\"" % kept_in())
		found = survey(RCRiver.ground)
	for road in roads(found):
		_bridge(arena, solid, looks, road)

static func _bridge(arena: Node3D, solid: StaticBody3D, looks: bool, road: Road) -> void:
	# The end pieces: the kit's x 0 is where the first piece starts, and its back is on the bank.
	_lay(arena, looks, "End", road, BACK, 0.0, -BACK)
	_lay(arena, looks, "End", road, road.long - BACK, road.long, -BACK)
	_solid_road(solid, road, 0.0, BACK, DEEP)
	_solid_road(solid, road, road.long - BACK, road.long, DEEP)
	for e in 2:
		_abutment(solid, road.at(BACK if e == 0 else road.long - BACK), road.at(0.0 if e == 0 else road.long))

	var middle := road.long - BACK * 2.0
	var piers := maxi(1, roundi(middle / PIER_APART))
	var gap := (middle - piers * SPAN) / (piers + 1) # filled with links
	var links := maxi(1, roundi(gap / LINK))
	var s := BACK
	for i in piers + 1:
		for k in links:
			_lay(arena, looks, "Link", road, s + gap * k / links, s + gap * (k + 1) / links, LINK)
		_solid_road(solid, road, s, s + gap, LINK_DEEP)
		s += gap
		if i < piers:
			_lay(arena, looks, "Span", road, s, s + SPAN, SPAN)
			_solid_road(solid, road, s, s + SPAN, DEEP)
			_pier(arena, solid, looks, road, s + SPAN / 2.0)
			s += SPAN

# Lays a piece along the road, bent to it: its x 0 goes at `from`, and its x `long` at `to`.
static func _lay(arena: Node3D, looks: bool, piece: String, road: Road, from: float, to: float, long: float) -> void:
	if not looks:
		return
	var start := road.at(from)
	var over := road.at(to) - start
	var node := _place(arena, piece, Transform3D(Basis(), start))
	node.set_instance_shader_parameter("bend_to", over)
	node.set_instance_shader_parameter("bend_from_way", road.run(from) * (to - from))
	node.set_instance_shader_parameter("bend_to_way", road.run(to) * (to - from))
	node.set_instance_shader_parameter("bend_long", long)
	node.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).expand(over).grow(16.0).merge(AABB(Vector3(-13, -28, -13), Vector3(26, 32, 26)))

# A pier under the road there, its head sloping with the road and the rest upright.
static func _pier(arena: Node3D, solid: StaticBody3D, looks: bool, road: Road, s: float) -> void:
	var top := road.at(s)
	var ground := RCRiver.ground(top.x, top.z)
	if ground > top.y - PIER_ROOM:
		return
	var way := road.way(s)
	var across := Vector3(-way.y, 0, way.x)
	var upright := Basis(Vector3(way.x, 0, way.y), Vector3.UP, across)
	var foot := Vector3(top.x, minf(maxf(ground, RCRiver.WATER + 0.1), top.y - FOOT_ROOM), top.z)
	if looks:
		_place(arena, "Head", Transform3D(Basis(road.run(s), Vector3.UP, across), top))
		var down := 0.0
		_place(arena, "Column", Transform3D(upright, top))
		while top.y - down - COLUMN_END > foot.y + 4.0: # the footing's sleeve comes up a bit further than this
			down += COLUMN_STEP
			_place(arena, "Column", Transform3D(upright, top - Vector3(0, down, 0)))
		_place(arena, "Base", Transform3D(upright, foot))
	var saddle := BoxShape3D.new() # under the keels, the neck below it, then the column down to the footing
	saddle.size = Vector3(4.6, 1.6, 19.6)
	RCRobot.add_shape(solid, saddle, Transform3D(upright, top + Vector3(0, -4.4, 0)))
	var neck := BoxShape3D.new()
	neck.size = Vector3(5.4, 2.3, 7.4)
	RCRobot.add_shape(solid, neck, Transform3D(upright, top + Vector3(0, -6.3, 0)))
	var column := BoxShape3D.new()
	var long := top.y - 7.0 - foot.y
	column.size = Vector3(4.8, long, 5.4)
	RCRobot.add_shape(solid, column, Transform3D(upright, foot + Vector3(0, long / 2.0, 0)))
	var points := PackedVector3Array()
	for ring: Array in [[-9.0, 5.5, 5.8], [-0.45, 6.4, 6.7], [0.34, 6.4, 6.7], [2.9, 3.8, 4.1]]: # height, and half its size each way
		for x: float in [-1, 1]:
			for z: float in [-1, 1]:
				points.append(Vector3(x * ring[1], ring[0], z * (ring[2] - ring[1] * 0.28))) # its corners are cut off
				points.append(Vector3(x * ring[1] * 0.72, ring[0], z * ring[2]))
	var footing := ConvexPolygonShape3D.new()
	footing.points = points
	RCRobot.add_shape(solid, footing, Transform3D(upright, foot))

# What robots drive on and bump into along a stretch of the road: straight lengths, meeting at their ends.
static func _solid_road(solid: StaticBody3D, road: Road, from: float, to: float, deep: float) -> void:
	var count := ceili((to - from) / SOLID_STEP)
	for i in count:
		_deck(solid, road.at(lerpf(from, to, float(i) / count)), road.at(lerpf(from, to, float(i + 1) / count)), deep)

# One length of it: the slab, and the barriers either side.
static func _deck(solid: StaticBody3D, from: Vector3, to: Vector3, deep: float) -> void:
	var along := to - from
	var x := along.normalized()
	var z := Vector3(-x.z, 0, x.x).normalized()
	var turn := Basis(x, z.cross(x), z)
	var y := turn.y
	var mid := (from + to) / 2.0
	var long := along.length() + 0.4 # into the next, or there'd be gaps on the outside of the curve
	var slab := BoxShape3D.new()
	slab.size = Vector3(long, deep, WIDTH * 2.0)
	RCRobot.add_shape(solid, slab, Transform3D(turn, mid - y * deep / 2.0))
	for s: float in [-1, 1]:
		var wall := BoxShape3D.new() # the side beam and the rail on it, as one
		var high := 1.85
		wall.size = Vector3(long, high, WIDTH - ROAD)
		RCRobot.add_shape(solid, wall, Transform3D(turn, mid + y * high / 2.0 + z * (WIDTH + ROAD) / 2.0 * s))

# The buried block under an end piece, from its front to its back.
static func _abutment(solid: StaticBody3D, front: Vector3, back: Vector3) -> void:
	var way := Vector3(back.x - front.x, 0, back.z - front.z)
	var x := way.normalized()
	var block := BoxShape3D.new()
	block.size = Vector3(way.length(), 23.0, WIDTH * 2.0)
	RCRobot.add_shape(solid, block, Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(front.x, minf(front.y, back.y) - 14.0, front.z) + way / 2.0))

static func _place(arena: Node3D, piece: String, where: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _pieces[piece]
	node.transform = where
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	((arena as RCArena).scene if arena is RCArena else arena).add_child(node)
	return node

# The kit's meshes, each painted surface given its baked maps.
static func _load_kit() -> void:
	if not _pieces.is_empty():
		return
	var kit: Node = load(KIT).instantiate()
	var detail: Texture2D = load("res://hangar/detail.png")
	var lights := {
		"GLOW": [Color(0.35, 0.9, 1.0), 2.5],
		"WARM": [Color(1.0, 0.55, 0.15), 3.0],
		"VOID": [Color(0.01, 0.01, 0.012), 0.0],
	}
	for piece: String in ["Span", "Link", "Head", "Column", "Base", "End"]:
		var found := kit.find_child(piece, true, false) as MeshInstance3D
		var mesh: ArrayMesh = found.mesh.duplicate()
		var file := piece.to_lower()
		for i in mesh.get_surface_count():
			var was := mesh.surface_get_material(i)
			var called := was.resource_name.to_upper() if was else ""
			var look := ShaderMaterial.new()
			if called == "GRIP":
				look.shader = load("res://maps/bridge/grip.gdshader")
				look.set_shader_parameter("detail_map", detail)
			elif lights.has(called):
				look.shader = load("res://maps/bridge/lamp.gdshader")
				look.set_shader_parameter("color", lights[called][0])
				look.set_shader_parameter("power", lights[called][1])
			else:
				look.shader = load("res://maps/bridge/paint.gdshader")
				look.set_shader_parameter("color_map", load("res://maps/bridge/%s_color.png" % file))
				look.set_shader_parameter("orm_map", load("res://maps/bridge/%s_orm.png" % file))
				look.set_shader_parameter("normal_map", load("res://maps/bridge/%s_normal.png" % file))
				look.set_shader_parameter("detail_map", detail)
			mesh.surface_set_material(i, look)
		_pieces[piece] = mesh
	kit.free()
