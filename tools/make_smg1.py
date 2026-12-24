"""Builds the tier 1 twin SMG (SG-01) from scratch -> art/smg1.blend. It's much smaller than the SG-12, so it has a stand of its own.

    blender -b --python tools/make_smg1.py                        the model (REPLACES art/smg1.blend)
    python tools/smg1_markings.py                                 its lettering and panel lines
    blender -b art/smg1.blend --python tools/bake_part.py -- smg1   its textures -> parts/smg1_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb
    blender -b --python tools/slim_parts.py                       and parts/slim.glb

To change the model by hand, edit the .blend and run only the last three.
Everything here is given as (forward, side, up) in metres, before it's all made BIGGER; `side` parts are mirrored. Three objects, as with the plasma cannon:
Smg1Mount (the square plate, stays put), Smg1Base (turntable and arms, turns) and Smg1Turret (the gun, tilts on its hinge).
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from mathutils import Matrix

BIGGER = 1.5             # the concept art's size was too small next to a block. Its hinge and muzzles in build/tiers.gd, and FLAT and FINE in bake_part.py, go by this
HINGE = (-0.082, 0.272)  # forward of the cell's middle, above its floor
AXIS = 0.088             # the barrels' height above the hinge
APART = 0.058            # each barrel from the middle


def grille(face, length, width, bars, mat="STEEL", side=True, rim=.003):
    """The kit's vent(), for something this small."""
    l, w = length / 2, width / 2
    on_face(face, -l, l, -w, w, -.008, rim, "FRAME", .0012, .005, side)
    l, w = l - .0045, w - .0042
    on_face(face, -l, l, -w, w, -.004, rim + .0005, "TRIM", 0, .0025, side)
    step = l * 2 / bars
    for i in range(bars):
        a = -l + step * (i + .2)
        on_face(face, a, a + step * .6, -w + .0018, w - .0018, 0, rim + .0018, mat, 0, 0, side)


# ================================================================ the gun
part_kit.lift = AXIS
# ---- Barrels: a short neck and a fat, pierced muzzle brake.
def barrel(profile, n, mat, closed=False):
    for k in (1, -1):
        o = lathe(profile, n, mat, closed, place=lambda a, x, y: (a, k * APART + x, y))
    return o


def pierce(k):
    for i in range(8):
        a = (i + .5) * math.tau / 8
        for f in (.2925, .3115, .3305, .3495):
            rod((f, k * APART + math.sin(a) * .020, math.cos(a) * .020), (f, k * APART + math.sin(a) * .040, math.cos(a) * .040), .0056, 10, "STEEL")
for k in (1, -1):
    brake = lathe([(.274, .023), (.274, .0285), (.277, .0315), (.370, .0315), (.3735, .0295), (.3735, .0235), (.371, .0225)], 32, "STEEL", True, turn=.05, place=lambda a, x, y: (a, k * APART + x, y))
    cut(brake, lambda: pierce(k))                                        # turned a little, so no hole's edge lands on one of its corners
    soften(brake, 30)
barrel([(.268, .0215), (.362, .0215), (.362, 0)], 20, "TRIM")            # the dark inside it
barrel([(.215, .024), (.262, .024), (.264, .0275), (.269, .0275), (.271, .024), (.276, .024)], 28, "STEEL")
barrel([(.216, .025), (.216, .0345), (.229, .0345), (.232, .032), (.236, .032), (.2385, .0285), (.2385, .02)], 28, "FRAME")

# ---- Two armoured halves. The front of each is an upper and a lower jaw with a light between them.
def ring(f, top=0.0, out=0.0, low=0.0):
    return [(f, s, u) for s, u in ((.026, .068 + top), (.064 + out * .5, .068 + top), (.105 + out, .029 + top * .5), (.105 + out, -.032), (.081 + out, -.057 - low), (.026, -.057 - low))]
