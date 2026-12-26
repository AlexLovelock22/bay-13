extends SceneTree
## Takes the picture of the breaker's yard that the radar uses (net/radar.gd), from straight above -> menus/modes/yard_map.webp.
## To be done again when the ground changes, then opened in Godot once:
##   godot --path . -s tools/map_picture.gd

const OUT := "res://menus/modes/yard_map.webp"
const SIZE := 1024

func _initialize() -> void:
	_run()

func _run() -> void:
	RCRiver.as_drawn = true
	change_scene_to_file("res://bay13.tscn")
	for i in 3:
		await process_frame
	var bay := current_scene
	bay.process_mode = Node.PROCESS_MODE_DISABLED # none of the game itself runs, or saves anything
	for node in bay.get_children():
		if node is CanvasLayer or node is Node3D and node.name != "Drive":
			node.hide()
	for layer: CanvasLayer in bay.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var arena := RCArena.new(RCTuning.new(), RCEffects.new(), "yard")
	root.add_child(arena)
	arena.open()
	var drive: RCDrive = bay.get_node("Drive")
	drive.arena = arena
	drive._set_sky(true)
	var sky: Environment = bay.get_node("Environment").environment
	sky.fog_enabled = false
	sky.volumetric_fog_enabled = false
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = RCRadar.MAP * 2.0
	camera.near = 1.0
	camera.far = 1200.0
	camera.position = arena.position + Vector3(0, 500, 0)
	camera.rotation_degrees = Vector3(-90, 0, 0) # north is up
	camera.make_current()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(SIZE, SIZE)
	await create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	_sharpen(picture)
	for i in picture.get_width(): # the radar repeats the edge for whatever's past it
		for side in [0, picture.get_height() - 1]:
			picture.set_pixel(i, side, RCUi.RECESS)
			picture.set_pixel(side, i, RCUi.RECESS)
	print("MAP %s: %s" % [picture.get_size(), error_string(picture.save_webp(ProjectSettings.globalize_path(OUT), true, 0.85))])
	quit()

# Takes the haze off: the darkest and lightest there is become nearly black and white, and the colours get stronger.
func _sharpen(picture: Image) -> void:
	var lights := PackedFloat32Array()
	for y in range(0, picture.get_height(), 8):
		for x in range(0, picture.get_width(), 8):
			lights.append(picture.get_pixel(x, y).get_luminance())
	lights.sort()
	var low := lights[lights.size() / 100]
	var high := lights[lights.size() * 99 / 100]
	for y in picture.get_height():
		for x in picture.get_width():
			var was := picture.get_pixel(x, y)
			var light := was.get_luminance()
			var now := clampf((light - low) / (high - low), 0.0, 1.0) * 0.85 + 0.05
			var strong := (Vector3(was.r, was.g, was.b) - Vector3.ONE * light) * 2.6 + Vector3.ONE * now
			picture.set_pixel(x, y, Color(strong.x, strong.y, strong.z).clamp())
