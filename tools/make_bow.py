"""Models the wreck's bow, cut off and propped up on the clifftop -> art/wreck_bow.blend, from its concept sheet.

    blender -b --python tools/make_bow.py          (REPLACES art/wreck_bow.blend)

Then tools/bake_wreck.py paints it, and tools/export_wreck.py takes it into the game, where RCWreck.bow() puts it in.

    Bow     its nose's tip at x 0, cut off at x 34 or so, y 0 the ground and z 0 its middle. Closed off by a bulkhead 2 m into the cut

A long flat-sided wedge, a scowl of slim windows under a heavy brow, and a split red jaw. The front's plated facet by facet, off
convex shapes (armour()); the back's as make_engine.py's, whose tools it uses, with make_wreck.py's.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_engine import *
import make_engine as engine

BODY, WALL, CUT = 15.0, 31.6, 33.5                                        # where the nose ends, the bulkhead is, and more or less the cut
RND = [(14.6, 5.8), (11.2, 10.6), (6.0, 10.6), (2.6, 7.4)]                # the body's section, y and z, from its roof's edge to its belly's: as in build/wreck.gd
glass = kit.mats["GLASS"] = bpy.data.materials.new("GLASS")
glass.use_nodes = True
glass.diffuse_color = (.05, .08, .10, 1)


# ---------------------------------------------------------------- armour on any convex shape
class Facet:
    """One flat side of a shape. x runs along the ship as near as it can (or across it, on what faces forward), s down or out from its middle."""
    side, start = 1, 0.0

    def __init__(self, points, out):
        self.points = [Vector(p) for p in points]                         # in the game's axes, in order
        self.n = Vector(out).normalized()
        self.o = sum(self.points, Vector()) / len(points)
        along_ = Vector((1, 0, 0)) if abs(self.n.x) < .75 else Vector((0, 0, 1))
        self.x = (along_ - self.n * along_.dot(self.n)).normalized()
        self.s = self.n.cross(self.x)
        if self.s.y > .05 or abs(self.s.y) <= .05 and self.s.z * self.o.z < 0:
            self.s = -self.s

    def at(self, x, s, d):
        return g(*(self.o + self.x * x + self.s * s + self.n * d))

    def flat(self, points):
        return [((p - self.o).dot(self.x), (p - self.o).dot(self.s)) for p in points]


def both(points):
    return [q for x, y, z in points for q in ((x, y, z), (x, y, -z))]


def facets(points, merge):
    bm = bmesh.new()
    for p in points:
        bm.verts.new(kit.at(g(*p)))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(merge), verts=bm.verts, edges=bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    game = lambda v: Vector((v.x, v.z, -v.y))
    found = [Facet([game(v.co) for v in f.verts], game(f.normal)) for f in bm.faces]
    corners = []
    for v in bm.verts:                                                    # and the same shape a plate's thickness further in
        ns = np.array([f.normal for f in v.link_faces])
        corners.append(tuple(game(v.co + Vector(np.linalg.lstsq(ns, np.full(len(ns), -.32), rcond=None)[0]))))
    bm.free()
    return found, corners


def split(polygon, at_, way):
    """The parts of a flat polygon on either side of a plane."""
    parts = []
    for k in (1, -1):
        out = []
        for a, b in zip(polygon, polygon[1:] + polygon[:1]):
            p, q = (a - at_).dot(way) * k, (b - at_).dot(way) * k
            if p >= 0:
                out.append(a)
            if p * q < 0:
                out.append(a + (b - a) * (p / (p - q)))
        if len(out) > 2:
            parts.append(out)
    return parts


def shrunk(flat, by):
    """A convex outline with every side moved in."""
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(flat, flat[1:] + flat[:1]))
    if area < 0:
        flat = flat[::-1]
    lines = []
    for a, b in zip(flat, flat[1:] + flat[:1]):
        w = math.dist(a, b)
        if w > 1e-3:
            n = (-(b[1] - a[1]) / w, (b[0] - a[0]) / w)
            lines.append((n, n[0] * a[0] + n[1] * a[1] + by))
    out = []
    for (n, c), (m, e) in zip(lines[-1:] + lines[:-1], lines):
        det = n[0] * m[1] - n[1] * m[0]
        if abs(det) > 1e-4:
            out.append(((c * m[1] - e * n[1]) / det, (n[0] * e - m[0] * c) / det))
    if len(out) < 3 or any(n[0] * x + n[1] * y < c - 1e-3 for n, c in lines for x, y in out):          # there's nothing left of it that far in
        return []
    return out


def slab(face, flat, d0, d1, mat, bevel=.035, bolted=False):
    """A plate of any convex outline, on a face."""
    a, b = shrunk(flat, .03), shrunk(flat, .06)
    if not a or not b:
        return
    hull([face.at(x, s, d0) for x, s in a] + [face.at(x, s, d1) for x, s in b], mat, bevel)
    drop_back(face, d0)
    xs, ss = [p[0] for p in a], [p[1] for p in a]
    if mat in ("OCHRE", "PALE", "PRIMER"):
        mark(face, min(xs), max(xs), min(ss), max(ss))
    if bolted:
        bolts(face, [p for p in shrunk(flat, .40)], d1)


def armour(points, cuts=lambda f: (), mats=lambda f, spot: "OCHRE", thick=.32, up=lambda f, spot: 0.0, core=True, bolted=True, merge=1.5):
    """Plates all over the shape wrapped round some points, cut up by planes: cuts(facet) gives (a point on it, its normal)."""
    found, inside_ = facets(points, merge)
    if core:
        hull([g(*p) for p in inside_], "VOID", 0)
    for f in found:
        parts = [f.points]
        for at_, way in cuts(f):
            parts = [q for p in parts for q in split(p, Vector(at_), Vector(way))]
        for p in parts:
            spot = sum(p, Vector()) / len(p)
            mat = mats(f, spot)
            flat = f.flat(p)
            size = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(flat, flat[1:] + flat[:1]))) / 2
            if mat and size > .05:
                slab(f, flat, -thick, up(f, spot), mat, .035, bolted and size > 4 and mat != "RIB")
    return found


def towards(found, way):
    return max(found, key=lambda f: f.n.dot(Vector(way).normalized()))


# ---------------------------------------------------------------- its front
def deck(x):
    """How high the top of the nose is."""
    return 8.6 + 6.0 * x / BODY


def nose():
    r = random.Random(3)
    points = both([(0, 8.6, 4.4), (0, 8.175, 5.0), (.3, 6.98, 5.135), (8.0, 9.354, 8.6), (8.0, 6.47, 8.6), (BODY, *RND[0]), (BODY, *RND[1]), (BODY, 6.0, 10.6)])   # every side of it's flat
    def cuts(f):
        if f.n.y > .8:                                                    # its top: long lines running back from the tip
            return [((0, 0, k * .9), (.10, 0, -k)) for k in (1, -1)] + [((4.6, 0, 0), (1, 0, 0))]
        if f.n.y < -.8 or f.n.x < -.8:
            return [((6.0, 0, 0), (1, 0, 0)), ((0, 0, 0), (0, 0, 1))]
        return [((5.6, 0, 0), (1, .35, 0)), ((11.4, 0, 0), (1, .35, 0))] if f.n.y > .3 else [((4.6, 0, 0), (1, -.25, 0))]
    def mats(f, spot):
        if f.n.x > .8:
            return None
        if f.n.y < -.8:
            return "RIB"
        if spot.z > 0 and 6 < spot.x < 11 and f.n.y > .3 and f.n.y < .8:
            return "GREY"
        return "OCHRE"
    found = armour(points, cuts, mats, up=lambda f, s: r.choice((0, 0, -.05)))
    # Its tip: a hard edge, chipped to the primer, with a tow shackle under it.
    for k in (1, -1):
        hull([g(x, y, k * z) for x, y, z in ((-.18, 8.55, .1), (-.18, 8.55, 4.3), (-.12, 7.5, .1), (-.12, 7.5, 5.0), (.35, 8.86, .1), (.35, 8.86, 4.45), (.4, 7.2, .1), (.4, 7.2, 5.2))], "GREY", .06)
        side = max((f for f in found if f.o.z * k > 0 and abs(f.n.y) < .2), key=lambda f: -f.o.x)
        spot = side.flat([Vector((2.9, 7.75, 6.3 * k))])[0]                # two lamps in a housing, like eyes
        slab(side, [(spot[0] + a, spot[1] + b) for a, b in ((-1.15, -.35), (-.8, -.7), (.8, -.7), (1.15, -.35), (1.15, .35), (.8, .7), (-.8, .7), (-1.15, .35))], -.1, .28, "RIB", .05)
        for a in (-.5, .5):
            ring(side, spot[0] + a, spot[1], .26, [(0, .40), (.16, .40), (.16, .30), (.04, .28), (.04, 0)], 18, "GREY")
            ring(side, spot[0] + a, spot[1], .28, [(.05, .27), (.08, 0)], 18, "GLASS")
    # What the breakers bolted over the seam down its middle.
    top = towards(found, (0, 1, 0))
    for x, w in ((2.2, .8), (6.3, .7)):
        p = top.flat([Vector((x, deck(x), 0))])[0]
        pad(top, p[0] - .55, p[0] + .55, p[1] - w, p[1] + w, 0, .14, "GREY" if x < 3 else "OCHRE", .03, .2)
        bolts(top, [(p[0] + a, p[1] + b * (w - .22)) for a in (-.35, .35) for b in (-1, 1)], .14, .08)


def visor():
    """The strip of windows round its brow's underside, and the brow, that comes down in the middle."""
    a, b, c = Vector((7.9, 11.5, 3.5)), Vector((10.4, 14.3, 3.0)), Vector((14.6, 13.0, 5.8))
    n = (b - a).cross(c - a)
    z = a.z - (n.x * (14.6 - a.x) + n.y * (14.9 - a.y)) / n.z             # so its side is flat
    found = armour(both([tuple(a), tuple(b), tuple(c), (14.6, 14.9, z), (22, 14.2, 4.9), (22, 13.0, 5.4)]), mats=lambda f, s: "RIB" if f.n.x < -.15 else "OCHRE", bolted=False)
    front = towards(found, (-1, .9, 0))
    sides = [towards(found, (-.4, .4, k)) for k in (1, -1)]
    def pane(f, quad, kind):
        """A window: a chunky frame, dark glass sunk in it, and maybe a hole through that, or a plate over it."""
        quad = [f.flat([Vector(p)])[0] for p in quad]
        for p, q in zip(quad, quad[1:] + quad[:1]):
            w = math.dist(p, q)
            u = ((q[0] - p[0]) / w, (q[1] - p[1]) / w)
            hull([f.at(p[0] + u[0] * t - u[1] * v, p[1] + u[1] * t + u[0] * v, d) for t in (-.10, w + .10) for v in (-.13, .13) for d in (-.05, .22)], "GREY", .03)
        hull([f.at(x, s, d) for x, s in quad for d in (-.04, .05)], "GLASS", 0)
        m = (sum(p[0] for p in quad) / 4, sum(p[1] for p in quad) / 4)
        r = random.Random(kind + str(round(m[0], 1)))
        if kind == "cracked":                                             # jagged, with cracks running out of it to the frame
            spikes = [(math.tau * i / 9, r.uniform(.20, .42) if i % 2 else r.uniform(.45, .62)) for i in range(9)]
            for (t0, q0), (t1, q1) in zip(spikes, spikes[1:] + spikes[:1]):
                hull([f.at(m[0] + math.cos(t) * q, m[1] + math.sin(t) * q * .8, d) for t, q in ((0, 0), (t0, q0), (t1, q1)) for d in (.04, .062)], "VOID", 0)
                far = min(.95, q0 + r.uniform(.2, .5))
                ps = [(m[0] + math.cos(t0) * q, m[1] + math.sin(t0) * q * .75) for q in (q0, far)]
                hull([f.at(x + dx, s + dy, d) for (x, s) in ps for dx, dy in ((-.012, -.012), (.012, .012), (.012, -.012)) for d in (.04, .058)], "STEEL", 0)
        if kind == "covered":
            patch(f, m[0] - .05, m[1], .86, .80, .07, "PRIMER", .20)
            bolts(f, [(m[0] - .05, m[1])], .27, .10)
    def row(low0, high0, low1, high1, n, kinds, f):
        at_ = lambda t, h: (Vector(low0).lerp(Vector(low1), t)).lerp(Vector(high0).lerp(Vector(high1), t), h)
        for i, kind in enumerate(kinds):
            t0, t1 = (i + .06) / n, (i + .94) / n
            pane(f, [at_(t0, .24), at_(t1, .24), at_(t1, .92), at_(t0, .92)], kind)
    flip_ = lambda p, k: (p[0], p[1], p[2] * k)
    row(flip_(a, -1), flip_(b, -1), a, b, 4, ("", "", "cracked", ""), front)
    for k, f in zip((1, -1), sides):
        d = (14.6, 14.9, z)
        near = [flip_(p, k) for p in (a, b, c, d)]
        row(near[0], near[1], tuple(Vector(near[0]).lerp(Vector(near[2]), .86)), tuple(Vector(near[1]).lerp(Vector(near[3]), .86)), 3, ("cracked", "", "") if k < 0 else ("", "covered", ""), f)
    lower = [(8.6, 13.4, 0)] + both([(9.4, 14.05, 3.7), (15.2, 14.6, 6.2), (23.0, 13.9, 5.2)])
    upper = [(9.5, 14.9, 0)] + both([(10.6, 15.0, 3.1), (15.6, 15.5, 4.9), (23.6, 14.7, 4.2)])
    armour(lower + upper, lambda f: [((0, 0, 0), (0, 0, 1))] if f.n.y > .6 and f.o.x < 15 else [((19.4, 0, 0), (1, 0, 0))] if f.n.y > .6 else [],
           lambda f, s: "RIB" if f.n.y < -.5 else "GREY" if s.x > 19.4 and f.n.y > .6 else "OCHRE", merge=9)


