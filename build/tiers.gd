class_name RCTiers
## Every part comes in five tiers, or fewer (STARTS and ENDS). A part and its tier together are its kind, in one number: the part (RCGrid.Part), and 100 more for
## each tier after the first. So a tier 1 part's kind is just its number, and robots saved before there were tiers are tier 1.
##
## What a tier does better is worked out here. Anything else about it is the same as the part's, unless it's given its own in OWN.

const COUNT := 5
const STEP := 100
const P := RCGrid.Part
## What every part is like, from Robocraft as it was in April 2015 (BALANCING.md): part -> tier -> its CPU, its health and its kg. It had ten tiers, and
## ours are its 2nd, 4th, 6th, 8th and 10th. Rods, and tier 3 legs, weren't in it: rods go by what blocks have, and those legs carry on the way the others go.
## A plate's health is its shield and what's under it (RCElectroplate.SHIELDS).
const BOOK := {
	P.LIGHT: { 1: [1, 55, 5.0] }, P.LIGHT_WEDGE: { 1: [1, 55, 2.5] }, P.LIGHT_CORNER: { 1: [1, 55, 1.65] }, P.LIGHT_INNER: { 1: [1, 55, 3.35] },
	P.CUBE: { 1: [1, 149, 7.0], 2: [1, 318, 9.0], 3: [1, 570, 11.0], 4: [1, 849, 13.0], 5: [1, 1026, 15.0] },
	P.WEDGE: { 1: [1, 149, 3.5], 2: [1, 318, 4.5], 3: [1, 570, 5.5], 4: [1, 849, 6.5], 5: [1, 1026, 7.5] },
	P.CORNER: { 1: [1, 149, 2.3], 2: [1, 318, 3.0], 3: [1, 570, 3.6], 4: [1, 849, 4.3], 5: [1, 1026, 4.95] },
	P.INNER_CORNER: { 1: [1, 149, 4.7], 2: [1, 318, 6.0], 3: [1, 570, 7.4], 4: [1, 849, 8.7], 5: [1, 1026, 10.05] },
	P.ROD_2: { 1: [2, 255, 1.5], 2: [2, 545, 2.0], 3: [2, 977, 2.0], 4: [2, 1455, 2.5], 5: [2, 1759, 3.0] },
	P.ROD_3: { 2: [3, 817, 3.0], 3: [3, 1465, 3.0], 4: [3, 2182, 4.0], 5: [3, 2637, 4.5] },
	P.ROD_4: { 4: [4, 2912, 5.0], 5: [4, 3519, 6.0] },
	P.ROD_ELBOW: { 3: [3, 1465, 3.0], 4: [3, 2182, 4.0], 5: [3, 2637, 4.5] },
	P.WHEEL: { 1: [21, 225, 14.0], 2: [23, 705, 14.0], 3: [25, 1858, 14.0], 4: [27, 4060, 14.0], 5: [29, 7211, 14.0] },
	P.HOVER: { 1: [21, 321, 5.0], 2: [23, 1003, 7.5], 3: [25, 2645, 10.0], 4: [27, 5779, 12.5], 5: [29, 10264, 15.0] },
	P.LEG: { 3: [38, 5700, 10.0], 4: [42, 12447, 12.5], 5: [46, 22108, 15.0] },
	P.MINI_THRUSTER: { 1: [11, 164, 5.0], 2: [13, 514, 7.5], 3: [15, 1356, 10.0], 4: [17, 2964, 12.5] },
	P.THRUSTER: { 5: [19, 5264, 15.0] },
	P.LASER: { 1: [12, 575, 5.0], 2: [16, 1801, 7.5], 3: [20, 4747, 10.0], 4: [24, 10373, 12.5], 5: [28, 18423, 15.0] },
	P.PLASMA: { 1: [16, 575, 5.0], 2: [20, 1801, 7.5], 3: [24, 4747, 10.0], 4: [28, 10373, 12.5], 5: [32, 18423, 15.0] },
	P.RAIL: { 2: [20, 1801, 7.5], 3: [24, 4747, 10.0], 4: [28, 10373, 12.5], 5: [32, 18423, 15.0] },
	P.NANO: { 3: [20, 4747, 10.0], 4: [24, 10373, 12.5], 5: [28, 18423, 15.0] },
	P.TESLA: { 4: [20, 4060, 12.5], 5: [24, 7211, 15.0] },
	P.PLATE: { 1: [24, 1671, 9.0], 2: [32, 4641, 14.0], 3: [40, 10268, 30.0], 4: [48, 18160, 42.0], 5: [56, 25446, 83.0] },
}
enum { ITS_CPU, ITS_HEALTH, ITS_KG }
## Blocks that are a part of their own, but the same shape as another. What's on a robot goes by that shape (RCGrid.Block.type), and what players have by the part.
const LIKE := { P.LIGHT: P.CUBE, P.LIGHT_WEDGE: P.WEDGE, P.LIGHT_CORNER: P.CORNER, P.LIGHT_INNER: P.INNER_CORNER }
## The pilot seat's our own: it takes about three shots from an SMG of its robot's tier, as it can't be covered up as well as theirs could.
const SEAT := 2.8
const SEAT_KG := 28.0
## How much harder each tier of gun hits than the first there is of it. What the first does is in RCTuning, all of it as it was then. It's for each
## shot, but for healers, which go by what they heal in a second. What they do to enemies is HARMS.
const HARDER := {
	P.LASER: { 1: 1.0, 2: 3.218, 3: 7.726, 4: 14.389, 5: 20.902 }, # 234, 753, 1808, 3367 and 4891
	P.PLASMA: { 1: 1.0, 2: 2.845, 3: 6.830, 4: 12.721, 5: 20.328 }, # 847, 2410, 5785, 10775 and 17218
	P.RAIL: { 2: 1.0, 3: 2.400, 4: 4.470, 5: 6.493 }, # 4258, 10218, 19033 and 27647
	P.NANO: { 3: 1.0, 4: 1.863, 5: 3.383 }, # 1226, 2284 and 4147
	P.TESLA: { 4: 1.0, 5: 1.640 }, # 28910 and 47400
}
const HARMS := { 3: 1.0, 4: 1.862, 5: 2.705 } # 1808, 3367 and 4891, as an SMG's shot
## What's round where a plasma shell strikes takes as much of a block's health in every tier. The one it strikes takes all of HARDER, and what's left goes on.
const SPLASH := { 1: 1.0, 2: 2.134, 3: 3.826, 4: 5.698, 5: 6.886 }
const PUSHES := { 1: 1.0, 2: 1.941, 3: 2.882, 4: 3.824, 5: 1.715 } # how hard thrusters push, next to tier 1's. Tier 5's big one starts from more (RCModels.THRUSTERS)
## How many shots a second six SMGs of each tier fire between them. Theirs all fired 9.3, but ours start quick and light and get slower and heavier.
## RCTuning.laser_refire is for a tier 5 one, the slowest.
const RATE: Array[float] = [10.0, 9.4, 8.8, 8.3, 7.8]
const SHAKIER := 1.33 # and each shot shakes the view this many times as much. Tier 5's is RCWeapons.LASER_SHAKE
## Each tier has its colour: grey for blocks and near white in menus, then cyan, pink, red and charcoal. PAINT is what blocks and rods of it are painted, linear, and COLOURS is
## what menus say it in, which is lighter for charcoal, to be read on their dark plates.
const PAINT: Array[Color] = [Color(0.20, 0.21, 0.225), Color(0.04, 0.55, 0.78), Color(0.90, 0.24, 0.49), Color(0.58, 0.02, 0.015), Color(0.052, 0.055, 0.062)]
const LIGHT_PAINT := Color(0.75, 0.75, 0.78) # light chassis blocks, which are no tier's
const COLOURS: Array[Color] = [Color(0.86, 0.89, 0.92), Color(0.25, 0.82, 0.95), Color(1.0, 0.50, 0.74), Color(0.95, 0.25, 0.22), Color(0.50, 0.55, 0.62)]

