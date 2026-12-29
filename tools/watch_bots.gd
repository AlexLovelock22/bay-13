extends SceneTree
## Has bots fight each other with nobody watching, much faster than they really would, and says how they did:
##   Godot --headless --fixed-fps 120 --path <this folder> --script res://tools/watch_bots.gd -- --tier=1 --seconds=240 --seed=1
## --team=rail_wheels,healer_hover has teams of those instead of the tier's own (net/bot_robots.gd).
## --against=plasma_wheels,plasma_hover gives the second team those, so that two kinds of gun can be weighed against each other.
## --set=plasma_damage:30,plasma_direct:150 tries other numbers than those in build/tuning.gd.
## Clean says how tidily they go about it, for what each gets about on: how many times a minute they change between forwards and backwards, swing
## from side to side, and set off another way before they've got to where they were going. Then for what share of the time they stand about with
## nobody to fight, are up against two or more with none of their team near, and shoot at the same enemy as the nearest of their team who's fighting.
## --tell=1 says what each was up to whenever it got stuck.
## Harm is counted in whole robots: 1.0 is as much health as whoever it hit was built with.
## Stuck is trying to go somewhere and not getting anywhere. Touching is up against another robot, and scraping is up against anything else.

const SLOW := 1.0 # m/s: less than this, over WINDOW, while trying to move
const WINDOW := 2.0

class Seen:
	var entry: RCArena.Entry
	var bot: RCWanderer
	var kind := ""
	var was := Vector3.INF
	var out := -1.0 # when it was first clear of its base
	var tried := 0.0 # seconds of the window
	var since := 0.0
	var way := 0.0 # which way it was last going
	var turned := -INF # when that last changed
	var side := 0.0 # and turning
	var goal := Vector3.INF
	var left := 0.0 # how far it had to go to that
	var idle := 0.0
	var charging := 0.0 # how long till its plasma cannons were ready, last time
	var loaded := [] # its rail guns with a shot in them, last time

