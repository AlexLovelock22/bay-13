class_name RCBalanceMark
extends Node3D
## F5 while building: the robot's centre of mass, as a ball that shows through everything, with a line down to the pad under it.
## The same one it's driven with (RCRobot._build_body), so anything that isn't joined on doesn't count.

const SIZE := 0.16 # metres
const RING := 0.42
const AMBER := Color(1.0, 0.68, 0.12)

var _line := MeshInstance3D.new()
var _ring := MeshInstance3D.new()

func _init(layers: int) -> void:
	var line := BoxMesh.new()
	line.size = Vector3(0.022, 1.0, 0.022)
	_line.mesh = line
	var ring := TorusMesh.new()
	ring.inner_radius = RING - 0.03
	ring.outer_radius = RING
	_ring.mesh = ring
	_dress(_line, AMBER, 1, layers)
	_dress(_ring, AMBER, 1, layers)
	_dress(_ball(SIZE * 1.25), Color.BLACK, 2, layers) # a dark edge round it, so it shows up on any colour
	_dress(_ball(SIZE), AMBER, 3, layers)

func _ball(radius: float) -> MeshInstance3D:
	var round_ := SphereMesh.new()
	round_.radius = radius
	round_.height = radius * 2.0
	var ball := MeshInstance3D.new()
	ball.mesh = round_
	return ball

# In front of everything, so it can be seen inside the robot. The higher its order, the later it's drawn.
func _dress(one: MeshInstance3D, color: Color, order: int, layers: int) -> void:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.no_depth_test = true
	look.disable_fog = true
	look.albedo_color = color
	look.render_priority = order
	one.material_override = look
	one.layers = layers
	one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(one)

func show_robot(design: RCDesign) -> void:
	var loose: Array[RCGrid.Block] = []
	if design.seat: # with none, it all counts
		loose = design.disconnected()
	position = RCRobot.balance_of(design.blocks.values().filter(func(block: RCGrid.Block) -> bool: return not block in loose))
	_reach_down()

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_reach_down()

# The robot can be raised, so the pad's not always as far below.
func _reach_down() -> void:
	var down := maxf(global_position.y, 0.01)
	_line.scale.y = down
	_line.position.y = -down / 2.0
	_ring.position.y = 0.012 - down
	_ring.scale.y = 0.2
