"""Builds the hoverblade (HB-04) from scratch -> art/hover.blend.

    blender -b --python tools/make_hover.py                     the model (REPLACES art/hover.blend)
    python tools/hover_markings.py                              its lettering and panel lines
    blender -b art/hover.blend --python tools/bake_part.py -- hover   its textures -> parts/hover_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"     into parts/parts.glb

To change the model by hand, edit the .blend and run only the last two.

It fills 3x3 blocks, one high. forward: away from the robot; the block it's fixed to starts at -0.75. The disc sits a
little forward of the middle (C, RCModels.HOVER_PIVOT) to leave room for the bracket. Near the block its corners must
stay inside |side| - forward = 1 m, where wedges tuck in.
Only what differs is made: a quarter of the ring, one of the three lobes, the bracket, and a third of the rotor.
make_parts.py puts them together.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from math import sin, cos, radians, tau

C = .06


def pol(r, t, u):
    """r from the disc's middle, t round it from the front."""
    return Vector((C + r * cos(t), r * sin(t), u))


def ring(profile, n, mat, share=4, closed=True, centre=C):
    """A share of a ring round the upright axis. Profile: (up, radius). Open ones face away from the disc's middle level."""
    o = lathe(profile, n, mat, closed, turn=tau / share / 2, place=lambda a, x, y: (centre + y, x, a))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    def outside(f):
        c = f.calc_center_median()
        return abs(math.atan2(c.x, -c.y - centre)) > tau / share / 2
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if outside(f)], context="FACES")
    if not closed and mat != "PLASMA":
        up = sum(f.normal.z * f.calc_center_median().z * f.calc_area() for f in bm.faces)
        if up < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    soften(o)


