"""Models the breakers' scrap: pieces cut and torn off the freighter -> art/wreck_scrap.blend, and what there is to hit of each ->
maps/scrap.json.

    blender -b --python tools/make_scrap.py          (REPLACES both)

Then tools/bake_wreck.py paints it, and tools/export_wreck.py takes it into the game, where RCWreck.heap() piles it up. All painted
as one, Scrap, and each of these taken out of it:

    ScrapSlab       a slab of hull, 9 x 6 m and 0.6 thick, torn off at x 9. Its outside's up, at y 0
    ScrapCurl       one plate, 6 m wide and 7 long, that curled up as it tore. It lies along x
    ScrapCorner     floor and wall together, 7 x 5 x 6, with what was behind the lining
    ScrapGirder     10 m of girder, bent, along x
    ScrapRib        one of the hold's ribs, curved, 11 m from end to end along x, standing up
    ScrapDuct       6 m of an eight-sided duct along x, 2.6 m through
    ScrapMound      offcuts in a heap, 13 x 10.4 m and 2.6 high: what the others are stuck in
    ScrapPlates     plates cut to size and stacked, 9 x 3.4 x 6 (long, high, wide)
    ScrapBits       offcuts lying about on the ground, 8 m across. There's nothing to hit
Each one's 0 is where it stands: at one end for those along x, in the middle for the last three.
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_cargo import *
import make_wreck as wreck

HIT = {}                                                                  # each piece's solids, by their corners
now = [""]


def solid_(points):
    HIT.setdefault(now[0], []).append([round(v, 2) for p in points for v in p])


def raw(f, x, s, d):
    return tuple(f.o + f.x * x + f.s * s + f.d * d)


def block(f, x0, x1, s0, s1, d0, d1):
    solid_([raw(f, x, s, d) for x in (x0, x1) for s in (s0, s1) for d in (d0, d1)])


def both(o, x, s, d):
    """A face to lay plates on. Tears are looked up along s, which mustn't go below 0 there."""
    f = Flat(o, x, s, d)
    f.start = 12.0
    return f


def panel(o, x, s, d, long, wide, seed, looks, torn=True, thick=.6, under="LINING"):
    """A piece of the hull: plates outside, a frame behind them and some of the lining still on it. `d` is outwards."""
    r = random.Random(seed)
    top = both(o, x, s, d)
    back = both(Vector(o) - Vector(d) * thick, x, s, -Vector(d))
    h = wide / 2
    tear = Tear(long - .9, .8, 1.1, seed) if torn else None
    rows = 2 if wide < 5.5 else 3
    k = 0
    for i in range(rows):                                                 # plates, in rows of uneven lengths
        s0, s1 = -h + wide * i / rows, -h + wide * (i + 1) / rows
        shift = r.uniform(-.9, .8)
        cut_ = r.uniform(.32, .62) * long
        for x0, x1 in ((0, cut_), (cut_, long + 1)):
            pad(top, x0 + .03, x1 - .03, s0 + .03, s1 - .03, -.12, r.choice((0, 0, -.04)), looks[k % len(looks)], .025, 0, .02, tear, shift)
            k += 1
        if torn:
            studs(top, [(a, b) for a in (.3, cut_ - .3) for b in (s0 + .3, s1 - .3)], 0, .07, "STEEL")
    ends = [r.uniform(-1.6, -.2) for _ in range(12)] if torn else [-.05] * 12
    for i in range(4):                                                    # stringers along it, and ribs across
        w = -h + .25 + (wide - .5) * i / 3
        hull([top.at(a, w + b * .16, e) for a in (.04, long - .9 + ends[i]) for b in (-1, 1) for e in (-.13, -thick + .03)], "RIB", .015)
    n = max(2, round(long / 1.7))
    for i in range(n):
        a = .2 + (long - 2.0) * i / (n - 1)
        hull([top.at(a + b * .13, q, e) for b in (-1, 1) for q in (-h + .05, h - .05) for e in (-.13, -thick + .10)], "RIB", .015)
        hull([top.at(a + b * .24, q, e) for b in (-1, 1) for q in (-h + .02, h - .02) for e in (-thick + .10, -thick)], "RIB", .015)
    hull([top.at(a, q, e) for a in (.3, long - 2.4) for q in (-h + .15, h - .15) for e in (-.16, -.24)], "VOID", 0)
    lining = Tear(long * .62, 1.2, 1.2, seed + 50)                        # what's left of its lining
    for i in range(2):
        pad(back, .1, long, -h + .1 + (wide - .2) * i / 2, -h + .06 + (wide - .2) * (i + 1) / 2, -.03, .05, under, .015, 0, .015, lining, r.uniform(-1.5, 1))
    for i in range(3):                                                    # pipes and wires left hanging out of it
        w = r.uniform(-h + .7, h - .7)
        q = r.choice((.07, .10, .13))
        a = long - r.uniform(1.6, 3.2)
        tube(kit.curve([top.at(a, w, -.36), top.at(long - .9, w, -.36), top.at(long - .3, w + .1, -.5), top.at(long + r.uniform(-.1, .5), w + r.uniform(-.5, .5), -r.uniform(.4, 1.1))], 3), q, 8, r.choice(("STEEL", "PRIMER", "GREY")))
    block(top, 0, long - (.35 if torn else .8), -h, h, -thick, .04)


