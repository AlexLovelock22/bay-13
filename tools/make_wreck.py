"""Models the breaker's yard's wreck kit -> art/wreck.blend, from the concept sheets of the cargo hull and its 11 m slices.

    blender -b --python tools/make_wreck.py          (REPLACES art/wreck.blend)

Then tools/bake_wreck.py paints it, and tools/export_wreck.py takes it into the game, where build/wreck.gd puts it together.

    Inside  11 m of the hold: ribs, lining, floor
    Mount, Peel, Fins   three outsides for it: where a cargo arm was ripped off, a plate gone, and the radiator. Each has that one
            thing to look at, and is plain round it: Mount's and Fins' are low, so the ship's name can be read above them
    Torn    inside and outside, ripped open towards x 11: where the ship was cut in two

Everything is given as in the game: x along the ship, y up from the hold's floor, z across it, in metres.
All but Torn are only the z > 0 half: the other side is one turned half round, and needn't be the same one, so three outsides make
nine slices. What stands out from the walls by more than 0.6 m is only looks: robots go through it.
What's dark between the plates is VOID, which isn't painted, so no texture goes on what can't be seen.
"""
import bpy, math, os, random, sys
import numpy as np
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit as kit
from part_kit import hull, rod, tube, stud, finish, sheet

LONG = 11.0                                                               # as in build/wreck.gd, and so are these
ROOF, BELLY, HALF = 20.5, -6.5, 25.0
SLANT = 4.0                                                               # how much its long edges are cut off by, each way
IN_Z, IN_Y = 23.4, 19.2                                                   # the hold's wall and ceiling, behind the ribs
BAND = .45                                                                # half the raised band over each joint between slices
RIBS = [1.375 + 2.75 * i for i in range(4)]
for name, color in {"OCHRE": (.52, .33, .11), "PALE": (.55, .47, .33), "GREY": (.27, .28, .28), "PRIMER": (.27, .11, .065), "FRESH": (.55, .36, .08), "LINING": (.24, .22, .19), "RIB": (.13, .115, .10), "DECK": (.17, .16, .15),
                    "CABLE": (.03, .03, .03), "VOID": (.02, .018, .016), "LINE": (.6, .35, .03), "RED": (.8, .05, .02), "LIT": (.9, .85, .7)}.items():
    m = kit.mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)
rng = random.Random(13)


shift = [0.0]                                                             # how far along x everything's put: make_wreck_parts.py's
UNPAINTED = ("VOID", "RED", "LIT")


def g(x, y, z):
    """A point in the game's axes, as the kit wants it."""
    return (z, x + shift[0], y)


