class_name RCTower
extends RCCells
## A tower to fight over, under a wide dish that floats round it, turning. Get rid of every crystal and they grow back in your team's colour. One that's left alone for a
## while mends itself. WORK IN PROGRESS: see build/cells.gd.

const HEALTH := 412.0 # each crystal's in a tier 1 match
const GROW := 3.0 # seconds they take to grow back once it's taken. Nothing hurts it until they have
const QUIET := 10.0 # and how long it has to be left alone before it starts mending
const MEND := 1.5 # between one lot of crystals growing back and the next
const LOTS := 12 # that it takes for all of them

const PAINT := "FUSIONTOWER"
const TURN := 18.0 # seconds the dish takes to go round
const FOOT := 2.7 # metres from its middle to its foot's edge, before that
const DISH := 12.1 # metres up to the middle of it, as in tools/make_arena.py

signal taken(from: int) # which team had it

var letter := ""
var called := ""
var _growing := 0.0 # seconds left of it
var _mend_in := 0.0
var _broken := [0, 0] # how many crystals each team has shot out, while nobody has it

func _init(stage: RCStage, letter_: String, called_: String, tier: int, big: float, whose := NOBODY) -> void:
	super(stage, whose, HEALTH, tier, 2.7, 0.86, 0.96, big)
	letter = letter_
	called = called_
	high = 8.2 * big
	size = 0.5 * big
	top = 15.1 * big

func _ready() -> void:
	_piece("TowerFoot", Transform3D(), PAINT)
	var dish := _spin(0.0, DISH, TURN)
	for half: Basis in [Basis(), ROUND_]:
		_piece("TowerDish", Transform3D(half), PAINT, dish)
	_ball(1.25)

func is_safe() -> bool:
	return _growing > 0.0

func _lost(gone: int, by: int) -> void:
	_broken[by] += gone
	if cells_left():
		return
	# Whoever shot out most of one nobody had gets it, not just whoever was last.
	var from := team
	team = by if team != NOBODY or _broken[by] >= _broken[1 - by] else 1 - by
	_broken = [0, 0]
	_change_hands(from)

func _heard(from: int, _gone: int) -> void:
	if team != from:
		_change_hands(from)

func _change_hands(from: int) -> void:
	_growing = GROW
	_fx.explosion(middle(), 5.0 * times, colour())
	_fx.sound("rail_reload", 0, middle(), 1.0, 40.0, 260.0, 0.0, 0, null, 0.7)
	taken.emit(from)

## As it was to start with.
func renew() -> void:
	super()
	_growing = 0.0
	_broken = [0, 0]

## Every physics step.
func step(delta: float) -> void:
	super(delta)
	if led:
		_growing = maxf(_growing - delta, 0.0)
		return
	if _growing > 0.0:
		_growing = maxf(_growing - delta, 0.0)
		var due := ceili((1.0 - _growing / GROW) * health.size())
		for i in due:
			if health[i] <= 0.0:
				_grow(i)
		return
	if _quiet < QUIET:
		return
	_mend_in -= delta
	if _mend_in > 0.0:
		return
	_mend_in = MEND
	var room := ceili(health.size() / float(LOTS))
	for i in health.size(): # what's hurt, and some of what's gone, from the inside out
		if health[i] > 0.0:
			health[i] = most
		elif room:
			room -= 1
			_grow(i)
	if room:
		_broken = [0, 0]
	_changed()
