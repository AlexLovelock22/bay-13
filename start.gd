extends Node
## The first thing that runs: goes on to the game, or to the server if that's what this is. The server is either its own
## download (tools/package.py) or this same program started with --serve.

const PACKS := "res://packs.json" # which files the art's in, newest first. Only a game split up by tools/split.py has one

func _ready() -> void:
	var missing := _find_art()
	if missing:
		var why := "Some of the game's files are missing or damaged: %s. Click Repair in the launcher to put it right." % ", ".join(missing)
		printerr(why)
		if DisplayServer.get_name() != "headless":
			OS.alert(why, "Bay 13")
		get_tree().quit(1)
		return
	if OS.has_feature("dedicated_server") or OS.get_cmdline_user_args().has("--serve"):
		get_tree().change_scene_to_file.call_deferred("res://net/server.tscn")
		return
	# Not the project's own name: that's also the folder robots and settings are kept in, so changing it would lose them.
	get_window().title = "Bay 13"
	get_tree().change_scene_to_file.call_deferred("res://bay13.tscn")

## Which couldn't be used. What's already found is never replaced, so the newest of anything is the one that counts.
func _find_art() -> PackedStringArray:
	var missing := PackedStringArray()
	if not FileAccess.file_exists(PACKS):
		return missing
	var folder := OS.get_executable_path().get_base_dir()
	for pack: Array in JSON.parse_string(FileAccess.get_file_as_string(PACKS)).packs: # its name and size
		var path := folder.path_join(pack[0])
		if FileAccess.get_size(path) != int(pack[1]) or not ProjectSettings.load_resource_pack(path, false):
			missing.append(pack[0])
	return missing
