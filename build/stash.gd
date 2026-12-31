class_name RCStash
extends RefCounted
## What a player has: tech points of each tier, and bolts, the blueprints they've unlocked with the first (build/blueprints.gd), each with points of its own tier or the one below, and how many of
## each part they've printed with the second (build/forge.gd). A robot can have as many of a part on it as they own; the same ones
## do for every robot in the garage, as only one goes out at a time. Only the pilot seat and light chassis never run out.
## Everything here goes by kind: a part and its tier (build/tiers.gd). TREE is each part's first tier. Each tier after that comes after the last.
## It's kept in the player's folder. For anyone who's signed in the server has the last word: whatever's done here happens at once, and is put in
## pending for build/account.gd to ask the server for. What comes back is what they have, with anything still pending done to it again.
## Nothing checks what anyone else has (see build/player.gd).

const Part = RCGrid.Part
enum { MADE, KNOWN, OPEN, SHUT } ## They have some; they have its blueprint but none; its blueprint could be unlocked; something else comes first.
## Part -> what it comes after, what its blueprint costs in tech points, what each one costs in bolts, and how many everyone starts with: what RCGarage.STARTER needs, but for one wheel,
## which the tutorial has them print and put on (START_BOLTS is enough for that, and 300 over).
const TREE := {
	Part.PILOT: [-1, 0, 0, 0],
	Part.LIGHT: [-1, 0, 0, 0], Part.LIGHT_WEDGE: [-1, 0, 0, 0], Part.LIGHT_CORNER: [-1, 0, 0, 0], Part.LIGHT_INNER: [-1, 0, 0, 0],
	Part.CUBE: [Part.PILOT, 0, 15, 0], Part.WEDGE: [Part.CUBE, 0, 15, 0], Part.CORNER: [Part.WEDGE, 0, 15, 0], Part.INNER_CORNER: [Part.WEDGE, 0, 15, 0], Part.PLATE: [Part.CORNER, 16, 300, 0],
	Part.ROD_2: [Part.CUBE, 4, 20, 0], Part.ROD_3: [Part.ROD_2, 6, 30, 0], Part.ROD_4: [Part.ROD_3, 8, 40, 0], Part.ROD_ELBOW: [Part.ROD_2, 8, 50, 0],
	Part.WHEEL: [Part.PILOT, 0, 120, 7], Part.LEG: [Part.WHEEL, 20, 420, 0],
	Part.HOVER: [Part.PILOT, 0, 160, 0], Part.MINI_THRUSTER: [Part.HOVER, 12, 180, 0], Part.THRUSTER: [Part.MINI_THRUSTER, 18, 380, 0],
	Part.LASER: [Part.PILOT, 0, 220, 6], Part.PLASMA: [Part.LASER, 16, 380, 0], Part.RAIL: [Part.PLASMA, 24, 520, 0],
	Part.NANO: [Part.LASER, 16, 360, 0],
	Part.TESLA: [Part.LASER, 16, 400, 0],
}
## The other tiers' blueprints cost this many times tier 1's, or times FIRST where that's free, and so do the parts themselves. A match pays twice as many points
## each tier (RCPay.TECH_GROWS), so a part's a long way off for someone in the tier below it, and half as far once they're in its own.
const TECH_STEPS: Array[float] = [0.0, 3.0, 8.0, 24.0, 80.0]
const BOLT_STEPS: Array[float] = [1.0, 1.5, 2.5, 4.0, 6.0]
## Blocks and rods go up by more, as a robot's mostly those and they'd be next to nothing otherwise: a good match pays about 460, which is 7 tier 2 cubes.
const BLOCK_STEPS: Array[float] = [1.0, 4.0, 20.0 / 3.0, 32.0 / 3.0, 16.0]
const RODS: Array[int] = [Part.ROD_2, Part.ROD_3, Part.ROD_4, Part.ROD_ELBOW]
const FIRST := { Part.CUBE: 8, Part.WEDGE: 4, Part.CORNER: 4, Part.INNER_CORNER: 4, Part.WHEEL: 12, Part.HOVER: 14, Part.LASER: 14 }
const BLOCKS: Array[int] = [Part.CUBE, Part.WEDGE, Part.CORNER, Part.INNER_CORNER]
const BACK := 0.5 # how much of what a part cost comes back for scrapping it
const MOST := 9999 # of one part: a robot can be over a thousand cubes
const START_TECH := 0 # tier 1 ones
const START_BOLTS := 420
const FIRST_TECH := 4 # what winning the tutorial's fight pays, once: tier 1 points, enough for the cheapest blueprint,
const FIRST_BOLTS := 220 # and an SMG

