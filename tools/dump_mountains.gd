extends SceneTree
## Writes how high the land is out to the horizon, for tools/make_mountains.py to shape: SIZE x SIZE floats over 12 km.
##     godot --headless --path . -s tools/dump_mountains.gd -- <folder>
const SIZE := 768
const STEP := RCRiver.MOUNTAINS_REACH * 2.0 / SIZE
var _rows: Array[PackedFloat32Array] = []

func _init() -> void:
	for map: String in ["river", "yard"]:
		RCRiver.use(map)
		RCRiver.ground(3000.0, 3000.0) # so its noise is ready before the threads want it
		_rows.resize(SIZE)
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_row, SIZE, 4))
		var file := FileAccess.open(OS.get_cmdline_user_args()[0].path_join(map + "_land.f32"), FileAccess.WRITE)
		for row in _rows:
			file.store_buffer(row.to_byte_array())
		file.close()
		print("DUMPED ", map)
	quit()

func _row(j: int) -> void:
	var row := PackedFloat32Array()
	for i in SIZE:
		row.append(RCRiver.ground((i + 0.5 - SIZE / 2.0) * STEP, (j + 0.5 - SIZE / 2.0) * STEP))
	_rows[j] = row
