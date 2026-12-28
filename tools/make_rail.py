"""Builds the rail gun (RG-16) from scratch -> art/rail.blend. It stands on the plasma cannon's stand, so this is only the gun.

    blender -b --python tools/make_rail.py                      the model (REPLACES art/rail.blend)
    python tools/rail_markings.py                               its lettering and panel lines
    blender -b art/rail.blend --python tools/bake_part.py -- rail   its textures -> parts/rail_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb

To change the model by hand, edit the .blend and run only the last two.

With `-- rail5` it makes the tier 5 one instead, the RG-20: the same gun with a second row of capacitors over the first -> art/rail5.blend.
Tiers 2 and 3 are in make_rails.py.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

CELLS = "rail5" in sys.argv                                                # the tier 5 one

HINGE = (-0.10, 0.375)  # the stand's, as in make_plasma.py
AXIS = 0.205            # the barrel's height above the hinge
LONGER = .50            # how much longer the barrel is than it first was: a block. It has more of everything along it, so nothing's stretched
part_kit.lift = AXIS


def prism(f0, f1, ring, mat, bevel=.004, side=True, f0_low=None, f1_low=None):
    """A (side, up) outline run from f0 to f1. f0_low and f1_low: where it starts and ends at its lowest points instead."""
    low = min(u for _, u in ring)
    hull([(g if g is not None and u < low + .001 else f, s, u) for f, g in ((f0, f0_low), (f1, f1_low)) for s, u in ring], mat, bevel, side)


def ahead(profile):
    """What's at the muzzle, moved along with it."""
    return [(f + LONGER, r) for f, r in profile]


def octagon(half_s, half_u, corner):
    return [(a * s, b * u) for a in (-1, 1) for b in (-1, 1) for s, u in ((half_s, half_u - corner), (half_s - corner, half_u))]


# ---------------------------------------------------------------- barrel: four armoured rails with the lit core between them
for a in (1, -1):
    for b in (1, -1):
        hull([(f, a * s, b * u) for f in (.505, 1.5600 + LONGER) for s, u in ((.020, .092), (.068, .092), (.099, .061), (.099, .013), (.066, .013), (.020, .062))], "SHELL", .004)
        rail = part_kit.pieces[-1]
        cut(rail, lambda: hull([(f, a * s, u) for s in (.03, .13) for f, u in ((.800, -.016), (.800, .016), (.830, .035), (1.4100 + LONGER, .035), (1.4450 + LONGER, .016), (1.4450 + LONGER, -.016), (1.4100 + LONGER, -.035), (.830, -.035))], "TRIM", 0))
        hull([(f + LONGER, a * s, b * u) for f, d in ((1.5530, 0), (1.5810, .0), (1.5870, .006)) for s, u in ((.032, .086 - d), (.064, .086 - d), (.093 - d, .058), (.093 - d, .032), (.066, .032), (.032, .062))], "FRAME", .003)
lathe([(.815, .0125), (1.4350 + LONGER, .0125)], 12, "GLOW")                        # a thin hot line inside a coil cage
for i in range(47):
    f = .834 + i * .0236
    lathe([(f - .0045, .016), (f - .0045, .029), (f - .002, .033), (f + .002, .033), (f + .0045, .029), (f + .0045, .016)], 16, "GLOW" if i % 2 else "FRAME")
for k in (1, -1):                                                        # toothed bars along the window's edges
    hull([(f, s, k * u) for f in (.82, 1.4350 + LONGER) for s in (-.062, .062) for u in (.029, .060)], "FRAME", .003)
    for i in range(19):
        f = .868 + i * .0563
        box(f, 0, k * .029, (.020, .118, .009), "STEEL", .002)
lathe(ahead([(1.4300, .03), (1.4300, .052), (1.4550, .058), (1.5200, .058), (1.5270, .052), (1.5270, .03)]), 32, "FRAME")    # the muzzle
lathe(ahead([(1.5200, .038), (1.5200, .060), (1.5430, .060), (1.5470, .055), (1.5470, .046), (1.5330, .042), (1.5330, 0)]), 32, "STEEL")
lathe(ahead([(1.5340, .0455), (1.5415, .0445), (1.5415, .0360), (1.5340, .0350)]), 32, "GLOW")
lathe(ahead([(1.5340, .0350), (1.5395, .0340), (1.5395, .0270), (1.5340, .0250), (1.5340, 0)]), 32, "TRIM")
lathe(ahead([(1.5345, .0150), (1.5390, .0120), (1.5400, 0)]), 20, "GLOW")
for k in (1, -1):                                                        # brackets over and under it
    hull([(f + LONGER, s, k * u) for f, u in ((1.4350, .080), (1.4530, .114), (1.5390, .114), (1.5610, .080)) for s in (-.056, .056)], "FRAME", .005)
    hull([(f + LONGER, s, k * u) for f, u in ((1.4670, .10), (1.4710, .118), (1.5250, .118), (1.5290, .10)) for s in (-.030, .030)], "TRIM", .002)