static var tech := PackedInt32Array([START_TECH, 0, 0, 0, 0]) # tech points, tier 1's first
static var bolts := START_BOLTS
static var taught := false # they've been paid for that
static var climbed := 0 ## How many steps they've made through the levels (build/levels.gd).
static var pending: Array[Dictionary] = [] ## What the server hasn't been heard to do yet, oldest first. Each has a number of its own, so asking twice does it once.
static var version := 0 # goes up whenever any of it changes, for anything that shows it
static var _known := {} # kinds
static var _own := {} # kind -> how many
static var _needs := {} # kind -> the most of it on any one robot
static var _uses := {} # kind -> how many are on each robot that has any
static var _loaded := false
## The tutorial's having them unlock these, though they're free and everyone has them: till they do, they show as if they weren't. It's never saved.
static var sealed := {}
const WITH := { Part.CUBE: [Part.WEDGE, Part.CORNER, Part.INNER_CORNER] } # and what's unlocked along with one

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

## What its blueprint would take of the points of the tier below, and of its own. The ones below go first, as there's less they're any good for.
static func split(kind: int) -> Array[int]:
	var tier := RCTiers.tier_of(kind)
	var below := mini(points(tier - 1), tech_cost(kind)) if tier > 1 else 0
	return [below, tech_cost(kind) - below]

static func can_pay(kind: int) -> bool:
	return points(RCTiers.tier_of(kind)) >= split(kind)[1]

static func bolt_cost(kind: int) -> int:
	var part := RCTiers.part_of(kind)
	var steps := BLOCK_STEPS if part in BLOCKS or part in RODS else BOLT_STEPS
	return RCTiers.own(kind, "bolts", roundi(TREE[part][2] * steps[RCTiers.tier_of(kind) - 1]))

## Only the pilot seat and light chassis: there's no end to those.
static func is_endless(kind: int) -> bool:
	return bolt_cost(kind) == 0

static func is_known(part: int) -> bool:
	load_it()
	return RCTiers.exists(part) and not sealed.has(part) and (tech_cost(part) == 0 or _known.has(part))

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
	if sealed.has(part):
		for one: int in [part] + WITH.get(part, []):
			sealed.erase(one)
		version += 1
		return true
	_do({ what = "unlock", kind = part })
	return true

static func buy(part: int, count: int) -> bool:
	if count < 1 or is_endless(part) or not is_known(part) or bolts < bolt_cost(part) * count or many(part) + count > MOST:
		return false
	_do({ what = "print", kind = part, many = count })
	return true

## What comes back for scrapping some.
static func worth(part: int, count := 1) -> int:
	return int(bolt_cost(part) * BACK) * count

## How many aren't on a robot: what's left once the one with most of them has its own. One that's more than one short doesn't count, or
## however many they printed it'd say there were none till that had enough. See count_needs().
static func spare(part: int) -> int:
	if is_endless(part):
		return 0
	var there := many(part)
	var used := 0
	for uses: int in _uses.get(part, []):
		if uses <= there + 1:
			used = maxi(used, mini(uses, there))
	return there - used

static func scrap(part: int, count: int) -> bool:
	if count < 1 or count > spare(part):
		return false
	_do({ what = "scrap", kind = part, many = count })
	return true

## Looks through the garage for the most of each part there is on any one robot.
static func count_needs() -> void:
	_needs = {}
	_uses = {}
	for key: String in RCGarage.keys():
		var here := {}
		for row: Variant in RCGarage.parts_of(key):
			if row is Array and row.size() == 6:
				var kind := RCTiers.settled(int(row[3]))
				here[kind] = here.get(kind, 0) + 1
		for part: int in here:
			_needs[part] = maxi(_needs.get(part, 0), here[part])
			_uses.get_or_add(part, []).append(here[part])

static func how_many() -> int:
	return TREE.keys().map(RCTiers.first).filter(func(kind: int) -> bool: return not RCTiers.is_light(kind) and is_known(kind)).size()

## Tech points are so many of each tier, tier 1's first. Fought is whether it's for a match they saw through.
static func give(more_tech: PackedInt32Array, more_bolts: int, fought := false, won := false) -> void:
	load_it()
	var points := Array(more_tech)
	points.resize(tech.size())
	_do({ what = "give", points = points.map(func(more: Variant) -> int: return int(more) if more else 0), bolts = more_bolts, fought = fought, won = won })

