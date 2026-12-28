"""Builds the rail guns of tiers 2 and 3 from scratch, RG-02 and RG-03 -> art/rail<tier>.blend. The tier 4 one is the RG-16 and the tier 5 one the RG-20,
both from make_rail.py, and these are the same gun with less on it: shorter, with fewer capacitors, coils and fins. There's no tier 1 rail gun. For each tier:

    blender -b --python tools/make_rails.py -- 2                       the model (REPLACES art/rail2.blend)
    python tools/rails_markings.py                                     its lettering and panel lines (does both)
    blender -b art/rail2.blend --python tools/bake_part.py -- rail2    its textures -> parts/rail2_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"      into parts/parts.glb
    blender -b --python tools/slim_parts.py                            and parts/slim.glb

To change a model by hand, edit the .blend and run only the last three.
There's only the gun here: each stands on its own tier's SMG's stand (make_smg2.py, make_smg3.py), as plasma cannons do. Everything's given as
(forward, side, up) in the RG-16's sizes, and then made SIZE times that.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from mathutils import Matrix

TIER = int(sys.argv[sys.argv.index("--") + 1])
of = lambda *each: each[TIER - 2]
SIZE = of(.76, .87)
HINGE = of((-.1175, .400), (-.112, .392))
AXIS = of(.166, .191) / SIZE
BETWEEN = of(.070, .077) / SIZE
LONGER = .50 / SIZE                                                       # a block, as make_rail.py has
END = of(1.13, 1.33) + LONGER                                            # where the rails stop: the RG-16's is 2.06
part_kit.lift = AXIS


def prism(f0, f1, ring, mat, bevel=.004, side=True, f1_low=None):
    low = min(u for _, u in ring)
    hull([(g if g is not None and u < low + .001 else f, s, u) for f, g in ((f0, None), (f1, f1_low)) for s, u in ring], mat, bevel, side)


def octagon(half_s, half_u, corner):
    return [(a * s, b * u) for a in (-1, 1) for b in (-1, 1) for s, u in ((half_s, half_u - corner), (half_s - corner, half_u))]


# ================================================================ the barrel
W0, W1 = of(.70, .76), END - .115                                        # the window on the coil
coils = of(37, 41)
def coil(f0, f1, r, hot):
    lathe([(f0 - .01, hot), (f1 + .01, hot)], 12, "GLOW")
    step = (f1 - f0) / coils
    for i in range(coils):                                               # fewer, fatter rings lower down
        f, w = f0 + (i + .5) * step, step * .30
        lathe([(f - w, r * .45), (f - w, r * .88), (f - w * .45, r), (f + w * .45, r), (f + w, r * .88), (f + w, r * .45)], 20, "GLOW" if i % 2 == 0 else "FRAME")
for a in (1, -1):
    for b in (1, -1):
        hull([(f, a * s, b * u) for f in (.505, END) for s, u in ((.020, .092), (.068, .092), (.099, .061), (.099, .013), (.066, .013), (.020, .062))], "SHELL", .004)
        cut(part_kit.pieces[-1], lambda: hull([(f, a * s, u) for s in (.03, .13) for f, u in ((W0, -.016), (W0, .016), (W0 + .03, .037), (W1 - .03, .037), (W1, .016), (W1, -.016), (W1 - .03, -.037), (W0 + .03, -.037))], "TRIM", 0))
        hull([(f, a * s, b * u) for f, d in ((END - .007, 0), (END + .021, 0), (END + .027, .006)) for s, u in ((.032, .086 - d), (.064, .086 - d), (.093 - d, .058), (.093 - d, .032), (.066, .032), (.032, .062))], "FRAME", .003)
coil(W0 + .02, W1 - .02, .034, .0125)
for k in (1, -1):                                                    # bars along the window's edges
    hull([(f, s, k * u) for f in (W0 + .01, W1) for s in (-.062, .062) for u in (.030, .060)], "FRAME", .003)
    if TIER == 3:
        for i in range(15):
            box(W0 + .06 + i * (W1 - W0 - .12) / 14, 0, k * .030, (.022, .118, .009), "STEEL", .002)
hull([(f, s, u) for f in (.50, W1) for s in (-.026, .026) for u in (.040, .068)], "TRIM", 0)   # the bar in the top slot
if TIER == 3:
    for i in range(27):
        f = .70 + i * .0406
        hull([(f + a + s * .5, s, u) for a in (-.0065, .0065) for s in (-.0195, .0195) for u in (.06, .080)], "STEEL", .0015)
prism(.62, .655, octagon(.110, .103, .036), "FRAME", .004, False)    # a strap round everything
if TIER == 3:
    prism(.626, .649, octagon(.1125, .1055, .037), "TRIM", .002, False)
for k in (1, -1):
    bolt(.6375, .1115, k * .052, .009, .006)
tops = (1,) if TIER == 2 else (1, -1)
# The muzzle: a dark ring, a steel one, and the lit bore.
M = END - .04
lathe([(M - .09, .03), (M - .09, .052), (M - .065, .058), (M, .058), (M + .007, .052), (M + .007, .03)], 32, "FRAME")
lathe([(M, .038), (M, .060), (M + .023, .060), (M + .027, .055), (M + .027, .046), (M + .013, .042), (M + .013, 0)], 32, "STEEL")
lathe([(M + .014, .0455), (M + .0215, .0445), (M + .0215, .0340), (M + .014, .0330)], 32, "GLOW")
lathe([(M + .014, .0330), (M + .0195, .0320), (M + .0195, .0200), (M + .014, .0190), (M + .014, 0)], 32, "TRIM")
lathe([(M + .0145, .0150), (M + .019, .0120), (M + .020, 0)], 20, "GLOW")
for k in tops:
    hull([(f, s, k * u) for f, u in ((M - .085, .080), (M - .067, .112), (M + .019, .112), (M + .041, .080)) for s in (-.054, .054)], "FRAME", .005)
    hull([(f, s, k * u) for f, u in ((M - .053, .10), (M - .049, .116), (M + .005, .116), (M + .009, .10)) for s in (-.028, .028)], "TRIM", .002)

# ================================================================ the receiver
lathe([(.12, .046), (.70, .046)], 24, "TRIM")
rings = of(0, 6)                                                         # the recoil spring; the lowest tier has a plain sleeve
for i in range(rings):
    f = .500 + i * .021
    lathe([(f - .0065, .046), (f - .005, .0675), (f + .005, .0675), (f + .0065, .046)], 28, "STEEL")
if not rings:
    lathe([(.47, .046), (.47, .066), (.60, .066), (.607, .058), (.607, .046)], 28, "FRAME")
prism(.130, .445, [(.04, -.034), (.04, .034), (.098, .034), (.098, -.034)], "FRAME", .003)
prism(.175, .530, [(.030, .102), (.086, .102), (.124, .066), (.124, .022), (.030, .022)], "SHELL", .004, f1_low=.498)
prism(.140, .172, [(.030, .106), (.092, .106), (.131, .068), (.131, .020), (.030, .020)], "HULL", .004)
hull([(f, s, u) for f, u in ((.140, -.022), (.500, -.022), (.540, -.048), (.540, -.088), (.140, -.088)) for s in (.030, .120)], "SHELL", .004, True)
for f0, f1, half in of(((.250, .420, .0075),), ((.262, .366, .0075), (.392, .400, .019), (.414, .422, .019))):   # its charge, showing through
    hull([(f, s, u * half) for f in (f0, f1) for s in (.09, .1015) for u in (-1, 1)], "GLOW", 0, True)
for f in of((.240, .430), (.252, .376)):
    hull([(f + a, s, u) for a in (-.006, .006) for s in (.09, .106) for u in (-.018, .018)], "STEEL", .0015, True)
hull([(f, s, u) for f in (.130, .225) for s, u in ((.09, -.040), (.09, .016), (.140, .010), (.140, -.034))], "FRAME", .005, True)
if TIER == 3:
    hull([(f, s, u) for f in (.146, .196) for s in (.13, .1455) for u in (-.027, .003)], "TRIM", .002, True)
# The capacitors, hanging outwards: two a side, then three, and the RG-16 has four.
DOWN = Vector((0, .58, -.815)).normalized()
for f in of((.270, .420), (.235, .345, .455)):
    top_ = Vector((f, .080, -.060))
    fat = of(1.32, 1.15)
    for k in (1, -1):
        def place(a, x, y):
            p = top_ + DOWN * a + Vector((1, 0, 0)) * x + Vector((0, -DOWN.z, DOWN.y)) * y
            return (p.x, p.y * k, p.z)
        lathe([(a, r * fat) for a, r in ((0, .030), (.012, .036), (.030, .036), (.032, .0335), (.042, .0335), (.044, .036), (.108, .036), (.110, .0335), (.120, .0335), (.122, .036), (.128, .036), (.134, .031), (.134, .0235), (.130, .0225), (.130, 0))], 18, "FRAME", place=place)
        for a in ((.0335,) if TIER == 2 else (.0335, .1115)):
            lathe([(a, .030 * fat), (a, .0352 * fat), (a + .007, .0352 * fat), (a + .007, .030 * fat)], 18, "GLOW", place=place)
        lathe([(.128, .0225 * fat), (.1325, .0222 * fat), (.1325, .0145 * fat), (.128, .014 * fat)], 18, "GLOW", place=place)
        lathe([(.128, .0135 * fat), (.1335, .0120 * fat), (.1335, 0)], 10, "STEEL", place=place)
hull([(f, s, u) for f in (.190, .510) for s, u in ((-.075, -.080), (.075, -.080), (-.050, -.118), (.050, -.118))], "FRAME", .005)
hull([(f, s, u) for s in (-.034, .034) for f, u in ((.500, -.080), (of(.66, .76), -.080), (of(.63, .72), -.122), (.560, -.132), (.500, -.118))], "FRAME", .005)

# ================================================================ the chassis: a spine with an armoured shoulder each side
hull([(f, s, u) for f, w, hi in ((.135, .050, .118), (.030, .078, .150), (-.190, .078, .150), (-.265, .060, .122)) for s in (-w, w) for u in (hi, -.06)], "SHELL", .005)
wide = of(.176, .194)                           # the RG-16's are .21
rows = [(.135, ((.062, .104), (.100, .104), (wide * .74, .062), (wide * .74, -.066), (.112, -.098), (.062, -.098))),
        (.015, ((.080, .140), (wide * .64, .136), (wide, .062), (wide, -.060), (wide * .80, -.108), (.062, -.108))),
        (-.170, ((.080, .140), (wide * .64, .136), (wide, .064), (wide, -.062), (wide * .80, -.108), (.062, -.108))),
        (-.245, ((.068, .108), (.098, .106), (wide * .75, .052), (wide * .75, -.054), (.108, -.090), (.062, -.090)))]
hull([(f, s, u) for f, ring in rows for s, u in ring], "SHELL", .005, True)
prism(.118, .150, [(.05, -.090), (.05, .098), (.100, .098), (.136, .058), (.136, -.060), (.112, -.090)], "TRIM", .003)
hull([(f, s, u) for s in (-.080, .080) for f, u in ((.10, .100), (-.24, .100), (-.24, -.098), (.10, -.092))], "TRIM", 0)
if TIER == 3:                                                            # one pair of short fins; the RG-16 has two long pairs
    hull([(.000, .112, .130), (.000, .176, .066), (.000, .104, .10), (.000, .166, .040), (-.170, .124, .150), (-.170, .202, .082), (-.170, .110, .11), (-.170, .186, .034),
          (-.370, .172, .186), (-.370, .228, .142), (-.370, .164, .160), (-.370, .216, .120)], "HULL", .005, True)
    hull([(-.336, .162, .188), (-.336, .230, .138), (-.336, .152, .150), (-.336, .216, .106), (-.388, .176, .194), (-.388, .236, .148), (-.388, .168, .164), (-.388, .222, .122)], "FRAME", .004, True)
    vent(face_at((-.060, .160, .6), (0, 0, -1)), .120, .054, 5)
# side boxes
s1 = wide + .030
hull([(f, s, u) for f in (.0, -.165) for s, u in ((wide - .02, .042), (wide - .02, -.070), (s1 - .010, .036), (s1, .024), (s1, -.052), (s1 - .010, -.064))], "SHELL", .005, True)
if TIER == 3:
    for f0, f1 in ((.016, -.018), (-.156, -.186)):
        hull([(f, s, u) for f in (f0, f1) for s, u in ((wide - .03, .048), (wide - .03, -.076), (s1 - .006, .042), (s1 + .006, .027), (s1 + .006, -.055), (s1 - .006, -.070))], "FRAME", .005, True)
else:
    for x in (-.030, -.135):
        for y in (.012, -.040):
            bolt(x, s1, y, .009, .006)
latch = face_at((.062, .6, -.010), (0, -1, 0))
on_face(latch, -.040, .030, -.024, .024, -.03, .012, "FRAME", .004, .008)
on_face(latch, -.022, .014, -.011, .011, 0, .016, "STEEL", .002, .003)

# ================================================================ on top: the sight
def tube8(sections, mat, bevel=.004):
    hull([(f, a * s, sight + b * u) for f, w, h, c in sections for a in (-1, 1) for b in (-1, 1) for s, u in ((w, h - c), (w - c, h))], mat, bevel)
on_axis = lambda a, x, y: (a, x, sight + y)
if TIER == 2:                                                            # a small block with a lit lens, straight on the receiver
    sight = .160
    hull([(f, s, u) for s in (-.030, .030) for f, u in ((.440, .085), (.420, .120), (.06, .126), (.0, .10))], "FRAME", .005)
    tube8([(.150, .036, .034, .012), (.300, .036, .034, .012)], "SHELL")
    tube8([(.292, .041, .039, .014), (.334, .044, .042, .015)], "FRAME")
    cut(part_kit.pieces[-1], lambda: tube8([(.314, .033, .031, .010), (.36, .035, .033, .010)], "TRIM", 0))
    lathe([(.316, .030), (.321, .022), (.323, .010), (.3235, 0)], 24, "GLOW", place=on_axis)
    lathe([(.152, .022), (.128, .022), (.124, .028), (.108, .028), (.104, .022), (.112, .018), (.112, 0)], 24, "FRAME", place=on_axis)
else:
    sight = .200
    hull([(f, s, u) for s in (-.031, .031) for f, u in ((.585, .085), (.555, .126), (.08, .132), (.01, .142), (-.01, .10))], "FRAME", .005)
    hull([(f, s, u) for s in (-.019, .019) for f, u in ((.587, .096), (.572, .117), (.545, .117), (.545, .096))], "GLOW", 0)
    for f in (.140, .245):
        hull([(f + a * w, s, u) for a in (-1, 1) for w, u in ((.028, .115), (.028, .145), (.020, .164)) for s in (-.042, .042)], "FRAME", .005)
    tube8([(.075, .038, .038, .013), (.215, .038, .038, .013), (.245, .045, .042, .015), (.345, .045, .042, .015)], "SHELL")
    tube8([(.337, .049, .046, .016), (.392, .052, .050, .017)], "FRAME")
    cut(part_kit.pieces[-1], lambda: tube8([(.366, .039, .037, .012), (.42, .042, .040, .013)], "TRIM", 0))
    lathe([(.367, .036), (.372, .036), (.372, .030), (.368, .029)], 28, "STEEL", place=on_axis)
    lathe([(.368, .030), (.3735, .022), (.3755, .010), (.376, 0)], 28, "GLOW", place=on_axis)
    lathe([(.082, .028), (.052, .028), (.048, .034), (.016, .034), (.012, .028), (.022, .024), (.022, 0)], 28, "FRAME", place=on_axis)
    post(.150, 0, [(sight + .034, .026), (sight + .046, .026), (sight + .050, .022), (sight + .050, 0)], 20, "FRAME")
vent(face_at((-.105, 0, .6), (0, 0, -1)), of(.092, .118), .090, of(3, 4), "AMBER", False, rim=.010)

# ================================================================ behind: the power cell
back = of(-.330, -.352)
prism(-.225, -.285, octagon(.088, .076, .026), "FRAME", .004, False)
prism(-.275, back, octagon(.102, .084, .030), "FRAME", .005, False)
if TIER == 3:
    prism(back + .006, back - .022, octagon(.094, .075, .026), "STEEL", .005, False)
    vent(face_at((-.314, .6, 0), (0, -1, 0)), .046, .090, 3, "AMBER", rim=.004, across=True)
    back -= .022
lathe([(back + .008, .048), (back + .008, .066), (back - .014, .066), (back - .020, .060), (back - .020, .053), (back - .006, .050)], 32, "FRAME")
lathe([(back - .002, .052), (back - .009, .042), (back - .012, .020), (back - .012, 0)], 32, "GLOW")
for i in range(of(2, 4)):
    claw(i * 360 / of(2, 4) + 45, [(back + .002, .0, .060, .005, .005), (back - .021, .0, .061, .004, .004)], "FRAME", 0)

# ================================================================ the belly, down between the stand's arms to the hinge, and hoses
low = AXIS + .030
hull([(f, k * BETWEEN, u) for k in (-1, 1) for f, u in ((.085, -.085), (-.110, -.085), (.075, -.135), (-.095, -.135), (.040, -low + .012), (-.040, -low + .012), (.022, -low), (-.022, -low))], "FRAME", .005)
rod((0, -BETWEEN - .012, -AXIS), (0, BETWEEN + .012, -AXIS), .024, 16, "STEEL")
s = BETWEEN * .80
for k in (1, -1):
    tube(curve([(-.195, k * s, -.095), (-.208, k * s, -.150), (-.160, k * s, -.200), (-.090, k * s * .95, -.208), (-.040, k * s * .85, -.180)], 4), .0125, 8, "RUBBER")
    if TIER == 3:
        tube(curve([(.185, k * .060, -.108), (.176, k * .064, -.155), (.130, k * .066, -.190), (.080, k * .066, -.196), (.030, k * .062, -.176)], 4), .0095, 8, "RUBBER")
name = "Rail%dTurret" % TIER
finish(name, (0, 0, 0))
gun = bpy.data.objects[name]
gun.data.transform(Matrix.Scale(SIZE, 4))
part_kit.lift = 0
gun.location = at((HINGE[0], 0, HINGE[1]))
v = [p.co for p in gun.data.vertices]
print("HINGE", HINGE, "AXIS", round(AXIS * SIZE, 4), "MUZZLE", round((M + .02) * SIZE, 4), "REACH cells", round(2 * max(p.length for p in v), 2), "TOP cells", round(2 * (HINGE[1] + max(p.z for p in v)), 2))
save("rail%d.blend" % TIER)
