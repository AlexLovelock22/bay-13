class_name RCStash
extends RefCounted
## What a player has: tech points of each tier, and bolts, the blueprints they've unlocked with the first (build/blueprints.gd), each with points of its own tier, and how many of
## each part they've printed with the second (build/forge.gd). A robot can have as many of a part on it as they own; the same ones
## do for every robot in the garage, as only one goes out at a time. Plain blocks never run out.
## Everything here goes by kind: a part and its tier (build/tiers.gd). TREE is each part's first tier. Each tier after that comes after the last.
## It's kept in the player's folder, and nothing checks it (see build/player.gd).

const Part = RCGrid.Part
enum { MADE, KNOWN, OPEN, SHUT } ## They have some; they have its blueprint but none; its blueprint could be unlocked; something else comes first.
## Part -> what it comes after, what its blueprint costs in tech points, what each one costs in bolts, and how many everyone starts with.
const TREE := {
	Part.PILOT: [-1, 0, 0, 0],
	Part.CUBE: [Part.PILOT, 0, 0, 0], Part.WEDGE: [Part.CUBE, 0, 0, 0], Part.CORNER: [Part.WEDGE, 0, 0, 0], Part.INNER_CORNER: [Part.WEDGE, 0, 0, 0],
	Part.ROD_2: [Part.CUBE, 4, 20, 0], Part.ROD_3: [Part.ROD_2, 6, 30, 0], Part.ROD_4: [Part.ROD_3, 8, 40, 0], Part.ROD_ELBOW: [Part.ROD_2, 8, 50, 0],
	Part.WHEEL: [Part.PILOT, 0, 120, 4], Part.LEG: [Part.WHEEL, 20, 420, 0],
	Part.HOVER: [Part.PILOT, 0, 160, 4], Part.MINI_THRUSTER: [Part.HOVER, 12, 180, 0], Part.THRUSTER: [Part.MINI_THRUSTER, 18, 380, 0],
	Part.LASER: [Part.PILOT, 0, 220, 2], Part.PLASMA: [Part.LASER, 16, 380, 0], Part.RAIL: [Part.PLASMA, 24, 520, 0],
	Part.NANO: [Part.LASER, 16, 360, 0],
	Part.TESLA: [Part.LASER, 16, 400, 0],
}
## The other tiers' blueprints cost this many times tier 1's, or times FIRST where that's free, and so do the parts themselves.
const TECH_STEPS: Array[float] = [0.0, 1.0, 2.0, 3.0, 5.0]
const BOLT_STEPS: Array[float] = [1.0, 1.5, 2.5, 4.0, 6.0]
const FIRST := { Part.CUBE: 8, Part.WEDGE: 4, Part.CORNER: 4, Part.INNER_CORNER: 4, Part.WHEEL: 12, Part.HOVER: 14, Part.LASER: 14 }
const BACK := 0.5 # how much of what a part cost comes back for scrapping it
const MOST := 999
const START_TECH := 60 # tier 1 ones
const START_BOLTS := 3000

static var tech := PackedInt32Array([START_TECH, 0, 0, 0, 0]) # tech points, tier 1's first
static var bolts := START_BOLTS
static var version := 0 # goes up whenever any of it changes, for anything that shows it
static var _known := {} # kinds
static var _own := {} # kind -> how many
static var _needs := {}
static var _loaded := false

static func after(kind: int) -> int:
	var part := RCTiers.part_of(kind)
	if kind > RCTiers.first(part):
		return kind - RCTiers.STEP
	return RCTiers.settled(RCTiers.kind(TREE[part][0], RCTiers.tier_of(kind))) if TREE[part][0] >= 0 else -1

static func tech_cost(kind: int) -> int:
	var part := RCTiers.part_of(kind)
	if kind == part:
		return TREE[part][1]
	return RCTiers.own(kind, "tech", roundi(FIRST.get(part, TREE[part][1]) * TECH_STEPS[RCTiers.tier_of(kind) - 1]))

## How many tech points they have of that tier.
static func points(tier: int) -> int:
	load_it()
	return tech[tier - 1]

## Whether they've enough of its tier's to unlock it.
static func can_pay(kind: int) -> bool:
	return points(RCTiers.tier_of(kind)) >= tech_cost(kind)

static func bolt_cost(kind: int) -> int:
	return RCTiers.own(kind, "bolts", roundi(TREE[RCTiers.part_of(kind)][2] * BOLT_STEPS[RCTiers.tier_of(kind) - 1]))

## The plain blocks and the pilot seat: there's no end to them, once that tier's blueprint is unlocked.
static func is_endless(kind: int) -> bool:
	return bolt_cost(kind) == 0

static func is_known(part: int) -> bool:
	load_it()
	return RCTiers.exists(part) and (tech_cost(part) == 0 or _known.has(part))

## How many they own.
static func many(part: int) -> int:
	load_it()
	return int(_own.get(part, 0)) if not is_endless(part) else MOST if is_known(part) else 0

static func state(part: int) -> int:
	if is_known(part):
		return MADE if many(part) > 0 else KNOWN
	return OPEN if RCTiers.exists(part) and is_known(after(part)) else SHUT

