"""Concepts for the other tiers' hoverblades -> art/concepts/hover1.blend, hover2, hover3 and hover5. The HB-04 (make_hover.py) is tier 4.

    blender -b --python tools/concept_hovers.py -- 1        (or 2, 3, 5)

These are for looking at, not for the game: they're whole, not in shares, and nothing's painted. (forward, side, up) in metres, as in make_hover.py.
Tier 5 fills the same 3x3 blocks as the HB-04, one high. Tiers 1 to 3 fill 2x2, so the block they're fixed to starts at -0.5.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from math import sin, cos, radians, tau

TIER = int(sys.argv[sys.argv.index("--") + 1])
C = {1: .070, 2: .060, 3: .046, 5: .060}[TIER]                           # the disc's middle
FRONT, SIDES, DIAGONALS = 0, (radians(90), radians(-90)), [radians(a) for a in (45, -45, 135, -135)]


def spot(r, t, u, w=0.0):
    """r out from the disc's middle in the direction t (0 is the front), and w across that."""
    return (C + r * cos(t) - w * sin(t), r * sin(t) + w * cos(t), u)


def band(profile, n, mat, closed=True):
    """A whole ring. Profile: (up, radius)."""
    return lathe(profile, n, mat, closed, place=lambda a, x, y: (C + y, x, a))


def both(points):
    return points + [(r, -u) for r, u in reversed(points)]


def around(profile, t0, t1, n, mat, bevel=0.0):
    """An outline of (radius, up) swept round the disc, with ends."""
    bm = bmesh.new()
    rows = [[bm.verts.new(at(spot(r, t0 + (t1 - t0) * i / n, u))) for r, u in profile] for i in range(n + 1)]
    m = len(profile)
    for a, b in zip(rows, rows[1:]):
        for k in range(m):
            bm.faces.new((a[k], a[(k + 1) % m], b[(k + 1) % m], b[k]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1])
    mesh(bm, mat, bevel)


def spoke(t, points, mat, bevel=.004):
    """Points as (out from the middle, across, up), in the direction t."""
    hull([spot(r, t, u, w) for r, w, u in points], mat, bevel)


def block(t, r, w, u, mat, bevel=.002):
    """From and to, each way. Across and up are either side of the middle if there's only one number."""
    w, u = ((-x, x) if not isinstance(x, tuple) else x for x in (w, u))
    spoke(t, [(a, b, c) for a in r for b in w for c in u], mat, bevel)


def knob(t, r, w, u, n, size=.008, h=.005, socket=True):
    a, b = Vector((cos(t), sin(t), 0)), Vector((-sin(t), cos(t), 0))
    stud(spot(r, t, u, w), a * n[0] + b * n[1] + Vector((0, 0, n[2])), size, h, "STEEL", 6, socket)


def lamp(t, r, w, u, k, frame=.008):
    """A light lying flat on something, facing up (k 1) or down (-1), with a rim round it."""
    block(t, (r[0] - frame, r[1] + frame), w + frame, tuple(sorted((k * (u - .012), k * (u + .003)))), "STEEL", .002)
    block(t, r, w, tuple(sorted((k * (u - .012), k * (u + .0055)))), "GLOW", .0015)


def end_lamp(t, r, w, u, frame=.008, mat="GLOW", middle=0.0):
    """The same, facing out."""
    block(t, (r - .02, r), w + frame, (middle - u - frame, middle + u + frame), "STEEL", .003)
    block(t, (r - .02, r + .003), w, (middle - u, middle + u), mat, .0015)


def letters(words, size, r, t, u, mat="TRIM"):
    """Lying on top, read from outside."""
    c = bpy.data.curves.new("letters", "FONT")
    c.font = bpy.data.fonts.load(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), check_existing=True)
    c.body, c.size, c.align_x, c.align_y, c.extrude = words, size, "CENTER", "CENTER", .0006
    o = bpy.data.objects.new("letters", c)
    bpy.context.collection.objects.link(o)
    f, s, up = spot(r, t, u)
    o.location, o.rotation_euler = at((f, s, up)), (0, 0, t)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o)
    me.transform(o.matrix_world)
    me.materials.clear()
    me.materials.append(mats[mat])
    bpy.data.objects.remove(o)
    p = bpy.data.objects.new("letters", me)
    bpy.context.collection.objects.link(p)
    part_kit.pieces.append(p)