## They've won the tutorial's fight. False if they've been paid for it before.
static func teach() -> bool:
	load_it()
	if taught:
		return false
	_do({ what = "taught" })
	return true

## For testing: the points, bolts and parts everyone starts with, and nothing else.
static func start_over() -> void:
	tech = PackedInt32Array([START_TECH, 0, 0, 0, 0])
	bolts = START_BOLTS
	climbed = 0
	_known.clear()
	_own.clear()
	for part: int in TREE:
		if RCTiers.exists(part):
			_own[part] = TREE[part][3]
	_loaded = true
	count_needs()
	_do(_all("reset"))

## For testing: every blueprint and level, and so many more of everything that runs out, for nothing. It goes to the server as one change, as starting over does.
static func stock_up(count: int) -> void:
	load_it()
	var change := _all("reset")
	change.climbed = maxi(climbed, 459) # level 100
	for part: int in TREE:
		for tier in range(1, RCTiers.COUNT + 1):
			var kind := RCTiers.kind(part, tier)
			if not RCTiers.exists(kind):
				continue
			if not is_known(kind):
				change.known.append(kind)
			if not is_endless(kind):
				change.own[kind] = mini(many(kind) + count, MOST)
	_do(change)

# --- What the server's asked for ---

static func _do(change: Dictionary) -> void:
	load_it()
	if RCPlayer.is_signed_in():
		var id := Crypto.new().generate_random_bytes(16).hex_encode()
		change.request = "-".join([id.substr(0, 8), id.substr(8, 4), id.substr(12, 4), id.substr(16, 4), id.substr(20)])
		pending.append(change)
	_apply(change)
	_save()

# Never below nothing: by the time it's done again, they may have spent it somewhere else, and the server's about to say so.
static func _apply(change: Dictionary) -> void:
	match change.what:
		"unlock":
			var tier := RCTiers.tier_of(change.kind)
			var from := split(change.kind)
			if tier > 1:
				tech[tier - 2] -= from[0]
			tech[tier - 1] = maxi(tech[tier - 1] - from[1], 0)
			_known[change.kind] = true
		"print":
			bolts = maxi(bolts - bolt_cost(change.kind) * change.many, 0)
			_own[change.kind] = mini(_own.get(change.kind, 0) + change.many, MOST)
		"scrap":
			_own[change.kind] = maxi(_own.get(change.kind, 0) - change.many, 0)
			bolts += worth(change.kind, change.many)
		"give":
			for i in tech.size():
				tech[i] += change.points[i]
			bolts += change.bolts
			if change.get("fought"):
				climbed += RCLevels.step(climbed, change.won)
		"taught":
			taught = true
			tech[0] += FIRST_TECH
			bolts += FIRST_BOLTS
		"reset":
			taught = false
			climbed = change.get("climbed", 0)
			_take(change.points, change.bolts, change.known, change.own)

static func _take(points_: Array, bolts_: int, known: Array, own: Dictionary) -> void:
	for i in tech.size():
		tech[i] = int(points_[i]) if i < points_.size() else 0
	bolts = bolts_
	_known.clear()
	for kind: Variant in known:
		_known[int(kind)] = true
	_own.clear()
	for kind: Variant in own: # they're words when they've been in a file
		if int(own[kind]) > 0:
			_own[int(kind)] = int(own[kind])

# Everything they have, as the server takes it.
static func _all(what: String) -> Dictionary:
	var own := {}
	for kind: int in _own:
		if _own[kind] > 0 and RCTiers.exists(kind) and not is_endless(kind):
			own[kind] = mini(_own[kind], MOST)
	return { what = what, points = Array(tech).map(func(many_: int) -> int: return clampi(many_, 0, 1000000)), bolts = clampi(bolts, 0, 1000000000),
		known = _known.keys().filter(RCTiers.exists), own = own, climbed = climbed }

## That one's been dealt with, or "" for none of them. Now is what the server says they have, or empty if it hasn't said.
static func answered(request: String, now: Dictionary) -> void:
	load_it()
	pending = pending.filter(func(change: Dictionary) -> bool: return change.request != request)
	var was := [tech.duplicate(), bolts, climbed, _known.duplicate(), _own.duplicate()]
	if now:
		taught = bool(now.get("taught", taught))
		climbed = int(now.get("climbed", climbed))
		_take(now.tech, int(now.bolts), now.known, now.own)
		for change in pending:
			_apply(change)
	_save(was != [tech, bolts, climbed, _known, _own])

