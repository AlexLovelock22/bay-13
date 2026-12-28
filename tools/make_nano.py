"""Builds the nano healers from scratch: NH-03, NH-04 and NH-05, tiers 3 to 5 -> art/nano3.blend, nano4.blend and nano.blend, which is tier 5's.
There are none below. For each tier:

    blender -b --python tools/make_nano.py -- 4                     the model (REPLACES art/nano4.blend)
    python tools/nano_markings.py                                   their lettering, panel lines and screens (does them all)
    blender -b art/nano4.blend --python tools/bake_part.py -- nano4 its textures -> parts/nano4_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb
    blender -b --python tools/slim_parts.py                         and parts/slim.glb

To change a model by hand, edit the .blend and run only the last three.

Tier 4's is tier 5's without its feeds, and a little smaller. Tier 3's is smaller again, with two vanes, a shorter barrel and two canisters for a tank.
There's only the gun here: tiers 4 and 5 stand on the plasma cannon's stand, and tier 3 on its SMG's (make_smg3.py). Two pieces: the body, with its
origin on the hinge, and the turbine at the back, with its origin in its middle (FAN, which build/models.gd and make_parts.py have too). Forward and up
are from the beam's axis, in the NH-05's sizes, and then made SIZE times that.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from mathutils import Matrix

TIER = int(sys.argv[sys.argv.index("--") + 1])
SIZE = {3: .85, 4: .94, 5: 1.0}[TIER]
SHORTER = .132 if TIER == 3 else 0.0    # how much is off the barrel: one row of its windows

AXIS = 0.185            # the beam's height above the hinge
FAN = -.385             # how far behind the hinge the turbine is
part_kit.lift = AXIS
LEAN = math.radians(27) # how far back the tank leans
FOOT = (-.040, .130)    # the middle of its bottom: forward, up
VANES = (0, 180) if TIER == 3 else (0, 120, 240)
back = 0.0                              # how far back what's being made goes: the projector, by SHORTER
part_kit.at = at = lambda p: Vector((p[1], back - p[0], p[2] + part_kit.lift))


def spun(angle):
    return math.sin(math.radians(angle)), math.cos(math.radians(angle))


def about(angle, points):
    """Points given as (forward, out from the axis, sideways), turned round the axis."""
    sn, cs = spun(angle)
    return [(f, sn * r + cs * w, cs * r - sn * w) for f, r, w in points]


def tank(a, x, y):
    """Up the tank's own axis, sideways, and towards its front."""
    sn, cs = math.sin(LEAN), math.cos(LEAN)
    return (FOOT[0] - sn * a + cs * y, x, FOOT[1] + cs * a + sn * y)


def on_tank(angle, points):
    """Points given as (up it, out from its axis, sideways); angle 0 is its front."""
    sn, cs = spun(angle)
    return [tank(a, sn * r + cs * w, cs * r - sn * w) for a, r, w in points]


def stave(angle, sections, mat, bevel=.003):
    """The kit's claw(), up the tank instead of along the barrel."""
    hull(on_tank(angle, [(a, r, k * w) for a, r0, r1, w0, w1 in sections for r, w in ((r0, w0), (r1, w1)) for k in (1, -1)]), mat, bevel)


def drum(profile, mat, bevel=.004, closed=False):
    """Eight flat sides round the tank's axis. Profile: (up it, distance to a flat)."""
    k = 1 / math.cos(math.pi / 8)
    return lathe([(a, r * k) for a, r in profile], 8, mat, closed, bevel, math.pi / 8, False, tank)


