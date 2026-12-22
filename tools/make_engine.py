"""Models the wreck's engines, broken off and propped up in the yard -> art/wreck_engine.blend, from their concept sheet.

    blender -b --python tools/make_engine.py          (REPLACES art/wreck_engine.blend)

Then tools/bake_wreck.py paints it, and tools/export_wreck.py takes it into the game, where RCWreck.engines() puts it together.

    Stern   the hull, its cradles and scaffold: torn at x 0, its engines' wall at x 24.5, inside a rim that ends at x 28
    Bell    one engine: fixed at x 0, its mouth at x 13.5, 4.5 m in radius. The game puts in seven, of three sizes (ENGINES, below)

y 0 is the ground, more or less: it goes on a slope, tilted. It uses make_wreck.py's tools, with x along the ship, y up and z across.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_wreck import *
import make_wreck as wreck
import bmesh
from mathutils.bvhtree import BVHTree

HALF_, TOP, LOW, HI, LO = 20.2, 19.2, 1.2, 4.6, 3.5                       # the hull's section: how much its corners are cut off by
PROUD = .9                                                                # how far its middle band stands out
JOINT, BAND0, BAND1, WALL, END = 9.0, 9.9, 18.1, 24.5, 28.0               # along it. The band's sides slope, JOINT to BAND0
FRONT = 4.0                                                               # the bulkhead that closes its torn end
ENGINES = [(10.2, 0, 1.0, 24.5)] + [(10.2, z, .80, 26.2) for z in (-12.6, 12.6)] + [(y, z, .64, 27.36) for y in (5.2, 15.2) for z in (-6.6, 6.6)]   # y, z, size, x: as in build/wreck.gd
for name, color in {"HEAT": (.16, .14, .13), "SOOT": (.03, .027, .025)}.items():
    m = kit.mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)


def finer(piece, mat, n):
    if piece == "Bell":
        return .55 if mat == "SOOT" else 1.0
    k = .80 if n.z > .85 else .20 if n.z < -.85 else .70 if abs(n.x) > .7 else 1.0
    return k * {"RIB": .42, "LINING": .42, "DECK": .6, "GREY": .7, "STEEL": .7}.get(mat, 1.0)
wreck.finer = finer


def unseen(o):
    """Takes off every face that can't be seen from outside, so it isn't painted: no way out from it gets further than 45 m."""
    r = random.Random(1)
    solid_ = [v.co.copy() for v in o.data.vertices]
    faces = [tuple(p.vertices) for p in o.data.polygons]
    if o.name in ("Stern", "Bow"):                                        # the ground's in the way too
        n = len(solid_)
        solid_ += [Vector((x, y, -.45)) for x, y in ((-90, -90), (120, -90), (120, 90), (-90, 90))]
        faces.append((n, n + 1, n + 2, n + 3))
    tree = BVHTree.FromPolygons(solid_, faces)
    ways = []
    for i in range(200):                                                   # evenly all round
        z = 1 - 2 * (i + .5) / 200
        q, a = math.sqrt(1 - z * z), i * 2.39996
        ways.append(Vector((q * math.cos(a), q * math.sin(a), z)))
    gone = []
    for p in o.data.polygons:
        vs = [solid_[i] for i in p.vertices]
        spots = [p.center] + [p.center.lerp(v, .85) for v in vs[:12]]
        for _ in range(min(20, int(p.area))):
            a, b, c = (r.choice(vs) for _ in range(3))
            u, v = r.random(), r.random()
            spots.append(p.center.lerp(a.lerp(b, u).lerp(c, v), .95))
        if o.name in ("Stern", "Bow") and max(v.z for v in vs) < -.95:             # underground
            gone.append(p.index)
            continue
        if o.data.materials[p.material_index].name == "VOID":             # it isn't painted, and shows through the gaps
            continue
        out = [w for w in ways if w.dot(p.normal) > .03]
        r.shuffle(out)
        if not any(tree.ray_cast(s + p.normal * .012, w, 45)[0] is None for s in spots for w in out):
            gone.append(p.index)
    before = sum(p.area for p in o.data.polygons)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in gone], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    print("   UNSEEN %s: %d faces off, %d m2 of %d left" % (o.name, len(gone), sum(p.area for p in o.data.polygons), before), flush=True)


unwrap_ = wreck.unwrap
wreck.unwrap = lambda o: (unseen(o), unwrap_(o))


# ---------------------------------------------------------------- one engine
def spun(profile, n, mat, turn=0.0):
    kit.lathe(profile, n, mat, place=lambda t, p, q: g(t, p, q), turn=turn, smooth=n > 8)


def flare(x):
    """The bell's radius outside, from its throat to its mouth."""
    t = min(1, max(0, (x - 5.0) / 8.5))
    return 1.75 + 2.6 * (1.55 * t - .55 * t * t) ** 1.12


