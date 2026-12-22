class_name RCPlasmaBall
extends Node3D
## How a plasma shell looks and sounds on its way. build/weapons.gd decides where it goes.

const RADIUS := 0.27 # metres. Only its look: it hits what its middle hits

static var _meshes := {} # colour -> the ball in it

var fx: RCEffects
var sound: AudioStreamPlayer3D

func _init(effects: RCEffects, color: Color) -> void:
	fx = effects
	if not _meshes.has(color):
		var mesh := SphereMesh.new()
		mesh.radius = RADIUS
		mesh.height = RADIUS * 2.0
		mesh.radial_segments = 16
		mesh.rings = 8
		mesh.material = RCBuilder._light(color * 1.8)
		_meshes[color] = mesh
	var look := MeshInstance3D.new()
	look.mesh = _meshes[color]
	look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	look.layers = RCBuilder.ROBOT_LAYER
	add_child(look)
	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_specular = 0.3
	light.light_color = color.linear_to_srgb()
	light.light_energy = 2.6
	light.omni_range = 10.0
	add_child(light)

func fly(to: Vector3) -> void:
	global_position = to
	if is_instance_valid(sound): # drops in pitch as it flies away
		var distance := to.distance_to(fx.ear())
		var away := clampf((distance - 3.0) / 37.0, 0.0, 1.0)
		sound.pitch_scale = lerpf(1.0, 0.7, 1.0 - (1.0 - away) * (1.0 - away))
		sound.volume_linear = 1.8 * fx.volume * RCEffects.loudness(distance, 15.0, 80.0)