# One from the file, with its numbers whole again. Empty if it makes no sense.
static func _read_change(from: Variant) -> Dictionary:
	if not from is Dictionary or not from.get("request") is String:
		return {}
	var made := { what = str(from.get("what")), request = from.request }
	if made.what in ["unlock", "print", "scrap"] and RCTiers.is_kind(int(from.get("kind", -1))):
		made.kind = int(from.kind)
		if made.what != "unlock":
			made.many = int(from.get("many", 0))
		return made
	if made.what == "taught":
		return made
	if not made.what in ["give", "reset"] or not from.get("points") is Array or from.points.size() != tech.size():
		return {}
	made.points = from.points.map(func(many_: Variant) -> int: return int(many_))
	made.bolts = int(from.get("bolts", 0))
	made.merge({ fought = from.get("fought") == true, won = from.get("won") == true } if made.what == "give" else { climbed = int(from.get("climbed", 0)) })
	if made.what != "give":
		if not from.get("known") is Array or not from.get("own") is Dictionary:
			return {}
		made.known = from.known.map(func(kind: Variant) -> int: return int(kind))
		made.own = {}
		for kind: String in from.own:
			made.own[int(kind)] = int(from.own[kind])
	return made

## Somebody else is playing: it'll look in their folder when it's next asked.
static func forget() -> void:
	sealed.clear()
	tech = PackedInt32Array([START_TECH, 0, 0, 0, 0])
	bolts = START_BOLTS
	_known.clear()
	_own.clear()
	_needs.clear()
	_uses.clear()
	pending.clear()
	taught = false
	climbed = 0
	_loaded = false
	version += 1

## What everyone starts with, and enough for every robot they'd already built.
static func _first_parts() -> void:
	_own.clear()
	count_needs()
	if RCGarage.keys().all(RCGarage.is_starter): # they're new
		_needs.clear()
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
	if RCPlayer.is_nobody():
		return
	if not FileAccess.file_exists(_file()):
		_first_parts()
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file()))
	if not data is Dictionary:
		push_warning("Couldn't read what you've unlocked")
		_first_parts()
		return
	for change: Variant in data.get("pending", []):
		var read := _read_change(change)
		if read:
			pending.append(read)
	if data.get("points") is Array:
		for i in tech.size():
			tech[i] = maxi(int(data.points[i]), 0) if i < data.points.size() else 0
	else: # from before they had tiers
		tech = PackedInt32Array([maxi(int(data.get("tech", START_TECH)), 0), 0, 0, 0, 0])
	bolts = maxi(int(data.get("bolts", START_BOLTS)), 0)
	taught = bool(data.get("taught", false))
	climbed = maxi(int(data.get("climbed", 0)), 0)
	for part: Variant in data.get("known", []):
		if RCTiers.is_kind(int(part)):
			_known[RCTiers.settled(int(part))] = true
	if data.get("own") is Dictionary:
		for part: String in data.own:
			if RCTiers.is_kind(int(part)):
				var kind := RCTiers.settled(int(part))
				_own[kind] = clampi(_own.get(kind, 0) + int(data.own[part]), 0, MOST)
		if int(data.get("version", 0)) < 4: # blocks were free: they have what their robots are made of. The server does the same (accounts/sql/005_blocks.sql)
			count_needs()
			for kind: int in _needs:
				if RCTiers.is_kind(kind) and RCTiers.part_of(kind) in BLOCKS:
					_own[kind] = maxi(_own.get(kind, 0), _needs[kind])
	else: # from when a part was only made once
		_first_parts()
		for part: Variant in data.get("made", []):
			if TREE.has(int(part)):
				_own[RCTiers.settled(int(part))] = maxi(_own.get(RCTiers.settled(int(part)), 0), 6)

## The file is only replaced once the new one is safely written.
static func _save(shows := true) -> void:
	version += int(shows)
	if RCPlayer.is_nobody():
		return
	DirAccess.make_dir_recursive_absolute(RCPlayer.folder())
	var file := FileAccess.open(_file() + ".new", FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify({ version = 4, points = Array(tech), bolts = bolts, known = _known.keys(), own = _own, taught = taught, climbed = climbed, pending = pending })):
		push_warning("Couldn't save what you've unlocked: %s" % error_string(FileAccess.get_open_error()))
		return
	file.close()
	DirAccess.rename_absolute(_file() + ".new", _file())
