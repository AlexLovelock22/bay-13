class_name RCColours
## What colour things are where a shot lands, for the dust it knocks off them (build/effects.gd). Robots' blocks know theirs, and the
## ground has a picture of itself. For everything else tools/note_colours.gd has been round each piece and written down its paint
## in a few hundred places: this goes by the nearest few.

const NOTES := "res://maps/colours.json"
const PATCH := 16.0 # metres: how finely the map's cut up, to know what's near
const ROCK := Color(0.20, 0.19, 0.17)
const FLOOR := Color(0.30, 0.31, 0.33) # the test area's
const METAL := Color(0.30, 0.31, 0.33)
const PAINTED := Color(0.60, 0.585, 0.54) # what the props are in their pictures: BAKED in maps/props/prop.gdshader

class Piece:
	var spots := PackedVector3Array()
	var facing := PackedVector3Array()
	var colours := PackedColorArray() # their alpha is how much of it is paint

class Placed:
	var piece: Piece
	var back: Transform3D # from the world to it
	var box: AABB
	var paint := PAINTED

static var _pieces := {} # mesh's name -> Piece
var _arena: RCArena
var _ground: Image # from above
var _near := {} # patch -> what's in it

func _init(arena: RCArena) -> void:
	_arena = arena
	if arena.map == "test":
		return
	_read()
	for node: MeshInstance3D in arena.find_children("Ground_*", "MeshInstance3D", true, false):
		var look := node.get_active_material(0) as ShaderMaterial
		var whole: Variant = look.get_shader_parameter("whole") if look else null
		if whole is Texture2D:
			_ground = whole.get_image()
			if _ground and _ground.is_compressed():
				_ground.decompress()
			break
	for node: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		var piece: Piece = _pieces.get(node.mesh.resource_name if node.mesh else "")
		if not piece:
			continue
		var placed := Placed.new()
		placed.piece = piece
		placed.back = node.global_transform.affine_inverse()
		placed.box = node.mesh.get_aabb().grow(0.4)
		var look := node.get_active_material(0) as ShaderMaterial
		var paint: Variant = look.get_shader_parameter("paint") if look else null
		if paint is Color:
			placed.paint = (paint as Color).srgb_to_linear()
		var room := node.global_transform * placed.box
		for x in range(floori(room.position.x / PATCH), floori(room.end.x / PATCH) + 1):
			for z in range(floori(room.position.z / PATCH), floori(room.end.z / PATCH) + 1):
				_near.get_or_add(Vector2i(x, z), []).append(placed)

## What a shot hit (RCArena.trace). Linear, like all the colours in build/effects.gd.
func of(hit: Dictionary) -> Color:
	var block: RCGrid.Block = hit.get("block")
	if block:
		var paint: Color = RCGrid.PALETTE[block.color]
		return paint if RCGrid.is_structural(block.type) else paint.lerp(METAL, 0.45) # the rest are part bare metal
	if _arena.map == "test" or hit.get("crate"):
		return FLOOR
	var at: Vector3 = hit.position
	var local := at - _arena.global_position
	var slope := Vector2(RCRiver.ground(local.x + 0.5, local.z) - RCRiver.ground(local.x - 0.5, local.z), RCRiver.ground(local.x, local.z + 0.5) - RCRiver.ground(local.x, local.z - 0.5))
	if (local.y - RCRiver.ground(local.x, local.z)) / sqrt(1.0 + slope.length_squared()) < 0.15: # how far off it, straight out
		return _ground_at(local)
	var sum := Color(0, 0, 0, 0)
	var weight := 0.0
	for placed: Placed in _near.get(Vector2i(floori(at.x / PATCH), floori(at.z / PATCH)), []):
		var there := placed.back * at
		if not placed.box.has_point(there):
			continue
		var out: Vector3 = (placed.back.basis * hit.normal).normalized()
		var spots := placed.piece.spots
		var facing := placed.piece.facing
		for i in spots.size():
			var off := there.distance_squared_to(spots[i])
			if off > 4.0 or out.dot(facing[i]) < 0.3: # that's its other side
				continue
			var noted := placed.piece.colours[i]
			var repainted := Color(noted.r * placed.paint.r / PAINTED.r, noted.g * placed.paint.g / PAINTED.g, noted.b * placed.paint.b / PAINTED.b)
			var counts := (0.25 + noted.a) / pow(off + 0.02, 2.0) # nearly all from the nearest few, and more from paint
			sum += noted.lerp(repainted, noted.a) * counts
			weight += counts
	if weight <= 0.0:
		return ROCK
	return Color(sum.r / weight, sum.g / weight, sum.b / weight)

## How far under the river somewhere is: less than nothing if it isn't.
func depth(at: Vector3) -> float:
	return -INF if _arena.map == "test" else _arena.global_position.y + RCRiver.WATER - at.y

## Whether that's in the river or over it.
func over_water(at: Vector3) -> bool:
	var local := at - _arena.global_position
	return _arena.map != "test" and RCRiver.ground(local.x, local.z) < RCRiver.WATER

## The ground's colour there, on a map with any.
func ground_at(at: Vector3) -> Color:
	return FLOOR if _arena.map == "test" else _ground_at(at - _arena.global_position)

func _ground_at(local: Vector3) -> Color:
	if not _ground:
		return ROCK
	var on := (Vector2(local.x, local.z) / 1024.0 + Vector2(0.5, 0.5)) * Vector2(_ground.get_size()) # as in maps/canyon.gdshader
	var found := _ground.get_pixel(clampi(int(on.x), 0, _ground.get_width() - 1), clampi(int(on.y), 0, _ground.get_height() - 1)).srgb_to_linear()
	found.a = 1.0
	return found

static func _read() -> void:
	if _pieces or not FileAccess.file_exists(NOTES):
		return
	var notes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NOTES))
	for named: String in notes:
		var piece := Piece.new()
		var spots := Marshalls.base64_to_raw(notes[named][0]).to_float32_array()
		var colours := Marshalls.base64_to_raw(notes[named][1])
		var ways := Marshalls.base64_to_raw(notes[named][2])
		for i in spots.size() / 3:
			piece.facing.append(Vector3(ways[i * 3] - 128, ways[i * 3 + 1] - 128, ways[i * 3 + 2] - 128) / 127.0)
			piece.spots.append(Vector3(spots[i * 3], spots[i * 3 + 1], spots[i * 3 + 2]))
			piece.colours.append(Color8(colours[i * 4], colours[i * 4 + 1], colours[i * 4 + 2], colours[i * 4 + 3]).srgb_to_linear())
		_pieces[named] = piece
