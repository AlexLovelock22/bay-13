class_name RCReactor
extends RCCells
## A base's reactor: lose every crystal and you've lost. They don't grow back. Nothing hurts it while its shield (build/shield.gd) is up, even
## from inside. WORK IN PROGRESS: see build/cells.gd.

const HEALTH := 1975.0 # each crystal's in a tier 1 match
const PAINT := "REACTOR"
const TIMES := 2.0 # how much bigger than it's modelled
const FOOT := 4.6 # metres from its middle to its foot's edge, before that
const LEANS := [deg_to_rad(14.0), deg_to_rad(-55.0)] # the dish and the ring inside it, which float. Any steeper and the ring would hit the neck as it turns
const TURNS := [22.0, -12.0] # seconds each takes to go round, one each way
const BEAM := 48.0 # metres long

signal fallen

var shield: RCShield
var _beam: ShaderMaterial
var _power := 1.0 # how bright it all is

func _init(stage: RCStage, whose: int, tier: int) -> void:
	super(stage, whose, HEALTH, tier, 5.0, 1.2, 1.36, TIMES)
	high = 13.6 * TIMES
	size = 0.71 * TIMES
	top = 21.0 * TIMES

func _ready() -> void:
	for called: String in ["ReactorFoot", "ReactorNeck", "ReactorCap"]:
		_piece(called, Transform3D(), PAINT)
	for i in 2:
		var spin := _spin(LEANS[i], high / TIMES, TURNS[i])
		spin.wide = [1.03, 1.0][i] # so the ring never touches the dish
		for half: Basis in [Basis(), ROUND_]:
			_piece(["ReactorDish", "ReactorRing"][i], Transform3D(half), PAINT, spin)
	_ball(3.0)
	if _fx.draws:
		_beam = ShaderMaterial.new()
		_beam.shader = preload("res://build/beam.gdshader")
		var tall := CylinderMesh.new()
		tall.height = BEAM
		tall.top_radius = 0.5 * TIMES
		tall.bottom_radius = 0.5 * TIMES
		tall.radial_segments = 16
		tall.cap_top = false
		tall.cap_bottom = false
		var node := MeshInstance3D.new()
		node.mesh = tall
		node.position.y = 19.7 * TIMES + BEAM / 2.0
		node.material_override = _beam
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

func is_safe() -> bool:
	return shield.up

func _lost(gone: int, _by: int) -> void:
	if not gone or cells_left():
		return
	_fx.explosion(middle(), 11.0 * 1.5, colour())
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
