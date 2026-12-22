"""Models the breakers' gantry crane, that stands in the river over the gap in the wreck -> art/wreck_crane.blend, from its concept sheet.

    blender -b --python tools/make_crane.py          (REPLACES art/wreck_crane.blend)

Then tools/bake_wreck.py paints it, and tools/export_wreck.py takes it into the game, where RCWreck.crane() puts it together. x runs
along the beam, y 0 is the river's surface and z 0 its middle. All of it's painted as one, Crane, and each of these taken out of it:

    CraneLeg        one leaning leg, on its footing, at x 0: the z > 0 one of a tower's two
    CraneTower      what's between two legs: braces, the head the beam lies on, and its posts up through the beam
    CraneSpan       10 m of the beam, from x 0 on. Nine reach from tower to tower
    CraneEnd        7 m more, past a tower, and its end
    CraneTrolley    the winch on top of it, with its cabin
    CraneLoad       all that hangs from that: ropes, blocks, the lifting frame and a slab of the ship's roof
    CraneMend       a brace that's been replaced, for a span, and a rope that's come loose
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_wreck import *
import make_wreck as wreck
import bmesh
from mathutils.bvhtree import BVHTree

FOOT, HEAD, TOP = 4.5, 54.0, 62.0                                         # how high: where a leg starts, and the beam's underside and top. As in build/wreck.gd, and so are these
OUT_LOW, OUT_HIGH = 10.5, 4.0                                             # how far out a leg's middle is, at its foot and its head
NODES = (5.6, 17.4, 28.0, 37.4, 45.6, 52.0)                               # how high a tower's cross-beams are
SIDE = 4.4                                                                # how far out the beam's chords are
for name, color in {"GIRDER": (.20, .13, .10), "CONCRETE": (.45, .43, .39), "GLASS": (.05, .08, .10)}.items():
    m = kit.mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)


class Flat:
    """A flat face anywhere: x and s along it, d out of it. For make_wreck.py's tools."""
    side, start = 1, 0.0

    def __init__(self, o, x, s, d):
        self.o, self.x, self.s, self.d = (Vector(v) for v in (o, x, s, d))

    def at(self, x, s, d):
        return g(*(self.o + self.x * x + self.s * s + self.d * d))


def out(z):
    return OUT_LOW + (OUT_HIGH - OUT_LOW) * (z - FOOT) / (HEAD - FOOT)


def frame(p, q, up):
    a, b = Vector(p), Vector(q)
    n = (b - a).normalized()
    s = n.cross(Vector(up)).normalized()
    return a, b, n, s, s.cross(n)


def beam(p, q, w, h, mat, bevel=.03, up=(0, 1, 0), off=(0, 0)):
    a, b, n, s, t = frame(p, q, up)
    hull([g(*(e + s * (off[0] + i * w / 2) + t * (off[1] + j * h / 2))) for e in (a, b) for i in (-1, 1) for j in (-1, 1)], mat, bevel)


def girder(p, q, w, h, mat="GIRDER", up=(0, 1, 0), lip=.17):
    """A length of steel with a raised lip along each edge. w is across, h along `up`."""
    beam(p, q, w - .26, h - lip, mat, 0, up)
    for k in (-1, 1):
        beam(p, q, w, lip, mat, .03, up, (0, k * (h - lip) / 2))


def studs(face, spots, d, r=.12, mat="GIRDER"):
    for x, s in spots:
        a, b = face.at(x, s, d), face.at(x, s, d + 1)
        stud(a, tuple(q - p for p, q in zip(a, b)), r, r * .6, mat)


def gusset(o, x, s, d, points, thick, mat="GIRDER", inset=.26, r=.12):
    """A thick bolted plate of any convex outline: points along x and s."""
    f = Flat(o, x, s, d)
    hull([f.at(a, b, e) for a, b in points for e in (0, thick)], mat, .035)
    m = (sum(p[0] for p in points) / len(points), sum(p[1] for p in points) / len(points))
    spots = []
    for (a, b), (c, e) in zip(points, points[1:] + points[:1]):
        for t in (0, .5) if math.dist((a, b), (c, e)) > 1.0 else (0,):
            u, v = a + (c - a) * t, b + (e - b) * t
            w = math.dist((u, v), m)
            spots.append((u + (m[0] - u) * inset * 1.4 / w, v + (m[1] - v) * inset * 1.4 / w))
    studs(f, spots, thick, r)


def octagon(w, h, c):
    return [(-w + c, -h), (w - c, -h), (w, -h + c), (w, h - c), (w - c, h), (-w + c, h), (-w, h - c), (-w, -h + c)]


