extends SceneTree
## How strong every gun is at every tier, out of the game's own numbers, and a page of it all (balance.html):
##   Godot --headless --path <this folder> --script res://tools/balance.gd -- --tries=12
## --set=rail_damage:900,plasma_direct:150 tries other numbers than those in build/tuning.gd, and --page= writes the page somewhere else.
## Fights are a full set of guns against one of the bots' robots of the same tier (net/bot_robots.gd), which stands still. Every shot goes through
## the game's own damage code, and hits whatever's really in its way by then. Only plasma, whose shells drop and take a while to get there, misses as it
## would if the robot was on the move (GUESS). Nobody hides or shoots back: tools/watch_bots.gd is for that.

const Part = RCGrid.Part
const GUNS := { Part.LASER: "SMG", Part.PLASMA: "Plasma", Part.RAIL: "Rail", Part.NANO: "Nano healer", Part.TESLA: "Tesla" }
const TARGETS: Array[int] = [Part.CUBE, Part.WHEEL, Part.HOVER, Part.LEG, Part.MINI_THRUSTER, Part.PILOT, Part.LASER, Part.PLASMA, Part.RAIL, Part.NANO, Part.TESLA]
## How far off each fires from in a fight. A tesla blade has to be touching.
const FROM := { Part.LASER: [30.0, 100.0, 250.0], Part.PLASMA: [30.0, 100.0, 250.0], Part.RAIL: [30.0, 100.0, 250.0], Part.NANO: [30.0], Part.TESLA: [0.0] }
const FULL := { Part.LASER: 6, Part.PLASMA: 6, Part.RAIL: 6, Part.NANO: 6, Part.TESLA: 3 } # only so many blades can touch at once
const SHAKY := { Part.LASER: 0.25, Part.PLASMA: 0.25, Part.RAIL: 0.08, Part.NANO: 0.25, Part.TESLA: 0.0 } # degrees off a good shot's aim is, usually. A rail gun's is through its scope
const GUESS := 0.25 # how far out a plasma volley's aim usually is, as a share of how far its shells drop, and of how far the robot gets before they land
const CROSSING := 10.0 # m/s: how fast that's going
const LONGEST := 60.0 # seconds before it's called off
const TWICE := 35.0 # seconds: two loads of a rail gun, reloading and all

var tune := RCTuning.new()
var arena: RCArena
var fx := RCStage.new()
var shooter: RCRobot
var tries := 12
var _data := {} # tier -> the target's design, saved

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	await process_frame
	var options := { tries = "12", set = "", page = "res://balance.html" }
	for said in OS.get_cmdline_user_args():
		options[said.trim_prefix("--").get_slice("=", 0)] = said.get_slice("=", 1)
	tries = int(options.tries)
	for change: String in options.set.split(",", false):
		tune.set(change.get_slice(":", 0), float(change.get_slice(":", 1)))
	arena = RCArena.new(tune, fx, RCModes.MAP)
	root.add_child(arena)
	shooter = _robot(1, 0)
	shooter.guns = RCWeapons.new(shooter, arena)
	shooter.add_child(shooter.guns)
	var page := _page()
	var file := FileAccess.open(options.page, FileAccess.WRITE)
	file.store_string(page)
	file.close()
	print("BALANCE done: ", ProjectSettings.globalize_path(options.page))
	quit()

# --- On paper ---

## Damage or healing a hit, from one gun, up close.
func a_hit(kind: int) -> float:
	var strong := RCTiers.strength(kind)
	match RCTiers.part_of(kind):
		Part.LASER: return tune.laser_damage * strong
		Part.PLASMA: return tune.plasma_direct * strong
		Part.RAIL: return tune.rail_damage * strong
		Part.TESLA: return tune.tesla_damage * strong
	return tune.nano_damage * RCTiers.harm(kind)