def heated(first):
    """How far down the bell each spot is, for bake_wreck.py: the metal's stained by the heat there."""
    for o in kit.pieces[first:]:
        o.data.attributes.new("scorch", "FLOAT", "POINT").data.foreach_set("value", [min(1, max(0, (v.co.x - 5.0) / 8.5)) for v in o.data.vertices])


def bell():
    n = 56
    spun([(-.1, 0), (-.1, 2.9), (.55, 2.9), (.70, 2.75), (.70, 2.3), (.6, 0)], n, "GREY")                                      # what it's bolted on by
    for i in range(16):
        t = math.tau * i / 16
        stud(g(.68, math.cos(t) * 2.55, math.sin(t) * 2.55), tuple(q - p for p, q in zip(g(0, 0, 0), g(1, 0, 0))), .13, .12)
    spun([(.6, 2.1), (1.3, 2.1), (1.5, 2.35), (2.9, 2.35), (3.1, 2.1), (3.5, 1.9)], n, "STEEL")
    spun([(3.3, 1.5), (3.3, 2.65), (3.45, 2.75), (3.95, 2.75), (4.1, 2.6), (4.1, 1.5)], n, "RIB")
    for i in range(8):                                                    # ribs along its middle
        t = math.tau * (i + .5) / 8
        c, s = math.cos(t), math.sin(t)
        hull([g(x, c * r - s * w, s * r + c * w) for w in (-.12, .12) for x, r in ((.65, 2.2), (.65, 2.72), (3.4, 2.62), (3.4, 2.2))], "RIB", .02)
    first = len(kit.pieces)
    xs = [4.0 + .25 * i for i in range(4)] + [5.0 + 8.0 * i / 20 for i in range(21)]
    spun([(x, 1.75 + .25 * max(0, 5 - x) if x < 5 else flare(x)) for x in xs], n, "HEAT")
    for i in range(7):                                                    # cooling rings, thick and close
        x = 6.4 + .62 * i
        a, b = flare(x), flare(x + .42)
        spun([(x, a - .05), (x, a + .20), (x + .07, a + .27), (x + .35, b + .27), (x + .42, b + .20), (x + .42, b - .05)], n, "HEAT")
    a, b = flare(12.55), flare(13.5)
    spun([(12.55, a - .05), (12.55, a + .10), (12.65, a + .17), (13.4, b + .17), (13.5, b + .09), (13.5, b - .10), (13.4, b - .17), (13.1, flare(13.1) - .17)], n, "HEAT")   # its lip
    heated(first)
    first = len(kit.pieces)
    inner = [(13.1 - 8.1 * i / 16, flare(13.1 - 8.1 * i / 16) - .17) for i in range(17)] + [(4.6, 1.45), (4.0, 1.75), (3.6, 1.75), (3.6, 0)]
    spun(inner, n, "SOOT")
    for x in (11.4, 9.2, 7.2):
        r = flare(x) - .17
        spun([(x + .12, r + .04), (x + .08, r - .06), (x - .08, r - .09), (x - .14, r + .02)], n, "SOOT")
    for o in kit.pieces[first:]:                                          # these are seen from inside
        if sum(p.area * (p.normal.y * p.center.y + p.normal.z * p.center.z) for p in o.data.polygons) > 0:
            o.data.flip_normals()
    heated(first)
    # The pipe round its throat, what feeds that, and the rams that turned it.
    ring_ = [g(5.55, math.cos(math.tau * i / 40) * 2.45, math.sin(math.tau * i / 40) * 2.45) for i in range(41)]
    tube(ring_, .27, 10, "STEEL")
    for i in range(10):
        t = math.tau * i / 10
        c, s = math.cos(t), math.sin(t)
        hull([g(x, c * r - s * w, s * r + c * w) for w in (-.10, .10) for x, r in ((5.25, 1.8), (5.85, 1.9), (5.4, 2.45), (5.7, 2.45))], "RIB", .015)
    for t, r in ((.5, .24), (2.5, .19), (4.4, .24)):
        c, s = math.cos(t), math.sin(t)
        tube(kit.curve([g(x, c * q, s * q) for x, q in ((.9, 2.2), (1.1, 3.0), (1.8, 3.3), (3.6, 3.25), (4.8, 3.1), (5.4, 2.55))], 5), r, 10, "OCHRE" if r > .2 else "STEEL")
    for t in (1.45, 3.5, 5.6):
        c, s = math.cos(t), math.sin(t)
        a, b = g(1.2, c * 2.9, s * 2.9), g(7.6, c * (flare(7.6) + .55), s * (flare(7.6) + .55))
        m = tuple(p + (q - p) * .55 for p, q in zip(a, b))
        rod(a, m, .21, 12, "GREY")
        rod(m, b, .11, 10, "STEEL")
        for x, q0, q1 in ((1.2, 2.0, 3.15), (7.6, flare(7.6) + .1, flare(7.6) + .8)):
            hull([g(x + d, c * q - s * w, s * q + c * w) for w in (-.26, .26) for q, k in ((q0, .42), (q1, .24)) for d in (-k, k)], "RIB", .03)
    done("Bell", False)


