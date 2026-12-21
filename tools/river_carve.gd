extends SceneTree
## Carves the river into the river map's terrain: a shallow channel running north to south down the middle of the map,
## splitting round the central island, with sand banks sloping up to the ground on both sides and a beach round the
## island's cliff. Left and right are mirror images. Run after tools/cliff_plateau.gd (which flattens round the island),
## and don't save the editor's copy of the scene over it afterwards:
##   godot --headless --path . -s tools/river_carve.gd

const SCENE := "res://maps/river_terrain.tscn"
const MIDDLE := Vector3(0, 0, 2560)
const GROUND := 20.0
const WATER := 17.0 # keep in step with RCRiver.WATER
const BED := 15.5 # the deepest the river gets: shallow enough to drive through
const SHELF := 8.0 # metres from the waterline out to where the bed is deepest
const BEACH := 22.0 # metres of sand from the waterline up to the ground
const HALF_WIDTH := 40.0 # from the middle of the channel to its waterline, north and south of the island
const AROUND := 165.0 # how far from the island's middle the channel's outer waterline goes round it
const ISLAND := 112.0 # how far from the island's middle its own waterline is: its beach reaches the ground by KEEP
const KEEP := 90.0 # nothing nearer the island's middle than this is touched: the cliff's foot stays on the ground
const ENDS := 480.0 # the river closes this far north and south of the middle, past the edge of play
const BLEND := 20.0 # how smoothly the channel widens round the island
const HALF := 512.0 # the terrain reaches this far from the middle
const SPACING := 2.0

func _initialize() -> void:
	var map: Node3D = load(SCENE).instantiate()
	map.set("collision_mode", 0)
	root.add_child(map)
	for i in 3:
		await process_frame
	var data: Object = map.get("data")
	var carved := 0
	var x := -HALF
	while x < HALF:
		var z := -HALF
		while z < HALF:
			var away := Vector2(x, z).length()
			if away >= KEEP:
				var height := _height(_river(x, z))
				data.call("set_height", MIDDLE + Vector3(x, 0, z), height)
				if height < GROUND:
					carved += 1
			z += SPACING
		x += SPACING
	data.call("calc_height_range", true)
	data.call("save_directory", map.get("data_directory"))
	print("RIVER carved ", carved, " points; at the middle of the channel north of the island ", _height(_river(0, -300)),
		", on the island's beach at 100 m ", _height(_river(100, 0)), ", in the channel beside it at 140 m ", _height(_river(140, 0)))
	quit()

## How far a point is outside the river's waterline, in metres: below 0 is in the water.
func _river(x: float, z: float) -> float:
	var away := Vector2(x, z).length()
	var outside := _smooth_min(absf(x) - HALF_WIDTH, away - AROUND, BLEND)
	outside = maxf(outside, ISLAND - away) # the island
	return maxf(outside, absf(z) - ENDS)

func _height(outside: float) -> float:
	if outside < 0.0:
		return lerpf(WATER, BED, smoothstep(0.0, SHELF, -outside))
	return lerpf(WATER, GROUND, smoothstep(0.0, BEACH, outside))

func _smooth_min(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)
