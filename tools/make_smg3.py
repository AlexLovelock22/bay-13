"""Builds the tier 3 twin SMG (SG-03) from scratch -> art/smg3.blend. It's halfway between the SG-01 and the SG-12 in every direction, on a stand of its own.

    blender -b --python tools/make_smg3.py                        the model (REPLACES art/smg3.blend)
    python tools/smg3_markings.py                                 its lettering and panel lines
    blender -b art/smg3.blend --python tools/bake_part.py -- smg3   its textures -> parts/smg3_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb
    blender -b --python tools/slim_parts.py                       and parts/slim.glb

To change the model by hand, edit the .blend and run only the last three.
Everything here is given as (forward, side, up) in metres; `side` parts are mirrored. Three objects, as with the SG-01:
Smg3Mount (the square plate, stays put), Smg3Base (turntable and arms, turns) and Smg3Turret (the gun, tilts on its hinge).
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from mathutils import Matrix

HINGE = (-0.112, 0.392)  # forward of the cell's middle, above its floor. This and the muzzles are in build/tiers.gd too, and AXIS in FLAT in bake_part.py
AXIS = 0.158             # the barrels' height above the hinge
APART = 0.108            # each barrel from the middle
STAND = 1.52             # the stand is worked out in the SG-01's sizes, and then made this much bigger


def grille(face, length, width, bars, mat="STEEL", side=True, rim=.0045):
    """The kit's vent(), for something this small."""
    l, w = length / 2, width / 2
    on_face(face, -l, l, -w, w, -.012, rim, "FRAME", .002, .008, side)
    l, w = l - .007, w - .0065
    on_face(face, -l, l, -w, w, -.006, rim + .0008, "TRIM", 0, .004, side)
    step = l * 2 / bars
    for i in range(bars):
        a = -l + step * (i + .2)
        on_face(face, a, a + step * .6, -w + .0028, w - .0028, 0, rim + .0028, mat, 0, 0, side)


# ================================================================ the gun
part_kit.lift = AXIS
# ---- Barrels: a neck and a pierced muzzle brake.
def barrel(profile, n, mat, closed=False):
    for k in (1, -1):
        lathe(profile, n, mat, closed, place=lambda a, x, y: (a, k * APART + x, y))


def pierce(k):
    for i in range(8):
        a = (i + .5) * math.tau / 8
        for f in (.8275, .8555, .8835, .9115):
            rod((f, k * APART + math.sin(a) * .030, math.cos(a) * .030), (f, k * APART + math.sin(a) * .060, math.cos(a) * .060), .0083, 10, "STEEL")
for k in (1, -1):
    brake = lathe([(.803, .034), (.803, .0425), (.807, .0465), (.9375, .0465), (.942, .0435), (.942, .0345), (.938, .033)], 32, "STEEL", True, turn=.05, place=lambda a, x, y: (a, k * APART + x, y))
    cut(brake, lambda: pierce(k))                                        # turned a little, so no hole's edge lands on one of its corners
    soften(brake, 30)
barrel([(.790, .032), (.926, .032), (.926, 0)], 20, "TRIM")              # the dark inside it
barrel([(.745, .035), (.786, .035), (.789, .0405), (.797, .0405), (.800, .035), (.806, .035)], 28, "STEEL")
barrel([(.745, .037), (.745, .052), (.768, .052), (.773, .047), (.778, .047), (.782, .042), (.782, .03)], 28, "FRAME")

# ---- The long housings: an upper and a lower shell with lights in the slot between them, and a cap on the front of each.
UPPER = ((.050, .017), (.050, .083), (.057, .090), (.126, .090), (.168, .053), (.168, .017))
LOWER = ((.050, -.017), (.050, -.075), (.057, -.082), (.130, -.082), (.168, -.050), (.168, -.017))
def shell(rows, f0, f1, out=0.0, drop=0.0):
    """`out`: fatter by that all round. `drop`: how much less at the front."""
    hull([(f, s + (out if s > .1 else -out * .5), u + (out - (drop if f == f1 else 0)) * (1 if u > 0 else -1) * (abs(u) > .02)) for f in (f0, f1) for s, u in rows], "SHELL", .003, True)
