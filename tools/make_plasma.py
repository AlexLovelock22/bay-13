"""Builds the plasma cannon (PC-08) from scratch -> art/plasma.blend.

    blender -b --python tools/make_plasma.py                    the model (REPLACES art/plasma.blend)
    blender -b art/plasma.blend --python tools/bake_part.py     its textures -> parts/plasma_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb

With `-- plasma5` it makes the tier 5 one instead, the PC-12: the same gun with a glowing cell strapped to each side, in place of its amber vents -> art/plasma5.blend.
It stands on the PC-08's base and plate. Tiers 1 to 3 are in make_plasmas.py.

To change the model by hand, edit the .blend and run only the last two.
Everything here is given as (forward, side, up) in metres; `side` parts are mirrored. Three objects:
PlasmaMount (the square plate, stays put), PlasmaBase (turntable and arms, turns) and PlasmaTurret (the gun, tilts on its hinge).
"""
import math, os, sys
TANKS = "plasma5" in sys.argv                                               # the tier 5 one
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

HINGE = (-0.10, 0.375)  # forward of the cell's middle, above its floor
AXIS = 0.205            # the barrel's axis above the hinge
SHELL_R = 0.200

# ================================================================ the gun
part_kit.lift = AXIS
# ---- Barrel: coils glowing inside a cage with eight windows.
cage = lathe([(.375, .118), (.375, .156), (.790, .156), (.790, .118)], 48, "FRAME", closed=True)
def openings():
    for a in (45, 135, 225, 315):
        for f0, f1 in ((.432, .580), (.612, .760)):
            window(a, f0, f1, .072, .09, .2, .016)
def rims():
    for a in (45, 135, 225, 315):
        for f0, f1 in ((.424, .588), (.604, .768)):
            window(a, f0, f1, .081, .139, .2, .020)
cut(cage, rims)
cut(cage, openings)
soften(cage, 30)
lathe([(.385, .060), (.390, .091), (.780, .091), (.785, .060)], 32, "TRIM")
for i in range(16):                                                      # the coils
    f = .4015 + i * .0236
    lathe([(f, .088), (f + .0015, .1035), (f + .0055, .1105), (f + .0100, .1105), (f + .0140, .1035), (f + .0155, .088)], 32, "GLOW")
for a, wide in ((0, .040), (90, .030), (180, .040), (270, .030)):        # rails
    claw(a, [(.385, .145, .168, wide + .006, wide), (.400, .145, .180, wide + .006, wide - .004), (.770, .145, .180, wide + .006, wide - .004), (.800, .145, .170, wide + .006, wide)], "FRAME", .003)
    if wide == .030:                                                     # with two slim lights each
        for f in (.442, .612):
            window(a, f - .010, f + .148, .0175, .170, .1835, .006, "TRIM")
            window(a, f, f + .138, .009, .170, .1850, .004, "GLOW")
    else:
        claw(a, [(.43, .175, .1865, .018, .012), (.74, .175, .1865, .018, .012)], "STEEL", .002)
for f in (.418, .596, .778):                                             # hoops
    lathe([(f - .010, .150), (f - .008, .163), (f + .008, .163), (f + .010, .150)], 48, "FRAME")
for a in (0, 90, 180, 270):
    for f in (.596,):
        claw(a, [(f - .016, .160, .187, .036, .030), (f + .016, .160, .187, .036, .030)], "FRAME", .003)

# ---- Muzzle: a pale rounded cap, held on by four clamps.
lathe([(.790, .110), (.790, .158), (.798, .170), (.812, .176), (.862, .176), (.866, .172), (.872, .172), (.876, .176), (.915, .176), (.945, .168), (.968, .153), (.982, .134), (.986, .122), (.980, .112), (.955, .106)], 48, "HULL")
lathe([(.958, .112), (.958, .104), (.930, .098), (.880, .094)], 32, "FRAME")
lathe([(.884, .096), (.884, .084), (.874, .080)], 32, "GLOW")
lathe([(.874, .081), (.850, .070), (.850, .058), (.862, .052), (.862, .040)], 32, "STEEL")
lathe([(.858, .042), (.866, .030), (.870, 0)], 24, "GLOW")
lathe([(.9365, .0985), (.9365, .0935), (.9285, .0930), (.9285, .0985)], 32, "GLOW", closed=True)
for i in range(8):
    claw(i * 45 + 22.5, [(.876, .058, .100, .006, .008), (.925, .080, .102, .006, .008)], "FRAME", .0015)
