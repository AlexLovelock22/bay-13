class_name RCReactor
extends RCCells
## A base's reactor: lose every cell and you've lost. They don't grow back. Nothing hurts it while its shield (build/shield.gd) is up, even
## from inside.

const HEALTH := 2000.0 # each cell's in a tier 1 match

signal fallen

var shield: RCShield

func _init(stage: RCStage, whose: int, tier: int) -> void:
	super(stage, whose, HEALTH, tier, twelve() + twenty())
	high = 10.0
	out = 5.6
	size = 1.35

func _ready() -> void:
	_drum(0.5, 2.4, 4.6, 3.8)
	_drum(3.0, 6.0, 2.0, 1.0)
	_round_core(2.0, 0.3)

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
	super(delta)
	if _core and not cells_left():
		_core.emission_energy_multiplier = 0.0
		_core.albedo_color = METAL
