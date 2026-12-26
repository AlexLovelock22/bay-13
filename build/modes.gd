class_name RCModes
extends RefCounted
## The kinds of match there are, as the BATTLE screen shows them (build/mode_cards.gd). The pictures are of the real maps, in menus/modes.

const MAP := "yard" ## Where they're all played: one of RCRiver.SITES. A game and its server have to agree, so RCLink.VERSION goes up with it.

## `ready` is whether PLAY's server runs it yet: only then can it be played from its card. Advanced can start one here for any of them. `shut` puts tape across it, and `look` is whose pictures it has if not
## its own: the arena's are there for when it opens.
const LIST: Array[Dictionary] = [
	{ key = "deathmatch", name = "TEAM DEATHMATCH", tag = "PLAY NOW", ready = true, pictures = 2,
		facts = ["6 V 6", "FIRST TO 15", "15 MINUTES", "BREAKER'S YARD"],
		about = "Destroy the other team's robots. The first side to 15 wins, or whoever's ahead when the time runs out." },
	{ key = "arena", name = "BATTLE ARENA", tag = "COMING SOON", ready = false, shut = true, look = "soon", pictures = 1,
		facts = ["6 V 6", "TWO BASES", "BREAKER'S YARD"],
		about = "Take the ground between the two bases and hold it, then break into the enemy's and destroy their reactor." },
]

static var _pictures := {}

## The one with that key, or the first if there isn't one.
static func called(key: String) -> Dictionary:
	for mode in LIST:
		if mode.key == key:
			return mode
	return LIST[0]

static func pictures(mode: Dictionary) -> Array:
	if not _pictures.has(mode.key):
		_pictures[mode.key] = range(1, mode.pictures + 1).map(func(i: int) -> Texture2D: return load("res://menus/modes/%s_%d.webp" % [mode.get("look", mode.key), i]))
	return _pictures[mode.key]
