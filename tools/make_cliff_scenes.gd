extends SceneTree
## The tall rocks from tools/make_rocks.py (cliffs) -> rocks/cliffs/cliff_*.tscn: each one solid, with the test area's rock look,
## ready to drag into a map, then move, turn, scale and overlap into cliffs. Run after importing:
##   godot --headless --path . -s tools/make_cliff_scenes.gd

const COUNT := 9
const NAMES := ["Slab", "Spire", "Block", "Ledge", "Tower", "Face", "Fang", "Wall", "Mesa"]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://rocks/cliffs"))
	var grip := PhysicsMaterial.new()
	grip.friction = 0.7
	for i in COUNT:
		var imported: Node = load("res://rocks/cliff_%d.glb" % i).instantiate()
		var source: Mesh = imported.find_children("*", "MeshInstance3D", true, false)[0].mesh
		imported.free()
		var mesh: Mesh = source.duplicate(true)
		var mesh_path := "res://rocks/cliffs/cliff_%d_mesh.res" % i
		ResourceSaver.save(mesh, mesh_path, ResourceSaver.FLAG_COMPRESS)
		mesh = load(mesh_path)

		var look := ShaderMaterial.new()
		look.shader = load("res://build/rock.gdshader")
		look.set_shader_parameter("shape", load("res://rocks/cliff_%d_shape.png" % i))
		look.set_shader_parameter("stone", load("res://rocks/rock_color.png"))
		look.set_shader_parameter("bumps", load("res://rocks/rock_normal.png"))

		var body := StaticBody3D.new()
		body.name = NAMES[i]
		body.collision_layer = RCRobot.WORLD_LAYER
		body.collision_mask = 0
		body.physics_material_override = grip
		var shown := MeshInstance3D.new()
		shown.name = "Look"
		shown.mesh = mesh
		shown.material_override = look
		shown.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		body.add_child(shown)
		shown.owner = body
		var solid := CollisionShape3D.new()
		solid.name = "Solid"
		solid.shape = mesh.create_convex_shape(true, false)
		body.add_child(solid)
		solid.owner = body

		var scene := PackedScene.new()
		scene.pack(body)
		var path := "res://rocks/cliffs/cliff_%d_%s.tscn" % [i, NAMES[i].to_lower()]
		var box := mesh.get_aabb()
		print("CLIFF ", path, " ", error_string(ResourceSaver.save(scene, path)), " size ", snapped(box.size, Vector3.ONE * 0.1))
		body.free()
	quit()
