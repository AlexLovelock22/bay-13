class_name RCPay
## What a match pays: bolts for the time you were in it, for what you destroyed, and for the damage and healing you did, with more for
## winning, and tech points for seeing it through, of the tier of robot they played as. The server works it out (net/server.gd), the game puts it in the player's stash
## (net/client.gd), and the results screen shows it (net/match_hud.gd). What things cost is in build/stash.gd.

const MINUTE := 15.0 # bolts for each minute played
const KILL := 25 # and for each robot destroyed. Bots count the same as people
const ROBOT := 75.0 # and for damage or healing that adds up to one whole robot
const WIN := 100
const TECH := 3 # tech points
const TECH_WIN := 5
const THERE := 1.0 / 3.0 # how much of the round you have to have been there for, to get anything for how it ended

## What's in the list: how long they played, then bolts for each thing, then tech points. Until the round's over those are 0, and DUE is
## how many there'd be if it ended now. TIER is which tier's they are.
enum { SECONDS, TIME, KILLS, WORK, WON, POINTS, DUE, TIER, SIZE }

## Work is damage and healing, in whole robots. Someone who hasn't done any gets nothing, however long they were there.
## There is whether they've been there for long enough, and won is whether their team has, or would if it ended now.
static func reckon(seconds: float, kills: int, work: float, there: bool, won: bool, over: bool, tier: int) -> PackedInt32Array:
	if work <= 0.0:
		return PackedInt32Array([roundi(seconds), 0, 0, 0, 0, 0, 0, tier])
	var due := 0 if not there else TECH_WIN if won else TECH
	return PackedInt32Array([roundi(seconds), roundi(seconds / 60.0 * MINUTE), kills * KILL, roundi(work * ROBOT),
		WIN if over and there and won else 0, due if over else 0, due, tier])

## The tech points, tier 1's first.
static func tech(pay: PackedInt32Array) -> PackedInt32Array:
	var made := PackedInt32Array()
	made.resize(RCTiers.COUNT)
	made[pay[TIER] - 1] = pay[POINTS]
	return made

static func bolts(pay: PackedInt32Array) -> int:
	return pay[TIME] + pay[KILLS] + pay[WORK] + pay[WON]
