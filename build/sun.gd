class_name RCSun
## The sun's shadows from everything that stays put on a map, baked: how high up each line of sunlight first meets something, as a
## picture taken from the sun. Whatever's further down that line is in its shade (maps/sun.gdshaderinc), so it works for the ground,
## for the ship on itself, under what overhangs, and for robots, at any distance. Only robots cast live shadows.
## tools/bake_sun.gd makes them: run it again ("Bake shadows.bat") when what stands on a map has moved. Until then the map goes back to live ones.

const ACROSS := 4096 # the picture's pixels
const DEEP := { "river": 700.0, "yard": 800.0 } # metres along the sunlight that it covers
const HALF := { "river": Vector2(440, 440), "yard": Vector2(400, 340) } # how far from the middle it goes, x and z
const LOW := 10.0 # and from how high to how high
const HIGH := 130.0
const MIDDLE := Vector3(0, 40, 0)

static func file(map: String) -> String:
	return "res://maps/%s_sun.res" % map

## The way the picture's right and up go, and towards the sun.
static func facing() -> Basis:
	var to_sun := Basis.from_euler(RCArena.SUN * PI / 180.0).z
	var up := (Vector3.FORWARD - to_sun * Vector3.FORWARD.dot(to_sun)).normalized()
	return Basis(up.cross(to_sun), up, to_sun)

## How many metres across and down the picture is.
static func size(map: String) -> Vector2:
	var way := facing()
	var most := Vector2.ZERO
	for x: float in [-HALF[map].x, HALF[map].x]:
		for z: float in [-HALF[map].y, HALF[map].y]:
			for y: float in [LOW, HIGH]:
				var at := Vector3(x, y, z) - MIDDLE
				most = most.max(Vector2(absf(at.dot(way.x)), absf(at.dot(way.y))))
	return most * 2.0

## What stays put there: all that's drawn when a map's just been made.
static func standing(arena: RCArena) -> Array[GeometryInstance3D]:
	var all: Array[GeometryInstance3D] = []
	for node: GeometryInstance3D in arena.find_children("*", "GeometryInstance3D", true, false):
		if (node is MeshInstance3D or node is MultiMeshInstance3D) and not arena.fx.is_ancestor_of(node):
			all.append(node)
	return all

## A number for how it all stands, to tell a picture that's out of date. The ground's own shade is baked with the ground.
static func sum(arena: RCArena) -> int:
	var numbers := [RCArena.SUN]
	for node in standing(arena):
		if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or node.has_meta("sun_cast"):
			if not node.get_meta("sun_cast", false):
				continue
		var many := (node as MultiMeshInstance3D).multimesh.instance_count if node is MultiMeshInstance3D else 1
		var at := node.transform # in the drawing: the same however big the map's made
		var on := node.get_parent() as Node3D
		while on != arena.scene and on != arena:
			at = on.transform * at
			on = on.get_parent() as Node3D
		numbers.append([at.origin.snappedf(0.1), many])
	return hash(numbers)

## Has the map use its baked shadows, if they're there and still right, and its things stop casting live ones.
static func use(arena: RCArena, map: String) -> void:
	if not ResourceLoader.exists(file(map)):
		push_warning("%s has no baked shadows: run \"Bake shadows.bat\"" % map)
		return
	var tops: Texture2D = load(file(map))
	if tops.get_meta("sum", 0) != sum(arena):
		push_warning("%s has changed since its shadows were baked: run \"Bake shadows.bat\"" % map)
		return
	var by := RCRiver.bigger()
	arena.sunlight = {
		"bigger": by,
		"sun_tops": tops, "sun_near": tops.get_meta("near"), "sun_land": arena.ground_look().get_shader_parameter("baked"),
		"sun_land_size": float(RCRiver.GROUND_SIZE), "sun_middle": arena.global_position + RCRiver.real(MIDDLE), "sun_right": facing().x, "sun_up": facing().y,
		"sun_size": size(map) * by, "sun_deep": DEEP[map] * by, "sun_half": HALF[map] * by,
	}
	for node in standing(arena):
		node.set_meta("sun_cast", node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for look in looks_of(node):
			if not look in arena.sunlit:
				arena.sunlit.append(look)
				light(look, arena)

## Goes back to live shadows, as things there are being moved about.
static func stop(arena: RCArena) -> void:
	if arena.sunlight.is_empty():
		return
	for node in standing(arena):
		if node.get_meta("sun_cast", false):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for look in arena.sunlit:
		look.set_shader_parameter("sun_size", Vector2.ZERO)
	arena.sunlight = {}
	RCModels.light(arena)

static func looks_of(node: GeometryInstance3D) -> Array[ShaderMaterial]:
	var looks: Array[ShaderMaterial] = []
	var mesh: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else (node as MultiMeshInstance3D).multimesh.mesh if (node as MultiMeshInstance3D).multimesh else null
	var all: Array = [node.material_override]
	if mesh:
		for i in mesh.get_surface_count():
			all.append((node as MeshInstance3D).get_active_material(i) if node is MeshInstance3D else mesh.surface_get_material(i))
	for look: Variant in all:
		if look is ShaderMaterial and not look in looks:
			looks.append(look)
	return looks

## Puts a material in the map's baked shade. One without it (maps/sun.gdshaderinc) doesn't mind.
static func light(look: ShaderMaterial, arena: RCArena) -> void:
	for named: String in arena.sunlight:
		look.set_shader_parameter(named, arena.sunlight[named])
