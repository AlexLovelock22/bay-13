"""Builds the plasma cannons of tiers 1 to 3 from scratch, PC-01, PC-02 and PC-03 -> art/plasma<tier>.blend. The tier 4 one is the PC-08 and the tier 5 one
the PC-12, both from make_plasma.py, and these are the same gun with less on it: the lower the tier, the smaller and plainer. For each tier:

    blender -b --python tools/make_plasmas.py -- 1                      the model (REPLACES art/plasma1.blend)
    python tools/plasma_markings.py 1                                  its lettering and panel lines
    blender -b art/plasma1.blend --python tools/bake_part.py -- plasma1   its textures -> parts/plasma1_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"      into parts/parts.glb
    blender -b --python tools/slim_parts.py                            and parts/slim.glb

To change a model by hand, edit the .blend and run only the last three.
They all have the caged coils, the drum with its lettering, and the four flared vents. There's only the gun here: each stands on its own tier's SMG's stand
(make_smg1.py to make_smg3.py), as the PC-08 and SG-12 share one. Everything's given as (forward, side, up) in the PC-08's sizes, and then made SIZE times that.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from mathutils import Matrix

TIER = int(sys.argv[sys.argv.index("--") + 1])
def of(*each):
    return each[TIER - 1]
SIZE = of(.60, .72, .85)
HINGE = of((-.123, .408), (-.1175, .400), (-.112, .392))                 # the stand's, in metres: forward of the cell's middle, above its floor
AXIS = of(.141, .166, .191) / SIZE                                       # the barrel's axis above it. This, the hinge and FRONT are in build/tiers.gd too, and DRUM in bake_part.py
BETWEEN = of(.061, .070, .077) / SIZE                                    # half the room between the stand's arms
R = .200
CAGE = of((.330, .640), (.340, .720), (.375, .790))                      # the barrel, from the collar to the muzzle
FRONT = of(.860, .950, 1.000)

# ================================================================ the gun
part_kit.lift = AXIS
A, B = CAGE
# ---- Barrel: coils glowing inside a cage: one row of windows, or two.
rows = of([(A + .060, B - .050)], [(A + .058, B - .052)], [(.432, .580), (.612, .760)])
cage = lathe([(A, .118), (A, .156), (B, .156), (B, .118)], 48, "FRAME", closed=True)
def openings():
    for a in (45, 135, 225, 315):
        for f0, f1 in rows:
            window(a, f0, f1, of(.060, .068, .072), .09, .2, .018)
def rims():
    for a in (45, 135, 225, 315):
        for f0, f1 in rows:
            window(a, f0 - .009, f1 + .009, of(.070, .078, .081), .139, .2, .022)
cut(cage, rims)
cut(cage, openings)
soften(cage, 30)
lathe([(A + .010, .060), (A + .015, .091), (B - .010, .091), (B - .005, .060)], 32, "TRIM")
coils = of(6, 10, 14)
step = (B - A - .045) / coils                                            # fewer, fatter coils lower down
for i in range(coils):
    f = A + .025 + i * step
    w = step * .66
    lathe([(f, .088), (f + w * .1, .1035), (f + w * .35, .1105), (f + w * .65, .1105), (f + w * .9, .1035), (f + w, .088)], 32, "GLOW")
for a in (0, 90, 180, 270):                                              # rails
    wide = .040 if a % 180 == 0 else of(.036, .032, .030)
    high = of(.172, .176, .180)
    claw(a, [(A + .010, .145, .166, wide + .006, wide), (A + .025, .145, high, wide + .006, wide - .004), (B - .020, .145, high, wide + .006, wide - .004), (B + .010, .145, .168, wide + .006, wide)], "FRAME", .004)
    if a % 180 == 0:
        if TIER > 1:
            claw(a, [(A + .055, .170, high + .0065, .018, .012), (B - .050, .170, high + .0065, .018, .012)], "STEEL", .002)
    elif TIER == 1:                                                      # bolts, where the others have lights
        for f in (A + .050, B - .045):
            bolt(f, high - .001, 0, .013, .009, a == 90)
    else:
        f0, f1 = of(None, (A + .110, B - .100), (.500, .690))
        window(a, f0 - .010, f1 + .010, .0175, .165, high + .0035, .006, "TRIM")
        window(a, f0, f1, .009, .165, high + .0050, .004, "GLOW")
for f in of((A + .030, B - .018), (A + .028, B - .020), (.418, .596, .778)):   # hoops
    lathe([(f - .012, .150), (f - .009, .163), (f + .009, .163), (f + .012, .150)], 48, "FRAME")

# ---- Muzzle.
F = FRONT - 1.0
if TIER == 1:                                                            # a plain dark ring with a pale band round it
    lathe([(B, .110), (B, .160), (B + .010, .170), (B + .050, .170), (B + .058, .164)], 48, "FRAME")
    lathe([(B + .054, .150), (B + .054, .172), (B + .062, .178), (B + .128, .178), (B + .138, .170), (B + .138, .150)], 48, "HULL")
    lathe([(B + .130, .150), (B + .130, .160), (B + .190, .150), (B + .212, .140), (B + .220, .128), (B + .214, .114), (B + .190, .104)], 48, "FRAME")
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        stud((B + .200, math.sin(a) * .1465, math.cos(a) * .1465), (1, math.sin(a) * .6, math.cos(a) * .6), .010, .007)
else:                                                                    # the PC-08's rounded cap, held on by two or four clamps
    lathe([(B, .110), (B, .158), (B + .008, .170), (B + .022, .176), (.862 + F, .176), (.866 + F, .172), (.872 + F, .172), (.876 + F, .176), (.915 + F, .176), (.945 + F, .168), (.968 + F, .153), (.982 + F, .134), (.986 + F, .122), (.980 + F, .112), (.955 + F, .106)], 48, "HULL")
    lathe([(.958 + F, .112), (.958 + F, .104), (.930 + F, .098), (.880 + F, .094)], 32, "FRAME")
    for a in of((), (0, 180), (0, 90, 180, 270)):
        claw(a, [(.835 + F, .168, .186, .028, .022), (.850 + F, .168, .194, .028, .024), (.925 + F, .165, .192, .028, .024), (.968 + F, .140, .176, .026, .022)], "FRAME", .003)
        claw(a, [(.935 + F, .112, .186, .024, .024), (.988 + F, .104, .160, .020, .020), (.996 + F, .108, .148, .017, .017)], "FRAME", .003)
        claw(a, [(.862 + F, .18, .1965, .011, .009), (.900 + F, .18, .1965, .011, .009)], "STEEL", .0015)
# The bore: a lit ring round a bright core.
lathe([(.930 + F, .102), (.884 + F, .096), (.884 + F, .084), (.874 + F, .080)], 32, "FRAME")
lathe([(.886 + F, .097), (.886 + F, .084), (.874 + F, .080)], 32, "GLOW")
lathe([(.874 + F, .081), (.850 + F, .070), (.850 + F, .058), (.862 + F, .052), (.862 + F, .040)], 32, "STEEL")
lathe([(.858 + F, .046), (.866 + F, .034), (.870 + F, 0)], 24, "GLOW")
for i in range(of(4, 6, 8)):
    claw(i * 360 / of(4, 6, 8) + 22.5, [(.876 + F, .058, .100, .007, .009), (.925 + F, .080, .102, .007, .009)], "FRAME", .0015)

# ---- Collar between the barrel and the body: dark, with teeth.
C = A - .035                                                             # the front of the drum
lathe([(C - .040, .120), (C - .040, .172), (A + .010, .172), (A + .017, .164), (A + .017, .120)], 48, "TRIM")
teeth = of(16, 24, 32)
for i in range(teeth):
    w = .0095 * 36 / teeth * .92
    claw(i * 360 / teeth, [(C + .002, .165, .181, w, w * .8), (A + .008, .165, .179, w, w * .8)], "STEEL", 0)

# ---- Body: a smooth drum in front, and an angular back half grown out of it.
BACK = of(-.255, -.300, -.340)
lathe([(C, .160), (C, .186), (C - .004, .192), (C - .020, R), (.135, R), (.131, .1965), (.127, .1965), (.123, R), (-.06, R), (-.10, .188), (-.10, .12)], 64, "SHELL")
def eight(f, half, cut_):
    return [(f, a * x * half, b * y * half) for a in (-1, 1) for b in (-1, 1) for x, y in ((1, 1 - cut_), (1 - cut_, 1))]
hull(eight(.035, .184, .50) + eight(-.035, .208, .52) + eight(BACK + .100, .204, .50) + eight(BACK, .160, .50), "HULL", .005)
hull(eight(BACK + .020, .152, .45) + eight(BACK - .055, .130, .45), "FRAME", .004)

# ---- The four flared vents: stubs on the PC-01, nearly the PC-08's on the PC-03.
vane = of([(-.015, .180, .204, .044, .032), (-.060, .180, .228, .058, .040), (-.170, .170, .234, .060, .040), (-.300, .222, .272, .040, .029), (-.325, .234, .278, .035, .026)],
          [(.040, .180, .203, .052, .040), (-.020, .180, .230, .070, .049), (-.180, .170, .244, .074, .051), (-.355, .240, .292, .046, .034), (-.385, .256, .299, .040, .030)],
          [(.070, .180, .203, .058, .044), (.008, .180, .232, .080, .055), (-.150, .170, .248, .086, .059), (-.235, .170, .257, .076, .052), (-.400, .250, .304, .050, .038), (-.430, .268, .313, .044, .034)])
for a in (48, -48, 132, -132):
    claw(a, vane, "HULL", .005)
    if TIER == 3:
        claw(a, [(-.385, .238, .308, .054, .042), (-.398, .242, .315, .054, .042), (-.442, .272, .324, .046, .034), (-.450, .280, .318, .040, .028)], "FRAME", .004)
    if TIER == 1 or TIER == 2 and abs(a) > 90:
        continue
    g0, g1, bars, w = of(None, (-.030, -.150, 4, .034), (-.010, -.160, 6, .040))   # a grille let into its outer face
    claw(a, [(g0 + .016, .2, top(vane, g0) + .003, w + .008, w + .004), (g0, .2, top(vane, g0) + .010, w + .012, w + .008), (g1, .2, top(vane, g1) + .010, w + .012, w + .008), (g1 - .016, .2, top(vane, g1) + .003, w + .008, w + .004)], "FRAME", .003)
    claw(a, [(g0 - .008, .2, top(vane, g0 - .008) + .0115, w, w), (g1 + .008, .2, top(vane, g1 + .008) + .0115, w, w)], "TRIM", 0)
    step = (g0 - g1 - .020) / bars
    for i in range(bars):
        f = g0 - .012 - i * step
        r = top(vane, f)
        claw(a, [(f, .2, r + .0165, w, w - .001), (f - step * .5, .2, r + .0135, w, w - .001)], "STEEL", 0)

# ---- Amber vents: only on top of the PC-01, and in each side of the others too.
bars = of(3, 4, 5)
long = .024 * bars + .018
for a in of((0,), (0, 90, -90), (0, 90, -90)):
    f0, r = of(-.020, -.015, -.002), .208
    claw(a, [(f0 + .020, r - .03, r + .010, .058, .050), (f0 + .012, r - .03, r + .022, .058, .046), (f0 - long - .010, r - .03, r + .022, .058, .046), (f0 - long - .020, r - .03, r + .010, .058, .050)], "FRAME", .004)
    window(a, f0 - long, f0, .038, r, r + .0235, .008, "TRIM")
    for i in range(bars):
        f = f0 - .013 - i * .024
        claw(a, [(f, r, r + .0265, .031, .030), (f - .0135, r, r + .0265, .031, .030)], "AMBER", 0)
if TIER == 3:                                                            # the latch in front of the side ones
    for k in (90, -90):
        claw(k, [(.075, .185, .212, .028, .022), (.068, .185, .221, .028, .020), (.034, .185, .222, .028, .020), (.022, .185, .222, .024, .018)], "FRAME", .003)
# The ribbed plate along the top of the drum.
ribs = of(4, 5, 6)
f0 = .045 + ribs * .030
claw(0, [(f0 + .012, .185, .2035, .056, .048), (f0, .185, .216, .056, .046), (.035, .185, .222, .060, .048), (.022, .185, .210, .062, .054)], "FRAME", .004)
for i in range(ribs):
    f = f0 - .012 - i * .030
    claw(0, [(f, .2, .2230 + i * .0010, .036, .034), (f - .016, .2, .2230 + i * .0010, .036, .034)], "STEEL", .002)
if TIER == 1:                                                            # a riveted strap round the drum, where the others have panels
    lathe([(.150, .198), (.147, .2045), (.111, .2045), (.108, .198)], 64, "FRAME")
    for a in (60, 90, 120, -60, -90, -120):
        s, u = math.sin(math.radians(a)), math.cos(math.radians(a))
        stud((.129, s * .2045, u * .2045), (0, s, u), .009, .006)

# ---- Exhaust: short, tucked in between the vents.
E = BACK + .040 - .050                                                   # as far back from the end of the body as the PC-08's
lathe([(E - .040, .10), (E - .040, .122), (E - .052, .128), (E - .085, .128), (E - .094, .120), (E - .094, .098), (E - .070, .092)], 32, "FRAME")
lathe([(E - .072, .094), (E - .072, .084), (E - .066, .080)], 32, "STEEL")
lathe([(E - .066, .082), (E - .078, .060), (E - .084, 0)], 32, "GLOW")
for i in range(of(3, 4, 6)):
    claw(i * 360 / of(3, 4, 6), [(E - .062, .030, .096, .006, .006), (E - .090, .030, .100, .005, .005)], "FRAME", 0)
lathe([(E - .070, .038), (E - .092, .033), (E - .094, 0)], 16, "FRAME")

# ---- The belly, which goes down between the stand's arms to the hinge, and hoses.
low = AXIS + .030
hull([(f, k * BETWEEN, u) for k in (-1, 1) for f, u in ((.095, -.150), (-.120, -.150), (.090, -.185), (-.115, -.185), (.040, -low + .012), (-.040, -low + .012), (.022, -low), (-.022, -low))], "FRAME", .005)
hull([(f, k * .128, u) for k in (-1, 1) for f, u in ((.110, -.130), (-.140, -.130), (.095, -.176), (-.125, -.176))], "FRAME", .004)
rod((0, -BETWEEN - .012, -AXIS), (0, BETWEEN + .012, -AXIS), .024, 16, "STEEL")
s = BETWEEN * .72
for k in (1, -1):
    for i in range(of(1, 2, 2)):
        f = .215 - i * .038
        rod((f, k * s, -.172), (f, k * s, -.196), .0145, 10, "STEEL")
        tube(curve([(f, k * s, -.186), (f - .004, k * s, -.226), (f - .040, k * s * .96, -.256 + i * .008), (.078 - i * .010, k * s * .92, -.246 + i * .006), (.030, k * s * .85, -.225)], 4), .0095, 8, "RUBBER")
    tube(curve([(BACK + .090, k * s, -.150), (BACK + .080, k * s, -.205), (BACK + .130, k * s, -.246), (-.080, k * s * .95, -.240), (-.030, k * s * .9, -.215)], 4), .0115, 8, "RUBBER")
name = "Plasma%dTurret" % TIER
finish(name, (0, 0, 0))
gun = bpy.data.objects[name]
gun.data.transform(Matrix.Scale(SIZE, 4))
part_kit.lift = 0
gun.location = at((HINGE[0], 0, HINGE[1]))
v = [p.co for p in gun.data.vertices]
print("HINGE", HINGE, "AXIS", round(AXIS * SIZE, 4), "MUZZLE", round(FRONT * SIZE, 4), "REACH", round(max(p.length for p in v), 3), "TOP", round(HINGE[1] + max(p.z for p in v), 3), "DRUM", round(-.12 * SIZE, 4), round(C * SIZE, 4), R * SIZE)
save("plasma%d.blend" % TIER)