for a in (0, 90, 180, 270):
    claw(a, [(.835, .168, .186, .026, .020), (.850, .168, .194, .026, .022), (.925, .165, .192, .026, .022), (.968, .140, .176, .024, .020)], "FRAME", .003)
    claw(a, [(.935, .112, .186, .022, .022), (.992, .104, .160, .018, .018), (1.000, .108, .148, .015, .015)], "FRAME", .003)
    claw(a, [(.980, .121, .141, .0065, .0065), (1.0035, .121, .141, .0065, .0065)], "GLOW", 0)
    claw(a, [(.862, .18, .1965, .010, .008), (.900, .18, .1965, .010, .008)], "STEEL", .0015)

# ---- Collar between the barrel and the body: dark, with teeth.
lathe([(.300, .120), (.300, .172), (.385, .172), (.392, .164), (.392, .120)], 48, "TRIM")
for i in range(36):
    claw(i * 10, [(.340, .165, .181, .0095, .0075), (.383, .165, .179, .0095, .0075)], "STEEL", 0)

# ---- Body: a smooth drum in front ...
lathe([(.338, .160), (.338, .186), (.334, .192), (.318, SHELL_R), (.140, SHELL_R), (.136, .1965), (.132, .1965), (.128, SHELL_R), (-.10, SHELL_R), (-.13, .188), (-.13, .12)], 64, "SHELL")
# ... and an angular back half grown out of it.
def eight(f, half, cut_, lower=0.0):
    return [(f, a * x * half, b * y * half - lower) for a in (-1, 1) for b in (-1, 1) for x, y in ((1, 1 - cut_), (1 - cut_, 1))]
hull(eight(.060, .186, .50) + eight(-.02, .212, .52) + eight(-.18, .208, .50) + eight(-.29, .160, .50), "HULL", .005)
hull(eight(-.27, .152, .45) + eight(-.365, .130, .45), "FRAME", .004)

# ---- The four flared vents.
vane = [(.085, .180, .203, .060, .046), (.020, .180, .232, .084, .058), (-.150, .170, .250, .090, .062), (-.250, .170, .262, .078, .054), (-.440, .262, .318, .052, .040), (-.475, .285, .328, .046, .036)]
for a in (48, -48, 132, -132):
    claw(a, vane, "HULL", .005)
    claw(a, [(-.425, .250, .322, .056, .044), (-.440, .254, .330, .056, .044), (-.492, .290, .342, .048, .036), (-.500, .298, .336, .042, .030)], "FRAME", .004)
    claw(a, [(-.455, .300, .3385, .026, .020), (-.485, .312, .3445, .022, .016)], "STEEL", .002)
    # a grille let into its outer face
    claw(a, [(.006, .2, top(vane, .006) + .004, .046, .042), (-.010, .2, top(vane, -.010) + .010, .052, .048), (-.160, .2, top(vane, -.160) + .010, .054, .050), (-.178, .2, top(vane, -.178) + .004, .048, .044)], "FRAME", .003)
    claw(a, [(-.018, .2, top(vane, -.018) + .0115, .038, .038), (-.150, .2, top(vane, -.150) + .0115, .040, .040)], "TRIM", 0)
    for i in range(7):
        f = -.028 - i * .0185
        r = top(vane, f)
        claw(a, [(f, .2, r + .0165, .038, .037), (f - .0085, .2, r + .0135, .038, .037)], "STEEL", 0)
    claw(a, [(-.205, .22, top(vane, -.205) + .006, .030, .022), (-.320, .24, top(vane, -.320) + .007, .024, .018)], "HULL", .003)

# ---- Amber vents: one in each side and one on top.
for a, r in ((0, .212),) if TANKS else ((90, .212), (-90, .212), (0, .212)):
    claw(a, [(.012, r - .03, r + .010, .058, .050), (.004, r - .03, r + .022, .058, .046), (-.150, r - .03, r + .022, .058, .046), (-.160, r - .03, r + .010, .058, .050)], "FRAME", .004)
    window(a, -.138, -.010, .038, r, r + .0235, .008, "TRIM")
    for i in range(6):
        claw(a, [(-.0235 - i * .0195, r, r + .0265, .031, .030), (-.0335 - i * .0195, r, r + .0265, .031, .030)], "AMBER", 0)
    for w in (-1, 1):                                                    # a bar over the lights
        claw(a, [(-.012, r, r + .029, .0035, .0035), (-.136, r, r + .029, .0035, .0035)], "FRAME", 0)
        break
