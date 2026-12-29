"""Builds the tesla blades from scratch: the TB-20, tier 5's -> art/tesla.blend, and the TB-16, tier 4's -> art/tesla4.blend. They're bolted
straight to a block: forward is out from its face. Tier 4's has two emitters on each arm, not three, and its arms are LESS shorter.

    blender -b --python tools/make_tesla.py -- 5                     the model (REPLACES art/tesla.blend, or tesla4.blend with 4)
    python tools/tesla_markings.py                                   their lettering and panel lines
    blender -b art/tesla.blend --python tools/bake_part.py -- tesla  its textures -> parts/tesla_*.png (or tesla4, for both)

then tools/make_parts.py puts tier 5's in the game, and tools/export_tesla4.py tier 4's.

To change the model by hand, edit the .blend and run only the last two.

Two pieces: the body, with its origin in the middle of its base's back, and one arm, lying straight ahead with its origin on the
elbow's pin and its emitters on its -side. Both arms are that one: turned out by SPLAY at ELBOW, and for the other side the
whole thing is rolled over, which is why its top and bottom are the same. The plasma between them isn't modelled here.

All the sizes below are for a blade half as long and half as wide. grow() doubles it, but only makes it as thick as one block, and
keeps what's round round. So in the game its elbows are at twice ELBOW.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

ELBOW = (.400, .500)            # forward, side
SPLAY = math.radians(40.5)      # how far out from straight ahead the arms point
TIER = int(sys.argv[sys.argv.index("--") + 1]) if "--" in sys.argv else 5
LESS = .28 if TIER == 4 else 0                          # everything past the first emitter is this much nearer
EMITTERS = ((.265, .92), (.862 - LESS, 1.16)) if LESS else ((.265, .92), (.545, 1.0), (.862, 1.16))     # how far along the arm, and how big
FACE = {a: .104 if big > 1.1 else .080 for a, big in EMITTERS}          # how far to the side of the arm's middle each stands
FEEDS = ((.345, .430),) if LESS else ((.345, .465), (.632, .725))       # between the emitters


THICK = 1.6                     # how much thicker the arms get, and bolts bigger
BODY = 1.375                    # and the body
_stud = stud


def stud(p, *more, **named):
    _stud(p, *more, **named)
    part_kit.pieces[-1]["bolt"] = p


def grow(since, place):
    """Moves every point of the pieces made after the first `since` to place(forward, side, up). Bolts keep their shape."""
    for o in part_kit.pieces[since:]:
        bolt_ = o.get("bolt")
        if bolt_:
            old, new = at(bolt_), at(place(*bolt_))
        for v in o.data.vertices:
            v.co = new + (v.co - old) * THICK if bolt_ else at(place(-v.co.y, v.co.x, v.co.z))
        o.data.update()


def octagon(f, s0, s1, u, c, lean=0.0):
    """A section across something lying forward: from side s0 to s1, u up and down, with its corners cut off."""
    return [(f + lean * s, s, z) for s, z in ((s0 + c, u), (s1 - c, u), (s1, u - c), (s1, c - u), (s1 - c, -u), (s0 + c, -u), (s0, c - u), (s0, u - c))]


def bar(sections, mat, bevel=.004):
    hull([p for x in sections for p in octagon(*x)], mat, bevel)
    return part_kit.pieces[-1]


def slab(outline, u0, u1, inset, mat, bevel=.003, both=True):
    """A plate lying flat: an outline of (forward, side), a little smaller at the top."""
    mf, ms = (sum(p[i] for p in outline) / len(outline) for i in (0, 1))
    top = [(f - math.copysign(min(inset, abs(f - mf)), f - mf), s - math.copysign(min(inset, abs(s - ms)), s - ms)) for f, s in outline]
    for k in (1, -1) if both else (1,):
        hull([(f, s, u0 * k) for f, s in outline] + [(f, s, u1 * k) for f, s in top], mat, bevel)


def spin(profile, n, mat, f, u=0.0, turn=0.0, smooth=True, bevel=0.0, closed=False, sides=(1, -1)):
    """Spun round an axis going across, at (f, u). Profile: (side, radius)."""
    return lathe(profile, n, mat, closed, bevel, turn, smooth, lambda a, x, y: (f + x, a, u + y), sides)


# ================================================================ THE ARM, straight ahead from its elbow
# ---- the elbow: a flat steel knuckle on a big pin
KNUCKLE = [(-.086, -.034), (-.050, -.080), (.034, -.080), (.090, -.048), (.090, .044), (.040, .080), (-.046, .080), (-.086, .038)]
hull([(f * .84, s * .84, u) for f, s in KNUCKLE for u in (-.092, .092)], "FRAME", .003)
for k in (1, -1):
    hull([(f * r, s * r, u * k) for r, u in ((1, .058), (1, .106), (.80, .124)) for f, s in KNUCKLE], "FRAME", .004)
    post(0, 0, [(k * .120, .046), (k * .130, .046), (k * .134, .042), (k * .134, .031), (k * .126, .027), (k * .126, 0)][::k], 28, "STEEL")
    post(0, 0, [(k * .124, .018), (k * .134, .018), (k * .137, .015), (k * .137, 0)][::k], 6, "STEEL", 0, 0, False)
    for f, s_ in ((-.052, 0), (.054, -.036), (.054, .034)):
        stud((f, s_, k * .1235), (0, 0, k), .008, .006)
hull([(f * .92, s * .92, u) for f, s in KNUCKLE for u in (-.012, .012)], "STEEL", .002)
for k in (1, -1):
    hull([(f, s, u * k) for f, s in ((.030, -.050), (.110, -.056), (.110, .052), (.030, .050)) for u in (.020, .086)], "FRAME", .003)

# ---- the beam: a dark frame inside worn covers
bar([(.060, -.070, .064, .094, .018), (.800 - LESS, -.070, .064, .094, .018)], "FRAME")
cover = bar([(.112, -.080, .052, .116, .026), (.728 - LESS, -.080, .052, .116, .026)], "SHELL", .005)
def windows():
    for a, big in EMITTERS[:-1]:                                         # where the emitters go in
        hull([(f, s, u) for f in (a - .079 * big, a + .079 * big) for s in (-.12, -.066) for u in (-.082, .082)], "TRIM", 0)
    for k in () if LESS else (1, -1):                                    # a sunk grille, and a sunk tray
        hull([(f, s, u * k) for f, s in ((.616, -.040), (.700, -.040), (.700, .014), (.688, .026), (.628, .026), (.616, .014)) for u in (.106, .13)], "TRIM", 0)
    hull([(f, s, u) for f in (.345, .430 if LESS else .462) for s in (-.12, -.071) for u in (-.046, .046)], "TRIM", 0)
cut(cover, windows)
soften(cover, 30)
for k in () if LESS else (1, -1):
    for i in range(6):
        f = .6235 + i * .0128
        hull([(f + d + e, s, u * k) for s in (-.036, .022) for d, e, u in ((0, 0, .105), (.0065, 0, .105), (0, .0035, .1145), (.0055, .0035, .1145))], "STEEL", 0)
    for f, s in ((.608, -.047), (.708, -.047), (.608, .033), (.708, .033)):
        stud((f, s, k * .1155), (0, 0, k), .0055, .004)
for f0, f1 in ((.098, .124), (.716 - LESS, .742 - LESS)):                              # collars at both ends of the covers
    bar([(f0, -.087, .070, .122, .028), (f1, -.087, .070, .122, .028)], "FRAME", .004)
    c = (f0 + f1) / 2
    for k in (1, -1):
        for s in (-.045, .028):
            stud((c, s, k * .121), (0, 0, k), .0095, .007, "STEEL", 6, True)
        stud((c, -.0865, k * .055), (0, -1, 0), .0085, .006)
bar([(.136, -.0822, .0542, .1182, .0265, .30), (.206, -.0822, .0542, .1182, .0265, .30)], "HAZARD", .002)
bar([(.330, -.0815, .0535, .1175, .0262), (.337, -.0815, .0535, .1175, .0262)], "TRIM", 0)      # a joint in the covers
for k in (1, -1):                                                        # long side plates over the bottom half of the inner face
    for f0, f1 in ((.350, .428),) if LESS else ((.350, .457), (.640, .706)):
        hull([(f, s, u * k) for f, s in ((f0, -.079), (f1, -.079), (f0 + .008, -.0865), (f1 - .008, -.0865)) for u in (.054, .084)], "HULL", .002)
        for f in (f0 + .016, f1 - .016):
            stud((f, -.0865, k * .069), (0, -1, 0), .006, .004)

# the feed along the inner face, from emitter to emitter: a line of light between dark rails
for f0, f1 in FEEDS:
    for k in (1, -1):
        hull([(f, s, u * k) for f in (f0, f1) for s, u in ((-.070, .010), (-.070, .034), (-.083, .012), (-.083, .028))], "FRAME", .002)
    hull([(f, s, u) for f in (f0, f1) for s in (-.069, -.0755) for u in (-.0055, .0055)], "GLOW", 0)
    for i in range(3):
        f = f0 + (f1 - f0) * (i + .5) / 3
        hull([(f + d, s, u) for d in (-.006, .006) for s, u in ((-.070, .040), (-.070, -.040), (-.086, .028), (-.086, -.028))], "STEEL", .0015)

# ---- the back edge: a rail with the cables in it
for k in (1, -1):
    hull([(f, s, u * k) for f, s, u in ((.105, .050, .050), (.105, .050, .094), (.105, .084, .054), (.105, .084, .074), (.735 - LESS, .050, .050), (.735 - LESS, .050, .094), (.735 - LESS, .084, .054), (.735 - LESS, .084, .074))], "FRAME", .004)
    tube([(.100, .074, k * .022), (.740 - LESS, .074, k * .022)], .0165, 14, "RUBBER")
tube([(.100, .067, 0), (.740 - LESS, .067, 0)], .0085, 10, "BRONZE")
for f in (.185, .355) if LESS else (.185, .335, .485, .635):                                       # clips over them
    hull([(f + d, s, u) for d in (-.014, .014) for s, u in ((.055, .064), (.055, -.064), (.088, .064), (.088, -.064), (.096, .046), (.096, -.046))], "FRAME", .003)
    hull([(f + d, s, u) for d in (-.009, .009) for s in (.09, .0985) for u in (-.026, .026)], "STEEL", .002)
    for k in (1, -1):
        stud((f, .0915, k * .055), (0, .8, .55 * k), .0075, .005)

# ---- the end: a blunt faceted block of steel
made = len(part_kit.pieces)
bar([(.738, -.082, .076, .108, .022), (.752, -.082, .076, .108, .022)], "TRIM", 0)
end = bar([(.750, -.098, .094, .134, .030), (.902, -.106, .104, .142, .036), (.985, -.058, .074, .086, .030)], "FRAME", .004)
def dents():
    a, big = .862, EMITTERS[-1][1]
    hull([(f, s, u) for f in (a - .071 * big, a + .071 * big) for s in (-.15, -.088) for u in (-.078 * big, .078 * big)], "TRIM", 0)
    for k in (1, -1):
        hull([(f, s, u * k) for f, s in ((.782, -.062), (.868, -.066), (.884, -.050), (.884, .052), (.870, .066), (.782, .062)) for u in (.1335, .17)], "TRIM", 0)
    hull([(f, s, u) for f in (.792, .872) for s in (.094, .13) for u in (-.030, .030)], "TRIM", 0)
cut(end, dents)
soften(end, 14)
for k in (1, -1):
    slab([(.790, -.054), (.862, -.058), (.876, -.044), (.876, .046), (.863, .058), (.790, .054)], .130 * k, .1435 * k, .005, "STEEL", .002, False)
    for f, s in ((.803, -.041), (.803, .041), (.861, -.041), (.861, .041)):
        stud((f, s, k * .143), (0, 0, k), .0095, .006, "STEEL", 6, True)
    hull([(f, s, u * k) for f, s, u in ((.820, -.022, .142), (.820, .022, .142), (.846, -.022, .142), (.846, .022, .142), (.822, -.020, .1465), (.822, .020, .1465), (.844, -.020, .1465), (.844, .020, .1465))], "FRAME", .001)
nose = [(.988, -.050, .066, .078, .024), (.999, -.044, .060, .070, .022)]
bar([(.955, -.066, .080, .096, .028), *nose], "STEEL", .004)             # a hard nose
for u in (-.045, .045):
    stud((.9985, .008, u), (1, 0, 0), .010, .006, "STEEL", 6, True)
for i in range(3):                                                       # a running light, on the outside
    f = .806 + i * .0235
    hull([(f + d, s, u) for d in (0, .015) for s in (.092, .0985) for u in (-.019, .019)], "AMBER", 0)
hull([(f, s, u) for f in (.788, .876) for s in (.090, .0945) for u in (-.034, .034)], "TRIM", 0)

for o in part_kit.pieces[made:]:                                         # all of that's nearer
    for v in o.data.vertices:
        v.co.y += LESS
    if o.get("bolt"):
        o["bolt"] = (o["bolt"][0] - LESS, o["bolt"][1], o["bolt"][2])

# ---- the emitters
for a, big in EMITTERS:
    s0 = -FACE[a]
    def ring(s, w, h, c):
        return [(a + x * big, s0 - s, y * big) for x, y in ((w, h - c), (w - c, h), (c - w, h), (-w, h - c), (-w, c - h), (c - w, -h), (w - c, -h), (w, c - h))]
    hull(ring(-.022, .066, .074, .014) + ring(.012, .066, .074, .014) + ring(.022, .058, .066, .014), "FRAME", .004)
    for x in (1, -1):
        for y in (1, -1):
            stud((a + x * .053 * big, s0 - .0145, y * .059 * big), (0, -1, 0), .0075 * big, .006)
    hull(ring(.018, .050, .056, .016) + ring(.030, .050, .056, .016), "BRONZE", .002)
    hull(ring(.028, .045, .051, .015) + ring(.036, .045, .051, .015), "TRIM", 0)
    hull(ring(.034, .051, .057, .016) + ring(.042, .051, .057, .016), "BRONZE", .002)
    mouth = None
    hull(ring(.041, .056, .062, .018) + ring(.070, .054, .060, .018) + ring(.078, .048, .054, .016), "FRAME", .003)
    mouth = part_kit.pieces[-1]
    cut(mouth, lambda: hull(ring(.056, .035, .040, .012) + ring(.12, .044, .050, .012), "TRIM", 0))
    soften(mouth, 30)
    hull(ring(.050, .036, .041, .012) + ring(.0575, .036, .041, .012), "GLOW", 0)
    for y in (1, -1):                                                    # what steers the arc: a tooth above and below
        hull([(a + x * big, s0 - s, y * u * big) for x, s, u in ((-.022, .050, .056), (.022, .050, .056), (-.022, .050, .066), (.022, .050, .066), (-.017, .086, .057), (.017, .086, .057), (-.013, .100, .045), (.013, .100, .045), (-.013, .098, .052), (.013, .098, .052))], "STEEL", .002)
        hull([(a + x * big, s0 - .0565, y * u * big) for x in (-.036, .036) for u in (.012, .016)] + [(a + x * big, s0 - .0605, y * u * big) for x in (-.036, .036) for u in (.012, .016)], "FRAME", 0)
grow(0, lambda f, s, u: (f * 2, s * 2, u * THICK))
finish("TeslaArm", (0, 0, 0))

# ================================================================ THE BODY
# ---- the base plate, one block square
square = lambda r, c: [(r, r - c), (r - c, r), (c - r, r), (-r, r - c), (-r, c - r), (c - r, -r), (r - c, -r), (r, c - r)]
def plate_(rows, mat, bevel=.004):
    hull([(f, s, u) for f, r, c in rows for s, u in square(r, c)], mat, bevel)
    return part_kit.pieces[-1]
base = plate_([(0, .242, .050), (.034, .242, .050), (.050, .226, .046)], "FRAME", .005)
def pockets():
    for s in (1, -1):
        for u in (1, -1):
            hull([(f, s * .184 + math.cos(q) * .032, u * .184 + math.sin(q) * .032) for f in (.036, .07) for q in [math.radians(22.5 + 45 * i) for i in range(8)]], "TRIM", 0)
        hull([(f, s * x, u) for f in (.041, .07) for x, u in ((.196, .070), (.212, .058), (.212, -.058), (.196, -.070))], "TRIM", 0)
        hull([(f, u, s * x) for f in (.041, .07) for x, u in ((.196, .070), (.212, .058), (.212, -.058), (.196, -.070))], "TRIM", 0)
cut(base, pockets)
soften(base, 30)
for s in (1, -1):
    for u in (1, -1):
        stud((.036, s * .184, u * .184), (1, 0, 0), .024, .017, "STEEL", 6, True)
plate_([(.046, .172, .040), (.066, .172, .040), (.074, .163, .038)], "STEEL", .003)
grow(0, lambda f, s, u: (f * 1.3, s, u))                                 # still one block square
made = len(part_kit.pieces)
plate_([(.070, .138, .034), (.170, .124, .032)], "FRAME", .004)
for q in range(4):                                                       # a rib up each side of the neck
    sn, cs = round(math.sin(q * math.pi / 2)), round(math.cos(q * math.pi / 2))
    for k in (-.052, .052):
        hull([(f, cs * r - sn * (k + d), sn * r + cs * (k + d)) for d in (-.010, .010) for f, r in ((.060, .10), (.060, .164), (.074, .164), (.150, .134), (.150, .10))], "FRAME", .003)
    stud((.105, cs * .1335, sn * .1335), (0, cs, sn), .011, .008)

grow(made, lambda f, s, u: (.09 + (f - .070) * 4.6, s * 1.45, u * BODY))
made = len(part_kit.pieces)

# ---- the coil, across the middle, in a cage
CF, CR, IN, OUT = .345, .112, .128, .262                                  # its middle, its radius, and the cheeks' insides and outsides
spin([(-IN, CR * .90), (IN, CR * .90)], 32, "TRIM", CF, sides=(1,))
spin([(-.021, CR * .985), (.021, CR * .985)], 32, "GLOW", CF, sides=(1,))
for s in (-.0125, 0, .0125):                                             # the light's broken up by thin dark rings
    spin([(s - .0022, CR * .95), (s - .0018, CR * 1.035), (s + .0018, CR * 1.035), (s + .0022, CR * .95)], 32, "FRAME", CF, sides=(1,))
for i in range(6):
    s = .0325 + i * .0157
    spin([(s - .0076, CR * .95), (s - .0058, CR * 1.045), (s, CR * 1.080), (s + .0058, CR * 1.045), (s + .0076, CR * .95)], 30, "BRONZE", CF)
spin([(.0215, CR * .9), (.0215, CR * 1.11), (.0245, CR * 1.13), (.0265, CR * 1.10), (.0265, CR * .9)], 32, "STEEL", CF)
drum = spin([(-.130, CR * 1.20), (-.130, CR * 1.40), (.130, CR * 1.40), (.130, CR * 1.20)], 48, "FRAME", CF, closed=True, sides=(1,))
def slots():
    for s, half in ((-.0815, .029), (0, .033), (.0815, .029)):
        for q0, q1 in ((-128, -47), (-37, 37), (47, 128)):
            n = 5
            for i in range(n):                                           # short wedges, one after another, make a curved window
                qs = [math.radians(q0 + (q1 - q0) * (i + d) / n + (d - .5) * 1.0) for d in (0, 1)]
                hull([(CF + math.cos(q) * r, s + k * half, math.sin(q) * r) for q in qs for r in (CR * 1.10, CR * 1.62) for k in (1, -1)], "TRIM", 0)
cut(drum, slots)
soften(drum, 25)
for q in (-42, 42):                                                      # the bars across the front of it
    sn, cs = math.sin(math.radians(q)), math.cos(math.radians(q))
    hull([(CF + cs * r - sn * w, s, sn * r + cs * w) for r in (CR * 1.36, CR * 1.47) for w in (-.012, .012) for s in (-.128, .128)], "FRAME", .003)
    for s in (-.041, .041):
        stud((CF + cs * CR * 1.465, s, sn * CR * 1.465), (cs, 0, sn), .009, .006, "STEEL", 6, True)
for s in (-.041, .041):                                                  # steel along the bars that go round
    for q0 in range(-105, 106, 30):
        if abs(q0) == 45: continue
        pts = []
        for q in (q0 - 9, q0 + 9):
            sn, cs = math.sin(math.radians(q)), math.cos(math.radians(q))
            pts += [(CF + cs * r, s + k, sn * r) for r in (CR * 1.38, CR * 1.425) for k in (-.0045, .0045)]
        hull(pts, "STEEL", .001)
grow(made, lambda f, s, u: (.72 + (f - CF) * BODY, s * 2, u * BODY))       # still round
made = len(part_kit.pieces)
hull([(f, s, u) for s in (-.128, .128) for f, u in ((.165, .098), (.180, .128), (.235, .128), (.205, 0), (.235, -.128), (.180, -.128), (.165, -.098))], "FRAME", .003)
for k in (1, -1):                                                        # the bridge over the back of it
    hull([(f, s, u * k) for s in (-.127, .127) for f, u in ((.176, .118), (.188, .1555), (.262, .1615), (.284, .150), (.284, .138))], "HULL", .005)
    for i in range(5):
        s = -.044 + i * .022
        hull([(f, s + d, u * k) for f, u in ((.200, .157), (.250, .161)) for d in (-.0045, .0045)] + [(f, s + d, u * k - .01 * k) for f, u in ((.200, .157), (.250, .161)) for d in (-.0045, .0045)], "TRIM", 0)
    for s in (-.092, .092):
        stud((.225, s, k * .1585), (-.08, 0, k), .0095, .007, "STEEL", 6, True)

# ---- the cheeks either side of it
SIDE = [(.150, .098), (.196, .162), (.248, .176), (.402, .176), (.500, .094), (.500, -.094), (.402, -.176), (.248, -.176), (.196, -.162), (.150, -.098)]
def cheek(s0, s1, k0, k1, mat, bevel=.004):
    hull([(.325 + (f - .325) * k, s, u * k) for s, k in ((s0, k0), (s1, k1)) for f, u in SIDE], mat, bevel, True)
    return part_kit.pieces[-2:]
cheek(IN - .006, IN + .012, .965, .965, "TRIM", 0)
halves = cheek(IN + .010, .222, 1, 1, "HULL", .006)
def scoops(k):
    def go():
        for u in (1, -1):                                                # two slots in the top, and a step down the front
            for i in range(2):
                f = .275 + i * .034
                hull([(f + d + e, k * s, u * z) for s in (.158, .206) for d, e, z in ((0, 0, .165), (.016, 0, .165), (0, .006, .19), (.016, .006, .19))], "TRIM", 0)
        hull([(f, k * s, u) for s in (.150, .211) for f, u in ((.489, .062), (.489, -.062), (.52, .070), (.52, -.070))], "TRIM", 0)
    return go
for o, k in zip(halves, (1, -1)):
    cut(o, scoops(k))
    soften(o, 30)
cheek(.219, .228, .955, .955, "TRIM", 0)
cheek(.226, OUT, .985, .80, "HULL", .005)
for s in (1, -1):
    for i in range(4):                                                   # a grille in that step
        u = -.045 + i * .030
        hull([(f, s * x, u + d) for x in (.153, .208) for f, d in ((.486, -.009), (.486, .009), (.4965, -.007), (.4965, .003))], "STEEL", .001)
    for u in (1, -1):
        hull([(f + d, s * x, u * (z + e)) for x in (.150, .212) for f, z in ((.418, .162), (.466, .1215)) for d, e in ((0, 0), (.010, .012))], "RUBBER", .003)     # the black pads
        for f, z in ((.238, .128), (.400, .128)):
            stud((f, s * (OUT - .008), u * z * .98), (0, s, 0), .013, .012, "STEEL", 6, True)
        stud((.212, s * .190, u * .1675), (-.27, 0, u), .009, .006)
# ---- the links out to the elbows
spin([(OUT - .012, .086), (OUT + .006, .086), (OUT + .014, .078), (OUT + .014, 0)], 32, "FRAME", CF)
spin([(OUT + .010, .064), (OUT + .024, .064), (OUT + .030, .058), (OUT + .030, 0)], 32, "STEEL", CF)
for i in range(6):
    q = math.radians(30 + i * 60)
    for s in (1, -1):
        stud((CF + math.cos(q) * .073, s * (OUT + .0135), math.sin(q) * .073), (0, s, 0), .0065, .005)
link = lambda s: CF + (ELBOW[0] - CF) * (s - OUT) / (ELBOW[1] - OUT)
def across_(s0, s1, w, h, c, mat, bevel=.004):
    hull([(link(s) + x, s, y) for s in (s0, s1) for x, y in ((w, h - c), (w - c, h), (c - w, h), (-w, h - c), (-w, c - h), (c - w, -h), (w - c, -h), (w, c - h))], mat, bevel, True)
across_(OUT, .450, .044, .056, .012, "FRAME")
across_(.300, .388, .058, .074, .018, "HULL", .005)
across_(.293, .303, .053, .068, .016, "TRIM", 0)
across_(.386, .402, .062, .079, .018, "FRAME", .003)
across_(.402, .428, .052, .066, .016, "STEEL", .003)
for s in (1, -1):
    for u in (1, -1):
        for x in (-.026, .026):
            stud((link(.344) + x, s * .344, u * .0735), (0, 0, u), .0085, .006, "STEEL", 6, True)
    # cables round the back of the elbow, into the arm's rail
    for u in (-.022, .022):
        tube(curve([(.225, s * .245, u), (.236, s * .330, u * 1.1), (.264, s * .455, u * 1.2), (.315, s * .575, u * 1.1), (.395, s * .640, u), (.440, s * .672, u)], 6), .0165, 14, "RUBBER")
    tube([(.227, s * .225, 0), (.2235, s * .275, 0)], .046, 16, "FRAME")
    tube([(.2238, s * .272, 0), (.2205, s * .290, 0)], .039, 16, "BRONZE")
grow(made, lambda f, s, u: (f * 2, s * 2, u * BODY))
finish("TeslaBody", (0, 0, 0))
save("tesla4.blend" if TIER == 4 else "tesla.blend")
