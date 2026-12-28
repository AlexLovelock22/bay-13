"""Builds the thrusters from scratch, VT-01 to VT-05 -> art/thruster<tier>.blend. For each tier:

    blender -b --python tools/make_thrusters.py -- 1                          the model (REPLACES art/thruster1.blend)
    python tools/thrusters_markings.py                                        its lettering and panel lines (does all five)
    blender -b art/thruster1.blend --python tools/bake_part.py -- thruster1   its textures -> parts/thruster1_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"             into parts/parts.glb
    blender -b --python tools/slim_parts.py                                   and parts/slim.glb
    godot --headless --path . --script tools/bake_shapes.gd                   and the room they take up

To change a model by hand, edit the .blend and run only the last four.
A wedge with its corners cut off, a big mouth and three triangular fins round its nozzle, which open as the robot speeds up (build/robot.gd). Each tier's
made differently: a closed pod, a hull in two halves, one with scoops along its corners, one with armour standing off its sides, and that again with stacked fins.
They all have the same proportions, near enough twice as long as they're wide and high with their fins open: everything's drawn in units of that width, forward,
side and up from the floor, and then made SIZE metres across. Only the mount isn't, as it's one block whatever the tier.
Three pieces each: the body, the nozzle, which swings, and a fin on its hinge, which there are three of. Where they go is printed at the end: build/models.gd,
build/tiers.gd and make_parts.py have those numbers too.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

TIER = int(sys.argv[sys.argv.index("--") + 1])
SIZE = (.50, .70, .88, 1.05, 1.27)[TIER - 1]
AHEAD = (.35, 0, 0, .13, 0)[TIER - 1]                                    # how far in front of its middle the mount is: tier 1's is under its nose
T = min(TIER, 4)                                                         # tier 5 is tier 4 again, but for its fins
of = lambda *each: each[T - 1]
CORNERS = (0, 120, -120)                                                 # degrees round from straight up: where the fins are
D, C = .385, .1155                                                       # out to each cut corner, and half as wide as that is
FLOOR = .13                                                              # how high it stands
LOW = D * .5 + C * .866                                                  # out to its flat sides
MID = FLOOR + LOW                                                        # the thrust line
BACK, FIN, BORE = -.55, .40, .232                                        # where the nozzle starts, how long a fin is, and how wide the nozzle is
HINGE, OUT = BACK - .015, D * .84                                        # where the fins hinge


def about(angle):
    """Which way is out, and which way is round, at some degrees from straight up. Both (side, up)."""
    a = math.radians(angle)
    return Vector((math.sin(a), math.cos(a))), Vector((math.cos(a), -math.sin(a)))


def spot(angle, f, out, across, k=1, up=MID, lean=0.0):
    """A point that far out and across at some degrees round."""
    o, n = about(angle)
    p = o * out + n * across
    return f + lean * p.y, k * p.x, up + p.y


def ring_of(f, d=D, c=C, up=MID, lean=0.0):
    """The wedge's outline: a triangle, corner up, with its corners cut off."""
    return [spot(a, f, d, k * c, 1, up, lean) for a in CORNERS for k in (-1, 1)]


def body(rows, mat, bevel):
    hull([p for r in rows for p in ring_of(*r)], mat, bevel)


def tunnel(rows, mat, bevel):
    """The same, but hollow: the outlines go round its wall."""
    bm = bmesh.new()
    rings = [[bm.verts.new(at(p)) for p in ring_of(*r)] for r in rows]
    for a, b in list(zip(rings, rings[1:])) + [(rings[-1], rings[0])]:
        for i in range(6):
            bm.faces.new((a[i], a[(i + 1) % 6], b[(i + 1) % 6], b[i]))
    add(bm, mat, bevel)


side = lambda f: face_at((f, *(about(60)[0] * 3 + Vector((0, MID)))), (0, *-about(60)[0]))
top = lambda f: face_at((f, 0, 5), (0, 0, -1))
spin = lambda a, x, y: (a, x, MID + y)