def stripes(face, x0, x1, s0, s1, d=.05):
    """Worn yellow and black, slanting."""
    pad(face, x0, x1, s0, s1, 0, d, "HAZARD", .015, 0, 0)
    h, step = s1 - s0, .95
    x = x0 + .15
    while x + h * .8 + step * .5 < x1:
        hull([face.at(a, s, e) for a, s in ((x, s0), (x + step * .5, s0), (x + step * .5 + h * .8, s1), (x + h * .8, s1)) for e in (0, d + .012)], "CABLE", 0)
        x += step


# ---------------------------------------------------------------- the towers
def leg():
    a, b = Vector((0, FOOT, OUT_LOW)), Vector((0, HEAD - .6, out(HEAD - .6)))
    long, n = (b - a).length, (b - a).normalized()
    t = Vector((0, -n.z, n.y))                                            # outwards
    p = lambda u, x, d: g(*(a + n * u + Vector((x, 0, 0)) + t * d))
    bar_ = lambda u0, u1, x0, x1, d0, d1, mat="GIRDER", bevel=.03: hull([p(u, x, d) for u in (u0, u1) for x in (x0, x1) for d in (d0, d1)], mat, bevel)
    bar_(0, long, -1.42, 1.42, -1.12, 1.12, bevel=0)                      # its walls, sunk between the angles up its corners
    for i in (-1, 1):
        for j in (-1, 1):
            bar_(0, long, *sorted((i * 1.05, i * 1.62)), *sorted((j * .78, j * 1.32)), bevel=.05)
    joints = [(y - FOOT) / n.y for y in NODES]
    for lo, hi in zip(joints, joints[1:]):                                # stiffeners, between the joints
        count = max(1, round((hi - lo - 4) / 3.4))
        for i in range(count):
            u = lo + 2.6 + (hi - lo - 5.2) * (i + .5) / count
            for x0, x1, d0, d1 in ((-1.1, 1.1, 1.05, 1.26), (-1.1, 1.1, -1.26, -1.05), (1.35, 1.56, -.8, .8), (-1.56, -1.35, -.8, .8)):
                bar_(u - .16, u + .16, x0, x1, d0, d1, bevel=.02)
    for u in joints[1:-1]:                                                # and there it's plated over
        for k in (-1, 1):
            gusset(a + n * u + Vector((k * 1.60, 0, 0)), n, t, (k, 0, 0), octagon(1.9, 1.30, .35), .13)
            gusset(a + n * u + t * (k * 1.30), n, (1, 0, 0), t * k, octagon(1.6, 1.5, .3), .11)
    # Its shoe, on the footing.
    z = OUT_LOW
    box(-2.3, 2.3, 4.0, 4.42, z - 2.1, z + 2.1, "GIRDER", .05)
    box(-1.95, 1.95, 4.4, 4.75, z - 1.7, z + 1.7, "GIRDER", .04)
    for i in (-1, 1):
        for j in (-1, 1):
            up_ = Flat((0, 4.42, z), (1, 0, 0), (0, 0, 1), (0, 1, 0))
            studs(up_, [(i * 2.02, j * 1.82), (i * 2.02, j * .6)], 0, .20, "STEEL")
            hull([g(i * x, y, z + j * .75 + w) for w in (-.10, .10) for x, y in ((1.5, 4.6), (2.15, 4.6), (2.15, 4.8), (1.6, 6.5), (1.5, 6.5))], "GIRDER", .02)
            hull([g(i * .8 + w, y, z + j * d) for w in (-.10, .10) for d, y in ((1.2, 4.6), (1.95, 4.6), (1.95, 4.8), (1.3 - j * .2, 6.3), (1.2 - j * .2, 6.3))], "GIRDER", .02)
    # The footing: poured in lifts, not quite in line, going down to the riverbed.
    for i, (y0, y1, w, dx, dz) in enumerate(((-8.0, -1.6, 2.95, 0, 0), (-1.55, .95, 2.76, .03, -.04), (1.0, 4.05, 2.68, 0, 0))):
        lid = .28 if i == 2 else .06
        hull([g(x * q + dx, y, z + e * q + dz) for y, q in ((y0, 1), (y1 - lid, 1), (y1, 1 - lid / w)) for x, e in ((w, w - .5), (w - .5, w), (-w + .5, w), (-w, w - .5), (-w, -w + .5), (-w + .5, -w), (w - .5, -w), (w, -w + .5))], "CONCRETE", .07)
    for x, s, d in (((1, 0, 0), (0, -1, 0), (0, 0, 1)), ((-1, 0, 0), (0, -1, 0), (0, 0, -1)), ((0, 0, -1), (0, -1, 0), (1, 0, 0)), ((0, 0, 1), (0, -1, 0), (-1, 0, 0))):
        f = Flat(Vector((0, 3.72, z)) + Vector(d) * 2.68, x, s, d)
        stripes(f, -2.1, 2.1, .1, .85, .035)
        for q in (-1.2, 1.2):                                             # old iron, left in it
            pad(f, q - .2, q + .2, 1.5, 1.9, -.05, .10, "STEEL", .02)
    for y in (-.1, 2.5):                                                  # tyres' work's done by a timber along the side boats came to
        box(2.66, 2.98, y - .2, y + .2, z - 2.0, z + 2.0, "RIB", .05)