def jaw():
    """Under the nose: the dark gap with its workings, and the red bumper in two halves."""
    points = both([(7.6, 6.5, 8.48), (7.9, 6.0, 8.57), (BODY, 6.5, 10.6), (10.0, 2.6, 5.97), (BODY, 2.6, 7.4), (BODY, 6.0, 10.6)])
    armour(points, lambda f: [((0, 0, 0), (0, 0, 1)), ((11, 0, 0), (1, 0, 0))], lambda f, s: None if abs(f.n.x) > .95 or f.n.y > .8 else "RIB" if f.n.x < -.6 or f.n.y < -.8 else "OCHRE", merge=3)
    for z, q, mat in ((-3.6, .34, "STEEL"), (-2.2, .22, "OCHRE"), (2.5, .22, "STEEL"), (3.7, .34, "RIB")):      # pipes out of the wall and up into the nose
        tube(kit.curve([g(8.9, 4.4, z), g(7.2, 4.5, z), g(5.9, 5.3, z), g(5.3, 7.0, z)], 5), q, 12, mat)
        tube([g(6.75, 4.55, z), g(6.45, 4.75, z)], q * 1.2, 12, "RIB")
    for z in (-.55, .55):                                                 # and two against the wall, in the gap between the halves
        tube(kit.curve([g(9.4, 3.1, z), g(8.6, 4.0, z), g(7.9, 5.2, z), g(7.5, 7.0, z)], 5), .30, 12, "RIB")
    for k in (1, -1):
        block = lambda ps, mat, bevel=.07: hull([g(x, y, z * k) for x, y, z in ps], mat, bevel)
        for z in (2.6, 4.2):                                              # what it hangs on
            block([(x, y, z + w) for w in (-.32, .32) for x, y in ((3.7, 3.7), (3.7, 4.9), (8.8, 3.2), (8.0, 5.9))], "RIB", .04)
        block([(3.4, 3.4, z) for z in (1.6, 5.8)] + [(3.4, 4.8, z) for z in (1.6, 5.8)] + [(4.1, 3.4, z) for z in (1.6, 5.8)] + [(4.1, 4.8, z) for z in (1.6, 5.8)], "RIB", .04)
        front = [(1.25, 5.6, 1.0), (1.0, 4.7, 1.0), (2.1, 2.9, 1.9), (1.7, 5.6, 5.0), (1.45, 4.7, 5.2), (2.5, 2.9, 4.6)]
        back = [(2.5, 5.6, 1.0), (3.1, 3.0, 1.9), (3.0, 5.6, 5.0), (3.5, 3.0, 4.6)]
        side = [(1.7, 5.6, 5.0), (1.45, 4.7, 5.2), (2.5, 2.9, 4.6), (6.9, 5.7, 8.0), (6.9, 4.8, 8.25), (6.6, 3.3, 7.3), (3.0, 5.6, 4.6), (3.5, 3.0, 4.2), (7.2, 5.7, 6.9), (7.2, 3.3, 6.4)]
        for ps in (front + back, side):
            ps = [(x, y, z * k) for x, y, z in ps]
            found = armour(ps, mats=lambda f, s: "PRIMER", core=True, bolted=False, merge=14)
            face = towards(found, (-1, -.1, .15 * k) if ps[0][0] < 1.3 else (-.55, 0, k))
            slab(face, shrunk(face.flat(face.points), .32), -.02, .20, "PRIMER" if ps[0][0] > 1.3 or k > 0 else "GREY", .05)
            bolts(face, shrunk(face.flat(face.points), .62), .20, .12)


