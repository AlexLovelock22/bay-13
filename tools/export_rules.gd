extends SceneTree
## Writes accounts/rules.json: what everything costs and comes after, for the accounts service, so the prices are only ever decided in
## build/stash.gd, build/tiers.gd and build/challenges.gd. Run it after changing either:
##   Godot --headless --path <this folder> --script res://tools/export_rules.gd
## With -- --check it writes nothing, and says whether it needs running.

const TO := "res://accounts/rules.json"

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var kinds := {}
	for part: int in RCStash.TREE:
		for tier in range(1, RCTiers.COUNT + 1):
			var kind := RCTiers.kind(part, tier)
			if RCTiers.exists(kind):
				kinds[str(kind)] = { name = RCTiers.named(kind), tier = tier, after = RCStash.after(kind), tech = RCStash.tech_cost(kind), bolts = RCStash.bolt_cost(kind),
					start = RCStash.TREE[part][3] if tier == 1 and not RCStash.is_endless(kind) else 0 }
	var rules := { tiers = RCTiers.COUNT, most = RCStash.MOST, back = RCStash.BACK, start_tech = RCStash.START_TECH, start_bolts = RCStash.START_BOLTS, first_tech = RCStash.FIRST_TECH, first_bolts = RCStash.FIRST_BOLTS, quick_steps = RCLevels.QUICK_STEPS,
		challenge_bolts = RCChallenges.PAYS, challenges_bolts = RCChallenges.ALL_PAY, challenges_tech = range(RCTiers.COUNT).map(func(i: int) -> int: return RCChallenges.ALL_TECH * RCPay.TECH_GROWS ** i), challenges = RCChallenges.rules(), kinds = kinds }
	var text := JSON.stringify(rules, "\t", false) + "\n"
	if "--check" in OS.get_cmdline_user_args():
		var same := FileAccess.get_file_as_string(TO).replace("\r\n", "\n") == text
		print("RULES %s" % ("are up to date" if same else "have changed: run tools/export_rules.gd"))
		quit(0 if same else 1)
		return
	var file := FileAccess.open(TO, FileAccess.WRITE)
	file.store_string(text)
	print("RULES written: %d kinds" % kinds.size())
	quit()