def sweep(profile, t0, t1, n, mat, bevel=.004):
    """A closed (radius, up) outline swept round the disc, with ends."""
    bm = bmesh.new()
    rings = [[bm.verts.new(at(pol(r, t0 + (t1 - t0) * i / n, u))) for r, u in profile] for i in range(n + 1)]
    m = len(profile)
    for a, b in zip(rings, rings[1:]):
        for k in range(m):
            bm.faces.new((a[k], a[(k + 1) % m], b[(k + 1) % m], b[k]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    mesh(bm, mat, bevel)


def spoke(t, points, mat, bevel=.004):
    """Points as (out from the middle, sideways, up), in the direction t."""
    hull([(C + r * cos(t) - w * sin(t), r * sin(t) + w * cos(t), u) for r, w, u in points], mat, bevel)


def spoke_stud(t, r, w, u, n, size=.009, h=.005, socket=False):
    a = Vector((cos(t), sin(t), 0))
    b = Vector((-sin(t), cos(t), 0))
    stud(Vector((C, 0, u)) + a * r + b * w, a * n[0] + b * n[1] + Vector((0, 0, n[2])), size, h, "STEEL", 6, socket)


# ================================================================ a quarter of the ring, its pod at +45 degrees
def both(points):
    """An outline of the top half (radius, up), continued underneath."""
    return points + [(r, -u) for r, u in reversed(points)]


ring([(u, r) for r, u in both([(.398, .045), (.424, .160), (.430, .166), (.4335, .166), (.4335, .150), (.4515, .150), (.4515, .172), (.458, .176), (.468, .176), (.535, .140), (.535, .030)])], 64, "FRAME")
for k in (1, -1):
    ring([(k * .150, .4350), (k * .1660, .4355), (k * .1660, .4495), (k * .150, .4500)], 64, "GLOW", closed=False)   # the containment ring
lean = math.atan2(.026, .115)                                            # the bore's slope
for i in range(4):
    t = radians(-45 + 22.5 * (i + .5))
    for k in (1, -1):
        def wall(a, w, d):                                               # up the slope, along it, and out from it
            return (.398 + .026 * a - d * cos(lean), w, k * (.045 + .115 * a + d * sin(lean)))
        spoke(t, [wall(a, w, d) for a in (.16, .86) for w in (-.019, .019) for d in (-.004, .0045)], "FRAME", 0)
        spoke(t, [wall(a, w, d) for a in (.28, .74) for w in (-.0095, .0095) for d in (0, .0065)], "GLOW", 0)
        for a in (.30, .51, .72):                                        # louvres between the lights
            e = t + radians(11.25)
            if i < 3 or k:
                spoke(e, [wall(a + b, w, d) for b in (-.05, .05) for w in (-.034, .034) for d in (-.004, .0025)], "TRIM", 0)
# The white armour: above and below, with a dark slot between
for k in (1, -1):
    sweep([(r, k * u) for r, u in ((.462, .160), (.462, .189), (.467, .194), (.541, .180), (.569, .140), (.572, .130), (.572, .044), (.560, .034), (.530, .034), (.530, .140))], radians(-34), radians(34), 12, "SHELL", 0)
    for t in (-30.5, -11.5, 11.5, 30.5):
        a = radians(t)
        stud(pol(.556, a, k * .1585), Vector((cos(a) * .82, sin(a) * .82, k * .57)), .0085, .005, "STEEL", 6, True)
for i in range(9):                                                       # ribs in the slot
    spoke(radians(-32 + i * 8), [(r, w, u) for r in (.52, .552) for w in (-.012, .012) for u in (-.036, .036)], "TRIM", 0)
# The pod: dark, with a light on top, underneath and at its end
P = radians(45)
body = [(.452, .156), (.474, .203), (.592, .203), (.694, .098)]
hull_points = [(r, w * a, u * k) for r, u in body for k in (1, -1) for a in (1, -1) for w in (.066,)] + [(r, w * a, u * k) for r, u in ((.462, .150), (.480, .185), (.586, .185), (.676, .094)) for k in (1, -1) for a in (1, -1) for w in (.084,)]
spoke(P, hull_points, "FRAME", .005)
for a in (1, -1):                                                        # feet that clamp it onto the armour each side
    for k in (1, -1):
        spoke(P, [(r, a * w, k * u) for r, u in ((.478, .150), (.478, .196), (.540, .184), (.576, .130), (.576, .060), (.530, .060)) for w in (.07, .102)], "FRAME", .004)
        spoke_stud(P, .505, a * .093, k * .192, (.15, 0, k), .0075, .005)
for k in (1, -1):
    spoke(P, [(r, w, k * u) for r in (.489, .577) for w in (-.044, .044) for u in (.19, .2085)], "STEEL", .003)
    spoke(P, [(r, w, k * u) for r in (.497, .569) for w in (-.036, .036) for u in (.19, .2092)], "TRIM", 0)
    spoke(P, [(r, w, k * u) for r in (.501, .565) for w in (-.032, .032) for u in (.19, .2115)], "GLOW", .002)
    n = Vector((.105, 0, .102)).normalized()
    for a in (1, -1):
        spoke_stud(P, .645, a * .046, k * .1495, (n.x, 0, n.z * k), .009, .005, True)
spoke(P, [(r, w, u) for r in (.67, .7000) for w in (-.054, .054) for u in (-.066, .066)], "STEEL", .004)
spoke(P, [(r, w, u) for r in (.67, .7008) for w in (-.045, .045) for u in (-.057, .057)], "TRIM", 0)
spoke(P, [(r, w, u) for r in (.67, .7030) for w in (-.040, .040) for u in (-.052, .052)], "GLOW", .002)
finish("HoverRing", (0, 0, 0))
quarter = bpy.context.view_layer.objects.active

# ================================================================ a lobe, at the front
hull([(C + r, a * w, b * u) for r, w, u in ((.548, .188, .070), (.552, .176, .112), (.560, .150, .124), (.630, .104, .098), (.676, .086, .074), (.682, .078, .062), (.676, .094, .052), (.60, .160, .060)) for a in (1, -1) for b in (1, -1)], "HULL", .005)
for a in (1, -1):                                                        # a dark sunken cheek on each side
    hull([(C + r, a * w, b * u) for r, w, u in ((.575, .1780, .030), (.575, .150, .030), (.645, .1180, .030), (.645, .100, .030)) for b in (1, -1)], "TRIM", .003)
    for k in (1, -1):
        stud((C + .588, a * .112, k * .1135), (.30, 0, k), .010, .006, "STEEL", 6, True)
for k in (1, -1):                                                        # the clamp over it
    hull([(C + r, a * w, k * u) for r, w, u in ((.520, .052, .150), (.524, .050, .192), (.552, .048, .192), (.606, .044, .150), (.628, .040, .112), (.600, .048, .090)) for a in (1, -1)], "FRAME", .005)
    hull([(C + r, a * w, k * u) for r, w, u in ((.556, .032, .192), (.600, .030, .1590), (.552, .032, .180), (.596, .030, .147)) for a in (1, -1)], "TRIM", .002)
    for a in (1, -1):
        stud((C + .538, a * .036, k * .192), (0, 0, k), .0065, .004)
hull([(C + r, a * w, b * u) for r in (.66, .6835) for w, u in ((.068, .014), (.062, .020)) for a in (1, -1) for b in (1, -1)], "FRAME", .002)
hull([(C + r, a * .057, b * .0095) for r in (.66, .6870) for a in (1, -1) for b in (1, -1)], "GLOW", .002)
finish("HoverLobe", (0, 0, 0))
lobe = bpy.context.view_layer.objects.active

# ================================================================ the bracket
BACK, FACE = -.75, -.705                                                 # the block's side, and the plate's front
UP, MID = (-.664, .138), (-.558, 0)                                      # pivots (forward, up): on the plate, and on the ring


def slab(f0, f1, half_s, half_u, corner, mat, bevel=.004):
    hull([(f, a * s, b * u) for f in (f0, f1) for a in (-1, 1) for b in (-1, 1) for s, u in ((half_s, half_u - corner), (half_s - corner, half_u))], mat, bevel)


def eye(f, s, u, half, r, mat="FRAME", n=16):
    b = min(.004, half * .4)
    lathe([(-half, 0), (-half, r - b), (-half + b, r), (half - b, r), (half, r - b), (half, 0)], n, mat, place=lambda a, x, y: (f + x, s + a, u + y))


slab(BACK, -.728, .247, .240, .050, "FRAME")
slab(-.736, FACE, .238, .231, .056, "HULL", .006)
slab(-.712, -.698, .150, .190, .030, "FRAME", .004)
for a in (1, -1):
    for b in (1, -1):
        stud((FACE, a * .196, b * .168), (1, 0, 0), .015, .008, "STEEL", 6, True)
    hull([(f, a * s, u) for f in (-.731, -.712) for s in (.22, .2405) for u in (-.100, .100)], "HAZARD", .001)      # striped edges
    hull([(f, s, a * u) for f in (-.731, -.712) for s in (-.105, .105) for u in (.21, .2335)], "HAZARD", .001)
for k in (1, -1):                                                        # the same above and below
    for a in (1, -1):
        hull([(f, a * s, k * u) for s in (.118, .142) for f, u in ((-.70, .180), (-.70, .082), (-.664, .176), (-.640, .160), (-.632, .138), (-.642, .114), (-.664, .100))], "FRAME", .004)     # lugs on the plate
        # The links: thick white arms down to the ring's pivot, each with a sunken panel
        along = Vector((MID[0] - UP[0], MID[1] - UP[1])).normalized()
        out = Vector((-along.y, along.x))
        def link(d, o, s):
            return (UP[0] + along.x * d + out.x * o, a * s, k * (UP[1] + along.y * d + out.y * o))
        long = math.dist(UP, MID)
        hull([link(d, o, s) for d, w in ((0, .026), (.04, .024), (long - .04, .027), (long, .030)) for o in (-w, w) for s in (.086, .113)], "HULL", .005)
        hull([link(d, o, s) for d, w in ((.045, .011), (long - .052, .013)) for o in (-w, w) for s in (.105, .1145)], "TRIM", 0)
        eye(UP[0], a * .0995, k * UP[1], .0165, .033)
        for f, u, s in ((UP[0], UP[1], .142),):
            stud((f, a * s, k * u), (0, a, 0), .019, .009)
    eye(UP[0], 0, k * UP[1], .150 - .012, .0135, "STEEL")                # the cross shaft, with a collar in the middle
    eye(UP[0], 0, k * UP[1], .034, .022)
    # A damper from the collar down to the ring
    b = Vector((-.566, 0, k * .030))
    top = Vector((UP[0], 0, k * UP[1]))
    way = (b - top).normalized()
    rod(tuple(top), tuple(top + way * .062), .0165, 16, "FRAME")
    rod(tuple(top + way * .05), tuple(b), .0095, 12, "STEEL")
eye(MID[0], 0, 0, .118, .028, "STEEL", 20)                               # the ring's pivot: a thick barrel through all four links
for a in (1, -1):
    eye(MID[0], a * .1005, 0, .0185, .041, "FRAME", 24)
    stud((MID[0], a * .118, 0), (0, a, 0), .024, .010)
    hull([(f, a * s, u) for s in (.050, .078) for f, u in ((-.47, .100), (-.47, -.100), (-.530, .070), (-.530, -.070), (-.575, .034), (-.575, -.034), (-.595, .018), (-.595, -.018))], "FRAME", .004)   # lugs from the ring
eye(MID[0], 0, 0, .046, .037, "FRAME", 24)
eye(MID[0], 0, 0, .012, .0385, "AMBER", 24)
hull([(f, a * s, b * u) for a in (1, -1) for b in (1, -1) for f, s, u in ((-.44, .135, .205), (-.500, .135, .200), (-.526, .128, .150), (-.526, .128, .04), (-.44, .128, .04))], "FRAME", .005)        # the saddle over the ring
for b in (1, -1):
    for a in (1, -1):
        stud((-.470, a * .105, b * .2025), (0, 0, b), .010, .006, "STEEL", 6, True)
    hull([(f, s, b * u) for f in (-.492, -.448) for s in (-.062, .062) for u in (.19, .2065)], "TRIM", .002)
for a in (1, -1):                                                        # hoses
    tube(curve([(-.700, a * .165, -.085), (-.660, a * .178, -.092), (-.600, a * .205, -.060), (-.545, a * .212, -.015), (-.480, a * .190, -.005)], 4), .0095, 6, "RUBBER")
    tube(curve([(-.700, a * .160, .045), (-.665, a * .172, .050), (-.610, a * .190, .030), (-.555, a * .192, .012), (-.480, a * .170, .012)], 4), .0070, 6, "RUBBER")
    for u, r in ((-.085, .0145), (.045, .0115)):
        rod((-.704, a * (.165 if u < 0 else .160), u), (-.684, a * (.169 if u < 0 else .164), u - .002), r, 12, "STEEL")
finish("HoverMount", (0, 0, 0))
mount = bpy.context.view_layer.objects.active


# ================================================================ a third of the rotor, spinning round its own middle
def spin(r, t, u):
    return Vector((r * cos(t), r * sin(t), u))


ring([(.011, .374), (.015, .378), (.015, .385), (-.015, .385), (-.015, .378), (-.011, .374)], 60, "STEEL", 3, True, 0)
BLADES = 18
for i in range(BLADES // 3):
    t0 = (i - 2.5) * tau / BLADES
    rows = []
    for j in range(9):
        s = j / 8
        r = .100 + .277 * s
        mid = t0 + .95 * s ** .9                                         # swept back
        half = radians(13.5 - 3.5 * s)
        rise = .034 - .012 * s                                           # its front edge is high, its back edge low
        rows.append([(r, mid + half * a, rise * a + .004 * (1 - a * a)) for a in (-1, 0, 1)])
    sheet([[spin(r, t, u + .004) for r, t, u in row] for row in rows], [[spin(r, t, u - .004) for r, t, u in row] for row in rows], "FRAME", 0, False)
    edge = [[(r, t + d, u - (d / radians(13)) * .0) for d in (-radians(1.3), radians(.2))] for (r, t, u), *_ in rows[1:]]
    sheet([[spin(r, t, u + .0055) for r, t, u in row] for row in edge], [[spin(r, t, u - .0055) for r, t, u in row] for row in edge], "GLOW", 0, False)  # a hot trailing edge
ring([(.0, .112), (.0, .374)], 48, "PLASMA", 3, False, 0)                # build/plasma_swirl.gdshader
ring([(.046, .098), (.030, .118), (-.030, .118), (-.046, .098), (-.046, .060), (.046, .060)], 36, "FRAME", 3, True, 0)
for k in (1, -1):
    ring([(k * .040, .100), (k * .048, .096), (k * .062, .076), (k * .064, .070), (k * .064, .056), (k * .040, .056)], 36, "HULL", 3, True, 0)
    ring([(k * .060, .0555), (k * .0665, .0540), (k * .0700, .0490), (k * .0700, .0410), (k * .0600, .0385)], 30, "STEEL", 3, False, 0)
    ring([(k * .0645, .0390), (k * .0645, .0270)], 30, "GLOW", 3, False, 0)
    ring([(k * .060, .0285), (k * .0680, .0270), (k * .0690, .0230), (k * .0690, .0175), (k * .0600, .0165)], 30, "FRAME", 3, False, 0)
    ring([(k * .0655, .0168), (k * .0690, .0110), (k * .0700, .0)], 15, "GLOW", 3, False, 0)
    for i in (-.5, .5):
        t = i * tau / 6
        stud(spin(.085, t, k * .0562), Vector((cos(t) * .55, sin(t) * .55, k * .83)), .0085, .005, "STEEL", 6, True)
    for i in (-1, 0, 1):
        t = i * tau / 9
        rr = [spin(r, t + a * radians(6), k * u) for a in (-1, 1) for r, u in ((.108, .030), (.108, .044), (.121, .030), (.121, .018))]
        hull([tuple(p) for p in rr], "FRAME", 0)
finish("HoverRotor", (0, 0, 0))
rotor = bpy.context.view_layer.objects.active


def ghost(o, turn, middle=None):
    """Another copy of something, only so it shades what's beside it."""
    g = bpy.data.objects.new("OTHER_" + o.name, o.data)
    bpy.context.collection.objects.link(g)
    g.parent = quarter if middle is None else o
    g.rotation_euler = (0, 0, turn)
    y = -C if middle is None else 0
    g.location = (0 - (-sin(turn)) * y, y - cos(turn) * y, 0)            # turned round the disc's middle


for i in (1, 2, 3):
    ghost(quarter, i * tau / 4)
for i in (1, 3):
    ghost(lobe, i * tau / 4)
for i in (1, 2):
    ghost(rotor, i * tau / 3, 0)
save("hover.blend")
