extends SceneTree
## Measures guns' and legs' models, for shots to hit where they really are (build/moving_hits.gd), and writes build/part_hits.gd.
## Run it after changing the model of either (the packaged server has no models, so it can't be done as the game starts):
##   Godot --headless --path <this folder> --script res://tools/bake_hits.gd

const Part = RCGrid.Part
const TO := "res://build/part_hits.gd"
const SLICE := 0.05 # metres
const FINE := 12 # spots looked at along each side of a face
const BARREL := Vector2(0.15, 0.3) # the least a barrel is half as wide as, and as tall as: as thin as they look, they're too hard to hit

func _init() -> void:
	RCModels._load_meshes()
	var rows := {}
	for part: int in [Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.LEG]:
		for tier in range(1, RCTiers.COUNT + 1):
			var kind := RCTiers.kind(part, tier)
			if not RCTiers.exists(kind):
				continue
			if part == Part.LEG:
				for piece in RCLegSize.of(kind).pieces:
					rows[piece] = [RCModels.full[piece].get_aabb()]
				continue
			var base: String = RCTiers.pieces(kind)[0]
			var box: AABB = RCModels.full[base].get_aabb()
			rows[base] = [box.expand(Vector3.ZERO)] # down to the block it's on, over its mount
			var gun: String = RCMovingHits.gun_piece(kind)
			rows[gun] = _gun(RCModels.full[gun])
	var text := "class_name RCPartHits\n## Made by tools/bake_hits.gd from the models: run that again rather than changing this.\n"
	text += "## A piece of a gun or a leg -> the boxes shots hit it by, in metres from where it hinges. A gun's are its body, then its barrel.\n\nconst BOXES := {\n"
	for piece: String in rows:
		text += "\t\"%s\": [%s],\n" % [piece, ", ".join(rows[piece].map(func(b: AABB) -> String: return "AABB(Vector3(%.3f, %.3f, %.3f), Vector3(%.3f, %.3f, %.3f))" % [b.position.x, b.position.y, b.position.z, b.size.x, b.size.y, b.size.z]))]
	var file := FileAccess.open(TO, FileAccess.WRITE)
	file.store_string((text + "}\n").replace("\n", "\r\n"))
	print("HITS ", rows.size(), " pieces")
	quit()

# A box for its body and one for its barrel, split wherever leaves the least empty room in them.
func _gun(mesh: Mesh) -> Array:
	var slices := {}
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		for u in FINE + 1:
			for v in FINE + 1 - u:
				var p := faces[i] + (faces[i + 1] - faces[i]) * (float(u) / FINE) + (faces[i + 2] - faces[i]) * (float(v) / FINE)
				var slice := floori(p.z / SLICE)
				slices[slice] = (slices[slice] as AABB).expand(p) if slices.has(slice) else AABB(p, Vector3.ZERO)
	var along := slices.keys()
	along.sort()
	var best := []
	var least := INF
	for k in range(1, along.size()):
		var two := [_join(slices, along.slice(0, k)), _join(slices, along.slice(k))]
		if two[0].get_volume() + two[1].get_volume() < least and two[1].end.z > 0.3:
			least = two[0].get_volume() + two[1].get_volume()
			best = two
	var barrel: AABB = best[1]
	var wide := maxf(barrel.size.x, BARREL.x * 2.0)
	var tall := maxf(barrel.size.y, BARREL.y)
	var middle := barrel.get_center()
	best[1] = AABB(Vector3(middle.x - wide / 2.0, middle.y - tall / 2.0, barrel.position.z), Vector3(wide, tall, barrel.size.z))
	return best

func _join(slices: Dictionary, some: Array) -> AABB:
	return some.reduce(func(all: AABB, k: int) -> AABB: return all.merge(slices[k]), slices[some[0]])
