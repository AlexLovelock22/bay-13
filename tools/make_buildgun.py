"""Builds the build gun (BG-13), the tool in your hand while building -> art/buildgun.blend.

    blender -b --python tools/make_buildgun.py                      the model (REPLACES art/buildgun.blend)
    python tools/buildgun_markings.py                               its lettering and panel lines
    blender -b art/buildgun.blend --python tools/bake_part.py -- buildgun   its textures -> parts/buildgun_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb

It's modelled at the size of a weapon, so the kit's bevels and bolts suit it; build/build_gun.gd shrinks it.
The origin is on the emitter's axis. The claw is its own piece, with its origin on its pivot: the lower one is the same, upside down.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

CLAW = (.545, .150)    # its pivot: forward, up. build/build_gun.gd has this too, and the two below
PROJECTOR = (.270, .215)
SCREEN = ((-.108, .218), (-.212, .124))   # the display's top and bottom edge


def ring8(half, low, high, c):
    return [(a * s, u) for a in (-1, 1) for s, u in ((half, low + c), (half, high - c), (half - c, low), (half - c, high))]


def prism(f0, r0, f1, r1, mat, bevel=.005):
    hull([(f, s, u) for f, ring in ((f0, r0), (f1, r1)) for s, u in ring], mat, bevel)


def spun(a, b, profile, n, mat):
    """Spun round the line from a towards b. Profile: (along, radius)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    x = d.cross(Vector((0, 1, 0))).normalized()
    y = d.cross(x)
    return lathe(profile, n, mat, place=lambda t, p, q: tuple(a + d * t + x * p + y * q))


# ---------------------------------------------------------------- body: a deep front half and a slimmer back
big, small = ring8(.108, -.150, .162, .036), ring8(.096, -.098, .118, .030)
hull([(.404, s * .93, u * .95) for s, u in big] + [(.386, s, u) for s, u in big] + [(-.050, s, u) for s, u in big] + [(-.118, s, u) for s, u in small], "SHELL", .005)
hull([(f, s, u) for f in (-.100, -.372) for s, u in small] + [(-.392, s * .92, u * .92) for s, u in small], "SHELL", .005)
prism(-.384, ring8(.080, -.080, .095, .026), -.414, ring8(.074, -.072, .087, .024), "FRAME", .004)
for k in (1, -1):                                                        # the back's grille and its carrying loop
    box(-.418, 0, .006 + k * .030, (.012, .100, .016), "STEEL", .002)
box(-.418, 0, .006, (.012, .100, .016), "STEEL", .002)
# The lit slot along the side: amber at the front, a long cyan bar, then a grille of lights.
slot = face_at((.262, .6, -.004), (0, -1, 0))
on_face(slot, -.122, .122, -.034, .034, -.01, .005, "FRAME", .003, .014)
on_face(slot, -.112, .112, -.025, .025, -.01, .0062, "TRIM", 0, .010)
on_face(slot, .066, .080, -.018, .018, 0, .0085, "AMBER", 0, .002)
on_face(slot, .088, .100, -.018, .018, 0, .0085, "AMBER", 0, .002)
on_face(slot, -.098, .044, -.013, .013, 0, .0085, "GLOW", 0, .004)
for x in (-.055, .0):
    on_face(slot, x - .003, x + .003, -.017, .017, 0, .0105, "FRAME", 0, .001)
vent(face_at((.012, .6, .000), (0, -1, 0)), .118, .092, 4, "AMBER", rim=.006)
for f, u in ((.376, .104), (.376, -.092), (.066, -.092), (-.135, .070), (-.355, .066), (-.355, -.050), (-.135, -.050)):
    bolt(f, .107 if f > -.06 else .0955, u, .0085, .005)
hazard = face_at((.085, .098, .6), (0, 0, -1))                           # stripes on the top edge
on_face(hazard, -.095, .095, -.017, .017, -.004, .002, "HAZARD", .001, .004)
# Along the top: a rail from the projector back to the display.
hull([(f, s, u) for f in (.392, -.04) for s, u in ((-.040, .150), (.040, .150), (-.030, .176), (.030, .176))], "FRAME", .004)
for i in range(4):
    box(.130 - i * .030, 0, .178, (.014, .046, .006), "TRIM", .001)

