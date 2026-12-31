class_name RCTiers
## Every part comes in five tiers, or fewer (STARTS and ENDS). A part and its tier together are its kind, in one number: the part (RCGrid.Part), and 100 more for
## each tier after the first. So a tier 1 part's kind is just its number, and robots saved before there were tiers are tier 1.
##
## What a tier does better is worked out here. Anything else about it is the same as the part's, unless it's given its own in OWN.

const COUNT := 5
const STEP := 100
const STRONGER := 1.5 # each tier has this many times the last one's health, and its damage or healing
const FASTER := 1.1 # and thrusters push this many times as hard
## SMGs go from quick and weak to slower and hard-hitting: each shot does this much more each tier, on top of STRONGER, and so does STEADY parts' health.
const SLOWER := 1.125
## And each tier takes this many times as long between shots as the last. Tier 5 fires at RCTuning.laser_refire, the slowest. It's less than SLOWER, so
## what they do in a second goes up by about 1.59 a tier. Changing it changes nothing's health, nor how many shots anything takes.
const LASER_PACE := 1.064
## An SMG's shot gains more each tier than health does, so most parts take fewer of them the higher the tier. These gain just as much, so they
## always take the same number from an SMG of their own tier. Up close: an electroplate up to 6 (RCElectroplate.HITS), a hoverblade, a thruster or the pilot seat 3, a wheel or an SMG 4,
## a nano healer or a rail gun 5, a leg or a plasma cannon 6, and a tesla blade 8.
## A cube takes 1.8: what the second shot has left goes on into the parts joined to it.
const STEADY: Array[int] = [RCGrid.Part.PILOT, RCGrid.Part.WHEEL, RCGrid.Part.HOVER, RCGrid.Part.LEG, RCGrid.Part.LASER, RCGrid.Part.NANO, RCGrid.Part.RAIL,
	RCGrid.Part.PLASMA, RCGrid.Part.TESLA, RCGrid.Part.MINI_THRUSTER, RCGrid.Part.THRUSTER, RCGrid.Part.CUBE, RCGrid.Part.WEDGE, RCGrid.Part.CORNER, RCGrid.Part.INNER_CORNER,
	RCGrid.Part.ROD_2, RCGrid.Part.ROD_3, RCGrid.Part.ROD_4, RCGrid.Part.ROD_ELBOW, RCGrid.Part.PLATE]
const SHAKIER := 1.33 # and each shot shakes the view this many times as much. Tier 5's is RCWeapons.LASER_SHAKE
## Each tier has its colour: white, cyan, pink, red and charcoal. PAINT is what blocks and rods of it are painted, linear, and COLOURS is
## what menus say it in, which is lighter for charcoal, to be read on their dark plates.
const PAINT: Array[Color] = [Color(0.75, 0.75, 0.78), Color(0.04, 0.55, 0.78), Color(0.90, 0.24, 0.49), Color(0.58, 0.02, 0.015), Color(0.052, 0.055, 0.062)]
const COLOURS: Array[Color] = [Color(0.86, 0.89, 0.92), Color(0.25, 0.82, 0.95), Color(1.0, 0.50, 0.74), Color(0.95, 0.25, 0.22), Color(0.50, 0.55, 0.62)]

## The first tier there is of a part, if it isn't tier 1. It's unlocked after the same tier of the part before it (RCStash.TREE).
const STARTS := { RCGrid.Part.ROD_3: 2, RCGrid.Part.ROD_ELBOW: 3, RCGrid.Part.ROD_4: 4, RCGrid.Part.LEG: 3, RCGrid.Part.RAIL: 2, RCGrid.Part.NANO: 3, RCGrid.Part.TESLA: 4, RCGrid.Part.THRUSTER: 5 }
## And the last, if it isn't tier 5.
const ENDS := { RCGrid.Part.PILOT: 1, RCGrid.Part.MINI_THRUSTER: 4 }
## A part whose tiers carry on as another part's, as they're not the same shape. To the player they're one part.
const NEXT := { RCGrid.Part.MINI_THRUSTER: RCGrid.Part.THRUSTER }

## Kind -> whatever that tier of that part has of its own:
##   health, cpu, mass, tech, bolts: numbers, as in RCGrid and RCStash, and rank, as in RANKS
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
		gun = { hinge = Vector3(0, 0.408, -0.123), muzzle = Vector3(0, 0.141, 0.516), base_turns = true, glow = Color(0.0, 0.50, 0.72), glow_strength = 1.1 },
		strength = 1.08, splash = 1.28 }, # still a little over the 1 of an even step: a blast that spreads out does less to the thin robots there are in tier 1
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

## Each part adds to its robot's robo ranking, and how much that comes to says which tier the robot is. This is what tier 1 parts give,
## in tenths, so that lots of them add up exactly. A gun gives a lot and a cube a little, as there are so many more cubes.
const RANKS := { RCGrid.Part.PILOT: 0, RCGrid.Part.CUBE: 3, RCGrid.Part.WEDGE: 3, RCGrid.Part.CORNER: 3, RCGrid.Part.INNER_CORNER: 3,
	RCGrid.Part.ROD_2: 3, RCGrid.Part.ROD_3: 6, RCGrid.Part.ROD_4: 9, RCGrid.Part.ROD_ELBOW: 9,
	RCGrid.Part.WHEEL: 80, RCGrid.Part.HOVER: 80, RCGrid.Part.LEG: 120, RCGrid.Part.MINI_THRUSTER: 60, RCGrid.Part.THRUSTER: 160,
	RCGrid.Part.LASER: 120, RCGrid.Part.PLASMA: 120, RCGrid.Part.RAIL: 240, RCGrid.Part.NANO: 160, RCGrid.Part.TESLA: 200, RCGrid.Part.PLATE: 60 }