# ================================================================ the nose, and the mouth in it
LEAN = -.25                                                              # its lower lip's out in front
nose, front = of(.60, .52, .52, .50), of(.785, .775, .775, .775)
wide = of(.70, .77, .77, .77)
d, c, up = D * wide, C * wide * 1.1, MID - .03
split, collar, end = of(None, .12, .10, .12), of(None, -.05, -.18, -.20), BACK + .095
hood = [(front - of(.100, .064, .064, .064), d * 1.06, c * 1.06, up, LEAN), (nose, D, C, MID, .12)]
if T == 1:                                                               # one closed pod, with a band round it
    body(hood + [(end + .045,), (end, D * .93, C)], "SHELL", .010)
    body([(.075, D + .006), (-.005, D + .006)], "FRAME", .003)
else:
    body(hood + [(split, D, C, MID, .12)], "SHELL", .008)
tunnel([(front, d, c, up, LEAN), (front - .075, d * 1.13, c * 1.13, up, LEAN), (front - .075, d * .80, c * .80, up, LEAN), (front - .012, d * .80, c * .80, up, LEAN)], "FRAME", .005)
body([(front - .055, d * .86, c * .86, up, LEAN), (front - .072, d * .86, c * .86, up, LEAN)], "TRIM", 0)
bars = of(2, 3, 4, 4)
foot, head = -(d * .5 + c * .866) * .72, d * .74
for i in range(bars):                                                    # lit slats, each as wide as the mouth is there
    middle, half = foot + (head - foot) * (i + .5) / bars, (head - foot) / bars * .22
    bend = -d * .5 + c * .866                                            # where it's widest
    across_ = c + (d - middle) * (d * .866 - c * .5) / (d - bend) if middle > bend else d * .866 + c * .5 - (bend - middle) * .577
    hull([(front - .035 - g + LEAN * v, k * (across_ * .78 - .006), up + v) for v in (middle - half, middle + half) for k in (1, -1) for g in (0, .03)], "GLOW", .001)
if T > 1:                                                                # guards on its corners
    for a in CORNERS:
        hull([spot(a, f, r, j * w, 1, up, LEAN) for f, r, w in ((front + .022, d * .84, c * .52), (front + .022, d * 1.04, c * .60), (front - .085, d * 1.19, c * .80), (front - .085, d * .9, c * .80)) for j in (1, -1)], "SHELL", .005)

# ================================================================ the middle: its two halves, and the works showing between them, hot from tier 3
if T > 1:
    f1, f0, n = split + .05, BACK + .06, of(0, 5, 6, 7)
    body([(f1, D * .774), (f0, D * .774)], "FRAME", 0)
    for i in range(n):
        f, w = f0 + (f1 - f0) * (i + .5) / n, (f1 - f0) / n * .28
        if f + w < end:                                                  # inside the collar, where nobody will see
            continue
        body([(f + w, D * .855), (f - w, D * .855)], "STEEL", .003)
        if T > 2 and i:
            g = f - (f1 - f0) / n * .5
            body([(g + w * .35, D * .7965), (g - w * .35, D * .7965)], "AMBER", 0)
    f1, f0 = split + .04, BACK + .05
    for a in CORNERS:                                                    # dark straps along its corners hold it together
        hull([spot(a, f, r, j * C * .72) for f, r in ((f1, D * .97 + .004), (f1 - .03, D * .97 + .020), (f0 + .03, D * .97 + .020), (f0, D * .97 + .004), (f1, D * .776), (f0, D * .776)) for j in (1, -1)], "FRAME", .005)
    body([(collar, D, C * 1.02, MID, .12), (collar - .06, D * 1.03, C * 1.05, MID, .12), (end + .045, D * 1.03, C * 1.05), (end, D * .95, C)], "SHELL", .007)
    vents = (collar - .03 + end) / 2
    vent(side(vents), *of(None, (.15, .24, 4), (.13, D * .65, 5), (.15, D * .62, 5)), "AMBER", True, .014)
    on_face(side(of(None, .33, .33, .345)), -.12, .12, -.08, -.05, 0, .003, "HAZARD", 0, .004)
else:
    for f in (.52, .13, -.06, end + .07):                                # bolts
        for k in (-1, 1):
            on_face(side(f), -.016, .016, k * D * .42 - .016, k * D * .42 + .016, 0, .010, "STEEL", 0, .007)
if T in (2, 3):
    on_face(top(.31), -.16, .16, -C * .62, C * .62, -.01, .012, "FRAME", .004, .02, False)