def tower():
    inner = lambda y: out(y) - 1.15
    for i, y in enumerate(NODES):
        girder((0, y, -inner(y)), (0, y, inner(y)), 1.0, 1.15 if i else 1.3)
    for k in (-1, 1):
        for i, y in enumerate(NODES):                                     # where they meet the legs
            z = inner(y)
            r = 1.75 if i < 4 else 1.4
            up_, down = (r if i < 5 else .55), (r if i else .6)
            points = [(-down, .1 + .13 * down), (-down, -.35), (-.62, -r - .4), (.62, -r - .4), (up_, -.45), (up_, .1 - .13 * up_)]
            for side in (-1, 1):
                gusset((side * .50, y, z * k), (0, 1, 0), (0, 0, k), (side, 0, 0), points, .13)
    for i, (y0, y1) in enumerate(zip(NODES, NODES[1:])):
        for k in (-1, 1):
            girder((0, y0 + .75, -k * (inner(y0) - .5)), (0, y1 - .75, k * (inner(y1) - .5)), .84 + .03 * k, 1.0 if i < 3 else .85, up=(0, 1, 0))
        t = inner(y0) / (inner(y0) + inner(y1))                           # where they cross
        y = y0 + .75 + (y1 - y0 - 1.5) * t
        for side in (-1, 1):
            gusset((side * .42, y, 0), (0, 1, 0), (0, 0, 1), (side, 0, 0), octagon(1.35, 1.2, .5) if i < 3 else octagon(1.1, 1.1, .4), .12)
    # Its head: a deep box the beam lies on, and the posts up either side of that.
    box(-1.85, 1.85, 52.7, 53.9, -5.7, 5.7, "GIRDER", .05)
    for y0, y1 in ((52.45, 52.75), (53.75, 54.02)):
        box(-2.1, 2.1, y0, y1, -5.95, 5.95, "GIRDER", .04)
    for z in (-5.2, -2.6, 0, 2.6, 5.2):
        for k in (-1, 1):
            box(*sorted((k * 1.8, k * 2.05)), 52.7, 53.8, z - .12, z + .12, "GIRDER", .02)
    for k in (-1, 1):
        girder((0, 54.0, k * SIDE), (0, 62.0, k * SIDE), 1.75, 1.6, up=(1, 0, 0), lip=.3)
        for y in (55.0, 61.0):
            gusset((0, y, k * (SIDE + .87)), (1, 0, 0), (0, 1, 0), (0, 0, k), octagon(1.75, .85, .3), .12)


# ---------------------------------------------------------------- the beam
def crossed(x0, x1, w=.72, h=.92):
    """A side's braces, on both sides of the beam."""
    for k in (-1, 1):
        z = k * SIDE
        for j in (-1, 1):
            girder((x0 + .55, 58 - j * 3.0, z), (x1 - .55, 58 + j * 3.0, z), w + .03 * j, h, lip=.15)
        for side in (-1, 1):
            gusset(((x0 + x1) / 2, 58, z + side * (w / 2 - .01)), (1, 0, 0), (0, 1, 0), (0, 0, side), octagon(1.25, .95, .4), .11)


def across(x, w=.8):
    for y in (54.6, 61.4):
        girder((x, y, -SIDE + .5), (x, y, SIDE - .5), w, .95)


def upright(x):
    for k in (-1, 1):
        girder((x, 55.1, k * SIDE), (x, 60.9, k * SIDE), .9, .95, up=(1, 0, 0), lip=.2)
        for y, j in ((54.6, 1), (61.4, -1)):                              # and what it's bolted to the chords with
            points = [(-1.9, -.5 * j), (1.9, -.5 * j), (1.9, .55 * j), (.9, 1.55 * j), (-.9, 1.55 * j), (-1.9, .55 * j)]
            for side in (-1, 1):
                gusset((x, y, k * SIDE + side * .59), (1, 0, 0), (0, 1, 0), (0, 0, side), points, .12)


def chords(long, rail=None):
    for y in (54.6, 61.4):
        for z in (-SIDE, SIDE):
            beam((0, y, z), (long, y, z), .96, 1.2, "GIRDER", 0)
            for j in (-1, 1):
                beam((0, y, z), (long, y, z), 1.2, .24, "GIRDER", .035, off=(0, j * .48))
    for z in (-SIDE, SIDE):                                               # what the trolley runs on
        box(0, rail or long, 62.0, 62.10, z - .28, z + .28, "RIB", 0)
        box(0, rail or long, 62.08, 62.36, z - .09, z + .09, "STEEL", .02)