for k in () if TANKS else (90, -90):                                     # the latch in front of the side one
    claw(k, [(.085, .185, .212, .030, .024), (.078, .185, .222, .030, .022), (.030, .185, .224, .030, .022), (.004, .185, .226, .026, .020)], "FRAME", .003)
    claw(k, [(.070, .2, .2265, .012, .010), (.028, .2, .2285, .012, .010)], "STEEL", .002)
if TANKS:                                                                # a glowing cell strapped to each side, with a hose into the drum
    OUT, RADIUS = .272, .054                                             # how far out its middle is, and its radius
    for k in (1, -1):
        def spin(profile, mat, n=24):
            lathe(profile, n, mat, place=lambda a, x, y: (a, k * OUT + x, y))
        spin([(.128, 0), (.128, .022), (.120, .032), (.100, .046), (.094, RADIUS + .003), (.050, RADIUS + .003), (.046, RADIUS - .006)], "FRAME")
        spin([(.050, RADIUS - .004), (.046, RADIUS), (-.004, RADIUS), (-.008, RADIUS - .014)], "HULL")
        spin([(-.004, RADIUS - .014), (-.134, RADIUS - .014)], "TRIM")
        for i in range(6):                                               # coils like the barrel's, behind bars
            f = -.012 - i * .020
            spin([(f, RADIUS - .015), (f - .002, RADIUS - .008), (f - .0125, RADIUS - .008), (f - .0145, RADIUS - .015)], "GLOW")
        for i in range(6):
            a = math.radians(i * 60 + 30)
            s, c = math.sin(a), math.cos(a)
            hull([(f, k * OUT + s * r + c * w, c * r - s * w) for f in (.000, -.138) for r in (RADIUS - .012, RADIUS + .002) for w in (-.0065, .0065)], "FRAME", .0015)
        spin([(-.130, RADIUS - .014), (-.134, RADIUS), (-.184, RADIUS), (-.188, RADIUS - .004)], "HULL")
        spin([(-.184, RADIUS - .006), (-.188, RADIUS + .003), (-.228, RADIUS + .003), (-.236, .046), (-.252, .032), (-.258, .020), (-.258, 0)], "FRAME")
        for f in (.022, -.160):                                          # straps
            spin([(f + .011, RADIUS - .002), (f + .009, RADIUS + .007), (f - .009, RADIUS + .007), (f - .011, RADIUS - .002)], "FRAME")
            hull([(f + d, k * s, u) for d in (-.013, .013) for s, u in ((.19, -.046), (.19, .046), (OUT - .010, -.034), (OUT - .010, .034))], "FRAME", .003)
            stud((f, k * (OUT + RADIUS + .006), 0), (0, k, 0), .0075, .005)
        tube(curve([(.124, k * OUT, 0), (.160, k * OUT, 0), (.192, k * (OUT - .016), 0), (.206, k * .225, 0), (.208, k * .190, 0)], 5), .0125, 10, "RUBBER")
        claw(90 * k, [(.232, .19, .208, .026, .022), (.184, .19, .208, .026, .022)], "FRAME", .003)
# The ribbed plate along the top of the drum.
claw(0, [(.255, .185, .2035, .062, .054), (.245, .185, .216, .062, .052), (.040, .185, .226, .066, .054), (.030, .185, .212, .068, .060)], "FRAME", .004)
for i in range(7):
    f = .228 - i * .026
    claw(0, [(f, .2, .2225 + i * .0012, .042, .040), (f - .013, .2, .2225 + i * .0012, .042, .040)], "STEEL", .002)
claw(180, [(.260, .17, .212, .060, .050), (.10, .17, .214, .060, .050)], "FRAME", .004)

# ---- Exhaust: short, tucked in between the vents.
lathe([(-.350, .10), (-.350, .122), (-.362, .128), (-.395, .128), (-.404, .120), (-.404, .098), (-.380, .092)], 32, "FRAME")
lathe([(-.382, .094), (-.382, .084), (-.376, .080)], 32, "STEEL")
lathe([(-.376, .082), (-.388, .060), (-.394, 0)], 32, "GLOW")
for i in range(6):
    claw(i * 60, [(-.372, .030, .096, .0045, .0045), (-.400, .030, .100, .0035, .0035)], "FRAME", 0)
