extends SceneTree
## Says whether the robots bots have (net/bot_robots.gd) are all right: of the tier they're for, with every part they were given, each somewhere a
## player could put it. Only tier 1 ones may be a gun or two short. It looks at every kind of gun on everything that can move it, but for those
## no team has, being wrong is only worth knowing:
##   Godot --headless --path <this folder> --script res://tools/check_bots.gd

func _init() -> void:
	var bad := 0
	for tier in range(1, RCTiers.COUNT + 1):
		var all: Array = RCBotRobots.TEAMS[tier - 1].filter(func(named: String) -> bool: return RCBotRobots.BUILT.has(named))
		for does: String in RCBotRobots.GUNS:
			for mover: String in RCBotRobots.MOVERS:
				if maxi(RCTiers.STARTS.get(RCGrid.Part.TESLA if does == "tesla" else RCBotRobots.GUNS[does], 1), RCTiers.STARTS.get(RCBotRobots.MOVERS[mover], 1)) <= tier:
					all.append("%s_%s" % [does, mover])
		for i in all.size():
			var named: String = all[i]
			if named in all.slice(0, i):
				continue
			var plan := RCBotRobots.plan(named, tier)
			var made := RCBotRobots.design(named, tier)
			var wrong := PackedStringArray()
			if made.tier() != tier:
				wrong.append("it's tier %d" % made.tier())
			if made.blocks.size() != plan.blocks.size() and (tier > 1 or made.weapons.size() < 5 or plan.blocks.size() - made.blocks.size() != plan.weapons.size() - made.weapons.size()):
				wrong.append("%d of its %d parts are gone" % [plan.blocks.size() - made.blocks.size(), plan.blocks.size()])
			for block: RCGrid.Block in made.blocks.values():
				if block.type == RCGrid.Part.PILOT or RCGrid.is_structural(block.type):
					continue
				made.remove(block.cell)
				var why := made.why_not(block, block.cell - RCGrid.rotation_up(block.rot))
				if why:
					wrong.append("%s at %s: %s" % [RCGrid.NAMES[block.type], block.cell, why])
				made.add(block)
			var used: bool = named in RCBotRobots.TEAMS[tier - 1]
			print("T%d %s: %s, ranking %s, %d CPU, %d parts, %d weapons  %s" % [tier, named, "ok" if wrong.is_empty() else "WRONG" if used else "no good, but not used", RCTiers.says_far(made.rank), made.cpu, made.blocks.size(), made.weapons.size(), "; ".join(wrong)])
			if used:
				bad += wrong.size()
	print("BOTS %s" % ("all right" if bad == 0 else "%d things wrong" % bad))
	quit(mini(bad, 1))