def slab():
    panel((0, 0, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0), 9.0, 6.0, 5, ("OCHRE", "OCHRE", "PALE", "OCHRE", "OCHRE", "PRIMER"))


def curl():
    f = Flat((0, .1, 0), (0, 0, 1), (1, 0, 0), (0, 1, 0))
    turn, long, seed = 1.45, 7.0, 7
    peeled(f, -3.0, 3.0, 0, long, "OCHRE", turn, .10, .9, seed, up=False)
    peeled(Flat((0, -.02, 0), (0, 0, 1), (1, 0, 0), (0, 1, 0)), -2.9, 2.9, 0, long - .5, "PRIMER", turn, .10, .7, seed + 1, up=False)
    spine, s, d = [(0, 0)], 0.0, 0.0
    for k in range(40):
        a = turn * min(1, (k + .5) / 40 * 1.7) ** 1.6
        s, d = s + math.cos(a) * long / 40, d + math.sin(a) * long / 40
        spine.append((s, d + .02))
    for i in (12, 26):                                                    # stiffeners still on its back
        a = turn * min(1, i / 40 * 1.7) ** 1.6
        o = Vector((spine[i][0], spine[i][1], 0))
        t, n = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        hull([g(*(o + t * u + n * e + Vector((0, 0, z)))) for u in (-.09, .09) for e in (-.42, -.10) for z in (-2.7, 2.7)], "RIB", .015)
        hull([g(*(o + t * u + n * e + Vector((0, 0, z)))) for u in (-.22, .22) for e in (-.50, -.41) for z in (-2.75, 2.75)], "RIB", .015)
    marks = [0, 11, 18, 25, 37]
    for i, j in zip(marks, marks[1:]):
        solid_([(spine[q][0] + e * math.sin(turn * min(1, q / 40 * 1.7) ** 1.6), spine[q][1] - e * math.cos(turn * min(1, q / 40 * 1.7) ** 1.6), z) for q in (i, j) for e in (-.12, .22) for z in (-2.95, 2.95)])


def corner():
    panel((0, .55, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0), 7.0, 6.0, 21, ("DECK", "DECK", "DECK", "PALE", "DECK", "DECK"), under="OCHRE")
    # Its wall, along z < 0, its lining this way. Torn off along the top, so it's laid the other way up.
    wall = lambda o, d, seed, looks, under: panel(o, (0, 1, 0), (1, 0, 0), d, 5.6, 5.6, seed, looks, under=under)
    wall((3.0, .2, -3.05), (0, 0, -1), 33, ("OCHRE", "OCHRE", "OCHRE", "PALE", "OCHRE", "OCHRE"), "LINING")
    f = Flat((3.0, 0, -2.42), (1, 0, 0), (0, 1, 0), (0, 0, 1))
    for x, y0, y1, q, mat in ((-1.9, .6, 4.4, .16, "STEEL"), (-1.4, .6, 3.1, .13, "PRIMER"), (1.2, .6, 3.7, .20, "GREY")):
        tube(kit.curve([f.at(x, y0, .18), f.at(x, y1 - .8, .18), f.at(x + .1, y1, .25), f.at(x + .3, y1 + .5, .75)], 3), q, 8, mat)
        for y in (1.2, 2.3):
            pad(f, x - q - .10, x + q + .10, y - .09, y + .09, 0, .18 + q + .05, "IRON", .015)
    pad(f, -.7, .6, 1.5, 3.0, 0, .32, "GREY", .03, .12)                   # a junction box, its lid gone
    pad(f, -.55, .45, 1.65, 2.85, .2, .325, "VOID", 0, .05, 0)
    for i, x in enumerate((-.4, -.1, .25)):
        tube(kit.curve([f.at(x, 1.8, .30), f.at(x + .05, 1.4, .55), f.at(x - .1 + .2 * i, .75, .45), f.at(x + .3 * i, .62, .95)], 4), .045, 6, "CABLE")
    for x in (.7, 3.0, 5.2):                                              # brackets, between the two
        hull([g(x + w, y, z) for w in (-.10, .10) for y, z in ((.5, -2.5), (1.5, -2.5), (1.3, -2.25), (.75, -1.7), (.5, -1.6))], "RIB", .02)


