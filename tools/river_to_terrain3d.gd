extends SceneTree
## Turns the river map's generated ground (maps/river.json and maps/river_ground.png) into a Terrain3D terrain you can
## sculpt and paint in the editor: maps/river_terrain.tscn, with its data in maps/river_terrain/. Run once, headless:
##   godot --headless --path . -s tools/river_to_terrain3d.gd
## With "-- flat" after it, it makes flat ground FLAT metres up instead, to sculpt from scratch.
## It overwrites the terrain, so anything sculpted since is lost: only run it to start again from the generated ground.

const SCENE := "res://maps/river_terrain.tscn"
const DATA := "res://maps/river_terrain"
const ASSETS := "res://maps/river_terrain_assets.tres"
const MATERIAL := "res://maps/river_terrain_material.tres"
const SPACING := 2.0 # metres between the terrain's points
const SIZE := 512 # points across: 1024 m, the map and a border of mountains round it
const FLAT := 20.0 # metres above the water, for "flat"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA))
	for file in DirAccess.get_files_at(DATA): # start again
		DirAccess.remove_absolute(DATA.path_join(file))

	var flat := "flat" in OS.get_cmdline_user_args()
	var corner := Vector2(-SIZE * SPACING / 2.0, -SIZE * SPACING / 2.0) # from the map's middle
	var heights := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RF)
	var control := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RF)
	var colors := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var picture: Image = load(RCRiver.LOOK).get_image()
	if picture.is_compressed():
		picture.decompress()
	var auto := Terrain3DUtil.as_float(Terrain3DUtil.enc_auto(true)) # textured by how steep it is
	for j in SIZE:
		for i in SIZE:
			var x := corner.x + i * SPACING
			var z := corner.y + j * SPACING
			heights.set_pixel(i, j, Color(FLAT if flat else RCRiver.ground(x, z), 0, 0))
			control.set_pixel(i, j, Color(auto, 0, 0))
			# The model's colours, faded towards white so they tint the grass and rock rather than replace them.
			var u := (x + RCRiver.EXTENT) / (RCRiver.EXTENT * 2.0)
			var v := (z + RCRiver.EXTENT) / (RCRiver.EXTENT * 2.0)
			var tint := Color(0.62, 0.61, 0.58)
			if flat:
				tint = Color(0.59, 0.59, 0.59) # plain: faded below, it comes out white
			elif u >= 0.0 and u < 1.0 and v >= 0.0 and v < 1.0:
				tint = picture.get_pixel(int(u * picture.get_width()), int(v * picture.get_height()))
			var faded := Color.WHITE.lerp(tint * 1.7, 0.55)
			faded.a = 0.5 # roughness left as the textures have it
			colors.set_pixel(i, j, faded)

	var terrain := Terrain3D.new()
	terrain.name = "RiverTerrain"
	terrain.region_size = 256
	terrain.vertex_spacing = SPACING
	terrain.material = Terrain3DMaterial.new()
	terrain.material.world_background = 0 # nothing outside the regions: the game draws mountains there
	terrain.material.auto_shader_enabled = true
	terrain.material.show_grey = flat # plain grey to sculpt on: untick Show Grey on the material to see the textures
	terrain.assets = _assets()
	terrain.data_directory = DATA
	root.add_child(terrain)
	await process_frame # it sets itself up
	await process_frame
	terrain.material.set_shader_param("auto_base_texture", 1) # grass
	terrain.material.set_shader_param("auto_overlay_texture", 0) # rock, where it's steep
	terrain.material.set_shader_param("auto_slope", 1.0)
	terrain.data.import_images([heights, control, colors], RCRiver.PLACE + Vector3(corner.x, 0, corner.y), 0.0, 1.0)
	print("TERRAIN regions ", terrain.data.get_region_count(), " height at middle ", terrain.data.get_height(RCRiver.PLACE),
		" at base ", terrain.data.get_height(RCRiver.PLACE + Vector3(-280, 0, 0)), " expected ", RCRiver.ground(-280, 0))
	terrain.data.save_directory(DATA)

	ResourceSaver.save(terrain.assets, ASSETS) # Terrain3D edits these best as files of their own
	terrain.assets.take_over_path(ASSETS)
	ResourceSaver.save(terrain.material, MATERIAL)
	terrain.material.take_over_path(MATERIAL)
	var middle := Marker3D.new() # select it and press F in the editor to go to the map
	middle.name = "MapMiddle"
	middle.position = RCRiver.PLACE
	middle.gizmo_extents = 40.0
	terrain.add_child(middle)
	middle.owner = terrain
	var scene := PackedScene.new()
	scene.pack(terrain)
	print("TERRAIN scene ", error_string(ResourceSaver.save(scene, SCENE)))
	# Without a screen the shader isn't made, so its settings that weren't set are saved empty: take them out.
	var text := FileAccess.get_file_as_string(MATERIAL)
	var kept := Array(text.split("\n")).filter(func(line: String) -> bool: return not line.ends_with(": null,") and not line.ends_with(": null"))
	FileAccess.open(MATERIAL, FileAccess.WRITE).store_string("\n".join(kept))
	quit()

func _assets() -> Terrain3DAssets:
	var assets := Terrain3DAssets.new()
	var rock := Terrain3DTextureAsset.new()
	rock.name = "Rock"
	rock.id = 0
	rock.albedo_texture = load("res://maps/textures/rock023_alb_ht.png")
	rock.normal_texture = load("res://maps/textures/rock023_nrm_rgh.png")
	rock.uv_scale = 0.06
	var grass := Terrain3DTextureAsset.new()
	grass.name = "Grass"
	grass.id = 1
	grass.albedo_texture = load("res://maps/textures/ground037_alb_ht.png")
	grass.normal_texture = load("res://maps/textures/ground037_nrm_rgh.png")
	grass.uv_scale = 0.08
	assets.texture_list = [rock, grass]
	return assets
