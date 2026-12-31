extends Node
## The first thing that runs: goes on to the game, or to the server if that's what this is. The server is either its own
## download (tools/package.py) or this same program started with --serve.

const BAY := "res://bay13.tscn"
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
	_start_servers()
	# Not the project's own name: that's also the folder robots and settings are kept in, so changing it would lose them.
	get_window().title = "Bay 13"
	_as_set()
	_ready_for_baked_light()
	# Not by name: this file's read before the art's been found, and the curtain needs some of it.
	var files := PackedStringArray([BAY])
	for file: String in load("res://build/map_files.gd").BAY:
		if ResourceLoader.exists(file):
			files.append(file)
	# The garage would do the first two itself. Apart, there's less time with nothing moving.
	load("res://build/curtain.gd").across("Bay 13", "", files, {
		"Robot parts": func() -> void: load("res://build/models.gd")._load_meshes(),
		"Guns": func() -> void: load("res://build/aim_limits.gd").warm_up(),
		"The garage and your robots": _go_in }, "bay", true)

## Baked light needs a second version of every shader, which Godot only starts making once something lit by it has been drawn, and then it makes
## them for every shader there is with everything stopped: over a second, in the bay. So something is drawn now, while there are hardly any,
## and the rest are made with both as they load.
func _ready_for_baked_light() -> void:
	var white := Image.create_empty(4, 4, false, Image.FORMAT_RGBAH)
	white.fill(Color.WHITE)
	var layers := Texture2DArray.new()
	layers.create_from_images([white])
	var baked := RenderingServer.lightmap_create()
	RenderingServer.lightmap_set_textures(baked, layers.get_rid(), false)
	RenderingServer.lightmap_set_probe_bounds(baked, AABB(-Vector3.ONE * 5.0, Vector3.ONE * 10.0)) # or it doesn't count as being there
	var view := SubViewport.new()
	view.size = Vector2i(16, 16)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var thing := MeshInstance3D.new()
	thing.mesh = QuadMesh.new()
	thing.position.z = -2.0
	view.add_child(thing)
	view.add_child(Camera3D.new())
	add_child(view)
	var there := RenderingServer.instance_create2(baked, view.find_world_3d().scenario)
	RenderingServer.instance_geometry_set_lightmap(thing.get_instance(), there, Rect2(0, 0, 1, 1), 0)
	for i in 3:
		await RenderingServer.frame_post_draw
	view.queue_free()
	await get_tree().process_frame
	RenderingServer.free_rid(there)
	RenderingServer.free_rid(baked)

# Behind the curtain.
func _go_in() -> void:
	var bay: Node = load(BAY).instantiate()
	get_tree().root.add_child(bay)
	get_tree().current_scene = bay
	await bay.get_node("Builder")._hud.inventory.take_pictures()
	queue_free()

# Playing from Godot's editor brings up this computer's database, accounts and match server (tools/dev.ps1) in a window of their own, down on the
# taskbar. They stop with the game. Only if server.cfg says to use them, which "Development server.bat" sees to the first time.
func _start_servers() -> void:
	if not EngineDebugger.is_active() or OS.get_name() != "Windows":
		return
	# Not by asking RCPlayer: that needs most of the game, and in a release this file's read before the art's been found.
	var file := ConfigFile.new()
	file.load("res://server.cfg")
	if not str(file.get_value("join", "accounts", "")).begins_with("http://localhost:"):
		return
	OS.create_process("cmd.exe", ["/c", "start", "Bay 13: development server", "/min", "powershell", "-NoProfile", "-ExecutionPolicy", "Bypass",
		"-File", ProjectSettings.globalize_path("res://tools/dev.ps1"), "-Until", str(OS.get_process_id()), "--wait=5"])

# The settings that would show if they waited for the menu (build/settings.gd), which takes a good part of the game to load.
func _as_set() -> void:
	var file := ConfigFile.new()
	file.load("user://settings.cfg")
	if file.get_value("graphics", "fullscreen", false):
		get_window().mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	Engine.max_fps = maxi(roundi(DisplayServer.screen_get_refresh_rate()), 60) # there's loading to do, so no more than can be seen
	for group: Array in [[&"Master", "volume"], [RCSound.BAY, "volume_bay"]]:
		var loud: Variant = file.get_value("graphics", group[1], 1.0)
		RCSound.set_volume(group[0], clampf(loud, 0.0, 1.0) if loud is float else 1.0)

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
