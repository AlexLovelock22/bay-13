class_name RCStash
extends RefCounted
## What a player has: tech points and bolts, the blueprints they've unlocked with the first (build/blueprints.gd), and how many of
## each part they've printed with the second (build/forge.gd). A robot can have as many of a part on it as they own; the same ones
## do for every robot in the garage, as only one goes out at a time. Plain blocks never run out.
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
	Part.NANO: [Part.PILOT, 16, 360, 0],
	Part.TESLA: [Part.LASER, 16, 400, 0],
}
const BACK := 0.5 # how much of what a part cost comes back for scrapping it
const MOST := 999
const START_TECH := 60
const START_BOLTS := 6000

static var tech := START_TECH
static var bolts := START_BOLTS
static var version := 0 # goes up whenever any of it changes, for anything that shows it
static var _known := {}
static var _own := {} # part -> how many
static var _needs := {}
static var _loaded := false

static func after(part: int) -> int:
	return TREE[part][0]

static func tech_cost(part: int) -> int:
	return TREE[part][1]

static func bolt_cost(part: int) -> int:
	return TREE[part][2]

## The plain blocks and the pilot seat: there's no end to them.
static func is_endless(part: int) -> bool:
	return bolt_cost(part) == 0

static func is_known(part: int) -> bool:
	load_it()
	return tech_cost(part) == 0 or _known.has(part)

## How many they own.
static func many(part: int) -> int:
	load_it()
	return MOST if is_endless(part) else int(_own.get(part, 0))

static func state(part: int) -> int:
	if is_known(part):
		return MADE if many(part) > 0 else KNOWN
	return OPEN if is_known(after(part)) else SHUT

static func learn(part: int) -> bool:
	if not state(part) in [OPEN] or tech < tech_cost(part):
		return false
	tech -= tech_cost(part)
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
				here[int(row[3])] = here.get(int(row[3]), 0) + 1
		for part: int in here:
			_needs[part] = maxi(_needs.get(part, 0), here[part])

static func how_many() -> int:
	return TREE.keys().filter(is_known).size()

static func give(more_tech: int, more_bolts: int) -> void:
	load_it()
	tech += more_tech
	bolts += more_bolts
	_save()

## Back to what everyone starts with.
static func start_over() -> void:
	tech = START_TECH
	bolts = START_BOLTS
	_known.clear()
	_loaded = true
	_first_parts()
	_save()

## What everyone starts with, and enough for every robot they'd already built.
static func _first_parts() -> void:
	_own.clear()
	count_needs()
	for part: int in TREE:
		if not is_endless(part):
			_own[part] = maxi(TREE[part][3], _needs.get(part, 0))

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
	tech = maxi(int(data.get("tech", START_TECH)), 0)
	bolts = maxi(int(data.get("bolts", START_BOLTS)), 0)
	for part: Variant in data.get("known", []):
		if TREE.has(int(part)):
			_known[int(part)] = true
	if data.get("own") is Dictionary:
		for part: String in data.own:
			if TREE.has(int(part)):
				_own[int(part)] = clampi(int(data.own[part]), 0, MOST)
	else: # from when a part was only made once
		_first_parts()
		for part: Variant in data.get("made", []):
			if TREE.has(int(part)):
				_own[int(part)] = maxi(_own.get(int(part), 0), 6)

## The file is only replaced once the new one is safely written.
static func _save() -> void:
	version += 1
	DirAccess.make_dir_recursive_absolute(RCPlayer.folder())
	var file := FileAccess.open(_file() + ".new", FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify({ version = 2, tech = tech, bolts = bolts, known = _known.keys(), own = _own })):
		push_warning("Couldn't save what you've unlocked: %s" % error_string(FileAccess.get_open_error()))
		return
	file.close()
	DirAccess.rename_absolute(_file() + ".new", _file())