# ================================================================ the projector: flared vanes round the emitter
back = SHORTER
vane = [(1.235, .262, .326, .056, .040), (1.205, .248, .338, .066, .046), (1.060, .165, .270, .080, .056), (.960, .126, .226, .070, .050), (.890, .126, .188, .054, .042)]
for angle in VANES:
    claw(angle, vane, "HULL", .005)
    claw(angle, [(1.188, .236, .339, .069, .049), (1.206, .246, .348, .069, .049), (1.258, .276, .345, .052, .038), (1.268, .286, .334, .045, .031)], "FRAME", .004)       # its dark tip
    claw(angle, [(1.220, .30, .3525, .028, .020), (1.248, .30, .3515, .024, .016)], "STEEL", .002)
    claw(angle, [(1.196, .238, .262, .046, .048), (1.060, .154, .19, .054, .056), (.945, .114, .16, .046, .048)], "FRAME", .003)                                      # its inside
    inner = lambda f: .154 + (f - 1.060) * .6176
    for k in (1, -1):                                                    # two thin lines of light in that
        hull(about(angle, [(f, inner(f) + d, k * w) for f in (1.080, 1.180) for d in (-.002, .01) for w in (.016, .025)]), "GLOW", 0)
    hull(about(angle, [(f, inner(f) + d, k * .0105) for f in (1.070, 1.188) for d in (-.008, .01) for k in (1, -1)]), "STEEL", .002)
    # a grille let into its outer face
    r = lambda f: top(vane, f)
    claw(angle, [(1.092, .2, r(1.092) + .003, .044, .040), (1.080, .2, r(1.080) + .010, .050, .046), (.968, .16, r(.968) + .010, .048, .044), (.954, .15, r(.954) + .004, .044, .040)], "FRAME", .003)
    claw(angle, [(1.072, .2, r(1.072) + .0115, .036, .036), (.976, .16, r(.976) + .0115, .034, .034)], "TRIM", 0)
    for i in range(6):
        f = 1.064 - i * .0155
        claw(angle, [(f, .16, r(f) + .0165, .035, .034), (f - .0075, .16, r(f) + .0135, .035, .034)], "STEEL", 0)
    claw(angle, [(1.172, .24, r(1.172) + .006, .030, .022), (1.112, .22, r(1.112) + .007, .036, .028)], "HULL", .003)       # and a raised plate past it
    claw(angle, [(.968, .112, .158, .060, .060), (.952, .112, .176, .064, .058), (.893, .112, .176, .064, .058), (.880, .112, .160, .060, .060)], "FRAME", .004)            # the clamp at its root
    for k in (1, -1):
        stud(about(angle, [(.922, .152, k * .062)])[0], Vector(about(angle, [(0, 0, k)])[0]), .012, .007, "STEEL", 6, True)

lathe([(.868, .085), (.868, .126), (.878, .134), (.905, .134)], 36, "FRAME")
lathe([(.905, .128), (.905, .140), (.911, .146), (.994, .146), (1.002, .140), (1.016, .126), (1.016, .11)], 36, "HULL")     # a pale sleeve
lathe([(1.008, .10), (1.008, .128), (1.030, .128), (1.036, .122), (1.080, .120), (1.102, .110), (1.104, .098), (1.084, .090), (1.030, .086)], 36, "FRAME")
lathe([(1.046, .1235), (1.050, .1255), (1.064, .1245), (1.068, .1195)], 36, "STEEL")
for angle in ((90, 270) if TIER == 3 else (60, 180, 300)):
    claw(angle, [(.930, .12, .154, .030, .026), (.990, .12, .154, .030, .026), (1.040, .11, .138, .026, .020), (1.088, .10, .124, .020, .016)], "FRAME", .003)
    claw(angle, [(.945, .14, .1575, .012, .009), (.978, .14, .1575, .012, .009)], "STEEL", .0015)
lathe([(1.082, .092), (1.066, .080), (1.060, .062)], 36, "STEEL")        # the emitter: a ring of light, and a hot point behind an iris
lathe([(1.061, .076), (1.0605, .064)], 36, "GLOW")
lathe([(1.060, .058), (1.074, .056), (1.076, .050), (1.058, .043), (1.050, .041)], 28, "FRAME")
lathe([(1.048, .043), (1.054, .026), (1.058, 0)], 24, "GLOW")
for i in range(6):
    claw(i * 60 + 30, [(1.064, .052, .084, .0045, .006), (1.082, .048, .092, .0035, .005)], "FRAME", 0)

# ================================================================ the barrel: coils glowing deep in a cage, as in the plasma cannon
back = 0.0
ROWS = 1 if SHORTER else 2                                               # of windows, and of light behind them
cage = lathe([(.470, .096), (.470, .122), (.872 - SHORTER, .122), (.872 - SHORTER, .096)], 36, "FRAME", closed=True)
def openings():
    for angle in range(0, 360, 60):
        for f0, f1 in ((.500, .604), (.632, .736))[:ROWS]:
            window(angle + 30, f0, f1, .040, .07, .17, .012)
def rims():
    for angle in range(0, 360, 60):
        for f0, f1 in ((.493, .611), (.625, .743))[:ROWS]:
            window(angle + 30, f0, f1, .047, .114, .17, .015)
