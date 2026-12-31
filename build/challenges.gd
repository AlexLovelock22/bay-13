class_name RCChallenges
extends RefCounted
## Three small things a day to do in matches, one of each set below, for cores. The accounts service picks them, keeps count and pays
## (accounts/Challenges.cs), going by what's here: run tools/export_rules.gd after changing any. Without it there are none.

const PAYS := 200 # cores each
const ALL_PAY := 300 # and for all three on top
const ALL_TECH := 8 # and tech points, of the tier they were playing in. It's twice as many a tier, as it is for a match

## Turning up, fighting, and trying something, for a reason to build it. What's counted is matches they `finish` or `win`, `kills`, how many robots' `worth` of damage
## and healing they've done, or how much of that was healing (`mended`): those two are in hundredths. `needs` is the part they have to own to be given it, `on` the one that has to be
## on their robot, and `with` the gun that has to do it. `other` is a robot of a tier they've played as, but not lately. Nothing here should spoil a match for anyone else.
## Their names are kept in the database, so don't use one again for something else.
const ALL := {
	finish_3 = { set = 0, what = "finish", many = 3, says = "Finish 3 matches" },
	win_1 = { set = 0, what = "win", many = 1, says = "Win a match" },
	win_2 = { set = 0, what = "win", many = 2, says = "Win 2 matches" },
	kills_8 = { set = 1, what = "kills", many = 8, says = "Destroy 8 robots" },
	worth_5 = { set = 1, what = "worth", many = 500, says = "Do 5 robots' worth of damage or healing" },
	smg = { set = 2, what = "kills", many = 4, needs = RCGrid.Part.LASER, with = RCGrid.Part.LASER, says = "Destroy 4 robots with SMGs" },
	plasma = { set = 2, what = "kills", many = 3, needs = RCGrid.Part.PLASMA, with = RCGrid.Part.PLASMA, says = "Destroy 3 robots with plasma cannons" },
	rail = { set = 2, what = "kills", many = 3, needs = RCGrid.Part.RAIL, with = RCGrid.Part.RAIL, says = "Destroy 3 robots with rail guns" },
	tesla = { set = 2, what = "kills", many = 3, needs = RCGrid.Part.TESLA, with = RCGrid.Part.TESLA, says = "Destroy 3 robots with tesla blades" },
	heal = { set = 2, what = "mended", many = 200, needs = RCGrid.Part.NANO, says = "Heal 2 robots' worth" },
	wheels = { set = 2, what = "win", many = 1, needs = RCGrid.Part.WHEEL, on = RCGrid.Part.WHEEL, says = "Win a match on wheels" },
	hover = { set = 2, what = "win", many = 1, needs = RCGrid.Part.HOVER, on = RCGrid.Part.HOVER, says = "Win a match on hoverblades" },
	legs = { set = 2, what = "win", many = 1, needs = RCGrid.Part.LEG, on = RCGrid.Part.LEG, says = "Win a match on walker legs" },
	thrusters = { set = 2, what = "win", many = 1, needs = RCGrid.Part.THRUSTER, on = RCGrid.Part.THRUSTER, says = "Win a match with thrusters" },
	other_tier = { set = 2, what = "finish", many = 2, other = true, says = "Finish 2 matches as a T{tier} robot" },
}

## What there is today, as the service last said: { slot, key, says, done, many, unit, paid, bolts } each.
static var today: Array[Dictionary] = []
static var can_swap := false
static var bonus := 0 ## What all three pay on top.
static var version := 0
static var _until := 0 # when there are new ones

static func rules() -> Dictionary:
	var all := {}
	for key: String in ALL:
		var one: Dictionary = ALL[key]
		all[key] = { key = key, set = one.set, what = one.what, many = one.many, needs = one.get("needs", -1), on = one.get("on", -1), with = one.get("with", -1), other = one.get("other", false), says = one.says }
	return all

static func answered(said: Dictionary) -> void:
	if not said.get("all") is Array:
		return
	today.clear()
	for one: Variant in said.all:
		if one is Dictionary:
			today.append({ slot = int(one.get("slot", 0)), key = str(one.get("key", "")), says = str(one.get("says", "")), done = int(one.get("done", 0)), many = maxi(int(one.get("many", 1)), 1),
				unit = maxi(int(one.get("unit", 1)), 1), paid = bool(one.get("paid", false)), bolts = int(one.get("bolts", 0)) })
	can_swap = bool(said.get("swap", false))
	bonus = int(said.get("bolts", 0))
	_until = Time.get_ticks_msec() + int(said.get("left", 0)) * 1000
	version += 1

## Somebody else is playing, or nobody.
static func forget() -> void:
	today.clear()
	can_swap = false
	version += 1

## Seconds till there are new ones.
static func left() -> int:
	@warning_ignore("integer_division")
	return maxi(_until - Time.get_ticks_msec(), 0) / 1000

## How far they've got with one, to read: "3 / 8", or "1.5 / 5".
static func told(done: float, one: Dictionary) -> String:
	if one.unit == 1:
		return "%d / %d" % [floori(done + 0.001), one.many]
	return "%.1f / %d" % [floorf(done / one.unit * 10.0 + 0.001) / 10.0, one.many / one.unit]