# ---------------------------------------------------------------- the hull
def section(side, out=0.0):
    half, top, low, hi, lo = HALF_ + out, TOP + out, LOW - out * .5, HI + out * .586, LO + out * .586
    return chain([Face((top, 0), (top, half - hi), (1, 0), side), Face((top, half - hi), (top - hi, half), (R, R), side), Face((top - hi, half), (low + lo, half), (0, 1), side),
                  Face((low + lo, half), (low, half - lo), (-R, R), side), Face((low, half - lo), (low, 0), (-1, 0), side)])


def outline(out):
    half, top, low, hi, lo = HALF_ + out, TOP + out, LOW - out * (.5 if out > 0 else 1), HI + out * .586, LO + out * .586
    right = [(top, half - hi), (top - hi, half), (low + lo, half), (low, half - lo)]
    return right + [(y, -z) for y, z in right]


class Turned(Face):
    """A side of the hull with x counted the other way, from the joint towards the tear."""
    def at(self, x, s, d):
        return super().at(JOINT - x, s, d)


def turned(faces):
    for f in faces:
        f.__class__ = Turned
    return faces


class Upright:
    """A wall across the hull: x is across it, s down from y 19, d towards x 0, or away from it with `way` 1."""
    def __init__(self, x, way):
        self.x, self.way = x, way

    def at(self, x, s, d):
        return g(self.x + d * self.way, 19 - s, x)


def mitred(f, i, x0, x1, d0, d1, mat, bevel=.03):
    """A slab along the whole of a side, its ends cut to meet the next one's. i: which side it is."""
    k = .4142
    hull([f.at(x, (s + d * -k) if e == 0 and i else (s + d * k) if e == 1 and i < 4 else s, d) for x in (x0, x1) for d in (d0, d1) for e, s in ((0, 0), (1, f.long))], mat, bevel)


def spar(f, s, start, far, down, away):
    """A stringer that sticks out of the tear, bent."""
    path = [(start, 0, 0), (start + (far - start) * .45, 0, 0), (start + (far - start) * .72, away * .25, down * .3), (far, away, down)]
    for (x0, a0, d0), (x1, a1, d1) in zip(path, path[1:]):
        hull([f.at(x, s + a + w, -.72 + d + h) for x, a, d in ((x0 - .03, a0, d0), (x1 + .03, a1, d1)) for w in (-.14, .14) for h in (-.18, .18)], "RIB", .012)