hull([(f, s, u) for f in (.290, .742) for s, u in ((.060, -.072), (.060, .080), (.122, .080), (.1575, .049), (.1575, -.046), (.126, -.072))], "FRAME", .002, True)
shell(UPPER, .333, .674)
shell(UPPER, .683, .750, .003, .007)
shell(LOWER, .333, .632)
shell(LOWER, .641, .718, .002, .006)
hull([(f, s, u) for f in (.700, .759) for s, u in ((.062, -.064), (.062, .068), (.118, .068), (.150, .040), (.150, -.040), (.122, -.064))], "FRAME", .0022, True)   # the plate the barrel comes out of
for s, u in ((.072, .056), (.139, -.036), (.072, -.053), (.139, .033)):
    for k in (1, -1):
        stud((.759, k * s, u), (1, 0, 0), .0052, .003)
for s, r in ((.1575, 1), (.060, -1)):                                    # the slot: dark, with three lit cells behind and a strip in front, outside and in
    hull([(f, s + r * d, u * .0165) for f in (.342, .700) for d in (-.01, .0012) for u in (-1, 1)], "TRIM", 0, True)
    for f in (.358, .386, .414):
        hull([(f + a, s + r * d, u * .0125) for a in (0, .021) for d in (-.01, .0045) for u in (-1, 1)], "GLOW", 0, True)
    hull([(f, s + r * d, u * .0058) for f in (.566, .690) for d in (-.01, .0045) for u in (-1, 1)], "GLOW", 0, True)
for f in (.548,):                                                        # the strap holding the shells together, and a small one behind the lit cells
    hull([(f + a, s, u) for a in (-.0125, .0125) for s, u in ((.150, -.026), (.150, .026), (.1725, -.023), (.1725, .023))], "FRAME", .0025, True)
hull([(f, s, u) for f in (.446, .454) for s in (.150, .1645) for u in (-.0165, .0165)], "STEEL", .0012, True)
hull([(f, s, u) for f in (.655, .715) for s, u in ((.150, -.030), (.150, -.054), (.1745, -.033), (.1745, -.048))], "FRAME", .002, True)   # a lug on the lower one

# ---- Two armoured halves with a deep split between them.
def ring(f, top=0.0, out=0.0, low=0.0):
    return [(f, s, u) for s, u in ((.046, .106 + top), (.106 + out * .6, .106 + top), (.194 + out, .049 + top * .5), (.194 + out, -.052), (.150 + out, -.100 - low), (.046, -.100 - low))]
hull(ring(.322, -.008, -.016, -.008) + ring(.118, .004, .002) + ring(-.150, .004, .002) + ring(-.215, -.006, -.014, -.004), "SHELL", .0035, True)
hull([(f, s, u) for f in (.300, .336) for s, u in ((.054, -.080), (.054, .084), (.112, .084), (.166, .048), (.166, -.046), (.128, -.080))], "TRIM", .002, True)
hull([(f, s, u) for s in (-.049, .049) for f, u in ((.452, -.062), (.452, -.020), (.420, -.006), (.130, .046), (.095, .086), (-.215, .080), (-.215, -.098), (.300, -.090))], "FRAME", .003)
hull([(f, s, u) for s in (-.029, .029) for f, u in ((.445, -.046), (.445, -.022), (.464, -.026), (.464, -.042))], "TRIM", .0015)
for f in (.275, .188):                                                   # two lights in the bottom of it
    floor = face_at((f, 0, .6), (0, 0, -1))
    on_face(floor, -.031, .031, -.0165, .0165, -.007, .0018, "TRIM", 0, .004, False)
    on_face(floor, -.024, .024, -.0085, .0085, -.007, .0036, "GLOW", 0, .002, False)
hull([(f + a, s, u) for f in (.348,) for a in (-.011, .011) for s in (-.054, .054) for u in (-.03, .040)], "FRAME", .003)   # a bridge across it
hull([(f, s, u) for s in (-.055, .055) for f, u in ((.076, .092), (.066, .1155), (-.170, .1155), (-.206, .104), (-.206, .06), (.076, .06))], "HULL", .003)

# ---- On top: the ribbed cover, then the amber light.
hull([(f, s * w, u) for s in (-1, 1) for f, w, u in ((.112, .056, .104), (.099, .049, .137), (-.030, .049, .140), (-.040, .056, .104))], "FRAME", .003)
for i in range(8):
    f = .089 - i * .0145
    hull([(f + a, s, u) for a in (0, -.0082) for s in (-.039, .039) for u in (.132, .1425 + i * .00033)], "STEEL", .0011)