cut(cage, rims)
cut(cage, openings)
soften(cage, 30)
lathe([(.475, .050), (.480, .070), (.865 - SHORTER, .070), (.868 - SHORTER, .050)], 28, "TRIM")
for i in range(5 if SHORTER else 11):
    f = .500 + i * .0216
    lathe([(f, .068), (f + .002, .080), (f + .0095, .080), (f + .0115, .068)], 20, "GLOW")
for i in range(5):                                                       # the induction coil: dark bronze windings
    f = .768 - SHORTER + i * .0195
    lathe([(f - .008, .120), (f - .0065, .130), (f, .1335), (f + .0065, .130), (f + .008, .120)], 28, "BRONZE")
for f in (.484, .618, .750)[:ROWS + 1]:                                     # hoops
    lathe([(f - .010, .118), (f - .008, .129), (f + .008, .129), (f + .010, .118)], 36, "FRAME")
for angle in VANES:                                                      # trusses: two rails and a zigzag, as broad as the vane they hold
    r0, r1 = .148, .172
    for k in (1, -1):
        hull(about(angle, [(f, r, k * w) for f in (.44, .90 - SHORTER) for r in (r0, r1) for w in (.038, .058)]), "FRAME", .003)
    spots = [.500 + i * .0625 for i in range(5 if SHORTER else 7)]
    for i, (a, b) in enumerate(zip(spots, spots[1:])):
        k = 1 if i % 2 else -1
        hull(about(angle, [(f + d, r, w) for f, w in ((a, -k * .042), (b, k * .042)) for d in (-.007, .007) for r in (r0 + .005, r1 - .005)]), "STEEL", 0)
    claw(angle, [(.625, .158, .177, .062, .056), (.610, .158, .188, .066, .054), (.470, .158, .188, .066, .054), (.440, .158, .186, .066, .054)], "SHELL", .004)     # armour over the half next to the body
    if not angle:                                                        # the others have lettering there
        claw(angle, [(.590, .17, .1915, .020, .014), (.500, .17, .1915, .020, .014)], "FRAME", .002)
    for k in (1, -1):
        for f in (.585, .490):
            stud(about(angle, [(f, .1875, k * .042)])[0], Vector(about(angle, [(0, 1, 0)])[0]), .0065, .004)

# ================================================================ the collar the barrel turns in: dark, with fine steel teeth
lathe([(.372, .12), (.372, .186), (.440, .186), (.448, .178), (.470, .140), (.470, .10)], 36, "TRIM")
for i in range(36):
    claw(i * 10, [(.386, .178, .195, .0095, .0075), (.432, .178, .193, .0095, .0075)], "STEEL", 0)
lathe([(.436, .17), (.436, .192), (.452, .190), (.456, .18)], 36, "FRAME")

# ================================================================ the body: an angular block, armoured in layers
rows = [(.385, ((.066, .170), (.146, .118), (.170, .034), (.168, -.058), (.116, -.120))),
        (.335, ((.084, .200), (.184, .138), (.212, .040), (.208, -.070), (.146, -.132))),
        (-.130, ((.084, .200), (.184, .138), (.212, .040), (.208, -.070), (.146, -.126))),
        (-.262, ((.070, .172), (.150, .116), (.176, .034), (.172, -.062), (.120, -.114)))]
ring = rows[1][1]
hull([(f, k * s, u) for f, r_ in rows for s, u in r_ for k in (1, -1)], "SHELL", .006)
hull([(f, k * s, u) for f in (-.245, -.288) for s, u in rows[3][1] for k in (1, -1)], "FRAME", .005)
for f in (.318, .166):                                                   # straps round it
    hull([(f + d, k * s * 1.02, u * 1.02) for d in (-.013, .013) for s, u in ring for k in (1, -1)], "FRAME", .003)
    for k in (1, -1):
        hull([(f + d, k * s, u) for d in (-.019, .019) for s, u in ((.205, .022), (.205, -.030), (.223, .016), (.223, -.024))], "FRAME", .003)
        stud((f, k * .223, -.004), (0, k, 0), .0085, .005, "STEEL", 6, True)