def torn_end():
    tear = Tear(8.7, 1.0, 1.8, 21)
    r = random.Random(4)
    for side in (1, -1):
        roof, slant, wall, low, belly = faces = turned(section(side))
        rows = [(roof, [(0, 3.7, -5.0), (3.7, 7.3, -4.5), (7.3, 11.6, .3), (11.6, roof.long, -.5)]), (slant, [(0, 3.2, .5), (3.2, slant.long, -.2)]),
                (wall, [(0, 3.9, .3), (3.9, 6.6, -1.6), (6.6, wall.long, .5)]), (low, [(0, low.long, 0)]), (belly, [(0, 8, -.3), (8, belly.long, .4)])]
        for f, some in rows:
            for s0, s1, shift in some:
                pad(f, .06, 9.6, s0 + .03, s1 - .03, -.32, r.choice((0, 0, -.05)), "OCHRE" if r.random() < .9 else "PALE", .035, 0, .03, tear, shift)
                n = max(1, round((s1 - s0) / 1.7))                        # what's behind it, gone further back, unevenly
                for i in range(n if f is not roof or s0 > 7 else 0):
                    a, b = s0 + (s1 - s0) * i / n, s0 + (s1 - s0) * (i + 1) / n
                    solid(f, 4.8, r.uniform(5.8, 8.2) + min(shift, 0) * .5, a + .04, b - .04, -1.26, -1.14, "LINING")
        for x, gone in ((5.9, ()), (8.0, (2,) if side > 0 else (1,))):   # its ribs
            for i, f in enumerate(faces):
                if i in gone:
                    continue
                s0 = 7.3 if i == 0 else 0
                hull([f.at(x + w, s + (d * -.4142 if e == 0 and i else d * .4142 if e == 1 and i < 4 else 0), d) for w in (-.15, .15) for d in (-1.12, -.34) for e, s in ((0, s0), (1, f.long))], "RIB", .02)
        for f, ss in ((roof, (8.4, 13.0)), (slant, (2.4, 5.2)), (wall, (2.0, 5.2, 8.4)), (low, (2.5,)), (belly, (4.0, 11.0))):
            for s in ss:
                spar(f, s, 4.8, r.uniform(8.6, 11.0), r.uniform(-1.1, .5), r.uniform(-.9, .9))
        for s, far in ((5.9, 8.6), (6.35, 7.7)):                          # pipes, cut through with it
            tube([wall.at(4.8, s, -.75), wall.at(far - 1.4, s, -.75), wall.at(far - .5, s + .15, -.55), wall.at(far, s + .5, -.1)], .17, 10, "STEEL" if far > 8 else "OCHRE")
    # Across the roof, where its middle's gone.
    pit = TOP - 2.1
    box(FRONT, 8.72, pit - .02, pit + .10, -7.3, 7.3, "LINING", 0)
    for z0, z1 in ((-7.45, -7.05), (7.05, 7.45)):
        box(1.6, 8.8, TOP - 1.2, TOP - .30, z0, z1, "RIB", .02)
    for x, sag in ((1.9, .8), (4.2, 0), (6.4, 0)):
        for (za, ya), (zb, yb) in (((-7.3, 0), (0, -sag)), ((0, -sag), (7.3, 0))):
            hull([g(x + w, TOP - .75 + y + h, z) for w in (-.16, .16) for h in (-.25, .25) for y, z in ((ya, za), (yb, zb))], "RIB", .015)
    for z in (-3.6, 3.6):
        box(3.2, 8.7, TOP - 1.05, TOP - .65, z - .14, z + .14, "RIB", .015)
    for z, q, mat in ((-5.4, .30, "STEEL"), (-1.4, .42, "OCHRE"), (1.0, .22, "STEEL"), (5.3, .34, "RIB")):
        rod(g(3.3 + q * 3, pit + .55, z), g(8.7, pit + .55, z), q, 14, mat)
    # The bulkhead: plates between girders, round a big shut door.
    w = Upright(FRONT, -1)
    hull([g(x, y, z) for x in (FRONT - .10, FRONT) for y, z in [(TOP - 2.1, k * 12.5) for k in (-1, 1)] + [(13.8, k * 18.9) for k in (-1, 1)] + [(5.2, k * 18.9) for k in (-1, 1)] + [(2.3, k * 16.0) for k in (-1, 1)]], "LINING", 0)
    for z0, z1 in ((-18.4, -13.0), (-12.6, -8.6), (-8.2, -4.6), (4.6, 8.2), (8.6, 12.6), (13.0, 18.4)):
        for s0, s1 in ((3.0, 7.6), (8.0, 12.2), (12.6, 15.8)):
            if max(abs(z0), abs(z1)) > 18:
                s0, s1 = max(s0, 5.6), min(s1, 13.6)
            if s1 - s0 > .8 and r.random() < .85:
                pad(w, z0, z1, s0, s1, .08, .20, r.choice(("LINING", "GREY", "LINING", "LINING")), .03, .3)
    for z in (-12.8, -8.4, -4.3, 4.3, 8.4, 12.8):
        pad(w, z - .2, z + .2, 2.2, 16.7, .08, .62, "RIB", .02)
    for s in (7.8, 12.4):
        for k in (-1, 1):
            pad(w, *sorted((k * 4.3, k * 18.6)), s - .18, s + .18, .08, .50, "RIB", .02)
    pad(w, -4.2, 4.2, 4.6, 16.4, .06, .55, "GREY", .05, 1.5)
    for k in (-1, 1):
        pad(w, *sorted((k * .06, k * 3.6)), 5.3, 15.8, .4, .72, "RIB", .04, .9)
        pad(w, *sorted((k * .4, k * 3.0)), 9.4, 9.9, .7, .80, "HAZARD", 0, 0, 0)
        ring(w, k * 1.6, 12.4, .70, [(0, .62), (.12, .62), (.20, .5), (.20, .34), (.05, .3), (.05, 0)], 20, "RIB")
    box(.9, FRONT, LOW + 1.0, LOW + 1.16, -16.0, 16.0, "DECK", .02)      # what's left of its floor