def span():
    chords(10.0)
    upright(0)
    across(0)
    across(5.0, .6)
    crossed(0, 10.0)
    for k in (-1, 1):                                                     # flat, underneath
        beam((.6, 54.45 + .02 * k, -k * 3.8), (9.4, 54.45 + .02 * k, k * 3.8), .42, .42, "GIRDER")


def end():
    chords(7.0, 6.3)
    crossed(0, 7.0)
    for k in (-1, 1):
        girder((6.45, 55.1, k * SIDE), (6.45, 60.9, k * SIDE), 1.0, 1.0, up=(1, 0, 0), lip=.2)
        beam((.6, 54.45 + .02 * k, -k * 3.8), (5.9, 54.45 + .02 * k, k * 3.8), .42, .42, "GIRDER")
        girder((6.45, 58 - k * 3.0, -SIDE + .5), (6.45, 58 + k * 3.0, SIDE - .5), .62 + .02 * k, .8, lip=.14)
        for y in (54.6, 61.4):                                            # its corners are capped
            gusset((7.0, y, k * SIDE), (0, 0, 1), (0, 1, 0), (1, 0, 0), octagon(.85, .85, .25), .14)
            gusset((6.1, y, k * (SIDE + .59)), (1, 0, 0), (0, 1, 0), (0, 0, k), octagon(1.1, .85, .25), .12)
        box(5.6, 6.5, 62.0, 63.1, k * SIDE - .42, k * SIDE + .42, "PRIMER", .06)               # buffers
        box(5.3, 5.62, 62.45, 62.95, k * SIDE - .28, k * SIDE + .28, "CABLE", .05)
    gusset((7.02 - .1, 58, 0), (0, 0, 1), (0, 1, 0), (1, 0, 0), octagon(1.1, .95, .35), .12)
    across(6.45)
    y = 62.0                                                              # a warning light, on a post
    box(6.0, 6.8, y, y + .16, -.4, .4, "GIRDER", .02)
    rod(g(6.4, y, 0), g(6.4, y + 1.2, 0), .12, 10, "STEEL")
    kit.lathe([(y + 1.15, 0), (y + 1.15, .42), (y + 1.32, .42), (y + 1.32, 0)], 16, "RIB", place=lambda t, p, q: g(6.4 + p, t, q))
    kit.lathe([(y + 1.32, .33), (y + 1.95, .31), (y + 2.15, .2), (y + 2.2, 0)], 16, "RED", place=lambda t, p, q: g(6.4 + p, t, q))


# ---------------------------------------------------------------- the winch on top
def round_x(z, y, profile, n, mat):
    """Something round about an axis along x. Profile: (x, radius)."""
    kit.lathe(profile, n, mat, place=lambda t, p, q: g(t, y + p, z + q), smooth=n > 12)


def round_z(x, y, profile, n, mat):
    kit.lathe(profile, n, mat, place=lambda t, p, q: g(x + p, y + q, t), smooth=n > 12)


ROPES = (3.4, 1.15)                                                       # how far along and out they go down