def rotor(blades, r0, r1, sweep, wide, rise, u=0.0, way=1, hot=1.3, thick=.004, steps=8):
    """`sweep`: how far round they lean back. `wide`: degrees across, half, at the hub and the tip. `hot`: how wide the lit back edge is."""
    for i in range(blades):
        rows = []
        for j in range(steps + 1):
            s = j / steps
            mid, half = i * tau / blades + sweep * s ** .9, radians(wide[0] + (wide[1] - wide[0]) * s)
            rows.append([(r0 + (r1 - r0) * s, mid + half * a, u + (rise * (1 - .35 * s)) * a + thick * (1 - a * a)) for a in (-1, 0, 1)])
        def lay(grid, up):
            return [[spot(r, t * way, q + up) for r, t, q in row] for row in grid]
        sheet(lay(rows, thick), lay(rows, -thick), "FRAME", 0, False)
        if hot:
            edge = [[(r, t + d, q) for d in (-radians(hot), radians(.2))] for (r, t, q), *_ in rows[1:]]
            sheet(lay(edge, thick + .0015), lay(edge, -thick - .0015), "GLOW", 0, False)


def hub(r, h, lights, spike=0.0):
    band([(h * .72, r * .84), (h * .5, r), (-h * .5, r), (-h * .72, r * .84), (-h * .72, r * .4), (h * .72, r * .4)], 36, "FRAME")
    for k in (1, -1):
        band([(k * h * .60, r * .86), (k * h * .74, r * .82), (k * h * .95, r * .64), (k * h, r * .58), (k * h, r * .44), (k * h * .6, r * .44)], 36, "HULL")
        band([(k * h * .93, r * .46), (k * h * 1.05, r * .44), (k * h * 1.09, r * .39), (k * h * 1.09, r * .33), (k * h * .93, r * .31)], 30, "STEEL")
        if lights > 1:
            band([(k * h * 1.0, r * .325), (k * h * 1.0, r * .22)], 30, "GLOW", False)
        band([(k * h * .93, r * .24), (k * h * 1.06, r * .22), (k * h * 1.08, r * .15), (k * h * .93, r * .135)], 24, "FRAME")
        band([(k * h * 1.02, r * .14), (k * h * (1.08 + spike), r * .08 if not spike else r * .05), (k * h * (1.09 + spike), 0)], 15, "GLOW" if not spike else "STEEL", False)
        for i in range(6):
            t = (i + .5) * tau / 6
            knob(t, r * .73, 0, k * h * .85, (.5, 0, k * .85), r * .06, .004)


def armour(outline, t0, t1, mats_="SHELL", under=True, n=12):
    for k in ((1, -1) if under else (1,)):
        around([(r, k * u) for r, u in outline], radians(t0), radians(t1), n, mats_)


def eye(f, s, u, half, r, mat="FRAME", n=20):
    b = min(.004, half * .4)
    lathe([(-half, 0), (-half, r - b), (-half + b, r), (half - b, r), (half, r - b), (half, 0)], n, mat, place=lambda a, x, y: (f + x, s + a, u + y))


def slab(f0, f1, half_s, half_u, corner, mat, bevel=.004):
    hull([(f, a * s, b * u) for f in (f0, f1) for a in (-1, 1) for b in (-1, 1) for s, u in ((half_s, half_u - corner), (half_s - corner, half_u))], mat, bevel)


def plate(back, s, u, corner, stripes):
    """What bolts onto the block. Gives its front."""
    slab(back, back + .020, s, u, corner, "FRAME", .003)
    slab(back + .012, back + .036, s - .008, u - .008, corner, "HULL", .004)
    slab(back + .030, back + .042, s * .62, u * .78, corner * .6, "FRAME", .003)
    for a in (1, -1):
        for b in (1, -1):
            stud((back + .036, a * s * .80, b * u * .72), (1, 0, 0), .012, .007, "STEEL", 6, True)
        if stripes:
            hull([(f, a * q, w) for f in (back + .016, back + .031) for q in (s - .022, s - .0055) for w in (-u * .42, u * .42)], "HAZARD", .001)
    return back + .042


def link(a, b, s, wide, half, mat="HULL", sunk=True):
    """An arm from a to b, both (forward, up), at s to the side."""
    a, b = Vector(a), Vector(b)
    along = (b - a).normalized()
    out = Vector((-along.y, along.x))
    q = lambda d, o, x: (a.x + along.x * d + out.x * o, x, a.y + along.y * d + out.y * o)
    long = (b - a).length
    hull([q(d, o, x) for d in (0, long) for o in (-wide, wide) for x in (s - half, s + half)], mat, .004)
    if sunk:
        for k in (1, -1):
            hull([q(d, o, s + k * x) for d in (long * .28, long * .72) for o in (-wide * .45, wide * .45) for x in (half - .006, half + .0015)], "TRIM", 0)


