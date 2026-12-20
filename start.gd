extends Node
## The first thing that runs: goes on to the game, or to the server if that's what this is. The server is either its own
## download (tools/package.py) or this same program started with --serve.

func _ready() -> void:
	if OS.has_feature("dedicated_server") or OS.get_cmdline_user_args().has("--serve"):
		get_tree().change_scene_to_file.call_deferred("res://net/server.tscn")
		return
	# Not the project's own name: that's also the folder robots and settings are kept in, so changing it would lose them.
	get_window().title = "Bay 13"
	get_tree().change_scene_to_file.call_deferred("res://bay13.tscn")
