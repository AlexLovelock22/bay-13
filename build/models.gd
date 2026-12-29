class_name RCModels
extends RefCounted
## What robots look like: the meshes from parts.glb, and a set of MultiMeshes that draws one robot.
## slim.glb has the same models with fewer triangles (tools/slim_parts.py). The "Slim models" setting uses those instead.

const Part = RCGrid.Part
const Block = RCGrid.Block

## The models that make up each part (names in parts.glb). A weapon's are its base, its gun, and whatever never moves. All but the tier 1 SMG (RCTiers.OWN) stand on the same stand.
const PIECES := {
	Part.PILOT: ["PilotSeat"], Part.CUBE: ["Cube"], Part.WEDGE: ["Wedge"], Part.CORNER: ["Corner"], Part.INNER_CORNER: ["InnerCorner"],
	Part.WHEEL: ["WheelTyre", "WheelSuspension"], Part.HOVER: ["HoverFrame", "HoverRotor"],
	Part.LEG: ["Leg"], Part.THRUSTER: ["Thruster5"], Part.MINI_THRUSTER: ["Thruster4"],
	Part.ROD_2: ["Rod2"], Part.ROD_3: ["Rod3"], Part.ROD_4: ["Rod4"], Part.ROD_ELBOW: ["RodElbow"],
	Part.LASER: ["PlasmaBase", "SmgTurret", "PlasmaMount"], Part.PLASMA: ["PlasmaBase", "PlasmaTurret", "PlasmaMount"],
	Part.RAIL: ["PlasmaBase", "RailTurret", "PlasmaMount"], Part.NANO: ["PlasmaBase", "NanoTurret", "PlasmaMount"],
	Part.TESLA: ["TeslaBlade", "TeslaArcs"], Part.PLATE: ["Plate1"],
}
## The walker leg's, each with its origin on the joint it turns on (tools/leg_rig.py). build/legs.gd moves them.
## How far a thruster's nozzle and its fins' hinges are from its own cell, how big its flame is, how hard it pushes next to the big one, and the boxes
## it bumps into things with and is hit by, all in metres (tools/make_thrusters.py). hinge is how far out from the thrust line a fin's is, and how far
## behind the cell. Size is for its sparks and what it blows about. These are tier 5's and tier 4's: RCTiers.OWN has the others.
const THRUSTERS := {
	Part.THRUSTER: { nozzle = Vector3(0.000, 0.287, -0.699), hinge = Vector2(0.411, 0.718), flame = Vector3(0.914, 0.914, 1.000), power = 1.0, size = 1.0, model = "Thruster5Nozzle", fin = "Thruster5Fin",
		solid = [AABB(Vector3(-0.432, -0.072, -0.686), Vector3(0.864, 0.508, 1.575)), AABB(Vector3(-0.229, 0.436, -0.686), Vector3(0.457, 0.318, 1.473)),
			AABB(Vector3(-0.356, -0.072, -1.092), Vector3(0.711, 0.737, 0.406)), AABB(Vector3(-0.24, -0.25, -0.24), Vector3(0.48, 0.12, 0.48))] },
	Part.MINI_THRUSTER: { nozzle = Vector3(0.000, 0.194, -0.714), hinge = Vector2(0.340, 0.730), flame = Vector3(0.756, 0.756, 0.780), power = 0.36, size = 0.75, model = "Thruster4Nozzle", fin = "Thruster4Fin",
		solid = [AABB(Vector3(-0.357, -0.103, -0.704), Vector3(0.714, 0.420, 1.302)), AABB(Vector3(-0.189, 0.317, -0.704), Vector3(0.378, 0.263, 1.218)),
			AABB(Vector3(-0.294, -0.103, -1.040), Vector3(0.588, 0.609, 0.336)), AABB(Vector3(-0.24, -0.25, -0.24), Vector3(0.48, 0.12, 0.48))] },
}
const FINS := 3 # round each thruster's nozzle, one of them on top
const FINS_SHUT := deg_to_rad(-12.0) # how far they lean out, at rest and at full speed
const FINS_OPEN := deg_to_rad(26.0)
## A nano healer's turbine spins, so it's a piece of its own. FAN is the middle of tier 5's, from the hinge (tools/make_nano.py).
const FAN := Vector3(0, 0.185, -0.385)
## The arcs between a tesla blade's arms, made here (build/tesla_arc.gdshader): how far to each side they end, how far out from the
## block, and how thick they are, in metres (tools/make_tesla.py). They all bend through the same angle.
const ARCS: Array[Vector3] = [Vector3(1.142, 1.376, 0.054), Vector3(1.498, 1.808, 0.064), Vector3(1.860, 2.334, 0.080)]
const ARC_HALF := deg_to_rad(34.02)
const TESLA_GLOW := 1.0 # its lights brighten as it bites (build/blades.gd)
const LIGHTS := 3.0 # how brightly the lights on guns, wheels and hoverblades shine: 1 is flat, 3 has a soft halo
const HOVER_GLOW := 1.1 * LIGHTS
## The middle of a hoverblade's disc, from the middle of its space: the bracket takes the room behind it (tools/make_hover.py).
const HOVER_PIVOT := Vector3(0, 0, 0.06)
## Too small for anyone to miss their shadows, on a robot that moves.
## So are all the pieces of a wheel's suspension.
const NO_SHADOW := [
	"PlasmaMount", "PlasmaBase", "Smg1Mount", "Smg1Base", "Smg2Mount", "Smg2Base", "Smg3Mount", "Smg3Base", "HoverRotor", "Hover1Rotor", "Hover2Rotor", "Hover3Rotor", "Hover5Rotor", "Hover5Under", "LegStrutRod", "LegAnkle", "Leg3StrutRod", "Leg3Ankle", "Leg5StrutRod", "Leg5Ankle", "ThrusterFlame", "NanoFan", "Nano3Fan", "Nano4Fan", "TeslaArcs", "Tesla4Arcs"]