## The highest tier of a part whose blueprint they have, as a kind, or -1.
static func best(part: int) -> int:
	for tier in range(RCTiers.COUNT, 0, -1):
		if is_known(RCTiers.at(part, tier)):
			return RCTiers.at(part, tier)
	return -1

static func learn(part: int) -> bool:
	if not state(part) in [OPEN] or not can_pay(part):
		return false
	tech[RCTiers.tier_of(part) - 1] -= tech_cost(part)
	_known[part] = true
	_save()
	return true

static func buy(part: int, count: int) -> bool:
	if count < 1 or is_endless(part) or not is_known(part) or bolts < bolt_cost(part) * count or many(part) + count > MOST:
		return false
	bolts -= bolt_cost(part) * count
	_own[part] = many(part) + count
	_save()
	return true

## What comes back for scrapping some.
static func worth(part: int, count := 1) -> int:
	return int(bolt_cost(part) * BACK) * count

## How many no robot in the garage needs. See count_needs().
static func spare(part: int) -> int:
	return 0 if is_endless(part) else maxi(many(part) - int(_needs.get(part, 0)), 0)

static func scrap(part: int, count: int) -> bool:
	if count < 1 or count > spare(part):
		return false
	_own[part] = many(part) - count
	bolts += worth(part, count)
	_save()
	return true

## Looks through the garage for the most of each part there is on any one robot.
static func count_needs() -> void:
	_needs = {}
	for key: String in RCGarage.keys():
		var here := {}
		for row: Variant in RCGarage.parts_of(key):
			if row is Array and row.size() == 6:
				var kind := RCTiers.settled(int(row[3]))
				here[kind] = here.get(kind, 0) + 1
		for part: int in here:
			_needs[part] = maxi(_needs.get(part, 0), here[part])

static func how_many() -> int:
	return TREE.keys().map(RCTiers.first).filter(is_known).size()

## Tech points are so many of each tier, tier 1's first.
static func give(more_tech: PackedInt32Array, more_bolts: int) -> void:
	load_it()
	for i in mini(more_tech.size(), tech.size()):
		tech[i] += more_tech[i]
	bolts += more_bolts
	_save()

## Back to what everyone starts with.
static func start_over() -> void:
	tech = PackedInt32Array([START_TECH, 0, 0, 0, 0])
	bolts = START_BOLTS
	_known.clear()
	_loaded = true
	_first_parts()
	_save()

## Somebody else is playing: it'll look in their folder when it's next asked.
static func forget() -> void:
	tech = PackedInt32Array([START_TECH, 0, 0, 0, 0])
	bolts = START_BOLTS
	_known.clear()
	_own.clear()
	_needs.clear()
	_loaded = false
	version += 1

## What everyone starts with, and enough for every robot they'd already built.
static func _first_parts() -> void:
	_own.clear()
	count_needs()
	for part: int in TREE:
		if not is_endless(part) and RCTiers.exists(part):
			_own[part] = maxi(TREE[part][3], _needs.get(part, 0))
	for kind: int in _needs:
		if RCTiers.is_kind(kind) and not is_endless(kind):
			_own[kind] = maxi(_own.get(kind, 0), _needs[kind])

static func _file() -> String:
	return RCPlayer.folder() + "stash.json"

static func load_it() -> void:
	if _loaded:
		return
	_loaded = true
	version += 1
	if not FileAccess.file_exists(_file()):
		_first_parts()
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file()))
	if not data is Dictionary:
		push_warning("Couldn't read what you've unlocked")
		_first_parts()
		return
	if data.get("points") is Array:
		for i in tech.size():
			tech[i] = maxi(int(data.points[i]), 0) if i < data.points.size() else 0
	else: # from before they had tiers
		tech = PackedInt32Array([maxi(int(data.get("tech", START_TECH)), 0), 0, 0, 0, 0])
	bolts = maxi(int(data.get("bolts", START_BOLTS)), 0)
	for part: Variant in data.get("known", []):
		if RCTiers.is_kind(int(part)):
			_known[RCTiers.settled(int(part))] = true
	if data.get("own") is Dictionary:
		for part: String in data.own:
			if RCTiers.is_kind(int(part)):
				var kind := RCTiers.settled(int(part))
				_own[kind] = clampi(_own.get(kind, 0) + int(data.own[part]), 0, MOST)
	else: # from when a part was only made once
		_first_parts()
		for part: Variant in data.get("made", []):
			if TREE.has(int(part)):
				_own[RCTiers.settled(int(part))] = maxi(_own.get(RCTiers.settled(int(part)), 0), 6)

## The file is only replaced once the new one is safely written.
static func _save() -> void:
	version += 1
	DirAccess.make_dir_recursive_absolute(RCPlayer.folder())
	var file := FileAccess.open(_file() + ".new", FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify({ version = 3, points = Array(tech), bolts = bolts, known = _known.keys(), own = _own })):
		push_warning("Couldn't save what you've unlocked: %s" % error_string(FileAccess.get_open_error()))
		return
	file.close()
	DirAccess.rename_absolute(_file() + ".new", _file())