box(.030, 0, -.128, (.46, .20, .034), "FRAME", .006)                     # its belly
side = lambda f, u: face_at((f, 1, u), (0, -1, 0))
# An armour plate on each side with its corners cut off, and the instruments let into it
plate([(.138, -.066), (.138, .020), (.112, .040), (-.060, .040), (-.090, .012), (-.148, .006), (-.148, -.050), (-.128, -.066)], .200,
      [(.130, -.060), (.130, .016), (.108, .033), (-.056, .033), (-.086, .005), (-.141, -.001), (-.141, -.046), (-.124, -.060)], .2235, "SHELL", .003)
screen = side(.050, -.016)
on_face(screen, -.066, .066, -.037, .037, -.01, .008, "FRAME", .003, .011)
on_face(screen, -.057, .057, -.028, .028, -.005, .0088, "TRIM", 0, .007)
beat = [(-.050, 0), (-.020, 0), (-.011, .007), (-.004, -.005), (.004, .019), (.013, -.018), (.020, .005), (.026, 0), (.050, 0)]
for (a, b), (c, d) in zip(beat, beat[1:]):
    spot, along, across_, n = screen
    run = Vector((c - a, d - b))
    w = Vector((-run.y, run.x)).normalized() * .0016
    for k in (1, -1):
        bm = bmesh.new()
        for z in (.006, .0096):
            for x, y in ((a + w.x, b + w.y), (a - w.x, b - w.y), (c + w.x, d + w.y), (c - w.x, d - w.y)):
                p = spot + along * x + across_ * y + n * z
                bm.verts.new((p.x * k, p.y, p.z))
        bmesh.ops.convex_hull(bm, input=bm.verts)
        add(bm, "GLOW")
vent(side(-.078, -.030), .078, .044, 6, "STEEL", rim=.004)               # a grille behind the screen
vent(side(-.200, -.012), .050, .066, 3, "AMBER", rim=.005)               # and a small warm light at the back
for f in (.224, .268):                                                   # two dials in front
    lathe([(.200, .021), (.221, .021), (.224, .018), (.224, .0155), (.219, .0145)], 18, "STEEL", place=lambda a, x, y: (f + x, a, -.048 + y), sides=(1, -1))
    lathe([(.219, .0150), (.2195, 0)], 18, "SHELL", place=lambda a, x, y: (f + x, a, -.048 + y), sides=(1, -1))
slope = face_at((-.150, .55, .50), (0, -.62, -.60))                      # a grille in each shoulder
vent(slope, .110, .050, 7, "STEEL", rim=.005)
if TIER > 3:
    hull([(f, s, u) for s in (-.062, .062) for f, u in ((.305, .190), (.290, .218), (.196, .218), (.180, .190))], "FRAME", .004)     # the ribbed hatch in front of the tank
    for i in range(6):
        box(.282 - i * .0155, 0, .219, (.0085, .100, .007), "STEEL", .001)
# Two short blades at the back, swept down and out: the family's flared rear
fin = [(-.090, .165, .206, .038, .028), (-.170, .165, .238, .052, .038), (-.300, .190, .252, .046, .034), (-.455, .262, .302, .034, .026)]
for angle in (122, -122):
    claw(angle, fin, "HULL", .004)
    claw(angle, [(-.430, .244, .303, .038, .030), (-.446, .250, .312, .038, .030), (-.490, .278, .320, .032, .024), (-.498, .286, .314, .027, .019)], "FRAME", .003)
    claw(angle, [(-.180, .2, top(fin, -.180) + .006, .026, .020), (-.290, .2, top(fin, -.290) + .006, .024, .018)], "FRAME", .002)