## The first tier there is of a part, if it isn't tier 1. It's unlocked after the same tier of the part before it (RCStash.TREE).
const STARTS := { RCGrid.Part.ROD_3: 2, RCGrid.Part.ROD_ELBOW: 3, RCGrid.Part.ROD_4: 4, RCGrid.Part.LEG: 3, RCGrid.Part.RAIL: 2, RCGrid.Part.NANO: 3, RCGrid.Part.TESLA: 4, RCGrid.Part.THRUSTER: 5 }
## And the last, if it isn't tier 5.
const ENDS := { RCGrid.Part.PILOT: 1, P.LIGHT: 1, P.LIGHT_WEDGE: 1, P.LIGHT_CORNER: 1, P.LIGHT_INNER: 1, RCGrid.Part.MINI_THRUSTER: 4 }
## A part whose tiers carry on as another part's, as they're not the same shape. To the player they're one part.
const NEXT := { RCGrid.Part.MINI_THRUSTER: RCGrid.Part.THRUSTER }

## Kind -> whatever that tier of that part has of its own:
##   health, cpu, mass, tech, bolts: numbers, as in BOOK and RCStash, and rank, in tenths
##   strength, thrust: how many times what's in RCTuning
##   splash: the same for the rest of a plasma shell's blast, past the part it strikes
##   pieces: its models, as in RCModels.PIECES (they need loading there too), and gun or thruster: what goes with them, as in
##     RCModels.WEAPONS and RCModels.THRUSTERS
##   wheel: how big it is and where its suspension hinges, as in RCWheelSize
##   room: the space it takes up if that's different, as an Array of AABBs in cells, from its own cell and before it's turned.
##   tall: how many cells high a gun really is, for being hit and bumping into things, if it isn't 2. It still needs the room of one that is.
##   reach: how much room its gun needs to swing, if that isn't what's in RCGrid.WEAPON_REACH, and ring: the same for WEAPON_RING
##   cells: how many a thruster takes up, forward, across and up, as in RCGrid.THRUSTERS
##   pad: how many blocks across a hoverblade is, if it isn't 3, pivot: the middle of its disc, as RCModels.HOVER_PIVOT, and pieces: what
##     stays still, then its rotors, each turning the other way to the last
##   blade: a tesla blade's arcs, as in RCModels.ARCS, how many metres shorter its arms are, and its cells, as in RCGrid.TESLA_ROOM
## Settle a tier's room before anyone builds with it: parts of saved robots that no longer fit are dropped.
static var OWN := {
	RCGrid.Part.WHEEL: { pieces = ["Wheel1Tyre", "Wheel1Suspension"], # the small one, on one arm (tools/make_wheels.py, as all but tier 4's are)
		wheel = { name = "Wheel1", radius = 0.485, tread = 0.25, wide = 0.317, layers = 3, face = 0.82, knuckle = 0.330, joint = 0.120, low = 0.130, single = true } },
	RCGrid.Part.WHEEL + STEP: { pieces = ["Wheel2Tyre", "Wheel2Suspension"], # as small, but wider, and on two
		wheel = { name = "Wheel2", radius = 0.490, tread = 0.30, wide = 0.381, layers = 3, face = 0.885, knuckle = 0.375, joint = 0.155, low = 0.160 } },
	RCGrid.Part.WHEEL + STEP * 2: { pieces = ["Wheel3Tyre", "Wheel3Suspension"], # as tall as tier 4's WH-04, but slimmer
		wheel = { name = "Wheel3", tread = 0.34, wide = 0.436, layers = 3, face = 1.04, knuckle = 0.555, joint = 0.200 } },
	RCGrid.Part.WHEEL + STEP * 4: { pieces = ["Wheel5Tyre", "Wheel5Suspension"], # as big as the WH-04, with fangs
		wheel = { name = "Wheel5", tread = 0.46, wide = 0.592 } },
	RCGrid.Part.LASER: { pieces = ["Smg1Base", "Smg1Turret", "Smg1Mount"], tall = 1.35, reach = 0.9, # the SG-01, a small one (tools/make_smg1.py)
		gun = { hinge = Vector3(0, 0.408, -0.123), muzzle = Vector3(0.087, 0.132, 0.56), twin = true, base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.LASER + STEP: { pieces = ["Smg2Base", "Smg2Turret", "Smg2Mount"], tall = 1.42, reach = 1.2, # the SG-02, halfway from that to the SG-03 (tools/make_smg2.py)
		gun = { hinge = Vector3(0, 0.400, -0.1175), muzzle = Vector3(0.0972, 0.145, 0.751), twin = true, base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.LASER + STEP * 2: { pieces = ["Smg3Base", "Smg3Turret", "Smg3Mount"], tall = 1.5, reach = 1.55, # the SG-03, halfway from the SG-01 to the SG-12 (tools/make_smg3.py)
		gun = { hinge = Vector3(0, 0.392, -0.112), muzzle = Vector3(0.108, 0.158, 0.942), twin = true, base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.LASER + STEP * 4: { pieces = ["PlasmaBase", "Smg5Turret", "PlasmaMount"] }, # the SG-20: tier 4's SG-12 with wide breathers on its sides (tools/make_smg.py)
	RCGrid.Part.HOVER: { pieces = ["Hover1Frame", "Hover1Rotor"], pad = 2, pivot = Vector3(0, 0, 0.070) }, # the HB-01 (tools/make_hovers.py)
	RCGrid.Part.HOVER + STEP: { pieces = ["Hover2Frame", "Hover2Rotor"], pad = 2, pivot = Vector3(0, 0, 0.060) }, # the HB-02
	RCGrid.Part.HOVER + STEP * 2: { pieces = ["Hover3Frame", "Hover3Rotor"], pad = 2, pivot = Vector3(0, 0, 0.046) }, # the HB-03
	RCGrid.Part.HOVER + STEP * 4: { pieces = ["Hover5Frame", "Hover5Rotor", "Hover5Under"] }, # the HB-05: as big as tier 4's HB-04, with two rotors
	RCGrid.Part.LEG + STEP * 2: { pieces = ["Leg3"], # the WL-03 (tools/make_leg.py)
		leg = { name = "Leg3", girth = 1.5, thigh = 1.17, shin = 1.30, foot = 0.4,
			room = { 1: Vector2i(-1, 1), 2: Vector2i(-1, 2), 3: Vector2i(-2, 2), 4: Vector2i(-2, 2), 5: Vector2i(-2, 1) } } },
	RCGrid.Part.LEG + STEP * 4: { pieces = ["Leg5"], # the WL-05, a block bigger than tier 4's, with two struts
		leg = { name = "Leg5", girth = 2.2, thigh = 1.80, shin = 1.84, stand = Vector2(35, 16), apart = 0.115, foot = 0.67,
			room = { 1: Vector2i(-1, 1), 2: Vector2i(-1, 2), 3: Vector2i(-1, 3), 4: Vector2i(-3, 3), 5: Vector2i(-3, 3), 6: Vector2i(-3, 1), 7: Vector2i(-3, 1) } } },
	RCGrid.Part.PLASMA: { pieces = ["Smg1Base", "Plasma1Turret", "Smg1Mount"], tall = 1.4, reach = 0.9, # the PC-01, on its tier's SMG's stand as they all are (tools/make_plasmas.py)
		gun = { hinge = Vector3(0, 0.408, -0.123), muzzle = Vector3(0, 0.141, 0.516), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.PLASMA + STEP: { pieces = ["Smg2Base", "Plasma2Turret", "Smg2Mount"], tall = 1.5, reach = 1.2, # the PC-02
		gun = { hinge = Vector3(0, 0.400, -0.1175), muzzle = Vector3(0, 0.166, 0.684), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.PLASMA + STEP * 2: { pieces = ["Smg3Base", "Plasma3Turret", "Smg3Mount"], tall = 1.6, reach = 1.55, # the PC-03
		gun = { hinge = Vector3(0, 0.392, -0.112), muzzle = Vector3(0, 0.191, 0.85), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.PLASMA + STEP * 4: { pieces = ["PlasmaBase", "Plasma5Turret", "PlasmaMount"] }, # the PC-12: tier 4's PC-08 with a glowing cell strapped to each side (tools/make_plasma.py)
	RCGrid.Part.RAIL + STEP: { pieces = ["Smg2Base", "Rail2Turret", "Smg2Mount"], tall = 1.45, reach = 2.6, # the RG-02, on its tier's SMG's stand (tools/make_rails.py)
		gun = { hinge = Vector3(0, 0.400, -0.1175), muzzle = Vector3(0, 0.166, 1.344), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.RAIL + STEP * 2: { pieces = ["Smg3Base", "Rail3Turret", "Smg3Mount"], tall = 1.6, reach = 3.2, # the RG-03
		gun = { hinge = Vector3(0, 0.392, -0.112), muzzle = Vector3(0, 0.191, 1.640), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 } },
	RCGrid.Part.RAIL + STEP * 4: { pieces = ["PlasmaBase", "Rail5Turret", "PlasmaMount"] }, # the RG-20: tier 4's RG-16 with a second row of capacitors (tools/make_rail.py)
	RCGrid.Part.NANO + STEP * 2: { pieces = ["Smg3Base", "Nano3Turret", "Smg3Mount"], tall = 1.6, reach = 1.65, ring = 1.9, # the NH-03, with two vanes and two canisters (tools/make_nano.py)
		gun = { hinge = Vector3(0, 0.392, -0.112), muzzle = Vector3(0, 0.157, 0.823), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 0.85, body = "Nano3Body", fan = "Nano3Fan", size = 0.85 } },
	RCGrid.Part.NANO + STEP * 3: { pieces = ["PlasmaBase", "Nano4Turret", "PlasmaMount"], reach = 2.05, ring = 2.35, # the NH-04: tier 5's NH-05 without its feeds
		gun = { hinge = Vector3(0, 0.375, -0.10), muzzle = Vector3(0, 0.174, 1.034), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 0.85, body = "Nano4Body", fan = "Nano4Fan", size = 0.94 } },
	RCGrid.Part.TESLA + STEP * 3: { pieces = ["Tesla4Blade", "Tesla4Arcs"], # the TB-16: tier 5's TB-20 with two arcs, not three, on shorter arms (tools/make_tesla.py)
		blade = { less = 0.56, arcs = [Vector3(1.142, 1.376, 0.054), Vector3(1.496, 1.908, 0.080)], room = [1, 3, 4, 4, 3] } },
	RCGrid.Part.PLATE: { pieces = ["Plate1"] }, # the EP-01, a squat one (tools/make_plates.py). Their shapes are in RCElectroplate
	RCGrid.Part.PLATE + STEP: { pieces = ["Plate2"] }, # the EP-02, a curl
	RCGrid.Part.PLATE + STEP * 2: { pieces = ["Plate3"] }, # the EP-03, an elbow
	RCGrid.Part.PLATE + STEP * 3: { pieces = ["Plate4"] }, # the EP-04, a taper
	RCGrid.Part.PLATE + STEP * 4: { pieces = ["Plate5"] }, # the EP-05, a spike
	RCGrid.Part.MINI_THRUSTER: { pieces = ["Thruster1"], cells = Vector3i(2, 1, 1), # the VT-01 (tools/make_thrusters.py). They push as hard as the T4 one, but for their tier
		thruster = { nozzle = Vector3(0.000, -0.039, -0.450), hinge = Vector2(0.162, 0.457), flame = Vector3(0.360, 0.360, 0.420), power = 0.36, size = 0.5, model = "Thruster1Nozzle", fin = "Thruster1Fin",
			solid = [AABB(Vector3(-0.170, -0.180, -0.445), Vector3(0.340, 0.200, 0.620)), AABB(Vector3(-0.090, 0.020, -0.445), Vector3(0.180, 0.125, 0.580)),
				AABB(Vector3(-0.140, -0.180, -0.605), Vector3(0.280, 0.290, 0.160)), AABB(Vector3(-0.24, -0.25, -0.24), Vector3(0.48, 0.12, 0.48))] } },
	RCGrid.Part.MINI_THRUSTER + STEP: { pieces = ["Thruster2"], cells = Vector3i(3, 3, 2), # the VT-02
		thruster = { nozzle = Vector3(0.000, 0.046, -0.385), hinge = Vector2(0.226, 0.395), flame = Vector3(0.504, 0.504, 0.500), power = 0.36, size = 0.55, model = "Thruster2Nozzle", fin = "Thruster2Fin",
			solid = [AABB(Vector3(-0.238, -0.152, -0.378), Vector3(0.476, 0.280, 0.868)), AABB(Vector3(-0.126, 0.128, -0.378), Vector3(0.252, 0.175, 0.812)),
				AABB(Vector3(-0.196, -0.152, -0.602), Vector3(0.392, 0.406, 0.224)), AABB(Vector3(-0.24, -0.25, -0.24), Vector3(0.48, 0.12, 0.48))] } },
	RCGrid.Part.MINI_THRUSTER + STEP * 2: { pieces = ["Thruster3"], cells = Vector3i(4, 3, 2), # the VT-03
		thruster = { nozzle = Vector3(0.000, 0.122, -0.484), hinge = Vector2(0.285, 0.497), flame = Vector3(0.634, 0.634, 0.620), power = 0.36, size = 0.65, model = "Thruster3Nozzle", fin = "Thruster3Fin",
			solid = [AABB(Vector3(-0.299, -0.127, -0.475), Vector3(0.598, 0.352, 1.091)), AABB(Vector3(-0.158, 0.225, -0.475), Vector3(0.317, 0.220, 1.021)),
				AABB(Vector3(-0.246, -0.127, -0.757), Vector3(0.493, 0.510, 0.282)), AABB(Vector3(-0.24, -0.25, -0.24), Vector3(0.48, 0.12, 0.48))] } },
}

static func kind(part: int, tier: int) -> int:
	return part + STEP * (tier - 1)

static func part_of(of_kind: int) -> int:
	return of_kind % STEP

## The part it's the same shape as, which for nearly all of them is itself.
static func body(of_kind: int) -> int:
	return LIKE.get(part_of(of_kind), part_of(of_kind))

static func is_light(of_kind: int) -> bool:
	return LIKE.has(part_of(of_kind))

## What blocks and rods of that kind are painted, linear.
static func paint(of_kind: int) -> Color:
	return LIGHT_PAINT if is_light(of_kind) else PAINT[tier_of(of_kind) - 1]

static func tier_of(of_kind: int) -> int:
	@warning_ignore("integer_division")
	return of_kind / STEP + 1

static func is_kind(number: int) -> bool:
	return number >= 0 and tier_of(number) <= COUNT and RCGrid.NAMES.has(part_of(number))

## The first kind there is of a part.
static func first(part: int) -> int:
	return kind(part, STARTS.get(part, 1))

static func last(part: int) -> int:
	return kind(part, ENDS.get(part, COUNT))

## The part that has the first tiers of the ones this is one of. See NEXT.
static func head(part: int) -> int:
	for before: int in NEXT:
		if NEXT[before] == part:
			return before
	return part

## That tier of a part, whichever part it's really one of, or -1 if there isn't one.
static func at(part: int, tier: int) -> int:
	var one := head(part)
	while one >= 0:
		if exists(kind(one, tier)):
			return kind(one, tier)
		one = NEXT.get(one, -1)
	return -1

## Whether there's that tier of that part.
static func exists(of_kind: int) -> bool:
	return is_kind(of_kind) and of_kind >= first(part_of(of_kind)) and of_kind <= last(part_of(of_kind))

## A saved kind as it is now, or -1 if it isn't one. A tier there isn't of it becomes the nearest there is, so nothing goes missing.
static func settled(number: int) -> int:
	return clampi(number, first(part_of(number)), last(part_of(number))) if is_kind(number) else -1

static func own(of_kind: int, what: String, otherwise: Variant) -> Variant:
	return OWN[of_kind].get(what, otherwise) if OWN.has(of_kind) else otherwise

static func named(of_kind: int) -> String:
	if first(part_of(of_kind)) == last(part_of(of_kind)) and not part_of(of_kind) in NEXT.values(): # there's only the one
		return RCGrid.NAMES[part_of(of_kind)]
	return "%s T%d" % [RCGrid.NAMES[part_of(of_kind)], tier_of(of_kind)]

static func colour(tier: int) -> Color:
	return COLOURS[tier - 1]

# --- A whole robot's ---

## Each part adds to its robot's robo ranking, and how much that comes to says which tier the robot is. As in Robocraft, it's a part's CPU times
## what one block of its tier is: these, in tenths. Light chassis is worth next to nothing.
const RANKS: Array[int] = [27, 197, 1435, 10460, 76256]
const LIGHT_RANK := 5
const RANK_STEP := 7 # about how many times as much each is as the last
## The ranking a robot needs to be tier 2, 3 and so on. A robot of only one tier's parts gets into the next tier once it's using about 1100 CPU, or sooner with some better
## parts on it, but never past that.
const MARKS: Array[int] = [3000, 22000, 160000, 1200000]

## In tenths, like everything about ranking but MARKS.
static func rank(of_kind: int) -> int:
	return own(of_kind, "rank", cpu(of_kind) * (LIGHT_RANK if is_light(of_kind) else RANKS[tier_of(of_kind) - 1]))

## Which tier of robot that ranking makes.
static func of_rank(ranking: int) -> int:
	var tier := 1
	while tier < COUNT and ranking >= MARKS[tier - 1] * 10:
		tier += 1
	return tier

## A part's: "12" or "0.3".
static func says_rank(ranking: int) -> String:
	@warning_ignore("integer_division")
	return RCCoin.spaced(ranking / 10) + (".%d" % (ranking % 10) if ranking % 10 else "")

## A robot's, and what the next tier takes: "64 / 150". There's nothing after the last. Tier is the one to say it for, if it isn't the robot's own.
static func says_far(ranking: int, tier := of_rank(ranking)) -> String:
	@warning_ignore("integer_division")
	var whole := RCCoin.spaced(ranking / 10)
	return whole if tier == COUNT else "%s / %s" % [whole, RCCoin.spaced(MARKS[tier - 1])]

# --- What each is like ---

static func health(of_kind: int) -> float:
	return own(of_kind, "health", float(BOOK[part_of(of_kind)][tier_of(of_kind)][ITS_HEALTH]) if part_of(of_kind) != P.PILOT else SEAT * RCTuning.LASER * HARDER[P.LASER][tier_of(of_kind)])

## The pilot seat's, in a robot of that ranking. There's only one tier of seat, so it's as strong as the robot's tier, or it'd be the weak spot
## of every good one.
static func seat_health(ranking: int) -> float:
	return health(kind(P.PILOT, of_rank(ranking)))

static func cpu(of_kind: int) -> int:
	return own(of_kind, "cpu", BOOK[part_of(of_kind)][tier_of(of_kind)][ITS_CPU] if part_of(of_kind) != P.PILOT else 0)

static func mass(of_kind: int) -> float:
	return own(of_kind, "mass", BOOK[part_of(of_kind)][tier_of(of_kind)][ITS_KG] if part_of(of_kind) != P.PILOT else SEAT_KG)

## How many times the damage in RCTuning it does, or healing. An SMG's is for each shot.
static func strength(of_kind: int) -> float:
	return own(of_kind, "strength", HARDER[part_of(of_kind)][tier_of(of_kind)])

## How many times the splash in RCTuning a plasma shell's blast does.
static func splash(of_kind: int) -> float:
	return own(of_kind, "splash", SPLASH[tier_of(of_kind)])

## The same for what a nano healer does to enemies.
static func harm(of_kind: int) -> float:
	return HARMS[tier_of(of_kind)]

## How long an SMG takes between shots, next to a tier 5 one. 1 for everything else.
static func pace(of_kind: int) -> float:
	return RATE[-1] / RATE[tier_of(of_kind) - 1] if part_of(of_kind) == RCGrid.Part.LASER else 1.0

## How much each of an SMG's shots shakes the view, next to a tier 5 one's.
static func shake(of_kind: int) -> float:
	return pow(SHAKIER, tier_of(of_kind) - COUNT)

static func thrust(of_kind: int) -> float:
	return own(of_kind, "thrust", PUSHES[tier_of(of_kind)])

## Next to the big thruster's at tier 1.
static func push(of_kind: int) -> float:
	return thrust(of_kind) * own(of_kind, "thruster", RCModels.THRUSTERS[part_of(of_kind)]).power

static func pieces(of_kind: int) -> Array:
	return own(of_kind, "pieces", RCModels.PIECES[body(of_kind)])

static func gun(of_kind: int) -> Dictionary:
	return own(of_kind, "gun", RCModels.WEAPONS[part_of(of_kind)])

## A tesla blade's arcs, how much shorter its arms are than tier 5's, and its cells.
static func blade(of_kind: int) -> Dictionary:
	return own(of_kind, "blade", { less = 0.0, arcs = RCModels.ARCS, room = RCGrid.TESLA_ROOM })

## The first kind that's the same shape as this one, so what's worked out from that needn't be done again for each tier.
static func shape(of_kind: int) -> int:
	if is_light(of_kind):
		return body(of_kind)
	if _has_shape(of_kind):
		return of_kind
	for tier in range(1, COUNT + 1):
		if not _has_shape(kind(part_of(of_kind), tier)):
			return kind(part_of(of_kind), tier)
	return of_kind

static func _has_shape(of_kind: int) -> bool:
	return OWN.has(of_kind) and (OWN[of_kind].has("pieces") or OWN[of_kind].has("gun") or OWN[of_kind].has("room") or OWN[of_kind].has("tall") or OWN[of_kind].has("reach"))

static func tall(of_kind: int) -> float:
	return own(of_kind, "tall", 2.0)

## How many cells a thruster takes up: forward, across and up.
static func cells(of_kind: int) -> Vector3i:
	return own(of_kind, "cells", RCGrid.THRUSTERS[part_of(of_kind)])

## How many blocks across a hoverblade is, each way.
static func pad(of_kind: int) -> int:
	return own(of_kind, "pad", 3)

## How big a ball a gun sweeps, in cells.
static func reach(of_kind: int) -> float:
	return own(of_kind, "reach", RCGrid.WEAPON_REACH[part_of(of_kind)])

## The room it takes up, if it isn't the same as the part's other tiers. Or [].
static func room(of_kind: int) -> Array:
	return own(of_kind, "room", [])

## How it's better than the first tier there is of it, in words. "" for that one.
static func better(of_kind: int) -> String:
	var part := part_of(of_kind)
	var from := first(head(part))
	if of_kind == from:
		return ""
	var says := PackedStringArray(["+%d%% health" % roundi((health(of_kind) / health(from) - 1.0) * 100)])
	if part == RCGrid.Part.LASER:
		says.append("+%d%% damage a shot, but %d%% fewer shots" % [roundi((strength(of_kind) / strength(from) - 1.0) * 100), roundi((1.0 - pace(from) / pace(of_kind)) * 100)])
	elif RCGrid.is_weapon(part):
		says.append("+%d%% %s" % [roundi((strength(of_kind) / strength(from) - 1.0) * 100), "healing" if part == RCGrid.Part.NANO else "damage"])
	elif RCGrid.is_thruster(part):
		says.append("+%d%% thrust" % roundi((push(of_kind) / push(from) - 1.0) * 100))
	return "Next to T%d: %s. " % [tier_of(from), " and ".join(says)]