def middle():
    """The band round its middle: thick, and plainer than the rest."""
    along(JOINT + .25, 19.0 - .25, outline(0), "VOID", 0)
    along(BAND0 - .05, BAND1 + .05, outline(PROUD - .32), "VOID", 0)
    for side in (1, -1):
        base, faces = section(side), section(side, PROUD)
        for i, (b, m) in enumerate(zip(base, faces)):                     # its sloping sides
            for x0, x1 in ((JOINT + .05, BAND0), (19.0 - .05, BAND1)):
                hull([b.at(x0, s, d) for s in (.0, b.long) for d in (-.3, .0)] + [m.at(x1, s, d) for s in (.0, m.long) for d in (-.5, 0)], "OCHRE" if i < 3 else "RIB", .03)
        roof, slant, wall, low, belly = faces
        e0, e1 = BAND0, BAND1
        lay(roof, [(e0, e1, 6.3, roof.long, "OCHRE", 0, [(12.4, 11.8, 1.6, .14)] if side > 0 else [])])
        lay(slant, [(e0, e1, 0, slant.long, "OCHRE", 0, [])])
        pad(slant, e0 + 1.1, e1 - 1.1, 1.3, slant.long - 1.3, 0, .20, "OCHRE", .05, .5)
        bolts(slant, [(x, s) for x in (e0 + 1.6, e1 - 1.6) for s in (1.9, slant.long - 1.9)], .20, .10)
        if side > 0:
            lay(wall, [(e0, 13.4, 0, 5.4, "OCHRE", 0, []), (13.4, e1, 0, wall.long, "OCHRE", -.05, [(16.0, 6.2, 1.5, .16)]), (e0, 13.4, 5.4, wall.long, "GREY", -.05, [])])
            hatch(wall, 14.6, 16.6, 1.2, 3.8)
        else:
            lay(wall, [(e0, 14.8, 0, wall.long, "OCHRE", 0, [(11.6, 3.0, 1.4, .16)]), (14.8, e1, 0, 4.2, "GREY", -.05, []), (14.8, e1, 4.2, wall.long, "OCHRE", 0, [])])
            vent(wall, 11.0, 13.8, 5.6, 8.4, 6)
            patch(wall, 16.5, 7.0, 1.0, .8, .06, "PRIMER")
        plating_ = [(e0, e1, 0, f.long) for f in (low, belly)]
        for f, (a, b, c, d) in zip((low, belly), plating_):
            pad(f, a, b, c + .03, d - .03, -.32, 0, "OCHRE", .03)
    top = TOP + PROUD
    box(BAND0 + .03, BAND1 - .03, top - .32, top, -6.24, 6.24, "OCHRE", .035)
    mark(roof, BAND0, BAND1, -6.24, 6.24)
    box(BAND0 + 1.0, BAND1 - 1.0, top - .02, top + .24, -5.0, 5.0, "OCHRE", .06)
    mark(roof, BAND0 + 1.0, BAND1 - 1.0, -5.0, 5.0)
    bolts(Face((top + .24, 0), (top + .24, 1), (1, 0), 1), [(x, s) for x in (BAND0 + 1.5, BAND1 - 1.5) for s in (-4.4, -1.5, 1.5, 4.4)], 0, .11)
    pad(Face((top + .24, 0), (top + .24, 1), (1, 0), 1), 12.3, 14.5, -1.1, 1.1, 0, .10, "GREY", .02, .3)


