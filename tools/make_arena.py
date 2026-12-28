"""Models Battle Arena's fusion tower and reactor -> art/arena.blend, and what robots and shots bump into -> maps/arena.json.

    blender -b --python tools/make_arena.py          (REPLACES art/arena.blend)
    blender -b art/arena.blend --python tools/bake_props.py -- FusionTower Reactor
    blender -b art/arena.blend --python tools/export_arena.py

WORK IN PROGRESS: neither is finished.

They're one family, made of the same parts: a ball of crystals (which build/cells.gd draws) on a trumpet of a foot, two curved arms, and a
wide dish round it that's cut in two, with each half climbing as it goes round. The tower has one dish. The reactor's leans, and it has a
slim ring inside it as well. Each is the same from both ends, so only one half's made here: build/cells.gd puts another beside it, turned round.

Everything is (forward, side, up) in metres, as big as it is in the game: forward is where the dish's gaps are. It's kept a third of that size,
so that bake_props.py's chips and rust come out as big as they do on the containers. The pieces of each stand APART in a row, and are painted together.
"""
import bmesh, bpy, json, math, os, sys
import numpy as np
from math import cos, pi, sin, tau
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit as kit
from part_kit import add, at, hull, soften, stud
SMALLER = 3.0
APART = 60.0                                                              # metres between one piece and the next, before that
solid = {}                                                                # piece -> the solids it's made of, as lists of points
V = Vector
UP = lambda p, k: (0, 0, 1)


def pol(r, t, u): return (r * cos(t), r * sin(t), u)
def span(a, b, n): return [a + (b - a) * i / n for i in range(n + 1)]
def cut(l, a, b): return l[round(a * (len(l) - 1)):round(b * (len(l) - 1)) + 1]
def away(c): return lambda p, k: p - V(c)