# ================================================================ the tank: a pressure vessel in an armoured cage, sunk into the back, leaning away
if TIER > 3:
    drum([(-.06, .140), (.020, .166), (.044, .176), (.066, .176), (.074, .168), (.074, .13)], "FRAME")
    drum([(.070, .140), (.074, .164), (.086, .170), (.112, .170), (.122, .160), (.122, .13)], "SHELL")
    lathe([(.115, .134), (.270, .134)], 24, "TRIM", place=tank)
    drum([(.262, .13), (.262, .160), (.272, .170), (.318, .166), (.330, .154), (.330, .12)], "SHELL")
    drum([(.326, .12), (.326, .158), (.336, .162), (.350, .156), (.374, .118), (.380, .07), (.380, 0)], "FRAME")
    lathe([(.376, .060), (.394, .057), (.398, .050), (.398, .034), (.388, .030), (.388, 0)], 24, "STEEL", place=tank)
    for i in range(8):                                                       # a bolted post up each corner
        stave(i * 45 + 22.5, [(.100, .140, .176, .019, .014), (.116, .140, .184, .019, .014), (.276, .140, .184, .019, .014), (.292, .140, .176, .019, .014)], "FRAME", .003)
        for a in (.124, .268):
            stud(on_tank(i * 45 + 22.5, [(a, .183, 0)])[0], Vector(on_tank(i * 45 + 22.5, [(0, 1, 0)])[0]) - Vector(tank(0, 0, 0)), .0062, .004)
    for angle in (135, 180, 225):                                            # what's in it shows through slits at the back, the side you see driving
        for w in (-.022, 0, .022):
            hull(on_tank(angle, [(a, r, w + d) for a in (.136, .250) for r in (.125, .139) for d in (-.0048, .0048)]), "GLOW", 0)
        for a in (.166, .193, .220):
            stave(angle, [(a - .0045, .13, .150, .050, .050), (a + .0045, .13, .150, .050, .050)], "FRAME", .001)
    for angle in (45, 0, -45):                                               # and solid armour in front
        stave(angle, [(.120, .130, .160, .050, .046), (.130, .130, .168, .050, .044), (.254, .130, .168, .050, .044), (.264, .130, .160, .050, .046)], "HULL", .003)
    stave(0, [(.150, .15, .1735, .030, .026), (.234, .15, .1735, .030, .026)], "FRAME", .002)
    for i in range(5):
        stave(0, [(.160 + i * .0155, .15, .1765, .022, .022), (.168 + i * .0155, .15, .1745, .022, .022)], "STEEL", 0)
    for i in range(4):                                                       # latches holding the cap on
        angle = i * 90 + 45
        stave(angle, [(.296, .155, .184, .022, .018), (.336, .150, .184, .022, .018), (.366, .115, .150, .020, .015), (.372, .105, .128, .018, .013)], "FRAME", .003)
        stave(angle, [(.306, .17, .1885, .010, .007), (.328, .17, .1885, .010, .007)], "STEEL", .0015)

    if TIER == 5:
        # the two feeds, from its sides down into the middle of the body: ribbed dark hose between steel couplings
        for k in (1, -1):
            lathe([(.140, .052), (.184, .052), (.190, .047), (.190, .030)], 20, "FRAME", place=lambda a, x, y: tank(.192 + x, a, y), sides=(k,))
            for i in range(6):
                t = i * math.tau / 6
                stud(tank(.192 + .042 * math.sin(t), .189 * k, .042 * math.cos(t)), (0, k, 0), .0055, .004)
            path = curve([tank(.192, .165 * k, 0), tank(.190, .225 * k, .004), tank(.174, .272 * k, .036), (.040, .290 * k, .210), (.112, .282 * k, .126), (.168, .252 * k, .074), (.228, .190 * k, .040)], 8)
            tube(path[::2] + path[-1:], .0245, 8, "TRIM")
            far = [0.0]
            for a, b in zip(path, path[1:]):
                far.append(far[-1] + (Vector(b) - Vector(a)).length)
            def spot_at(d):
                i = max(j for j in range(len(path) - 1) if far[j] <= d)
                a, b = Vector(path[i]), Vector(path[i + 1])
                return a + (b - a) * ((d - far[i]) / (far[i + 1] - far[i])), (b - a).normalized()
            def band(d, wide, r, mat, n=14):
                p, way = spot_at(d)
                tube([p - way * wide / 2, p + way * wide / 2], r, n, mat)
            d = .066
            while d < far[-1] - .085:
                band(d, .0100, .0305, "RUBBER", 10)
                d += .0175
            band(.040, .030, .035, "STEEL", 16)                                  # couplings at both ends, and a clamp half way
            band(.058, .009, .039, "FRAME", 16)
            band(far[-1] - .052, .036, .035, "STEEL", 16)
            band(far[-1] - .076, .009, .039, "FRAME", 16)
            band(far[-1] - .018, .040, .043, "FRAME", 18)
            band(far[-1] * .50, .026, .0365, "FRAME", 16)
            p, way = spot_at(far[-1] * .50)
            hull([tuple(p + Vector((x, -k * y, z))) for x in (-.013, .013) for y, z in ((.02, -.012), (.02, .012), (.110, -.030), (.110, -.052))], "FRAME", .002)      # the bracket it hangs on

    if TIER == 4:                                                            # armour over its sides, where the NH-05's feeds go in
        for angle in (90, -90):
            stave(angle, [(.120, .130, .160, .050, .046), (.130, .130, .168, .050, .044), (.254, .130, .168, .050, .044), (.264, .130, .160, .050, .046)], "HULL", .003)