def bent(points, w, h, up, mat="RIB", lip=.13):
    for a, b in zip(points, points[1:]):
        girder(a, b, w, h, mat, up, lip)
        solid_([tuple(e + s * (i * w / 2) + t * (j * h / 2)) for v in [frame(a, b, up)] for s, t in [(v[3], v[4])] for e in (v[0], v[1]) for i in (-1, 1) for j in (-1, 1)])


def jagged(o, x, s, d, w, h, seed, mat="RIB"):
    """The torn end of something: tongues of steel, going on along x."""
    r = random.Random(seed)
    f = Flat(o, x, s, d)
    for side in (-1, 1):
        for i in range(4):
            a, b = -w + 2 * w * i / 4, -w + 2 * w * (i + 1) / 4
            t, up = r.uniform(.05, .42), r.uniform(-.12, .10)
            e = side * h
            hull([f.at(q, k, e + v) for q, k in ((-.15, a), (-.15, b)) for v in (0, -.10 * side)] + [f.at(t * k, a + (b - a) * q, e + up * k + v) for q, k in ((.15, r.random()), (.75, 1)) for v in (0, -.04)], mat, 0)


def beam_():
    pts = [(0, .65, 0), (4.6, .65, 0), (6.1, .82, .10), (7.6, 1.45, .34), (9.6, 2.65, .75)]
    bent(pts, .95, 1.3, (0, 1, 0), "PRIMER", .16)
    for x in (.12, 1.7, 3.3, 4.6):                                        # stiffeners
        for k in (-1, 1):
            hull([g(x + a, y, k * z) for a in (-.06, .06) for y in (.14, 1.16) for z in (.3, .46)], "PRIMER", .012)
    f = Flat((1.0, .65, .345), (1, 0, 0), (0, 1, 0), (0, 0, 1))
    gusset((.85, .65, .33), (1, 0, 0), (0, 1, 0), (0, 0, 1), octagon(.7, .46, .15), .10, "GREY", .16, .06)
    gusset((.85, .65, -.33), (1, 0, 0), (0, 1, 0), (0, 0, -1), octagon(.7, .46, .15), .10, "GREY", .16, .06)
    a, b, n, s, t = frame(pts[-2], pts[-1], (0, 1, 0))
    jagged(b, n, s, t, .46, .64, 4, "PRIMER")
    patch(f, 2.2, 0, .5, .36, .05, "OCHRE", .0, 2)


def rib():
    pts = []
    for i in range(9):                                                    # a wall, bending over into the roof
        t = math.pi * (.02 + .60 * i / 8)
        pts.append((5.6 - 5.6 * math.cos(t) * 1.0, 6.6 * math.sin(t) ** .9 - .3, 0))
    bent(pts, .7, 1.0, (0, 0, 1), "RIB", .12)
    for i in (2, 4, 6):                                                   # stubs of what ran between it and the next
        a, b, n, s, t = frame(pts[i], pts[i + 1], (0, 0, 1))
        for k, long in ((-1, .9), (1, 1.5 if i == 4 else .7)):
            m = (a + b) / 2
            beam(m, m + Vector((0, 0, k * (long + .4))), .34, .42, "RIB", .02, (1, 0, 0))
            jagged(m + Vector((0, 0, k * (long + .4))), (0, 0, k), n, s, .15, .2, 9 + i + k)
        gusset(a, n, (0, 0, 1), s, octagon(.65, .4, .12), .36, "OCHRE", .14, .05)
    a, b, n, s, t = frame(pts[-2], pts[-1], (0, 0, 1))
    jagged(b, n, t, s, .5, .34, 17)


