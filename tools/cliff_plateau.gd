extends SceneTree
## Raises the river map's terrain inside the ring of rocks to the top of the cliff, with the drop back down hidden inside
## the stone. It measures the wall all the way round, at heights from the ground to the top, and puts the plateau's edge
## where the wall is thick enough to hide the slope between the terrain's points. Run with the editor's copy of the
## scene not saved over it afterwards:
##   godot --headless --path . -s tools/cliff_plateau.gd

const SCENE := "res://maps/river_terrain.tscn"
const MIDDLE := Vector3(0, 0, 2560)
const GROUND := 20.0
const TOP := 51.5 # the plateau: just under the rock tops, so a lip of stone stands round it
const REACH := 110.0 # metres out from the middle, past the wall
const ANGLES := 720
const HEIGHTS := [21.0, 24.0, 28.0, 32.0, 36.0, 40.0, 44.0, 48.0, 50.5]
const SPACING := 2.0

func _initialize() -> void:
	var map: Node3D = load(SCENE).instantiate()
	map.set("collision_mode", 0) # only the rocks for the rays to meet
	root.add_child(map)
	for i in 4:
		await physics_frame
	var space := map.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	var inner := PackedFloat32Array() # how far out the wall's inside is, at its furthest, at each angle
	var outer := PackedFloat32Array() # and its outside, at its nearest
	var missing := 0
	for a in ANGLES:
		var angle := a * TAU / ANGLES
		var out := Vector3(cos(angle), 0, sin(angle))
		var near := -INF
		var far := INF
		for height: float in HEIGHTS:
			ray.from = MIDDLE + Vector3(0, height, 0)
			ray.to = ray.from + out * REACH
			var hit := space.intersect_ray(ray)
			ray.from = MIDDLE + Vector3(0, height, 0) + out * REACH
			ray.to = MIDDLE + Vector3(0, height, 0)
			var back := space.intersect_ray(ray)
			if hit.is_empty() or back.is_empty():
				near = NAN # through a crack between rocks: its neighbours decide
				break
			near = maxf(near, Vector2(hit.position.x - MIDDLE.x, hit.position.z - MIDDLE.z).length())
			far = minf(far, Vector2(back.position.x - MIDDLE.x, back.position.z - MIDDLE.z).length())
		if is_nan(near):
			missing += 1
			inner.append(NAN)
			outer.append(NAN)
		else:
			inner.append(near)
			outer.append(far)
	_fill(inner)
	_fill(outer)

	var edge := PackedFloat32Array() # the plateau's edge: halfway through the wall
	var thin := 0
	for a in ANGLES:
		edge.append((inner[a] + outer[a]) / 2.0)
		if outer[a] - inner[a] < SPACING * 2.0 * sqrt(2.0):
			thin += 1

	var data: Object = map.get("data")
	var raised := 0
	var x := -REACH
	while x <= REACH:
		var z := -REACH
		while z <= REACH:
			var away := Vector2(x, z).length()
			var at := fposmod(atan2(z, x), TAU) / TAU * ANGLES
			var a := int(at) % ANGLES
			var limit := lerpf(edge[a], edge[(a + 1) % ANGLES], at - floorf(at))
			if away <= limit:
				data.call("set_height", MIDDLE + Vector3(x, 0, z), TOP)
				raised += 1
			elif away < 90.0: # from any earlier run; past that is the river's, from tools/river_carve.gd
				data.call("set_height", MIDDLE + Vector3(x, 0, z), GROUND)
			z += SPACING
		x += SPACING
	data.call("calc_height_range", true)
	data.call("save_directory", map.get("data_directory"))
	var spots := []
	for a in ANGLES:
		if outer[a] - inner[a] < SPACING * 2.0 * sqrt(2.0):
			spots.append("%.1f (%.1f m)" % [a * 360.0 / ANGLES, outer[a] - inner[a]])
	print("PLATEAU thin at degrees ", ", ".join(spots))
	var widths := []
	for a in range(0, ANGLES, 90):
		widths.append("%d: %.1f-%.1f" % [a / 2, inner[a], outer[a]])
	print("PLATEAU raised ", raised, " points; angles through cracks ", missing, "; too thin to hide the slope ", thin,
		"; wall at some angles (degrees: inside-outside) ", ", ".join(widths))
	quit()

# Angles whose rays went through a crack take the nearest measured ones on either side.
func _fill(values: PackedFloat32Array) -> void:
	var count := values.size()
	for a in count:
		if not is_nan(values[a]):
			continue
		for step in range(1, count):
			var before := values[(a - step + count) % count]
			var after := values[(a + step) % count]
			if not is_nan(before) or not is_nan(after):
				values[a] = before if is_nan(after) else after if is_nan(before) else (before + after) / 2.0
				break
