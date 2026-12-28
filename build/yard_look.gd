class_name RCYardLook
## How the yard's ground and what grows on it look: what the test area's sliders change (build/look_panel.gd), kept in maps/yard_look.json. Most
## of it is only how things are drawn (maps/yard_look.gdshaderinc), so it shows at once. How many there are can only go down until "Update
## yard.bat" is run, and boulders and trees wait for that altogether, as boulders are solid. What was last built is in maps/yard_built.json.

const KEPT := "res://maps/yard_look.json"
const BUILT := "res://maps/yard_built.json"
enum { NOW, MORE, BOTH, BUILD } # shows at once; more than was built has to wait; shows at once, but the grass only follows once it's built; waits
## Section -> what's in it: its name here, what it's called, the least, the most, as it was made, and when it shows.
const ROWS := {
	"GRASS": [["grass_lots", "Thickness", 0.0, 1.6, 1.0, MORE], ["grass_height", "Height", 0.4, 2.0, 1.0, NOW], ["grass_green", "Dry to green", -1.0, 1.0, 0.0, NOW],
		["grass_light", "Brightness", 0.6, 1.4, 1.0, NOW], ["flowers_lots", "Flowers", 0.0, 3.0, 1.0, NOW]],
	"DIRT AND ROADS": [["bare_lots", "Bare patches", 0.4, 1.6, 1.0, BOTH], ["dirt_warm", "Grey to red", -1.0, 1.0, 0.0, NOW], ["dirt_light", "Brightness", 0.6, 1.4, 1.0, NOW],
		["ruts_deep", "Wheel ruts", 0.0, 2.0, 1.0, NOW], ["puddles_lots", "Puddles", 0.0, 1.5, 1.0, NOW]],
	"ROCK": [["rock_light", "Brightness", 0.6, 1.4, 1.0, NOW], ["moss_lots", "Moss", 0.0, 2.0, 1.0, NOW]],
	"SMALL STONES": [["stone_lots", "How many", 0.0, 2.0, 1.0, MORE], ["stone_size", "Size", 0.5, 2.0, 1.0, NOW]],
	"BUSHES": [["bush_lots", "How many", 0.0, 2.0, 1.0, MORE], ["bush_size", "Size", 0.5, 1.6, 1.0, NOW]],
	"BOULDERS AND TREES": [["boulder_lots", "Boulders", 0.0, 2.0, 1.0, BUILD], ["boulder_size", "Boulder size", 0.5, 1.6, 1.0, BUILD], ["tree_lots", "Trees at the edges", 0.0, 1.5, 1.0, BUILD]],
}
## Those that are only told to the shaders.
const TOLD := ["grass_height", "grass_green", "grass_light", "flowers_lots", "bare_lots", "dirt_warm", "dirt_light", "ruts_deep", "puddles_lots", "rock_light", "moss_lots", "stone_size", "bush_size"]
const SHADERS := ["canyon.gdshader", "canyon_rock.gdshader", "grass.gdshader", "plants.gdshader", "stones.gdshader", "stones_shade.gdshader"]

static var values := _read(KEPT) # only those that have been changed
static var built := _read(BUILT) # as they were then

static func _read(path: String) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
	if found is not Dictionary:
		push_warning("%s can't be read" % path)
		return {}
	var good := {}
	for row in rows():
		if found.get(row[0]) is float:
			good[row[0]] = clampf(found[row[0]], row[2], row[3])
	return good

static func rows() -> Array:
	var all := []
	for section: Array in ROWS.values():
		all.append_array(section)
	return all

static func row(key: String) -> Array:
	return rows().filter(func(one: Array) -> bool: return one[0] == key)[0]

static func value(key: String) -> float:
	return values.get(key, row(key)[4])

static func change(key: String, to: float) -> void:
	if is_equal_approx(to, row(key)[4]):
		values.erase(key)
	else:
		values[key] = snappedf(to, 0.01)

static func save() -> bool:
	return _write(KEPT, values)

static func _write(path: String, what: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(what, "\t") + "\n")
	return true

## How many of them to build: never fewer than usual, so there are some to put back at once.
static func to_build(key: String) -> float:
	return maxf(value(key), 1.0)

## What tools/ call once they've built these.
static func note_built(keys: Array) -> void:
	built = _read(BUILT) # the other tool's are there too
	for key: String in keys:
		built[key] = to_build(key) if row(key)[5] == MORE else value(key)
	_write(BUILT, built)

## How many of those that were built are to be shown.
static func share(key: String) -> float:
	return clampf(value(key) / built.get(key, 1.0), 0.0, 1.0)

## Whether some of what that's set to can't be seen until it's built.
static func waits(key: String) -> bool:
	var was: float = built.get(key, row(key)[4])
	match row(key)[5]:
		NOW:
			return false
		MORE:
			return value(key) > was + 0.001
	return not is_equal_approx(value(key), was)

## Shows it all on that map, which has to be the yard, or only these, which is quicker.
static func show(arena: RCArena, only := []) -> void:
	if not arena.has_meta("looks"):
		var found := {}
		for node: GeometryInstance3D in arena.find_children("*", "GeometryInstance3D", true, false):
			if not (node is MeshInstance3D or node is MultiMeshInstance3D):
				continue
			for look in RCSun.looks_of(node):
				if look.shader.resource_path.get_file() in SHADERS:
					found[look] = true
		arena.set_meta("looks", found.keys())
	var big := arena._crags.values().map(func(one: Array) -> Material: return one[0].surface_get_material(0)) # these come later, as they're put out
	for look: ShaderMaterial in arena.get_meta("looks") + big:
		for key: String in only if only else TOLD:
			if key in TOLD:
				look.set_shader_parameter(key, value(key))
		if not only or "bush_lots" in only:
			look.set_shader_parameter("bush_share", share("bush_lots"))
	for lots: String in ["grass_lots", "stone_lots"]:
		if not only or lots in only:
			RCGrass.thin(arena, lots, RCSettings.value("ground"))
