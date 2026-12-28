extends SceneTree
## Works out where every clump of the yard's grass and every loose stone goes, once, and keeps them in maps/yard.loose for build/grass.gd.
## "Update yard.bat" runs it after building the ground:
##     godot --headless --path . -s tools/scatter.gd
## Each carpet is the same handful of spots on every tile, turned four ways. Stones are only kept where there is one. Grass has the shader's
## own say in it as well (maps/grass.gdshader): what it'd never show is left out where that's a good part of a square, and elsewhere all the
## squares use the same list, which takes no more memory however many there are.

const MOSTLY := 0.6 # with this much of it growing, a square uses the whole list

var _cover: Image
var _kinds: Image
var _patterns: Image
var _heights: PackedFloat32Array
var _spots: Array[Transform3D] = [] # this carpet's
var _rows: Array = []
var _bare := RCYardLook.value("bare_lots")

func _init() -> void:
	RCRiver.use("yard")
	RCRiver.ground(0, 0) # reads the heights
	_heights = RCRiver._ground_heights
	var land: Node = load("res://maps/yard.scn").instantiate()
	for node: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		var look := node.mesh.surface_get_material(0) as ShaderMaterial
		if look and look.get_shader_parameter("kinds"):
			_cover = _picture(look, "cover")
			_kinds = _picture(look, "kinds")
			_patterns = _picture(look, "patterns")
			break
	land.free()
	var laid := []
	for k in RCGrass.CARPETS.size():
		var carpet: Array = RCGrass.CARPETS[k]
		laid.append(_carpet("grass", carpet[0], roundi(carpet[1] * RCYardLook.to_build("grass_lots")), 8 + k, 2 if k < 1 else 1, Vector2.ZERO))
	for carpet: Array in RCGrass.STONES:
		laid.append(_carpet("stones", carpet[0], roundi(carpet[1] * RCYardLook.to_build("stone_lots")), carpet[7], 1, carpet[6]))
	var file := FileAccess.open(RCGrass.KEPT, FileAccess.WRITE)
	file.store_buffer(var_to_bytes(laid).compress(FileAccess.COMPRESSION_GZIP))
	file.close()
	RCYardLook.note_built(["grass_lots", "stone_lots", "bare_lots"])
	print("SCATTER OK ", FileAccess.get_file_as_bytes(RCGrass.KEPT).size() / 1048576, " MB")
	quit()

func _picture(look: ShaderMaterial, named: String) -> Image:
	var picture := (look.get_shader_parameter(named) as Texture2D).get_image()
	if picture.is_compressed():
		picture.decompress()
	picture.clear_mipmaps()
	return picture

# [the lists, the squares]: see RCGrass._lay(). `parts`: how many squares across a tile's cut into.
func _carpet(what: String, wide: float, count: int, number: int, parts: int, sizes: Vector2) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	var rows := ceili(sqrt(count))
	var order := range(count) # mixed up, so leaving the last ones out thins it evenly
	for i in range(count - 1, 0, -1):
		var other := dice.randi() % (i + 1)
		var was: int = order[i]
		order[i] = order[other]
		order[other] = was
	_spots.resize(count)
	for i in count: # evenly, but not in rows
		var spot := Vector2(i % rows + dice.randf(), i * rows / count + dice.randf()) / rows - Vector2.ONE * 0.5
		var turned := Basis(Vector3.UP, roundf(dice.randf() * 256.0) / 256.0 * TAU).scaled(Vector3.ONE * snappedf(dice.randf_range(0.85, 1.2), 0.01))
		_spots[order[i]] = Transform3D(turned, (Vector3(spot.x, 0, spot.y) * wide).snappedf(1.0 / 256.0)) # rounded, so the file's small
	var tiles := []
	for j in range(-ceili(RCGrass.OVER.y / wide), ceili(RCGrass.OVER.y / wide)):
		for i in range(-ceili(RCGrass.OVER.x / wide), ceili(RCGrass.OVER.x / wide)):
			if _between(Rect2(Vector2(i, j) * wide, Vector2.ONE * wide)).y > RCRiver.WATER + 0.5:
				tiles.append([Vector2(i + 0.5, j + 0.5) * wide, dice.randi() % 4])
	_rows = []
	_rows.resize(tiles.size())
	var work := WorkerThreadPool.add_group_task(func(k: int) -> void: _rows[k] = _tile(what, wide, parts, sizes, tiles[k], number * 100003 + k), tiles.size())
	WorkerThreadPool.wait_for_group_task_completion(work)

	var part := wide / parts
	var lists := []
	if what == "grass":
		for q in parts * parts:
			lists.append(_list(_spots.filter(func(spot: Transform3D) -> bool: return _part(spot.origin, wide, parts) == q)))
	var squares := []
	var things := 0
	for k in tiles.size():
		for q in parts * parts:
			var found: Array = _rows[k][q]
			if found[0].is_empty():
				continue
			var on := Rect2(Vector2(q % parts, q / parts) * part - Vector2.ONE * wide / 2.0, Vector2.ONE * part)
			var turned := Basis(Vector3.UP, tiles[k][1] * PI / 2.0)
			var one := turned * Vector3(on.position.x, 0, on.position.y)
			var two := turned * Vector3(on.end.x, 0, on.end.y)
			var over := Rect2(tiles[k][0] + Vector2(one.x, one.z), Vector2.ZERO).expand(tiles[k][0] + Vector2(two.x, two.z))
			var between := _between(over)
			var whole: bool = what == "grass" and found[1] > MOSTLY
			if not whole:
				lists.append(found[0])
			things += (lists[q] if whole else found[0]).size() / RCGrass.FLOATS
			squares.append([q if whole else lists.size() - 1, tiles[k][1], tiles[k][0], on, between.x, between.y])
	print("SCATTER ", what, " ", number, ": ", tiles.size() * count, " spots, ", things, " used, in ", squares.size(), " squares")
	return [lists, squares]

