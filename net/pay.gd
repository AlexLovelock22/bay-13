class_name RCPay
## What a match pays: bolts for the time you were in it, for what you destroyed, and for the damage and healing you did, with more for
## winning. Tech points are for the same things, but only for those who see it through, and they're of the tier of robot they played as. The server works it out (net/server.gd), the game puts it in the player's stash
## (net/client.gd), and the results screen shows it (net/match_hud.gd). What things cost is in build/stash.gd.

const MINUTE := 15.0 # bolts for each minute played
const KILL := 25 # and for each robot destroyed. Bots count the same as people
const ROBOT := 75.0 # and for damage or healing that adds up to one whole robot
const WIN := 100
const TECH := 2 # tech points for seeing it through
const TECH_WIN := 2 # and more for winning
const TECH_KILL := 1 # and for each robot destroyed
const TECH_ROBOT := 1 # and for each whole robot's worth of damage or healing
const TECH_MOST := 8 # but no more than this for one match, so nobody's better off hunting bots all day
const THERE := 1.0 / 3.0 # how much of the round you have to have been there for, to get anything for how it ended

## What's in the list: how long they played, then bolts for each thing, then tech points. Until the round's over those are 0, and DUE is
## how many there'd be if it ended now. TIER is which tier's they are. The last four are what those are for, before TECH_MOST.
enum { SECONDS, TIME, KILLS, WORK, WON, POINTS, DUE, TIER, FOR_TIME, FOR_KILLS, FOR_WORK, FOR_WIN, SIZE }

## Work is damage and healing, in whole robots. Someone who hasn't done any gets nothing, however long they were there.
## There is whether they've been there for long enough, and won is whether their team has, or would if it ended now.
static func reckon(seconds: float, kills: int, work: float, there: bool, won: bool, over: bool, tier: int) -> PackedInt32Array:
	if work <= 0.0:
		return PackedInt32Array([roundi(seconds), 0, 0, 0, 0, 0, 0, tier, 0, 0, 0, 0])
	var points := [TECH, kills * TECH_KILL, floori(work + 0.001) * TECH_ROBOT, TECH_WIN if won else 0] if there else [0, 0, 0, 0]
	var due := mini(points[0] + points[1] + points[2] + points[3], TECH_MOST)
	return PackedInt32Array([roundi(seconds), roundi(seconds / 60.0 * MINUTE), kills * KILL, roundi(work * ROBOT),
		WIN if over and there and won else 0, due if over else 0, due, tier] + points)

## Whether they did more than they could be given tech points for.
static func is_most(pay: PackedInt32Array) -> bool:
	return pay[FOR_TIME] + pay[FOR_KILLS] + pay[FOR_WORK] + pay[FOR_WIN] > TECH_MOST

## The tech points, tier 1's first.
static func tech(pay: PackedInt32Array) -> PackedInt32Array:
	var made := PackedInt32Array()
	made.resize(RCTiers.COUNT)
	made[pay[TIER] - 1] = pay[POINTS]
	return made

static func bolts(pay: PackedInt32Array) -> int:
	return pay[TIME] + pay[KILLS] + pay[WORK] + pay[WON]