def hose(points, r=.007):
    for a in (1, -1):
        tube(curve([(f, a * s, u) for f, s, u in points], 4), r, 8, "RUBBER")


# ================================================================ tier 1: bare and simple. An open ring with bolted covers, and six broad paddles
if TIER == 1:
    IN, OUT = .300, .372
    band([(u, r) for r, u in both([(IN, .040), (IN + .010, .070), (IN + .022, .078), (OUT - .022, .078), (OUT, .055), (OUT, .020)])], 72, "FRAME")
    band([(k * .030, OUT + .003) for k in (1, -1)] + [(-.030, OUT - .01), (.030, OUT - .01)], 72, "STEEL")
    for a in (0, 90, 180, 270):                                          # four covers, with the frame bare between them
        if a != 180:
            armour([(IN + .016, .070), (IN + .016, .092), (IN + .022, .098), (OUT - .018, .098), (OUT + .012, .068), (OUT + .012, .036), (OUT - .004, .036)], a - 31, a + 31)
        else:
            for x in (-31, 14):
                armour([(IN + .016, .070), (IN + .016, .092), (IN + .022, .098), (OUT - .018, .098), (OUT + .012, .068), (OUT + .012, .036), (OUT - .004, .036)], a + x, a + x + 17, n=5)
        for x in (-26, 26):
            for k in (1, -1):
                knob(radians(a + x), .336, 0, k * .098, (0, 0, k), .0085, .005)
    for t in DIAGONALS:                                                  # a strap over each gap
        block(t, (IN + .008, OUT + .006), .024, .090, "FRAME", .004)
        for k in (1, -1):
            block(t, (IN + .026, OUT - .022), .012, (min(k * .08, k * .093), max(k * .08, k * .093)), "STEEL", .002)
    for t in DIAGONALS[:2]:                                              # its only lights outside
        end_lamp(t, OUT + .014, .015, .030, .006)
    for t in (radians(a) for a in (0, 90, 180, 270)):                    # and a short bar in the bore below each cover
        block(t, (IN - .004, IN + .01), .030, .016, "TRIM", 0)
        block(t, (IN - .0065, IN + .01), .022, .007, "GLOW", 0)
    block(FRONT, (OUT, OUT + .030), .085, .030, "FRAME", .006)           # a plain bumper
    block(FRONT, (OUT, OUT + .036), .060, .016, "RUBBER", .004)
    letters("HB-01", .026, .337, radians(-15), .0985)
    letters("HB-01", .026, .337, radians(90), .0985)
    letters("HB-01", .026, .337, radians(-90), .0985)
    for i in range(3):                                                   # struts that hold the hub, under the blades
        t = radians(60 + i * 120)
        block(t, (.06, IN + .01), .010, (-.052, -.034), "STEEL", .003)
    rotor(6, .060, .290, .30, (25, 14), .034, .008, 1, 0.0, .0045, 6)
    for i in range(6):                                                   # a light on each tip
        t = i * tau / 6 + .30
        block(t, (.262, .292), .012, (.004, .018), "GLOW", .001)
    hub(.074, .046, 1)
    face = plate(-.5, .165, .125, .034, False)
    back = C - OUT
    for a in (1, -1):                                                    # one short thick arm
        hull([(f, a * s, u) for s in (.040, .062) for f, u in ((face - .005, .058), (face - .005, -.058), (face + .050, .026), (face + .050, -.026))], "FRAME", .004)
        stud((face + .032, a * .062, 0), (0, a, 0), .015, .007)
    link((face + .032, 0), (back + .012, 0), 0, .028, .036)
    eye(face + .032, 0, 0, .060, .014, "STEEL")
    hull([(f, s, u) for s in (-.075, .075) for f, u in ((back - .014, .040), (back - .014, -.040), (back + .030, .096), (back + .030, -.096), (back + .060, .096), (back + .060, -.096))], "FRAME", .005)
    hose([(face - .004, .105, -.05), (face + .040, .118, -.055), (back - .020, .120, -.030), (back + .030, .110, -.02)])