def box(x0, x1, y0, y1, z0, z1, mat, bevel=.03):
    hull([g(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], mat, bevel)


def along(x0, x1, outline, mat, bevel=.03):
    hull([g(x, y, z) for x in (x0, x1) for y, z in outline], mat, bevel)


class Face:
    """One flat side of the hull, inside or out: s runs along it from a to b, given as (y, z), and d stands out of it."""
    def __init__(self, a, b, out, side):
        self.a, self.side = a, side
        self.long = math.dist(a, b)
        self.way = ((b[0] - a[0]) / self.long, (b[1] - a[1]) / self.long)
        self.out = out
        self.start = 0.0                                                  # how far round the hull it starts, for the tear

    def at(self, x, s, d):
        return g(x, self.a[0] + self.way[0] * s + self.out[0] * d, (self.a[1] + self.way[1] * s + self.out[1] * d) * self.side)


R = math.sqrt(.5)
def outer(side):
    e = SLANT
    return chain([Face((ROOF, 0), (ROOF, HALF - e), (1, 0), side), Face((ROOF, HALF - e), (ROOF - e, HALF), (R, R), side), Face((ROOF - e, HALF), (BELLY + e, HALF), (0, 1), side),
                  Face((BELLY + e, HALF), (BELLY, HALF - e), (-R, R), side), Face((BELLY, HALF - e), (BELLY, 0), (-1, 0), side)])


def inner(side):
    e = 3.2
    return chain([Face((IN_Y, 0), (IN_Y, IN_Z - e), (-1, 0), side), Face((IN_Y, IN_Z - e), (IN_Y - e, IN_Z), (-R, -R), side), Face((IN_Y - e, IN_Z), (0, IN_Z), (0, -1), side)])


def chain(faces):
    for a, b in zip(faces, faces[1:]):
        b.start = a.start + a.long
    return faces


# ---------------------------------------------------------------- the tear
class Tear:
    """A ragged line round the hull: how far along each layer gets, at each place round it."""
    def __init__(self, middle, wander, teeth, seed):
        r = random.Random(seed)
        self.lines = {}
        for side in (1, -1):
            q, points = 0.0, []
            p1, p2 = r.random() * 6, r.random() * 6
            while q < 90:
                slow = math.sin(q / 5.3 + p1) * .6 + math.sin(q / 2.4 + p2) * .4
                tooth = r.random() ** 2.5 * teeth * r.choice((1, 1, -1))
                points.append((q, middle + slow * wander + tooth, r.uniform(-.55, .8)))
                q += r.choice((r.uniform(.25, .6), r.uniform(.5, 1.4), r.uniform(1.4, 3.2)))
            if side < 0:
                points[0] = self.lines[1][0]                              # they meet on the ship's middle line
            self.lines[side] = points

    def ends(self, side, q0, q1):
        return [q for q, _, _ in self.lines[side] if q0 + .06 < q < q1 - .06]

    def look(self, side, q, what=1):
        ps = self.lines[side]
        for a, b in zip(ps, ps[1:]):
            if a[0] <= q <= b[0]:
                return a[what] + (b[what] - a[what]) * (q - a[0]) / (b[0] - a[0])
        return ps[-1][what]


def pad(face, x0, x1, s0, s1, d0, d1, mat, bevel=.03, corner=0.0, small=.02, tear=None, shift=0.0):
    """A plate lying on a face, from d0 out to d1. Torn off along `tear`, `shift` further on, if that crosses it, and bent there."""
    if tear:
        qs = [s0] + [q - face.start for q in tear.ends(face.side, face.start + s0, face.start + s1)] + [s1]
        far = [tear.look(face.side, face.start + s) + shift for s in qs]
        if max(far) <= x0 + .15:
            return
        if min(far) < x1:
            fine = []
            for a, b in zip(qs, qs[1:]):                                  # corners every so often, to bend at
                n = max(1, round((b - a) / .7))
                fine += [a + (b - a) * i / n for i in range(n)]
            fine.append(s1)
            top, low, near = [], [], []
            thick = min(d1 - d0, .10)
            for s in fine:
                t = tear.look(face.side, face.start + s) + shift
                end = min(x1, max(t, x0 + .03))
                bend = tear.look(face.side, face.start + s, 2)
                row = [x0] + [max(x0 + .01, end - k) for k in (2.0, 1.2, .6, .22)] + [end]
                row = [x0 + (end - x0) * i / 5 for i in range(6)] if end - x0 < 2.3 else row
                ks = [min(1, max(0, 1 - (t - x) / 1.9)) for x in row]
                top.append([face.at(x, s, d1 + bend * k * k) for x, k in zip(row, ks)])
                low.append([face.at(x, s, d1 - thick + bend * k * k) for x, k in zip(row, ks)])
                near.append([min(1, max(0, 1 - (t - x) / 1.3)) for x in row])
            o = sheet(top, low, mat, 0, False)
            values = [v for row in near for v in row] * 2
            assert len(o.data.vertices) == len(values)
            o.data.attributes.new("tear", "FLOAT", "POINT").data.foreach_set("value", values)
            mark(face, x0, 60, s0, s1)
            return
    c = corner
    flat = [(x0 + c, s0), (x1 - c, s0), (x1, s0 + c), (x1, s1 - c), (x1 - c, s1), (x0 + c, s1), (x0, s1 - c), (x0, s0 + c)] if c else [(x0, s0), (x1, s0), (x1, s1), (x0, s1)]
    mx, ms = (x0 + x1) / 2, (s0 + s1) / 2
    hull([face.at(x, s, d0) for x, s in flat] + [face.at(x - math.copysign(small, x - mx), s - math.copysign(small, s - ms), d1) for x, s in flat], mat, bevel)
    drop_back(face, d0)
    if mat in ("OCHRE", "PALE", "PRIMER") and min(x1 - x0, s1 - s0) > 1.5:
        mark(face, x0, x1, s0, s1)


def mark(face, x0, x1, s0, s1):
    """Leaves how far each spot is from the plate's edges on it, for bake_wreck.py: rust starts there, and runs down."""
    data = kit.pieces[-1].data
    o = kit.at(face.at(0, 0, 0))
    ex, es = (kit.at(face.at(1, 0, 0)) - o).normalized(), (kit.at(face.at(0, 1, 0)) - o).normalized()
    near, far = [], []
    for v in data.vertices:
        x, s = (v.co - o).dot(ex), (v.co - o).dot(es)
        near += [x - x0, s - s0, 0]
        far += [x1 - x, s1 - s, 1]
    data.attributes.new("near", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", near)
    data.attributes.new("far", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", far)


def drop_back(face, d0):
    """Takes off a plate's back, which lies on what's behind it."""
    o = kit.pieces[-1]
    n = (kit.at(face.at(0, 0, 1)) - kit.at(face.at(0, 0, 0))).normalized()
    level = kit.at(face.at(0, 0, d0)).dot(n)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    gone = [f for f in bm.faces if f.normal.dot(n) < -.99 and all(abs(v.co.dot(n) - level) < .05 for v in f.verts)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(o.data)
    bm.free()


def bolts(face, spots, d, r=.10):
    for x, s in spots:
        a, b = face.at(x, s, d), face.at(x, s, d + 1)
        stud(a, tuple(q - p for p, q in zip(a, b)), r, r * .55)


def bar(face, x0, x1, s, d, wide, deep, mat, bevel=.02):
    """A length of girder along the ship, standing out of a face."""
    hull([face.at(x, s + a * wide / 2, d + b) for x in (x0, x1) for a in (-1, 1) for b in (0, deep)], mat, bevel)


# ---------------------------------------------------------------- what a slice is made of
def plating(face, rows, columns, tear, seed):
    """Rows of plates of uneven lengths, each a little higher or lower than the next. Where it's torn, some rows held on longer."""
    r = random.Random(seed)
    for (s0, s1), cols in zip(rows, columns):
        shift = r.uniform(-1.9, 2.1)
        xs = [BAND] + cols + [LONG - BAND]
        for x0, x1 in zip(xs, xs[1:]):
            up = r.choice((0, 0, -.05))
            mat = "OCHRE" if r.random() < .93 else "PALE"
            pad(face, x0 + .03, x1 - .03, s0 + .03, s1 - .03, -.32, up, mat, .035, 0 if r.random() < .85 else .35, .03, tear, shift)
            if tear is None or max(x0, x1) < 4.5:
                if x1 - x0 > 2 and s1 - s0 > 2 and r.random() < .5:       # bolted at its corners
                    bolts(face, [(x, s) for x in (x0 + .35, x1 - .35) for s in (s0 + .35, s1 - .35)], up)


def vent(face, x0, x1, s0, s1, bars, upright=False):
    pad(face, x0, x1, s0, s1, -.1, .10, "RIB", .03, .18)
    pad(face, x0 + .16, x1 - .16, s0 + .16, s1 - .16, .0, .104, "VOID", 0)
    a0, a1 = (x0, x1) if upright else (s0, s1)
    step = (a1 - a0 - .4) / bars
    for i in range(bars):
        a = a0 + .2 + step * (i + .2)
        if upright:
            pad(face, a, a + step * .55, s0 + .18, s1 - .18, .02, .13, "GREY", 0, 0, .02)
        else:
            pad(face, x0 + .18, x1 - .18, a, a + step * .55, .02, .13, "GREY", 0, 0, .02)


def hatch(face, x0, x1, s0, s1, mat="PALE"):
    """A bolted cover with a frame round it, hinges and a handle."""
    pad(face, x0, x1, s0, s1, -.1, .07, "GREY", .03, .3)
    pad(face, x0 + .16, x1 - .16, s0 + .16, s1 - .16, 0, .13, mat, .03, .24)
    bolts(face, [(x, s) for x in (x0 + .4, x1 - .4) for s in (s0 + .4, s1 - .4)], .13, .07)
    for s in (s0 + (s1 - s0) * .25, s0 + (s1 - s0) * .75):
        pad(face, x0 - .06, x0 + .3, s - .16, s + .16, 0, .19, "RIB", .02)
    m = (s0 + s1) / 2
    pad(face, x1 - .62, x1 - .46, m - .35, m + .35, .1, .24, "STEEL", .02)


def window(face, x, s, w=.62, h=.95):
    pad(face, x - w, x + w, s - h, s + h, -.1, .10, "RIB", .03, .2)
    pad(face, x - w + .18, x + w - .18, s - h + .18, s + h - .18, 0, .106, "VOID", 0, .1, 0)


def solid(face, x0, x1, s0, s1, d0, d1, mat="VOID"):
    hull([face.at(x, s, d) for x in (x0, x1) for s in (s0, s1) for d in (d0, d1)], mat, 0)


def dented(face, x0, x1, s0, s1, mat, hits, up=0.0):
    """A plate that's been knocked about: hits are (x, s, how wide, how deep)."""
    nx, ns = max(4, round((x1 - x0) / .5)), max(4, round((s1 - s0) / .5))
    def d(x, s):
        rim = min(1, min(x - x0, x1 - x) / .5, min(s - s0, s1 - s) / .5)
        return up - rim * sum(deep * math.exp(-((x - a) ** 2 + (s - b) ** 2) / (wide * wide)) for a, b, wide, deep in hits)
    xs, ss = [x0 + (x1 - x0) * i / nx for i in range(nx + 1)], [s0 + (s1 - s0) * j / ns for j in range(ns + 1)]
    sheet([[face.at(x, s, d(x, s)) for x in xs] for s in ss], [[face.at(x, s, -.32) for x in xs] for s in ss], mat, .025)
    mark(face, x0, x1, s0, s1)


def peeled(face, x0, x1, s0, s1, mat, curl, twist=0.0, ragged=.5, seed=1, up=True):
    """A plate still held along one edge (its lower one, or its upper if not `up`) and bent away from the hull, torn along the other."""
    r = random.Random(seed)
    nx, ns = max(6, round((x1 - x0) / .35)), 14
    bites = [r.random() ** 2 * ragged for _ in range(nx + 1)]
    top, low, tears = [], [], []
    for j in range(ns + 1):
        a, b = [], []
        for i in range(nx + 1):
            f = i / nx
            far = (s1 - s0 - bites[i]) * j / ns
            turn = curl * (1 + twist * (f - .5) * 2)
            s = d = 0.0
            for k in range(12):                                           # follows the bend
                t = far * (k + .5) / 12 / (s1 - s0)
                angle = turn * min(1, t * 1.7) ** 1.6
                s += math.cos(angle) * far / 12
                d += math.sin(angle) * far / 12
            n = turn * min(1, far / (s1 - s0) * 1.7) ** 1.6
            x = x0 + (x1 - x0) * f
            for grid, off in ((a, 0), (b, -.09)):
                ss = s - math.sin(n) * off
                grid.append(face.at(x, s1 - ss if up else s0 + ss, d + math.cos(n) * off))
            tears.append(max(0, (j / ns - .72) / .28) * .95)
        top.append(a)
        low.append(b)
    o = sheet(top, low, mat, 0, False)
    o.data.attributes.new("tear", "FLOAT", "POINT").data.foreach_set("value", tears * 2)


def innards(face, x0, x1, s0, s1, seed, lines=3, wires=None):
    """What's behind a plate that's gone: the ship's inner skin, its frame, and pipes and wires, some of them cut."""
    r = random.Random(seed)
    solid(face, x0, x1, s0, s1, -1.24, -1.14, "LINING")
    for a, b, c, d in ((x0 - .1, x1 + .1, s0 - .12, s0 + .12), (x0 - .1, x1 + .1, s1 - .12, s1 + .12), (x0 - .12, x0 + .12, s0, s1), (x1 - .12, x1 + .12, s0, s1)):
        pad(face, a, b, c, d, -.6, -.30, "RIB", .02, 0, 0)                # the lip the plate was bolted to
    n = max(1, round((x1 - x0) / 1.5))
    for i in range(1, n):
        x = x0 + (x1 - x0) * i / n
        for a, b in ((.07, -.40), (.17, -.34)):
            solid(face, x - a, x + a, s0, s1, -1.15 if a < .1 else b - .1, b, "RIB")
    for i in range(1, max(2, round((s1 - s0) / 2.3))):
        s = s0 + (s1 - s0) * i / max(2, round((s1 - s0) / 2.3))
        solid(face, x0, x1, s - .09, s + .09, -1.15, -.55, "RIB")
    for i in range(lines):
        s = s0 + (s1 - s0) * (i + .5 + r.uniform(-.2, .2)) / lines
        q, mat = r.choice(((.13, "STEEL"), (.10, "RIB"), (.16, "OCHRE")))
        if r.random() < .5:
            rod(face.at(x0, s, -.80), face.at(x1, s, -.80), q, 10, mat)
        else:                                                             # cut through: two ends, one of them bent out
            m = x0 + (x1 - x0) * r.uniform(.35, .65)
            rod(face.at(x0, s, -.80), face.at(m - .3, s, -.80), q, 10, mat)
            tube([face.at(x1, s, -.80), face.at(m + 1.0, s, -.80), face.at(m + .5, s + .1, -.55), face.at(m + .25, s + .35, -.1)], q, 10, mat)
    for i in range(lines):                                                # wires hanging out of it
        x = r.uniform(*(wires or (x0 + .4, x1 - .4)))
        drop = r.uniform(1.5, 3.6)
        s = s0 + r.uniform(.2, .5) * (s1 - s0)
        tube(kit.curve([face.at(x - .3, s - .8, -.9), face.at(x, s, -.45), face.at(x + .1, s + drop * .4, .10), face.at(x + r.uniform(-.2, .2), min(s + drop, s1 - .5), .12)], 4), r.choice((.04, .06)), 6, "CABLE")


def ring(face, x, s, d0, profile, sides, mat, turn=0.0):
    """Something round standing on a face. Profile: (out, radius)."""
    a = Vector(face.at(x, s, d0))
    n = Vector(face.at(x, s, d0 + 1)) - a
    u = Vector(face.at(x + 1, s, d0)) - a
    v = Vector(face.at(x, s + 1, d0)) - a
    kit.lathe(profile, sides, mat, place=lambda t, p, q: tuple(a + n * t + u * p + v * q), turn=turn, smooth=sides > 8)


def patch(face, x, s, w, h, tilt, mat, d=0.0, seed=1):
    """A repair: a plate welded on, not quite straight, studded round its edge."""
    c, sn = math.cos(tilt), math.sin(tilt)
    spot = lambda a, b: (x + a * c - b * sn, s + a * sn + b * c)
    hull([face.at(*spot(a * (w - k), b * (h - k)), d + e) for a in (-1, 1) for b in (-1, 1) for k, e in ((0, -.03), (.03, .07))], mat, .012)
    n, m = max(2, round(w * 2 / .55)), max(2, round(h * 2 / .55))
    edge = [(-w + .14 + (2 * w - .28) * i / n, b * (h - .14)) for i in range(n + 1) for b in (-1, 1)] + [(a * (w - .14), -h + .14 + (2 * h - .28) * i / m) for i in range(1, m) for a in (-1, 1)]
    bolts(face, [spot(a, b) for a, b in edge], d + .07, .055)


def stub(face, x, s, way, long, r, seed):
    """A strut that's been snapped off: a socket, a length of tube, and its torn end."""
    q = random.Random(seed)
    a = Vector(face.at(x, s, 0))
    n = Vector(face.at(x, s, 1)) - a
    u, v = Vector(face.at(x + 1, s, 0)) - a, Vector(face.at(x, s + 1, 0)) - a
    w = (n + u * way[0] + v * way[1]).normalized()
    rod(tuple(a), tuple(a + w * .35), r * 1.45, 12, "RIB")
    rod(tuple(a), tuple(a + w * long), r, 12, "GREY")
    side1 = w.cross(n + u * .3).normalized()
    side2 = w.cross(side1)
    for i in range(5):                                                    # jagged tongues round the break
        t = math.tau * i / 5
        out = side1 * math.cos(t) + side2 * math.sin(t)
        over = side1 * -math.sin(t) + side2 * math.cos(t)
        e = a + w * long
        hull([tuple(e + out * (r * k) + over * (r * h) + w * j) for k in (.86, 1.0) for h, j in ((-.55, -.08), (.55, -.08))] + [tuple(e + out * r * q.uniform(1.0, 1.7) + w * q.uniform(.15, .5))], "GREY", 0)


def fender(face, x0, x1, s, gone=()):
    """The rubbing strake low on the side: heavy blocks on brackets, some lost."""
    n = round((x1 - x0) / 2.5)
    for i in range(n):
        a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        for x in (a + .5, b - .5):
            pad(face, x - .16, x + .16, s - .42, s + .42, -.02, .26, "RIB", .02)
        if i in gone:
            bolts(face, [(x, s + k) for x in (a + .5, b - .5) for k in (-.2, .2)], .26, .07)
            continue
        hull([face.at(x, s + h, d) for x, k in ((a + .04, 0), (b - .04, 0)) for h, d in ((-.62, .2), (.62, .2), (-.34, .58), (.34, .58))], "GREY", .04)


def ladder(face, x, s0, s1, gone=()):
    for k in (-.34, .34):
        bar(face, x + k - .05, x + k + .05, (s0 + s1) / 2, .22, s1 - s0, .10, "RIB", .01)
    n = round((s1 - s0) / .55)
    for i in range(n):
        s = s0 + (s1 - s0) * (i + .5) / n
        if i not in gone:
            rod(face.at(x - .36, s, .27), face.at(x + .36, s, .27), .035, 6, "STEEL")
        if i % 4 == 0:
            for k in (-.34, .34):
                pad(face, x + k - .06, x + k + .06, s - .08, s + .08, -.02, .24, "RIB", 0)


def shell(side, end, holes, above=None):
    """The dark behind the plating, cut back where a plate's gone. holes: (x0, x1, s0, s1) on the wall, and
    `above`, one right through the roof."""
    k = .32
    wall = outer(side)[2]
    along(0, end, [(ROOF - k, 0), (ROOF - k, (HALF - SLANT) * side), (IN_Y + .2, (HALF - SLANT - .4) * side), (IN_Y + .2, 0)], "VOID", 0)
    if above:
        kit.cut(kit.pieces[-1], lambda: [solid(outer(side)[0], *above, -3, .5)])
    along(0, end, [(ROOF - k, (HALF - SLANT) * side), (ROOF - SLANT, (HALF - k) * side), (IN_Y - 3.2, (IN_Z + .2) * side), (IN_Y + .2, (IN_Z - 3.2) * side)], "VOID", 0)
    along(0, end, [(ROOF - SLANT, (HALF - k) * side), (BELLY + SLANT, (HALF - k) * side), (BELLY + SLANT, (IN_Z + .2) * side), (IN_Y - 3.2, (IN_Z + .2) * side)], "VOID", 0)
    if holes:
        kit.cut(kit.pieces[-1], lambda: [solid(wall, a, b, c, d, -1.24 if d < 16 else -2.5, .5) for a, b, c, d in holes])
    along(0, end + (0 if end == LONG else 2.0), [(-.3, 0), (-.3, (IN_Z + .2) * side), (BELLY + SLANT, (HALF - k) * side), (BELLY + k, (HALF - SLANT) * side), (BELLY + k, 0)], "VOID", 0)


def bands(faces, seed, ends=(0, 1), lost=.07):
    """The raised band over each joint, half on each slice: heavy blocks, a few of them gone."""
    r = random.Random(seed)
    for e in ends:
        x0, x1 = ((0, BAND), (LONG - BAND, LONG))[e]
        for f in faces:
            pad(f, x0, x1, .0, f.long, -.34, .05, "RIB", .02, 0, .0)
            n = max(1, round(f.long / 4.7))
            for i in range(n):
                a, b = f.long * i / n + .12, f.long * (i + 1) / n - .12
                if r.random() < lost:
                    bolts(f, [((x0 + x1) / 2, a + .4), ((x0 + x1) / 2, b - .4)], .05, .07)
                    continue
                pad(f, x0 if x0 == 0 else x0 + .06, x1 - .06 if x0 == 0 else x1, a, b, 0, .15, r.choice(("OCHRE", "OCHRE", "OCHRE", "OCHRE", "GREY")), .025, 0, .03)
                bolts(f, [((x0 + x1) / 2, (a + b) / 2)], .15, .09)


def slot(wall, broken=None, covers=()):
    """The deep slot between the rows, with pipes along it. `broken`: where they've been cut. `covers`: (x0, x1) with lids still on."""
    for s in (9.27, 11.13):
        bar(wall, BAND, LONG - BAND, s, -.34, .14, .30, "RIB")
    for s, r, mat in ((9.72, .20, "OCHRE"), (10.22, .13, "STEEL"), (10.62, .17, "RIB")):
        if broken is None:
            rod(wall.at(0, s, -.12), wall.at(LONG, s, -.12), r, 12, mat)
            continue
        a, b = broken - rng.uniform(.2, 1.0), broken + rng.uniform(1.0, 2.2)
        rod(wall.at(0, s, -.12), wall.at(a, s, -.12), r, 12, mat)
        tube([wall.at(LONG, s, -.12), wall.at(b + .9, s, -.12), wall.at(b + .4, s + .10, .04), wall.at(b, s + .45, .35)], r, 12, mat)
    for i in range(4):
        x = 1.375 + 2.75 * i
        if broken is not None and abs(x - broken) < 1.4:
            continue
        pad(wall, x - .16, x + .16, 9.36, 11.04, -.33, .06, "RIB", .02)
        bolts(wall, [(x, 9.52), (x, 10.88)], .06, .06)
    for a, b in covers:
        pad(wall, a, b, 9.24, 11.16, -.1, .10, "OCHRE", .03, .25)
        bolts(wall, [(x, s) for x in (a + .3, b - .3) for s in (9.55, 10.85)], .10, .08)


def lay(face, plates):
    """Plates one by one: (x0, x1, s0, s1, material, how much lower than the rest, dents)."""
    for x0, x1, s0, s1, mat, up, hits in plates:
        a, b, c, d = x0 + .03, x1 - .03, s0 + .03, s1 - .03
        if hits:
            dented(face, a, b, c, d, mat, hits, up)
        else:
            pad(face, a, b, c, d, -.32, up, mat, .035, 0, .03)
        if x1 - x0 > 2 and s1 - s0 > 1.8:
            bolts(face, [(x, s) for x in (a + .3, b - .3) for s in (c + .3, d - .3)], up)


E0, E1 = BAND, LONG - BAND


def mount():
    """Where a cargo arm was: its base ring, the struts it snapped off, and paint that never saw the sun."""
    faces = roof, slant, wall, low, belly = outer(1)
    shell(1, LONG, [])
    bands(faces, 31)
    lay(wall, [(E0, 6.4, 0, 9.2, "OCHRE", 0, []), (6.4, E1, 0, 9.2, "OCHRE", -.05, [(8.4, 6.6, 1.3, .16)]),
               (E0, 8.6, 11.2, 17.3, "OCHRE", 0, []), (8.6, E1, 11.2, 17.3, "OCHRE", -.05, []), (E0, E1, 17.3, 19, "OCHRE", -.05, [])])
    x, s = 4.6, 14.2
    pad(wall, x - 3.4, x + 3.4, s - 2.85, s + 2.85, -.02, .012, "FRESH", 0, 1.3, 0)          # the arm's shadow, in clean paint
    pad(wall, x - 2.3, x + 2.3, s - 2.3, s + 2.3, 0, .16, "GREY", .03, .95, .05)
    ring(wall, x, s, .10, [(0, 1.95), (.26, 1.95), (.34, 1.85), (.34, 1.40), (.10, 1.32), (.10, 0)], 40, "RIB")
    ring(wall, x, s, .19, [(0, 1.15), (.016, 1.15), (.016, 0)], 28, "VOID")                  # the socket it turned in
    ring(wall, x + .12, s - .08, .12, [(0, .42), (.42, .40), (.50, .30), (.35, .18), (.35, 0)], 18, "STEEL")
    for i in range(12):
        t = math.tau * i / 12
        a, b = x + math.cos(t) * 1.62, s + math.sin(t) * 1.62
        if i in (2, 3, 7):                                                # sheared off: just the holes
            ring(wall, a, b, .44, [(0, .10), (.006, .10), (.006, 0)], 10, "VOID")
        else:
            bolts(wall, [(a, b)], .44, .12)
    for i, (a, b, way, long) in enumerate(((x - 1.95, s - 1.95, (.25, .5), .45), (x + 1.95, s - 1.95, (-.5, .15), .6), (x + 1.9, s + 1.95, (-.2, -.5), .4), (x - 1.95, s + 1.95, (.6, -.2), .55))):
        ring(wall, a, b, .14, [(0, .42), (.10, .42), (.10, 0)], 8, "RIB", .39)
        stub(wall, a, b, way, long, .17, 40 + i)
    for i, (a, drop, over) in enumerate(((x - .4, 2.5, -.5), (x + .1, 3.0, .4))):   # its hoses
        tube(kit.curve([wall.at(a, s + .2, .15), wall.at(a, s + .6, .6), wall.at(a + over * .4, s + drop * .55, .5), wall.at(a + over, s + drop, .35)], 6), (.09, .065)[i], 8, "CABLE")
    slot(wall, None, [(E0 + .15, 5.4)])
    fender(wall, E0, E1, 18.15, (2,))
    lay(slant, [(E0, 6.4, 0, slant.long, "OCHRE", 0, []), (6.4, E1, 0, slant.long, "OCHRE", -.05, [(8.6, 2.8, 1.1, .11)])])
    for a in (2.0, 4.4):                                                  # lugs the yard's crane hooks on to
        pad(slant, a - .5, a + .5, 1.6, 3.8, 0, .12, "RIB", .02, .2)
        hull([slant.at(a + w, s_, d) for w in (-.12, .12) for s_, d in ((1.9, .1), (3.5, .1), (3.0, .75), (2.4, .75))], "GREY", .03)
    plating(roof, [(0, 10.5), (10.5, 21)], [[6.4], [4.0]], None, 3)
    plating(low, [(0, low.long)], [[]], None, 9)
    plating(belly, [(0, 10.5), (10.5, 21)], [[5.5], []], None, 11)
    done("Mount", True)


def peel():
    """A big plate gone, what's left of it folded down, and what was behind it."""
    faces = roof, slant, wall, low, belly = outer(1)
    hole = (4.2, 9.1, 1.0, 6.4)
    shell(1, LONG, [hole])
    bands(faces, 47, lost=.12)
    lay(wall, [(E0, 4.0, 0, 9.2, "OCHRE", 0, [(2.2, 6.6, 1.1, .17)]), (4.0, 9.3, 0, .9, "OCHRE", -.05, []), (9.3, E1, 0, 9.2, "OCHRE", 0, []), (4.0, 9.3, 6.5, 9.2, "OCHRE", -.05, []),
               (E0, 6.0, 11.2, 17.3, "OCHRE", 0, []), (6.0, E1, 11.2, 17.3, "OCHRE", -.05, [(8.4, 13.4, 1.4, .18)]), (E0, E1, 17.3, 19, "OCHRE", -.05, [(7.5, 18.2, .8, .15)])])
    innards(wall, *hole, 5, 4, (6.95, 7.45))
    peeled(wall, 4.25, 6.7, 1.3, 6.42, "OCHRE", 1.15, .35, 1.0, 3)        # what's left of it, folded down
    peeled(wall, 7.6, 9.15, 4.4, 6.42, "OCHRE", .75, -.3, .7, 6)
    slot(wall, 6.0)
    patch(wall, 3.2, 14.6, 1.35, 1.0, .07, "PRIMER")
    fender(wall, E0, E1, 18.15, (1,))
    lay(slant, [(E0, E1, 0, slant.long, "OCHRE", 0, [(3.0, 3.2, 1.2, .14)])])
    for a in (6.4, 7.6, 8.8):
        window(slant, a, 2.6, .45, .75)
    pad(slant, 5.6, 9.6, 1.35, 1.55, 0, .16, "RIB", .02)                  # an eyebrow over them
    plating(roof, [(0, 7.0), (7.0, 21)], [[], [5.0]], None, 14)
    vent(roof, 2.0, 3.8, 11.0, 14.4, 5, True)
    plating(low, [(0, low.long)], [[]], None, 15)
    plating(belly, [(0, 10.5), (10.5, 21)], [[], [6.0]], None, 16)
    done("Peel", True)


def fins():
    """The radiator: a deep bay of tall fins that got rid of the reactor's heat, bent and missing now."""
    r = random.Random(77)
    faces = roof, slant, wall, low, belly = outer(1)
    bay = (1.2, 8.4, 11.9, 16.9)
    shell(1, LONG, [bay])
    bands(faces, 63)
    lay(wall, [(E0, 5.0, 0, 9.2, "OCHRE", -.05, [(3.0, 2.2, 1.3, .16)]), (5.0, E1, 0, 9.2, "OCHRE", 0, []),
               (E0, 1.1, 11.2, 17.3, "OCHRE", 0, []), (1.1, 8.5, 11.2, 11.8, "OCHRE", 0, []), (1.1, 8.5, 17.0, 17.6, "OCHRE", 0, []), (8.5, E1, 11.2, 17.3, "OCHRE", -.05, [])])
    x0, x1, s0, s1 = bay
    solid(wall, x0, x1, s0, s1, -1.24, -1.12, "RIB")
    for a, b, c, d in ((x0 - .22, x1 + .22, s0 - .25, s0 + .1), (x0 - .22, x1 + .22, s1 - .1, s1 + .25), (x0 - .22, x0 + .12, s0, s1), (x1 - .12, x1 + .22, s0, s1)):
        pad(wall, a, b, c, d, -.4, .20, "GREY", .03, 0, .03)              # its frame
    for s in (s0 + .55, s1 - .55):                                        # the pipes the coolant came through
        rod(wall.at(x0, s, -.75), wall.at(x1, s, -.75), .24, 12, "STEEL")
    n = 22
    for i in range(n):
        x = x0 + .3 + (x1 - x0 - .6) * i / (n - 1)
        if i in (6, 7, 8, 15):                                            # gone
            continue
        lean = r.uniform(-.05, .05) if i not in (5, 9, 14, 16, 17) else r.choice((-1, 1)) * r.uniform(.2, .42)
        short = 1.6 if i in (9, 16) else 0
        hull([wall.at(x + w + k, s, d) for w in (-.045, .045) for s, k in ((s0 + .12, 0), (s1 - .15 - short, lean)) for d in (-1.0, .10 + abs(lean) * .7)], "GREY" if r.random() < .8 else "PRIMER", 0)
    pad(wall, x0 + 2.0, x0 + 2.35, s0, s1, -.3, .14, "RIB", .02)
    pad(wall, x0 + 4.75, x0 + 5.1, s0, s1, -.3, .14, "RIB", .02)
    slot(wall, None, [(5.0, E1 - .15)])
    fender(wall, E0, E1, 18.15, (3,))
    lay(slant, [(E0, 7.2, 0, slant.long, "OCHRE", 0, []), (7.2, E1, 0, slant.long, "OCHRE", -.05, [])])
    pad(slant, 1.3, 6.3, 1.5, 4.2, -.02, .14, "RIB", .02, .4)             # a row of exhausts, one lost
    for i, a in enumerate((2.2, 3.4, 4.6, 5.7)):
        if i == 2:
            ring(slant, a, 2.85, .12, [(0, .40), (.03, .40), (.03, 0)], 16, "VOID")
            continue
        tall = (.75, .62, 0, .78)[i]
        ring(slant, a, 2.85, .10, [(0, .48), (.18, .48), (.20, .38), (tall, .36), (tall + .05, .42), (tall + .16, .42), (tall + .16, .33), (.25, .30), (.25, 0)], 18, "GREY")
    plating(roof, [(0, 12.0), (12.0, 21)], [[5.0], [7.2]], None, 21)
    tube([roof.at(x, s, d) for x, s, d in ((0, 19.2, .03), (2.2, 19.2, .03), (2.7, 18.7, .03), (8.3, 18.7, .03), (8.8, 19.2, .03), (11, 19.2, .03))], .11, 8, "RIB")
    plating(low, [(0, low.long)], [[]], None, 22)
    plating(belly, [(0, 10.5), (10.5, 21)], [[7.0], [4.0]], None, 23)
    done("Fins", True)


def torn_outside(side, torn):
    faces = roof, slant, wall, low, belly = outer(side)
    shell(side, 4.3, [])
    bands(faces, 80 + side, (0,), .2)
    plating(roof, [(0, 4.6), (4.6, 10.2), (10.2, 15.0), (15.0, 21)], [[], [3.4], [], []], torn, 3 + side)
    plating(slant, [(0, 2.6), (2.6, slant.long)], [[]] * 2, torn, 5 + side)
    plating(wall, [(0, 5.0), (5.0, 9.2), (11.2, 15.6), (15.6, 19)], [[], [], [], []], torn, 7 + side)
    plating(low, [(0, low.long)], [[5.0]], torn, 9 + side)
    plating(belly, [(0, 7), (7, 14), (14, 21)], [[5.5], [3.2, 7.8], [5.5]], torn, 11 + side)
    for s in (9.27, 11.13):
        bar(wall, BAND, 5.0 - BAND, s, -.34, .14, .30, "RIB")
    for s, r, mat in ((9.72, .20, "OCHRE"), (10.22, .13, "STEEL"), (10.62, .17, "RIB")):
        far = 5.0 + rng.uniform(.5, 3.0)
        tube([wall.at(0, s, -.12), wall.at(far - 1, s, -.12), wall.at(far - .4, s + .12, 0), wall.at(far, s + .5, .3)], r, 12, mat)
    pad(wall, 1.2, 1.5, 9.36, 11.04, -.33, .06, "RIB", .02)
    hatch(wall, 1.1, 2.8, 12.0, 14.8)
    fender(wall, BAND, 3.0, 18.15)
    vent(roof, 1.0, 2.3, 7.0, 10.2, 5, True)


def inside(side, torn=None, above=None, door=None):
    """`above`: (x0, x1, s0, s1), a hole through the ceiling. `door`: (x0, x1, s), one through the wall, up to s."""
    ceiling, slant, wall = inner(side)
    r = random.Random(20 + side)
    # Lining between the ribs. In the torn piece it's gone further back than the plating.
    for f, rows in ((ceiling, [(0, 6.6), (6.6, 13.4), (13.4, ceiling.long)]), (slant, [(0, slant.long)]), (wall, [(0, 4.1), (4.1, 8.0), (8.0, 12.0), (12.0, wall.long)])):
        for s0, s1 in rows:
            xs = [0] + RIBS + [LONG]
            for x0, x1 in zip(xs, xs[1:]):
                if above and f is ceiling and x1 > above[0] and x0 < above[1] and s1 > above[2] and s0 < above[3]:
                    for a, b in ((s0, min(s1, above[2] - .1)), (max(s0, above[3] + .1), s1)):
                        if b - a > .5:
                            pad(f, x0 + .05, x1 - .05, a + .05, b - .05, -.22, 0, "LINING", .02, 0, .02)
                    continue
                if door and f is wall and s1 > door[2]:
                    if door[2] - s0 > .5:
                        pad(f, x0 + .05, x1 - .05, s0 + .05, door[2] - .05, -.22, 0, "LINING", .02, 0, .02)
                    continue
                if r.random() < .10 and torn is None:
                    continue                                              # one's missing
                pad(f, x0 + .05, x1 - .05, s0 + .05, s1 - .05, -.22, r.choice((0, 0, .04)), "LINING", .02, 0, .02, torn)
    def rib(x, parts, mat="RIB", lean=0.0):
        """A girder round the hold: a web, and a wider flange along its inner edge."""
        for f, s0, s1, m0, m1 in parts:
            for a, b, d0, d1 in ((.13, .13, -.2, .78), (.33, .33, .70, .88)):
                hull([f.at(x + w + lean * (s / f.long), s + (d * .4142 * m), d) for w in (-a, b) for s, m in ((s0, m0), (s1, m1)) for d in (d0, d1)], mat, .015)
            n = int((s1 - s0) / 2.2)
            for i in range(n):                                            # stiffeners on its web
                s = s0 + (s1 - s0) * (i + .5) / n
                bar(f, x - .30 + lean * (s / f.long), x + .30 + lean * (s / f.long), s, 0, .10, .72, mat, 0)
    whole = [(ceiling, 0, ceiling.long, 0, -1), (slant, 0, slant.long, 1, -1), (wall, 0, wall.long, 1, 0)]
    for i, x in enumerate(RIBS):
        if door:
            rib(x, [(ceiling, 0, above[2] - .1, 0, 0) if above else whole[0], whole[1], (wall, 0, door[2], 1, 0)])
        elif above and above[0] < 0:                                      # all that slice's roof is open there: cut off at its edge
            rib(x, [(ceiling, 0, above[2] - .1, 0, 0)] + whole[1:])
        elif above and above[0] < x < above[1]:                           # cut through, and left hanging
            rib(x, [(ceiling, 0, above[2] - .3 - .5 * (i % 2), 0, 0), (ceiling, above[3] + .2, ceiling.long, 0, -1)] + whole[1:])
        elif torn is None or i < 2:
            rib(x, whole)
        elif i == 2:                                                      # bare, past the plating, with a length gone
            rib(x, [(ceiling, 0 if side > 0 else 6.0, ceiling.long, 0, -1), (slant, 0, slant.long, 1, -1), (wall, 0, 9.0 if side > 0 else wall.long, 1, 0)], lean=.25)
            if side > 0:
                rib(x + .2, [(wall, 11.5, wall.long, 0, 0)], lean=-.3)
        else:                                                             # only stumps of the last
            rib(x, [(wall, 9.4 if side > 0 else 11.6, wall.long, 0, 0)], lean=-.5)
    # Stringers along the hold, from rib to rib. Where it's torn they stick out, bent.
    for f, ss in ((ceiling, (3.4, 10.0, 16.6)), (slant, (2.26,)), (wall, (2.0, 6.0, 10.0, 14.0))):
        for s in ss:
            if door and f is wall and s > door[2]:
                continue
            if above and above[0] < 0 and f is ceiling and above[2] < s:
                continue
            if above and f is ceiling and above[2] < s < above[3]:        # what's left of it, bent down at the hole
                for x0, x1, x2 in ((0, above[0] - .2, above[0] + 1.5), (LONG, above[1] + .2, above[1] - .9)):
                    bar(f, min(x0, x1), max(x0, x1), s, 0, .26, .34, "RIB")
                    hull([f.at(x, s + a + w, .17 + d + h) for x, a, d in ((x1, 0, 0), (x2, .3, .9)) for w in (-.13, .13) for h in (-.17, .17)], "RIB", .012)
            elif torn is None:
                bar(f, 0, LONG, s, 0, .26, .34, "RIB")
            else:
                bar(f, 0, 4.4, s, 0, .26, .34, "RIB")
                far = r.uniform(7.4, 10.6)
                down, away = r.uniform(-.3, 1.3), r.uniform(-1.0, 1.0)
                path = [(4.3, 0, 0), (6.2, 0, .02), (6.2 + (far - 6.2) * .5, away * .25, down * .3), (far, away, down)]
                for (x0, a0, d0), (x1, a1, d1) in zip(path, path[1:]):
                    hull([f.at(x, s + a + w, .17 + d + h) for x, a, d in ((x0 - .03, a0, d0), (x1 + .03, a1, d1)) for w in (-.13, .13) for h in (-.17, .17)], "RIB", .012)
    # The hold's floor: worn plates, with a kerb at the wall. It isn't torn: robots cross it.
    zs = [0, 4.4, 9.0, 13.6, 18.4, 22.5]
    floor = Face((0, 0), (0, 22.5), (1, 0), side)
    for j, (a, b) in enumerate(zip(zs, zs[1:])):
        cuts = [0, 5.5, LONG] if j % 2 else [0, 2.75, 8.25, LONG]
        for x0, x1 in zip(cuts, cuts[1:]):
            gap0, gap1 = (.03 if x0 else 0), (.03 if x1 < LONG else 0)
            pad(floor, x0 + gap0, x1 - gap1, a + .03, b - .03, -.31, 0, "DECK", .015, 0, 0)
    pad(floor, 0, LONG, 8.86, 9.14, -.05, .004, "LINE", 0, 0, 0)
    if not door:
        along(0, LONG, [(-.3, 22.45 * side), (.0, 22.45 * side), (.95, (IN_Z - .05) * side), (-.3, (IN_Z - .05) * side)], "RIB", .03)
    if torn is None:
        rod(wall.at(0, 4.9, .5), wall.at(LONG, 4.9, .5), .16, 10, "OCHRE")  # pipes and a cable run through the ribs
        rod(wall.at(0, 5.35, .45), wall.at(LONG, 5.35, .45), .09, 8, "STEEL")
        for x0, x1 in ((0, above[0] - .3), (above[1] + .6, LONG)) if above else ((0, LONG),):
            if x1 - x0 > .5:
                rod(ceiling.at(x0, 12.2, .45), ceiling.at(x1, 12.2, .45), .20, 10, "GREY")
    else:
        rod(wall.at(0, 4.9, .5), wall.at(5.9, 4.9, .5), .16, 10, "OCHRE")
        tube([wall.at(0, 5.35, .45), wall.at(6, 5.35, .45), wall.at(7.6, 5.9, .9), wall.at(8.4, 7.2, 1.2)], .09, 8, "STEEL")
        rod(ceiling.at(0, 12.2, .45), ceiling.at(5.2, 12.2, .45), .20, 10, "GREY")
        for s, x, drop, swing in ((2.6, 5.4, 5.5, .5), (8.1, 5.0, 8.2, -.7), (13.0, 5.5, 4.2, .9), (15.4, 4.8, 9.5, .3)):   # cables hanging out of the roof
            drop *= r.uniform(.7, 1.1)
            tube(kit.curve([ceiling.at(x - 1.5, s, -.1), ceiling.at(x, s + .1, .3), ceiling.at(x + .8, s + swing * .4, drop * .45), ceiling.at(x + .7, s + swing, drop)], 5), .075, 7, "CABLE")
        # What's under the floor, laid bare: its girders, and the plates' ragged edge.
        for z in (3.0, 8.5, 14.0, 19.5):
            along(4.0, LONG - .3, [(-.31, (z - .3) * side), (-.31, (z + .3) * side), (-.5, (z + .3) * side), (-.5, (z - .3) * side)], "RIB", .015)
            hull([g(x, y, (z + w) * side) for w in (-.1, .1) for x, y in ((4, -.4), (LONG - .5, -.4), (LONG - .7, -1.4), (6.0, BELLY + .4), (4, BELLY + .4))], "RIB", .015)
        for x in (7.4, 9.8):
            box(x - .12, x + .12, -1.15, -.31, *sorted((0, 21.8 * side)), "RIB", .015)


def finer(piece, mat, n):
    """How sharp a face is painted, next to the outside walls': they're what's seen most, close to. n is Blender's: z is up, y across."""
    if piece in ("Parts", "Frame"):
        return .5 if n.z < -.85 else 1.0
    way = "up" if n.z > .85 else "down" if n.z < -.85 else "end" if abs(n.x) > .7 else "side"
    if piece == "Inside":
        return {"up": 1.0, "down": .55, "end": .45, "side": .70}[way]
    if mat in ("OCHRE", "PALE", "PRIMER", "FRESH", "HAZARD"):
        return {"up": .60, "down": .32, "end": .35, "side": 1.0}[way]
    k = {"up": .50, "down": .30, "end": .35, "side": .75}[way]
    return k if piece != "Torn" else .55 if mat == "DECK" and way == "up" else k * .6


def unwrap(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    o.data.uv_layers.new(name="UVMap")
    o.data.uv_layers[0].uv.foreach_set("vector", np.zeros(len(o.data.loops) * 2, dtype=np.float32))
    painted = [m.name not in UNPAINTED for m in o.data.materials]
    o.data.polygons.foreach_set("select", [painted[p.material_index] for p in o.data.polygons])
    bpy.context.scene.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=.0004, area_weight=.2)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = o.data.uv_layers[0].uv
    for p in o.data.polygons:
        k = finer(o.name, o.data.materials[p.material_index].name, p.normal)
        for i in p.loop_indices if k != 1.0 else ():
            layer[i].vector *= k
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=.0006, margin_method="FRACTION")
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(o.data.loops) * 2, dtype=np.float32)
    layer = o.data.uv_layers[0].uv
    layer.foreach_get("vector", uv)
    uv = uv.reshape(-1, 2)
    flat = real = 0.0
    for p in o.data.polygons:
        if o.data.materials[p.material_index].name in ("OCHRE", "PALE") and abs(p.normal.y) > .9:
            q = uv[list(p.loop_indices)]
            flat += abs(sum(q[i][0] * q[i - 1][1] - q[i - 1][0] * q[i][1] for i in range(len(q)))) / 2
            real += p.area
    print("   UV %s: walls at %.1f mm per pixel, at 6144" % (o.name, 1000 * math.sqrt(real / max(flat, 1e-9)) / 6144), flush=True)


def done(name, half):
    finish(name, (0, 0, 0))
    o = bpy.data.objects[name]
    if "tear" not in o.data.attributes:
        o.data.attributes.new("tear", "FLOAT", "POINT")
    unwrap(o)
    if half:                                                              # its other half, for the shading and to look at
        other = bpy.data.objects.new("OTHER_" + name, o.data)
        other.rotation_euler.z = math.pi
        other.location.x = LONG
        bpy.context.collection.objects.link(other)
    skins = [p for p in o.data.polygons if o.data.materials[p.material_index].name not in UNPAINTED]
    print("   KEPT", name, sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles,", round(sum(p.area for p in skins)), "m2 to paint", flush=True)


if __name__ == "__main__":                                                # make_wreck_parts.py uses all of the above
    mount()
    peel()
    fins()
    inside(1)
    done("Inside", True)
    plates, lining = Tear(6.6, 1.5, 1.9, 4), Tear(5.6, 1.1, 1.3, 9)
    for side in (1, -1):
        torn_outside(side, plates)
        inside(side, lining)
    done("Torn", False)
    kit.save("wreck.blend")
