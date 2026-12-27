class_name RCWheelSize
extends RefCounted
## How big a tier's wheel is, and where its suspension hinges, all in metres. RCTiers.OWN has each one's own numbers and tools/wheel_tiers.py the
## same ones, for the models. What's here is tier 4's, the WH-04 (tools/make_wheel.py).

const FOOT := 0.58 # how far along the lower arm the shock stands
const SEATS := Vector2(0.087, 0.036) # how far in from the shock's ends its spring sits
const HOUSING := 0.125 # how much of the shock at rest is past the end of its body, at the top,
const ROD := 0.105 # and at the bottom past its rod,
const LAP := 0.03 # and how far the rod has to stay inside the body

var name := "Wheel" # what its pieces' names start with
var radius := 0.75
var tread := 0.45 # half as wide as what's on the ground
var wide := 0.576 # and as the whole tyre, rim and all
var layers := 4 # cells out from the block
var face := 1.3125 # from the middle of the tyre in to the block
var knuckle := 0.7125 # and to where the arms join the knuckle,
var joint := 0.2175 # which is this far above and below the middle
var low := 0.1725 # how far below it the lower arm's hinge is
var single := false # it has no upper arm

# From those, at rest and in the wheel's space: -X is out towards the tyre, whose middle is the origin.
var middle: float # of the tyre from the wheel's own cell, in cells
var inner: float # where the tyre starts, from the block, in cells
var upper_hinge: Vector3
var upper_joint: Vector3
var lower_hinge: Vector3
var lower_joint: Vector3
var shock_top: Vector3
var shaft_in: Vector3
var shaft_out: Vector3
var upper_length: float
var lower_length: float
var shaft_length: float
var shock_length: float
var spring_length: float
var pieces: Array[String] = ["Tyre", "Plate", "Knuckle", "ArmUpper", "ArmLower", "ShockBody", "ShockRod", "Spring", "Shaft"] # for driving

static var _made := {}

static func of(kind: int) -> RCWheelSize:
	var key := RCTiers.shape(kind)
	if not _made.has(key):
		_made[key] = RCWheelSize.new(RCTiers.own(kind, "wheel", {}))
	return _made[key]

func _init(own: Dictionary) -> void:
	for what: String in own:
		set(what, own[what])
	middle = face / RCGrid.CELL - 0.5
	inner = (face - wide) / RCGrid.CELL
	upper_hinge = Vector3(face - 0.105, 0.15, 0)
	upper_joint = Vector3(knuckle, joint, 0)
	lower_hinge = Vector3(face - 0.105, -low, 0)
	lower_joint = Vector3(knuckle, -joint, 0)
	shock_top = Vector3(face - 0.1475, 0.185, 0) # it stays within the one block it's fixed to
	shaft_in = Vector3(face - 0.1345, 0, 0)
	shaft_out = Vector3(knuckle + 0.0475, 0, 0)
	upper_length = upper_hinge.distance_to(upper_joint)
	lower_length = lower_hinge.distance_to(lower_joint)
	shaft_length = shaft_in.distance_to(shaft_out)
	shock_length = lower_hinge.lerp(lower_joint, FOOT).distance_to(shock_top)
	spring_length = shock_length - SEATS.x - SEATS.y
	if single:
		pieces.erase("ArmUpper")
	pieces.assign(pieces.map(func(piece: String) -> String: return name + piece))

## Whether it's a small one, only two cells across: those stand half a cell into the cells round their own.
func is_small() -> bool:
	return radius <= RCGrid.CELL

## Where each piece goes when the wheel's this far down, in the order they're in pieces, after the tyre: that turns as well.
func pose(drop: float) -> Array[Transform3D]:
	var down := Vector3(0, -drop, 0)
	var lower := lower_joint + down
	var foot := lower_hinge.lerp(lower, FOOT)
	var long := foot.distance_to(shock_top)
	var along := (shock_top - foot) / long
	var rod := lie(shock_top, foot)
	rod.basis.x *= maxf((long - shock_length + HOUSING + LAP) / (shock_length - ROD), 1.0) # so it still reaches its body
	var places: Array[Transform3D] = [Transform3D(), Transform3D(Basis(), down)]
	if not single:
		places.append(lie(upper_hinge, upper_joint + down, upper_length))
	places.append(lie(lower_hinge, lower, lower_length))
	places.append(lie(foot, shock_top))
	places.append(rod)
	places.append(lie(foot + along * SEATS.x, shock_top - along * SEATS.y, spring_length))
	places.append(lie(shaft_in, shaft_out + down, shaft_length))
	return places

## A piece modelled lying along -X from its pivot, laid from one point towards another and stretched to reach it. All of
## them lie in the wheel's X-Y plane.
static func lie(from: Vector3, to: Vector3, rest_length := 0.0) -> Transform3D:
	var back := from - to
	var x := back.normalized()
	return Transform3D(back / rest_length if rest_length else x, Vector3(-x.y, x.x, 0), Vector3(0, 0, 1), from)