# ================================================================ tier 2: covered all round, with bumpers, a lit rim and nine swept blades
elif TIER == 2:
    IN, OUT = .312, .396
    band([(u, r) for r, u in both([(IN, .040), (IN + .016, .100), (IN + .024, .104), (IN + .026, .094), (IN + .036, .094), (IN + .038, .108), (OUT - .020, .108), (OUT - .010, .080), (OUT - .010, .020)])], 80, "FRAME")
    for k in (1, -1):
        band([(k * .094, IN + .0265), (k * .1040, IN + .027), (k * .1040, IN + .0345), (k * .094, IN + .035)], 80, "GLOW", False)
    for a in range(0, 360, 60):                                          # six covers
        armour([(IN + .040, .100), (IN + .040, .121), (IN + .046, .126), (OUT - .022, .120), (OUT + .008, .086), (OUT + .010, .080), (OUT + .010, .026), (OUT - .014, .026)], a + 2, a + 58)
        for x in (8, 52):
            for k in (1, -1):
                knob(radians(a + x), OUT - .040, 0, k * .1225, (.16, 0, k), .0075, .005)
        for x in (12, 30, 48):                                           # ribs in the slot
            block(radians(a + x), (OUT - .014, OUT + .002), .010, .027, "TRIM", 0)
    for t in DIAGONALS:                                                  # clamps, with a light on top
        spoke(t, [(r, a * w, k * u) for r, u in ((IN + .030, .110), (IN + .040, .140), (OUT - .006, .140), (OUT + .034, .080)) for w in (.036,) for a in (1, -1) for k in (1, -1)], "FRAME", .005)
        for k in (1, -1):
            lamp(t, (IN + .050, OUT - .018), .016, .140, k, .006)
            knob(t, OUT + .013, 0, k * .1125, (.75, 0, k * .5), .0075, .005)
    for t in (FRONT, *SIDES):                                            # bumpers: low wedges, with a slit of light
        spoke(t, [(r, a * w, k * u) for r, w, u in ((OUT - .01, .108, .062), (OUT + .004, .090, .080), (OUT + .034, .056, .056), (OUT + .038, .050, .034)) for a in (1, -1) for k in (1, -1)], "HULL", .005)
        block(t, (OUT + .02, OUT + .0395), .042, .015, "FRAME", .002)
        block(t, (OUT + .02, OUT + .0420), .034, .006, "GLOW", .001)
        for a in (1, -1):
            knob(t, OUT + .013, a * .067, .072, (.55, 0, 1), .007, .004)
    for i in range(12):                                                  # lights in the bore
        t = radians(15 + i * 30)
        if i % 2:
            block(t, (IN + .001, IN + .02), .012, .026, "TRIM", 0)
            block(t, (IN - .0012, IN + .02), .006, .018, "GLOW", 0)
        else:
            for u in (-.018, 0, .018):
                block(t, (IN - .0005, IN + .02), .028, (u - .004, u + .004), "TRIM", 0)
    for t in (22, -22 + 360, 90 + 22, -90 - 22):
        letters("HB-02", .027, .371, radians(t), .1255)
    rotor(9, .072, .300, .55, (17, 10.5), .034, 0, 1, 1.5)
    hub(.082, .056, 2)
    face = plate(-.5, .185, .150, .038, True)
    back = C - OUT
    for a in (1, -1):                                                    # two arms, above each other's ends
        for k in (1, -1):
            hull([(f, a * s, k * u) for s in (.082, .100) for f, u in ((face - .005, .096), (face - .005, .020), (face + .034, .080), (face + .034, .040))], "FRAME", .003)
            link((face + .018, k * .060), (back - .012, k * .022), a * .068, .017, .011, sunk=False)
            stud((face + .018, a * .100, k * .060), (0, a, 0), .013, .006)
    for k in (1, -1):
        eye(face + .018, 0, k * .060, .098, .010, "STEEL")
    eye(back - .012, 0, 0, .088, .024, "STEEL")
    eye(back - .012, 0, 0, .034, .030, "FRAME")
    hull([(f, s, u) for s in (-.105, .105) for f, u in ((back - .002, .050), (back - .002, -.050), (back + .022, .130), (back + .022, -.130), (back + .070, .134), (back + .070, -.134))], "FRAME", .005)
    hose([(face - .004, .125, -.06), (face + .030, .142, -.064), (back - .010, .148, -.035), (back + .030, .135, -.01)])
    hose([(face - .004, .125, .05), (face + .030, .138, .054), (back - .010, .140, .030), (back + .030, .125, .01)], .0055)