## Seconds between one gun's hits, reloading and all.
func every(kind: int) -> float:
	match RCTiers.part_of(kind):
		Part.LASER: return tune.laser_refire * RCTiers.pace(kind)
		Part.PLASMA: return tune.plasma_refire
		Part.RAIL: return tune.rail_reload + tune.rail_refire * (RCWeapons.MAX_RAILS - 1)
		Part.TESLA: return tune.tesla_gap
	return 1.0

## A second, from one gun: to the robot altogether, but not counting a plasma shell's splash, which depends on what's near.
func a_second(kind: int) -> float:
	return a_hit(kind) * (1.0 + tune.laser_shared if RCTiers.part_of(kind) == Part.LASER else 1.0) / every(kind)

# --- In a fight ---

func _robot(tier: int, team: int) -> RCRobot:
	if not _data.has(tier):
		_data[tier] = RCBotRobots.design("smg_wheels", tier).to_data()
	var design := RCDesign.new()
	design.from_data(_data[tier])
	design.seat.health = RCTiers.seat_health(design.rank) # as RCArena does for everyone who joins
	var made := RCRobot.new(design, tune, fx)
	made.team = team
	arena.add_child(made)
	made.teleport(Transform3D(Basis(), Vector3(0, 400, 0)))
	return made

## A full set of that gun for so long, or until one robot of its tier is destroyed. With on, it goes straight on to another each time.
## It aims at the middle of it, or at whichever of its guns is nearest.
## { time, killed, loose: how many of those only fell apart, as what held the seat on was gone, first: when it lost its first gun, and done: health taken off them }.
func fight(kind: int, off: float, at_guns: bool, longest: float, taps: bool, on := false) -> Dictionary:
	var type := RCTiers.part_of(kind)
	var says := { time = longest, killed = 0, loose = 0, first = longest, done = 0.0 }
	var count := func(_to: RCRobot, amount: float, _place: Vector3) -> void: says.done += amount
	shooter.guns.dealt.connect(count)
	var entry := RCArena.Entry.new()
	entry.team = 1
	arena.entries.append(entry) # so that plasma's blast finds it
	# With taps, an SMG fires in short bursts and settles after each, so that it stays exact.
	var settling := RCWeapons.CLICKING + tune.laser_steady * tune.laser_settle / (tune.laser_steady + tune.laser_unsteady)
	var time := 0.0
	var fired := 0
	var foe: RCRobot
	var from := Vector3.ZERO
	var mark := Vector3.ZERO
	while time < longest:
		if not foe:
			foe = _robot(RCTiers.tier_of(kind), 1)
			entry.robot = foe
			var way := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(randf_range(0.0, 12.0))).rotated(Vector3.UP, randf() * TAU) # out from it
			from = foe.middle() + way * (off if off > 0.0 else foe.extent + 1.0)
		mark = _nearest_gun(foe, from) if at_guns else _next_mark(foe)
		if type == Part.PLASMA:
			mark += _astray(from, mark)
		for i in FULL[type] if type in [Part.PLASMA, Part.TESLA, Part.NANO] else 1: # these all go at once
			if foe.alive:
				_shoot(kind, foe, from, mark, 0.0 if taps else time)
		if at_guns and says.first == longest and (not foe.alive or _guns_left(foe) < foe.weapons.size()):
			says.first = time
		if not foe.alive or at_guns and not _guns_left(foe):
			says.killed += 1
			says.loose += int(not foe.alive and foe.health.get(foe.design.seat, 1.0) > 0.0)
			foe.free()
			foe = null
			if not on:
				says.time = time
				break
		fired += 1
		match type:
			Part.LASER: time += every(kind) / FULL[type] * (1.0 + settling / tune.laser_steady if taps else 1.0)
			Part.RAIL: time += tune.rail_refire if fired % RCWeapons.MAX_RAILS else tune.rail_reload
			Part.NANO: time += 0.25
			_: time += every(kind)
	shooter.guns.dealt.disconnect(count)
	arena.entries.erase(entry)
	if foe:
		foe.free()
	return says