if T == 3:
    # A scoop along each lower corner, its mouth lit, and a crest on its back
    w, r0, r1, f1, f0 = .140, .29, .485, .43, -.36
    low = lambda rows, mat, bevel=0.0: hull([spot(120, f, r, s * j) for f, r, s in rows for j in (1, -1)], mat, bevel, True)
    low(((f1, r0, w), (f1 + .05, r1 - .03, w * .80), (f1 - .02, r1, w * .72), (f1 - .30, r1 - .01, w * .72), (f0, D + .005, w * .60), (f0, r0, w)), "SHELL", .007)
    low(((f1 + .032, D + .012, w * .66), (f1 + .058, r1 - .038, w * .60), (f1 - .05, D + .012, w * .66), (f1 - .03, r1 - .038, w * .60)), "TRIM", .001)
    for x in (-.66, -.22, .22, .66):
        hull([spot(120, f, r, w * .6 * x + s) for f, r in ((f1 + .036, D + .018), (f1 + .062, r1 - .044), (f1 - .04, D + .018), (f1 - .02, r1 - .044)) for s in (-.010, .010)], "GLOW", 0, True)
    low([(f1 - .12 + i, r, w * .74) for i in (.018, -.018) for r in (r1 - .02, r1 + .003)], "HAZARD", .001)
    hull([(f, k * s, MID + u) for f, s, u in ((.34, .034, D), (.10, .026, D + .085), (-.20, .020, D + .125), (-.27, .020, D + .120), (-.24, .034, D), (.34, .034, D - .04), (-.24, .034, D - .04)) for k in (1, -1)], "FRAME", .004)
if T == 4:
    # A slab of armour standing off each side, over the works
    f1, f0 = .10, -.235
    edge = lambda i: ((f1 - i, -.150 + i), (f1 - i, .060 - i), (f1 - .080 - i, .140 - i), (f0 + i, .140 - i), (f0 + i, -.070 + i), (f0 + .080 + i, -.150 + i))
    hull([spot(60, f, r, q) for r, i in ((LOW + .024, 0), (LOW + .062, .016)) for f, q in edge(i)], "SHELL", .006, True)
    for f in (f1 - .10, f0 + .10):
        hull([spot(60, f + i, r, q) for i in (-.03, .03) for r in (LOW - .06, LOW + .028) for q in (-.08, .08)], "FRAME", .003, True)
    hull([spot(60, (f1 + f0) / 2 + i, r, q) for r, g in ((LOW + .058, 0), (LOW + .066, .004)) for i in (-.085 + g, .085 - g) for q in (-.045 + g, .045 - g)], "FRAME", .002, True)
    for k in (1, -1):
        for f, q in ((f1 - .045, -.110), (f0 + .045, .100)):
            stud(spot(60, f, LOW + .062, q, k), (0, k * about(60)[0].x, about(60)[0].y), .016, .007, "STEEL", 6, True)
    # and an air intake on its back
    rise = lambda rows, mat, bevel=0.0: hull([(f, k * s, MID + D + u) for f, s, u in rows for k in (1, -1)], mat, bevel)
    rise(((.36, .060, -.01), (.40, .075, .072), (.30, .080, .085), (.02, .080, .080), (-.12, .070, -.01), (.36, .085, -.05), (-.12, .085, -.05)), "SHELL", .006)
    rise(((.372, .046, .006), (.404, .058, .058), (.33, .046, .006), (.35, .058, .058)), "TRIM")
    for u in (.018, .040):
        rise([(f, .046, u + h) for f in (.37 + u * .5, .40 + u * .2) for h in (0, .010)], "GLOW")
    vent(top(.13), .20, .11, 4, "AMBER", False, .010)
body([(BACK + .075, D * .92, C * .96), (BACK + .012, D * .92, C * .96), (BACK - .008, D * .85, C * .92)], "FRAME", .005)


def sized(o, middle):
    """Makes a finished piece its true size, with `middle`, (forward, up) in units, at its origin."""
    for v in o.data.vertices:
        v.co = Vector((v.co.x, v.co.y + middle[0], v.co.z - middle[1])) * SIZE