const BEVEL := 0.05 # metres: corners nearer than this are the two sides of one bevel (_with_far)
const FAR_BLOCK := 0.1 # how wrong Godot should think the simpler blocks are, in metres: on others' robots they take over at about 35 m
const BLOCKS := ["Cube", "Wedge", "Corner", "InnerCorner"] # these wear by where they are

## A twin gun's other muzzle is the mirror image of the one given.
## Where a weapon's gun hinges above the floor its base stands on, where the barrel ends from there, and whether the
## base turns with it (RCVisuals::GetModelPart). A nano healer's size is next to tier 5's, and body and fan are its pieces.
const WEAPONS := {
	Part.PLASMA: { hinge = Vector3(0, 0.375, -0.10), muzzle = Vector3(0, 0.205, 1.0), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 },
	Part.LASER: { hinge = Vector3(0, 0.375, -0.10), muzzle = Vector3(0.128, 0.185, 1.323), twin = true, base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 },
	Part.RAIL: { hinge = Vector3(0, 0.375, -0.10), muzzle = Vector3(0, 0.205, 2.085), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 },
	Part.NANO: { hinge = Vector3(0, 0.375, -0.10), muzzle = Vector3(0, 0.185, 1.10), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 0.85, body = "NanoBody", fan = "NanoFan", size = 1.0 }, # brighter as it heals
}
const BLUE := Color(0.0, 0.50, 0.72) # the lights on every part
const RED := Color(0.90, 0.055, 0.025) # and on enemies'
const FLOOR := Vector3(0, -RCGrid.CELL / 2, 0) # of the cell a weapon is in, from its middle

const SLIM := "res://parts/slim.glb"

static var _panes := {} # tier -> an electroplate's pane
static var meshes := {} # model name -> Mesh: what's in use
static var full := {} # the same from parts.glb, whatever's in use: anything worked out from a model's shape goes by these
static var slim := false
static var _slimmed := {} # those that slim.glb has
static var _live: Array[WeakRef] = [] # everything that's drawing with them
static var _nano_glow: StandardMaterial3D
static var _tesla_glow: StandardMaterial3D
static var _paints: Array[ShaderMaterial] = []
static var _hover_glow: StandardMaterial3D
static var _hover_plasma: ShaderMaterial
static var _nozzle_glow: StandardMaterial3D
static var _red := {} # glowing material -> the same in an enemy's red
static var _red_meshes := {} # model name -> Mesh, with those
static var _dark: StandardMaterial3D
static var _glow: StandardMaterial3D

var root: Node3D
var hover_glow: StandardMaterial3D # brightens as the blades work harder
var hover_plasma: ShaderMaterial # so does this
var nozzle_glow: StandardMaterial3D # and thrusters' nozzles
var nano_glow: StandardMaterial3D # nano healers' lights: build/nano.gd brightens them
var tesla_glow: StandardMaterial3D # and tesla blades': build/blades.gd does
var hostile := false # its lights are red (set_hostile)
var detail := 1.0: # lower goes over to simpler models nearer by
	set(to):
		if to == detail:
			return
		detail = to
		for node in _nodes:
			node.lod_bias = to
var _own := false
var _nodes: Array[MultiMeshInstance3D] = []
var _order := {} # block model -> the blocks it's showing, in order
var _places := {} # and each one's place in that
var _spots := {} # each part that isn't a block -> its places in its models, as [model, place] each
var _worn := {} # damaged parts -> how much of their health is left, 0 to 1
var _drained := {} # and electroplates -> how much of their shield is gone
var _to_wear := {} # those that have changed since they were last drawn
var _multi := {} # model name -> MultiMesh, made when first needed
var _bounds := AABB()

## Draws under `under`. Robots that move want a hover glow of their own.
func _init(under: Node3D, own_glow := false) -> void:
	_load_meshes()
	root = under
	_live = _live.filter(func(one: WeakRef) -> bool: return one.get_ref() != null)
	_live.append(weakref(self))
	_own = own_glow
	hover_glow = _hover_glow.duplicate() if own_glow else _hover_glow
	hover_plasma = _hover_plasma.duplicate() if own_glow else _hover_plasma
	nozzle_glow = _nozzle_glow.duplicate() if own_glow else _nozzle_glow
	nano_glow = _nano_glow.duplicate() if own_glow else _nano_glow
	tesla_glow = _tesla_glow.duplicate() if own_glow else _tesla_glow