if TIER == 3:                                                            # two canisters instead, side by side in a cradle, each with a pipe down into the body
    K = 1.2                                                              # how much they grew after they were drawn
    grown = lambda f, s, u: (-.05 + K * (f + .05), K * s, .195 + K * (u - .195))
    UP, OUT = .272, .080
    hull([grown(f, s, u) for f in (-.190, .085) for s, u in ((-.020, .19), (.020, .19), (.016, UP + .03), (-.016, UP + .03))], "FRAME", .004)
    for k in (1, -1):
        put = lambda a, x, y: grown(-.215 + a, k * OUT + x, UP + y)
        lathe([(0, 0), (0, .030), (.012, .050), (.030, .062), (.075, .064), (.080, .058), (.080, .02)], 20, "SHELL", place=put)
        lathe([(.076, .054), (.250, .054)], 20, "TRIM", place=put)
        lathe([(.244, .02), (.244, .058), (.250, .064), (.300, .062), (.322, .048), (.330, .030), (.330, 0)], 20, "SHELL", place=put)
        lathe([(.326, .024), (.350, .024), (.354, .020), (.354, 0)], 12, "STEEL", place=put)
        lathe([(-.010, 0), (-.010, .020), (.004, .024), (.006, .02)], 12, "STEEL", place=put)
        for i in range(8):                                               # what's in them shows between their bars
            for t, a0, a1, r0, r1, w0, mat, bevel in ((i, .086, .238, .050, .0565, .009, "GLOW", 0), (i + .5, .070, .256, .050, .066, .0075, "FRAME", .002)):
                sn, cs = spun(t * 45)
                hull([put(a, cs * r - sn * w, sn * r + cs * w) for a in (a0, a1) for r in (r0, r1) for w in (-w0, w0)], mat, bevel)
        for a in (.120, .163, .206):
            lathe([(a - .005, .052), (a - .004, .062), (a + .004, .062), (a + .005, .052)], 20, "FRAME", place=put)
        for a in (.050, .278):                                           # straps, down to the cradle
            lathe([(a - .013, .058), (a - .011, .070), (a + .011, .070), (a + .013, .058)], 20, "FRAME", place=put, closed=True)
            hull([grown(-.215 + a + d, k * s, u) for d in (-.013, .013) for s, u in ((OUT - .055, UP - .035), (OUT + .055, UP - .035), (.030, .180), (.120, .170))], "FRAME", .003)
            stud(put(a, k * .068, 0), (k, 0, 0), .007, .005, "STEEL", 6, True)
        tube(curve([grown(.130, k * OUT, UP), grown(.165, k * OUT, UP - .004), grown(.196, k * .078, UP - .034), grown(.204, k * .074, .190)], 5), .0145, 10, "STEEL")
        lathe([(0, .024), (.018, .022), (.022, .014)], 12, "FRAME", place=lambda a, x, y: (.255 + x, k * .089 + y, .190 + a))

# ================================================================ the turbine's housing, with light behind the blades
lathe([(-.276, .12), (-.276, .160), (-.290, .180), (-.304, .186), (-.336, .186), (-.340, .181), (-.348, .181), (-.352, .186), (-.396, .186), (-.408, .178), (-.408, .166), (-.398, .160), (-.335, .156), (-.335, .12)], 36, "HULL")
for i in range(8):                                                       # clamps round it
    claw(i * 45 + 22.5, [(-.316, .17, .196, .016, .012), (-.372, .17, .196, .016, .012), (-.412, .155, .184, .014, .010), (-.418, .155, .176, .013, .009)], "FRAME", .003)
lathe([(-.334, .160), (-.338, .150), (-.338, 0)], 32, "TRIM")
lathe([(-.337, .132), (-.344, .129), (-.344, .112), (-.337, .109)], 32, "GLOW")
for i in range(4):                                                       # a guard over it: four bent bars and a hub
    sn, cs = spun(i * 90 + 45)
    tube(curve([(-.395, sn * .176, cs * .176), (-.436, sn * .168, cs * .168), (-.458, sn * .128, cs * .128), (-.462, sn * .030, cs * .030)], 4), .0075, 8, "FRAME")