hull(ring(.158, -.002) + ring(.062, .005) + ring(-.100, .005) + ring(-.124, .000, -.004), "SHELL", .0022, True)
def jaw(f0, f1, up, top=0.0):
    rows = ((.026, .066), (.064, .066), (.105, .028), (.105, .009), (.026, .009)) if up else ((.026, -.019), (.105, -.019), (.105, -.032), (.081, -.057), (.026, -.057))
    hull([(f, s, u - (top if f == f1 and abs(u) > .03 else 0) * (1 if up else -1)) for f in (f0, f1) for s, u in rows], "SHELL", .0018, True)
for up in (True, False):
    jaw(.155, .1965, up)
    jaw(.1985, .2215, up, .0035)
hull([(f, s, u) for f in (.150, .2170) for s, u in ((.030, .061), (.062, .061), (.0995, .026), (.0995, -.030), (.078, -.053), (.030, -.053))], "FRAME", .0015, True)
hull([(f, s, u) for f in (.210, .2245) for s, u in ((.0315, .052), (.060, .052), (.092, .022), (.092, -.028), (.075, -.045), (.0315, -.045))], "FRAME", .0015, True)   # the plate the barrel comes out of
for s, u in ((.037, .045), (.086, -.026), (.037, -.039), (.0865, .019)):
    for k in (1, -1):
        stud((.2245, k * s, u), (1, 0, 0), .0034, .002)
slot = face_at((.180, .6, -.005), (0, -1, 0))
on_face(slot, -.021, .030, -.010, .010, -.002, .0022, "TRIM", 0, .002)
on_face(slot, -.014, .017, -.0052, .0052, 0, .0042, "GLOW", 0, .0015)

# ---- Between the halves: a dark floor with two lights, and a solid deck behind.
hull([(f, s, u) for s in (-.028, .028) for f, u in ((.186, -.046), (.186, .012), (.168, .030), (-.118, .040), (-.118, -.056), (.10, -.056))], "FRAME", .002)
hull([(f, s, u) for s in (-.017, .017) for f, u in ((.180, -.012), (.180, .006), (.194, .003), (.194, -.010))], "TRIM", .001)
for f in (.146, .106):
    floor = face_at((f, 0, .4), (0, 0, -1))
    on_face(floor, -.0165, .0165, -.0095, .0095, -.004, .0012, "TRIM", 0, .002, False)
    on_face(floor, -.0125, .0125, -.0048, .0048, -.004, .0026, "GLOW", 0, .001, False)
hull([(f, s, u) for s in (-.021, .021) for f, u in ((.070, .030), (.058, .060), (.030, .066), (.030, .030))], "FRAME", .0015)   # the amber vent peeps out from under the cover
grille(face_at((.0665, 0, .4), (0, 0, -1)), .020, .030, 2, "AMBER", False, .001)
hull([(f, s, u) for s in (-.034, .034) for f, u in ((.040, .060), (.034, .0745), (-.100, .0745), (-.120, .068), (-.120, .040), (.040, .040))], "HULL", .0018)

# ---- On top: the ribbed cover, then the amber light.
hull([(f, s * w, u) for s in (-1, 1) for f, w, u in ((.074, .036, .070), (.066, .031, .088), (-.007, .031, .0895), (-.013, .036, .070))], "FRAME", .002)
for i in range(7):
    f = .060 - i * .0091
    hull([(f + a, s, u) for a in (0, -.0052) for s in (-.0245, .0245) for u in (.086, .0912)], "STEEL", .0007)
hull([(f, s * w, u) for s in (-1, 1) for f, w, u in ((-.017, .033, .070), (-.021, .029, .0845), (-.076, .029, .0835), (-.083, .033, .070))], "FRAME", .002)
grille(face_at((-.0485, 0, .4), (0, 0, -1)), .039, .036, 5, "AMBER", False, .0016)