def shoulders():
    lean = lambda y: 15.0 + (y - 12.0) * .85                              # its front's flat, and slopes back
    for k in (1, -1):
        pts = [(14.1, 5.9), (16.75, 6.35), (16.35, 8.35), (12.2, 9.15)]
        found = armour([(x, y, z * k) for y, z in pts for x in (lean(y), 31.0 - (y - 12) * .12)], lambda f: [((x, 0, 0), (1, 0, 0)) for x in ((23.0, 27.0) if k > 0 else (25.0,))] if abs(f.n.x) < .5 else [],
                       lambda f, s: None if f.n.y < -.5 else "RIB" if f.n.x > .8 else "GREY" if k > 0 and 23 < s.x < 27 and abs(f.n.z) > .5 else "OCHRE", merge=3)
        f = min(found, key=lambda f: f.n.x)
        rim = shrunk(f.flat(f.points), .30)                               # its vent, in the same shape
        slab(f, rim, -.1, .16, "RIB", .04)
        deep = shrunk(rim, .22)
        slab(f, deep, 0, .17, "VOID", 0)
        ys = [p[1] for p in deep]
        n = 7
        for i in range(n):
            s0 = min(ys) + (max(ys) - min(ys)) * (i + .25) / n
            xs = [p[0] + (q[0] - p[0]) * (s0 + .15 - p[1]) / (q[1] - p[1]) for p, q in zip(deep, deep[1:] + deep[:1]) if (p[1] - s0 - .15) * (q[1] - s0 - .15) < 0]
            if len(xs) == 2 and max(xs) - min(xs) > .4 and not (k < 0 and i == 3):
                hull([f.at(x, s, d) for x in (min(xs) + .04, max(xs) - .04) for s, d in ((s0, .12), (s0 + .08, .12), (s0 + .26, .30), (s0 + .34, .30))], "GREY", 0)