finish("Thruster%dBody" % TIER, (0, 0, 0))
whole = bpy.context.view_layer.objects.active
sized(whole, (AHEAD, .25 / SIZE))

# ================================================================ its mount, in metres from the middle of the cell it's fixed by: a flange with lobes, and a post
for i in range(6):
    o, n = about(i * 60 + 30)
    hull([(o.y * r + n.y * s, o.x * r + n.x * s, u) for r, w in ((.10, .085), (.225, .060), (.243, .036)) for s in (w, -w) for u in (-.25, -.215)], "FRAME", .004)
    post(o.y * .205, o.x * .205, [(-.22, 0), (-.22, .024), (-.198, .021), (-.198, .012), (-.206, .010), (-.206, 0)], 6, "STEEL", .002, 0, False)
deck = -.25 + FLOOR * SIZE
post(0, 0, [(-.25, 0), (-.25, .185), (-.212, .185), (min(-.195, deck - .004), .165), (deck - .003, .125), (deck + .06 * SIZE, .115), (deck + .06 * SIZE, 0)], 28, "FRAME", .002)
if T > 2:                                                                # two ears, and a pin through them
    u = deck + .05
    hull([(f, s, v) for f, v in ((-.125, -.17), (.125, -.17), (-.07, u + .07), (.07, u + .07)) for s in (.128, .176)], "FRAME", .007, True)
    across(0, u, [(.10, 0), (.10, .058), (.186, .058), (.194, .048), (.194, .030), (.184, .026), (.184, 0)], 20, "STEEL", .002)
finish("Mount", (0, 0, 0))
whole.select_set(True)
bpy.context.view_layer.objects.active = whole
bpy.ops.object.join()

# ================================================================ the nozzle: a drum with blocks round it, and a swirl of vanes across the fire
mouth = BACK - .16
lathe([(BACK + .02, BORE * 1.14), (BACK - .025, BORE * 1.14), (BACK - .04, BORE * 1.04), (BACK - .075, BORE * 1.04)], 32, "STEEL", False, 0, 0, True, spin)
lathe([(BACK - .045, BORE), (BACK - .045, BORE * 1.065), (BACK - .070, BORE * 1.065), (BACK - .070, BORE)], 32, "GLOW", True, 0, 0, True, spin)
lathe([(BACK - .068, BORE * .9), (BACK - .068, BORE * 1.12), (mouth + .02, BORE * 1.06), (mouth, BORE * 1.02), (mouth, BORE * .90), (BACK - .085, BORE * .84), (BACK - .085, BORE * .5)], 32, "FRAME", True, 0, 0, True, spin)
for i in range(9):
    hull([spot(i * 40 + 20, f, r, s) for f, r in ((BACK - .080, BORE * 1.18), (mouth + .018, BORE * 1.11), (BACK - .080, BORE), (mouth + .018, BORE * .98)) for s in (-BORE * .24, BORE * .24)], "FRAME", .003)
lathe([(BACK - .080, BORE * .86), (BACK - .100, BORE * .84), (BACK - .070, BORE * .2), (BACK - .070, 0)], 32, "GLOW", False, 0, 0, True, spin)
for r in (.86, .60):
    lathe([(BACK - .112, BORE * (r - .045)), (BACK - .112, BORE * r), (BACK - .100, BORE * r), (BACK - .100, BORE * (r - .045))], 32, "STEEL", True, 0, 0, True, spin)
for i in range(10):
    for j in range(3):                                                   # each vane's in three straight pieces
        a, r = i * 36 + j * 17, .20 + j * .22
        hull([spot(b, f, BORE * q, s) for f in (BACK - .094, BACK - .108) for b, q, w in ((a, r, .004), (a + 17, r + .22, .005)) for s in (w, -w)], "FRAME", 0)
finish("Thruster%dNozzle" % TIER, (0, 0, 0))
sized(bpy.context.view_layer.objects.active, (BACK, MID))

# ================================================================ a fin, from its hinge: a triangle, pointing back
w = (.150, .160, .165, .160, .150)[TIER - 1]
THICK = .032