def duct():
    r = 1.32
    put = lambda t, p, q: g(t, 1.28 + p, q)
    turn = math.pi / 8
    kit.lathe([(0, r), (5.7, r), (5.7, r - .12), (0, r - .12)], 8, "PALE", closed=True, turn=turn, smooth=False, place=put)
    for x in (.0, 1.9, 3.8):                                              # flanges, bolted together
        kit.lathe([(x, r - .02), (x, r + .16), (x + .24, r + .16), (x + .24, r - .02)], 8, "IRON", turn=turn, smooth=False, place=put)
        for k in range(8):
            for j in (-.35, .35):
                t = math.tau * k / 8
                n = Vector((0, math.cos(t), math.sin(t)))
                m = Vector((0, -math.sin(t), math.cos(t)))
                p = Vector((x + .24, 1.28, 0)) + n * (r + .0) + m * j
                stud(g(*p), tuple(b - a for a, b in zip(g(0, 0, 0), g(1, 0, 0))), .06, .05, "STEEL")
    q = random.Random(3)
    for k in range(8):                                                    # torn at its far end
        t0, t1 = math.tau * (k - .5) / 8, math.tau * (k + .5) / 8
        for i in range(3):
            a, b = t0 + (t1 - t0) * i / 3, t0 + (t1 - t0) * (i + 1) / 3
            long, out_ = q.uniform(.1, .55), q.uniform(-.2, .12)
            c = r * math.cos(math.pi / 8)
            on = lambda a_, e: (1.28 + (c + e) * math.cos((t0 + t1) / 2) - c * math.tan(a_ - (t0 + t1) / 2) * math.sin((t0 + t1) / 2), (c + e) * math.sin((t0 + t1) / 2) + c * math.tan(a_ - (t0 + t1) / 2) * math.cos((t0 + t1) / 2))
            hull([g(5.6, *on(w, e)) for w in (a, b) for e in (-.02, -.1)] + [g(5.7 + long, *on(a + (b - a) * w, out_ + e)) for w in (.1, .8) for e in (0, -.05)], "PALE", 0)
    for x in (1.0, 2.9, 4.8):                                             # and a rib round the inside
        kit.lathe([(x, r - .10), (x, r - .22), (x + .14, r - .22), (x + .14, r - .10)], 8, "RIB", turn=turn, smooth=False, place=put)
    patch(Flat((2.9, 1.28, r * math.cos(turn)), (1, 0, 0), (0, 1, 0), (0, 0, 1)), 0, 0, .55, .40, .08, "PRIMER", .0, 4)
    solid_([(x, 1.28 + r * math.cos(turn + math.tau * k / 8), r * math.sin(turn + math.tau * k / 8)) for x in (0, 6.0) for k in range(8)])


AX, AZ, HIGH = 6.5, 5.2, 2.6


def height(x, z):
    q = math.hypot(x / AX, z / AZ)
    t = min(1, max(0, 1.12 * (1 - q)))
    return HIGH * (t * (2 - t)) ** .9


def offcut(r, p, n, size, mat=None):
    """One of the pieces in a heap, lying on n."""
    n = n.normalized()
    u = n.orthogonal().normalized()
    a = r.random() * math.tau
    u = (u * math.cos(a) + n.cross(u) * math.sin(a)).normalized()
    v = n.cross(u)
    put = lambda i, j, k: g(*(p + u * i + v * j + n * k))
    kind = r.choice(("plate",) * 5 + ("bar",) * 3 + ("angle",) * 2 + ("pipe",) * 2 + ("box",))
    mat = mat or r.choice(("OCHRE",) * 4 + ("PRIMER",) * 3 + ("PALE",) * 2 + ("RIB",) * 3 + ("STEEL", "GREY", "LINING", "SLATE"))
    if kind == "plate":
        c = r.randint(4, 6)
        spin = sorted(r.uniform(.2, .8) + i for i in range(c))
        pts = [(size * r.uniform(.6, 1.0) * math.cos(math.tau * t / c), size * r.uniform(.45, .85) * math.sin(math.tau * t / c)) for t in spin]
        hull([put(i, j, k) for i, j in pts for k in (-.05, .05)], mat, .012)
        if size > .9:                                                     # a stiffener on it
            hull([put(i, j, k) for i in (-size * .5, size * .5) for j in (-.06, .06) for k in (.04, .22)], "RIB" if mat != "RIB" else "PRIMER", .01)
    elif kind == "bar":
        hull([put(i, j, k) for i in (-size * 1.4, size * 1.4) for j in (-.13, .13) for k in (-.1, .14)], mat, .02)
    elif kind == "angle":
        hull([put(i, j, k) for i in (-size * 1.2, size * 1.2) for j in (-.2, .2) for k in (-.03, .04)], mat, .01)
        hull([put(i, j, k) for i in (-size * 1.2, size * 1.2) for j in (.13, .2) for k in (-.03, .36)], mat, .01)
    elif kind == "pipe":
        q = r.uniform(.10, .24)
        tube([put(-size * 1.2, 0, q * .5), put(size * .5, 0, q * .5), put(size * 1.2, size * r.uniform(-.4, .4), q * .5 + size * .15)], q, 8, mat)
    else:
        hull([put(i, j, k) for i in (-size * .55, size * .55) for j in (-size * .4, size * .4) for k in (-.2, size * .5)], mat, .03)