# ---------------------------------------------------------------- its body, and where it was cut
def section(side, out=0.0):
    ps = [(14.6, 0), *RND, (2.6, 0)]
    faces = []
    for (y0, z0), (y1, z1) in zip(ps, ps[1:]):
        w = math.dist((y0, z0), (y1, z1))
        faces.append(Face((y0, z0), (y1, z1), ((z1 - z0) / w, -(y1 - y0) / w), side))
    return chain(faces)


def outline(off):
    """The section's points, moved in by `off`."""
    faces = [(f.out, f.out[0] * f.a[0] + f.out[1] * f.a[1] - off) for f in section(1)]
    right = []
    for (n, c), (m, e) in zip(faces, faces[1:]):
        det = n[0] * m[1] - n[1] * m[0]
        right.append(((c * m[1] - e * n[1]) / det, (n[0] * e - m[0] * c) / det))
    return right + [(y, -z) for y, z in right]


HOLE = (26.3, 30.2, .45, 3.1)                                             # on the wall: a plate gone


def body():
    along(BODY - .6, WALL, outline(.32), "VOID", 0)
    kit.cut(kit.pieces[-1], lambda: [solid(section(1)[2], *HOLE, -1.24, .5)])
    tear = Tear(CUT, .55, 1.2, 8)
    r = random.Random(6)
    x0 = BODY + .05
    for side in (1, -1):
        roof, slant, wall, low, belly = faces = section(side)
        pad(roof, 23.4, 40, .03, 5.77, -.32, 0, "OCHRE", .035, 0, .03, tear, .2)
        pad(roof, x0, 23.35, .03, 5.77, -.32, -.05, "OCHRE")
        for s0, s1, shift in ((0, 1.5, -.7), (1.5, slant.long, .3)):
            pad(slant, 24, 40, s0 + .03, s1 - .03, -.32, 0, "OCHRE", .035, 0, .03, tear, shift)
        pad(slant, x0, 23.95, .03, slant.long - .03, -.32, 0, "OCHRE")
        # The wall: kept calm, for its name (build/wreck.gd).
        lay(wall, [(x0 - .03, 20.6, 0, wall.long, "OCHRE", 0, []), (20.6, 26.2, 0, wall.long, "OCHRE", -.05, [(24.6, 4.3, 1.2, .10)] if side < 0 else [])])
        if side > 0:
            a, b, c, d = HOLE
            lay(wall, [(26.2, b + .1, 0, c - .05, "OCHRE", 0, []), (26.2, b + .1, d + .05, wall.long, "OCHRE", 0, [])])
            pad(wall, b + .13, 40, .03, 2.9, -.32, 0, "OCHRE", .035, 0, .03, tear, -.3)
            pad(wall, b + .13, 40, 2.96, wall.long - .03, -.32, 0, "OCHRE", .035, 0, .03, tear, -1.2)
            innards(wall, a, b, c, d, 11, 3)
            peeled(wall, a + .05, b - 1.1, c + .3, d + .02, "OCHRE", 1.15, .3, .8, 5)
        else:
            pad(wall, 26.23, 40, .03, 2.5, -.32, 0, "OCHRE", .035, 0, .03, tear, .3)
            pad(wall, 26.23, 40, 2.56, wall.long - .03, -.32, -.05, "GREY", .035, 0, .03, tear, -.8)
        for f, cut_ in ((low, 24.5), (belly, 22)):
            pad(f, x0, cut_, .03, f.long - .03, -.32, 0, "OCHRE" if f is low else "RIB")
            pad(f, cut_ + .06, 40, .03, f.long - .03, -.32, 0, "OCHRE" if f is low else "RIB", .035, 0, .03, tear, -.2)
        # The strap round it where the nose begins, that hides the joint.
        for i, f in enumerate(faces[:4]):
            k0, k1 = (0 if i == 0 else -.10), .10
            hull([f.at(x, s, d) for x in (BODY - .32, BODY + .32) for s, d in ((k0 * 0, -.3), (f.long, -.3), (k0 * -1 * 0 + (0 if i == 0 else -.06), .14), (f.long + .06, .14))], "GREY" if i == 1 else "RIB", .03)
            bolts(f, [(BODY, s) for s in (.8, f.long / 2, f.long - .8)], .14, .09)
        # Inside the cut: its lining, ribs, stringers and pipes, sawn through unevenly.
        for f in faces:
            n = max(1, round(f.long / 1.6))
            for i in range(n):
                solid(f, WALL - .1, r.uniform(32.4, 33.4), f.long * i / n + .03, f.long * (i + 1) / n - .03, -.95, -.84, "LINING")
        for x, gone in ((WALL + .35, ()), (33.0, (1,) if side > 0 else (2,))):
            for i, f in enumerate(faces):
                if i not in gone:
                    hull([f.at(x + w, s, d) for w in (-.14, .14) for s, d in ((0, -.34), (f.long, -.34), (.4 if i else 0, -.95), (f.long - .4 if i < 4 else f.long, -.95))], "RIB", .02)
        for f, ss in ((roof, (2.4,)), (slant, (1.0, 4.4)), (wall, (1.4, 3.8)), (low, (2.2,)), (belly, (3.5,))):
            for s in ss:
                spar(f, s, WALL, r.uniform(33.8, 35.3), r.uniform(-.8, .3), r.uniform(-.7, .7))
        for s, far in ((2.5, 34.6), (2.9, 33.9)):
            tube([wall.at(WALL, s, -.65), wall.at(far - 1.2, s, -.65), wall.at(far - .4, s + .12, -.5), wall.at(far, s + .45, -.1)], .15, 10, "STEEL" if far > 34 else "OCHRE")
    # The bulkhead, with a big round door, shut.
    w = Upright(WALL, 1)
    along(WALL - .05, WALL + .08, outline(.5), "LINING", 0)
    for z in (-7.4, -3.9, 3.9, 7.4):
        a, b = (5.1, 15.9) if abs(z) < 5 else (6.9, 14.4)
        pad(w, z - .18, z + .18, a, b, .06, .48, "RIB", .02)
    for s in (7.4, 13.4):
        pad(w, -8.2 if s < 8 else -9.4, 8.2 if s < 8 else 9.4, s - .16, s + .16, .06, .38, "RIB", .02)
    for z0, z1, s0, s1 in ((-3.6, 3.6, 5.0, 7.1), (4.2, 7.1, 7.7, 13.1), (-7.1, -4.2, 7.7, 13.1), (-3.6, 3.6, 13.7, 15.8), (7.7, 9.5, 8.3, 12.6), (-9.5, -7.7, 8.3, 12.6)):
        pad(w, z0, z1, s0, s1, .06, .17, r.choice(("LINING", "GREY", "LINING")), .03, .25)
    ring(w, 0, 10.4, .06, [(0, 3.1), (.42, 3.1), (.55, 2.95), (.55, 2.5), (.35, 2.4), (.35, 1.0), (.55, .9), (.62, .7), (.62, 0)], 32, "GREY")
    for i in range(6):
        t = math.tau * (i + .5) / 6
        c, s = math.cos(t), math.sin(t)
        hull([w.at(c * q - s * v, 10.4 + s * q + c * v, d) for q in (.8, 2.6) for v in (-.15, .15) for d in (.3, .60)], "RIB", .02)


