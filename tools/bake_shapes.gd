extends SceneTree
## Measures the room each part's model really takes up, for build/shapes.gd to go by, and writes it to build/part_shapes.gd.
## Run it after changing a model of anything in PARTS (the packaged server has no models, so it can't be done as the game starts):
##   Godot --headless --path <this folder> --script res://tools/bake_shapes.gd
## With "-- --check" it only says whether what's there is up to date.

const Part = RCGrid.Part
const TO := "res://build/part_shapes.gd"
## The rest go by shapes worked out in RCGrid: blocks are exact there, and guns have room to turn.
const PARTS: Array[int] = [Part.WHEEL, Part.HOVER, Part.LEG, Part.THRUSTER, Part.MINI_THRUSTER, Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW, Part.TESLA]
const FINE := RCShapes.FINE
const APART := 0.012 # metres between the spots looked at on each face
const TREAD := 0.94  # a tyre counts as this much of its size round, without its tread: then an edge fits over each corner of it
const GRAZE := 0.2   # how far into a small cube a model has to reach to count, as a share of it: parts that only touch still fit

func _init() -> void:
	RCModels._load_meshes()
	var rows := PackedStringArray()
	for part in PARTS:
		var done := {}
		for tier in range(1, RCTiers.COUNT + 1):
			var kind := RCTiers.shape(RCTiers.kind(part, tier))
			if RCTiers.exists(RCTiers.kind(part, tier)) and not done.has(kind) and not RCTiers.room(kind):
				done[kind] = true
				rows.append(_row(kind))
	var text := "class_name RCPartShapes\n## Made by tools/bake_shapes.gd from the models: run that again rather than changing this.\n"
	text += "## Kind -> [its lowest corner, its size, which of the small cubes in that it fills, a bit each]. All in small cubes, RCShapes.FINE to a cell.\n\nconst SHAPES := {\n%s\n}\n" % "\n".join(rows)
	if "--check" in OS.get_cmdline_user_args():
		var same := FileAccess.get_file_as_string(TO).replace("\r", "") == text
		print("SHAPES up to date" if same else "SHAPES out of date: run tools/bake_shapes.gd")
		quit(0 if same else 1)
		return
	FileAccess.open(TO, FileAccess.WRITE).store_string(text)
	quit()

func _row(kind: int) -> String:
	var filled := _measure(_faces(kind))
	var low := Vector3i.MAX
	var high := Vector3i.MIN
	for v: Vector3i in filled:
		low = low.min(v)
		high = high.max(v)
	var size := high - low + Vector3i.ONE
	var bits := PackedByteArray()
	bits.resize(ceili(size.x * size.y * size.z / 8.0))
	for v: Vector3i in filled:
		var at := v - low
		var i := at.x + size.x * (at.y + size.y * at.z)
		bits[i >> 3] |= 1 << (i & 7)
	print("SHAPES %s: %d small cubes, from %s to %s cells" % [RCTiers.named(kind), filled.size(), Vector3(low) / FINE, Vector3(high + Vector3i.ONE) / FINE])
	return "\t%d: [Vector3i%s, Vector3i%s, \"%s\"]," % [kind, low, size, Marshalls.raw_to_base64(bits)]