def mound():
    r = random.Random(12)
    rings, around = 9, 28
    top = [[g(*(lambda x, z, y: (x, y, z))(*(lambda x, z: (x, z, height(x, z) - (.9 if i == rings else 0) + r.uniform(-.12, .12)))(AX * i / rings * math.cos(math.tau * j / around) * 1.04, AZ * i / rings * math.sin(math.tau * j / around) * 1.04)))
            for j in range(around)] for i in range(1, rings + 1)]
    bm = bmesh.new()
    vs = [[bm.verts.new(kit.at(p)) for p in row] for row in top]
    peak = bm.verts.new(kit.at(g(0, HIGH, 0)))
    for j in range(around):
        k = (j + 1) % around
        bm.faces.new((peak, vs[0][j], vs[0][k]))
        for a, b in zip(vs, vs[1:]):
            bm.faces.new((a[j], b[j], b[k], a[k]))
    kit.mesh(bm, "LINING")
    for i in range(230):
        q, a = (i + .5) / 230, i * 2.39996
        x, z = AX * math.sqrt(q) * math.cos(a) * 1.04, AZ * math.sqrt(q) * math.sin(a) * 1.04
        n = Vector((height(x - .3, z) - height(x + .3, z), .6, height(x, z - .3) - height(x, z + .3)))
        n += Vector((r.uniform(-.28, .28), 0, r.uniform(-.28, .28)))
        offcut(r, Vector((x, height(x, z) + r.uniform(.0, .10), z)), n, r.uniform(.45, 1.25) if q < .85 else r.uniform(.3, .7))
    for i in range(16):                                                   # and some that rolled off it
        a = r.random() * math.tau
        q = r.uniform(1.06, 1.28)
        offcut(r, Vector((AX * q * math.cos(a), .04, AZ * q * math.sin(a))), Vector((r.uniform(-.1, .1), 1, r.uniform(-.1, .1))), r.uniform(.2, .5))
    solid_([(AX * q * math.cos(math.tau * k / 14), y, AZ * q * math.sin(math.tau * k / 14))     # as high as what sticks up out of it, more or less
            for q, y in [(1.02, -.4), (1.02, .22)] + [(q, height(AX * q, 0) + .30) for q in (.85, .68, .5, .3, .12)] for k in range(14)])