lathe([(-.446, .018), (-.448, .034), (-.464, .037), (-.474, .031), (-.476, .015), (-.470, 0)], 20, "STEEL")

# Two exhaust stacks, up and back beside it, dark and heat-stained
for k in (1, -1):
    way = Vector((-.40, .30 * k, .86)).normalized()
    foot = Vector((-.325, .120 * k, .122))
    put = lambda a: foot + way * a
    tube([put(0), put(.062)], .033, 16, "FRAME")
    tube([put(.056), put(.070)], .037, 16, "STEEL")
    tube([put(.068), put(.162)], .0270, 16, "BRONZE")
    for a in (.098, .128):
        tube([put(a - .003), put(a + .003)], .0290, 16, "STEEL")
    tube([put(.158), put(.172)], .0305, 16, "FRAME")
    tube([put(.170), put(.1725)], .0230, 16, "TRIM")
    x = way.orthogonal().normalized()
    y = way.cross(x)
    for j in range(3):                                                   # slots in them
        for i in range(7):
            t = (i + j % 2 / 2) * math.tau / 7
            n, u = x * math.cos(t) + y * math.sin(t), y * math.cos(t) - x * math.sin(t)
            hull([tuple(put(.083 + j * .030 + a) + n * r_ + u * w) for a in (-.0085, .0085) for r_ in (.022, .0280) for w in (-.0038, .0038)], "TRIM", 0)

# ================================================================ the hinge's lugs, and hoses
hull([(f, k * s, u) for k in (-1, 1) for f, s, u in ((.085, .112, -.100), (-.110, .112, -.100), (.050, .138, -.112), (-.070, .138, -.112), (.046, .138, -AXIS - .020), (-.046, .138, -AXIS - .020), (.026, .138, -AXIS - .046), (-.026, .138, -AXIS - .046))], "FRAME", .005)
rod((0, -.205, -AXIS), (0, .205, -AXIS), .022, 16, "STEEL")
for k in (1, -1):
    for i in range(2):
        f = .230 - i * .040
        rod((f, k * .085, -.135), (f, k * .085, -.158), .0150, 10, "STEEL")
        tube(curve([(f, k * .085, -.150), (f - .003, k * .087, -.185), (f - .034, k * .092, -.212 + i * .006), (.088 - i * .012, k * .100, -.212 + i * .012), (.035 - i * .01, k * .100, -.170)], 4), .0095, 8, "RUBBER")
    tube(curve([(-.245, k * .105, -.095), (-.235, k * .120, -.165), (-.170, k * .130, -.208), (-.095, k * .128, -.215), (-.040, k * .115, -.190)], 4), .0105, 8, "RUBBER")
NAME = "Nano%s" % ("" if TIER == 5 else TIER)
finish(NAME + "Body", (0, 0, 0))

# ================================================================ the turbine, about its middle
part_kit.lift = 0.0
lathe([(.030, 0), (.030, .052), (.022, .060), (-.020, .060), (-.034, .050), (-.050, .026), (-.052, 0)], 24, "STEEL")
lathe([(.012, .058), (.012, .0655), (-.010, .0655), (-.010, .058)], 24, "BRONZE")
lathe([(.014, .146), (.014, .155), (-.012, .155), (-.012, .146)], 32, "FRAME", closed=True)
for i in range(9):                                                       # twisted blades
    angle = i * 40
    hull(about(angle, [(f + d, r, w) for r, f, w in ((.052, .014, -.013), (.052, -.014, .013), (.150, .010, -.026), (.150, -.010, .026)) for d in (-.0022, .0022)]), "STEEL", 0)
finish(NAME + "Fan", (0, 0, 0))
for piece in ("Body", "Fan"):
    bpy.data.objects[NAME + piece].data.transform(Matrix.Scale(SIZE, 4))
v = [p.co for p in bpy.data.objects[NAME + "Body"].data.vertices]
print("AXIS", round(AXIS * SIZE, 4), "MUZZLE", round((1.10 - SHORTER) * SIZE, 4), "FAN", round(FAN * SIZE, 4), "REACH cells", round(2 * max(p.length for p in v), 2), "TOP over hinge", round(max(p.z for p in v), 3))
save(NAME.lower() + ".blend")