hull([(f, s * w, u) for s in (-1, 1) for f, w, u in ((-.046, .051, .104), (-.053, .045, .132), (-.142, .045, .130), (-.155, .051, .104))], "FRAME", .003)
grille(face_at((-.0975, 0, .6), (0, 0, -1)), .064, .060, 5, "AMBER", False, .0026)
hull([(f, s, u) for s in (-.026, .026) for f, u in ((-.155, .104), (-.162, .124), (-.186, .120), (-.198, .100))], "STEEL", .0025)

# ---- Side pods: amber light in front, the CAUTION plate, then two small lights. And a latch in front of them.
hull([(.132, .182, .042), (.132, .182, -.062), (.120, .228, .033), (.120, .228, -.053), (.030, .235, .033), (.030, .235, -.053), (.018, .182, .042), (.018, .182, -.062)], "FRAME", .004, True)
grille(face_at((.0755, .6, -.010), (0, -1, 0)), .068, .070, 5, "AMBER", rim=.003)
hull([(.025, .182, .037), (.025, .182, -.059), (.023, .227, .025), (.023, .227, -.047), (-.128, .227, .025), (-.128, .227, -.047), (-.132, .182, .037), (-.132, .182, -.059)], "SHELL", .003, True)
hull([(-.126, .178, .041), (-.126, .178, -.062), (-.131, .229, .030), (-.131, .229, -.052), (-.216, .218, .027), (-.216, .218, -.048), (-.232, .172, .037), (-.232, .172, -.058)], "FRAME", .004, True)
for f, bars, mat in ((-.1535, 3, "AMBER"), (-.1945, 2, "GLOW")):
    grille(face_at((f, .6, -.011), (0, -1, 0)), .037, .054, bars, mat, rim=.0022)
cap = face_at((-.052, .6, -.011), (0, -1, 0))
for x in (-.064, .064):
    for y in (-.027, .027):
        on_face(cap, x - .0036, x + .0036, y - .0036, y + .0036, -.002, .0024, "STEEL", 0, .0018)
latch = face_at((.226, .6, -.004), (0, -1, 0))
on_face(latch, -.031, .031, -.021, .021, -.008, .0085, "FRAME", .003, .006)
on_face(latch, -.019, .017, -.0095, .0095, 0, .0115, "STEEL", .0015, .0025)

# ---- The four fins: a thick root along each shoulder, with a grille in the upper ones, and a stubby blade.
def fin(k):
    hull([(-.020, .140, k * .062), (-.020, .178, k * .044), (-.045, .136, k * .092), (-.045, .190, k * .058), (-.165, .150, k * .106), (-.165, .198, k * .074), (-.222, .150, k * .070), (-.222, .180, k * .040)], "HULL", .003, True)
    hull([(-.135, .160, k * .084), (-.135, .190, k * .062), (-.215, .152, k * .078), (-.215, .182, k * .050), (-.232, .203, k * .150), (-.232, .222, k * .136), (-.282, .209, k * .163), (-.282, .227, k * .149), (-.270, .190, k * .118), (-.270, .209, k * .102)], "HULL", .0028, True)
fin(1)
grille(face_at((-.100, .170, .6), (0, 0, -1)), .092, .036, 8)
fin(-.92)

# ---- Exhaust: a dark drum with a bright core behind four blades.
hull([(f, a * s, u) for a in (-1, 1) for f, w in ((-.205, 1.12), (-.268, 1.0), (-.300, .90)) for s, u in ((.116 * w, .057 * w), (.116 * w, -.054 * w), (.072 * w, .097 * w), (.072 * w, -.088 * w))], "FRAME", .003)
z = lambda rows: [(-.368 + (f + .1725) * 1.55, r * 1.55) for f, r in rows]   # the SG-01's, bigger
lathe(z([(-.124, .030), (-.124, .0535), (-.150, .0535), (-.1535, .050), (-.1535, .0465), (-.165, .0445), (-.1685, .041), (-.1685, .0355), (-.160, .0335), (-.158, .030)]), 36, "FRAME")
lathe(z([(-.1535, .0458), (-.1575, .0475), (-.1605, .0475), (-.1625, .0445)]), 36, "STEEL")
lathe(z([(-.159, .034), (-.1635, .026), (-.166, 0)]), 28, "GLOW")
for i in range(4):
    claw(i * 90 + 45, [(-.3455, .0125, .0535, .0034, .0116), (-.3633, .014, .0558, .0025, .0096)], "FRAME", 0)