def roof_things():
    roof = Face((14.6, 0), (14.6, 1), (1, 0), 1)
    box(23.6, 27.6, 14.5, 15.0, -1.7, 1.7, "GREY", .08)                   # the plinth its mast stood on
    hull([g(x, y, z) for x, y, z in both([(24.2, 15.0, 1.1), (27.0, 15.0, 1.1), (24.9, 15.9, .6), (26.3, 15.9, .6)])], "RIB", .05)
    bolts(Face((15.0, 0), (15.0, 1), (1, 0), 1), [(x, z) for x in (23.9, 27.3) for z in (-1.35, 1.35)], 0, .11)
    rod(g(25.4, 15.7, .2), g(27.0, 19.6, .35), .24, 12, "GREY")
    rod(g(27.0, 19.6, .35), g(27.5, 20.5, .15), .17, 10, "STEEL")
    rod(g(25.9, 15.7, -.35), g(26.5, 18.2, -.5), .13, 10, "STEEL")
    hatch(roof, 28.6, 31.2, -1.3, 1.3)
    for z in (-3.3, 3.3):
        rod(g(23.6, 14.85, z), g(31.4, 14.85, z), .24, 12, "STEEL" if z > 0 else "OCHRE")
        for x in (24.6, 27.4, 30.2):
            box(x - .16, x + .16, 14.55, 15.12, z - .36, z + .36, "RIB", .02)