# ---------------------------------------------------------------- the display, facing whoever holds it, and its buttons
(top_f, top_u), (low_f, low_u) = SCREEN
hull([(f, s, u) for f, u, w in ((.025, .150, .084), (-.012, top_u + .006, .072), (top_f, top_u + .004, .072), (low_f - .012, low_u - .006, .084), (low_f, .09, .084)) for s in (-w, w)], "HULL", .006)
facing = face_at(((top_f + low_f) / 2 - .3, 0, (top_u + low_u) / 2 + .3 * (top_f - low_f) / (top_u - low_u)), (top_u - low_u, 0, -(top_f - low_f)))
half = math.dist(*SCREEN) / 2
on_face(facing, -half - .001, half + .001, -.066, .066, -.01, .004, "FRAME", .003, .010, False)
on_face(facing, -half + .009, half - .009, -.057, .057, -.01, .0052, "TRIM", 0, .006, False)
for i, f in enumerate((-.262, -.305)):
    for k in (1, -1):
        box(f, k * .032, .122, (.030, .046, .014), "STEEL" if i else "FRAME", .003)
box(-.348, 0, .121, (.020, .110, .010), "TRIM", .002)

# ---------------------------------------------------------------- emitter: a lit core in a cage
lathe([(.380, .05), (.380, .122), (.416, .122), (.424, .114), (.424, .05)], 32, "FRAME")
lathe([(.415, .078), (.672, .078)], 32, "GLOW")
for f0, f1, r in ((.428, .450, .104), (.508, .528, .104), (.586, .606, .104), (.656, .684, .108)):
    lathe([(f0, .070), (f0, r - .005), (f0 + .005, r), (f1 - .005, r), (f1, r - .005), (f1, .070)], 32, "FRAME")
for i in range(8):
    a = i * 45 + 22.5
    sn, cs = math.sin(math.radians(a)), math.cos(math.radians(a))
    hull([(f, sn * r + cs * w, cs * r - sn * w) for f in (.440, .670) for r in (.070, .0985) for w in (-.0155, .0155)], "FRAME", .003)
for i in range(8):                                                       # fins between the outer rings
    a = i * 45
    sn, cs = math.sin(math.radians(a)), math.cos(math.radians(a))
    hull([(f, sn * r + cs * w, cs * r - sn * w) for f in (.532, .582) for r in (.074, .088) for w in (-.006, .006)], "STEEL", .001)
lathe([(.680, .060), (.680, .100), (.700, .096), (.706, .088), (.706, .074), (.692, .068)], 32, "STEEL")
lathe([(.690, .070), (.696, .066), (.696, .048), (.688, .044)], 32, "TRIM")
lathe([(.688, .046), (.694, .036), (.698, .018), (.699, 0)], 28, "GLOW")
# What the claws hang from.
for k in (1, -1):
    hull([(f, s, k * u) for f, u, w in ((.385, .104, .046), (.385, .158, .046), (.500, .158, .040), (.515, .108, .040)) for s in (-w, w)], "FRAME", .005)
    hull([(f, s * q, k * u) for s in (.030, .046) for q in (1,) for f, u in ((.470, .112), (.470, .172), (.560, .184), (.585, .150), (.560, .118))], "FRAME", .004, True)