def plates():
    r = random.Random(6)
    for x in (-3.4, 0, 3.4):                                              # on sleepers
        box(x - .22, x + .22, 0, .32, -2.9, 2.9, "IRON", .03)
    y = .32
    looks = ("SLATE", "OCHRE", "BONE", "OCHRE", "SLATE", "OCHRE")
    for i, mat in enumerate(looks):
        t = r.uniform(-.035, .035)
        c, sn = math.cos(t), math.sin(t)
        o = Vector((r.uniform(-.16, .16), y + .40, r.uniform(-.16, .16)))
        ex, ez = Vector((c, 0, sn)), Vector((-sn, 0, c))
        long, wide = 8.7 - r.uniform(0, .8), 5.7 - r.uniform(0, .5)
        if i == len(looks) - 1:
            panel(o - ex * 4.3 + Vector((0, .10, 0)), ex, ez, (0, 1, 0), 9.4, wide, 44, ("OCHRE", "BONE", "SLATE", "OCHRE", "OCHRE", "OCHRE"), thick=.46)
            break
        f = Flat(o, ex, ez, (0, 1, 0))
        solid(f, -long / 2 + .12, long / 2 - .12, -wide / 2 + .12, wide / 2 - .12, -.43, -.02, "VOID")
        cuts = [-long / 2, r.uniform(-1.2, 1.2), long / 2]
        for a, b in zip(cuts, cuts[1:]):                                  # a skin, and the frame under it
            for q0, q1 in ((-wide / 2, -wide / 2 + .3), (wide / 2 - .3, wide / 2)):   # only round its edge: nobody sees between them
                hull([f.at(p, q, e) for p in (a + .02, b - .02) for q in (q0, q1) for e in (-.12, 0)], mat, .02)
        for p0, p1 in ((-long / 2 + .02, -long / 2 + .3), (long / 2 - .3, long / 2 - .02)):
            hull([f.at(p, q, e) for p in (p0, p1) for q in (-wide / 2 + .3, wide / 2 - .3) for e in (-.12, 0)], mat, .02)
        for q in (-wide / 2 + .10, wide / 2 - .10):
            hull([f.at(p, q + e, d) for p in (-long / 2 + .05, long / 2 - .05) for e in (-.09, .09) for d in (-.42, -.11)], "IRON", .015)
        n = 6
        for j in range(n):
            p = -long / 2 + .14 + (long - .28) * j / (n - 1)
            hull([f.at(p + e, q, d) for e in (-.10, .10) for q in (-wide / 2 - .03, wide / 2 + .03) for d in (-.41, -.11)], "STEEL", .015)
        y += .44
    HIT["ScrapPlates"] = []                                               # one block does for it
    solid_([(x, y_, z) for x in (-4.3, 4.3) for y_ in (0, 3.02) for z in (-2.85, 2.85)])
    for x in (-2.2, 2.0):                                                 # strapped
        path = [(.3, -2.98), (2.98, -2.98), (3.05, -2.7), (3.05, 2.7), (2.98, 2.98), (.3, 2.98)]
        for (y0, z0), (y1, z1) in zip(path, path[1:]):
            beam((x, y0, z0), (x, y1, z1), .22, .035, "STEEL", 0, (0, (y0 + y1) / 2 - 1.5, (z0 + z1) / 2))
    for x, z, a in ((1.0, .9, .3), (.7, -1.0, -.4)):                      # and offcuts, left on top
        offcut(r, Vector((x, 3.08, z)), Vector((.03, 1, .02)), .9, "PRIMER")


def bits():
    r = random.Random(31)
    for i in range(30):
        a, q = i * 2.39996 + r.uniform(-.4, .4), 4.0 * math.sqrt((i + .5) / 30) * r.uniform(.8, 1.1)
        offcut(r, Vector((q * math.cos(a), .03, q * math.sin(a))), Vector((r.uniform(-.08, .08), 1, r.uniform(-.08, .08))), r.uniform(.25, .95) * (1.15 - q / 8))
    HIT["ScrapBits"] = []


PIECES = [("ScrapSlab", slab), ("ScrapCurl", curl), ("ScrapCorner", corner), ("ScrapGirder", beam_), ("ScrapRib", rib), ("ScrapDuct", duct), ("ScrapMound", mound), ("ScrapPlates", plates), ("ScrapBits", bits)]
wreck.finer = lambda piece, mat, n: .6 if mat == "LINING" else .7 if mat == "RIB" else 1.0

if __name__ == "__main__":
    for i, (name, make) in enumerate(PIECES):
        wreck.shift[0] = APART * i
        now[0] = name
        make()
    wreck.shift[0] = 0.0
    done("Scrap", False)
    whole = bpy.data.objects["Scrap"]
    for i, (name, _) in enumerate(PIECES):                                # each on its own, painted alike
        me = whole.data.copy()
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not -APART / 2 < v.co.x - APART * i < APART / 2], context="VERTS")
        bmesh.ops.translate(bm, verts=bm.verts, vec=(-APART * i, 0, 0))
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        me.name = name
        bpy.context.collection.objects.link(o)
        size = [round(max(v.co[k] for v in me.vertices) - min(v.co[k] for v in me.vertices), 2) for k in (0, 2, 1)]
        print("   PART", name, size, sum(len(p.vertices) - 2 for p in me.polygons), "triangles", round(sum(p.area for p in me.polygons)), "m2", len(HIT[name]), "solids", flush=True)
    kit.save("wreck_scrap.blend")
    with open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "maps", "scrap.json"), "w") as f:
        json.dump(HIT, f, separators=(",", ":"))