# ================================================================ tier 3: pods at the corners, clamped lobes, louvres, and twelve blades. The HB-04 in the making
elif TIER == 3:
    IN, OUT = .310, .412
    band([(u, r) for r, u in both([(IN, .035), (IN + .020, .124), (IN + .026, .129), (IN + .029, .116), (IN + .042, .116), (IN + .042, .134), (IN + .056, .138), (OUT - .022, .112), (OUT - .022, .02)])], 88, "FRAME")
    for k in (1, -1):
        band([(k * .116, IN + .030), (k * .1295, IN + .0305), (k * .1295, IN + .0405), (k * .116, IN + .041)], 88, "GLOW", False)
    for q in (0, 90, 180, 270):
        armour([(IN + .046, .126), (IN + .046, .149), (IN + .050, .153), (OUT - .022, .143), (OUT, .108), (OUT + .002, .100), (OUT + .002, .034), (OUT - .008, .027), (OUT - .030, .027), (OUT - .030, .110)], q - 33, q + 33)
        for x in (-30, -12, 12, 30):
            for k in (1, -1):
                knob(radians(q + x), OUT - .010, 0, k * .1260, (.82, 0, k * .57), .0068, .004)
        for i in range(8):
            block(radians(q - 30 + i * 60 / 7), (OUT - .034, OUT - .012), .009, .028, "TRIM", 0)
    for t in DIAGONALS:                                                  # pods
        spoke(t, [(r, a * w, k * u) for r, u in ((IN + .044, .124), (IN + .058, .165), (OUT + .012, .165), (OUT + .100, .076)) for w in (.048,) for a in (1, -1) for k in (1, -1)]
              + [(r, a * .062, k * u) for r, u in ((IN + .050, .118), (IN + .064, .150), (OUT + .008, .150), (OUT + .086, .072)) for a in (1, -1) for k in (1, -1)], "FRAME", .004)
        for k in (1, -1):
            lamp(t, (IN + .072, OUT + .000), .022, .165, k, .007)
            for a in (1, -1):
                spoke(t, [(r, a * w, k * u) for r, u in ((IN + .058, .118), (IN + .058, .155), (OUT - .018, .147), (OUT + .006, .104), (OUT + .006, .05), (OUT - .03, .05)) for w in (.052, .076)], "FRAME", .003)
                knob(t, OUT + .060, a * .033, k * .1175, (.71, 0, k * .7), .007, .004)
        end_lamp(t, OUT + .103, .027, .036, .009)
    for t in (FRONT, *SIDES):                                            # lobes, each clamped
        spoke(t, [(r, a * w, k * u) for r, w, u in ((OUT - .014, .138, .054), (OUT - .010, .128, .086), (OUT - .004, .108, .096), (OUT + .020, .074, .078), (OUT + .034, .058, .054), (OUT + .037, .054, .044), (OUT + .034, .066, .036)) for a in (1, -1) for k in (1, -1)], "HULL", .004)
        for a in (1, -1):
            spoke(t, [(r, a * w, k * .022) for r, w in ((OUT - .002, .1290), (OUT - .002, .110), (OUT + .024, .0830), (OUT + .024, .070)) for k in (1, -1)], "TRIM", .002)
            for k in (1, -1):
                knob(t, OUT + .004, a * .082, k * .0905, (.55, 0, k), .0075, .005)
        for k in (1, -1):
            spoke(t, [(r, a * w, k * u) for r, w, u in ((OUT - .034, .036, .115), (OUT - .032, .035, .154), (OUT - .012, .034, .153), (OUT + .018, .031, .115), (OUT + .026, .028, .084), (OUT + .012, .033, .070)) for a in (1, -1)], "FRAME", .004)
            spoke(t, [(r, a * w, k * u) for r, w, u in ((OUT - .010, .022, .1530), (OUT + .014, .020, .1225), (OUT - .013, .022, .143), (OUT + .010, .020, .112)) for a in (1, -1)], "TRIM", .0015)
        block(t, (OUT + .02, OUT + .0385), .044, .014, "FRAME", .002)
        block(t, (OUT + .02, OUT + .0410), .037, .0065, "GLOW", .001)
    lean = math.atan2(.020, .089)
    for i in range(16):                                                  # lights up the bore's slope, and louvres
        t = radians(11.25 + i * 22.5)
        for k in (1, -1):
            wall = lambda a, w, d: (IN + .020 * a - d * cos(lean), w, k * (.035 + .089 * a + d * sin(lean)))
            if i % 2:
                spoke(t, [wall(a, w, d) for a in (.14, .88) for w in (-.015, .015) for d in (-.004, .003)], "TRIM", 0)
                spoke(t, [wall(a, w, d) for a in (.26, .76) for w in (-.0075, .0075) for d in (0, .005)], "GLOW", 0)
            else:
                for a in (.28, .51, .74):
                    spoke(t, [wall(a + b, w, d) for b in (-.06, .06) for w in (-.028, .028) for d in (-.004, .002)], "TRIM", 0)
    for t in (21, 339, 111, 249, 69, 291):
        letters("HB-03", .025, .379, radians(t), .1500)
    rotor(12, .078, .298, .75, (14.5, 9.5), .034, 0, 1, 1.5)
    band([(.012, .299), (.012, .306), (-.012, .306), (-.012, .299)], 72, "STEEL")
    hub(.088, .062, 2)
    face = plate(-.5, .205, .180, .042, True)
    back = C - OUT
    for a in (1, -1):
        for k in (1, -1):
            hull([(f, a * s, k * u) for s in (.096, .115) for f, u in ((face - .005, .138), (face - .005, .050), (face + .026, .118), (face + .034, .096), (face + .026, .072))], "FRAME", .003)
            link((face + .016, k * .095), (back - .018, 0), a * .080, .019, .012)
            stud((face + .016, a * .115, k * .095), (0, a, 0), .014, .007)
        eye(back - .018, a * .081, 0, .015, .031, "FRAME", 24)
        stud((back - .018, a * .096, 0), (0, a, 0), .018, .008)
        hull([(f, a * s, k * u) for s in (.040, .062) for k in (1, -1) for f, u in ((back + .03, .07), (back - .010, .046), (back - .040, .020))], "FRAME", .003)
    for k in (1, -1):
        eye(face + .016, 0, k * .095, .113, .010, "STEEL")
    eye(back - .018, 0, 0, .092, .021, "STEEL")
    eye(back - .018, 0, 0, .009, .0285, "AMBER", 24)
    hull([(f, a * s, b * u) for a in (1, -1) for b in (1, -1) for f, s, u in ((back + .080, .108, .166), (back + .030, .108, .163), (back + .008, .102, .122), (back + .008, .102, .036), (back + .080, .102, .036))], "FRAME", .004)
    hose([(face - .004, .135, -.07), (face + .026, .150, -.075), (back - .006, .162, -.045), (back + .040, .150, -.01)])
    hose([(face - .004, .135, .045), (face + .026, .145, .050), (back - .006, .150, .030), (back + .040, .140, .012)], .0055)

