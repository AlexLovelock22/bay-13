class_name RCLevels
## A player's level, and how much CPU it lets their robots have. Matches are what raise it: each one seen through is a step, if they did
## something in it, and up to level QUICK a win is two. RCStash.climbed is how many steps they've made, and all that's kept.
## The accounts service counts them too (accounts/Store.cs), from QUICK_STEPS in its rules.json, and the match server goes by what that says.

const MOST := 100
const QUICK := 20 ## Each level's one step till here. After it they take 2 each, 3 from level 30, 4 from 40 and so on.
const QUICK_STEPS := QUICK - 1
const START := 750 # CPU at level 1, as a garage bay had in Robocraft. The starter robot's 427
const GAINS := { 20: 25, 40: 15, 100: 8 } # up to that level, each one's this much more. The last one makes it up to RCGrid.MAX_CPU

## How many steps it is from that level to the next, or 0 if it's the last.
static func takes(level: int) -> int:
	@warning_ignore("integer_division")
	return 0 if level >= MOST else 1 if level < QUICK else level / 10

## The level that many steps comes to, and how many there are towards the next.
static func at(climbed: int) -> Vector2i:
	var level := 1
	while level < MOST and climbed >= takes(level):
		climbed -= takes(level)
		level += 1
	return Vector2i(level, climbed if level < MOST else 0)

static func cpu(level: int) -> int:
	if level >= MOST:
		return RCGrid.MAX_CPU
	var most := START
	var before := 1
	for till: int in GAINS:
		most += maxi(mini(level, till) - before, 0) * GAINS[till]
		before = till
	return most

## The first level that lets a robot have that much.
static func needed(cpu_: int) -> int:
	for level in range(1, MOST):
		if cpu(level) >= cpu_:
			return level
	return MOST

## How many steps a match they've seen through is.
static func step(climbed: int, won: bool) -> int:
	return 2 if won and climbed < QUICK_STEPS else 1

## Yours.
static func level() -> int:
	RCStash.load_it()
	return at(RCStash.climbed).x

## The most CPU a robot of yours can have.
static func budget() -> int:
	return cpu(level())

## Why yours can't fight, or "".
static func too_big(cpu_: int) -> String:
	return "This robot's %d CPU, and you can have %d. Take some parts off, or come back at level %d." % [cpu_, budget(), needed(cpu_)] if cpu_ > budget() else ""
