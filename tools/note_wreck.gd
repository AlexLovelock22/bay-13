extends SceneTree
# Writes down where everything in the yard's wreck stands, for tools/shade_wreck.py to work out the shading round it. Run after moving
# anything in build/yard.gd's _wreck:
#
#     godot --headless --path . --script tools/note_wreck.gd -- parts.json
#     python tools/shade_wreck.py parts.json

func _init() -> void:
	run.call_deferred()

func run() -> void:
	RCWreck.noting = true
	var arena := RCArena.new(RCTuning.new(), RCStage.new(), "yard")
	root.add_child(arena)
	var out := []
	for one: Array in RCWreck.noted:
		var at: Transform3D = one[1]
		out.append([one[0], [at.basis.x, at.basis.y, at.basis.z, at.origin].map(func(v: Vector3) -> Array: return [v.x, v.y, v.z]), [one[2].x, one[2].y, one[2].z]])
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	print("NOTED ", out.size())
	quit()