## The part's triangles as it stands in the bay, three corners each, in cells from the middle of its own cell. A thruster's nozzle
## is there every way it swings, and a wheel's suspension however far it drops, but its tyre's only as it stands.
func _faces(kind: int) -> Array[PackedVector3Array]:
	var type := RCTiers.part_of(kind)
	var offset := Vector3.ZERO # some are beside their cell (RCGrid.model_offset)
	if type == Part.HOVER:
		offset = Vector3(0, 0, RCGrid.CELL)
	elif type == Part.WHEEL:
		offset = Vector3(-2.125 * RCGrid.CELL, 0, 0)
	var list: Array[PackedVector3Array] = []
	for piece: String in RCTiers.pieces(kind):
		if piece != "TeslaArcs": # only light
			var size := Vector3(1, TREAD, TREAD) if piece == "WheelTyre" else Vector3.ONE
			list.append(_turned(RCModels.full[piece], Transform3D(Basis.from_scale(size), offset + RCModels.rest(kind, piece))))
	if type == Part.WHEEL: # as RCRobot moves them
		for drop: float in [0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.4]:
			var down := Vector3(0, -drop, 0)
			var foot := RCRobot.LOWER_HINGE.lerp(RCRobot.LOWER_JOINT + down, RCRobot.SHOCK_FOOT)
			var beside := Transform3D(Basis(), offset)
			list.append(_turned(RCModels.full["WheelArmUpper"], beside * RCRobot._lie(RCRobot.UPPER_HINGE, RCRobot.UPPER_JOINT + down, RCRobot.UPPER_LENGTH)))
			list.append(_turned(RCModels.full["WheelArmLower"], beside * RCRobot._lie(RCRobot.LOWER_HINGE, RCRobot.LOWER_JOINT + down, RCRobot.LOWER_LENGTH)))
			list.append(_turned(RCModels.full["WheelShockBody"], beside * RCRobot._lie(foot, RCRobot.SHOCK_TOP)))
			list.append(_turned(RCModels.full["WheelShaft"], beside * RCRobot._lie(RCRobot.SHAFT_IN, RCRobot.SHAFT_OUT + down, RCRobot.SHAFT_LENGTH)))
	if RCGrid.is_thruster(type):
		var info: Dictionary = RCTiers.own(kind, "thruster", RCModels.THRUSTERS[type])
		for axis: Vector3 in [Vector3.UP, Vector3.RIGHT]: # whichever's the robot's up
			for swing: float in [-1.0, -0.5, 0.5, 1.0]:
				var nozzle := Transform3D(Basis(axis, swing * RCRobot.NOZZLE_SWING), info.nozzle)
				list.append(_turned(RCModels.full[info.model], nozzle))
				if type == Part.THRUSTER: # open, as they are at rest
					for k in RCModels.PETALS:
						list.append(_turned(RCModels.full["ThrusterPetal"], nozzle * Transform3D(Basis(Vector3.BACK, k * TAU / RCModels.PETALS), Vector3.ZERO) * Transform3D(Basis(Vector3.RIGHT, 0.12), RCModels.PETAL)))
	return list

func _turned(mesh: Mesh, by: Transform3D) -> PackedVector3Array:
	return Transform3D(RCGrid.TO_GODOT.transposed().scaled(Vector3.ONE / RCGrid.CELL)) * (by * mesh.get_faces())

func _measure(pieces: Array[PackedVector3Array]) -> Dictionary:
	var all := {}
	for corners in pieces: # one at a time, as they go through each other
		all.merge(_fill(corners))
	return all

## The small cubes a model fills: those its surface goes well into, and those inside it.
func _fill(corners: PackedVector3Array) -> Dictionary:
	var deep := {}
	var side := {} # those its surface is in -> above 0 if their middles are mostly behind it
	var step := APART / RCGrid.CELL
	for i in range(0, corners.size(), 3):
		var a := corners[i]
		var ab := corners[i + 1] - a
		var ac := corners[i + 2] - a
		var out := ac.cross(ab)
		if out.length_squared() < 1e-14:
			continue
		out = out.normalized()
		var along := ceili(maxf(ab.length(), maxf(ac.length(), (ac - ab).length())) / step)
		for u in along + 1:
			var row := ab * (float(u) / along)
			var across := ac * (1.0 - float(u) / along)
			var many := maxi(ceili(across.length() / step), 1)
			for v in many + 1:
				var p := (a + row + across * (float(v) / many) + Vector3(0.5, 0.5, 0.5)) * FINE
				var cube := Vector3i(p.floor())
				var from_middle := p - Vector3(cube) - Vector3(0.5, 0.5, 0.5)
				var near := from_middle.abs()
				if maxf(near.x, maxf(near.y, near.z)) < 0.5 - GRAZE:
					deep[cube] = true
				side[cube] = side.get(cube, 0.0) + from_middle.dot(out)
	# What's left that can't be got to from outside is inside.
	var low := Vector3i.MAX
	var high := Vector3i.MIN
	for v: Vector3i in side:
		low = low.min(v)
		high = high.max(v)
	low -= Vector3i.ONE
	high += Vector3i.ONE
	var outside := { low: true }
	var todo: Array[Vector3i] = [low]
	while todo:
		var v: Vector3i = todo.pop_back()
		for d in RCGrid.DIRS:
			var next := v + d
			if next.clamp(low, high) == next and not outside.has(next) and not side.has(next):
				outside[next] = true
				todo.append(next)
	var filled := deep
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var v := Vector3i(x, y, z)
				if not outside.has(v) and (not side.has(v) or side[v] > 0.0):
					filled[v] = true
	return filled