hull([(f, s, u) for f in (.50, 1.4450 + LONGER) for s in (-.026, .026) for u in (.040, .066)], "TRIM", 0)   # the ribbed bar showing through the top slot
for i in range(36):
    f = .715 + i * .034
    hull([(f + a + s * .5, s, u) for a in (-.0055, .0055) for s in (-.0195, .0195) for u in (.06, .078)], "STEEL", .0015)
# Behind the window: collars, then a strap round everything.
lathe([(.690, .03), (.690, .060), (.712, .060), (.716, .052), (.742, .052), (.746, .058), (.764, .058), (.768, .050), (.786, .050), (.790, .056), (.806, .056), (.822, .044), (.822, .03)], 32, "FRAME")
for k in (1, -1):
    hull([(f, s, k * u) for f in (.728, .756) for s in (.060, .110) for u in (.006, .040)], "FRAME", .004, True)
    bolt(.742, .110, k * .024, .006, .004)
prism(.650, .682, octagon(.110, .103, .036), "FRAME", .004, False)
prism(.6555, .6765, octagon(.1125, .1055, .037), "TRIM", .002, False)
for k in (1, -1):
    bolt(.666, .1125, k * .052, .008, .005)

# ---------------------------------------------------------------- recoil spring and receiver
lathe([(.12, .046), (.655, .046)], 24, "TRIM")
for i in range(9):
    f = .488 + i * .0185
    lathe([(f - .0055, .046), (f - .004, .0665), (f + .004, .0665), (f + .0055, .046)], 28, "STEEL")
lathe([(.440, .046), (.440, .064), (.468, .064), (.474, .052), (.474, .046)], 28, "FRAME")
prism(.130, .445, [(.04, -.034), (.04, .034), (.098, .034), (.098, -.034)], "FRAME", .003)
# The upper and lower receiver. The lower one's front leg reaches down past the capacitors.
prism(.175, .530, [(.030, .102), (.086, .102), (.124, .066), (.124, .022), (.030, .022)], "SHELL", .004, f1_low=.498)
prism(.140, .172, [(.030, .106), (.092, .106), (.131, .068), (.131, .020), (.030, .020)], "HULL", .004)
hull([(f, s, u) for f, u in ((.140, -.022), (.500, -.022), (.540, -.048), (.540, -.088), (.140, -.088)) for s in (.030, .120)], "SHELL", .004, True)
hull([(f, s, u) for f, u in ((.500, -.060), (.548, -.052), (.560, -.085), (.545, -.140), (.520, -.146), (.494, -.100)) for s in (.052, .112)], "HULL", .004, True)
for f0, f1, half in ((.262, .366, .0068), (.392, .398, .019), (.406, .412, .019), (.420, .426, .019)):
    hull([(f, s, u * half) for f in (f0, f1) for s in (.09, .1015) for u in (-1, 1)], "GLOW", 0, True)
for f in (.252, .376):
    hull([(f + a, s, u) for a in (-.005, .005) for s in (.09, .106) for u in (-.018, .018)], "STEEL", .0015, True)
hull([(f, s, u) for f in (.130, .232) for s, u in ((.09, -.040), (.09, .016), (.140, .010), (.140, -.034))], "FRAME", .005, True)   # the coupling
hull([(f, s, u) for f in (.146, .196) for s in (.13, .1455) for u in (-.027, .003)], "TRIM", .002, True)
hull([(f, s, u) for f in (.205, .222) for s in (.13, .149) for u in (-.030, .006)], "STEEL", .003, True)

# ---------------------------------------------------------------- the capacitors: four a side, hanging outwards
DOWN = Vector((0, .58, -.815)).normalized()                              # the way they point
for f in (.212, .298, .384, .470):
    top = Vector((f, .082, -.062))
    for k in (1, -1):
        def place(a, x, y):
            p = top + DOWN * a + Vector((1, 0, 0)) * x + Vector((0, -DOWN.z, DOWN.y)) * y
            return (p.x, p.y * k, p.z)
        lathe([(0, .030), (.012, .036), (.030, .036), (.032, .0335), (.040, .0335), (.042, .036), (.108, .036), (.110, .0335), (.118, .0335), (.120, .036), (.128, .036), (.134, .031), (.134, .0235), (.130, .0225), (.130, 0)], 18, "FRAME", place=place)
        for a in (.0325, .1105):
            lathe([(a, .030), (a, .0352), (a + .007, .0352), (a + .007, .030)], 18, "GLOW", place=place)
        lathe([(.128, .0225), (.1325, .0222), (.1325, .0145), (.128, .014)], 18, "GLOW", place=place)
        lathe([(.128, .0135), (.1335, .0120), (.1335, 0)], 10, "STEEL", place=place)