def stubs():
    """What's left of its fins: thick, and snapped off."""
    for k in (1, -1):
        root, tip = [(26.0, 5.55), (32.2, 5.55), (26.4, 6.75), (32.2, 6.75)], [(28.7, 5.85), (32.6, 5.85), (28.9, 6.5), (32.6, 6.5)]
        armour([(x, y, 10.5 * k) for x, y in root] + [(x, y, 12.3 * k) for x, y in tip], lambda f: [((29.8, 0, 0), (1, 0, 0))] if abs(f.n.y) > .8 else [], lambda f, s: None if f.n.z * k < -.8 else "RIB" if f.n.z * k > .8 else "OCHRE", bolted=False)
        r = random.Random(5 + k)
        for i in range(5):                                                # its spars, bent where they broke
            x = 29.2 + i * .75
            hull([g(x + w, y, z * k) for w in (-.10, .10) for y, z in ((5.95, 12.1), (6.4, 12.1), (6.1 + r.uniform(-.35, .1), 12.4 + r.uniform(.2, .8)), (6.25, 12.4 + r.uniform(.1, .5)))], "STEEL" if i % 2 else "GREY", .01)


# ---------------------------------------------------------------- what it stands on
LEGS = (17.0, 23.2, 29.4)


def stands():
    for x in LEGS:
        for k in (1, -1):
            block = lambda ps, mat, bevel=.04: hull([g(x + a, y, z * k) for a, y, z in ps], mat, bevel)
            wide = lambda w, ps: [(a, y, z) for a in (-w, w) for y, z in ps]
            block(wide(1.5, [(-1.2, 7.2), (.30, 7.2), (-1.2, 14.2), (.30, 14.2)]), "RIB", .06)
            for a in (-1.1, 1.1):
                for z in (7.9, 12.0, 13.7):
                    stud(g(x + a, .30, z * k), tuple(q - p for p, q in zip(g(0, 0, 0), g(0, 1, 0))), .17, .14)
            block(wide(.55, [(.25, 10.72), (.25, 11.5), (6.0, 10.72), (6.0, 11.5)]), "PRIMER", .05)                  # the upright, with cheeks
            for a in (-.68, .68):
                block([(a + w, y, z) for w in (-.12, .12) for y, z in ((.25, 10.6), (.25, 11.7), (6.1, 10.7), (6.1, 11.7))], "RIB", .02)
            block(wide(.42, [(5.7, 10.75), (3.95, 8.80), (3.4, 8.85), (2.3, 10.75)]), "RIB", .03)                     # and what its corner lies in
            block(wide(.30, [(.25, 7.9), (.25, 8.7), (3.5, 10.75), (2.9, 10.75)]), "RIB", .03)
            for a in (-.45, .45):
                block([(a + w, y, z) for w in (-.13, .13) for y, z in ((.25, 11.3), (.25, 13.9), (.8, 13.9), (5.3, 11.3), (4.0, 11.3))], "PRIMER", .03)
            block(wide(.7, [(1.2, 11.3), (1.6, 11.3), (1.2, 12.9), (1.6, 12.9)]), "RIB", .02)
            block(wide(1.0, [(5.95, 10.68), (5.95, 11.75), (6.35, 10.68), (6.35, 11.75)]), "GREY", .04)
    for z in (-4.4, 4.4):                                                 # the keel's on two long girders
        for y0, y1, w in ((-1.0, .35, .95), (.3, 2.1, .32), (2.05, 2.62, .95)):
            box(9.9, 31.2, y0, y1, z - w, z + w, "RIB", .04)
        for x in range(11, 32, 3):
            box(x - .10, x + .10, .3, 2.1, z - .9, z + .9, "RIB", 0)
    for x in (11.3, 15.5, 20.5, 26.0, 30.4):                              # sleepers between them, stacked
        for i, y in enumerate((-1.0, .42, 1.55)):
            box(x - .62 + .08 * (i % 2), x + .62 - .05 * i, y, y + (1.38 if i == 0 else 1.06), -3.45, 3.45, "RIB" if i != 1 else "DECK", .06)


