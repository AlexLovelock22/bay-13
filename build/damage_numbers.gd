class_name RCDamageNumbers
extends Control
## How much damage you're doing, written beside where you hit. Hitting the same robot again within CHAIN seconds adds to its number
## instead of starting another, and it counts up to it. One that destroys the robot turns red.

const CHAIN := 3.0 # seconds
const FADE := 0.35 # the last of them, going
const BESIDE := Vector2(30, -26) # from where you hit, on a screen 1080 tall, so it's clear of the sights
const APART := 36.0 # between two that would be on top of each other
const SMALL := 25.0
const BIG := 40.0
const MOST := 5000.0 # what it takes to be that big
const POP := 0.16 # seconds
const WHITE := Color(0.96, 0.97, 0.98)

class Chain:
	var robot: RCRobot
	var tower: RCCells # or this
	var place := Vector3.ZERO # on the robot
	var where := Vector3.ZERO # in the world: it stays there once the robot's gone
	var total := 0.0
	var shown := 0.0
	var left := CHAIN
	var pop := 0.0 # fades from 1 with each hit
	var gone := false

var _chains: Array[Chain] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

## Place is the part you hurt most, on the robot.
func add(robot: RCRobot, amount: float, place: Vector3) -> void:
	var chain: Chain
	for one in _chains:
		if one.robot == robot and not one.gone:
			chain = one
	if not chain:
		chain = Chain.new()
		chain.robot = robot
		chain.place = place
		_chains.append(chain)
		robot.destroyed.connect(func() -> void: chain.gone = true, CONNECT_ONE_SHOT)
	chain.total += amount
	chain.left = CHAIN
	chain.pop = 1.0
	chain.place = chain.place.lerp(place, 0.35) # not all over the place with every shot
	chain.where = robot.at * chain.place

## The same for a tower, at this place in the world.
func add_to_tower(_by: RCRobot, amount: float, where: Vector3, tower: RCCells) -> void:
	var chain: Chain
	for one in _chains:
		if one.tower == tower:
			chain = one
	if not chain:
		chain = Chain.new()
		chain.tower = tower
		chain.where = where
		_chains.append(chain)
	chain.total += amount
	chain.left = CHAIN
	chain.pop = 1.0
	chain.where = chain.where.lerp(where, 0.35)

func clear() -> void:
	_chains.clear()
	queue_redraw()

func _process(delta: float) -> void:
	if not _chains:
		return
	for chain in _chains:
		chain.left -= delta
		chain.pop = maxf(chain.pop - delta / POP, 0.0)
		chain.shown = minf(maxf(lerpf(chain.shown, chain.total, 1.0 - exp(-16.0 * delta)), chain.shown + 40.0 * delta), chain.total)
		if chain.tower:
			continue
		if not is_instance_valid(chain.robot):
			chain.gone = true
		elif not chain.gone:
			chain.where = chain.robot.at * chain.place
	_chains = _chains.filter(func(one: Chain) -> bool: return one.left > 0.0)
	queue_redraw()

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var s := size.y / 1080.0
	var taken: Array[Vector2] = []
	for chain in _chains:
		if camera.is_position_behind(chain.where):
			continue
		var at := camera.unproject_position(chain.where) + BESIDE * s
		for i in taken.size(): # up, out of the way of the others
			for other in taken:
				if absf(at.x - other.x) < APART * 2.5 * s and absf(at.y - other.y) < APART * s:
					at.y = other.y - APART * s
		taken.append(at)
		var tall := lerpf(SMALL, BIG, sqrt(clampf(chain.total / MOST, 0.0, 1.0))) * (1.0 + 0.28 * chain.pop * chain.pop) * s
		var color := RCUi.RED if chain.gone else WHITE
		RCUi.say(self, RCCoin.spaced(maxi(roundi(chain.shown), 1)), at, roundi(tall), Color(color, clampf(chain.left / FADE, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_LEFT, 700)
