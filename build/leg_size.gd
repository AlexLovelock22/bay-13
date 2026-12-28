class_name RCLegSize
extends RefCounted
## How big a tier's leg is, and where its joints are, all in metres. RCTiers.OWN has each one's own numbers and tools/leg_rig.py the same ones,
## for the models. What's here is tier 4's, the WL-04 (tools/make_leg.py).
## Points are out from the middle of the leg's own cell, and up.

const YAW_OUT := -0.03 # joint 0, which swings it forwards and backwards
const USUAL := 1.9 # tier 4's girth

var name := "Leg" # what its pieces' names start with, all but the mount: they share that
var girth := USUAL # how thick it is
var thigh := 1.444
var shin := 1.49
var stand := Vector2(36, 20) # standing: how many degrees its thigh points up, and its shin's foot end swings out
var apart := 0.0 # how far to each side its struts are, if it has two
var foot := 0.5 # half as wide as its foot, near enough
var room := { 1: Vector2i(-1, 1), 2: Vector2i(-1, 2), 3: Vector2i(-2, 3), 4: Vector2i(-2, 3), 5: Vector2i(-2, 1), 6: Vector2i(-2, 1) } ## Cells it's in, all three across: how far out -> from how low to how high

# From those:
var hip: float # joint 1, from joint 0
var ankle: float # joint 3, above the sole
var strut_back: Vector2 # where its strut's pinned: from joint 0,
var strut_front: Vector2 # and from joint 2, turning with the shin
var share: float # how long it is, next to tier 4's
var reach: float # how far its foot can be from its mount: nearly straight
var hip_at: Vector2 # and as it stands
var knee_at: Vector2
var ankle_at: Vector2
var sole: float # how far below its mount that is
var layers: int # cells out from the block
var low: int
var high: int
var pieces: Array[String] = ["LegMount"] # for driving
var struts: Array[float] = [0.0] # how far to the side each is

static var _made := {}

static func of(kind: int) -> RCLegSize:
	var key := RCTiers.shape(kind)
	if not _made.has(key):
		_made[key] = RCLegSize.new(RCTiers.own(kind, "leg", {}))
	return _made[key]

func _init(own: Dictionary) -> void:
	for what: String in own:
		set(what, own[what])
	hip = 0.2 + 0.27 * girth
	ankle = 0.3 * girth
	strut_back = Vector2(hip - 0.08 * girth, 0.29 * girth)
	strut_front = Vector2(0, 0.25 * girth)
	share = (thigh + shin) / 2.934
	hip_at = Vector2(YAW_OUT + hip, 0)
	knee_at = hip_at + Vector2.from_angle(deg_to_rad(stand.x)) * thigh
	ankle_at = knee_at + Vector2(0, -shin).rotated(deg_to_rad(stand.y))
	sole = ankle_at.y - ankle
	reach = (hip_at.x + thigh + shin + ankle) * 0.836
	layers = room.keys().max()
	for along: int in room:
		low = mini(low, room[along].x)
		high = maxi(high, room[along].y)
	for piece: String in ["Shoulder", "Thigh", "Shin", "Ankle", "Foot", "StrutBody", "StrutRod"]:
		pieces.append(name + piece)
	if apart:
		struts = [apart, -apart]

## How many there are of a piece.
func many(piece: String) -> int:
	return struts.size() if piece.contains("Strut") else 1

## How thick it is, next to tier 4's.
func thick() -> float:
	return girth / USUAL