def trolley():
    y = 62.0
    for k in (-1, 1):                                                     # two girders along the rails, on wheels
        z = k * SIDE
        girder((-7.2, y + 1.55, z), (7.2, y + 1.55, z), .9, 1.35, "PRIMER", lip=.2)
        for x in (-7.0, -3.4, 0, 3.4, 7.0):
            box(x - .14, x + .14, y + .95, y + 2.15, z - .47, z + .47, "PRIMER", .02)
        for x in (-5.4, 5.4):
            for dx in (-1.0, 1.0):
                round_z(x + dx, y + .98, [(z - .3, 0), (z - .3, .72), (z - .16, .72), (z - .14, .60), (z + .14, .60), (z + .16, .72), (z + .3, .72), (z + .3, 0)], 20, "STEEL")
            hull([g(x + a, h, z + k * w) for w in (.33, .50) for a, h in ((-1.75, y + 1.1), (1.75, y + 1.1), (1.2, y + .55), (-1.2, y + .55), (-1.75, y + 1.9), (1.75, y + 1.9))], "PRIMER", .04)
            studs(Flat((x, y + 1.0, z + k * .5), (1, 0, 0), (0, 1, 0), (0, 0, k)), [(-1, 0), (1, 0)], 0, .24, "STEEL")
    for x in (-6.6, -2.2, 2.2, 6.6):
        girder((x, y + 1.6, -SIDE + .4), (x, y + 1.6, SIDE - .4), .7, 1.1, "PRIMER", lip=.18)
    for x0, x1 in ((-7.0, -4.9), (4.9, 7.0)):                             # plates over its ends
        box(x0, x1, y + 2.14, y + 2.28, -SIDE + .3, SIDE - .3, "DECK", .02)
    # Two big drums, side by side, wound with rope.
    for k in (-1, 1):
        z, h, q = k * 2.45, y + 4.45, 1.72
        wound = [(-4.3, 0)]
        n = 26
        for i in range(n):
            a, b = -4.3 + 8.6 * i / n, -4.3 + 8.6 * (i + 1) / n
            wound += [(a, q - .10), (a + (b - a) * .25, q), (a + (b - a) * .75, q), (b, q - .10)]
        round_x(z, h, wound + [(4.3, 0)], 28, "ROPE")
        for x in (-4.45, 4.45):
            round_x(z, h, [(x - .2, 0), (x - .2, 2.2), (x - .12, 2.3), (x + .12, 2.3), (x + .2, 2.2), (x + .2, 0)], 32, "PRIMER")
            for i in range(6):                                            # spokes, on its outside
                t = math.tau * i / 6 + .2 * k
                c, s = math.cos(t), math.sin(t)
                o = x + math.copysign(.24, x)
                hull([g(o + e, h + c * r - s * v, z + s * r + c * v) for e in (-.08, .08) for r in (.5, 2.0) for v in (-.16, .16)], "PRIMER", .02)
            e = math.copysign(1, x)
            hull([g(x + e * a, b, z + c) for a in (.42, 1.02) for b, c in ((y + 2.1, -1.5), (y + 2.1, 1.5), (h + .3, -.75), (h + .3, .75), (h + .85, 0))], "PRIMER", .06)          # what it turns in
            round_x(z, h, sorted([(x + e * 1.0, 0), (x + e * 1.0, .55), (x + e * 1.3, .55), (x + e * 1.3, 0)]), 16, "STEEL")
    # Its motors, along one end, under a rounded cover, and the gearbox between them.
    for k in (-1, 1):
        round_x(k * 2.45, y + 3.5, [(-8.4, 0), (-8.4, .85), (-8.2, 1.0), (-6.0, 1.0), (-6.0, 0)], 20, "GREY")
        for x in (-7.9, -7.4, -6.9, -6.4):
            round_x(k * 2.45, y + 3.5, [(x - .07, .95), (x - .07, 1.12), (x + .07, 1.12), (x + .07, .95)], 20, "GREY")
        box(-8.2, -6.1, y + 2.2, y + 2.7, k * 2.45 - .8, k * 2.45 + .8, "RIB", .03)
    box(-7.2, -5.6, y + 2.2, y + 4.3, -1.2, 1.2, "PRIMER", .08)
    pad(Flat((-6.4, y + 4.3, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0)), -.55, .55, -.9, .9, 0, .1, "GREY", .02, .15)
    box(5.6, 6.9, y + 2.2, y + 4.0, -1.4, 1.4, "GREY", .06)               # and its switchgear
    vent(Flat((6.9, y + 3.1, 0), (0, 0, 1), (0, 1, 0), (1, 0, 0)), -1.0, 1.0, -.6, .6, 5)
    # The cabin, slung off one side, for whoever worked it. Nobody has for a while.
    x0, x1, y0, y1, z0, z1 = 3.2, 6.6, 57.6, 61.6, 5.9, 9.0
    for x in (3.7, 6.1):
        girder((x, y + 1.7, SIDE + .3), (x, y + 1.7, z1 - .5), .5, .7, "PRIMER", lip=.12)
        for z in (z0 + .5, z1 - .7):
            box(x - .16, x + .16, y1, y + 1.5, z - .16, z + .16, "PRIMER", .02)
    box(x0, x1, y0, y0 + 1.35, z0, z1, "PRIMER", .08)
    box(x0 - .2, x1 + .2, y1 - .1, y1 + .22, z0 - .1, z1 + .35, "PRIMER", .06)
    box(x0 + .12, x1 - .12, y0 + 1.3, y1, z0 + .12, z1 - .12, "GLASS", 0)
    for x in (x0 + .14, (x0 + x1) / 2, x1 - .14):
        for z in (z0 + .14, z1 - .14):
            box(x - .14, x + .14, y0 + 1.3, y1, z - .14, z + .14, "PRIMER", .02)
    for x in (x0 + .14, x1 - .14):
        box(x - .14, x + .14, y0 + 1.3, y1, 7.35, 7.6, "PRIMER", .02)
    for y_ in (y0 + 1.42, y1 - .2):
        for z in (z0 + .1, z1 - .1):
            box(x0, x1, y_ - .12, y_ + .12, z - .13, z + .13, "PRIMER", .02)
    patch(Flat((x0 + .85, y0 + 2.5, z1 - .1), (1, 0, 0), (0, 1, 0), (0, 0, 1)), 0, 0, .7, .85, .05, "GREY", .06)   # one pane's gone
    hatch(Flat((x0, y0, (z0 + z1) / 2), (0, 0, 1), (0, 1, 0), (-1, 0, 0)), -.8, .8, .15, 1.2, "PRIMER")