static func lit(albedo: Color, metallic: float, roughness: float, painted := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE if painted else albedo.linear_to_srgb()
	m.vertex_color_use_as_albedo = painted # each part's paint colour
	m.metallic = metallic
	m.roughness = roughness
	return m

static func glowing(color: Color, strength: float) -> StandardMaterial3D:
	var m := lit(color, 0.0, 0.5)
	m.emission_enabled = true
	m.emission = color.linear_to_srgb()
	m.emission_energy_multiplier = strength
	return m

## A weapon's baked paint, from tools/bake_part.py.
static func _skin(color: Texture2D, orm: Texture2D, normal: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://build/plasma_skin.gdshader")
	m.set_shader_parameter("color_map", color)
	m.set_shader_parameter("orm_map", orm)
	m.set_shader_parameter("normal_map", normal)
	return m

# An electroplate's pane, told where its edge is so that can glow.
static func _pane(tier: int) -> ShaderMaterial:
	if not _panes.has(tier):
		var m := ShaderMaterial.new()
		m.shader = preload("res://build/plate_pane.gdshader")
		var edge := RCElectroplate.pane_edge(tier)
		for what: String in edge:
			m.set_shader_parameter(what, edge[what])
		_panes[tier] = m
	return _panes[tier]

## Has every robot's paint go by a map's baked shade (build/sun.gd), or by none, indoors.
static func light(arena: RCArena) -> void:
	_load_meshes()
	for paint in _paints:
		var named := paint.shader.resource_path.get_file().trim_suffix(".gdshader").trim_suffix("_outdoors")
		var outdoors := arena != null and not arena.sunlight.is_empty()
		paint.shader = load("res://build/%s%s.gdshader" % [named, "_outdoors" if outdoors else ""])
		if outdoors:
			RCSun.light(paint, arena)

static func _load_meshes() -> void:
	if meshes:
		return
	_dark = lit(Color(0.04, 0.04, 0.05), 0.1, 0.6)
	_glow = glowing(Color(0.15, 0.75, 1.0), 2.5)
	_hover_glow = glowing(Color(0.0, 0.50, 0.72), HOVER_GLOW)
	_nozzle_glow = glowing(Color(0.0, 0.50, 0.72), 1.1 * LIGHTS)
	_hover_plasma = ShaderMaterial.new()
	_hover_plasma.shader = preload("res://build/plasma_swirl.gdshader")
	_hover_plasma.set_shader_parameter("noise_map", preload("res://parts/paint_noise.png"))
	var block := ShaderMaterial.new()
	block.shader = preload("res://build/block_paint.gdshader")
	block.set_shader_parameter("mask_map", preload("res://parts/block_mask.png"))
	block.set_shader_parameter("normal_map", preload("res://parts/block_normal.png"))
	block.set_shader_parameter("noise_map", preload("res://parts/paint_noise.png"))
	var by_slot := {
		BLOCK = block, GLOW = _glow, PALE = lit(Color(0.72, 0.74, 0.76), 0.1, 0.45), ALLOY = lit(Color(0.50, 0.52, 0.55), 0.6, 0.35),
		METAL = lit(Color(0.38, 0.40, 0.43), 0.6, 0.4), HULL = lit(Color.WHITE, 0.1, 0.45, true),
		SKIN = _skin(preload("res://parts/plasma_color.png"), preload("res://parts/plasma_orm.png"), preload("res://parts/plasma_normal.png")),
		PLASMAONESKIN = _skin(preload("res://parts/plasma1_color.png"), preload("res://parts/plasma1_orm.png"), preload("res://parts/plasma1_normal.png")),
		PLASMATWOSKIN = _skin(preload("res://parts/plasma2_color.png"), preload("res://parts/plasma2_orm.png"), preload("res://parts/plasma2_normal.png")),
		PLASMATHREESKIN = _skin(preload("res://parts/plasma3_color.png"), preload("res://parts/plasma3_orm.png"), preload("res://parts/plasma3_normal.png")),
		PLASMAFIVESKIN = _skin(preload("res://parts/plasma5_color.png"), preload("res://parts/plasma5_orm.png"), preload("res://parts/plasma5_normal.png")),
		SMGSKIN = _skin(preload("res://parts/smg_color.png"), preload("res://parts/smg_orm.png"), preload("res://parts/smg_normal.png")),
		SMGONESKIN = _skin(preload("res://parts/smg1_color.png"), preload("res://parts/smg1_orm.png"), preload("res://parts/smg1_normal.png")),
		SMGTWOSKIN = _skin(preload("res://parts/smg2_color.png"), preload("res://parts/smg2_orm.png"), preload("res://parts/smg2_normal.png")),
		SMGTHREESKIN = _skin(preload("res://parts/smg3_color.png"), preload("res://parts/smg3_orm.png"), preload("res://parts/smg3_normal.png")),
		SMGFIVESKIN = _skin(preload("res://parts/smg5_color.png"), preload("res://parts/smg5_orm.png"), preload("res://parts/smg5_normal.png")),
		RAILSKIN = _skin(preload("res://parts/rail_color.png"), preload("res://parts/rail_orm.png"), preload("res://parts/rail_normal.png")),
		RAILTWOSKIN = _skin(preload("res://parts/rail2_color.png"), preload("res://parts/rail2_orm.png"), preload("res://parts/rail2_normal.png")),
		RAILTHREESKIN = _skin(preload("res://parts/rail3_color.png"), preload("res://parts/rail3_orm.png"), preload("res://parts/rail3_normal.png")),
		RAILFIVESKIN = _skin(preload("res://parts/rail5_color.png"), preload("res://parts/rail5_orm.png"), preload("res://parts/rail5_normal.png")),
		WHEELSKIN = _skin(preload("res://parts/wheel_color.png"), preload("res://parts/wheel_orm.png"), preload("res://parts/wheel_normal.png")),
		WHEELONESKIN = _skin(preload("res://parts/wheel1_color.png"), preload("res://parts/wheel1_orm.png"), preload("res://parts/wheel1_normal.png")),
		WHEELTWOSKIN = _skin(preload("res://parts/wheel2_color.png"), preload("res://parts/wheel2_orm.png"), preload("res://parts/wheel2_normal.png")),
		WHEELTHREESKIN = _skin(preload("res://parts/wheel3_color.png"), preload("res://parts/wheel3_orm.png"), preload("res://parts/wheel3_normal.png")),
		WHEELFIVESKIN = _skin(preload("res://parts/wheel5_color.png"), preload("res://parts/wheel5_orm.png"), preload("res://parts/wheel5_normal.png")),
		HOVERSKIN = _skin(preload("res://parts/hover_color.png"), preload("res://parts/hover_orm.png"), preload("res://parts/hover_normal.png")),
		HOVERONESKIN = _skin(preload("res://parts/hover1_color.png"), preload("res://parts/hover1_orm.png"), preload("res://parts/hover1_normal.png")),
		HOVERTWOSKIN = _skin(preload("res://parts/hover2_color.png"), preload("res://parts/hover2_orm.png"), preload("res://parts/hover2_normal.png")),
		HOVERTHREESKIN = _skin(preload("res://parts/hover3_color.png"), preload("res://parts/hover3_orm.png"), preload("res://parts/hover3_normal.png")),
		HOVERFIVESKIN = _skin(preload("res://parts/hover5_color.png"), preload("res://parts/hover5_orm.png"), preload("res://parts/hover5_normal.png")),
		GUNSKIN = _skin(preload("res://parts/buildgun_color.png"), preload("res://parts/buildgun_orm.png"), preload("res://parts/buildgun_normal.png")),
		SEATSKIN = _skin(preload("res://parts/seat_color.png"), preload("res://parts/seat_orm.png"), preload("res://parts/seat_normal.png")),
		LEGSKIN = _skin(preload("res://parts/leg_color.png"), preload("res://parts/leg_orm.png"), preload("res://parts/leg_normal.png")),
		LEGTHREESKIN = _skin(preload("res://parts/leg3_color.png"), preload("res://parts/leg3_orm.png"), preload("res://parts/leg3_normal.png")),
		LEGFIVESKIN = _skin(preload("res://parts/leg5_color.png"), preload("res://parts/leg5_orm.png"), preload("res://parts/leg5_normal.png")),
		THRUSTERONESKIN = _skin(preload("res://parts/thruster1_color.png"), preload("res://parts/thruster1_orm.png"), preload("res://parts/thruster1_normal.png")),
		THRUSTERTWOSKIN = _skin(preload("res://parts/thruster2_color.png"), preload("res://parts/thruster2_orm.png"), preload("res://parts/thruster2_normal.png")),
		THRUSTERTHREESKIN = _skin(preload("res://parts/thruster3_color.png"), preload("res://parts/thruster3_orm.png"), preload("res://parts/thruster3_normal.png")),
		THRUSTERFOURSKIN = _skin(preload("res://parts/thruster4_color.png"), preload("res://parts/thruster4_orm.png"), preload("res://parts/thruster4_normal.png")),
		THRUSTERFIVESKIN = _skin(preload("res://parts/thruster5_color.png"), preload("res://parts/thruster5_orm.png"), preload("res://parts/thruster5_normal.png")),
		RODSKIN = _skin(preload("res://parts/rod_color.png"), preload("res://parts/rod_orm.png"), preload("res://parts/rod_normal.png")),
		NANOTHREESKIN = _skin(preload("res://parts/nano3_color.png"), preload("res://parts/nano3_orm.png"), preload("res://parts/nano3_normal.png")),
		NANOFOURSKIN = _skin(preload("res://parts/nano4_color.png"), preload("res://parts/nano4_orm.png"), preload("res://parts/nano4_normal.png")),
		NANOSKIN = _skin(preload("res://parts/nano_color.png"), preload("res://parts/nano_orm.png"), preload("res://parts/nano_normal.png")),
		TESLASKIN = _skin(preload("res://parts/tesla_color.png"), preload("res://parts/tesla_orm.png"), preload("res://parts/tesla_normal.png")),
		TESLAFOURSKIN = _skin(preload("res://parts/tesla4_color.png"), preload("res://parts/tesla4_orm.png"), preload("res://parts/tesla4_normal.png")),
		PLATEONESKIN = _skin(preload("res://parts/plate1_color.png"), preload("res://parts/plate1_orm.png"), preload("res://parts/plate1_normal.png")),
		PLATETWOSKIN = _skin(preload("res://parts/plate2_color.png"), preload("res://parts/plate2_orm.png"), preload("res://parts/plate2_normal.png")),
		PLATETHREESKIN = _skin(preload("res://parts/plate3_color.png"), preload("res://parts/plate3_orm.png"), preload("res://parts/plate3_normal.png")),
		PLATEFOURSKIN = _skin(preload("res://parts/plate4_color.png"), preload("res://parts/plate4_orm.png"), preload("res://parts/plate4_normal.png")),
		PLATEFIVESKIN = _skin(preload("res://parts/plate5_color.png"), preload("res://parts/plate5_orm.png"), preload("res://parts/plate5_normal.png")),
		PLASMA = _hover_plasma,
		AMBER = glowing(Color(1.0, 0.30, 0.03), 1.2 * LIGHTS),
	}
	for slot: String in ["PLATEONESKIN", "PLATETWOSKIN", "PLATETHREESKIN", "PLATEFOURSKIN", "PLATEFIVESKIN"]:
		var grey := RCGrid.PALETTE[0]
		by_slot[slot].set_shader_parameter("always", Vector4(grey.r, grey.g, grey.b, 1.0)) # they stay grey, whatever the accent
	by_slot.STRUT = by_slot.HULL
	by_slot.CHASSIS = by_slot.HULL
	by_slot.PISTON = by_slot.METAL
	for slot: String in by_slot: # what robots are painted with
		if by_slot[slot] is ShaderMaterial and not slot in ["PLASMA", "GUNSKIN"]:
			_paints.append(by_slot[slot])
	by_slot.GUNSKIN.shader = preload("res://build/held_skin.gdshader")
	var glows := {}
	for piece: String in ["BuildGun", "BuildClaw"]:
		glows[piece] = glowing(Color(0.0, 0.50, 0.72), LIGHTS)
	var wheel_glow := glowing(Color(0.0, 0.50, 0.72), 1.1 * LIGHTS) # as the weapons'
	for tier in range(1, RCTiers.COUNT + 1):
		for piece: String in RCWheelSize.of(RCTiers.kind(Part.WHEEL, tier)).pieces + RCTiers.pieces(RCTiers.kind(Part.WHEEL, tier)):
			glows[piece] = wheel_glow
	glows["PilotSeat"] = wheel_glow
	for tier in range(RCTiers.STARTS[Part.LEG], RCTiers.COUNT + 1):
		for piece: String in RCLegSize.of(RCTiers.kind(Part.LEG, tier)).pieces + RCTiers.pieces(RCTiers.kind(Part.LEG, tier)):
			glows[piece] = wheel_glow
	var slots := glowing(Color(0.0, 0.50, 0.72), 1.8) # dimmer: thrusters have a whole mouth of lit slots
	for piece: String in ["Thruster1", "Thruster2", "Thruster3", "Thruster4", "Thruster5"]:
		glows[piece] = slots
		glows[piece + "Body"] = slots
		glows[piece + "Fin"] = slots
		glows[piece + "Nozzle"] = _nozzle_glow
	var faint := glowing(Color(0.0, 0.50, 0.72), 0.9) # a robot can have dozens
	for piece: String in ["Rod2", "Rod3", "Rod4", "RodElbow"]:
		glows[piece] = faint
	for tier in range(1, RCTiers.COUNT + 1):
		for piece: String in RCTiers.pieces(RCTiers.kind(Part.HOVER, tier)):
			glows[piece] = _hover_glow
	for type: int in WEAPONS:
		for piece: String in PIECES[type] if type != Part.NANO else [PIECES[type][1]]: # its stand is the others'
			glows[piece] = glowing(WEAPONS[type].glow, WEAPONS[type].glow_strength * LIGHTS)
	glows["Smg1Turret"] = glows["SmgTurret"]
	glows["Smg2Turret"] = glows["SmgTurret"]
	glows["Smg3Turret"] = glows["SmgTurret"]
	glows["Smg5Turret"] = glows["SmgTurret"]
	glows["Plasma1Turret"] = glows["PlasmaTurret"]
	glows["Plasma2Turret"] = glows["PlasmaTurret"]
	glows["Plasma3Turret"] = glows["PlasmaTurret"]
	glows["Plasma5Turret"] = glows["PlasmaTurret"]
	for piece: String in ["Rail2Turret", "Rail3Turret", "Rail5Turret"]:
		glows[piece] = glows["RailTurret"]
	_nano_glow = glows["NanoTurret"]
	for piece: String in ["NanoBody", "NanoFan", "Nano3Turret", "Nano3Body", "Nano3Fan", "Nano4Turret", "Nano4Body", "Nano4Fan"]:
		glows[piece] = _nano_glow
	_tesla_glow = glowing(BLUE, TESLA_GLOW * LIGHTS)
	glows["TeslaBlade"] = _tesla_glow
	glows["Tesla4Blade"] = _tesla_glow
	for piece: String in ["Plate1", "Plate2", "Plate3", "Plate4", "Plate5"]:
		glows[piece] = wheel_glow
		glows[piece + "Left"] = wheel_glow
	full = _dressed(preload("res://parts/parts.glb"), by_slot, glows)
	full.merge(_dressed(preload("res://parts/plates.glb"), by_slot, glows)) # the electroplates (tools/export_plates.py)
	full.merge(_dressed(preload("res://parts/tesla4.glb"), by_slot, glows)) # tier 4's tesla blade (tools/export_tesla4.py)
	full["ThrusterFlame"] = _flame_mesh()
	full["TeslaArcs"] = _arc_mesh(ARCS)
	full["Tesla4Arcs"] = _arc_mesh(RCTiers.blade(RCTiers.kind(Part.TESLA, 4)).arcs)
	for piece: String in BLOCKS:
		if full[piece] is ArrayMesh: # the packaged server has none of the models
			full[piece] = _with_far(full[piece])
	if ResourceLoader.exists(SLIM):
		_slimmed = _dressed(load(SLIM), by_slot, glows)
	meshes = full.duplicate()
	if slim:
		meshes.merge(_slimmed, true)

## Goes over to the slim models or back to the full ones, everywhere at once.
static func use_slim(on: bool) -> void:
	slim = on
	if not full:
		return # nothing's loaded yet, and it'll go by this when it is
	meshes = full.duplicate()
	if slim:
		meshes.merge(_slimmed, true)
	_red_meshes.clear()
	for one in _live:
		var models: RCModels = one.get_ref()
		if models:
			for model: String in models._multi:
				models._multi[model].mesh = models._own_mesh(model)
				_keep(models._multi[model])

## How many triangles the robots on show have between them, before any distant ones are simplified.
static func triangles() -> int:
	var total := 0
	for one in _live:
		var models: RCModels = one.get_ref()
		if models and is_instance_valid(models.root) and models.root.is_visible_in_tree():
			for made: MultiMesh in models._multi.values():
				var mesh := made.mesh as ArrayMesh
				var each := 0
				for i in mesh.get_surface_count():
					each += maxi(mesh.surface_get_array_index_len(i), 0 if mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_INDEX else mesh.surface_get_array_len(i)) / 3
				total += each * (made.visible_instance_count if made.visible_instance_count >= 0 else made.instance_count)
	return total

# The models in a file, with the materials the game gives them.
static func _dressed(file: PackedScene, by_slot: Dictionary, glows: Dictionary) -> Dictionary:
	var found := {}
	var models := file.instantiate()
	for node: MeshInstance3D in models.find_children("*", "MeshInstance3D", true, false):
		var mesh := node.mesh
		for i in mesh.get_surface_count():
			var slot := mesh.surface_get_material(i).resource_name
			var kind := slot.get_slice("_", slot.get_slice_count("_") - 1)
			var material: Material = by_slot.get(kind, _dark)
			if kind == "GLOW":
				material = glows.get(String(node.name), _glow)
			elif kind == "PANE":
				material = _pane(String(node.name).trim_prefix("Plate").to_int())
			mesh.surface_set_material(i, material)
		found[String(node.name)] = mesh
	models.free()
	return found

## A block with a simpler version of itself for far off, which importing can't make: its faces don't share corners. Each big flat
## face becomes one polygon between its own outermost corners, so it's textured and lit the same, and the bevels single strips.
static func _with_far(block: ArrayMesh) -> ArrayMesh:
	var arrays := block.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var faces := {} # which way it faces -> [its area, its corners]
	for i in range(0, index.size(), 3):
		var cross := (points[index[i + 2]] - points[index[i]]).cross(points[index[i + 1]] - points[index[i]])
		if cross.length_squared() < 1e-16:
			continue
		var way := cross.normalized()
		var key := way
		for known: Vector3 in faces:
			if known.angle_to(way) < 0.15:
				key = known
		if not faces.has(key):
			faces[key] = [0.0, {}]
		faces[key][0] += cross.length() / 2.0
		for k in 3:
			faces[key][1][index[i + k]] = true
	var far := PackedInt32Array()
	var add := func(a: int, b: int, c: int) -> void:
		var out := (points[c] - points[a]).cross(points[b] - points[a])
		if out.length_squared() < 1e-16:
			return
		far.append_array([a, b, c] if out.dot(normals[a] + normals[b] + normals[c]) > 0.0 else [a, c, b])
	var rims: Array[PackedInt32Array] = []
	for way: Vector3 in faces:
		if faces[way][0] < 0.05: # square metres: a bevel
			continue
		var turn := Quaternion(way, Vector3.BACK) if way.dot(Vector3.BACK) > -0.99 else Quaternion(Vector3.RIGHT, PI)
		var flat := PackedVector2Array()
		var whose := {}
		for i: int in faces[way][1]:
			var p := turn * points[i]
			flat.append(Vector2(p.x, p.y))
			whose[flat[-1]] = i
		var rim := PackedInt32Array()
		for p in Geometry2D.convex_hull(flat):
			var i: int = whose[p]
			if not rim or points[i].distance_to(points[rim[0]]) > BEVEL and points[i].distance_to(points[rim[-1]]) > BEVEL:
				rim.append(i)
		for i in range(rim.size() - 1, -1, -1): # halfway along a straight edge
			var before := points[rim[i - 1]]
			var after := points[rim[(i + 1) % rim.size()]]
			if points[rim[i]].distance_to(Geometry3D.get_closest_point_to_segment(points[rim[i]], before, after)) < 0.002:
				rim.remove_at(i)
		rims.append(rim)
		for i in range(2, rim.size()):
			add.call(rim[0], rim[i - 1], rim[i])
	var corners: Array[PackedInt32Array] = [] # those of different faces that meet
	for a in rims.size():
		for i in rims[a].size():
			var p := rims[a][i]
			var next := rims[a][(i + 1) % rims[a].size()]
			for b in range(a + 1, rims.size()):
				var p_beside := _nearest(points, rims[b], p)
				var next_beside := _nearest(points, rims[b], next)
				if p_beside >= 0 and next_beside >= 0 and p_beside != next_beside:
					add.call(p, next, next_beside)
					add.call(p, next_beside, p_beside)
			var with := corners.filter(func(c: PackedInt32Array) -> bool: return points[c[0]].distance_to(points[p]) < BEVEL)
			if with:
				corners[corners.find(with[0])].append(p)
			else:
				corners.append(PackedInt32Array([p]))
	for corner in corners:
		for i in range(2, corner.size()):
			add.call(corner[0], corner[i - 1], corner[i])
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], { FAR_BLOCK: far }, block.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	made.surface_set_material(0, block.surface_get_material(0))
	return made

static func _nearest(points: PackedVector3Array, among: PackedInt32Array, to: int) -> int:
	for i in among:
		if points[i].distance_to(points[to]) < BEVEL:
			return i
	return -1

## Three open tubes, one inside the other, that the shader shapes into a flame.
static func _flame_mesh() -> ArrayMesh:
	const SIDES := 24
	const RINGS := 20
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for core: float in [0.0, 0.5, 1.0]:
		for ring in RINGS:
			for side in SIDES:
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var angle := (side + corner.x) * TAU / SIDES
					var along := float(ring + corner.y) / RINGS
					st.set_normal(Vector3(cos(angle), sin(angle), 0))
					st.set_uv(Vector2(float(side + corner.x) / SIDES, along))
					st.set_uv2(Vector2(core, 0))
					st.add_vertex(Vector3(cos(angle), sin(angle), -along))
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/thruster_flame.gdshader")
	look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	st.set_material(look)
	return st.commit()

## A blade's thick arcs, each with two threads wound round it that the shader makes into lightning.
static func _arc_mesh(arcs: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for arc: Vector3 in arcs:
		var which := ARCS.size() - 1 if arc == arcs[-1] else arcs.find(arc) # the shader has the thickness of each: the last is always the thickest
		var bend := arc.x / sin(ARC_HALF)
		var middle := Vector3(0, arc.y - bend * cos(ARC_HALF), 0)
		for thread in 3:
			var steps := 72 if thread else 56
			var sides := 3 if thread else 12
			var thick := 0.007 if thread else arc.z
			for step in steps:
				for side in sides:
					for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var along := float(step + corner.y) / steps
						var angle := (along * 2.0 - 1.0) * ARC_HALF
						var round_ := (side + corner.x) * TAU / sides
						var out := Vector3(sin(angle), cos(angle), 0)
						var normal := out * cos(round_) + Vector3(0, 0, sin(round_))
						st.set_normal(normal)
						st.set_uv(Vector2(float(side + corner.x) / sides, along))
						st.set_uv2(Vector2(which + 10.0 * thread, thick))
						st.add_vertex(middle + out * bend + normal * thick)
	st.index()
	var look := ShaderMaterial.new()
	look.shader = preload("res://build/tesla_arc.gdshader")
	look.set_shader_parameter("noise_map", preload("res://hangar/cloud_noise.png"))
	st.set_material(look)
	return st.commit()

## Robots start with blue lights; an enemy's are red. Only for robots with a glow of their own.
func set_hostile(on: bool) -> void:
	hostile = on
	for glow: StandardMaterial3D in [hover_glow, nozzle_glow, nano_glow, tesla_glow]:
		_color_glow(glow, RED if on else BLUE)
	hover_plasma.set_shader_parameter("hostile", float(on))
	for model: String in _multi:
		if not _has_own(model):
			_multi[model].mesh = _mesh(model)
			_keep(_multi[model])

static func _color_glow(glow: StandardMaterial3D, color: Color) -> void:
	glow.albedo_color = color.linear_to_srgb()
	glow.emission = color.linear_to_srgb()

# Whether the lights of a model are ones each robot has to itself.
static func _has_own(model: String) -> bool:
	return model.begins_with("Hover") or model.begins_with("Nano") or _is_nozzle(model) or model in ["TeslaBlade", "Tesla4Blade"]

static func _is_nozzle(model: String) -> bool:
	return model.ends_with("Nozzle") # only thrusters have one

func _mesh(model: String) -> Mesh:
	if not hostile or _has_own(model):
		return meshes[model]
	if not _red_meshes.has(model):
		var mesh: Mesh = meshes[model].duplicate()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, _reddened(mesh.surface_get_material(i)))
		_red_meshes[model] = mesh
	return _red_meshes[model]

static func _reddened(material: Material) -> Material:
	var glow := material as StandardMaterial3D
	var blue: bool = glow.emission_enabled and glow.emission.b > glow.emission.r if glow else (material as ShaderMaterial).shader in [preload("res://build/thruster_flame.gdshader"), preload("res://build/tesla_arc.gdshader"), preload("res://build/plate_pane.gdshader")]
	if not blue:
		return material
	if not _red.has(material):
		var copy := material.duplicate()
		if glow:
			_color_glow(copy, RED)
		else:
			copy.set_shader_parameter("hostile", 1.0)
			copy.set_shader_parameter("hue", Vector3(RED.r, RED.g, RED.b)) # an electroplate's pane has this instead
		_red[material] = copy
	return _red[material]

# With this robot's own glows in it, if it has them.
func _own_mesh(model: String) -> Mesh:
	var mesh := _mesh(model)
	var own := {}
	if model.begins_with("Hover") and hover_glow != _hover_glow:
		own = { _hover_glow: hover_glow, _hover_plasma: hover_plasma }
	elif _is_nozzle(model) and nozzle_glow != _nozzle_glow:
		own = { _nozzle_glow: nozzle_glow }
	elif model.begins_with("Nano") and nano_glow != _nano_glow:
		own = { _nano_glow: nano_glow }
	elif model in ["TeslaBlade", "Tesla4Blade"] and tesla_glow != _tesla_glow:
		own = { _tesla_glow: tesla_glow }
	if own:
		mesh = mesh.duplicate()
		for i in mesh.get_surface_count():
			if own.has(mesh.surface_get_material(i)):
				mesh.surface_set_material(i, own[mesh.surface_get_material(i)])
	return mesh

func multi(model: String) -> MultiMesh:
	if not _multi.has(model):
		var made := MultiMesh.new()
		made.transform_format = MultiMesh.TRANSFORM_3D
		made.use_colors = true
		made.use_custom_data = model in BLOCKS or model in ["ThrusterFlame", "TeslaArcs", "Tesla4Arcs"] or model.begins_with("Plate")
		made.custom_aabb = _bounds
		made.mesh = _own_mesh(model)
		_multi[model] = made
		var node := add_multi(root, made)
		node.lod_bias = detail
		if _own and (model in NO_SHADOW or model.begins_with("Wheel") and not model.ends_with("Tyre")):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_nodes.append(node)
	return _multi[model]

## Saves working out the bounds of every moving piece each frame.
func set_bounds(bounds: AABB) -> void:
	_bounds = bounds
	for made: MultiMesh in _multi.values():
		made.custom_aabb = bounds

static func add_multi(to: Node3D, made: MultiMesh) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = made
	node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	node.layers = RCBuilder.ROBOT_LAYER
	to.add_child(node)
	return node

static func fill(made: MultiMesh, transforms: Array[Transform3D], colors: Array[Color], places: Array[Color] = []) -> void:
	if transforms.size() > made.instance_count:
		made.instance_count = maxi(transforms.size(), mini(made.instance_count * 2, RCGrid.MAX_BLOCKS))
	made.visible_instance_count = transforms.size()
	for i in transforms.size():
		made.set_instance_transform(i, transforms[i])
		if colors:
			made.set_instance_color(i, colors[i])
		if places:
			made.set_instance_custom_data(i, places[i])

# To be called after changing a model's mesh, or how many of it show, without moving any. With motion blur on, Godot has two copies of where they
# all are and goes from one to the other at each change. After one that doesn't touch any of them it forgets to bring the other copy up to date,
# and at the next they'd all vanish. (_multimesh_update_motion_vectors_data_cache in its mesh_storage.cpp, 4.7.2)
# It keeps track of them 512 at a time, and can forget any lot that the last change in a frame didn't touch: so one in each has to be, or a
# big robot loses the side that's last in the list. After changing only some of them, too.
const LOT := 512 # MULTIMESH_DIRTY_REGION_SIZE
static func _keep(made: MultiMesh) -> void:
	for i in range(0, made.visible_instance_count, LOT):
		made.set_instance_color(i, made.get_instance_color(i))

## Where a part's model sits at rest, from the part's own place.
static func rest(kind: int, model: String) -> Vector3:
	var type := RCTiers.part_of(kind)
	if RCGrid.is_blade(type):
		return FLOOR
	if type == Part.HOVER and model != RCTiers.pieces(kind)[0]: # its rotors
		return RCTiers.own(kind, "pivot", HOVER_PIVOT)
	if not WEAPONS.has(type):
		return Vector3.ZERO
	var gun := RCTiers.gun(kind)
	if model == gun.get("fan", ""):
		return FLOOR + gun.hinge + FAN * gun.size
	return FLOOR + gun.hinge if model in [RCTiers.pieces(kind)[1], gun.get("body", "")] else FLOOR

## A part's models, whichever way round it is: a left electroplate has one of its own.
static func pieces_of(block: Block, driving := false) -> Array:
	if block.type == Part.PLATE and RCElectroplate.is_left(block.rot):
		return RCTiers.pieces(block.kind).map(func(piece: String) -> String: return piece + "Left")
	return _pieces(block.kind, driving)

static func _pieces(kind: int, driving: bool) -> Array:
	var type := RCTiers.part_of(kind)
	if driving and type == Part.WHEEL:
		return RCWheelSize.of(kind).pieces # driving moves the suspension's, so it needs them separate
	if driving and RCGrid.is_thruster(type):
		var whole: String = RCTiers.pieces(kind)[0]
		return [whole + "Body", whole + "Nozzle", whole + "Fin", "ThrusterFlame"] # the nozzle swings and the fins open
	if driving and type == Part.NANO:
		var stand := RCTiers.pieces(kind)
		var gun := RCTiers.gun(kind)
		return [stand[0], gun.body, gun.fan, stand[2]]
	return RCLegSize.of(kind).pieces if driving and type == Part.LEG else RCTiers.pieces(kind)

## How many there are of one of those on each part: a thruster's fins, and a big leg's struts.
static func _many(kind: int, model: String) -> int:
	if RCTiers.part_of(kind) == Part.LEG:
		return RCLegSize.of(kind).many(model)
	return FINS if model.begins_with("Thruster") and model.ends_with("Fin") else 1

## One of a thruster's fins, from the thruster's own place: which, and how far open it is, from 0 to 1.
static func fin(info: Dictionary, which: int, open: float) -> Transform3D:
	var hinge := Transform3D(Basis(Vector3.RIGHT, lerpf(FINS_SHUT, FINS_OPEN, open)), Vector3(0, info.hinge.x, 0))
	return Transform3D(Basis(Vector3.BACK, which * TAU / FINS), Vector3(0, info.nozzle.y, -info.hinge.y)) * hinge

## Shows a robot. Each part is drawn in the order it's in the design, so whatever moves them can find them.
func draw(design: RCDesign, driving: bool) -> void:
	_order.clear()
	_places.clear()
	_draw_parts(design, driving, design.blocks.values())

## After a robot that's driving has lost parts or grown them back: only the blocks that were changed, and those next to them, which
## may show now. Others are all of its parts that aren't blocks, in the order they're in the design.
func redraw(design: RCDesign, altered: Array, others: Array) -> void:
	var look := {}
	for block: Block in altered:
		look[block] = true
		for dir in RCGrid.DIRS:
			var beside: Block = design.blocks.get(block.cell + dir)
			if beside:
				look[beside] = true
	for block: Block in look:
		if not RCGrid.is_structural(block.type) or block.type == Part.PILOT:
			continue
		var model: String = RCTiers.pieces(block.kind)[0]
		var shows: bool = design.blocks.get(block.cell) == block and not design.is_buried(block)
		if shows == _places.has(block):
			continue
		var made := multi(model)
		var order: Array = _order.get_or_add(model, [])
		if shows:
			if order.size() >= made.instance_count: # making room for more empties it
				draw(design, true)
				return
			order.append(block)
			made.visible_instance_count = order.size()
			_place_block(made, order.size() - 1, block)
		else: # the last one takes its place
			var i: int = _places[block]
			var last: Block = order.pop_back()
			_places.erase(block)
			made.visible_instance_count = order.size()
			if last != block:
				order[i] = last
				_place_block(made, i, last)
	for model: String in _order:
		_keep(_multi[model])
	_draw_parts(design, true, others, true)

## A part has this much of its health left, 0 to 1: it's drawn darker the less there is, from the next show_wear().
## Drained is how much of an electroplate's shield is gone, which its pane shows.
func wear(block: Block, left: float, drained := 0.0) -> void:
	if block.type == Part.PLATE:
		_drained[block] = drained
	if left < 1.0:
		_worn[block] = maxf(left, 0.0)
	else:
		_worn.erase(block)
	_to_wear[block] = true

func show_wear() -> void:
	if not _to_wear:
		return
	for block: Block in _to_wear:
		if _places.has(block):
			_multi[RCTiers.pieces(block.kind)[0]].set_instance_color(_places[block], _paint(block))
		for spot: Array in _spots.get(block, []):
			_multi[spot[0]].set_instance_color(spot[1], _paint(block))
			if block.type == Part.PLATE:
				_multi[spot[0]].set_instance_custom_data(spot[1], Color(_drained.get(block, 0.0), 0, 0))
	_to_wear.clear()
	for model: String in _order:
		if _multi[model].visible_instance_count > LOT:
			_keep(_multi[model])

# Its paint, with how much of its health is left as the alpha, for the shaders to scorch it by.
func _paint(block: Block) -> Color:
	return Color(block.paint(), _worn.get(block, 1.0))

func _place_block(made: MultiMesh, i: int, block: Block) -> void:
	_places[block] = i
	made.set_instance_transform(i, RCGrid.model_transform(block))
	made.set_instance_color(i, _paint(block))
	made.set_instance_custom_data(i, Color(block.cell.x, block.cell.y, block.cell.z))

func _draw_parts(design: RCDesign, driving: bool, parts: Array, but_blocks := false) -> void:
	var transforms := {}
	var colors := {}
	var places := {}
	_spots.clear()
	for block: Block in parts:
		if design.is_buried(block):
			continue
		var at := RCGrid.model_transform(block)
		var color := _paint(block)
		for model: String in pieces_of(block, driving):
			if not transforms.has(model):
				transforms[model] = [] as Array[Transform3D]
				colors[model] = [] as Array[Color]
				places[model] = [] as Array[Color]
			for copy in _many(block.kind, model):
				transforms[model].append(at.translated_local(rest(block.kind, model)))
				colors[model].append(color)
				if not model in BLOCKS:
					_spots.get_or_add(block, []).append([model, colors[model].size() - 1])
			if model == "ThrusterFlame":
				places[model].append(Color(0, 0, 0, 0))
			if model in ["TeslaArcs", "Tesla4Arcs"]: # they only wake up to fight
				places[model].append(Color(0.0 if driving else 1.0, fposmod(places[model].size() * 0.618, 1.0), 0, 0))
			if block.type == Part.PLATE:
				places[model].append(Color(_drained.get(block, 0.0), 0, 0))
			if model in BLOCKS:
				places[model].append(Color(block.cell.x, block.cell.y, block.cell.z))
				_places[block] = transforms[model].size() - 1
				_order.get_or_add(model, []).append(block)
	for model: String in transforms:
		fill(multi(model), transforms[model], colors[model], places[model])
	for model: String in _multi:
		if not transforms.has(model) and not (but_blocks and model in BLOCKS):
			_multi[model].visible_instance_count = 0
