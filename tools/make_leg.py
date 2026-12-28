"""Builds the walker legs from scratch: WL-03 -> art/leg3.blend, WL-04 -> art/leg.blend and WL-05 -> art/leg5.blend.

    blender -b --python tools/make_leg.py -- 3                 a tier's model (REPLACES its .blend): 3, 4 or 5
    python tools/leg_markings.py                               their lettering and panel lines
    blender -b art/leg3.blend --python tools/bake_part.py -- leg3   its textures -> parts/leg3_*.png (tier 4's is leg, and 5's leg5)
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb

Tier 4's is the leg as it's drawn here. Tier 3's is slighter, with three toes, and its shin's bare below the knee's guard. Tier 5's is a block
bigger, with a second layer of armour, a kneecap and two struts. All three have tier 4's mount.
Each piece has its origin on the joint it turns on (tools/leg_rig.py). forward: out from the robot. The thigh and the strut lie
straight out, and the shin hangs straight down. It's the same on both sides, so one model does for left and right.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
import leg_rig

TIER = int(sys.argv[sys.argv.index("--") + 1])
rig = leg_rig.TIERS[TIER]
OWN = "Leg" if TIER == 4 else "Leg%d" % TIER                            # what its pieces' names start with


def slab(outline, s0, s1, mat, bevel=.005, side=True):
    """An outline (forward, up), which may have dents in it, from s0 to s1 across."""
    for k in ((1, -1) if side else (1,)):
        bm = bmesh.new()
        a, b = ([bm.verts.new(at((f, s * k, u))) for f, u in outline] for s in (s0, s1))
        bm.faces.new(a)
        bm.faces.new(b)
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new((a[i], a[j], b[j], b[i]))
        mesh(bm, mat, bevel, 12)


def block(f, s, u, mat, bevel=.004, side=False):
    hull([(a, b, c) for a in f for b in s for c in u], mat, bevel, side)


def arc(f, u, r, a0, a1, n):
    """Points round (f, u), from one angle to another: 0 is forward, 90 up."""
    return [(f + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), u + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def drum(f, u, half, r, mat, n=28, b=.005):
    """A drum on a sideways axis, right across."""
    lathe([(-half, 0), (-half, r - b), (-half + b, r), (half - b, r), (half, r - b), (half, 0)], n, mat, place=lambda a, x, y: (f + x, a, u + y))


def ring_of(f, u, s, r, count, size, start=0):
    for i in range(count):
        a = math.radians(start + i * 360 / count)
        for k in (1, -1):
            stud((f + r * math.cos(a), k * s, u + r * math.sin(a)), (0, k, 0), size, .005, "STEEL", 6, True)


def deep(points):
    return [(f, u * 1.2) for f, u in points]


# All but the mount is drawn smaller and slimmer than it is, then grown: thickness by GIRTH, and lengths to what leg_rig.py says.
GIRTH, WIDE = rig.GIRTH, rig.WIDE


def swell(start, by, out=0.0, wide=1.0):
    """Grows the pieces made since there were `start` of them, and moves them out."""
    for o in part_kit.pieces[start:]:
        for v in o.data.vertices:
            v.co *= by
            v.co.x *= wide
            v.co.y -= out


def grown(name, axis=None, start=0.0, end=0.0, drawn=0.0, length=0.0, wide=1.0):
    """Finishes a piece and grows it. Its flat middle, from start to end along an axis, takes up the change in length."""
    finish(OWN + name, (0, 0, 0))
    short = length / GIRTH - drawn
    for v in bpy.context.view_layer.objects.active.data.vertices:
        if axis:
            t = -v.co[axis]
            v.co[axis] -= short * min(max((t - start) / (end - start), 0.0), 1.0)
        v.co *= GIRTH
        v.co.x *= wide


# ================================================================ the mount, bolted to the block. Fixed
def octagon(half, corner):
    return [(a * s, b * u) for a in (1, -1) for b in (1, -1) for s, u in ((half, half - corner), (half - corner, half))]


hull([(f, s, u) for f, h in ((-.250, .246), (-.214, .246), (-.204, .236)) for s, u in octagon(h, .050)], "FRAME", 0)
hull([(f, s, u) for f in (-.21, -.196) for s, u in octagon(.168, .030)], "TRIM", .003)
for b in (1, -1):                                                        # joint 0: a shelf above and below, holding the upright pin
    hull([(f, s, b * u) for u in (.186, .224) for f, s in [(-.206, .150), (-.206, -.150)] + [(leg_rig.YAW[0] + x, y) for x, y in arc(0, 0, .118, -80, 80, 12)]], "FRAME", .005)
    post(leg_rig.YAW[0], 0, [(b * .200, 0), (b * .200, .068), (b * .238, .068), (b * .245, .061), (b * .245, .040), (b * .238, .036), (b * .238, 0)], 24, "STEEL")
    for a in (1, -1):
        stud((-.204, a * .196, b * .196), (1, 0, 0), .022, .013, "STEEL", 6, True)
        hull([(f, a * s, b * u) for s in (.120, .146) for f, u in ((-.206, .244), (-.170, .244), (-.090, .222), (-.206, .222))], "FRAME", .003)
        hull([(f, a * s, b * u) for s in (.124, .146) for f, u in ((-.206, .190), (-.206, .100), (-.194, .100), (-.160, .190))], "FRAME", .003)
for a in (1, -1):
    block((-.208, -.1990), (a * .182, a * .234), (-.140, .140), "HAZARD", .001)
if TIER == 4:
    finish("LegMount", (0, 0, 0))
else:                                                                    # it's in tier 4's
    for o in part_kit.pieces:
        bpy.data.objects.remove(o)
    part_kit.pieces.clear()

# ================================================================ the shoulder: turns on joint 0, holds joint 1 and the strut
H, BF, BU = .27, .19, .29
post(0, 0, [(-.139, 0), (-.139, .088), (-.132, .094), (.132, .094), (.139, .088), (.139, 0)], 28, "FRAME")                             # a barrel round the pin
for u in (-.095, .095):
    post(0, 0, [(u - .012, .09), (u - .012, .098), (u + .012, .098), (u + .012, .09)], 28, "STEEL")
swell(0, 1.3)                                                            # this much has to fit in the mount's own cell
hull([(f, a * s, b * u) for a in (1, -1) for b in (1, -1) for f, s, u in ((.0, .118, .130), (.300, .165, .150))], "FRAME", .008)       # its neck
for k in (1, -1):
    block((.155, .235), (-.095, .095), (k * .120, k * .158), "TRIM", .003)
neck = len(part_kit.pieces)
hull([(f, a * s, b * u) for a in (1, -1) for b in (1, -1) for f, s, u in ((-.010, .085, .080), (.060, .128, .104), (.150, .128, .104), (.150, .118, .108))], "HULL", .006)
slab([(.040, -.080), (.066, -.106)] + arc(H, 0, .106, -90, 90, 14) + [(.066, .106), (.040, .080)], .116, .172, "HULL", .006)             # cheeks
slab([(.062, -.030), (.062, .030), (.078, .046), (.150, .046), (.166, .030), (.166, -.030), (.150, -.046), (.078, -.046)], .165, .1755, "TRIM", .002)
slab([(.068, -.022), (.068, .022), (.082, .036), (.146, .036), (.158, .022), (.158, -.022), (.146, -.036), (.082, -.036)], .165, .1785, "HULL", .002)
across(H, 0, [(.168, .074), (.178, .074), (.182, .070), (.182, .054), (.177, .050), (.177, 0)], 28, "FRAME")                             # joint 1's caps
across(H, 0, [(.172, .036), (.189, .036), (.192, .032), (.192, 0)], 6, "STEEL", .0)
ring_of(H, 0, .181, .062, 6, .006, 30)
slab([(.112, .098), (.112, .160), (BF - .046, BU - .010)] + arc(BF, BU, .046, 165, 15, 8) + [(.258, .150), (.262, .100)], .110, .150, "HULL", .005)   # the strut's towers
slab([(.142, .118), (.160, .215), (.205, .215), (.228, .150), (.230, .118)], .14, .1535, "TRIM", .002)
across(BF, BU, [(.146, .028), (.158, .028), (.161, .024), (.161, 0)], 6, "STEEL")
drum(BF, BU, .112, .019, "STEEL", 16)
for k in (1, -1) if TIER < 5 else ():
    lathe([(k * .045, 0), (k * .045, .030), (k * .111, .034), (k * .111, 0)], 16, "FRAME", place=lambda a, x, y: (BF + x, a, BU + y))     # spacers beside its eye
block((.110, .140), (-.112, .112), (.100, .205), "HULL", .004)                                                                         # tying them together
block((.134, .1435), (-.070, .070), (.125, .185), "TRIM", .002)
for f, u in ((.072, .082), (.072, -.082)):
    for k in (1, -1):
        stud((f, k * .172, u), (0, k, 0), .008, .005, "STEEL", 6, True)
swell(neck, GIRTH, rig.HIP[0] - H * GIRTH, WIDE)
finish(OWN + "Shoulder", (0, 0, 0))

# ================================================================ the thigh: from joint 1 out to joint 2
L = .75
drum(0, 0, .112, .088, "FRAME")                                          # its knuckle, between the cheeks
for s in (-.060, .0, .060):
    lathe([(s - .010, .08), (s - .010, .092), (s + .010, .092), (s + .010, .08)], 28, "STEEL", place=lambda a, x, y: (x, a, y))
hull([(f, a * s, u) for a in (1, -1) for f, s, u0, u1 in ((.0, .088, -.066, .066), (.180, .100, -.078, .078)) for u in (u0, u1)], "FRAME", .004)
TOP = [(.158, .074), (.186, .104), (.275, .110), (.300, .094), (.440, .094), (.465, .110), (.560, .104), (.590, .078)]
slab(deep([(.158, -.050)] + TOP + [(.590, -.060), (.560, -.092), (.440, -.098), (.400, -.112), (.250, -.112), (.205, -.092)]), -.120, .120, "HULL", .006, False)
slab(deep([(.170, -.036), (.170, .060), (.196, .088), (.552, .088), (.578, .062), (.578, -.046), (.552, -.070), (.196, -.070)]), .104, .150, "SHELL", .008)
slab(deep([(.200, -.070), (.215, -.118), (.262, -.136), (.395, -.136), (.440, -.116), (.540, -.110), (.556, -.070)]), -.098, .098, "FRAME", .005, False)   # its belly
for i in range(5):
    block((.272 + i * .026, .286 + i * .026), (-.070, .070), (-.169, -.150), "TRIM", .001)
hull([(f, s, u) for f, s, u in ((.302, .072, .112), (.302, -.072, .112), (.438, .072, .112), (.438, -.072, .112), (.316, .060, .123), (.316, -.060, .123), (.424, .060, .123), (.424, -.060, .123))], "TRIM", .002)
for i in range(4):
    block((.326 + i * .024, .338 + i * .024), (-.046, .046), (.115, .1265), "STEEL", .001)
for f, u in ((.200, .076), (.548, .076), (.200, -.054), (.548, -.054)):
    for k in (1, -1):
        stud((f, k * .150, u), (0, k, 0), .0095, .006, "STEEL", 6, True)
for f in (.215, .535):
    for k in (1, -1):
        stud((f, k * .084, .128), (0, 0, 1), .0085, .006, "STEEL", 6, True)
slab([(.540, -.062), (.540, .062)] + arc(L, 0, .112, 110, -110, 18), .124, .158, "FRAME", .004)                                      # the fork round the knee
hull([(f, a * s, b * u) for a in (1, -1) for b in (1, -1) for f, s, u in ((.560, .125, .060), (.618, .125, .052))], "FRAME", .004)
across(L, 0, [(.150, .128), (.172, .128), (.180, .120), (.180, .098), (.174, .094), (.174, 0)], 36, "HULL")                              # the knee's discs, with their light
across(L, 0, [(.172, .0935), (.1765, .0935), (.1765, .076), (.172, .076)], 36, "FRAME")
across(L, 0, [(.1735, .0750), (.1800, .0735), (.1800, .0600), (.1735, .0585)], 36, "GLOW")
across(L, 0, [(.172, .0575), (.185, .0575), (.189, .0530), (.189, .0440), (.185, .0410), (.185, 0)], 28, "FRAME")
across(L, 0, [(.183, .030), (.196, .030), (.199, .026), (.199, 0)], 6, "STEEL")
ring_of(L, 0, .179, .109, 8, .0075, 22.5)
if TIER == 5:                                                            # a second layer of armour on its sides and top
    slab(deep([(.205, -.020), (.205, .050), (.226, .074), (.500, .074), (.522, .050), (.522, -.030), (.500, -.054), (.226, -.054)]), .146, .182, "SHELL", .010)
    for i in range(4):
        for k in (1, -1):
            block((.300 + i * .040, .322 + i * .040), (k * .180, k * .1845), (-.048, -.014), "TRIM", .001)
    hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.200, .112, .118), (.560, .112, .112), (.232, .092, .164), (.525, .092, .160), (.200, .112, .100), (.560, .112, .100))], "HULL", .008)
    for f in (.262, .498):
        for k in (1, -1):
            stud((f, k * .070, .162), (0, 0, 1), .011, .008, "STEEL", 6, True)
    for i in range(4):
        block((.318 + i * .034, .336 + i * .034), (-.050, .050), (.155, .170), "FRAME", .002)
grown("Thigh", 1, .22, .53, L, rig.THIGH, WIDE)

# ================================================================ the shin: hangs from joint 2, with the strut's horns on top
S, HF, HU = .95, .0, .25
HO = .022 if TIER == 5 else .0                                           # its horns are further apart, for two struts
drum(0, 0, .120, .098, "FRAME")
for s in (-.112, .112):
    lathe([(s - .007, .09), (s - .007, .104), (s + .007, .104), (s + .007, .09)], 32, "STEEL", place=lambda a, x, y: (x, a, y))
slab([(HF + .043, HU)] + arc(HF, HU, .043, 0, 180, 10) + [(-.100, .050), (-.108, -.030), (-.090, -.120), (.090, -.120), (.108, -.030), (.100, .050)], *((.100, .120) if TIER == 5 else (.050, .098)), "HULL", .006)    # horns
slab([(.0, .190), (-.052, .075), (.052, .075)], .09, .1005 + HO, "TRIM", .002)
across(HF, HU, [(.094 + HO, .027), (.106 + HO, .027), (.109 + HO, .023), (.109 + HO, 0)], 6, "STEEL")
drum(HF, HU, .101 if TIER == 5 else .060, .019, "STEEL", 16)
block((-.085, .085), (-.102, .102), (-.175, -.070), "FRAME", .006)       # its neck
hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((-.104, .100, -.130), (.104, .100, -.130), (-.112, .112, -.165), (.118, .112, -.165), (-.112, .112, -.400), (.112, .112, -.425), (-.070, .112, -.450), (.070, .112, -.450))], "HULL", .007)
slab([(-.092, -.148), (.096, -.148), (.104, -.170), (.098, -.395), (.080, -.428), (-.050, -.428), (-.096, -.385), (-.100, -.170)], .104, .136, "SHELL", .008)      # the upper guard
hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.112, .085, -.160), (.134, .072, -.185), (.132, .072, -.375), (.108, .085, -.410))], "HULL", .006)          # on its front
for u in (-.215, -.345):
    for k in (1, -1):
        hull([(.128 + d, k * s + a * .0045, u + k2 * .018 * (1 if u > -.3 else -1)) for d in (0, .0075) for s, k2 in ((.052, 1), (.036, -1)) for a in (-1, 1)], "TRIM", 0)
block((-.085, .085), (-.095, .095), (-.480, -.430), "FRAME", .003)       # the dark seam, with a latch
hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.080, .038, -.440), (.080, .038, -.486), (.128, .032, -.446), (.128, .032, -.480))], "FRAME", .004)
block((.120, .1315), (-.020, .020), (-.470, -.456), "AMBER", .001)
if TIER > 3:
    LOW = [(-.094, -.462), (.102, -.462), (.108, -.490), (.084, -.800), (.062, -.850), (-.052, -.850), (-.062, -.700), (-.098, -.620)]
    slab(LOW, -.104, .104, "HULL", .006, False)                              # the lower guard
    slab([(-.078, -.478), (.084, -.478), (.090, -.500), (.068, -.785), (.052, -.815), (-.034, -.815), (-.044, -.690), (-.080, -.608)], .098, .124, "SHELL", .007)
    hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.102, .070, -.505), (.120, .058, -.525), (.100, .052, -.770), (.080, .062, -.795))], "HULL", .005)
    slab([(-.070, -.560), (-.112, -.590), (-.118, -.500), (-.096, -.180), (-.070, -.180)], -.062, .062, "FRAME", .004, False)                # the back: dark, with ribs
    for i in range(6):
        block((-.122 + i * .0022, -.100), (-.044, .044), (-.492 + i * .040, -.474 + i * .040), "TRIM", .001)
for f, u in ((-.070, -.185), (.072, -.185), (.070, -.385), (-.060, -.500), (.064, -.505), (.044, -.780))[:3 if TIER == 3 else 6]:
    s = .136 if u > -.45 else .124
    for k in (1, -1):
        stud((f, k * s, u), (0, k, 0), .0095, .006, "STEEL", 6, True)
slab([(.060, -.800), (-.052, -.800), (-.072, -S + .020)] + arc(0, -S, .074, 165, 375, 16), .064, .112, "HULL", .006)                     # the fork round the ankle
across(0, -S, [(.108, .052), (.117, .052), (.121, .048), (.121, .036), (.117, .033), (.117, 0)], 24, "FRAME")
across(0, -S, [(.114, .024), (.127, .024), (.130, .020), (.130, 0)], 6, "STEEL")
ENDS = {3: (-.040, .070, -.800), 4: (-.068, .070, -.770), 5: (-.044, .070, -.790)}[TIER]        # its hoses go in at the bottom: under the lower guard, or into the ankle's collar
for k in (1, -1):
    tube(curve([(f, k * s, u) for f, s, u in ((-.085, .078, -.130), (-.128, .088, -.185), (-.122, .084, -.420), (-.112, .080, -.640), ENDS)], 4), .0095, 6, "RUBBER")
if TIER == 3:                                                            # a bare shaft beside two rods, with a slim guard down its front
    hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((-.056, .062, -.455), (.062, .062, -.455), (-.040, .044, -.80), (.046, .044, -.80))], "FRAME", .005)
    for u0, u1 in ((-.474, -.512), (-.782, -.826)):
        hull([(f, a * .100, u) for a in (1, -1) for f in (-.060, .072) for u in (u0, u1)], "HULL", .006)
    rod((.004, .080, -.50), (.004, .080, -.80), .017, 14, "STEEL", True)
    rod((.004, .080, -.50), (.004, .080, -.625), .024, 14, "FRAME", True)
    hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.060, .060, -.500), (.100, .050, -.520), (.092, .040, -.755), (.050, .050, -.790), (.074, .058, -.500))], "HULL", .006)
    for u in (-.600, -.632, -.664):
        block((.085, .1035), (-.026, .026), (u, u + .016), "TRIM", .001)
    for u in (-.493, -.804):
        for k in (1, -1):
            stud((-.032, k * .1, u), (0, k, 0), .0085, .006, "STEEL", 6, True)
if TIER == 5:                                                            # a kneecap, thicker guards, and a light at the ankle too
    hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.095, .112, .075), (.128, .090, .100), (.170, .078, .040), (.182, .078, -.040), (.160, .095, -.190), (.100, .116, -.200))], "HULL", .010)
    hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.150, .044, .040), (.188, .040, .012), (.194, .040, -.050), (.160, .044, -.120))], "FRAME", .004)
    block((.180, .1975), (-.026, .026), (-.040, -.016), "AMBER", .001)
    slab([(-.076, -.178), (.082, -.178), (.090, -.196), (.082, -.375), (.064, -.402), (-.036, -.402), (-.078, -.366), (-.084, -.196)], .132, .164, "SHELL", .010)
    slab([(-.064, -.500), (.076, -.500), (.082, -.518), (.064, -.740), (.046, -.765), (-.022, -.765), (-.034, -.680), (-.066, -.600)], .120, .150, "SHELL", .009)
    across(0, -S, [(.112, .100), (.134, .100), (.140, .094), (.140, .074), (.135, .070), (.135, 0)], 32, "HULL")
    across(0, -S, [(.134, .066), (.1395, .065), (.1395, .050), (.134, .049)], 32, "GLOW")
    across(0, -S, [(.134, .040), (.150, .040), (.153, .036), (.153, 0)], 6, "STEEL")
    hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((.085, .092, -.500), (.140, .070, -.520), (.150, .066, -.640), (.112, .060, -.790), (.070, .084, -.800))], "HULL", .008)
grown("Shin", 2, .18, .76, S, rig.SHIN, WIDE)

# ================================================================ the ankle: tips on joint 3, and the foot turns under it
drum(0, 0, .060, .056, "FRAME", 24)
lathe([(-.012, .05), (-.012, .061), (.012, .061), (.012, .05)], 24, "STEEL", place=lambda a, x, y: (x, a, y))
hull([(f, a * s, u) for a in (1, -1) for f, s, u in ((-.046, .052, 0), (.046, .052, 0), (-.040, .046, -.095), (.040, .046, -.095))], "FRAME", .005)
for k in (1, -1):
    hull([(k * f, a * .026, u) for a in (1, -1) for f, u in ((.044, -.020), (.058, -.034), (.062, -.095), (.038, -.095))], "STEEL", .004)
post(0, 0, [(-.085, 0), (-.085, .070), (-.092, .076), (-.101, .076), (-.101, .066), (-.108, .066), (-.108, .078), (-.122, .078), (-.122, 0)], 28, "FRAME")
grown("Ankle")

# ================================================================ the foot: toes round a hub
TOES = 3 if TIER == 3 else 5
LONG, BROAD = {3: (1.12, 1.0), 4: (1.0, 1.0), 5: (1.25, 1.2)}[TIER]          # how much longer and broader the toes are than tier 4's
SOLE = -.30
n = 10
hull([(r * math.cos(math.tau * (i + .5) / n), r * math.sin(math.tau * (i + .5) / n), u) for i in range(n) for r, u in ((.088, -.114), (.124, -.150), (.132, -.205), (.110, -.235))], "HULL", .006)
post(0, 0, [(-.108, 0), (-.108, .084), (-.120, .084), (-.120, 0)], 28, "STEEL")
post(0, 0, [(-.220, .0), (-.220, .100), (-.270, .086), (-.282, .070), (-.282, 0)], 20, "FRAME")                                           # a pad under the hub
for i in range(TOES):
    t = math.tau * i / TOES
    def toe(r, w, u):
        r, w = r if r < .1 else .1 + (r - .1) * LONG, w * BROAD
        return (r * math.cos(t) - w * math.sin(t), r * math.sin(t) + w * math.cos(t), u)
    hull([toe(r, a * w, u) for a in (1, -1) for r, w, u in ((.085, .048, -.135), (.085, .052, -.235), (.128, .050, -.142), (.215, .046, -.205), (.225, .044, -.222), (.205, .050, -.262), (.120, .052, -.262))], "HULL", .006)
    hull([toe(r, a * w, u) for a in (1, -1) for r, w, u in ((.098, .022, -.120), (.098, .026, -.160), (.150, .024, -.145), (.150, .026, -.180))], "FRAME", .003)      # its hinge
    hull([toe(r, a * w, u) for a in (1, -1) for r, w, u in ((.145, .044, -.240), (.205, .040, -.214), (.262, .040, -.232), (.288, .038, -.268), (.290, .040, SOLE + .006), (.284, .038, SOLE), (.150, .042, SOLE))], "FRAME", .004)   # the dark tip
    for j in range(3):                                                   # its grips
        hull([toe(.232 + j * .022 + d, a * .030, -.2155 - j * .017 - abs(j - 1) * .000 - e) for a in (1, -1) for d, e in ((0, 0), (.011, .0065), (0, .012), (.011, .019))], "TRIM", 0)
    for a in (1, -1):
        stud(toe(.180, a * .0475, -.225), (-a * math.sin(t), a * math.cos(t), 0), .009, .006, "STEEL", 6, True)
if TIER == 5:                                                            # a heavy collar over their roots
    post(0, 0, [(-.120, .10), (-.120, .150), (-.132, .164), (-.185, .172), (-.196, .160), (-.196, .10)], TOES * 2, "HULL", .005, math.pi / 2 + math.pi / TOES / 2, False)
grown("Foot")

# ================================================================ the gas strut: a glowing tube on the shoulder, a rod on the knee. Tier 5 has two, side by side and slimmer
SLIM = .80 if TIER == 5 else 1.0
lathe([(-.042, 0), (-.042, .031), (-.037, .036), (.037, .036), (.042, .031), (.042, 0)], 20, "FRAME", place=lambda a, x, y: (x, a, y))    # its eye
hull([(f, a * s, b * s) for a in (1, -1) for b in (1, -1) for f, s in ((.015, .022), (.075, .026))], "FRAME", .004)
lathe([(.062, 0), (.062, .050), (.070, .058), (.122, .058), (.130, .050), (.130, 0)], 24, "FRAME")
lathe([(.080, .055), (.080, .0605), (.092, .0605), (.092, .055)], 24, "STEEL")
lathe([(.126, .041), (.352, .041)], 24, "GLOW")
for i in range(4):                                                       # bars along the tube
    a = math.tau * (i + .5) / 4
    tube([(.125, .0475 * math.cos(a), .0475 * math.sin(a)), (.353, .0475 * math.cos(a), .0475 * math.sin(a))], .0062, 6, "STEEL")
for f in (.200, .278):
    lathe([(f - .006, .040), (f - .006, .0535), (f + .006, .0535), (f + .006, .040)], 24, "FRAME")
lathe([(.348, 0), (.348, .050), (.356, .058), (.424, .058), (.434, .050), (.446, .038), (.446, .024), (.440, .0)], 24, "FRAME")
lathe([(.396, .055), (.396, .0605), (.410, .0605), (.410, .055)], 24, "STEEL")
grown("StrutBody", wide=SLIM)
lathe([(-.048, 0), (-.048, .031), (-.043, .036), (.043, .036), (.048, .031), (.048, 0)], 20, "FRAME", place=lambda a, x, y: (x, a, y))
lathe([(-.090, 0), (-.090, .026), (-.084, .031), (-.020, .031), (-.020, 0)], 16, "FRAME")
LONGEST = .560 if TIER == 5 else .470                                     # tier 5's stands with its struts further out
lathe([(-LONGEST, 0), (-LONGEST, .0215), (-.080, .0215)], 20, "STEEL")
grown("StrutRod", wide=SLIM)
save("leg%s.blend" % OWN[3:])