def curve(ps, n=24):
    """A smooth path through some points."""
    ps = [V(p) for p in ps]
    q, out = [ps[0] * 2 - ps[1]] + ps + [ps[-1] * 2 - ps[-2]], []
    for i in range(1, len(q) - 2):
        m = max(2, round(n / (len(q) - 3)))
        for k in range(m):
            t = k / m
            a, b, c, d = q[i - 1:i + 3]
            out.append(tuple(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out + [tuple(ps[-1])]


def bar(points, wide, thick, mat, face, closed=False, out=0.0, n=12, hard=False):
    """A smooth bar along a path, with a rounded section. wide, thick: numbers, or functions of 0..1. face: which way its thickness goes. out: how far to
    shift it that way. hard: with cut-off corners instead."""
    pts, loops, m = [V(p) for p in points], [], len(points)
    g = lambda x, k: x(k) if callable(x) else x
    r = lambda x: abs(x) ** (2 / 2.6) * (1 if x > 0 else -1)
    for i, p in enumerate(pts):
        a, b = (pts[(i - 1) % m], pts[(i + 1) % m]) if closed else (pts[max(i - 1, 0)], pts[min(i + 1, m - 1)])
        k, d = i / max(m - 1, 1), (b - a).normalized()
        o = V(face(p, k))
        o = (o - d * o.dot(d)).normalized()
        w, W, T = d.cross(o), g(wide, k) / 2, g(thick, k) / 2
        if hard:
            c = min(W, T) * .5
            sec = ((W, T - c), (W - c, T), (-W + c, T), (-W, T - c), (-W, -T + c), (-W + c, -T), (W - c, -T), (W, -T + c))
        else:
            sec = [(W * r(cos(j * tau / n)), T * r(sin(j * tau / n))) for j in range(n)]
        loops.append([p + o * out + w * x + o * y for x, y in sec])
    bm = bmesh.new()
    rows = [[bm.verts.new(at(p)) for p in l] for l in loops]
    m = len(rows[0])
    for a, b in list(zip(rows, rows[1:])) + ([(rows[-1], rows[0])] if closed else []):
        for k in range(m):
            bm.faces.new((a[k], a[(k + 1) % m], b[(k + 1) % m], b[k]))
    if not closed:
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
    soften(add(bm, mat), 25 if hard else 40)


def skin(f, us, vs, thick, mat, lift=0.0, bevel=0.0):
    """A curved plate: f(u, v) -> a point. lift: how far to one side of there its middle is."""
    P = [[V(f(u, v)) for v in vs] for u in us]
    U, W = len(us), len(vs)
    def nor(i, j):
        n = (P[min(i + 1, U - 1)][j] - P[max(i - 1, 0)][j]).cross(P[i][min(j + 1, W - 1)] - P[i][max(j - 1, 0)]).normalized()
        return n if n.z > 0 else -n
    bm = bmesh.new()
    top, low = ([[bm.verts.new(at(P[i][j] + nor(i, j) * (lift + s * thick / 2))) for j in range(W)] for i in range(U)] for s in (1, -1))
    for g in (top, low):
        for i in range(U - 1):
            for j in range(W - 1):
                bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
    for i in range(U - 1):
        for j in (0, W - 1):
            bm.faces.new((top[i][j], top[i + 1][j], low[i + 1][j], low[i][j]))
    for j in range(W - 1):
        for i in (0, U - 1):
            bm.faces.new((top[i][j], top[i][j + 1], low[i][j + 1], low[i][j]))
    soften(add(bm, mat, bevel), 30)


def turned(profile, mat, n=30, sides=48):
    """Spun round the middle: (radius, height), smoothed."""
    ps = curve([(r, 0, u) for r, u in profile], n)
    soften(kit.post(0, 0, [(p[2], max(p[0], .001)) for p in ps], sides, mat, 0, pi / sides, True), 40)


def ring(r, u, wide, thick, mat, n=64):
    """wide is up and down, thick is outwards."""
    bar([pol(r, t, u) for t in span(0, tau, n)[:-1]], wide, thick, mat, lambda p, k: (p.x, p.y, 0), True, hard=True)


def bolts(points, face, r=.075):
    for p in points:
        way = V(face(V(p), 0)).normalized()
        stud(tuple(V(p)), tuple(way), r, r * .7, "STEEL", 6)


# --- the parts
def foot(k, w=1.0, up=0.0):
    """w: how wide it is for its height. up: how much taller its neck is than its skirt needs."""
    high = lambda u: u * k + up * min(max((u - 1.55) / 1.17, 0), 1)
    K = lambda ps: [(r * k * w, high(u)) for r, u in ps]
    turned(K([(2.70, 0), (2.66, .22), (2.42, .36)]), "FRAME", 8)
    ring(2.44 * k * w, .37 * k, .08 * k, .13 * k, "GLOW")
    turned(K([(2.38, .32), (1.62, .72), (1.0, 1.55), (.93, 2.1), (1.42, 2.72), (1.42, 2.95), (.45, 3.05)]), "HULL", 36)
    ring(1.03 * k * w, 1.60 * k, .22 * k, .12 * k, "FRAME")
    ring(1.46 * k * w, high(2.84), .11 * k, .07 * k, "GLOW")
    if up:                                                                # a collar, so that a long neck isn't bare
        for d, high_, thick, mat in ((0, .34, .12, "FRAME"), (0, .10, .16, "GLOW")):
            ring(.90 * k * w, high(2.12) + d, high_ * k, thick * k, mat)
    for i in range(8):                                                    # ribs down its skirt, each bolted to the rim
        t = (i + .5) * tau / 8
        bar([pol(r * k * w, t, u * k) for r, u in ((1.02, 1.62), (1.18, 1.24), (1.45, .93), (1.85, .66), (2.36, .42))], .24 * k, .13 * k, "FRAME", lambda p, q: (p.x, p.y, 2.2 * k), hard=True)
        c, s = cos(t), sin(t)
        hull([(k * (r * w * c - e * s), k * (r * w * s + e * c), k * u) for r in (2.12, 2.60) for e in (-.24, .24) for u in (.24, .50 - .10 * (r > 2.3))], "STEEL", .03 * k)
        bolts([(k * (2.34 * w * c - e * s), k * (2.34 * w * s + e * c), .455 * k) for e in (-.14, .14)], lambda p, q: (c * .2, s * .2, 1), .05 * k)
    for i in range(4):                                                    # vents between them
        t = i * tau / 4
        for j in range(3):
            r, u = 1.44 + .17 * j, .90 - .105 * j
            bar([pol(r * k * w, t + a, u * k) for a in (-.13, 0, .13)], .055 * k, .09 * k, "TRIM", lambda p, q: (p.x, p.y, 1.9 * k), hard=True)
    ring_ = lambda r, u: [pol(r * k * w, t, high(u)) for t in span(0, tau, 12)[:-1]]
    solid[piece] = [ring_(2.66, 0) + ring_(2.66, .22) + ring_(2.38, .36), ring_(2.2, .3) + ring_(1.62, .76), ring_(1.62, .7) + ring_(1.03, 1.6), ring_(1.03, 1.5) + ring_(1.45, 2.75) + ring_(1.42, 3.0)]


def arm(r, h, u0, k, low):
    """From the foot out to the middle of a half. The other's this one turned round."""
    t = pi / 2
    q = curve([pol(.9 * k, t, u0), pol(r * .48, t, u0 + .35 * k + low), pol(r * .86, t, u0 + (h - u0) * .42), pol(r, t, h)], 36)
    m, W, T = away((0, 0, h + 2 * k)), lambda x: (1.5 - .5 * x) * k, lambda x: (.8 - .2 * x) * k
    bar(q, W, T, "HULL", m, n=16)
    for a in (.30, .68):
        bar(cut(q, a, a + .06), lambda x: (1.6 - .5 * a) * k, lambda x: (.9 - .2 * a) * k, "FRAME", m, n=16)
    under = lambda a, b, d: [tuple(V(p) + (V(p) - V((0, 0, h + 2 * k))).normalized() * (.40 - .1 * x) * k * d) for p, x in ((q[i], i / len(q)) for i in range(round(a * len(q)), round(b * len(q))))]
    for a, b in ((.08, .29), (.38, .66), (.76, .94)):
        bar(under(a, b, 1.0), .34 * k, .10 * k, "TRIM", m, hard=True)     # a channel, with the light in it
        bar(under(a + .015, b - .015, 1.12), .15 * k, .08 * k, "GLOW", m, hard=True)
    for s in (-1, 1):                                                     # and a hose along the inside
        kit.tube([tuple(V(p) + V((s * .30 * k, 0, 0))) for p in under(.10, .93, -1.12)], .065 * k, 8, "RUBBER")
    for a in (.16, .52, .84):
        bar([tuple(V(under(a, a + .06, -1.12)[0]) + V((s * .46 * k, 0, 0))) for s in (-1, 1)], .16 * k, .16 * k, "STEEL", m, hard=True)
    hub = lambda a, b, c, mat: hull([(c * k * cos(j * tau / 20), r + x * k, h + c * k * sin(j * tau / 20)) for x in (a, b) for j in range(20)], mat, .05 * k)
    hub(-.44, .44, .62, "FRAME")                                          # what the dish hinges on
    hub(-.53, .53, .46, "STEEL")
    hub(-.57, .57, .27, "GLOW")
    solid[piece] = [[tuple(V(p) + V((s * W(i / len(q)) * .46, 0, 0)) + (V(p) - V((0, 0, h + 2 * k))).normalized() * d * T(i / len(q)) * .46) for i in (a, b) for p in (q[i],) for s in (-1, 1) for d in (-1, 1)]
                    for a, b in zip(range(0, len(q) - 1, 5), list(range(5, len(q) - 1, 5)) + [len(q) - 1])]


def half(r0, r1, climb, cone, thick, k, seams, ribs=True):
    """Half a dish, round the middle of the ring it's part of. climb: how much higher it ends than it starts. cone: how much higher its outside is."""
    U, wide = span(0, 1, 44), r1 - r0
    W = span(0, 1, 6 if wide > 3 else 3)
    def f(u, v):
        end = abs(2 * u - 1) ** 7
        w = .5 + (v - .5) * (1 - .45 * end)
        return pol(r0 + wide * w, u * pi * 1.03, cone * (w - .5) + climb * (u - .5) * (.5 + .5 * w))
    skin(f, U, W, thick * .62, "TRIM")                                    # only seen in the gaps between what's next
    joint = [0] + seams + [1]
    gap = .012
    rows = ((.09, .47), (.53, .91)) if wide > 3 else ((.12, .88),)
    for a, b in zip(joint, joint[1:]):                                    # armour on both faces, with gaps where it meets
        for v0, v1 in rows:
            u0, u1 = a + gap + .012 * (a == 0), b - gap - .012 * (b == 1)
            n = max(3, round((u1 - u0) * 40))
            for s in (1, -1):
                skin(lambda u, v: f(u0 + (u1 - u0) * u, v0 + (v1 - v0) * v), span(0, 1, n), span(0, 1, 3 if wide > 3 else 2), .10 * k, "HULL", s * (thick * .31 + .04 * k), .025 * k)
    nor = lambda u, v: (V(f(min(u + .01, 1), v)) - V(f(max(u - .01, 0), v))).cross(V(f(u, min(v + .02, 1))) - V(f(u, max(v - .02, 0)))).normalized()
    nor_ = lambda u, v: nor(u, v) if nor(u, v).z > 0 else -nor(u, v)
    edge = [f(u, 1) for u in U] + [f(1, v) for v in W[-2::-1]] + [f(u, 0) for u in U[-2::-1]] + [f(0, v) for v in W[1:-1]]
    bar(edge, .38 * k, thick + .12 * k, "FRAME", UP, True)
    out = lambda u, v, d: tuple(V(f(u, v)) + (V(f(u, 1)) - V(f(u, 0))).normalized() * d)
    for v, d in ((1, .21), (0, -.21)):
        bar([out(u, v, d * k) for u in U[2:-2]], .16 * k, .13 * k, "GLOW", UP, hard=True)
    for u in seams:
        bar([f(u, v) for v in span(0, 1, 8)], .46 * k, thick + .16 * k, "FRAME", UP, hard=True)
        for s in (1, -1):
            bolts([tuple(V(f(u + d, v)) + nor_(u, v) * s * (thick / 2 + .07 * k)) for v in (.2, .5, .8) for d in (-.0045 * k, .0045 * k)], lambda p, q: nor_(u, .5) * s, .055 * k)
    if ribs:                                                              # its underside's what's seen from the ground: ribs, and a lit channel round it
        low = lambda u, v, d: tuple(V(f(u, v)) - nor_(u, v) * (thick / 2 + d * k))
        bar([low(u, .5, .10) for u in U[3:-3]], .42 * k, .20 * k, "TRIM", lambda p, q: (0, 0, 1), hard=True)
        bar([low(u, .5, .19) for u in U[4:-4]], .17 * k, .08 * k, "GLOW", lambda p, q: (0, 0, 1), hard=True)
        for a, b in zip(joint, joint[1:]):
            for e in (.33, .67):
                u = a + (b - a) * e
                for v0, v1 in ((.06, .42), (.58, .94)):
                    bar([low(u, v, .10 + .16 * sin(pi * (v - v0) / (v1 - v0))) for v in span(v0, v1, 6)], .22 * k, .30 * k, "FRAME", lambda p, q: (0, 0, 1), hard=True)
    for u, s in ((.022, 1), (.978, 1)):                                   # hazard paint where the ends stick out
        skin(lambda a, v: f(u + (a - .5) * .016, .2 + .6 * v), (0, 1), span(0, 1, 5), .05 * k, "HAZARD", thick / 2 + .06 * k)
        skin(lambda a, v: f(u + (a - .5) * .016, .2 + .6 * v), (0, 1), span(0, 1, 5), .05 * k, "HAZARD", -thick / 2 - .06 * k)
    solid[piece] = [[tuple(V(f(u, v)) + nor_(u, v) * s * (thick / 2 + .05 * k)) for u in (a, (a + b) / 2, b) for v in (c, d) for s in (1, -1)]
                    for a, b in zip(span(0, 1, 12), span(0, 1, 12)[1:]) for c, d in (((0, .5), (.5, 1)) if wide > 3 else ((0, 1),))]


def neck(k, top):
    """The reactor's ball sits higher, on this."""
    turned([(1.36 * k, 2.95 * k), (.88 * k, 3.35 * k), (.68 * k, 3.95 * k), (.78 * k, 4.5 * k), (1.22 * k, top - .3), (1.18 * k, top)], "HULL", 30)
    ring(.71 * k, 3.95 * k, .2 * k, .11 * k, "FRAME")
    ring(1.24 * k, top - .22, .1 * k, .08 * k, "GLOW")
    r_ = lambda r, u: [pol(r, t, u) for t in span(0, tau, 10)[:-1]]
    solid[piece] = [r_(1.3 * k, 2.95 * k) + r_(.72 * k, 3.9 * k), r_(.72 * k, 3.9 * k) + r_(1.22 * k, top)]


def cap(h, k):
    """On top of the reactor's ball, where its beam comes out."""
    turned([(.05, h - .5), (1.6, h - .35), (1.75, h + .1), (1.2, h + .65), (.75, h + .8), (.72, h + 1.05)], "HULL", 24)
    ring(1.74, h - .02, .18, .1, "GLOW")
    ring(.76, h + 1.0, .24, .2, "FRAME")
    turned([(.6, h + .85), (.5, h + 1.0), (.05, h + 1.02)], "GLOW", 6, 24)
    solid[piece] = [[pol(r, t, u) for r, u in ((1.7, h - .3), (1.7, h + .15), (.8, h + 1.1)) for t in span(0, tau, 10)[:-1]]]


def axle(r0, r1, u1):
    """What the inner ring turns on: out to the dish."""
    kit.tube([(0, r0, 0), (0, r1, u1)], .30, 12, "STEEL")
    for a in (.12, .88):
        p = V((0, r0, 0)).lerp(V((0, r1, u1)), a)
        kit.tube([tuple(p + V((0, -.16, 0))), tuple(p + V((0, .16, 0)))], .44, 12, "FRAME")
    solid[piece] = [[(x, y, u + z) for y, u in ((r0, 0), (r1, u1)) for x in (-.25, .25) for z in (-.25, .25)]]


# --- and what's made of them. The same numbers are in build/tower.gd and build/reactor.gd
TOWER = [("TowerFoot", lambda: foot(1.0, .86, 2.1)), ("TowerArm", lambda: arm(6.45, 12.0, 4.8, 1.0, .75)), ("TowerDish", lambda: half(3.7, 9.2, 3.8, 2.4, .36, 1.0, [.2, .5, .8]))]
REACTOR = [("ReactorFoot", lambda: foot(1.7)), ("ReactorNeck", lambda: neck(1.7, 9.0)), ("ReactorArm", lambda: arm(10.6, 13.6, 4.6, 1.55, 0)), ("ReactorCap", lambda: cap(18.7, 1.0)),
           ("ReactorDish", lambda: half(7.6, 13.6, 4.6, 2.2, .5, 1.4, [.2, .5, .8])), ("ReactorRing", lambda: half(6.3, 7.3, 2.76, .88, .4, 1.1, [.2, .5, .8], False)),
           ("ReactorAxle", lambda: axle(5.2, 7.9, -1.0))]
if __name__ == "__main__":
    for whole, parts in (("FusionTower", TOWER), ("Reactor", REACTOR)):
        row = []
        for i, (piece, make) in enumerate(parts):
            before = len(kit.pieces)
            make()
            here = kit.pieces[before:]
            print("MADE", piece, sum(len(p.vertices) - 2 for o in here for p in o.data.polygons), "triangles", len(solid[piece]), "solids")
            for o in here:
                o.data.transform(Matrix.Translation((i * APART, 0, 0)))
        kit.finish(whole, (0, 0, 0))
        o = bpy.data.objects[whole]
        o.data.transform(Matrix.Scale(1 / SMALLER, 4))
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
        o.data.uv_layers[0].uv.foreach_set("vector", np.zeros(len(o.data.loops) * 2, dtype=np.float32))
        o.data.polygons.foreach_set("select", [o.data.materials[p.material_index].name != "GLOW" for p in o.data.polygons])
        bpy.context.scene.tool_settings.mesh_select_mode = (False, False, True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=.0008, area_weight=.2)
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.average_islands_scale()
        bpy.ops.object.mode_set(mode="OBJECT")
        layer = o.data.uv_layers[0].uv
        for p in o.data.polygons:                                         # there's nothing to see on those
            if o.data.materials[p.material_index].name == "TRIM":
                for i in p.loop_indices:
                    layer[i].vector *= .3
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(rotate=True, margin=.0012, margin_method="FRACTION")
        bpy.ops.object.mode_set(mode="OBJECT")
    # forward is the game's z, side its x and up its y
    json.dump({n: [[round(c, 3) for f, s, u in one for c in (s, u, f)] for one in all_] for n, all_ in solid.items()}, open(os.path.join(kit.ROOT, "maps", "arena.json"), "w"), separators=(",", ":"))
    kit.save("arena.blend")