static func _part(at: Vector3, wide: float, parts: int) -> int:
	return clampi(int((at.z / wide + 0.5) * parts), 0, parts - 1) * parts + clampi(int((at.x / wide + 0.5) * parts), 0, parts - 1)

# For each square of a tile: what's on it, and how much of what could be.
func _tile(what: String, wide: float, parts: int, sizes: Vector2, tile: Array, number: int) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	var turned := Basis(Vector3.UP, tile[1] * PI / 2.0)
	var found := []
	var all := PackedInt32Array()
	for q in parts * parts:
		found.append([])
	all.resize(parts * parts)
	for spot in _spots:
		var q := _part(spot.origin, wide, parts)
		all[q] += 1
		var off := turned * spot.origin
		var at: Vector2 = tile[0] + Vector2(off.x, off.z)
		if what == "grass":
			if _grows(at) > 0.01:
				found[q].append(spot)
			continue
		var big := _stone(at, sizes, dice)
		if big > 0.0:
			found[q].append(Transform3D(spot.basis * snappedf(big, 0.002), spot.origin))
	var squares := []
	for q in parts * parts:
		squares.append([_list(found[q]), found[q].size() / float(maxi(all[q], 1))])
	return squares

static func _list(spots: Array) -> PackedFloat32Array:
	var list := PackedFloat32Array()
	for spot: Transform3D in spots:
		var b := spot.basis
		var o := spot.origin
		list.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
	return list

# The lowest and highest ground there.
func _between(over: Rect2) -> Vector2:
	var across := RCRiver.GROUND_SIZE
	var found := Vector2(INF, -INF)
	for z in range(floori(over.position.y), ceili(over.end.y) + 1):
		for x in range(floori(over.position.x), ceili(over.end.x) + 1):
			var here := _heights[(z + across / 2) * across + x + across / 2]
			found = Vector2(minf(found.x, here), maxf(found.y, here))
	return found

# A map's picture there, as a shader sees it.
static func _see(picture: Image, at: Vector2) -> Color:
	var across := picture.get_width()
	var spot := (at + Vector2.ONE * (RCRiver.GROUND_SIZE * 0.5 + 0.5)) / RCRiver.GROUND_SIZE * across - Vector2.ONE * 0.5
	var x := clampi(floori(spot.x), 0, across - 2)
	var y := clampi(floori(spot.y), 0, across - 2)
	var part := (spot - Vector2(x, y)).clampf(0.0, 1.0)
	return picture.get_pixel(x, y).lerp(picture.get_pixel(x + 1, y), part.x).lerp(picture.get_pixel(x, y + 1).lerp(picture.get_pixel(x + 1, y + 1), part.x), part.y)

# How big the stone there is, 0 if there's none: thick along the roads' edges and at the foot of cliffs, thin where it's only bare, and none
# where wheels go.
func _stone(at: Vector2, sizes: Vector2, dice: RandomNumberGenerator) -> float:
	var chance := dice.randf()
	var grown := dice.randf()
	var worn := _see(_cover, at)
	var foot := smoothstep(3.6, 6.0, worn.b * 12.0)
	if foot <= 0.0:
		return 0.0
	var kind := _see(_kinds, at)
	var pattern := _see(_patterns, at)
	var off := worn.b * 12.0 + (pattern.a - 0.5) * 4.0
	var verge := smoothstep(4.6, 7.0, off) * (1.0 - smoothstep(8.5, 11.8, off))
	var lots := maxf(maxf(verge * 0.80, worn.g * 0.95), worn.r * 0.34) * foot
	lots *= smoothstep(0.30, 0.70, pattern.a * 0.55 + pattern.b * 0.45) * 1.45 + 0.04 * worn.r # in drifts
	lots *= smoothstep(0.3, 0.9, kind.b) * (1.0 - smoothstep(0.75, 0.95, kind.r))
	return lerpf(sizes.x, sizes.y, pow(grown, 5.0) * (0.5 + 0.5 * maxf(verge, worn.g))) if chance < lots else 0.0

# How well grass grows there, 0 to 1: as in maps/grass.gdshader.
func _grows(at: Vector2) -> float:
	var worn := _see(_cover, at)
	var kind := _see(_kinds, at)
	var rock := maxf(kind.r, 1.0 - smoothstep(0.62, 0.84, kind.a))
	var grows := (1.0 - smoothstep(0.15, 0.5, rock)) * (1.0 - smoothstep(0.25, 0.6, worn.g)) * (1.0 - smoothstep(0.1, 0.4, kind.g)) * smoothstep(0.3, 0.9, kind.b)
	if grows <= 0.0:
		return 0.0
	var pattern := _see(_patterns, at)
	var tufts := (pattern.b - 0.5) * 0.55 + (pattern.a - 0.5) * 0.25
	var track := (1.0 - smoothstep(3.0, 7.5, worn.b * 12.0 + tufts * 3.6)) * worn.a
	var bare := maxf(minf(worn.r * _bare, 1.0), track)
	bare = clampf(bare + tufts * (1.6 - track) * bare * (1.5 - bare), 0.0, 1.0)
	return grows * (1.0 - smoothstep(0.30, 1.0, bare))