def engine_room():
    """From the band to its end: the roof open over its pipes, a plate gone from its side, and the wall its engines are on."""
    hole = (19.9, 23.2, 2.4, 7.4)
    along(18.9, WALL, outline(-.32), "VOID", 0)
    kit.cut(kit.pieces[-1], lambda: [box(19.5, WALL + .1, TOP - 2.3, TOP + 1, -7.6, 7.6, "VOID", 0), solid(section(1)[2], *hole, -1.24, .5)])
    r = random.Random(9)
    for side in (1, -1):
        roof, slant, wall, low, belly = faces = section(side)
        x0, x1 = 19.05, WALL - .05
        lay(roof, [(x0, x1, 7.8, roof.long, "OCHRE", 0, [])])
        lay(slant, [(x0, 22.0, 0, slant.long, "OCHRE", -.05, []), (22.0, x1, 0, slant.long, "OCHRE", 0, [])] if side > 0 else [(x0, x1, 0, slant.long, "OCHRE", 0, [(21.6, 3.2, 1.3, .15)])])
        if side > 0:
            a, b, c, d = hole
            lay(wall, [(x0, x1, 0, c - .1, "OCHRE", 0, []), (x0, a - .1, c - .1, d + .1, "OCHRE", 0, []), (b + .1, x1, c - .1, d + .1, "OCHRE", -.05, []), (x0, x1, d + .1, wall.long, "OCHRE", -.05, [])])
            innards(wall, *hole, 6, 3)
            peeled(wall, a + .05, b - .6, c + .5, d + .02, "OCHRE", 1.05, .3, .9, 8)
        else:
            lay(wall, [(x0, x1, 0, 5.6, "OCHRE", -.05, []), (x0, x1, 5.6, wall.long, "OCHRE", 0, [])])
            window(wall, 20.6, 2.6)
            window(wall, 22.4, 2.6)
        for f in (low, belly):
            pad(f, x0, x1, .03, f.long - .03, -.32, 0, "OCHRE", .03)
        # Its rim: a thick shell, armoured in plates that have lost their paint, with a heavy edge.
        for i, f in enumerate(faces):
            mitred(f, i, WALL - .2, END - .15, -1.15, -.30, "RIB", 0)
            mitred(f, i, END - .35, END + .15, -1.35, .26, "GREY" if i in (0, 4) else "PRIMER", .06)
        e0, e1 = WALL + .08, END - .4
        for f, some in ((roof, [(0, 7.6, "GREY", -.05), (7.8, roof.long - .05, "PRIMER", .20)]), (slant, [(.05, 3.1, "PRIMER", .20), (3.25, slant.long - .05, "PRIMER", .16)]),
                        (wall, [(.05, 4.3, "PRIMER", .20), (6.7, wall.long - .05, "OCHRE" if side > 0 else "PRIMER", .16)]), (low, [(.05, low.long - .05, "RIB", .05)]), (belly, [(.05, belly.long, "RIB", .05)])):
            for a, b, mat, up in some:
                pad(f, e0, e1, a, b, -.32, up, mat, .04, .25 if b - a > 2 and up > .1 else 0, .04)
                if up > .1:
                    bolts(f, [(x, s) for x in (e0 + .45, e1 - .45) for s in (a + .5, b - .5)], up, .11)
        for s, q, mat in ((4.75, .17, "STEEL"), (5.3, .24, "OCHRE"), (5.95, .20, "STEEL")):                                  # pipes in the slot between two of them
            rod(wall.at(WALL - .1, s, -.12), wall.at(END - .2, s, -.12), q, 12, mat)
        pad(wall, 26.0, 26.4, 4.35, 6.5, -.32, .16, "RIB", .02)
    # The roof's open bay.
    pit = TOP - 2.3
    box(19.5, WALL, pit - .02, pit + .08, -7.6, 7.6, "LINING", 0)
    for z0, z1 in ((-7.85, -7.45), (7.45, 7.85)):
        box(19.1, WALL + .1, TOP - .9, TOP + .10, z0, z1, "GREY", .03)
    for x in (19.35, WALL - .1):
        box(x - .2, x + .2, TOP - .8, TOP + .06, -7.6, 7.6, "RIB", .02)
    for x in (21.1, 22.9):
        box(x - .16, x + .16, pit, pit + .5, -7.5, 7.5, "RIB", .02)
    for z, q, y, mat in ((-6.3, .62, 1.15, "OCHRE"), (-4.7, .42, 1.0, "STEEL"), (-3.3, .55, 1.1, "RIB"), (-1.5, .72, 1.25, "STEEL"), (.6, .45, 1.0, "OCHRE"), (2.1, .62, 1.15, "RIB"), (3.9, .46, 1.0, "STEEL"), (5.7, .72, 1.25, "OCHRE")):
        rod(g(19.4, pit + y, z), g(WALL + .1, pit + y, z), q, 18, mat)
        for x in (20.4, 22.0, 23.7):
            rod(g(x - .12, pit + y, z), g(x + .12, pit + y, z), q * 1.18, 18, "GREY" if mat == "RIB" else "RIB")
    # The engines' wall: plates, the girders between them, and what each engine stands on.
    w = Upright(WALL, 1)
    hull([g(x, y, z) for x in (WALL - .05, WALL + .10) for y, z in outline(-1.0)], "LINING", 0)
    for z in (-16.6, -9.3, -3.4, 3.4, 9.3, 16.6):
        a, b = (5.5, 13.8) if abs(z) > 16 else (1.4, 16.4)
        pad(w, z - .3, z + .3, a, b, .08, .75, "RIB", .03)
    for s in (3.2, 8.8, 14.4):
        pad(w, -17.4 if s == 8.8 else -14.6, 17.4 if s == 8.8 else 14.6, s - .28, s + .28, .08, .62, "RIB", .03)
    for i, (y, z, k, x) in enumerate(ENGINES):
        q = 3.05 * k
        place = lambda t, a, b: g(t, y + a, z + b)
        kit.lathe([(WALL, q * 1.12), (WALL + .45, q * 1.12), (WALL + .55, q), (x - .12, q), (x - .12, 0)], 36, "GREY", place=place)
        for j in range(8):
            t = math.tau * (j + .5) / 8
            c, s = math.cos(t), math.sin(t)
            hull([g(a, y + c * b - s * v, z + s * b + c * v) for v in (-.10, .10) for a, b in ((WALL, q), (WALL, q + 1.0), (WALL + .25, q + 1.0), (max(x - .2, WALL + .9), q + .05))], "RIB", .02)
        for j in range(3 if i else 4):                                    # its pipes, out of the wall and into it
            t = (.9, 2.7, 4.6, 5.7)[j] + i * .5
            c, s = math.cos(t), math.sin(t)
            m = r.choice(("STEEL", "OCHRE", "RIB", "STEEL"))
            path = [(WALL, q + 1.35), (WALL + 1.0, q + 1.35), (x + .8 * k, q + .95), (x + 1.8 * k, 2.3 * k)]
            tube(kit.curve([g(a, y + c * b, z + s * b) for a, b in path], 5), .26 * max(k, .75), 10, m)
    for side in (1, -1):                                                  # tanks in the corners, and long pipes round the inside
        for y0, y1, z, q in ((6.0, 9.6, 17.5, .95), (10.8, 14.4, 17.5, .95)):
            lathe_ = [(y0, 0), (y0 + .1, q * .6), (y0 + .4, q), (y1 - .4, q), (y1 - .1, q * .6), (y1, 0)]
            kit.lathe(lathe_, 20, "GREY" if y0 > 9 else "OCHRE", place=lambda t, a, b: g(WALL + 1.35 + a, t, z * side + b))
            for y in (y0 + .9, y1 - .9):
                kit.lathe([(y - .12, q), (y - .12, q + .08), (y + .12, q + .08), (y + .12, q)], 20, "RIB", place=lambda t, a, b: g(WALL + 1.35 + a, t, z * side + b))
        for off, q, x, mat in ((1.75, .22, 1.9, "STEEL"), (2.2, .16, 1.2, "OCHRE")):
            ps = outline(-off)[:4]
            tube([g(WALL + x, y, z * side) for y, z in [(ps[0][0], 1.0), *ps, (ps[3][0], 1.0)]], q, 10, mat)