lathe(z([(-.160, .0105), (-.1705, .0095), (-.1725, .0075), (-.1725, 0)]), 16, "FRAME")

# ---- Underneath: the belly, which goes down between the arms to the hinge, and hoses.
hull([(f, s, u) for s in (-.066, .066) for f, u in ((.300, -.088), (.272, -.120), (.125, -.124), (.108, -.088))], "HULL", .003)
hull([(f, s, u) for s in (-.074, .074) for f, u in ((.100, -.090), (.088, -.128), (.036, -.178), (.018, -.188), (-.018, -.188), (-.036, -.178), (-.098, -.130), (-.180, -.120), (-.200, -.090))], "FRAME", .003)
hull([(f, s, u) for s in (-.142, .142) for f, u in ((.095, -.090), (.084, -.111), (-.168, -.111), (-.185, -.090))], "FRAME", .0025)
rod((0, -.110, -AXIS), (0, .110, -AXIS), .0165, 16, "STEEL")
for k in (1, -1):
    for i in range(2):
        f = .140 - i * .024
        rod((f, k * .055, -.116), (f, k * .055, -.132), .0092, 10, "STEEL")
        tube(curve([(f, k * .055, -.125), (f - .002, k * .055, -.164), (f - .034, k * .052, -.193 + i * .007), (.034 - i * .007, k * .048, -.184)], 4), .0060, 8, "RUBBER")
    tube(curve([(-.150, k * .056, -.114), (-.162, k * .058, -.166), (-.122, k * .060, -.204), (-.064, k * .058, -.200), (-.022, k * .054, -.174)], 5), .0074, 8, "RUBBER")
    tube(curve([(-.120, k * .038, -.114), (-.130, k * .040, -.154), (-.096, k * .042, -.182), (-.022, k * .040, -.174)], 5), .0060, 8, "RUBBER")
finish("Smg3Turret", at((HINGE[0], 0, HINGE[1])) - Vector((0, 0, AXIS)))

# ================================================================ turntable and arms, in the SG-01's sizes
part_kit.lift = 0.0
TOP, LOW = (HINGE[0] / STAND, HINGE[1] / STAND), (0.014, 0.115)          # the hinge, and the lower pivot
post(0, 0, [(.056, 0), (.056, .104), (.0655, .104), (.0685, .101), (.0685, 0)], 48, "FRAME")
for i in range(12):
    a = (i + .5) * math.tau / 12
    post(math.cos(a) * .094, math.sin(a) * .094, [(.068, .0042), (.0715, .0042), (.073, .003), (.073, 0)], 6, "STEEL", smooth=False)
def round_(f, u, r, n=20):
    return [(f + r * math.cos(i * math.tau / n), u + r * math.sin(i * math.tau / n)) for i in range(n)]
along = Vector((TOP[0] - LOW[0], TOP[1] - LOW[1]))
far = along.length
along.normalize()
over = Vector((-along.y, along.x))
def on_arm(x, y):                                                        # x: up the arm from the lower pivot
    return (LOW[0] + along.x * x + over.x * y, LOW[1] + along.y * x + over.y * y)
def window():                                                            # one long opening: the SG-01 has two, the SG-12 only a pocket
    hull([(*on_arm(x, y)[:1], s, on_arm(x, y)[1]) for x, y in round_(.049, 0, .0098, 12) + round_(far - .040, 0, .0082, 12) for s in (-.1, .1)], "HULL", 0)
for k in (1, -1):
    hull([(f, k * s, u) for f, u in round_(*TOP, .0240) + round_(*LOW, .0280) for s in (.0530, .0670)], "HULL", .002)
    cut(part_kit.pieces[-1], window)
    hull([(f, k * s, u) for f, u in ((LOW[0] + .024, LOW[1] + .013), (LOW[0] - .024, LOW[1] + .013), (LOW[0] + .014, LOW[1] + .0265), (LOW[0] - .014, LOW[1] + .0265), (.066, .080), (-.044, .080), (.066, .067), (-.044, .067))
          for s in (.0680, .0780)], "HULL", .002)                        # the triangular foot, outside the arm
    hull([(f, k * s, u) for f in (-.049, .071) for s, u in ((.050, .067), (.050, .0745), (.0825, .0745), (.0855, .072), (.0855, .067))], "HULL", .0015)
    for f in (-.033, .055):
        bolt(f, .0780, .0815, .0040, .0024)