hull([(f, s, u) for f in (.165, .515) for s, u in ((-.075, -.080), (.075, -.080), (-.050, -.118), (.050, -.118))], "FRAME", .005)

# Under the barrel: a brace from the receiver.
hull([(f, s, u) for s in (-.034, .034) for f, u in ((.500, -.080), (.840, -.080), (.800, -.128), (.600, -.138), (.500, -.118))], "FRAME", .005)
hull([(f, s, u) for s in (-.040, .040) for f, u in ((.625, -.096), (.690, -.096), (.680, -.124), (.635, -.126))], "TRIM", .003)
bolt(.760, .034, -.106, .009, .005)

# ---------------------------------------------------------------- chassis: a spine with a wide armoured shoulder each side
hull([(f, s, u) for f, w, hi in ((.135, .050, .118), (.030, .078, .158), (-.190, .078, .158), (-.275, .060, .128)) for s in (-w, w) for u in (hi, -.06)], "SHELL", .005)
rows = [(.135, ((.062, .104), (.104, .104), (.150, .062), (.150, -.066), (.118, -.098), (.062, -.098))),
        (.015, ((.084, .146), (.128, .142), (.206, .062), (.210, -.060), (.160, -.112), (.062, -.112))),
        (-.185, ((.084, .146), (.130, .142), (.208, .064), (.212, -.062), (.160, -.114), (.062, -.114))),
        (-.262, ((.070, .112), (.104, .110), (.152, .052), (.154, -.054), (.118, -.092), (.062, -.092)))]
hull([(f, s, u) for f, ring in rows for s, u in ring], "SHELL", .005, True)
prism(.118, .150, [(.05, -.090), (.05, .098), (.100, .098), (.143, .058), (.143, -.060), (.112, -.090)], "TRIM", .003)
hull([(f, s, u) for s in (-.080, .080) for f, u in ((.10, .100), (-.25, .100), (-.25, -.100), (.10, -.092))], "TRIM", 0)       # the dark between them
# The fins: two long ones swept up and out, two shorter ones below, each with a sunken panel.
hull([(.000, .118, .139), (.000, .192, .066), (.000, .110, .10), (.000, .180, .040), (-.200, .134, .160), (-.200, .222, .082), (-.200, .120, .11), (-.200, .200, .034),
      (-.492, .204, .214), (-.492, .262, .174), (-.492, .196, .186), (-.492, .250, .150)], "HULL", .005, True)
hull([(-.452, .194, .217), (-.452, .264, .168), (-.452, .184, .176), (-.452, .248, .134), (-.512, .208, .223), (-.512, .270, .181), (-.512, .200, .190), (-.512, .256, .153)], "FRAME", .004, True)
hull([(.030, .12, -.072), (.030, .204, -.066), (.030, .12, -.117), (.030, .180, -.108), (-.200, .13, -.080), (-.200, .216, -.078), (-.200, .13, -.126), (-.200, .200, -.122),
      (-.478, .192, -.150), (-.478, .254, -.158), (-.478, .192, -.178), (-.478, .246, -.186)], "HULL", .004, True)
hull([(-.440, .178, -.136), (-.440, .255, -.145), (-.440, .178, -.172), (-.440, .247, -.181), (-.498, .196, -.151), (-.498, .260, -.160), (-.498, .196, -.184), (-.498, .250, -.193)], "FRAME", .003, True)
front = face_at((-.065, .172, .6), (0, 0, -1))                           # a grille, then the panel
vent(front, .150, .064, 7)
back = face_at((-.265, .190, .6), (0, 0, -1))
on_face(back, -.056, .056, -.026, .026, -.01, .004, "FRAME", .002, .012)
on_face(back, -.044, .044, -.016, .016, -.01, .0052, "TRIM", 0, .008)
for f, half in ((-.095, .050), (-.225, .046)):                           # the same again underneath
    low = face_at((f, .172, -.6), (0, 0, 1))
    on_face(low, -half, half, -.020, .020, -.01, .004, "FRAME", .002, .012)
    on_face(low, -half + .010, half - .010, -.012, .012, -.01, .0052, "TRIM", 0, .008)