# ---------------------------------------------------------------- what hangs from it
SLAB, LONG_, WIDE = Vector((.6, 41.6, .4)), 30.0, 20.0                    # its top's middle, and its size


def roof_faces():
    n = Vector((.045, 1, -.055)).normalized()                             # not quite level
    x = Vector((1, 0, 0))
    x = (x - n * x.dot(n)).normalized()
    z = x.cross(n)
    if z.z < 0:
        z = -z
    corner = SLAB - z * WIDE / 2
    return Flat(corner, x, z, n), Flat(corner, -x, z, n), Flat(corner, x, z, -n)


def hook(x, y, z, size, turn=0.0):
    c, s = math.cos(turn), math.sin(turn)
    p = [(0, .9), (0, .45), (.10, .22), (.42, 0), (.50, -.35), (.25, -.70), (-.10, -.75), (-.42, -.52), (-.48, -.22)]
    tube(kit.curve([g(x + a * c * size, y + b * size, z + a * s * size) for a, b in p], 3), .15 * size, 10, "STEEL")
    rod(g(x, y + .7 * size, z), g(x, y + 1.25 * size, z), .24 * size, 10, "RIB")


def load():
    ax, az = ROPES
    for i in (-1, 1):
        for j in (-1, 1):                                                 # ropes: off the drums, and down through the beam
            rod(g(i * ax, 66.2, j * az), g(i * ax, 50.6, j * az * .55), .13, 8, "ROPE")
        x = i * ax
        for k in (-1, 1):                                                 # the block they go round
            hull([g(x + a, y, k * d) for d in (.34, .52) for a, y in ((-.65, 51.1), (.65, 51.1), (1.05, 50.4), (1.05, 49.6), (.45, 48.6), (-.45, 48.6), (-1.05, 49.6), (-1.05, 50.4))], "HAZARD", .04)
            f = Flat((x, 49.9, k * .52), (1, 0, 0), (0, 1, 0), (0, 0, k))
            for a in (-.5, .25):
                hull([f.at(q, s, e) for q, s in ((a - .25, -.55), (a + .05, -.55), (a + .45, .55), (a + .15, .55)) for e in (0, .02)], "CABLE", 0)
            studs(f, [(0, .05)], .02, .30, "STEEL")
        round_z(x, 50.0, [(-.32, 0), (-.32, .92), (-.2, .92), (-.12, .8), (.12, .8), (.2, .92), (.32, .92), (.32, 0)], 20, "STEEL")
        hook(x, 47.75, 0, 1.0)
    # The lifting frame: two long girders, held apart by four.
    y = 46.3
    for k in (-1, 1):
        girder((-9.0, y, k * 3.5), (9.0, y, k * 3.5), .8, 1.0, lip=.18)
        for i in (-1, 1):
            box(*sorted((i * 7.9, i * 9.3)), y - .62, y + .62, k * 3.5 - .52, k * 3.5 + .52, "HAZARD", .04)
            f = Flat((i * 8.6, y, k * 4.02), (1, 0, 0), (0, 1, 0), (0, 0, k))
            for a in (-.55, .05):
                hull([f.at(q, s, e) for q, s in ((a - .1, -.56), (a + .2, -.56), (a + .6, .56), (a + .3, .56)) for e in (0, .02)], "CABLE", 0)
    for x in (-8.6, -ax, ax, 8.6):
        girder((x, y, -3.2), (x, y, 3.2), .8 if abs(x) < 5 else .7, .9, lip=.18)
        if abs(x) < 5:                                                    # an eye for each block's hook
            tube([g(x, y + .3, -.5), g(x, y + 1.0, -.38), g(x, y + 1.22, 0), g(x, y + 1.0, .38), g(x, y + .3, .5)], .15, 8, "STEEL")
    # Slings, from its corners to the slab's.
    top, back, under = roof_faces()
    for i in (-1, 1):
        for k in (-1, 1):
            hook(i * 8.6, y - 1.75, k * 3.5, .85, i * k * .7)
            sx, ss = i * 10.4, WIDE / 2 + k * 6.0
            f = top
            pad(f, sx - .7, sx + .7, ss - .6, ss + .6, 0, .16, "RIB", .03, .2)
            studs(f, [(sx + a, ss + b) for a in (-.45, .45) for b in (-.38, .38)], .16, .10, "STEEL")
            tube([f.at(sx - .32, ss, .1), f.at(sx - .26, ss, .6), f.at(sx, ss, .8), f.at(sx + .26, ss, .6), f.at(sx + .32, ss, .1)], .11, 8, "STEEL")
            rod(g(i * 8.6, y - 2.35, k * 3.5), f.at(sx, ss, .72), .10, 8, "ROPE")
    slab(top, back, under)