# ---- Side pods: amber light in front, the CAUTION plate, then two small lights.
hull([(.117, .098, .027), (.117, .098, -.040), (.111, .121, .021), (.111, .121, -.034), (.058, .125, .021), (.058, .125, -.034), (.051, .098, .027), (.051, .098, -.040)], "FRAME", .0025, True)
grille(face_at((.0845, .6, -.0065), (0, -1, 0)), .041, .043, 5, "AMBER", rim=.0018)
hull([(.055, .098, .024), (.055, .098, -.038), (.054, .1205, .016), (.054, .1205, -.030), (-.042, .1205, .016), (-.042, .1205, -.030), (-.044, .098, .024), (-.044, .098, -.038)], "SHELL", .0018, True)
hull([(-.040, .096, .027), (-.040, .096, -.040), (-.044, .1215, .020), (-.044, .1215, -.034), (-.098, .1175, .018), (-.098, .1175, -.032), (-.108, .096, .025), (-.108, .096, -.038)], "FRAME", .0025, True)
for f, bars, mat in ((-.0575, 3, "AMBER"), (-.0835, 2, "GLOW")):
    grille(face_at((f, .6, -.0065), (0, -1, 0)), .0235, .035, bars, mat, rim=.0014)
cap = face_at((.006, .6, -.007), (0, -1, 0))
for x in (-.042, .042):
    for y in (-.0175, .0175):
        on_face(cap, x - .0022, x + .0022, y - .0022, y + .0022, -.001, .0014, "STEEL", 0, .0011)

# ---- A grille in each half's shoulder, and the four stubby fins.
grille(face_at((-.030, .085, .4), (0, 0, -1)), .082, .025, 9)
def fin(k):
    hull([(-.066, .088, k * .040), (-.066, .101, k * .028), (-.119, .086, k * .044), (-.119, .100, k * .030), (-.106, .121, k * .084), (-.106, .128, k * .078), (-.126, .123, k * .088), (-.126, .1305, k * .082)], "HULL", .0018, True)
    hull([(-.058, .086, k * .038), (-.058, .1015, k * .025), (-.122, .080, k * .044), (-.122, .0995, k * .026), (-.080, .100, k * .054), (-.080, .110, k * .044), (-.121, .099, k * .058), (-.121, .110, k * .048)], "HULL", .0018, True)
fin(1)
fin(-1)

# ---- Exhaust: a dark drum with a bright core behind four blades.
hull([(f, a * s, u) for a in (-1, 1) for f, w in ((-.115, 1.0), (-.133, .90)) for s, u in ((.074 * w, .036 * w), (.074 * w, -.034 * w), (.046 * w, .062 * w), (.046 * w, -.056 * w))], "FRAME", .002)
lathe([(-.128, .030), (-.128, .0535), (-.150, .0535), (-.1535, .050), (-.1535, .0465), (-.165, .0445), (-.1685, .041), (-.1685, .0355), (-.160, .0335), (-.158, .030)], 36, "FRAME")
lathe([(-.1535, .0458), (-.1575, .0475), (-.1605, .0475), (-.1625, .0445)], 36, "STEEL")
lathe([(-.159, .034), (-.1635, .026), (-.166, 0)], 28, "GLOW")
for i in range(4):
    claw(i * 90 + 45, [(-.158, .008, .0345, .0022, .0075), (-.1695, .009, .036, .0016, .0062)], "FRAME", 0)
lathe([(-.160, .0105), (-.1705, .0095), (-.1725, .0075), (-.1725, 0)], 16, "FRAME")