# ---------------------------------------------------------------- side boxes
hull([(f, s, u) for f in (-.012, -.190) for s, u in ((.18, .046), (.18, -.076), (.234, .040), (.246, .026), (.246, -.056), (.234, -.070))], "SHELL", .005, True)
for f0, f1 in ((.016, -.022), (-.180, -.212)):
    hull([(f, s, u) for f in (f0, f1) for s, u in ((.17, .052), (.17, -.082), (.238, .046), (.252, .029), (.252, -.059), (.238, -.076))], "FRAME", .005, True)
latch = face_at((.058, .6, -.014), (0, -1, 0))
on_face(latch, -.044, .036, -.026, .026, -.03, .014, "FRAME", .004, .008)
on_face(latch, -.026, .018, -.012, .012, 0, .018, "STEEL", .002, .003)
cap = face_at((-.101, .6, -.016), (0, -1, 0))
for x in (-.066, .066):
    for y in (-.030, .030):
        on_face(cap, x - .0055, x + .0055, y - .0055, y + .0055, -.002, .004, "STEEL", 0, .003)

# ---------------------------------------------------------------- on top: the sight's rail, the sight, and a lit vent behind it
hull([(f, s, u) for s in (-.032, .032) for f, u in ((.645, .085), (.612, .130), (.10, .136), (.02, .150), (.0, .10))], "FRAME", .005)
hull([(f, s, u) for s in (-.0195, .0195) for f, u in ((.6455, .098), (.6290, .1205), (.600, .1205), (.600, .098))], "GLOW", 0)
hull([(f, s, u) for s in (-.036, .036) for f, u in ((.600, .08), (.590, .137), (.560, .137), (.550, .08))], "STEEL", .003)
for f in (.140, .255):                                                   # clamps
    hull([(f + a * w, s, u) for a in (-1, 1) for w, u in ((.030, .120), (.030, .150), (.021, .172)) for s in (-.043, .043)], "FRAME", .005)
    across(f, .143, [(.040, .013), (.050, .013), (.052, .010), (.052, 0)], 14, "STEEL")
sight = .212                                                             # the sight's own axis
def tube8(sections, mat, bevel=.004):
    hull([(f, a * s, sight + b * u) for f, w, h, c in sections for a in (-1, 1) for b in (-1, 1) for s, u in ((w, h - c), (w - c, h))], mat, bevel)
tube8([(.060, .040, .040, .014), (.215, .040, .040, .014), (.250, .048, .045, .016), (.400, .048, .045, .016)], "SHELL")
hood = [(.392, .051, .049, .017), (.452, .055, .053, .018)]
hull([(f + b * (.016 if f > .42 else 0), a * s, sight + b * u) for f, w, h, c in hood for a in (-1, 1) for b in (-1, 1) for s, u in ((w, h - c), (w - c, h))], "FRAME", .004)
hood = part_kit.pieces[-1]
cut(hood, lambda: tube8([(.418, .040, .038, .012), (.50, .045, .043, .014)], "TRIM", 0))
lathe([(.418, .0385), (.424, .0385), (.424, .031), (.420, .030)], 28, "STEEL", place=lambda a, x, y: (a, x, sight + y))
lathe([(.419, .031), (.4245, .022), (.4265, .010), (.427, 0)], 28, "GLOW", place=lambda a, x, y: (a, x, sight + y))
lathe([(.072, .030), (.050, .030), (.046, .036), (.034, .036), (.030, .031), (.020, .031), (.016, .041), (-.016, .041), (-.020, .037), (-.020, .030), (-.008, .027), (-.008, 0)], 32, "FRAME", place=lambda a, x, y: (a, x, sight + y))
for i in range(16):                                                      # grip on the eyepiece
    a = i * math.tau / 16
    hull([(f, math.sin(a + d) * r, sight + math.cos(a + d) * r) for f in (-.011, .011) for d in (-.07, .07) for r in (.039, .0432)], "TRIM", 0)