func _guns_left(foe: RCRobot) -> int:
	return foe.health.keys().filter(func(b: RCGrid.Block) -> bool: return RCGrid.is_weapon(b.type)).size()

func _nearest_gun(foe: RCRobot, from: Vector3) -> Vector3:
	var best := foe.middle()
	var least := INF
	for block: RCGrid.Block in foe.health:
		var spot := foe.at * RCGrid.cell_to_godot(Vector3(block.cell) + Vector3(0, 0, 0.5)) # they stand two high
		if RCGrid.is_weapon(block.type) and spot.distance_squared_to(from) < least:
			least = spot.distance_squared_to(from)
			best = spot
	return best

# How far off a whole volley goes, having had to guess how high to aim and how far ahead. It drops as in RCWeapons._fly().
func _astray(from: Vector3, mark: Vector3) -> Vector3:
	var takes := from.distance_to(mark) / tune.plasma_speed
	var speed := 0.0
	var drop := 0.0
	var age := 0.0
	while age < takes:
		age += 0.01
		speed += 9.8 * lerpf(0.5, 1.0, minf(age / 0.6, 1.0)) * 0.01
		drop += speed * 0.01
	return Vector3.UP * drop * randfn(0, GUESS) + (mark - from).cross(Vector3.UP).normalized() * CROSSING * takes * randfn(0, GUESS)

# What's left nearest the middle, as anyone would aim for, or shots go through the hole that's already there.
func _next_mark(foe: RCRobot) -> Vector3:
	var best := foe.middle()
	var least := INF
	for block: RCGrid.Block in foe.health:
		var spot := foe.at * RCGrid.cell_to_godot(Vector3(block.cell))
		var away := spot.distance_squared_to(foe.middle())
		if block != foe.design.seat and away < least:
			least = away
			best = spot
	return best

func _shoot(kind: int, foe: RCRobot, from: Vector3, mark: Vector3, time: float) -> void:
	var type := RCTiers.part_of(kind)
	var dir := (mark - from).normalized()
	if type == Part.TESLA: # each blade's somewhere else along its side
		var over := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1))
		from += over - dir * over.dot(dir)
	else:
		var right := dir.cross(Vector3.UP).normalized()
		dir = (dir + right * randfn(0, deg_to_rad(SHAKY[type])) + right.cross(dir) * randfn(0, deg_to_rad(SHAKY[type]))).normalized()
	if type == Part.LASER:
		dir = RCStage.cone(dir, tune.laser_spread * clampf((time - tune.laser_steady) / tune.laser_unsteady, 0.0, 1.0))
	var struck := foe.raycast(from, dir, 1000.0)
	if not struck:
		return
	if type == Part.NANO:
		foe.damage({ struck.block: a_hit(kind) * 0.25 }, shooter)
	else:
		arena.land(kind, shooter, from, dir, struck)

func _middling(list: Array) -> float:
	list.sort()
	return (list[(list.size() - 1) / 2] + list[list.size() / 2]) / 2.0

func _robots_health(tier: int) -> float:
	var one := _robot(tier, 1)
	var health := one.full_health()
	one.free()
	return health

# --- The page ---

func _far(off: float) -> String:
	return "%d m" % off if off else "touching"

func _secs(time: float) -> String:
	return "over %d" % LONGEST if time >= LONGEST else "%.1f" % time