# ---- Underneath: the belly, which goes down between the arms to the hinge, and hoses.
hull([(f, s, u) for s in (-.040, .040) for f, u in ((.152, -.050), (.135, -.0705), (.060, -.0705), (.052, -.050))], "HULL", .002)
hull([(f, s, u) for s in (-.040, .040) for f, u in ((.050, -.050), (.044, -.074), (.018, -.100), (.009, -.106), (-.009, -.106), (-.018, -.100), (-.052, -.074), (-.098, -.068), (-.108, -.050))], "FRAME", .002)
hull([(f, s, u) for s in (-.078, .078) for f, u in ((.048, -.050), (.042, -.0625), (-.092, -.0625), (-.100, -.050))], "FRAME", .0015)
rod((0, -.066, -AXIS), (0, .066, -AXIS), .010, 14, "STEEL")
for k in (1, -1):
    for i in range(2):
        f = .068 - i * .013
        rod((f, k * .033, -.066), (f, k * .033, -.075), .0052, 10, "STEEL")
        tube(curve([(f, k * .033, -.071), (f - .001, k * .033, -.092), (f - .018, k * .031, -.108 + i * .004), (.018 - i * .004, k * .029, -.104)], 4), .0034, 8, "RUBBER")
    tube(curve([(-.082, k * .030, -.064), (-.088, k * .031, -.092), (-.066, k * .032, -.114), (-.034, k * .031, -.112), (-.012, k * .029, -.098)], 5), .0042, 8, "RUBBER")
    tube(curve([(-.066, k * .020, -.064), (-.071, k * .021, -.086), (-.052, k * .022, -.101), (-.012, k * .021, -.098)], 5), .0034, 8, "RUBBER")
finish("Smg1Turret", at((HINGE[0], 0, HINGE[1])) - Vector((0, 0, AXIS)))

# ================================================================ turntable and arms
part_kit.lift = 0.0
LOW = (0.010, 0.117)                                                     # the lower pivot
post(0, 0, [(.056, 0), (.056, .101), (.0655, .101), (.0685, .098), (.0685, 0)], 48, "FRAME")
for i in range(10):
    a = (i + .5) * math.tau / 10
    post(math.cos(a) * .090, math.sin(a) * .090, [(.068, .0042), (.0715, .0042), (.073, .003), (.073, 0)], 6, "STEEL", smooth=False)
def round_(f, u, r, n=20):
    return [(f + r * math.cos(i * math.tau / n), u + r * math.sin(i * math.tau / n)) for i in range(n)]
along = Vector((HINGE[0] - LOW[0], HINGE[1] - LOW[1]))
far = along.length
along.normalize()
over = Vector((-along.y, along.x))
def on_arm(x, y):                                                        # x: up the arm from the lower pivot
    return (LOW[0] + along.x * x + over.x * y, LOW[1] + along.y * x + over.y * y)
def windows():                                                           # two slanted openings with a strut between them
    for shape in (((.043, -.0145), (.043, .0145), (.060, .0145), (.088, -.0130)), ((.078, .0135), (.106, -.0125), (.136, -.0115), (.136, .0115))):
        hull([(f, s, u) for f, u in (on_arm(x, y) for x, y in shape) for s in (-.08, .08)], "HULL", 0)
for k in (1, -1):
    hull([(f, k * s, u) for f, u in round_(*HINGE, .0235) + round_(*LOW, .0275) for s in (.0435, .0575)], "HULL", .002)
    cut(part_kit.pieces[-1], windows)
    hull([(f, k * s, u) for f, u in ((LOW[0] + .024, LOW[1] + .013), (LOW[0] - .024, LOW[1] + .013), (LOW[0] + .014, LOW[1] + .0265), (LOW[0] - .014, LOW[1] + .0265), (.062, .080), (-.048, .080), (.062, .067), (-.048, .067))
          for s in (.0585, .0695)], "HULL", .002)                        # the triangular foot, outside the arm
    hull([(f, k * s, u) for f in (-.054, .068) for s, u in ((.040, .067), (.040, .0745), (.074, .0745), (.077, .072), (.077, .067))], "HULL", .0015)
    for f in (-.037, .051):
        bolt(f, .0695, .0815, .0040, .0024)
for f, u, r, s in ((*HINGE, .0190, .0575), (*LOW, .0215, .0695)):        # pivots: stepped caps
    across(f, u, [(s - .001, r), (s + .0045, r), (s + .006, r - .0015), (s + .006, r - .0045), (s + .004, r - .0055), (s + .004, r - .0078), (s + .008, r - .0088), (s + .009, r - .0100), (s + .009, 0)], 24, "FRAME")