for f, u, r, s in ((*TOP, .0195, .0670), (*LOW, .0220, .0780)):          # pivots: stepped caps
    across(f, u, [(s - .001, r), (s + .0045, r), (s + .006, r - .0015), (s + .006, r - .0045), (s + .004, r - .0055), (s + .004, r - .0078), (s + .008, r - .0088), (s + .009, r - .0100), (s + .009, 0)], 24, "FRAME")
lathe([(-.053, .017), (-.045, .017), (-.044, .0225), (-.034, .0225), (-.033, .0195), (-.017, .0195), (-.016, .0225), (.016, .0225), (.017, .0195), (.033, .0195), (.034, .0225), (.044, .0225), (.045, .017), (.053, .017)], 28, "STEEL",
      place=lambda a, x, y: (LOW[0] + x, a, LOW[1] + y))                 # the motor between the arms
for s in (-.025, .025):
    lathe([(s - .0035, .018), (s - .0035, .0215), (s + .0035, .0215), (s + .0035, .018)], 28, "TRIM", place=lambda a, x, y: (LOW[0] + x, a, LOW[1] + y))
hull([(f, s, u) for s in (-.032, .032) for f, u in ((-.022, .067), (.038, .067), (.026, .094), (-.008, .094))], "FRAME", .002)
for k in (1, -1):                                                        # the ram's cradle in front, and two stops behind
    hull([(f, k * s, u) for s in (.0270, .0430) for f, u in ((.044, .067), (.048, .086), (.075, .0885), (.095, .078), (.097, .067))], "FRAME", .0018)
    hull([(f, k * s, u) for s in (.030, .055) for f, u in ((-.056, .067), (-.059, .082), (-.074, .082), (-.090, .073), (-.090, .067))], "FRAME", .0018)
    bolt(.075, .0430, .078, .0042, .0024)
rod((.069, -.030, .0795), (.069, .030, .0795), .0085, 14, "STEEL")
rod((.085, -.030, .0745), (.085, .030, .0745), .0055, 12, "STEEL")
finish("Smg3Base", (0, 0, 0))

# ================================================================ the square plate, in the SG-01's sizes
def square(half, corner, u):
    return [(a * x, b * y, u) for a in (-1, 1) for b in (-1, 1) for x, y in ((half, half - corner), (half - corner, half))]
hull(square(.160, .036, 0) + square(.160, .036, .0145) + square(.156, .035, .0185), "FRAME", .0018)
post(0, 0, [(.014, .135), (.024, .133), (.050, .1235), (.058, .1205), (.061, .1180), (.0615, .1105), (.058, .107), (.058, .08)], 48, "HULL")
for i in range(4):
    q = i * 90
    a = math.radians(q)
    c, n = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
    for d in (-33, -14, 14, 33):                                         # buttresses
        b = math.radians(q + d)
        e, m = Vector((math.cos(b), math.sin(b))), Vector((-math.sin(b), math.cos(b)))
        reach = min(.150 / max(abs(e.x), abs(e.y)), .172)
        hull([(e.x * r + m.x * w * j, e.y * r + m.y * w * j, u) for j in (-1, 1) for r, u, w in ((.110, .016, .0070), (reach, .016, .0070), (reach, .024, .0058), (.1255, .0585, .0050), (.110, .060, .0050))], "HULL", .0014)
    for j in (-1, 1):                                                    # hazard stripes in the middle of each side
        hull([(c.x * r + n.x * w, c.y * r + n.y * w, u) for u in (.015, .0196) for r, w in ((.1385, 0), (.1500, 0), (.1500, j * .0285), (.1385, j * .0285))], "HAZARD", 0)
    a = math.radians(q + 45)
    f, s = math.cos(a) * .172, math.sin(a) * .172
    post(f, s, [(.015, .0165), (.0215, .0165), (.0235, .0145), (.0235, 0)], 20, "FRAME")
    post(f, s, [(.021, .0105), (.0305, .0105), (.0325, .0085), (.0325, .005), (.029, .0045), (.029, 0)], 6, "STEEL", smooth=False)
finish("Smg3Mount", (0, 0, 0))

for name in ("Smg3Base", "Smg3Mount"):
    bpy.data.objects[name].data.transform(Matrix.Scale(STAND, 4))
save("smg3.blend")