const RANK_STEP := 3 # each tier of a part gives this many times the last one's
## The ranking a robot needs to be tier 2, 3 and so on. Enough tier 1 parts make a tier 2 robot, which is how anyone starts to earn
## tier 2 points, but however many there are they can't make a tier 3 one: the most that fit in RCGrid.MAX_CPU come to about 800. As both
## go up by RANK_STEP, it's the same for the tiers after. Tier 2's is half of tier 3's, not a third, so that a good tier 1 robot stays one till it's about 1200 CPU.
const MARKS: Array[int] = [450, 900, 2700, 8100]

## In tenths, like everything about ranking but MARKS.
static func rank(of_kind: int) -> int:
	return own(of_kind, "rank", RANKS[part_of(of_kind)] * roundi(pow(RANK_STEP, tier_of(of_kind) - 1)))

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
	var more := STRONGER * (SLOWER if part_of(of_kind) in STEADY else 1.0)
	var first_ := RCElectroplate.health(tier_of(of_kind)) if part_of(of_kind) == RCGrid.Part.PLATE else float(RCGrid.HEALTH[part_of(of_kind)])
	return own(of_kind, "health", first_ * pow(more, tier_of(of_kind) - 1))

## The pilot seat's, in a robot of that ranking. There's only one tier of seat, so it's as strong as the robot's tier, or it'd be the weak spot
## of every good one.
static func seat_health(ranking: int) -> float:
	return health(kind(RCGrid.Part.PILOT, of_rank(ranking)))

static func cpu(of_kind: int) -> int:
	return own(of_kind, "cpu", RCGrid.CPU[part_of(of_kind)])

static func mass(of_kind: int) -> float:
	return own(of_kind, "mass", RCGrid.MASS[part_of(of_kind)])

## How many times the damage in RCTuning it does, or healing. An SMG's is for each shot.
static func strength(of_kind: int) -> float:
	var more := pow(STRONGER, tier_of(of_kind) - 1)
	if part_of(of_kind) in [RCGrid.Part.PLASMA, RCGrid.Part.NANO]: # as much as STEADY health does, from the first tier there is
		more *= pow(SLOWER, tier_of(of_kind) - tier_of(first(part_of(of_kind))))
	elif part_of(of_kind) == RCGrid.Part.LASER:
		more *= pow(SLOWER, tier_of(of_kind) - COUNT)
	return own(of_kind, "strength", more)

## How many times the splash in RCTuning a plasma shell's blast does. Its direct hit keeps up with health (strength), so it takes as many of those in
## any tier. This grows about as an SMG's damage a second does, or plasma would gain on them with every tier, as they fire more slowly in each.
static func splash(of_kind: int) -> float:
	return own(of_kind, "splash", pow(STRONGER, tier_of(of_kind) - 1))

## How long an SMG takes between shots, next to a tier 5 one. 1 for everything else.
static func pace(of_kind: int) -> float:
	return pow(LASER_PACE, tier_of(of_kind) - COUNT) if part_of(of_kind) == RCGrid.Part.LASER else 1.0

## How much each of an SMG's shots shakes the view, next to a tier 5 one's.
static func shake(of_kind: int) -> float:
	return pow(SHAKIER, tier_of(of_kind) - COUNT)

static func thrust(of_kind: int) -> float:
	return own(of_kind, "thrust", pow(FASTER, tier_of(of_kind) - 1))

## Next to the big thruster's at tier 1.
static func push(of_kind: int) -> float:
	return thrust(of_kind) * own(of_kind, "thruster", RCModels.THRUSTERS[part_of(of_kind)]).power

static func pieces(of_kind: int) -> Array:
	return own(of_kind, "pieces", RCModels.PIECES[part_of(of_kind)])

static func gun(of_kind: int) -> Dictionary:
	return own(of_kind, "gun", RCModels.WEAPONS[part_of(of_kind)])

## A tesla blade's arcs, how much shorter its arms are than tier 5's, and its cells.
static func blade(of_kind: int) -> Dictionary:
	return own(of_kind, "blade", { less = 0.0, arcs = RCModels.ARCS, room = RCGrid.TESLA_ROOM })

## The first kind that's the same shape as this one, so what's worked out from that needn't be done again for each tier.
static func shape(of_kind: int) -> int:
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
	if part == RCGrid.Part.PLATE: # its health says little, as guns of other tiers do more or less to it (RCElectroplate.toughness)
		return "Takes %d shots from an SMG of its own tier, where T%d takes %d. " % [RCElectroplate.HITS[tier_of(of_kind)] + 1, tier_of(from), RCElectroplate.HITS[tier_of(from)] + 1]
	var says := PackedStringArray(["+%d%% health" % roundi((health(of_kind) / health(from) - 1.0) * 100)])
	if part == RCGrid.Part.LASER:
		says.append("+%d%% damage a shot, but %d%% fewer shots" % [roundi((strength(of_kind) / strength(from) - 1.0) * 100), roundi((1.0 - pace(from) / pace(of_kind)) * 100)])
	elif RCGrid.is_weapon(part):
		says.append("+%d%% %s" % [roundi((strength(of_kind) / strength(from) - 1.0) * 100), "healing" if part == RCGrid.Part.NANO else "damage"])
	elif RCGrid.is_thruster(part):
		says.append("+%d%% thrust" % roundi((push(of_kind) / push(from) - 1.0) * 100))
	return "Next to T%d: %s. " % [tier_of(from), " and ".join(says)]
