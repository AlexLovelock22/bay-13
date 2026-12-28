class_name RCReactor
extends RCCells
## A base's reactor: lose every crystal and you've lost. They don't grow back. Nothing hurts it while its shield (build/shield.gd) is up, even
## from inside. WORK IN PROGRESS: see build/cells.gd.

const HEALTH := 255.0 # each crystal's in a tier 1 match
const PAINT := "REACTOR"
const LEANS := [deg_to_rad(14.0), deg_to_rad(-68.0)] # the dish and the ring inside it, as in tools/make_arena.py
const BEAM := 24.0 # metres long

signal fallen

var shield: RCShield
var _beam: ShaderMaterial
var _power := 1.0 # how bright it all is

func _init(stage: RCStage, whose: int, tier: int) -> void:
	super(stage, whose, HEALTH, tier, 5.0, 1.2, 1.36)
	high = 13.6
	size = 0.71
	top = 21.0

func _ready() -> void:
	for called: String in ["ReactorFoot", "ReactorNeck", "ReactorCap"]:
		_piece(called, Transform3D(), PAINT)
	var up := Vector3(0, high, 0)
	for half: Basis in [Basis(), ROUND_]:
		_piece("ReactorArm", Transform3D(half), PAINT)
		_piece("ReactorAxle", Transform3D(half, up), PAINT)
		_piece("ReactorDish", Transform3D(Basis(Vector3.RIGHT, LEANS[0]) * half, up), PAINT)
		_piece("ReactorRing", Transform3D(Basis(Vector3.RIGHT, LEANS[1]) * half, up), PAINT)
	_ball(3.0)
	if _fx.draws:
		_beam = ShaderMaterial.new()
		_beam.shader = preload("res://build/beam.gdshader")
		var tall := CylinderMesh.new()
		tall.height = BEAM
		tall.top_radius = 0.5
		tall.bottom_radius = 0.5
		tall.radial_segments = 16
		tall.cap_top = false
		tall.cap_bottom = false
		var node := MeshInstance3D.new()
		node.mesh = tall
		node.position.y = 19.7 + BEAM / 2.0
		node.material_override = _beam
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

func is_safe() -> bool:
	return shield.up

func _lost(gone: int, _by: int) -> void:
	if not gone or cells_left():
		return
	_fx.explosion(middle(), 11.0, colour())
	_fx.sound("rail_fire", 3, middle(), 1.4, 90.0, 400.0, 0.0, 0, null, 0.45)
	fallen.emit()

func _heard(_from: int, gone: int) -> void:
	_lost(gone, NOBODY)

## Every frame.
func draw(delta: float) -> void:
	_power = move_toward(_power, 1.0 if cells_left() else 0.0, delta) # everything goes out when it's done for
	super(delta)
	if _beam:
		_beam.set_shader_parameter("tint", colour())
		_beam.set_shader_parameter("power", 1.4 * _power)

func _brightness() -> float:
	return _power
