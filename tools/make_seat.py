"""Builds the pilot seat (PC-68) -> art/seat.blend.

    blender -b --python tools/make_seat.py                      the model (REPLACES art/seat.blend)
    python tools/seat_markings.py                               its lettering and panel lines
    blender -b art/seat.blend --python tools/bake_part.py -- seat   its textures -> parts/seat_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb

It fills 2 cells forward, 1 across and 3 up (RCGrid.SEAT). The origin is the middle of its own cell, at the bottom of its back:
forward -0.25 to 0.75, side +-0.25. Here up is measured from its floor, 0 to 1.5.
It has to touch its box where parts fix to it: under both cells, and the middle of its back.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

part_kit.lift = -.25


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


def pad(points, r=.014, side=False, mat="LEATHER"):
    """A cushion: the solid wrapped round some points, with its edges well rounded."""
    for ps in ([points, flip(points)] if side else [points]):
        bm = bmesh.new()
        for p in ps:
            bm.verts.new(at(p))
        bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(2), verts=bm.verts, edges=bm.edges)
        soften(add(bm, mat, r, 3), 50)


def block(f, s, u, mat, bevel=.004, side=False):
    hull([(a, b, c) for a in f for b in s for c in u], mat, bevel, side)


# ================================================================ the base, with its footwell
block((-.235, .735), (-.195, .195), (.022, .048), "FRAME", .002)
slab([(-.245, .022), (-.245, .085), (-.225, .112), (.700, .112), (.742, .085), (.742, .022)], .188, .236, "HULL", .006)
block((.700, .740), (-.190, .190), (.022, .092), "FRAME", .005)
block((.735, .745), (-.120, .120), (.036, .078), "TRIM", .002)
block((-.245, -.200), (-.190, .190), (.022, .105), "HULL", .005)
for f in (.0, .5):                                                       # the mounts, one under each cell
    block((f - .105, f + .105), (-.180, .180), (.0, .030), "FRAME", .003)
    block((f - .085, f + .085), (.175, .249), (.0, .020), "FRAME", .003, True)
    for k in (-1, 1):
        block((f + k * .045, f + k * .080), (.238, .2485), (.018, .0215), "HAZARD", 0, True)
        hull([(f + k * .028 + d, s, u) for d in (-.006, .006) for s, u in ((.232, .018), (.247, .018), (.232, .078))], "HULL", .002, True)
for f in (-.07, .13, .26, .40, .62):
    stud((f, .214, .112), (0, 0, 1), .009, .005, "STEEL", 6, True)
    stud((f, -.214, .112), (0, 0, 1), .009, .005, "STEEL", 6, True)
block((.10, .39), (.2345, .2385), (.030, .052), "HAZARD", 0, True)
for s in (-.11, .0, .11):                                                # the footwell's treads
    block((.36, .69), (s - .030, s + .030), (.046, .053), "TRIM", .001)

# ================================================================ the frame: a side each, and an arch over the top
SIDE = [(.330, .105), (.130, .345), (.110, .455), (-.020, .610), (-.055, .900), (-.115, 1.080), (-.115, 1.330), (-.246, 1.330), (-.246, .500), (-.175, .385), (-.175, .105)]
slab(SIDE, .188, .236, "SHELL", .007)
slab([(.200, .135), (.080, .290), (-.140, .290), (-.140, .135)], .200, .2385, "FRAME", .003)        # dark lower panel
slab([(-.205, .960), (-.205, .600), (-.185, .560), (-.095, .560), (-.095, .640), (-.135, .960)], .200, .2325, "TRIM", .002)
for k in (1, -1):                                                        # the sloped corners
    hull([(f, k * s, u) for f in (-.246, -.115) for s, u in ((.236, 1.322), (.188, 1.322), (.152, 1.492), (.118, 1.445))], "HULL", .003)
hull([(f, a * s, u) for f in (-.246, -.115) for a in (1, -1) for s, u in ((.153, 1.492), (.119, 1.445))], "HULL", .003)
for f, u in ((-.222, 1.300), (-.140, 1.300), (-.222, 1.085), (-.140, 1.095), (-.222, .520), (.190, .160)):
    for k in (1, -1):
        stud((f, k * .236, u), (0, k, 0), .009, .006, "STEEL", 6, True)
hull([(f, s * k, u) for k in (1, -1) for f in (-.236, -.190) for s, u in ((.192, .360), (.192, 1.325), (.128, 1.450))], "FRAME", .003)      # between them
across(.055, .262, [(.230, .062), (.243, .062), (.2475, .057), (.2475, .045), (.243, .042), (.243, .0)], 24, "FRAME")                       # the big pivot
across(.055, .262, [(.240, .026), (.2485, .026), (.2490, .020), (.2490, .0)], 16, "STEEL")
for i in range(6):
    a = i * math.tau / 6
    for k in (1, -1):
        stud((.055 + .0515 * math.cos(a), k * .2455, .262 + .0515 * math.sin(a)), (0, k, 0), .0055, .003)

# The back: the third mount in the middle, with panels above and below
hull([(f, a * s, .75 + b * u) for f, d in ((-.249, 0), (-.225, .008)) for a in (1, -1) for b in (1, -1) for s, u in ((.130 + d, .095 + d), (.100 + d, .125 + d))], "FRAME", .003)
hull([(f, a * s, .75 + b * u) for f in (-.2500, -.240) for a in (1, -1) for b in (1, -1) for s, u in ((.078, .055), (.060, .073))], "STEEL", .002)
for a in (1, -1):
    for b in (1, -1):
        stud((-.2465, a * .100, .75 + b * .094), (-1, 0, 0), .011, .0035, "STEEL", 6, True)
hull([(f, a * s, u) for f in (-.244, -.230) for a in (1, -1) for s, u in ((.150, .930), (.150, 1.300), (.100, 1.400))], "HULL", .005)
for i in range(5):
    block((-.2475, -.240), (-.085, .085), (1.020 + i * .040, 1.038 + i * .040), "TRIM", .001)
hull([(f, a * .150, u) for f in (-.244, -.230) for a in (1, -1) for u in (.400, .575)], "HULL", .005)
block((-.2475, -.240), (-.060, .060), (.470, .492), "AMBER", .001)
for s in (-.172, .172):                                                  # pipes down the back
    tube([(-.232, s, .44), (-.232, s, 1.28)], .0105, 8, "STEEL")

# ================================================================ under the seat
for f, u in ((.150, .300), (.105, .205)):
    lathe([(-.186, 0), (-.186, .036), (.186, .036), (.186, 0)], 20, "FRAME", place=lambda a, x, y: (f + x, a, u + y))
    for s in (-.115, .115):
        lathe([(-.016, .030), (-.016, .042), (.016, .042), (.016, .030)], 20, "STEEL", place=lambda a, x, y: (f + x, s + a, u + y))
slab([(.215, .046), (.255, .046), (.215, .330), (.165, .350)], .085, .125, "FRAME", .003)
block((-.190, .060), (-.188, .188), (.105, .400), "TRIM", 0)
slab([(-.180, .395), (-.180, .470), (.340, .470), (.395, .445), (.385, .400), (.300, .345), (-.020, .345)], -.170, .170, "HULL", .010, False)
block((.383, .394), (-.075, .075), (.405, .432), "TRIM", .002)

# ================================================================ cushions
def front(u):
    """The front of the backrest, which leans back."""
    return .040 - .120 * (u - .50) / .58


pad([(f, s, u) for s in (-.098, .098) for f, u in ((-.06, .455), (-.06, .505), (.125, .498), (.125, .455))])
pad([(f, s, u) for s in (-.098, .098) for f, u in ((.129, .455), (.129, .500), (.270, .512), (.270, .455))])
pad([(f, s, u) for s in (.012, .098) for f, u in ((.274, .455), (.274, .513), (.375, .510), (.412, .480), (.408, .425), (.380, .420))], .016, True)
pad([(f, s, u) for f, s, u in ((-.02, .100, .455), (-.02, .100, .520), (-.02, .150, .540), (-.02, .166, .525), (-.02, .166, .455), (.330, .100, .455), (.330, .100, .525), (.330, .150, .540), (.330, .166, .525), (.330, .166, .455), (.398, .110, .440), (.398, .156, .440), (.385, .110, .500), (.385, .156, .505))], .014, True)
rows = [.520, .625, .730, .835, .940, 1.065]
for a, b in zip(rows, rows[1:]):
    pad([(f, s, u) for s in (-.092, .092) for f, u in ((-.195, a + .002), (front(a), a + .002), (front(a) + .008, (a + b) / 2), (front(b), b - .002), (-.195, b - .002))], .012)
for a, b, w0, w1 in ((.540, .735, .164, .170), (.739, .925, .170, .166), (.929, 1.050, .166, .130)):
    pad([(front(u) + d, s, u) for u, w in ((a, w0), (b, w1)) for s, d in ((.095, .004), (w - .030, .034), (w, .024))] + [(-.19, s, u) for u, w in ((a, w0), (b, w1)) for s in (.095, w)], .012, True)

# The belts: over the shoulders, and to a buckle
def belt(path, half, mat="RUBBER"):
    for k in (1, -1):
        def row(d):
            return [[(f + d, k * (s + a * half), u) for a in (-1, 1)] for f, s, u in path]
        sheet(row(.007), row(-.003), mat, .0015, False)


belt([(-.165, .058, 1.085), (front(1.07) - .010, .058, 1.084), (front(1.055) + .008, .060, 1.060), (front(.9) + .013, .064, .900), (front(.72) + .013, .052, .720), (front(.600) + .014, .022, .600)], .0165)
for k in (1, -1):                                                        # adjusters
    hull([(front(u) + d, k * .062 + a * .023, u) for u in (.800, .838) for a in (1, -1) for d in (.012, .025)], "STEEL", .003)
    hull([(front(u) + d, k * .062 + a * .015, u) for u in (.811, .827) for a in (1, -1) for d in (.012, .0265)], "TRIM", .001)
    tube([(front(.585) + .020, k * .020, .585), (front(.56) + .030, k * .070, .552), (.065, k * .125, .545), (.020, k * .168, .520)], .009, 6, "RUBBER")
hull([(front(u) + d, a * s, u) for a in (1, -1) for d in (.005, .034) for s, u in ((.030, .565), (.030, .600), (.018, .618), (.018, .550))], "STEEL", .004)
hull([(front(u) + d, a * .014, u) for a in (1, -1) for d in (.005, .0385) for u in (.574, .594)], "AMBER", .002)

# ================================================================ the headrest
block((-.195, -.150), (-.060, .060), (1.060, 1.180), "FRAME", .005)
for s in (-.040, .040):
    rod((-.150, s, 1.060), (-.150, s, 1.190), .011, 10, "STEEL")
hull([(f, a * s, u) for a in (1, -1) for f, s in ((-.195, .130), (-.105, .130), (-.105, .06)) for u in (1.150, 1.365)], "FRAME", .006)
pad([(f, s, u) for s in (.002, .098) for f, u in ((-.120, 1.150), (-.075 + s * .30, 1.158), (-.062 + s * .30, 1.260), (-.080 + s * .30, 1.362), (-.120, 1.370))], .014, True)
hull([(f, s, u) for f, s, a, b in ((-.190, .120, 1.145, 1.385), (-.190, .170, 1.165, 1.365), (-.110, .176, 1.155, 1.375), (-.020, .158, 1.175, 1.350), (-.015, .122, 1.180, 1.345), (-.070, .098, 1.145, 1.385)) for u in (a, b)], "HULL", .007, True)
hull([(f, s, u) for f, s in ((-.030, .128), (-.030, .154), (-.0095, .1285), (-.0135, .1515)) for u in (1.200, 1.325)], "GLOW", .002, True)
block((-.150, -.075), (.165, .186), (1.205, 1.315), "FRAME", .005, True)
block((-.135, -.090), (.180, .189), (1.222, 1.298), "TRIM", .002, True)
for k in (1, -1):                                                        # speakers, beside its neck
    lathe([(-.195, .034), (-.172, .034), (-.168, .030), (-.168, .024), (-.180, .020), (-.180, .010), (-.172, .0)], 20, "STEEL", place=lambda a, x, y: (a, k * .146 + x, 1.105 + y))

# ================================================================ arms: a stick on one, a throttle on the other
slab([(-.060, .610), (-.060, .665), (-.035, .690), (.235, .680), (.235, .625), (.020, .600)], .176, .240, "HULL", .006)
hull([(f, s, u) for f, u0, u1 in ((.215, .622, .688), (.250, .600, .692), (.425, .600, .680), (.455, .625, .668)) for s in (.160, .248) for u in (u0, u1)], "HULL", .007, True)
pad([(f, s, u) for s in (.180, .237) for f, u in ((-.030, .680), (-.020, .712), (.185, .706), (.205, .676))], .009, True)
across(-.035, .648, [(.170, .030), (.246, .030), (.2485, .026), (.2485, .013), (.244, .011), (.244, .0)], 18, "FRAME")
rod((.170, .205, .625), (.075, .205, .455), .0175, 12, "FRAME", True)
rod((.170, .205, .625), (.125, .205, .545), .0120, 12, "STEEL", True, .0235)
for f in (.265, .440):
    for k in (1, -1):
        stud((f, k * .248, .645), (0, k, 0), .007, .002)
# The stick, on the pilot's left
hull([(f, s, u) for f in (.335, .440) for s in (.170, .238) for u in (.670, .690)], "FRAME", .003)
X, Y = .390, .204
post(X, Y, [(.685, .031), (.695, .030), (.703, .022), (.712, .025), (.720, .018), (.728, .020), (.738, .012), (.760, .011)], 16, "RUBBER")
hull([(X + f, Y + s, u) for a in (1, -1) for f, s, u in ((-.014, a * .011, .745), (.014, a * .010, .745), (-.020, a * .014, .800), (.016, a * .012, .805), (-.014, a * .014, .850), (.026, a * .013, .850))], "FRAME", .005)
hull([(X + f, Y + s, u) for a in (1, -1) for f, s, u in ((-.020, a * .021, .842), (.034, a * .018, .846), (-.018, a * .021, .872), (.030, a * .016, .884), (.004, a * .014, .893))], "TRIM", .005)
block((X - .0245, X - .015), (Y - .010, Y + .010), (.850, .867), "AMBER", .002)
block((X + .016, X + .0285), (Y - .006, Y + .006), (.808, .832), "AMBER", .002)
for s in (.222, .188):
    lathe([(.680, .0155), (.694, .0155), (.694, .0115), (.6905, .0115), (.6905, .0)], 14, "FRAME", place=lambda a, x, y: (.292 + x, s + y, a))
    lathe([(.688, .0110), (.6945, .0090), (.6955, .0)], 12, "GLOW", place=lambda a, x, y: (.292 + x, s + y, a))
# The throttle, on their right
slab([(.320, .675), (.335, .708), (.380, .722), (.425, .706), (.440, .672)], -.238, -.172, "FRAME", .003, False)
for s, lean in ((-.190, .020), (-.219, -.006)):
    block((.332, .430), (s - .0045, s + .0045), (.700, .7245), "TRIM", 0)
    hull([(.380 + lean * t + f, s + w, u) for t, u in ((0, .700), (1, .782)) for f in (-.008, .008) for w in (-.0035, .0035)], "STEEL", .001)
    lathe([(s - .0135, 0), (s - .0135, .0125), (s - .010, .016), (s + .010, .016), (s + .0135, .0125), (s + .0135, 0)], 12, "FRAME", place=lambda a, x, y: (.380 + lean + x, a, .786 + y))
for i, (f, s) in enumerate(((.262, -.186), (.262, -.205), (.262, -.224), (.288, -.186), (.288, -.205), (.288, -.224))):
    block((f - .007, f + .007), (s - .006, s + .006), (.682, .6955), "GLOW" if i % 3 else "AMBER", .0015)

# ================================================================ pedals
for s in (-.092, .092):
    block((.530, .680), (s - .042, s + .042), (.046, .064), "FRAME", .004)
    for k in (-1, 1):
        hull([(f, s + k * .028 + w, u) for w in (-.005, .005) for f, u in ((.560, .058), (.655, .058), (.612, .118), (.590, .118))], "FRAME", .002)
    lathe([(-.036, 0), (-.036, .0105), (.036, .0105), (.036, 0)], 10, "STEEL", place=lambda a, x, y: (.602 + x, s + a, .108 + y))
    rod((.640, s, .065), (.625, s, .155), .009, 8, "STEEL")
    up, out = Vector((.085, 0, .150)).normalized(), Vector((-.150, 0, .085)).normalized()
    def tread(a, w, d):
        p = Vector((.565, s + w, .100)) + up * a + out * d
        return (p.x, p.y, p.z)
    hull([tread(a, w, d) for a, w in ((0, -.034), (0, .034), (.020, -.047), (.020, .047), (.155, -.047), (.155, .047), (.170, -.038), (.170, .038)) for d in (0, .012)], "STEEL", .003)
    for i in range(4):
        hull([tread(.030 + i * .034 + a, w, d) for a in (0, .020) for w in (-.038, .038) for d in (.008, .0165)], "TRIM", .0015)
finish("PilotSeat", (0, 0, 0))
save("seat.blend")
