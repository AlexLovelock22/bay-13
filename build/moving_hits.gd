class_name RCMovingHits
extends RefCounted
## Where shots hit a robot's guns and legs: boxes round their pieces (RCPartHits), which turn and bend as the models do. The rest of a
## robot never moves on it, and goes by RCGrid.targets().
## Every computer works out for itself where legs step and guns point, so no two have them in quite the same place. The server takes a player's
## word for which one they hit, if their shot went through the room it moves in (through()).

const Part = RCGrid.Part
const Block = RCGrid.Block
const STRIDE := 1.5 # metres a tier 4 leg's foot goes from where it stands, near enough

class Mover:
	var block: Block
	var leg: RCLegs.Leg # one of these
	var gun: RCRobot.Weapon
	var middle: Vector3 # on the robot: none of it's ever further from here than this
	var most: float
	var usual: Vector3 # and what it hardly ever goes outside of
	var room: float
	var boxes: Array[AABB] = []
	var which: Array[int] = [] # legs: which of RCLegSize.pieces each is
	var aside: Array[float] = [] # and how far to the side
	var places: Array[Transform3D] = [] # where each was when last worked out,
	var back: Array[Transform3D] = [] # the way back from each of those,
	var was := [] # and for what

var movers: Array[Mover] = []
var _robot: RCRobot

static func moves(type: int) -> bool:
	return type == Part.LEG or type == Part.LASER or type == Part.PLASMA or type == Part.RAIL or type == Part.NANO

## The piece of a gun that tilts.
static func gun_piece(kind: int) -> String:
	return RCTiers.gun(kind).get("body", RCTiers.pieces(kind)[1])

func _init(robot: RCRobot) -> void:
	_robot = robot
	for leg in robot.legs.legs:
		var one := Mover.new()
		var size := leg.size
		one.block = leg.block
		one.leg = leg
		one.middle = leg.root * Vector3(0, 0, size.hip_at.x)
		one.most = size.thigh + size.shin + size.ankle + size.foot * 1.5
		var half := (size.hip_at + Vector2(size.ankle_at.x, size.sole)) / 2.0
		one.usual = leg.root * Vector3(0, half.y, half.x)
		one.room = size.hip_at.distance_to(half) + STRIDE * size.share
		for i in size.pieces.size():
			for side: float in (size.struts if size.many(size.pieces[i]) > 1 else RCLegs.ONE):
				one.boxes.append(RCPartHits.BOXES[size.pieces[i]][0])
				one.which.append(i)
				one.aside.append(side)
		movers.append(one)
	for gun in robot.weapons:
		var one := Mover.new()
		one.block = gun.block
		one.gun = gun
		one.middle = gun.root * (RCModels.FLOOR + gun.info.hinge)
		one.boxes.append(RCPartHits.BOXES[RCTiers.pieces(gun.block.kind)[0]][0])
		one.boxes.append_array(RCPartHits.BOXES[gun_piece(gun.block.kind)])
		for box in one.boxes:
			for i in 8:
				one.most = maxf(one.most, box.get_endpoint(i).length() + (gun.info.hinge.length() if box == one.boxes[0] else 0.0) + 0.01)
		one.usual = one.middle
		one.room = one.most
		movers.append(one)

## All they could ever reach, on the robot.
func bounds(from: AABB) -> AABB:
	for one in movers:
		from = from.merge(AABB(one.middle - Vector3.ONE * one.most, Vector3.ONE * one.most * 2.0))
	return from

# The server doesn't work out where players' legs step or their guns point: theirs are hit as they stand.
func _is_known() -> bool:
	return not _robot.led or _robot.fx.draws

## Where each of its boxes is, on the robot.
func placed(one: Mover) -> Array[Transform3D]:
	if one.gun:
		if one.was != [one.gun.yaw, one.gun.pitch]:
			one.was = [one.gun.yaw, one.gun.pitch]
			var gun := _robot.gun(one.gun)
			one.places.assign([one.gun.root * Transform3D(Basis(Vector3.UP, one.gun.yaw), RCModels.FLOOR), gun, gun])
			_turn_back(one)
		return one.places
	var leg := one.leg
	var foot := leg.was.lerp(leg.foot, Engine.get_physics_interpolation_fraction())
	if one.was != [_robot.at, foot]:
		one.was = [_robot.at, foot]
		var bent := RCLegs.bend(leg.size, (_robot.at * leg.root).affine_inverse(), foot, leg.sole, leg.heading)
		one.places.clear()
		for i in one.boxes.size():
			one.places.append(leg.root * bent[one.which[i]].translated_local(Vector3(one.aside[i], 0, 0)))
		_turn_back(one)
	return one.places

static func _turn_back(one: Mover) -> void:
	one.back.assign(one.places.map(func(place: Transform3D) -> Transform3D: return place.affine_inverse()))

## The first of them along a ray, all of it on the robot and in metres: { block, distance, normal }, or {}.
func raycast(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var best := {}
	var known := _is_known()
	for one in movers:
		var off := one.middle - from
		var near := off.dot(dir)
		var half := one.most * one.most - off.length_squared() + near * near
		if half < 0.0 or near < -one.most or not _robot.health.has(one.block):
			continue
		if near - sqrt(half) > reach: # there's something in front of all of it
			continue
		if not known:
			var hit := RCGrid.ray_part(one.block.kind, one.block.rot, RCGrid.godot_to_cell(from) - Vector3(one.block.cell), RCGrid.TO_GODOT.transposed() * dir)
			if hit and hit[0] * RCGrid.CELL <= reach:
				reach = hit[0] * RCGrid.CELL
				best = { block = one.block, distance = reach, normal = RCGrid.TO_GODOT * hit[1] }
			continue
		var places := placed(one)
		for i in places.size():
			var box := one.boxes[i]
			var start := one.back[i] * from
			var way := one.back[i].basis * dir
			var where: Variant = box.intersects_segment(start, start + way * reach)
			if where == null or box.has_point(start):
				continue
			reach = (where - start).dot(way)
			var out: Vector3 = (where - box.get_center()) / box.size # which side of it that's on
			var side := out.abs().max_axis_index()
			best = { block = one.block, distance = reach, normal = places[i].basis[side] * signf(out[side]) }
	return best

## Whether a ray goes through the room one of them moves in: how far along it gets there and is nearest its middle, or nowhere (INF).
func through(block: Block, from: Vector3, dir: Vector3, reach: float) -> Vector2:
	for one in movers:
		if one.block != block:
			continue
		var off := one.usual - from
		var near := clampf(off.dot(dir), 0.0, reach)
		var aside := off.distance_squared_to(dir * near)
		if aside <= one.room * one.room:
			return Vector2(maxf(near - sqrt(one.room * one.room - aside), 0.0), near)
	return Vector2.INF
