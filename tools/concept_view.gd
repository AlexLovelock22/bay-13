extends SceneTree
## Looks at the breaker's yard from where its concept (art/concepts/yard.png) was drawn, to lay one over the other while changing
## the ground. "Concept view.bat" runs it. Space goes between the yard, both and the concept, the wheel fades it, and Esc closes it.
##   godot --path . -s tools/concept_view.gd                    look round it
##   godot --path . -s tools/concept_view.gd -- --shot [name]   saves builds/concept/<name>.png, <name>_over.png and <name>_both.png
## The camera was worked out from where 22 things are in both, with the horizon kept where the concept has it. The wreck and the
## south bridge line up; what doesn't is what's built differently.

const CONCEPT := "res://art/concepts/yard.png"
const PLACE := Vector3(55.0, 125.5, 249.7) # on the map as it's drawn: metres, x east, z south
const TURNED := Vector2(-19.61, 14.34) # degrees: down, and to the west of north
const FOV := 53.3 # upright, for a 16:9 picture
const SIZE := Vector2i(1920, 1080)

var _over := TextureRect.new()
var _arena: RCArena

func _initialize() -> void:
	_run()

func _run() -> void:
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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_arena = RCArena.new(RCTuning.new(), RCEffects.new(), "yard")
	root.add_child(_arena)
	_arena.open()
	var drive: RCDrive = bay.get_node("Drive")
	drive.arena = _arena
	drive._set_sky(true)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.far = 7000.0
	camera.fov = FOV
	camera.position = _arena.position + RCRiver.real(PLACE)
	camera.rotation_degrees = Vector3(TURNED.x, TURNED.y, 0)
	camera.make_current()

	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	_over.texture = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(CONCEPT)))
	_over.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_over.modulate.a = 0.0
	layer.add_child(_over)
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mode = Window.MODE_WINDOWED
	root.size = SIZE
	process_frame.connect(_on_frame)
	root.window_input.connect(_on_input)

	var asked := OS.get_cmdline_user_args()
	if asked.has("--shot"):
		var after := asked.find("--shot") + 1
		await _save(asked[after] if after < asked.size() else "yard")
		quit()

func _on_frame() -> void:
	_arena.draw(root.get_process_delta_time())

func _on_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			quit()
		elif event.keycode == KEY_SPACE:
			_over.modulate.a = 0.5 if _over.modulate.a < 0.1 else 1.0 if _over.modulate.a < 0.9 else 0.0
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_over.modulate.a = clampf(_over.modulate.a + (0.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1), 0.0, 1.0)

func _save(named: String) -> void:
	await create_timer(1.5).timeout
	var yard := await _picture(0.0)
	var over := await _picture(0.5)
	var concept := Image.load_from_file(ProjectSettings.globalize_path(CONCEPT))
	concept.resize(yard.get_width(), yard.get_height(), Image.INTERPOLATE_LANCZOS)
	concept.convert(yard.get_format())
	var both := Image.create(yard.get_width() * 2, yard.get_height(), false, yard.get_format())
	both.blit_rect(concept, Rect2i(Vector2i.ZERO, concept.get_size()), Vector2i.ZERO)
	both.blit_rect(yard, Rect2i(Vector2i.ZERO, yard.get_size()), Vector2i(yard.get_width(), 0))
	var folder := ProjectSettings.globalize_path("res://builds/concept/")
	DirAccess.make_dir_recursive_absolute(folder)
	yard.save_png(folder + named + ".png")
	over.save_png(folder + named + "_over.png")
	both.save_png(folder + named + "_both.png")
	print("CONCEPT saved ", folder, named, ".png, ", yard.get_size())

func _picture(faded: float) -> Image:
	_over.modulate.a = faded
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