# ---------------------------------------------------------------- projector: a dish in a cradle, with four lamps round it
pf, pu = PROJECTOR
post(pf, 0, [(.150, .088), (.172, .088), (.180, .080), (.180, 0)], 32, "FRAME")
hull([(pf + r * math.cos(a), r * math.sin(a), u) for i in range(8) for a in (math.radians(i * 45 + 22.5),) for r, u in ((.104, .176), (.104, .190), (.094, .200))], "SHELL", .003)
post(pf, 0, [(.196, .080), (.208, .078), (.212, .070), (.212, .060), (.202, .054), (.196, .054)], 32, "STEEL")
post(pf, 0, [(.2035, .056), (.2015, .040), (.2005, 0)], 32, "GLOW")
post(pf, 0, [(.2035, .0335), (.2060, .0330), (.2060, .0280), (.2030, .0275)], 28, "TRIM")
for i in range(4):
    a = math.radians(i * 90 + 45)
    c, s = math.cos(a), math.sin(a)
    hull([(pf + c * r - s * w, s * r + c * w, u) for r, u in ((.080, .178), (.080, .198), (.122, .176), (.122, .202), (.134, .186)) for w in (-.020, .020)], "SHELL", .003)
    a0, b0 = (pf + c * .112, s * .112, .192), (pf + c * .146, s * .146, .252)
    spun(a0, b0, [(0, .012), (0, .0195), (.016, .0195), (.018, .0165), (.024, .0165), (.026, .0195), (.060, .0195), (.066, .016), (.066, 0)], 16, "STEEL")
    spun(a0, b0, [(.0655, .0130), (.0685, .0115), (.0690, 0)], 14, "GLOW")

# ---------------------------------------------------------------- underneath: frame, trigger, grip, canister
hull([(f, s, u) for f, u0, u1 in ((.215, -.205, -.13), (-.235, -.190, -.09)) for u in (u0, u1) for s in (-.066, .066)], "FRAME", .006)
lever = face_at((-.100, .6, -.165), (0, -1, 0))                          # the safety catch
on_face(lever, -.038, .038, -.013, .013, -.004, .006, "STEEL", .002, .010)
bolt(-.075, .072, -.165, .014, .008)
on_face(face_at((.010, .6, -.165), (0, -1, 0)), -.026, .026, -.015, .015, -.004, .003, "TRIM", .001, .003)
hull([(f, s, u) for s in (-.050, .050) for f, u in ((.345, -.135), (.205, -.135), (.225, -.235), (.260, -.262), (.300, -.258), (.330, -.215))], "SHELL", .006)
across(.275, -.205, [(.045, .036), (.058, .036), (.061, .032), (.061, .018), (.056, .016), (.056, 0)], 24, "FRAME")
across(.275, -.205, [(.054, .011), (.062, .011), (.062, 0)], 6, "STEEL")
hull([(f, s, u) for s in (-.030, .030) for f, u in ((.262, -.240), (.312, -.228), (.138, -.600), (.085, -.600))], "SHELL", .006)    # the strut
hull([(f, s, u) for s in (-.033, .033) for f, u in ((.200, -.400), (.246, -.385), (.226, -.430), (.180, -.444))], "FRAME", .003)
hull([(f, s, u) for s in (-.036, .036) for f, u in ((.142, -.585), (.076, -.585), (.030, -.640), (.048, -.668), (.104, -.664), (.140, -.630))], "SHELL", .005)
bolt(.100, .036, -.628, .013, .007)
hull([(f, s, u) for s in (-.030, .030) for f, u in ((.050, -.628), (.050, -.662), (-.12, -.672), (-.12, -.632))], "FRAME", .004)
# The grip leans back, with finger ribs in front and behind.
gripped = [(-.004, -.185), (-.176, -.185), (-.196, -.300), (-.236, -.440), (-.302, -.610), (-.106, -.622), (-.076, -.460), (-.046, -.330)]
hull([(f, s, u) for f, u in gripped for s in (-.034, .034)] + [(f * .84 - .022, s, u) for f, u in gripped for s in (-.048, .048)], "TRIM", .008)
for i in range(9):
    t = i / 8
    front, back, u = -.046 - .062 * t ** 1.1, -.206 - .080 * t, -.335 - .250 * t
    hull([(f, s, u + d - (front - f) * .10) for f, s in ((front - .020, .036), (front - .058, .053), (back + .058, .053), (back + .018, .036)) for d in (-.0085, .0085)], "RUBBER", .004, True)
    hull([(back + a, s, u - .012 + d) for a in (-.010, .03) for s in (-.026, .026) for d in (-.0095, .0095)], "RUBBER", .004)