lathe([(-.043, .017), (-.036, .017), (-.035, .0225), (-.027, .0225), (-.026, .0195), (-.014, .0195), (-.013, .0225), (.013, .0225), (.014, .0195), (.026, .0195), (.027, .0225), (.035, .0225), (.036, .017), (.043, .017)], 28, "STEEL",
      place=lambda a, x, y: (LOW[0] + x, a, LOW[1] + y))                 # the motor between the arms
for s in (-.0205, .0205):
    lathe([(s - .003, .018), (s - .003, .0215), (s + .003, .0215), (s + .003, .018)], 28, "TRIM", place=lambda a, x, y: (LOW[0] + x, a, LOW[1] + y))
hull([(f, s, u) for s in (-.026, .026) for f, u in ((-.026, .067), (.034, .067), (.022, .096), (-.012, .096))], "FRAME", .002)
for k in (1, -1):                                                        # the ram's cradle in front, and two stops behind
    hull([(f, k * s, u) for s in (.0235, .0385) for f, u in ((.040, .067), (.044, .086), (.072, .0885), (.092, .078), (.094, .067))], "FRAME", .0018)
    hull([(f, k * s, u) for s in (.026, .050) for f, u in ((-.060, .067), (-.063, .082), (-.076, .082), (-.090, .073), (-.090, .067))], "FRAME", .0018)
    bolt(.072, .0385, .078, .0042, .0024)
rod((.066, -.026, .0795), (.066, .026, .0795), .0085, 14, "STEEL")
rod((.082, -.026, .0745), (.082, .026, .0745), .0055, 12, "STEEL")
finish("Smg1Base", (0, 0, 0))

# ================================================================ the square plate
def square(half, corner, u):
    return [(a * x, b * y, u) for a in (-1, 1) for b in (-1, 1) for x, y in ((half, half - corner), (half - corner, half))]
hull(square(.160, .036, 0) + square(.160, .036, .0145) + square(.156, .035, .0185), "FRAME", .0018)
post(0, 0, [(.014, .134), (.024, .132), (.050, .122), (.058, .1185), (.061, .1155), (.0615, .108), (.058, .104), (.058, .08)], 48, "HULL")
for i in range(4):
    q = i * 90
    a = math.radians(q)
    c, n = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
    for d in (-31, -13, 13, 31):                                         # buttresses
        b = math.radians(q + d)
        e, m = Vector((math.cos(b), math.sin(b))), Vector((-math.sin(b), math.cos(b)))
        reach = min(.150 / max(abs(e.x), abs(e.y)), .172)
        hull([(e.x * r + m.x * w * j, e.y * r + m.y * w * j, u) for j in (-1, 1) for r, u, w in ((.108, .016, .0062), (reach, .016, .0062), (reach, .023, .0052), (.1235, .0585, .0046), (.108, .060, .0046))], "HULL", .0014)
    for j in (-1, 1):                                                    # hazard stripes in the middle of each side
        hull([(c.x * r + n.x * w, c.y * r + n.y * w, u) for u in (.015, .0196) for r, w in ((.1375, 0), (.1495, 0), (.1495, j * .0265), (.1375, j * .0265))], "HAZARD", 0)
    a = math.radians(q + 45)
    f, s = math.cos(a) * .172, math.sin(a) * .172
    post(f, s, [(.015, .0165), (.0215, .0165), (.0235, .0145), (.0235, 0)], 20, "FRAME")
    post(f, s, [(.021, .0105), (.0305, .0105), (.0325, .0085), (.0325, .005), (.029, .0045), (.029, 0)], 6, "STEEL", smooth=False)
finish("Smg1Mount", (0, 0, 0))

for o in bpy.data.objects:
    o.data.transform(Matrix.Scale(BIGGER, 4))
    o.location *= BIGGER
save("smg1.blend")