lathe([(-.380, .034), (-.402, .030), (-.404, 0)], 16, "FRAME")

# ---- The hinge's lugs under the body, and hoses.
hull([(f, k * s, u) for k in (-1, 1) for f, s, u in ((.085, .112, -.150), (-.110, .112, -.150), (.050, .138, -.155), (-.070, .138, -.155), (.046, .138, -AXIS - .020), (-.046, .138, -AXIS - .020), (.026, .138, -AXIS - .046), (-.026, .138, -AXIS - .046))], "FRAME", .005)
rod((0, -.205, -AXIS), (0, .205, -AXIS), .022, 16, "STEEL")
for k in (1, -1):
    for i in range(3):
        f = .245 - i * .034
        lathe([(0, .0145), (.012, .0145), (.014, .011), (.014, 0)], 10, "STEEL", place=lambda a, x, y: (f + x, k * (.094 + y * .9 + a * .3), -.172 - a - y * .45))
        tube(curve([(f, k * .097, -.168), (f - .003, k * .104, -.205), (f - .030, k * .108, -.236 + i * .006), (.085 - i * .012, k * .104, -.232 + i * .012), (.035 - i * .01, k * .100, -.195)], 4), .0085, 8, "RUBBER")
    tube(curve([(-.215, k * .125, -.155), (-.222, k * .135, -.205), (-.170, k * .140, -.245), (-.095, k * .132, -.235), (-.040, k * .120, -.205)], 4), .0105, 8, "RUBBER")
finish("Plasma5Turret" if TANKS else "PlasmaTurret", at((HINGE[0], 0, HINGE[1])) - Vector((0, 0, AXIS)))
if TANKS:
    save("plasma5.blend")
    sys.exit()

# ================================================================ turntable and arms
part_kit.lift = 0.0
LOW = (.075, .185)                                                       # the lower pivot
post(0, 0, [(.088, 0), (.088, .172), (.108, .172), (.114, .166), (.114, 0)], 48, "FRAME")
post(0, 0, [(.112, .100), (.120, .098), (.120, 0)], 32, "TRIM")
for i in range(12):
    a = (i + .5) * math.tau / 12
    post(math.cos(a) * .155, math.sin(a) * .155, [(.112, .0075), (.119, .0075), (.121, .005), (.121, 0)], 6, "STEEL", smooth=False)
def round_(f, u, r, n=20):
    return [(f + r * math.cos(i * math.tau / n), u + r * math.sin(i * math.tau / n)) for i in range(n)]
for k in (1, -1):
    arm = [(f, u) for f, u in round_(HINGE[0], HINGE[1], .054) + round_(*LOW, .060)]
    hull([(f, k * s, u) for f, u in arm for s in (.148, .186)], "HULL", .005)
    foot = [(LOW[0] + .060, LOW[1]), (LOW[0] - .060, LOW[1]), (LOW[0] + .066, .112), (LOW[0] - .092, .112), (LOW[0] - .092, .132)]
    hull([(f, k * s, u) for f, u in foot for s in (.146, .184)], "HULL", .005)
    along = Vector((HINGE[0] - LOW[0], HINGE[1] - LOW[1])).normalized()  # a pocket in the middle of the arm
    over = Vector((-along.y, along.x))
    mid = (Vector(HINGE) + Vector(LOW)) / 2
    def slab(a, b, s0, s1, mat, bevel):
        hull([(mid.x + along.x * x + over.x * y, k * s, mid.y + along.y * x + over.y * y) for s in (s0, s1) for x, y in ((a, b - .010), (a - .010, b), (-a + .010, b), (-a, b - .010), (-a, -b + .010), (-a + .010, -b), (a - .010, -b), (a, -b + .010))], mat, bevel)
    slab(.046, .034, .170, .1895, "FRAME", .002)
    slab(.036, .024, .170, .1905, "HULL", .002)
