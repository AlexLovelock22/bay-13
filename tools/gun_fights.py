"""Has bots with one kind of gun fight bots with another, several fights at once with no picture, and says which guns come out ahead:
    python tools/gun_fights.py --tier=4 --minutes=20 [--jobs=6] [--set=rail_damage:700] [--only=rail] [--project=folder] [--godot=file]
Two kinds of fight, on wheels, changing sides each time as the map isn't quite the same on both:
  one gun  all six on a team have the same gun
  swap     two of the same mixed team, but one robot on the first has another gun in place of an SMG
Each is tools/watch_bots.gd. A side's share is how many of the kills were its own: 50% is even. The range after it is where it'd be 19 times
in 20. Guns with a wide one need more fights. Bots don't aim like people do: see what it says as a hint, most of all for rail guns."""
import concurrent.futures as pool, json, math, os, re, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
said = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:])
TIER, MINUTES, JOBS = int(said.get("tier", 4)), float(said.get("minutes", 20)), int(said.get("jobs", 6))
PROJECT = said.get("project", ROOT)
GODOT = said.get("godot", r"C:\Users\kloak\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe")
SECONDS = 240
STARTS = {"smg": 1, "plasma": 1, "rail": 2, "healer": 3, "tesla": 4}
have = [g for g in STARTS if STARTS[g] <= TIER]
alone = [g for g in have if g != "healer"]                                 # healers can't win on their own
MIXED = {1: ["smg", "smg", "plasma", "plasma", "smg"], 2: ["smg", "smg", "plasma", "rail", "plasma"], 3: ["smg", "smg", "plasma", "rail", "healer"]}.get(TIER, ["smg", "plasma", "rail", "healer", "tesla"])
team = lambda guns: ",".join(g + "_wheels" for g in guns)
fights = [("one gun", a, b, team([a]), team([b])) for i, a in enumerate(alone) for b in alone[:i]]
fights += [("swap", g, "smg", team([g] + MIXED), team(["smg"] + MIXED)) for g in have if g != "smg"]
if said.get("only"):                                                        # just the fights with that one
    fights = [f for f in fights if said["only"] in f[1:3]]
began = time.time()
longest = 60.0


def fight(which, turned, seed):
    global longest
    _, _, _, a, b = fights[which]
    if turned:
        a, b = b, a
    at = time.time()
    if at - began + longest > MINUTES * 60:
        return None
    done = subprocess.run([GODOT, "--headless", "--fixed-fps", "120", "--path", PROJECT, "--script", "res://tools/watch_bots.gd", "--", "--seconds=%d" % SECONDS,
        "--tier=%d" % TIER, "--seed=%d" % seed, "--team=" + a, "--against=" + b, "--set=" + said.get("set", "")],
        capture_output=True, text=True, errors="replace", creationflags=getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0))
    longest = max(longest, time.time() - at)
    found = re.search(r"TEAMS kills (\d+) (\d+)  harm ([\d.]+) ([\d.]+)", done.stdout)
    if not found:
        print("A fight went wrong:", done.stdout[-300:], done.stderr[-300:], flush=True)
        return None
    k = [float(v) for v in found.groups()]
    return [which] + ([k[1], k[0], k[3], k[2]] if turned else k)


results = []
with pool.ThreadPoolExecutor(JOBS) as run:
    waiting = [run.submit(fight, w, turned, 100 + r) for r in range(100) for w in range(len(fights)) for turned in (0, 1)]
    for one in pool.as_completed(waiting):
        if one.result():
            results.append(one.result())


def share(rows, a, b):
    """How much of it was the first side's, and how sure that is, going by how the fights differ."""
    mine, all_ = sum(r[a] for r in rows), sum(r[a] + r[b] for r in rows)
    if len(rows) < 2 or not all_:
        return "      ?      "
    p, n = mine / all_, len(rows)
    off = math.sqrt(sum((r[a] - p * (r[a] + r[b])) ** 2 for r in rows) * n / (n - 1)) / all_
    return "%3.0f%% +-%2.0f" % (100 * p, 196 * off)


print("TIER %d, %d fights of %d s in %.0f minutes%s" % (TIER, len(results), SECONDS, (time.time() - began) / 60, ", with " + said["set"] if said.get("set") else ""))
for w, (sort, a, b, _, _) in enumerate(fights):
    rows = [r for r in results if r[0] == w]
    print("%-8s %-7s against %-7s  kills %s   harm %s   (%d kills in %d fights)" % (sort, a, b, share(rows, 1, 2), share(rows, 3, 4), sum(r[1] + r[2] for r in rows), len(rows)))
os.makedirs(os.path.join(ROOT, "builds"), exist_ok=True)
json.dump({"tier": TIER, "set": said.get("set", ""), "fights": [f[:3] for f in fights], "results": results}, open(os.path.join(ROOT, "builds", "gun_fights_%d.json" % TIER), "w"))