def slab(top, back, under):
    r = random.Random(4)
    rows = [0, 3.7, 7.9, 12.1, 16.3, WIDE]
    for face, tear in ((top, Tear(LONG_ / 2 - .4, .8, 1.5, 11)), (back, Tear(LONG_ / 2 - .4, .8, 1.5, 12))):
        for i, (s0, s1) in enumerate(zip(rows, rows[1:])):
            trim0, trim1 = (r.uniform(0, .5) if i == 0 else .03), (r.uniform(0, .5) if i == 4 else .03)       # its long sides were cut, more or less straight
            x = 5.6 if i % 2 else 7.4
            pad(face, x + .03, 40, s0 + trim0, s1 - trim1, -.32, 0, "OCHRE", .035, 0, .03, tear, r.uniform(-.8, .5))
            pad(face, -.03 if face is top and i in (1, 3) else .03, x - .03, s0 + trim0, s1 - trim1, -.32, -.05 if i == 2 and face is top else 0, "GREY" if face is back and i == 3 else "OCHRE", .035)
            studs(face, [(q, s) for q in (.5, x - .4, x + .5) for s in (s0 + .55, s1 - .55)], 0 if not (i == 2 and face is top) else -.05, .10, "OCHRE")
    solid(top, -13.2, 13.2, .5, WIDE - .5, -.95, -.30)                    # the dark between its skins
    # Underneath: its lining, frames and stringers, sawn through.
    for i in range(6):
        for j in range(4):
            a, b = -13.0 + 26 * i / 6, -13.0 + 26 * (i + 1) / 6
            c, d = .6 + 18.8 * j / 4, .6 + 18.8 * (j + 1) / 4
            if (i, j) in ((4, 1), (1, 3)):                                # two panels have dropped out, onto the pipes behind
                for q in (.3, .55, .8):
                    rod(under.at(a, c + (d - c) * q, .72), under.at(b, c + (d - c) * q, .72), .16, 10, r.choice(("STEEL", "OCHRE", "RIB")))
                continue
            pad(under, a + .04, b - .04, c + .04, d - .04, .90, 1.02, r.choice(("LINING", "LINING", "GREY")), .02, .15)
    for i in range(10):
        x = -13.6 + 27.2 * i / 9
        e0, e1 = r.uniform(-.7, .3), r.uniform(-.3, .7)
        hull([under.at(x + w, s, d) for w in (-.09, .09) for s, d in ((e0, .3), (WIDE + e1, .3), (e0 + .2, 1.75), (WIDE + e1 - .2, 1.75))], "RIB", .015)
        hull([under.at(x + w, s, d) for w in (-.26, .26) for s in (e0 + .2, WIDE + e1 - .2) for d in (1.70, 1.84)], "RIB", .02)
    for s in (3.4, 10.0, 16.6):
        a, b = r.uniform(14.4, 16.2), r.uniform(14.4, 16.2)
        hull([under.at(x, s + w, d) for x in (-a, b) for w in (-.12, .12) for d in (.35, 1.35)], "RIB", .015)
        for e, k in ((-a, -1), (b, 1)):                                   # bent, where it tore off
            hull([under.at(e + k * u, s + w + u * .2, d + u * .35) for u in (-.3, r.uniform(.8, 1.7)) for w in (-.10, .10) for d in (.45, 1.15)], "STEEL", .01)
    hatch(top, -2.4, .4, 8.7, 11.2)
    vent(top, 2.6, 4.8, 13.0, 15.4, 5)
    for s, mat in ((5.0, "STEEL"), (5.7, "OCHRE")):                       # pipes along it, cut off
        rod(top.at(-9.0, s, .22), top.at(9.6 if mat == "STEEL" else 7.8, s, .22), .17, 10, mat)
    for x in (-7.5, -2.5, 2.5, 7.0):
        pad(top, x - .16, x + .16, 4.6, 6.1, 0, .46, "RIB", .02)
    for x, s, drop in ((-14.0, 4.5, 3.6), (-13.8, 12.6, 2.4), (14.2, 7.7, 3.0), (13.9, 15.0, 4.2), (6.5, .3, 2.2)):         # and wires
        p = [Vector(under.at(x, s, .6)), Vector(under.at(x * 1.03, s, 1.1)), Vector(under.at(x * 1.05, s + .2, 1.2 + drop * .5)), Vector(under.at(x * 1.04, s + .5, 1.2 + drop))]
        tube(kit.curve([tuple(q) for q in p], 4), .07, 6, "CABLE")


