@tool
extends RefCounted
## Copies one half of a Terrain3D onto the other, flipped across x = 0. Used by the plugin's menu items.

# Every point on the side being written takes the height, texture and colour of its mirror image.
static func copy_half(terrain: Node3D, from_left: bool) -> void:
	var data: Object = terrain.get("data")
	var spacing: float = terrain.get("vertex_spacing")
	var size: int = terrain.get("region_size")
	var sources: Array = data.get("region_locations").filter(func(at: Vector2i) -> bool: return (at.x < 0) == from_left)
	var written := {}
	for source: Vector2i in sources:
		var target := Vector2i(-source.x - 1, source.y)
		if not data.call("has_region", target):
			data.call("add_region_blank", target)
		written[target] = true
		for j in size:
			for i in size:
				# The point i, j of the target region, and where its mirror image is.
				var point := Vector3((target.x * size + i) * spacing, 0, (target.y * size + j) * spacing)
				var mirrored := Vector3(-point.x, 0, point.z)
				if is_zero_approx(point.x):
					continue # on the line itself
				for map in 3: # height, control (the painted textures), colour
					data.call("set_pixel", map, point, data.call("get_pixel", map, mirrored))
	for target: Vector2i in written:
		data.call("set_region_modified", target, true)
	data.call("calc_height_range", true)
	data.call("update_maps", 3, true, false)

static func snapshot(data: Object) -> Dictionary:
	var maps := {}
	for at: Vector2i in data.get("region_locations"):
		var region: Object = data.call("get_region", at)
		maps[at] = [region.call("get_map", 0).duplicate(), region.call("get_map", 1).duplicate(), region.call("get_map", 2).duplicate()]
	return maps

static func restore(terrain: Node3D, maps: Dictionary) -> void:
	var data: Object = terrain.get("data")
	for at: Vector2i in maps:
		if not data.call("has_region", at):
			data.call("add_region_blank", at)
		var region: Object = data.call("get_region", at)
		for map in 3:
			region.call("set_map", map, maps[at][map].duplicate())
		data.call("set_region_modified", at, true)
	data.call("calc_height_range", true)
	data.call("update_maps", 3, true, false)