def chain_(a, b, slack):
    """A chain hanging between two points: every other link's turned."""
    a, b = Vector(a), Vector(b)
    path = [a.lerp(b, t / 60) - Vector((0, slack * 4 * (t / 60) * (1 - t / 60), 0)) for t in range(61)]
    ways = [0.0]
    for p, q in zip(path, path[1:]):
        ways.append(ways[-1] + (q - p).length)
    step, n = .56, int(ways[-1] / .56)
    for i in range(n + 1):
        t = min(ways[-1] - .01, i * step + .1)
        j = next(j for j in range(60) if ways[j + 1] >= t)
        m = path[j].lerp(path[j + 1], (t - ways[j]) / (ways[j + 1] - ways[j]))
        w = (path[j + 1] - path[j]).normalized()
        u = w.cross(Vector((0, 1, 0))).normalized()
        v = w.cross(u)
        c = u if i % 2 else v
        loop = [(-.40, 0), (-.30, .19), (0, .22), (.30, .19), (.40, 0), (.30, -.19), (0, -.22), (-.30, -.19), (-.40, 0), (-.30, .19)]
        tube([g(*(m + w * e + c * o)) for e, o in loop], .085, 6, "STEEL" if i % 5 else "RIB")


def chains():
    for x, foot in ((20.1, 21.4), (26.3, 24.9)):
        for k in (1, -1):
            wall = section(k)[2]
            pad(wall, x - .55, x + .55, 4.05, 5.15, -.02, .24, "RIB", .04, .2)
            bolts(wall, [(x + a, s) for a in (-.36, .36) for s in (4.25, 4.95)], .24, .07)
            hull([wall.at(x + a, s, d) for a in (-.10, .10) for s, d in ((4.3, .2), (4.9, .2), (4.4, .75), (4.8, .75))], "GREY", .03)
            chain_((x, 6.5, 11.2 * k), (foot, .45, 14.9 * k), .5)
            box(foot - .8, foot + .8, -.9, .16, *sorted((14.2 * k, 15.8 * k)), "RIB", .05)
            box(foot - .12, foot + .12, .1, .75, *sorted((14.7 * k, 15.3 * k)), "GREY", .03)


def around():
    box(-40, 75, -1.6, -.25, -50, 50, "VOID", 0)
    finish("OTHER_Bow", (0, 0, 0))


if __name__ == "__main__":
    nose()
    visor()
    jaw()
    shoulders()
    body()
    roof_things()
    stubs()
    stands()
    chains()
    done("Bow", False)
    around()
    kit.save("wreck_bow.blend")