for f, u, r in ((HINGE[0], HINGE[1], .046), (*LOW, .052)):               # pivots: stepped caps with bolts
    across(f, u, [(.180, r), (.196, r), (.200, r - .004), (.200, r - .012), (.195, r - .014), (.195, r - .022), (.206, r - .024), (.208, r - .027), (.208, 0)], 28, "FRAME")
    for i in range(8):
        a = (i + .5) * math.tau / 8
        bolt(f + math.cos(a) * (r - .008), .199, u + math.sin(a) * (r - .008), .0042, .0035)
    bolt(f, .207, u, .011, .006)
lathe([(-.150, .058), (-.130, .058), (-.128, .072), (-.108, .072), (-.104, .064), (-.060, .064), (-.056, .070), (.056, .070), (.060, .064), (.104, .064), (.108, .072), (.128, .072), (.130, .058), (.150, .058)], 36, "STEEL",
      place=lambda a, x, y: (LOW[0] + x, a, LOW[1] + .008 + y))          # the motor between the arms
for s in (-.094, -.080, .080, .094):
    lathe([(s - .004, .060), (s - .004, .068), (s + .004, .068), (s + .004, .060)], 36, "TRIM", place=lambda a, x, y: (LOW[0] + x, a, LOW[1] + .008 + y))
hull([(LOW[0] + f, s, LOW[1] + u) for s in (-.040, .040) for f, u in ((.052, .052), (.076, .036), (.082, -.004), (.066, -.030), (.030, .030))], "FRAME", .004)
hull([(LOW[0] + f, s, LOW[1] + u) for s in (-.022, .022) for f, u in ((.070, .046), (.080, .038), (.086, .004), (.074, .000))], "TRIM", .002)
hull([(f, s, u) for s in (-.142, .142) for f, u in ((-.040, .112), (-.105, .112), (-.095, .150), (-.055, .150))], "FRAME", .005)    # cross-beam
for k in (-.052, .052):                                                  # rams that lift the gun
    rod((-.070, k, .140), (-.080, k, .262), .020, 14, "FRAME")
    rod((-.079, k, .255), (-.092, k, .345), .012, 12, "STEEL")
    lathe([(-.016, .020), (-.014, .024), (.014, .024), (.016, .020)], 14, "STEEL", place=lambda a, x, y: (-.070 + x, k + a, .150 + y))
for k in (-.062, .062):
    rod((.142, k, .126), (.112, k, .176), .012, 10, "STEEL")
    hull([(f, k + s, u) for s in (-.020, .020) for f, u in ((.120, .112), (.158, .112), (.152, .134), (.126, .138))], "FRAME", .003)
finish("PlasmaBase", (0, 0, 0))

# ================================================================ the square plate
def square(half, corner, u):
    return [(a * x, b * y, u) for a in (-1, 1) for b in (-1, 1) for x, y in ((half, half - corner), (half - corner, half))]
hull(square(.246, .058, 0) + square(.246, .058, .016) + square(.238, .055, .024), "FRAME", .003)
post(0, 0, [(.020, .214), (.034, .212), (.078, .190), (.092, .186), (.096, .180), (.096, .120)], 48, "HULL")
for i in range(4):
    for d in (-28, -10, 10, 28):                                         # buttresses
        a = math.radians(i * 90 + d)
        reach = min(.232 / max(abs(math.cos(a)), abs(math.sin(a))), .262)
        c, n = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
        hull([(c.x * r + n.x * w * k, c.y * r + n.y * w * k, u) for k in (-1, 1) for r, u, w in ((.170, .022, .011), (reach, .022, .011), (reach, .034, .009), (.196, .090, .008), (.170, .092, .008))], "HULL", .0025)
    a = math.radians(i * 90)                                             # hazard stripes in the middle of each side
    c, n = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
    a = math.radians(i * 90 + 45)
    f, s = math.cos(a) * .266, math.sin(a) * .266
    post(f, s, [(.022, .027), (.030, .027), (.033, .024), (.033, 0)], 20, "STEEL")
    post(f, s, [(.030, .017), (.042, .017), (.045, .013), (.045, 0)], 6, "FRAME", .001, smooth=False)
    for d in (-1, 1):
        hull([(c.x * r + n.x * w * d, c.y * r + n.y * w * d, u) for u in (.018, .0262) for r, w in ((.2175, .046), (.2375, .046), (.2375, .110), (.2175, .110))], "HAZARD", 0)
finish("PlasmaMount", (0, 0, 0))

save("plasma.blend")