# ================================================================ tier 5: the HB-04, meaner. Two rotors, a split prow, fins swept back, a double lit rim and amber breathers
else:
    IN, OUT = .398, .572
    band([(u, r) for r, u in both([(.398, .040), (.420, .150), (.424, .166), (.4275, .166), (.4275, .150), (.4395, .150), (.4395, .176), (.4440, .180), (.4475, .180), (.4475, .164), (.4555, .164), (.4555, .184), (.462, .190), (.472, .190), (.535, .150), (.535, .030)])], 112, "FRAME")
    for k in (1, -1):                                                    # two lit rims, one inside the other
        band([(k * .150, .4285), (k * .1665, .4290), (k * .1665, .4385), (k * .150, .4390)], 112, "GLOW", False)
        band([(k * .164, .4482), (k * .1810, .4486), (k * .1810, .4545), (k * .164, .4550)], 112, "GLOW", False)
    lean = math.atan2(.022, .110)
    for i in range(24):                                                  # the bore: twice as many lights, leaning the way it spins
        t = radians(7.5 + i * 15)
        for k in (1, -1):
            wall = lambda a, w, d: (IN + .022 * a - d * cos(lean), w + (a - .5) * .030 * k, k * (.040 + .110 * a + d * sin(lean)))
            if i % 2:
                spoke(t, [wall(a, w, d) for a in (.10, .90) for w in (-.017, .017) for d in (-.005, .0045)], "FRAME", 0)
                spoke(t, [wall(a, w, d) for a in (.20, .80) for w in (-.0085, .0085) for d in (0, .0065)], "GLOW", 0)
            else:
                for a in (.26, .51, .76):
                    spoke(t, [wall(a + b, w, d) for b in (-.055, .055) for w in (-.028, .028) for d in (-.005, .002)], "TRIM", 0)
    for q in (0, 90, 180, 270):
        armour([(.460, .170), (.460, .197), (.465, .202), (.532, .190), (.566, .148), (.572, .136), (.572, .052), (.560, .040), (.530, .040), (.530, .150)], q - 34, q + 34)
        for x in (-31, 31):
            for k in (1, -1):
                knob(radians(q + x), .553, 0, k * .1680, (.78, 0, k * .62), .0085, .005)
        for x in (-22.5, 22.5):                                          # a breather each side of every lobe: amber, deep in a dark frame
            t = radians(q + x)
            if q == 180:
                continue
            spoke(t, [(r, a * w, k * u) for r, w, u in ((.540, .070, .100), (.578, .070, .092), (.590, .058, .070)) for a in (1, -1) for k in (1, -1)], "FRAME", .004)
            block(t, (.55, .5915), .050, .055, "TRIM", 0)
            for i in range(5):
                block(t, (.55, .5935), (-.044 + i * .0190, -.032 + i * .0190), .049, "AMBER", 0)
    # The crown: teeth leaning back round the rim, above and below
    for i in range(24):
        a = -82.5 + i * 15 + 7.5
        if min(abs((a - p + 180) % 360 - 180) for p in (45, 135, 225, 315, 180)) < 11 or min(abs((a - p + 180) % 360 - 180) for p in (0, 90, 270)) < 18:
            continue
        for k in (1, -1):
            t = radians(a)
            spoke(t, [(.470, -.030, k * .196), (.545, -.036, k * .176), (.470, .020, k * .196), (.545, .016, k * .176), (.478, .024, k * .222), (.524, .024, k * .211), (.478, .034, k * .218), (.524, .034, k * .206), (.474, .036, k * .196), (.540, .036, k * .176)], "HULL", .003)
    # Heavy pods, with a light in the end of each: blue at the front, amber at the back
    for t in DIAGONALS:
        front = abs(t) < radians(90)
        spoke(t, [(r, w * a, u * k) for r, u in ((.452, .160), (.474, .215), (.600, .215), (.722, .098)) for w in (.066,) for a in (1, -1) for k in (1, -1)]
              + [(r, w * a, u * k) for r, u in ((.462, .155), (.480, .196), (.592, .196), (.704, .092)) for w in (.086,) for a in (1, -1) for k in (1, -1)], "FRAME", .005)
        for k in (1, -1):
            lamp(t, (.500, .572), .034, .215, k, .009)
            for a in (1, -1):                                            # the feet that clamp it on
                spoke(t, [(r, a * w, k * u) for r, u in ((.474, .158), (.474, .206), (.540, .194), (.580, .140), (.580, .06), (.53, .06)) for w in (.072, .106)], "FRAME", .004)
                knob(t, .503, a * .096, k * .2015, (.18, 0, k), .008, .005)
            block(t, (.640, .690), .040, tuple(sorted((k * .12, k * .150))), "TRIM", .002)
        end_lamp(t, .7255, .038, .050, .012, "GLOW" if front else "AMBER")
    # The prow: two fangs with a light between them
    for a in (1, -1):
        for k in (1, -1):
            hull([(C + r, a * w, k * u) for r, w, u in ((.545, .024, .030), (.545, .200, .030), (.552, .024, .128), (.552, .186, .118), (.585, .160, .100), (.585, .172, .030), (.640, .020, .098), (.640, .118, .084), (.640, .132, .026),
                  (.684, .020, .044), (.684, .062, .040), (.686, .020, .022), (.686, .068, .020))], "HULL", .004)
            stud((C + .600, a * .110, k * .1035), (.35, 0, k), .010, .006, "STEEL", 6, True)
        hull([(C + r, a * w, u) for u in (-.012, .012) for r, w in ((.56, .05), (.56, .186), (.600, .170), (.645, .134), (.687, .075), (.687, .03))], "GLOW", .001)
        hull([(C + r, a * w, u) for u in (-.034, .034) for r, w in ((.55, .02), (.55, .176), (.590, .160), (.635, .118), (.674, .062), (.674, .02))], "FRAME", .001)
    for k in (1, -1):
        hull([(C + r, a * w, k * u) for r, w, u in ((.505, .052, .165), (.510, .048, .218), (.556, .046, .212), (.625, .036, .140), (.672, .026, .070), (.676, .024, .034), (.600, .040, .034)) for a in (1, -1)], "FRAME", .005)
        hull([(C + r, a * w, k * u) for r, w, u in ((.560, .028, .2095), (.622, .022, .1465), (.555, .028, .196), (.616, .022, .133)) for a in (1, -1)], "AMBER", .002)
        for i in range(3):
            q = (i + .7) / 4
            hull([(C + .560 + .062 * (q + d), a * .032, k * (.2115 - .063 * (q + d) + e)) for d in (0, .10) for e in (-.012, .003) for a in (1, -1)], "FRAME", 0)
    # The sides: shoulders swept back into a fin
    for side in (1, -1):
        t = radians(90) * side
        b = side                                                         # which way across is backward
        for k in (1, -1):
            spoke(t, [(.545, b * -.150, k * .030), (.548, b * -.140, k * .108), (.545, b * .200, k * .030), (.548, b * .190, k * .112), (.590, b * -.110, k * .094), (.590, b * .196, k * .096), (.640, b * -.050, k * .082), (.640, b * .206, k * .084),
                      (.676, b * .030, k * .060), (.680, b * .222, k * .062), (.684, b * .040, k * .022), (.688, b * .262, k * .024), (.660, b * .286, k * .022), (.660, b * .270, k * .054), (.600, b * .244, k * .024)], "HULL", .004)
            spoke(t, [(r, w * a, k * u) for r, w, u in ((.505, .046, .165), (.510, .043, .214), (.552, .041, .208), (.612, .036, .130), (.640, .032, .090), (.600, .040, .070)) for a in (1, -1)], "FRAME", .005)
            spoke(t, [(r, w * a, k * u) for r, w, u in ((.556, .026, .2035), (.606, .024, .1395), (.552, .026, .190), (.602, .024, .126)) for a in (1, -1)], "TRIM", .002)
            for r, w, u in ((.606, -.066, .0930), (.606, .150, .0960), (.650, .190, .0830)):
                knob(t, r, b * w, k * u, (.25, 0, k), .009, .006)
        spoke(t, [(r, b * w, u) for u in (-.034, .034) for r, w in ((.55, -.130), (.55, .20), (.600, -.090), (.668, .036), (.674, .236), (.650, .262))], "FRAME", .001)
        spoke(t, [(r, b * w, u) for u in (-.011, .011) for r, w in ((.56, -.1385), (.56, .1), (.602, -.098), (.6785, .032), (.6830, .200), (.64, .200))], "GLOW", .001)
    for q in (0, 90, 270):
        for x in (17, -17):
            letters("HB-05", .027, .500, radians(q + x), .1985)
    band([(0, .118), (0, .372)], 72, "PLASMA", False)
    rotor(15, .118, .372, .85, (14.5, 8.5), .030, .030, 1, 1.3)
    rotor(15, .118, .372, .85, (14.5, 8.5), .030, -.036, -1, 1.3)
    for u in (.030, -.036):
        band([(u + .010, .374), (u + .013, .378), (u + .013, .386), (u - .013, .386), (u - .013, .378), (u - .010, .374)], 90, "STEEL")
    hub(.128, .088, 2, .22)
    with bpy.data.libraries.load(os.path.join(part_kit.ROOT, "art", "hover.blend")) as (_, wanted):
        wanted.objects = ["HoverMount"]                                  # the same bracket
    bracket = wanted.objects[0]
    bpy.context.collection.objects.link(bracket)
    for i, m in enumerate(bracket.data.materials):
        bracket.data.materials[i] = mats[m.name.split(".")[0]]
    part_kit.pieces.append(bracket)
    for a in (1, -1):                                                    # with braces out to the ring
        for k in (1, -1):
            rod((-.705, a * .196, k * .100), (-.440, a * .275, k * .100), .014, 12, "STEEL")
            rod((-.690, a * .2005, k * .100), (-.600, a * .2300, k * .100), .021, 14, "FRAME")
os.makedirs(os.path.join(part_kit.ROOT, "art", "concepts"), exist_ok=True)
finish("Hover%d" % TIER, (0, 0, 0))
v = [x.co for x in bpy.context.view_layer.objects.active.data.vertices]
print("SPACE forward %.3f to %.3f, side %.3f, up %.3f, beside the block %.3f" % (-max(p.y for p in v), -min(p.y for p in v), max(abs(p.x) for p in v), max(abs(p.z) for p in v), max(abs(p.x) + p.y for p in v if p.y < (.70 if TIER == 5 else .45))))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(part_kit.ROOT, "art", "concepts", "hover%d.blend" % TIER), compress=True)