def leaf(b0, b1, tip, u0, u1, mat, half, draw=0.0, bevel=.004):
    """A triangle from b0 to tip behind the hinge, widest at b1. Its upper edge is drawn in by `draw`."""
    under = [(-b0, half * .80), (-b1, half), (-tip + .02, .022), (-tip, .012)]
    over = [(-b0 - draw * .4, half * .80 - draw), (-b1 - draw * .3, half - draw), (-tip + .02 + draw * 1.5, .016), (-tip + draw * 1.6, .008)]
    hull([(f, j * s, u) for row, u in ((under, u0), (over, u1)) for f, s in row for j in (1, -1)], mat, bevel)


if TIER <= 3:
    leaf(-.03, .07, FIN, 0, THICK, "SHELL", w, .016, .005)
    leaf(-.02, .08, FIN - .04, -.018, .006, "FRAME", w - .024)
if TIER == 2:                                                            # a ridge down it
    hull([(f, j * s, u) for f, s, u in ((-.05, .034, THICK - .004), (-.09, .020, THICK + .022), (-FIN * .80, .010, THICK + .006), (-FIN * .88, .012, THICK - .012)) for j in (1, -1)], "FRAME", .003)
elif TIER == 3:
    leaf(.07, .11, FIN - .09, THICK - .006, THICK + .008, "FRAME", w * .56, .004, .002)
    leaf(.10, .13, FIN - .15, THICK, THICK + .011, "AMBER", w * .26, .002, 0)
elif TIER == 4:                                                          # split: a blade each side of an armoured spine, with light between
    leaf(-.03, .07, FIN, -.012, .012, "FRAME", w + .012, .010)
    leaf(-.02, .09, FIN - .05, 0, .0165, "GLOW", w * .70, .002, 0)
    leaf(-.03, .06, FIN - .015, 0, .040, "SHELL", w * .52, .012, .005)
    hull([(f, s, u) for f, s in ((.02, w * .82), (-.06, w * 1.02), (-FIN * .62, w * .50), (-FIN * .56, w * .36), (-.06, w * .84)) for u in (.004, .030)], "SHELL", .004, True)
elif TIER == 5:                                                          # stacked: one triangle over a wider one, with light between
    leaf(-.01, .05, FIN + .01, -.030, -.006, "FRAME", w + .040, .008)
    leaf(0, .06, FIN - .025, -.014, -.003, "GLOW", w + .012, .002, 0)
    leaf(-.03, .06, FIN - .070, 0, .036, "SHELL", w, .016, .005)
    leaf(.06, .10, FIN - .13, .030, .0400, "FRAME", w * .52, .004, .002)
    hull([(f, j * s, u) for f, s in ((-.09, .012), (-FIN * .56, .005)) for j in (1, -1) for u in (.030, .044)], "GLOW", 0)
for f in (-FIN * .26, -FIN * .44, -FIN * .62):                           # ribs underneath
    hull([(f + i, j * w * (1 + (f + .07) / (FIN - .07)) * .72, u) for i in (-.011, .011) for j in (1, -1) for u in (-.030, 0)], "STEEL", .002)
hull([(f, s * j, u) for f, s, u in ((.040, .056, -.03), (-.07, .050, -.03), (.040, .056, .028), (-.075, .040, THICK + .012)) for j in (1, -1)], "FRAME", .005)
for j in (1, -1):                                                        # its knuckle
    lathe([(0, 0), (0, .036), (.105, .036), (.113, .026), (.113, 0)], 16, "STEEL", False, 0, 0, True, lambda a, x, y: (x, a * j, y))
for s in of((), (0,), (.066, -.066), (.066, -.066)):                     # and its rams: none, one, then two
    rod((.125, s, .040), (-.03, s, THICK + .030), .020, 12, "FRAME")
    rod((-.03, s, THICK + .030), (-FIN * .30, s, THICK + .010), .012, 10, "STEEL")
    box(-FIN * .31, s, THICK + .004, (.05, .036, .032), "FRAME", .004)
finish("Thruster%dFin" % TIER, (0, 0, 0))
sized(bpy.context.view_layer.objects.active, (0, 0))

up = SIZE * MID - .25
print("TIER %d: nozzle = Vector3(0, %.3f, %.3f), fins hinge %.3f behind the mount and %.3f out" % (TIER, up, (BACK - AHEAD) * SIZE, (AHEAD - HINGE) * SIZE, OUT * SIZE))
save("thruster%d.blend" % TIER)