class Watcher extends Node:
	var arena: RCArena
	var all: Array[Seen] = []
	var time := 0.0
	var until := 240.0
	var alive := 0.0
	var stuck := 0.0 # on the way somewhere
	var stuck_there := 0.0 # with somebody to fight
	var travelling := 0.0
	var touching := 0.0
	var scraping := 0.0
	var wet := 0.0
	var gone := 0.0 # metres
	var first := -1.0 # when anybody was first hurt
	var kills := {} # kind -> how many
	var deaths := {}
	var by_team := [0, 0, 0.0, 0.0] # each team's kills, then the harm each did: tools/gun_fights.py goes by these
	var healed := {}
	var needed := [0, 0, 0] # how often a healer had someone to heal, near enough, and nothing between them
	var blown := 0
	var blocks := Vector2.ZERO # seconds a healer's been in the way of one of its team who was trying to get by, and that healers have been alive
	var harm := {} # kind -> how much it did to others
	var lived := {} # kind -> seconds
	var aiming := {} # kind -> seconds it could see an enemy in reach, with its guns ready
	var waits := {} # what a rail gun with somebody to shoot was waiting for -> seconds
	var clean := {} # wheels, hover or legs -> the sums for what's said about Clean
	var fighting := { lasted = 0.0, turns = 0, shuffles = 0, swings = 0, minds = 0 } # the same, only while they've an enemy
	var doings := {} # what they were up to each time
	var volleys := {} # kind -> how many times its plasma cannons have gone off, how many shells that was, and how many of those hurt anybody
	var rails := {} # what became of each rail gun's shot -> how many
	var rail_off := PackedFloat32Array() # and how many metres each was going to be off the middle of them
	var ranges := {} # kind -> how far off they were each time they fired
	var spots := {} # where they got stuck
	var over := {} # which ways across were used: north, middle, south
	var spent := 0
	var shots := {}
	var done := false
	var tell := false
	var inside := {} # how many of one team were in the ship at once -> how many looks found that
	var headed := {} # and how many were taking each way
	var looks := 0
	var close := {} # kind -> looks at it, and how many of those found it up against an enemy
	var loading := {} # kind -> looks at it while it was reloading, and how many of those found an enemy who could see it

	func _physics_process(delta: float) -> void:
		if done:
			return
		time += delta
		var from := Time.get_ticks_usec()
		for one in all:
			one.bot.step(delta)
		spent += Time.get_ticks_usec() - from
		arena.step(delta)
		if Engine.get_physics_frames() % 120 == 0:
			_count_lanes()
		for one in all:
			_look(one, delta)
		if time >= until:
			done = true
			_say()
			get_tree().quit()

	func _process(delta: float) -> void:
		if not done:
			arena.draw(delta)
			arena.act(delta)

	func _look(one: Seen, delta: float) -> void:
		var robot := one.entry.robot
		if not robot:
			one.was = Vector3.INF
			return
		alive += delta
		lived[one.kind] = lived.get(one.kind, 0.0) + delta
		if one.entry.foe and is_instance_valid(one.entry.foe) and one.bot._is_ready():
			aiming[one.kind] = aiming.get(one.kind, 0.0) + delta
		if robot.guns.has_nano():
			blocks += Vector2(delta if _in_the_way(one, robot) else 0.0, delta)
		_look_tidy(one, robot, delta)
		if robot.guns._plasma_wait > one.charging:
			volleys[one.kind] = volleys.get(one.kind, Vector3i.ZERO) + Vector3i(1, mini(robot.weapons.size(), RCWeapons.MAX_CANNONS), 0)
		one.charging = robot.guns._plasma_wait
		if robot.guns.has_rails():
			_look_at_rails(one, robot)
		if not is_instance_valid(one.bot._enemy):
			travelling += delta
		var here := robot.body.position - arena.position
		for body in robot.body.get_colliding_bodies():
			if body is RigidBody3D:
				touching += delta
				break
		for body in robot.body.get_colliding_bodies():
			if not body is RigidBody3D:
				scraping += delta
				break
		if one.out < 0.0 and here.distance_to(one.entry.place.origin - arena.position) > 60.0:
			one.out = time
		if robot.wet > 0.05:
			if tell and fmod(wet, 2.0) < delta:
				print("WET %.0f s %s, at %.1f,%.1f,%.1f  going to %s" % [time, one.kind, here.x, here.y, here.z, (one.bot._goal - arena.position).snappedf(0.1)])
			wet += delta
		if absf(here.x) < 12.0:
			var way := "north" if here.z < -140.0 else "south" if here.z > 100.0 else "middle"
			over[way] = over.get(way, 0.0) + delta
		if first < 0.0 and robot.wholeness() < 0.999:
			first = time
		if robot.guns.mended > 0.0:
			healed[one.kind] = healed.get(one.kind, 0.0) + robot.guns.mended
			robot.guns.mended = 0.0
		if (Engine.get_physics_frames() + all.find(one)) % 60 == 0:
			var patient: RCRobot = one.bot._patient
			if is_instance_valid(patient) and patient.alive:
				needed[0] += 1
				if patient.middle().distance_to(robot.middle()) < arena.tune.nano_range:
					needed[1] += 1
					needed[2] += int(arena.clear(robot.middle(), patient.middle()))
			_look_close(one, robot)
		var controls := one.entry.controls
		if controls.firing and is_instance_valid(one.bot._enemy) and one.bot._enemy.alive and one.bot._enemy.is_inside_tree():
			if not ranges.has(one.kind):
				ranges[one.kind] = PackedFloat32Array()
			ranges[one.kind].append(robot.middle().distance_to(one.bot._enemy.middle()))
		if one.was == Vector3.INF:
			one.was = here
			one.since = 0.0
			one.tried = 0.0
		one.since += delta
		if absf(controls.throttle) > 0.1:
			one.tried += delta
		if one.since >= WINDOW:
			var far := here.distance_to(one.was)
			gone += far
			if one.tried > WINDOW * 0.6 and far < SLOW * WINDOW:
				if is_instance_valid(one.bot._enemy):
					stuck_there += WINDOW
				else:
					stuck += WINDOW
				var spot := Vector2i(roundi(here.x / 10.0) * 10, roundi(here.z / 10.0) * 10)
				spots[spot] = spots.get(spot, 0.0) + WINDOW
				if tell and "_backing" in one.bot:
					var touched := robot.body.get_colliding_bodies().map(func(b: Node) -> String: return "robot" if b is RigidBody3D else "wall")
					var bot := one.bot
					print("STUCK %.0f s %s, %.1f m/s, at %.1f,%.1f,%.1f facing %.0f by %s  throttle %.1f steer %.1f  backing %.1f jams %.1f  leg %d/%d next %s left %.0f  foe %s sight %s hold %.1f hiding %s" % [time, one.kind, robot.body.linear_velocity.length(), here.x, here.y, here.z, rad_to_deg(atan2(robot.body.basis.z.x, robot.body.basis.z.z)), touched, controls.throttle, controls.steer, bot._backing, bot._jams, bot._leg, bot._way.size(), (bot._way[mini(bot._leg, bot._way.size() - 1)] - arena.position).snappedf(0.1) if bot._way else "-", bot._left_to_go(robot.body.position), bot._enemy != null, bot._in_sight, bot._hold, bot._hiding])
			one.was = here
			one.since = 0.0
			one.tried = 0.0

	func _look_tidy(one: Seen, robot: RCRobot, delta: float) -> void:
		var sums: Dictionary = clean.get_or_add(one.kind.get_slice("_", 1), { lived = 0.0, flips = 0, swings = 0, minds = 0, idle = 0.0, fights = 0.0, alone = 0.0, paired = 0.0, same = 0.0 })
		sums.lived += delta
		var rolling := robot.body.linear_velocity.dot(robot.body.basis.z)
		var doing := "unsticking" if one.bot._backing > 0.0 else "fighting" if one.bot._enemy else "travelling"
		if doing == "fighting":
			fighting.lasted += delta
		if absf(rolling) > 1.0:
			if signf(rolling) == -one.way:
				sums.flips += 1
				if doing == "fighting":
					fighting.turns += 1
					fighting.shuffles += int(time - one.turned < 4.0)
				one.turned = time
				doings["back and forth, " + doing] = doings.get("back and forth, " + doing, 0) + 1
			one.way = signf(rolling)
		if absf(robot.body.angular_velocity.y) > 0.35:
			if signf(robot.body.angular_velocity.y) == -one.side:
				sums.swings += 1
				fighting.swings += int(doing == "fighting")
				doings["swings, " + doing] = doings.get("swings, " + doing, 0) + 1
			one.side = signf(robot.body.angular_velocity.y)
		if one.bot._goal != one.goal:
			if one.goal.is_finite() and one.bot._goal.is_finite() and one.left > 6.0 and (one.goal - robot.body.position).angle_to(one.bot._goal - robot.body.position) > 0.8:
				sums.minds += 1
				fighting.minds += int(doing == "fighting")
				doings["minds, " + doing] = doings.get("minds, " + doing, 0) + 1
			one.goal = one.bot._goal
		one.left = one.bot._left_to_go(robot.body.position)
		var foe := one.entry.foe
		var fights := is_instance_valid(foe) and foe.alive
		one.idle = 0.0 if fights or is_instance_valid(one.bot._enemy) or robot.body.linear_velocity.length() > 1.0 else one.idle + delta
		if one.idle > 2.0:
			sums.idle += delta
		if not fights:
			return
		sums.fights += delta
		var against := 0
		var near := false
		var mate: RCRobot
		var nearest := 70.0
		for other in all:
			var them := other.entry.robot
			if other == one or not them or not them.alive:
				continue
			var away := them.middle().distance_to(robot.middle())
			if other.entry.team != one.entry.team:
				against += int(is_instance_valid(other.entry.foe) and other.entry.foe == robot)
				continue
			near = near or away < 45.0
			if away < nearest and is_instance_valid(other.entry.foe) and other.entry.foe.alive:
				nearest = away
				mate = other.entry.foe
		sums.alone += delta if against > 1 and not near else 0.0
		if mate:
			sums.paired += delta
			sums.same += delta if mate == foe else 0.0

	func _in_the_way(one: Seen, robot: RCRobot) -> bool:
		for other in arena.entries:
			if other == one.entry or other.team != one.entry.team or not other.robot or not other.robot.alive or absf(other.controls.throttle) < 0.1 or other.robot.body.linear_velocity.length() > 2.0:
				continue
			var ahead := other.robot.body.basis.z * signf(other.controls.throttle)
			var off := robot.box_middle() - other.robot.box_middle()
			var on := off.dot(ahead)
			if on > 0.0 and on < 11.0 and (off - ahead * on).length() < 5.0:
				return true
		return false

	func _look_at_rails(one: Seen, robot: RCRobot) -> void:
		var loaded := robot.weapons.filter(func(w: RCRobot.Weapon) -> bool: return w.loaded)
		for gun: RCRobot.Weapon in one.loaded:
			if gun in loaded or not gun in robot.weapons:
				continue
			var foe: RCRobot = one.bot._enemy
			if not is_instance_valid(foe) or not foe.alive:
				continue
			var muzzle: Dictionary = robot.guns._muzzle(gun)
			var from: Vector3 = muzzle.from
			var to := foe.middle()
			rail_off.append(Geometry3D.get_closest_point_to_segment_uncapped(to, from, from + muzzle.dir).distance_to(to))
			var struck: Dictionary = arena.trace(from, muzzle.dir, 1000.0, robot)
			var what := "nothing"
			if struck and struck.get("robot"):
				what = "an enemy" if not robot.same_side(struck.robot) else "its own team"
			elif struck and struck.distance < from.distance_to(to) - foe.extent * 2.0:
				what = "something in the way"
			elif struck:
				what = "past them"
			rails[what] = rails.get(what, 0) + 1
			if tell:
				print("RAIL %.0f s: %s  %.0f m, off %.1f, aim off by %.1f, them at %.1f m/s, itself %.1f m/s, turned to %.1f deg" % [time, what, from.distance_to(to), rail_off[-1], one.bot._mark.distance_to(one.bot._part_of(foe)), foe.body.linear_velocity.length(), robot.body.linear_velocity.length(), rad_to_deg((robot.at * robot.gun(gun)).basis.z.angle_to(robot.guns.aim_point - (robot.at * robot.gun(gun)).origin))])
		one.loaded = loaded
		var bot := one.bot
		if not one.entry.foe or not is_instance_valid(one.entry.foe) or not bot._is_ready():
			return
		var why := "its next shot"
		var gun := robot.guns.next_gun
		if robot.body.linear_velocity.length() > 4.0:
			why = "stopping"
		elif bot._masked > 0.0:
			why = "something in the way"
		elif not gun:
			why = "no gun reaches"
		elif not bot._clear:
			var at := robot.at * robot.gun(gun)
			why = "turning" if at.basis.z.angle_to(bot._mark - at.origin) > RCWeapons.FORGIVE else "looking" if bot._mark.distance_to(bot._part_of(one.entry.foe)) > 1.5 else "steadying"
		elif bot._rest <= 0.0:
			why = "nothing"
		waits[why] = waits.get(why, 0.0) + 1.0 / 120.0

	func _count_lanes() -> void:
		looks += 2
		for team in 2:
			var there := 0
			for one in all:
				if one.entry.team == team and one.entry.robot:
					var at := one.entry.robot.body.position - arena.position
					there += 1 if absf(at.x) < 125.0 and absf(at.z) < 30.0 else 0
					headed[one.entry.lane] = headed.get(one.entry.lane, 0) + 1
			inside[there] = inside.get(there, 0) + 1

	func _look_close(one: Seen, robot: RCRobot) -> void:
		var nearest := INF
		var seen := false
		var reloading := robot.guns.charge() > 0.4 and robot.guns.charge() < 0.8 # once it's had time to go somewhere
		for other in arena.entries:
			if other.team != one.entry.team and other.robot and other.robot.alive:
				var away := other.robot.middle().distance_to(robot.middle())
				nearest = minf(nearest, away)
				if reloading and away < 120.0 and not seen:
					seen = arena.clear(other.robot.middle() + Vector3.UP * 2.0, robot.middle())
		if nearest < 120.0:
			_note(close, one.kind, nearest < 11.0)
			if reloading:
				_note(loading, one.kind, seen)

	func _note(what: Dictionary, kind: String, yes: bool) -> void:
		var was: Vector2i = what.get(kind, Vector2i.ZERO)
		what[kind] = was + Vector2i(1, 1 if yes else 0)

	func _on_spawned(entry: RCArena.Entry) -> void:
		for one in all:
			if one.entry == entry:
				_mind(one)

	func _mind(one: Seen) -> void:
		var robot := one.entry.robot
		robot.number = all.find(one)
		robot.body.contact_monitor = true
		robot.body.max_contacts_reported = 8
		one.loaded = []
		robot.guns.hit.connect(func(_destroyed: bool, _shielded: bool) -> void:
			if one.kind.begins_with("plasma"):
				volleys[one.kind] = volleys.get(one.kind, Vector3i.ZERO) + Vector3i(0, 0, 1))
		robot.guns.dealt.connect(func(to: RCRobot, amount: float, _place: Vector3) -> void:
			harm[one.kind] = harm.get(one.kind, 0.0) + amount / to.full_health()
			by_team[2 + one.entry.team] += amount / to.full_health()
			if robot.guns.has_rails():
				rails["hits"] = rails.get("hits", 0) + 1)
		robot.destroyed.connect(func() -> void:
			deaths[one.kind] = deaths.get(one.kind, 0) + 1
			if robot.hurt_by >= 0 and robot.hurt_by < all.size():
				var by := all[robot.hurt_by].kind
				kills[by] = kills.get(by, 0) + 1
				by_team[all[robot.hurt_by].entry.team] += 1
			else:
				blown += 1)

	func _say() -> void:
		var share := func(what: float) -> String: return "%.1f%%" % (100.0 * what / alive)
		print("BOTS %.0f s: stuck %.1f%% of the way there, %.1f%% of fights  touching %s  scraping %s  wet %s  %.1f m/s  first hurt at %.0f s  %.0f us a step for each" % [time, 100.0 * stuck / maxf(travelling, 1.0), 100.0 * stuck_there / maxf(alive - travelling, 1.0), share.call(touching), share.call(scraping), share.call(wet), gone / alive, first, float(spent) / (time * 120.0) / all.size()])
		var outs := all.map(func(one: Seen) -> float: return one.out if one.out > 0.0 else time)
		outs.sort()
		print("  clear of the base: the first in %.0f s, half in %.0f s, all in %.0f s" % [outs[0], outs[outs.size() / 2], outs[-1]])
		if blocks.y > 0.0:
			print("  healers in the way of somebody: %.1f%% of the time" % (100.0 * blocks.x / blocks.y))
		if healed:
			print("  healed, in whole robots: %s  someone to heal %d times, near enough %d, in sight %d" % [healed, needed[0], needed[1], needed[2]])
		print("  kills %s  deaths %s  by nobody %d  over the river %s" % [kills, deaths, blown, over.keys().map(func(way: String) -> String: return "%s %.0f s" % [way, over[way]])])
		print("  harm done, for each minute alive: ", lived.keys().map(func(kind: String) -> String: return "%s %.2f" % [kind, 60.0 * harm.get(kind, 0.0) / lived[kind]]), "  for each minute with a shot: ", lived.keys().map(func(kind: String) -> String: return "%s %.2f" % [kind, 60.0 * harm.get(kind, 0.0) / maxf(aiming.get(kind, 0.0), 1.0)]), "  with a shot: ", lived.keys().map(func(kind: String) -> String: return "%s %.0f%%" % [kind, 100.0 * aiming.get(kind, 0.0) / lived[kind]]))
		print("  harm done in all: ", harm)
		print("  TEAMS kills %d %d  harm %.2f %.2f" % by_team)
		print("  untidy while: ", doings)
		var per := 60.0 / maxf(fighting.lasted, 1.0)
		print("  fighting: a minute, back and forth %.2f  of them within 4 s of the last %.2f  swings %.2f  changes of mind %.2f  (%.0f s)" % [fighting.turns * per, fighting.shuffles * per, fighting.swings * per, fighting.minds * per, fighting.lasted])
		for mover: String in clean:
			var c: Dictionary = clean[mover]
			print("  clean %s: a minute, back and forth %.1f  swings %.1f  changes of mind %.1f   idle %.1f%%  outnumbered %.1f%%  same target %.0f%%  (%.0f s)" % [mover, 60.0 * c.flips / c.lived, 60.0 * c.swings / c.lived, 60.0 * c.minds / c.lived, 100.0 * c.idle / c.lived, 100.0 * c.alone / maxf(c.fights, 1.0), 100.0 * c.same / maxf(c.paired, 1.0), c.lived])
		if volleys:
			print("  plasma volleys, shells, and those that hurt somebody: %s" % volleys)
		if waits:
			print("  rail guns with somebody to shoot, waiting for: ", waits.keys().map(func(why: String) -> String: return "%s %.0f s" % [why, waits[why]]))
		if rail_off:
			rail_off.sort()
			print("  rail shots, and what they hit: %s  off by %.1f m (middle half %.1f to %.1f)" % [rails, rail_off[rail_off.size() / 2], rail_off[rail_off.size() / 4], rail_off[rail_off.size() * 3 / 4]])
		for kind: String in ranges:
			var far: PackedFloat32Array = ranges[kind]
			far.sort()
			print("  %s fired for %.0f s, from %.0f m (middle half %.0f to %.0f)" % [kind, far.size() / 120.0, far[far.size() / 2], far[far.size() / 4], far[far.size() * 3 / 4]])
		var counts := inside.keys()
		counts.sort()
		print("  of a team, in the ship at once: ", counts.map(func(n: int) -> String: return "%d for %.0f%%" % [n, 100.0 * inside[n] / looks]), "  taking each way: ", headed.keys().map(func(way: String) -> String: return "%s %.1f" % [way, float(headed[way]) / looks]))
		print("  with an enemy about, up against one: ", close.keys().map(func(kind: String) -> String: return "%s %.0f%%" % [kind, 100.0 * close[kind].y / close[kind].x]))
		print("  halfway through reloading, an enemy could see it: ", loading.keys().map(func(kind: String) -> String: return "%s %.0f%%" % [kind, 100.0 * loading[kind].y / loading[kind].x]))
		var worst := spots.keys()
		worst.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return spots[a] > spots[b])
		print("  worst places: ", worst.slice(0, 12).map(func(at: Vector2i) -> String: return "%s %.0f s" % [at, spots[at]]))

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	await process_frame
	Engine.physics_ticks_per_second = 120
	Engine.max_physics_steps_per_frame = 1
	var options := { tier = "1", seconds = "240", seed = "1", fill = "6", tell = "", team = "", against = "", set = "" }
	for said in OS.get_cmdline_user_args():
		options[said.trim_prefix("--").get_slice("=", 0)] = said.get_slice("=", 1)
	seed(int(options.seed))
	var watcher := Watcher.new()
	watcher.tell = options.tell != ""
	watcher.until = float(options.seconds)
	var tune := RCTuning.new()
	for change: String in options.set.split(",", false):
		tune.set(change.get_slice(":", 0), float(change.get_slice(":", 1)))
	watcher.arena = RCArena.new(tune, RCStage.new(), RCModes.MAP)
	watcher.add_child(watcher.arena)
	root.add_child(watcher)
	watcher.arena.open()
	watcher.set_physics_process(false)
	for team in 2:
		var said: String = options.against if team == 1 and options.against else options.team
		var robots: Array = Array(said.split(",")) if said else RCBotRobots.TEAMS[int(options.tier) - 1]
		for slot in int(options.fill):
			var one := Seen.new()
			one.kind = robots[slot % robots.size()]
			one.entry = watcher.arena.join(RCBotRobots.design(one.kind, int(options.tier)), team, RCArena.start_of(team, slot), RCControls.new())
			one.bot = RCWanderer.new(one.entry, watcher.arena)
			watcher.all.append(one)
			watcher._mind(one)
	watcher.arena.spawned.connect(watcher._on_spawned)
	watcher.set_physics_process(true)