func _page() -> String:
	var kinds := []
	for part: int in GUNS:
		for tier in range(RCTiers.tier_of(RCTiers.first(part)), RCTiers.COUNT + 1):
			kinds.append(RCTiers.kind(part, tier))
	var named := func(kind: int) -> String: return "%s T%d" % [GUNS[RCTiers.part_of(kind)], RCTiers.tier_of(kind)]
	var out := "<!DOCTYPE html><html lang=\"en\"><meta charset=\"utf-8\"><title>Bay 13 balance</title><style>" \
		+ "body{font:15px/1.5 system-ui;margin:2rem auto;max-width:1100px;padding:0 1rem;background:#14171a;color:#dde2e6}h1,h2{color:#5fd3ee}h2{margin-top:2.2rem}" \
		+ "table{border-collapse:collapse;font-variant-numeric:tabular-nums}td,th{padding:.3rem .7rem;text-align:right;border-bottom:1px solid #2c3238}th{color:#9aa5ad;font-weight:600}" \
		+ "td:first-child,th:first-child{text-align:left}.wide{overflow-x:auto}p{max-width:75ch}</style><h1>Bay 13 balance</h1>" \
		+ "<p>Made by <code>tools/balance.gd</code> from the game's own numbers and damage code. Run it again after changing any.</p>"
	var rows := []
	for kind: int in kinds:
		var each := a_second(kind)
		rows.append([named.call(kind), a_hit(kind), "%.2f" % every(kind), each, "%.1f" % (each / RCTiers.cpu(kind)), RCTiers.cpu(kind), RCTiers.says_rank(RCTiers.rank(kind)), RCTiers.health(kind), RCStash.bolt_cost(kind)])
	out += _table("One gun", "Up close. A plasma shell's is only what it does to the part it strikes, a nano healer's is its damage a second, and a rail gun's seconds between hits count reloading.",
		["Gun", "A hit", "Seconds between", "Damage a second", "The same for each CPU", "CPU", "Ranking", "Health", "Bolts"], rows)
	rows = []
	for kind: int in kinds:
		var row := [named.call(kind)]
		for part in TARGETS:
			var of := RCTiers.at(part, RCTiers.tier_of(kind))
			if part == Part.PILOT:
				of = RCTiers.kind(part, RCTiers.tier_of(kind)) # as strong as its robot's tier
			row.append("" if of < 0 else "%.1f" % (RCTiers.health(of) / a_hit(kind)))
		rows.append(row)
	out += _table("Hits to destroy a part of its own tier", "Straight at it, and nothing else: under 1 has some left over for whatever's behind. A nano healer's are seconds.",
		["Gun"] + TARGETS.map(func(part: int) -> String: return RCGrid.NAMES[part]), rows)
	var against := "A full set of six guns, or three tesla blades, against a bot's robot of the same tier that stands still, from a different side each of %d times. " % tries
	var bursts := "SMGs hold the trigger or fire in short bursts, whichever does more from there. Plasma has to allow for its shells dropping, and for the robot crossing at %d m/s, and is usually %d%% out. " % [CROSSING, GUESS * 100]
	var tapped := {} # whether that's how an SMG does best from there
	rows = []
	for kind: int in kinds:
		for off: float in FROM[RCTiers.part_of(kind)]:
			var done := 0.0
			var killed := 0
			for taps: bool in [false, true] if RCTiers.part_of(kind) == Part.LASER else [false]:
				seed(13)
				var sum := 0.0
				var dead := 0
				for i in ceili(tries / 3.0):
					var one := fight(kind, off, false, TWICE, taps, true)
					sum += one.done / ceili(tries / 3.0)
					dead += one.killed
				if sum > done:
					done = sum
					killed = dead
					tapped[[kind, off]] = taps
			var cpu: int = FULL[RCTiers.part_of(kind)] * RCTiers.cpu(kind)
			rows.append([named.call(kind), _far(off), done / TWICE, "%.1f" % (done / TWICE / cpu), "%.1f" % (100.0 * done / TWICE / _robots_health(RCTiers.tier_of(kind))), "%.1f" % (float(killed) / ceili(tries / 3.0)), "" if RCTiers.part_of(kind) != Part.LASER else "bursts" if tapped.get([kind, off]) else "holding", cpu])
	out += _table("What a full set really does in %d seconds" % TWICE, against.replace(" %d times" % tries, " %d times" % ceili(tries / 3.0)) + bursts + "They aim at the middle of it, and go straight on to another as soon as it's destroyed. That's long enough for a rail gun to use two loads.",
		["Guns", "From", "Damage a second", "The same for each CPU", "% of a robot a second", "Robots destroyed", "Firing", "CPU"], rows)
	for at_guns: bool in [false, true]:
		rows = []
		for kind: int in kinds:
			for off: float in FROM[RCTiers.part_of(kind)]:
				seed(13)
				var times := []
				var firsts := []
				var killed := 0
				var loose := 0
				for i in tries:
					var one := fight(kind, off, at_guns, LONGEST, tapped.get([kind, off], false))
					times.append(one.time)
					firsts.append(one.first)
					killed += one.killed
					loose += one.loose
				var usual := _middling(times)
				if at_guns:
					rows.append([named.call(kind), _far(off), _secs(_middling(firsts)), _secs(usual), "%s to %s" % [_secs(times.min()), _secs(times.max())]])
					continue
				rows.append([named.call(kind), _far(off), _secs(usual), "%s to %s" % [_secs(times.min()), _secs(times.max())], "%d%%" % roundi(100.0 * loose / maxi(killed, 1))])
		if at_guns:
			out += _table("Seconds to shoot its guns off", against + bursts + "They aim at whichever's nearest. It has seven, or fewer in low tiers. 0 is with the first shots.",
				["Guns", "From", "The first", "All of them, or it's destroyed", "Quickest to slowest"], rows)
		else:
			out += _table("Seconds to destroy one robot, aiming at the middle of it", against + bursts + "0 is with the first shots. Fell apart is how many still had a seat, but nothing left holding it on.",
				["Guns", "From", "Seconds, usually", "Quickest to slowest", "Fell apart"], rows)
	rows = []
	for tier in range(3, RCTiers.COUNT + 1):
		var healer := RCTiers.kind(Part.NANO, tier)
		var one := _robot(tier, 1)
		var heals := tune.nano_heal * RCTiers.strength(healer)
		rows.append(["T%d" % tier, heals, a_second(RCTiers.kind(Part.LASER, tier)), "%.2f" % (heals / a_second(RCTiers.kind(Part.LASER, tier))), one.full_health(), "%.0f" % (one.full_health() / heals / 6.0)])
		one.free()
	out += _table("Healing", "", ["Tier", "One healer heals a second", "One SMG does a second", "Healers' share of that", "Health of a bot's robot", "Seconds for six to heal all of it"], rows)
	rows = []
	for tier in range(1, RCTiers.COUNT + 1):
		var kind := RCTiers.at(Part.MINI_THRUSTER, tier)
		var push := tune.thruster_force * RCTiers.push(kind)
		rows.append(["T%d" % tier, push, "%.0f" % (push / RCTiers.cpu(kind)), "%.0f" % (push / RCTiers.mass(kind)), RCTiers.cpu(kind), RCTiers.mass(kind), RCTiers.health(kind),
			"%.1f" % (RCTiers.health(kind) / a_hit(RCTiers.kind(Part.LASER, tier))), "%.1f" % (RCTiers.health(RCTiers.at(Part.WHEEL, tier)) / a_hit(RCTiers.kind(Part.LASER, tier)))])
	out += _table("Thrusters", "Their top speed is the same at every tier: %d m/s." % tune.thruster_max_speed, ["Tier", "Push, N", "For each CPU", "For each kg", "CPU", "Kg", "Health", "SMG hits to destroy", "A wheel takes"], rows)
	return out + "</html>\n"

func _table(title: String, about: String, heads: Array, rows: Array) -> String:
	print("\n## ", title)
	print(" | ".join(heads))
	var out := "<h2>%s</h2><p>%s</p><div class=\"wide\"><table><tr>%s</tr>" % [title, about, "".join(heads.map(func(h: String) -> String: return "<th>%s</th>" % h))]
	for row: Array in rows:
		var said := row.map(func(what: Variant) -> String: return str(roundi(what)) if what is float else str(what))
		print(" | ".join(said))
		out += "<tr>%s</tr>" % "".join(said.map(func(what: String) -> String: return "<td>%s</td>" % what))
	return out + "</table></div>"
