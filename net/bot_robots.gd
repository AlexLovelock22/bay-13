class_name RCBotRobots
## The robots bots have, and which of them each tier's teams are made up of. Tier 1's are ones the player built (BUILT). The rest all have the same chassis, with seven guns spread out over it:
## only what guns they are and what moves it differ, so a bot is named for those, as "plasma_wheels". They're built by the players' rules, out of
## parts of the match's tier (RCMatch.raised). tools/check_bots.gd says if any of them isn't a robot of its tier any more, or has a part a player
## couldn't put there.

const Part = RCGrid.Part
const FORWARD := Vector3i(1, 0, 0) # x is forward, y across and z up. The pilot seat's at (0, 0, 1), and stands three high
const TOP := Vector3i(0, 0, 1)
const GUNS := { "smg": Part.LASER, "plasma": Part.PLASMA, "rail": Part.RAIL, "healer": Part.NANO, "tesla": Part.LASER }
const MOVERS := { "wheels": Part.WHEEL, "hover": Part.HOVER, "legs": Part.LEG }
const ACCENTS := { "smg": 5, "plasma": 2, "rail": 8, "healer": 4, "tesla": 6 }
## Where its guns stand.
const PLACES: Array[Vector3i] = [Vector3i(4, -3, 1), Vector3i(4, 3, 1), Vector3i(-4, -3, 1), Vector3i(-4, 3, 1), Vector3i(-7, 0, 4), Vector3i(0, -4, 1), Vector3i(0, 4, 1)]
## And rail guns, which need the most room to swing: tier 4's and 5's can't be any nearer to each other than this.
const RAIL_PLACES: Array[Vector3i] = [Vector3i(5, -3, 1), Vector3i(5, 3, 1), Vector3i(-5, -3, 1), Vector3i(-5, 3, 1), Vector3i(-9, 0, 4), Vector3i(0, -5, 1), Vector3i(0, 5, 1)]
## Robots the player built for bots to have, saved as they are in a garage. To change one, copy its file from there.
const BUILT := {
	"t1_smg_hover": "res://robots/t1_smg_hover.json",
	"t1_plasma_cruiser": "res://robots/t1_plasma_cruiser.json",
	"t1_plasma_hover": "res://robots/t1_plasma_hover.json",
}
## A team of six, in the order they're wanted: whichever a team's short of first joins it next, so with players in it there are fewer of the last.
## A bigger team goes through them again.
## Rail guns start at tier 2, nano healers and legs at 3 and tesla blades at 4.
const TEAMS := [
	["t1_smg_hover", "t1_plasma_cruiser", "t1_plasma_hover", "t1_smg_hover", "t1_plasma_cruiser", "t1_plasma_hover"],
	["smg_hover", "plasma_wheels", "rail_wheels", "smg_wheels", "plasma_hover", "smg_hover"],
	["smg_hover", "plasma_wheels", "healer_hover", "rail_wheels", "smg_legs", "plasma_legs"],
	["smg_hover", "plasma_wheels", "healer_hover", "rail_wheels", "tesla_hover", "smg_legs"],
	["smg_hover", "plasma_legs", "healer_hover", "rail_wheels", "tesla_hover", "smg_wheels"],
]

static var _packed := {} # [which, tier] -> ready to send

## What the next bot on a team should have, going by what those already on it do.
static func wanted(tier: int, there: Array) -> String:
	var left := there.duplicate()
	while true:
		for named: String in TEAMS[tier - 1]:
			if not named in left:
				return named
			left.erase(named)
	return ""

static func packed(named: String, tier: int) -> PackedInt32Array:
	if not _packed.has([named, tier]):
		_packed[[named, tier]] = RCLink.pack(design(named, tier))
	return _packed[[named, tier]]

static func design(named: String, tier: int) -> RCDesign:
	return RCMatch.raised(plan(named, tier), tier)

## The same before it's made of that tier's parts, and with every gun it should have.
static func plan(named: String, tier: int) -> RCDesign:
	if BUILT.has(named):
		var built := RCDesign.new()
		built.from_data(JSON.parse_string(FileAccess.get_file_as_string(BUILT[named])).parts)
		return built
	var does := named.get_slice("_", 0)
	var d := RCDesign.new()
	d.paint(ACCENTS[does])
	var places := RAIL_PLACES if does == "rail" else PLACES
	_chassis(d, tier > 1, places[4].x, places[6].y)
	for x: int in [-4, 4]:
		for y: int in [-1, 1]:
			_put(d, Vector3i(x, y * 3, -2), MOVERS[named.get_slice("_", 1)], Vector3i(0, y, 0))
	if does == "tesla": # three blades one over another across its nose, and guns where they're out of the way of them
		_put(d, Vector3i(5, 0, 1), Part.CUBE)
		for z: int in [-1, 0, 1]:
			_put(d, Vector3i(6, 0, z), Part.TESLA, FORWARD)
	else:
		_fill(d, Vector3i(6, -2, 0), Vector3i(6, 2, 0), Part.WEDGE)
	for place in places.slice(0, 4) if does == "tesla" else places:
		_put(d, place, GUNS[does])
	return d

# Long and flat, with a pad at each corner over what moves it, so that it's no wider than it has to be, an arm out at each side and a fin at the
# back, for a gun each. Three decks, but a tier 1 robot with this many guns can only have so many blocks, so all it has of the lower two is what
# holds the wheels. The fin's at x = back, and the arms reach out to y = wide.
static func _chassis(d: RCDesign, whole: bool, back: int, wide: int) -> void:
	_fill(d, Vector3i(-5, -2, -2 if whole else 0), Vector3i(5, 2, 0))
	for y: int in [-3, 3]:
		for x: int in [-4, 4]:
			_fill(d, Vector3i(x - 1, y, 0), Vector3i(x + 1, y, 0))
			if not whole:
				_fill(d, Vector3i(x, y - signi(y), -2), Vector3i(x, y - signi(y), -1))
		for out in range(3, wide + 1):
			_put(d, Vector3i(0, signi(y) * out, 0), Part.CUBE)
	_fill(d, Vector3i(back, 0, 0), Vector3i(-6, 0, 0))
	_fill(d, Vector3i(back, 0, 1), Vector3i(back, 0, 3))

static func _fill(d: RCDesign, from: Vector3i, to: Vector3i, part := Part.CUBE) -> void:
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for z in range(from.z, to.z + 1):
				_put(d, Vector3i(x, y, z), part)

static func _put(d: RCDesign, cell: Vector3i, part: int, out := TOP) -> void:
	var block := RCGrid.Block.new(cell, RCTiers.first(part), d.accent, RCGrid.make_rotation(out, 0))
	d.lift += d.rise_for(block) # so that it clears the floor of the bay
	d.add(block)