hull([(f, s, u) for f, u, w in ((-.088, -.598, .056), (-.318, -.584, .056), (-.340, -.640, .056), (-.318, -.680, .050), (-.112, -.692, .050), (-.084, -.650, .056)) for s in (-w, w)], "FRAME", .007)
bolt(-.128, .055, -.645, .012, .006)
bolt(-.292, .055, -.634, .012, .006)
tube(curve([(.205, 0, -.200), (.196, 0, -.262), (.164, 0, -.318), (.090, 0, -.338), (.010, 0, -.330), (-.040, 0, -.300)], 5), .0125, 10, "FRAME")
hull([(f, s, u) for s in (-.013, .013) for f, u in ((.092, -.200), (.060, -.200), (.050, -.255), (.064, -.302), (.080, -.300), (.072, -.255))], "STEEL", .004)
# The power cell sticks out below the back.
a, b = (-.215, 0, -.105), (-.470, 0, -.262)
spun(a, b, [(.0, .050), (.070, .050), (.074, .070), (.112, .070), (.118, .062)], 28, "FRAME")
spun(a, b, [(.116, .060), (.222, .060)], 28, "GLOW")
spun(a, b, [(.216, .062), (.222, .071), (.262, .071), (.272, .064), (.284, .064), (.292, .054), (.292, 0)], 28, "FRAME")
d = (Vector(b) - Vector(a)).normalized()
out = d.cross(Vector((0, 1, 0))).normalized()
for i in range(6):                                                       # its cage: a window on each side
    ang = math.radians(i * 60)
    way, along = out * math.cos(ang) + Vector((0, 1, 0)) * math.sin(ang), None
    side_ = d.cross(way)
    hull([tuple(Vector(a) + d * t + way * r + side_ * w) for t in (.108, .228) for r in (.054, .069) for w in (-.017, .017)], "FRAME", .003)
for t in (.152, .186):
    spun(a, b, [(t - .004, .055), (t - .004, .0645), (t + .004, .0645), (t + .004, .055)], 28, "TRIM")
tube(curve([(-.200, .052, -.150), (-.245, .066, -.205), (-.215, .060, -.245), (-.172, .040, -.235)], 5), .0095, 8, "RUBBER")
finish("BuildGun", (0, 0, 0))

# ---------------------------------------------------------------- a claw, from its pivot
across(0, 0, [(.0, .030), (.054, .030), (.058, .026), (.058, .013), (.054, .012), (.054, 0)], 20, "STEEL")
hull([(f, s, u) for f, u, w in ((-.028, -.016, .028), (-.034, .024, .028), (.020, .056, .032), (.078, .062, .036), (.118, .034, .036), (.098, .004, .034), (.026, -.026, .028)) for s in (-w, w)], "FRAME", .006)
hull([(f, s, u) for f, u, w in ((.070, .060, .040), (.094, .076, .036), (.262, .034, .030), (.318, -.004, .024), (.306, -.022, .024), (.240, -.004, .032), (.110, .012, .040)) for s in (-w, w)], "HULL", .006)
hull([(f, s, u) for f, u, w in ((.110, .020, .030), (.240, .002, .026), (.298, -.016, .020), (.288, -.034, .018), (.150, -.018, .026)) for s in (-w, w)], "FRAME", .004)
for i in range(3):                                                       # lit pads where it grips
    f, u = .176 + i * .034, -.0185 - i * .0040
    box(f, 0, u - .002, (.022, .036, .014), "GLOW", .002)
hull([(f, s, u) for f, u in ((.296, .004), (.336, -.020), (.330, -.046), (.302, -.040)) for s in (-.016, .016)], "STEEL", .003)
on_face(face_at((.175, 0, .6), (0, 0, -1)), -.050, .050, -.010, .010, -.004, .002, "TRIM", 0, .004, False)
bolt(.094, .039, .040, .009, .005)
finish("BuildClaw", at((CLAW[0], 0, CLAW[1])))
save("buildgun.blend")