# ---------------------------------------------------------------- what it stands on
def cradle(x, side, foot):
    """A leg against the hull's side, braced from outside, on a big bolted plate whose top is at y `foot`."""
    z = lambda v: v * side
    def block(x0, x1, y0, y1, z0, z1, mat, bevel=.04):
        box(x0, x1, y0, y1, *sorted((z(z0), z(z1))), mat, bevel)
    block(x - 1.9, x + 1.9, foot - 1.4, foot, 15.6, 25.4, "RIB", .06)
    for k in (-1, 1):
        for a in (16.4, 22.2, 24.7):
            stud(g(x + k * 1.45, foot, z(a)), tuple(q - p for p, q in zip(g(0, 0, 0), g(0, 1, 0))), .19, .16)
    block(x - .85, x + .85, foot - .05, 8.6, 20.32, 21.6, "PRIMER")       # the upright, with cheeks and a cap
    for k in (-1, 1):
        block(x + k * .95 - .13, x + k * .95 + .13, foot, 8.75, 20.28, 21.8, "RIB", .02)
        hull([g(x + k * .5 + w, y, z(v)) for w in (-.14, .14) for y, v in ((foot, 21.6), (foot, 25.0), (foot + .55, 25.0), (7.6, 21.6), (6.1, 21.6))], "PRIMER", .03)
    block(x - .8, x + .8, foot + 1.1, foot + 1.5, 21.6, 23.9, "RIB", .02)
    block(x - 1.1, x + 1.1, 8.5, 9.0, 20.25, 22.0, "GREY")
    hull([g(x + w, y, z(v)) for w in (-.8, .8) for y, v in ((foot, 15.9), (foot, 20.4), (LOW - .02, 16.4), (LOW + LO - .1, 20.2), (LOW - .02, 15.9))], "RIB", .04)     # what the hull's corner lies in


