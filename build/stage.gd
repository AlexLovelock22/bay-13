class_name RCStage
extends Node3D
## Everything the match asks to be seen and heard. This one does none of it, which is what a server wants;
## build/effects.gd is the real one. The rules must never depend on anything from here.

signal shaken(strength: float, time: float)

var draws := false # whether anyone is watching: if not, robots don't make their models either
var me: RCRobot: # the robot of whoever is at this computer. Null while it's destroyed
	set(robot):
		me = robot
		if robot:
			_side = robot.team
var watching := false # they've handed their robot to a bot, and
var with: RCRobot # this is the one they're following, if any (net/spectator.gd)
var shields: Array[RCShield] = [] # over the bases, if there are any
var _side := -1 # their team

## Whether a robot is on the other side from whoever is at this computer: its shots and beams are red, not blue.
func hostile(robot: RCRobot) -> bool:
	return _side >= 0 and robot.team != _side

func is_theirs(team: int) -> bool:
	return _side >= 0 and team != _side

## Whether it's the robot you're right behind: yours, unless you're watching another.
func is_close(robot: RCRobot) -> bool:
	return is_same(robot, with if watching else me)

## Turns a blue glow into an enemy's red one. White-hot goes to a pale orange.
static func reddened(color: Color) -> Color:
	return Color(color.b, color.g * 0.30 + color.r * 0.35, color.r * 0.45, color.a)

static func scatter(size: float) -> Vector3:
	return Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * size

## A random direction within this many degrees of another.
static func cone(dir: Vector3, degrees: float) -> Vector3:
	dir = dir.normalized() # Godot stops to print an error for each one that's even a hair off
	if degrees >= 180.0 or not dir:
		return scatter(1.0)
	var away := acos(lerpf(1.0, cos(deg_to_rad(degrees)), randf()))
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	return dir.rotated(side, away).rotated(dir, randf() * TAU).normalized()

func sparks(_where: Vector3, _dir: Vector3, _color: Color, _count: int, _speed: float, _spread: float) -> void: pass
func debris(_where: Vector3, _color: Color, _count: int, _speed: float) -> void: pass
func dust(_where: Vector3, _moving: Vector3, _size := 0.11) -> void: pass
## A bit of whatever's on the ground there, blown up by hoverblades.
func clipping(_where: Vector3, _moving: Vector3) -> void: pass
## A wheel on the ground, leaving tracks: see RCTracks.roll.
func track(_line: RCTracks.Line, _at: Vector3, _side: Vector3, _hard: float, _skid: float) -> void: pass
## What the ground of the map is made of, once that's known.
func set_ground(_look: ShaderMaterial) -> void: pass
## Pollen and dust over it.
func fill_air(_look: ShaderMaterial, _arena: RCArena) -> void: pass
func spray(_where: Vector3, _moving: Vector3, _size := 0.1, _misty := false) -> void: pass
func splash(_where: Vector3, _power: float, _wide: float) -> void: pass
func vapour(_where: Vector3, _moving: Vector3, _hostile := false) -> void: pass
func mend(_where: Vector3, _out: Vector3, _power: float, _hostile := false) -> void: pass
func mended(_where: Vector3, _hostile := false) -> void: pass
func cloud(_robot: RCRobot, _where: Vector3, _power: float) -> void: pass
func shell(_robot: RCRobot, _block_at: Vector3, _bright: float, _locking: bool, _wait := 0.0) -> void: pass
func stomp(_where: Vector3, _normal: Vector3, _power: float) -> void: pass
func hover_spark(_where: Vector3, _moving: Vector3, _hostile := false) -> void: pass
func exhaust_spark(_where: Vector3, _moving: Vector3, _hostile := false) -> void: pass
func trail(_where: Vector3, _color: Color, _size := 0.12) -> void: pass
func flash(_where: Vector3, _color: Color, _energy: float, _radius: float, _life: float) -> void: pass
func explosion(_where: Vector3, _radius: float, _color: Color) -> void: pass
func plasma_muzzle(_where: Vector3, _dir: Vector3, _color: Color) -> void: pass
func plasma_burst(_where: Vector3, _out: Vector3, _radius: float, _color: Color, _on := Color.BLACK) -> void: pass
func bolt(_from: Vector3, _to: Vector3, _hit: Dictionary, _hostile := false) -> void: pass
func rail(_from: Vector3, _to: Vector3, _hit: Dictionary, _color: Color) -> void: pass
## The forcefield being hit, by something that spreads that many metres over it. Out is away from it, inwards.
func spasm(_where: Vector3, _out: Vector3, _size: float, _slam: bool) -> void: pass
## The mark a shot leaves on what it hit, of one of RCScorch's kinds.
func scorch(_kind: int, _hit: Dictionary) -> void: pass
func crackle(_muzzles: Array, _color: Color, _delta: float) -> void: pass
func sight(_from: Vector3, _to: Vector3, _color: Color) -> void: pass
func shake(_robot: RCRobot, _strength: float, _time := 0.25) -> void: pass
func clear() -> void: pass
## How much of it all there is: 0 to 2.
func set_detail(_level: int) -> void: pass

## What colour whatever a shot hit is.
func colour_of(_hit: Dictionary) -> Color:
	return Color.BLACK

## A plasma ball in flight, to be moved about with fly() and then freed. Null if nobody is watching.
func plasma_ball(_where: Vector3, _color: Color, _with_sound: bool) -> RCPlasmaBall:
	return null

func sound(_file: String, _versions: int, _where: Vector3, _level: float, _full_within: float, _fade_over: float, _pitch_spread := 0.0, _limit := 0, _on: Node3D = null, _pitch := 1.0) -> AudioStreamPlayer3D:
	return null

func sound_flat(_file: String, _level: float, _on: Node3D, _pitch := 1.0) -> void: pass

## How loud a sound that goes on and on is, coming from a robot: 1 if it's yours, less the further away it is.
func nearness(_robot: RCRobot) -> float:
	return 0.0