across(.150, sight, [(.035, .030), (.050, .030), (.052, .027), (.056, .027), (.058, .024), (.058, .012), (.054, .010), (.054, 0)], 24, "FRAME")
post(.150, 0, [(sight + .035, .029), (sight + .043, .029), (sight + .046, .026), (sight + .060, .026), (sight + .063, .023), (sight + .063, 0)], 20, "FRAME")
side = face_at((.095, .6, sight), (0, -1, 0))
on_face(side, -.010, .010, -.012, .012, -.01, .003, "TRIM", 0, .003)
side = face_at((.222, .6, sight), (0, -1, 0))
on_face(side, -.024, .024, -.011, .011, -.01, .003, "TRIM", 0, .006)
vent(face_at((-.115, 0, .6), (0, 0, -1)), .150, .096, 6, "AMBER", False, rim=.010)
hull([(f, s, u) for s in (-.042, .042) for f, u in ((-.205, .120), (-.215, .163), (-.268, .146), (-.285, .100))], "FRAME", .005)
for s in (-.024, 0, .024):
    box(-.236, s, .158, (.046, .009, .012), "STEEL", .002)

# ---------------------------------------------------------------- rear: the power cell
prism(-.240, -.300, octagon(.092, .078, .026), "FRAME", .004, False)
prism(-.290, -.372, octagon(.108, .088, .030), "FRAME", .005, False)
prism(-.366, -.398, octagon(.100, .080, .028), "STEEL", .005, False)
for s in (1, -1):
    for i in range(3):
        box(-.262 - i * .012, s * .0925, 0, (.0065, .004, .046), "GLOW", 0)
vent(face_at((-.331, .6, 0), (0, -1, 0)), .058, .098, 4, "AMBER", rim=.004, across=True)
lathe([(-.390, .050), (-.390, .070), (-.412, .070), (-.418, .064), (-.418, .056), (-.404, .054), (-.404, .050)], 32, "FRAME")
lathe([(-.400, .055), (-.408, .044), (-.411, .020), (-.411, 0)], 32, "GLOW")
for i in range(4):
    claw(i * 90 + 45, [(-.396, .020, .062, .004, .004), (-.419, .020, .064, .003, .003)], "FRAME", 0)

# ---------------------------------------------------------------- the hinge's lugs, and hoses
hull([(f, k * s, u) for k in (-1, 1) for f, s, u in ((.085, .112, -.095), (-.110, .112, -.095), (.050, .138, -.112), (-.070, .138, -.112), (.046, .138, -AXIS - .020), (-.046, .138, -AXIS - .020), (.026, .138, -AXIS - .046), (-.026, .138, -AXIS - .046))], "FRAME", .005)
rod((0, -.205, -AXIS), (0, .205, -AXIS), .022, 16, "STEEL")
for k in (1, -1):
    tube(curve([(-.205, k * .120, -.105), (-.218, k * .130, -.170), (-.170, k * .138, -.222), (-.098, k * .132, -.232), (-.040, k * .120, -.205)], 4), .0115, 8, "RUBBER")
    tube(curve([(-.150, k * .100, -.105), (-.158, k * .108, -.150), (-.125, k * .112, -.185), (-.080, k * .112, -.190), (-.035, k * .110, -.170)], 4), .0085, 8, "RUBBER")
    tube(curve([(.180, k * .060, -.112), (.172, k * .066, -.165), (.130, k * .080, -.205), (.080, k * .095, -.212), (.030, k * .100, -.190)], 4), .0085, 8, "RUBBER")
if CELLS:                                                                # a second row of capacitors, over the first
    UP = Vector((0, .80, .60)).normalized()
    for f in (.215, .305, .395):
        top = Vector((f, .070, .046))
        for k in (1, -1):
            def place(a, x, y):
                p = top + UP * a + Vector((1, 0, 0)) * x + Vector((0, -UP.z, UP.y)) * y
                return (p.x, p.y * k, p.z)
            lathe([(0, .030), (.012, .036), (.030, .036), (.032, .0335), (.040, .0335), (.042, .036), (.108, .036), (.110, .0335), (.118, .0335), (.120, .036), (.128, .036), (.134, .031), (.134, .0235), (.130, .0225), (.130, 0)], 18, "FRAME", place=place)
            for a in (.0625, .1105):
                lathe([(a, .0355), (a, .0372), (a + .007, .0372), (a + .007, .0355)], 18, "GLOW", place=place)
            lathe([(.128, .0225), (.1325, .0222), (.1325, .0145), (.128, .014)], 18, "GLOW", place=place)
            lathe([(.128, .0135), (.1335, .0120), (.1335, 0)], 10, "STEEL", place=place)
    hull([(f, s, u) for f in (.172, .438) for s, u in ((.090, .098), (.118, .098), (.140, .070), (.140, .044), (.105, .044))], "FRAME", .004, True)
finish("Rail5Turret" if CELLS else "RailTurret", at((HINGE[0], 0, HINGE[1])) - Vector((0, 0, AXIS)))
save("rail5.blend" if CELLS else "rail.blend")