def stands():
    for x, foot in ((6.2, .12), (25.9, -.32)):
        for side in (1, -1):
            cradle(x, side, foot)
        box(x - .7, x + .7, foot - 1.2, LOW - .02, -15.9, 15.9, "RIB", .05)
        for z in (-9.5, 0, 9.5):                                          # blocks under the beam between them
            box(x - 1.5, x + 1.5, foot - 1.4, foot + .25, z - 1.6, z + 1.6, "GREY", .06)


def scaffold():
    x0, x1, z0, z1, high = 10.6, 16.6, 21.75, 24.75, 13.9
    levels = (4.3, 8.5, 12.7)
    for x in (x0, x1):
        for z in (z0, z1):
            rod(g(x, -1.0, z), g(x, high, z), .13, 10, "GREY")
            box(x - .45, x + .45, -1.2, -.12, z - .45, z + .45, "RIB", .03)
    for y in (.5, *levels, 13.75):
        for z in (z0, z1):
            rod(g(x0, y - .12, z), g(x1, y - .12, z), .09, 8, "GREY")
        for x in (x0, x1):
            rod(g(x, y - .12, z0), g(x, y - .12, z1), .09, 8, "GREY")
    for i, (a, b) in enumerate(zip((.5, *levels), levels)):
        p, q = (x0, x1) if i % 2 else (x1, x0)
        rod(g(p, a, z1 + .10), g(q, b - .2, z1 + .10), .085, 8, "HAZARD")
        rod(g(q, a, z1 + .24), g(p, b - .2, z1 + .24), .085, 8, "HAZARD")
        for x in (x0 - .1, x1 + .1):
            rod(g(x, a, z0 if i % 2 else z1), g(x, b - .2, z1 if i % 2 else z0), .085, 8, "HAZARD")
        for j in range(4):                                                # its boards, one a bit askew
            z = z0 + .1 + (z1 - z0 - .2) * (j + .5) / 4
            k = .22 if (i, j) == (1, 2) else 0
            hull([g(x, b + h, z + w + (k if x > x0 else -k)) for x in (x0 - .35 + k, x1 + .35 - k * 3) for w in (-.32, .32) for h in (-.08, .02)], "DECK", .015)
    for y in (13.2,):
        rod(g(x0, y, z1), g(x1, y, z1), .07, 8, "HAZARD")


def around():
    """What casts shade on it, for the baking: its engines, and the ground."""
    for y, z, k, x in ENGINES:
        kit.lathe([(x + a * k, q * k) for a, q in ((0, 0), (0, 2.5), (4, 2.5), (5, 1.8), (7, 2.9), (10, 3.9), (13.5, 4.4), (13.3, 4.2), (6, 1.8), (5, 0))], 24, "VOID", place=lambda t, a, b: g(t, y + a, z + b))
    box(-25, 60, -1.6, -.25, -50, 50, "VOID", 0)
    finish("OTHER_Stern", (0, 0, 0))


if __name__ == "__main__":
    bell()
    torn_end()
    along(FRONT, JOINT + .3, outline(-.32), "VOID", 0)
    kit.cut(kit.pieces[-1], lambda: [box(FRONT - .1, 8.7, TOP - 2.1, TOP + 1, -7.3, 7.3, "VOID", 0)])
    middle()
    engine_room()
    stands()
    scaffold()
    done("Stern", False)
    around()
    kit.save("wreck_engine.blend")