def mend():
    girder((.55, 55.0, SIDE), (9.45, 61.0, SIDE), .86, 1.04, "GREY", lip=.17)
    for x, y in ((1.7, 55.78), (8.3, 60.22)):
        n = Vector((8.9, 6.0, 0)).normalized()
        gusset((x, y, SIDE + .43), n, (-n.y, n.x, 0), (0, 0, 1), octagon(1.0, .72, .2), .1, "GREY")
    gusset((5.0, 58, SIDE + .43), (1, 0, 0), (0, 1, 0), (0, 0, 1), octagon(1.3, 1.0, .4), .13)
    # A rope that's come off, thrown over the beam's lower edge.
    x = 7.0
    tube(kit.curve([g(x + .5, 62.2, -3.4), g(x + .2, 62.3, -5.2), g(x, 60.5, -5.45), g(x - .1, 54, -5.3), g(x, 47, -5.2), g(x + .25, 42.5, -5.0), g(x + .9, 41.0, -4.7), g(x + 1.4, 41.6, -4.5)], 5), .17, 8, "ROPE")
    for a in range(3):
        kit.lathe([(-.16, .55 + .1 * a), (0, .72 + .1 * a), (.16, .55 + .1 * a), (0, .40 + .1 * a)], 18, "ROPE", closed=True, place=lambda t, p, q, a=a: g(x + .5 + p, 62.75 + t + a * .12, -3.4 + q))


PIECES = [("CraneLeg", leg), ("CraneTower", tower), ("CraneSpan", span), ("CraneEnd", end), ("CraneTrolley", trolley), ("CraneLoad", load), ("CraneMend", mend)]
APART = 80.0


def finer_(piece, mat, n):
    """How sharp a face is painted: mostly it's seen from far below."""
    up = n.z > .85
    if mat == "OCHRE":
        return .62
    if mat in ("LINING", "RIB", "DECK"):
        return .62
    if mat == "CONCRETE":
        return .8
    if mat in ("PRIMER", "HAZARD", "GLASS"):
        return .75 if up else 1.0
    return .7 if up else 1.0


def unseen(o):
    """As make_engine.py's, but quicker, for so many faces: takes off those that can't be seen, so they aren't painted."""
    vs = [v.co.copy() for v in o.data.vertices]
    tree = BVHTree.FromPolygons(vs, [tuple(p.vertices) for p in o.data.polygons])
    ways = []
    for i in range(40):
        z = 1 - 2 * (i + .5) / 40
        q, a = math.sqrt(1 - z * z), i * 2.39996
        ways.append(Vector((q * math.cos(a), q * math.sin(a), z)))
    gone, r = [], random.Random(1)
    for p in o.data.polygons:
        corners = [vs[i] for i in p.vertices]
        if max(v.z for v in corners) < -6.9:                              # under the riverbed
            gone.append(p.index)
            continue
        if p.area < .06 or o.data.materials[p.material_index].name == "VOID":   # bolts and edges are not worth the time, and the dark shows through gaps
            continue
        spots = [p.center] + [p.center.lerp(v, .9) for v in corners[:8]] + [p.center.lerp((a + b) / 2, .95) for a, b in zip(corners, corners[1:] + corners[:1])][:12]
        for _ in range(min(16, int(p.area))):
            spots.append(p.center.lerp(r.choice(corners).lerp(r.choice(corners), r.random()), r.random() ** .5))
        out_ = sorted((w for w in ways if w.dot(p.normal) > .05), key=lambda w: -w.dot(p.normal))
        if not any(tree.ray_cast(s + p.normal * .012, w, 45)[0] is None for w in out_ for s in spots):
            gone.append(p.index)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in gone], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    print("   UNSEEN", len(gone), "faces off", flush=True)


unwrap_ = wreck.unwrap
wreck.unwrap = lambda o: (unseen(o), unwrap_(o))
wreck.finer = finer_

if __name__ == "__main__":
    kit.mats["ROPE"] = bpy.data.materials.new("ROPE")
    kit.mats["ROPE"].use_nodes = True
    kit.mats["ROPE"].diffuse_color = (.12, .11, .10, 1)
    for i, (name, make) in enumerate(PIECES):
        wreck.shift[0] = APART * i
        make()
    wreck.shift[0] = 0.0
    done("Crane", False)
    whole = bpy.data.objects["Crane"]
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
        size = [round(max(v.co[k] for v in me.vertices) - min(v.co[k] for v in me.vertices), 1) for k in (0, 2, 1)]
        print("   PART", name, size, sum(len(p.vertices) - 2 for p in me.polygons), "triangles", round(sum(p.area for p in me.polygons)), "m2", flush=True)
    kit.save("wreck_crane.blend")
