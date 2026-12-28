"""Concepts for Battle Arena's fusion towers and reactors.
    blender -b --python tools/concept_arena.py -- parasol out.png [blue|red|nobody] [samples] [main|near|close|above]
Towers: parasol, lantern, tulip, gibbet (the crane lamp), and the tulip evolved: lily, crocus, fuchsia. Simple holders: cradle, hoop, prongs, ribbon, goblet, bobbin. The same idea at full size: horns, ring, arches, swirl, corona, trumpet, and the trumpet opened up: funnel, twist, saddle (the wave), ripple. A tower and a reactor to match: pair1, pair2, pair3. With MEASURE=1 it prints how many crystals can be hit from where instead. Reactors: crown, halo, stack. The sheets are art/concepts/arena_*.png.
(forward, side, up) in metres, at the size they'd be in the game. For looking at only: nothing's painted, and it's all whole."""
import os, sys, random, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit as kit
from part_kit import *
from math import sin, cos, pi, tau, radians
A = sys.argv[sys.argv.index("--") + 1:]
WHICH, OUT = A[0], A[1]
TEAM = A[2] if len(A) > 2 else "blue"
SAMPLES = int(A[3]) if len(A) > 3 else 48
VIEW = A[4] if len(A) > 4 else "main"
random.seed(7)
TINT = {"blue": (.03, .30, 1.0), "red": (1.0, .055, .03), "nobody": (1.0, .42, .05)}[TEAM]
for n in ("GLASS", "CRYSTAL", "DARKCRYSTAL"):
    mats[n] = bpy.data.materials.new(n); mats[n].use_nodes = True


def pol(r, t, u): return (r * cos(t), r * sin(t), u)
def V(p): return Vector(p)

def loft(loops, mat, bevel=0.0, closed=False, smooth=False):
    """A skin over a row of loops with as many points each."""
    bm = bmesh.new(); rows = [[bm.verts.new(at(p)) for p in l] for l in loops]; m = len(rows[0])
    for a, b in list(zip(rows, rows[1:])) + ([(rows[-1], rows[0])] if closed else []):
        for k in range(m): bm.faces.new((a[k], a[(k + 1) % m], b[(k + 1) % m], b[k]))
    if not closed: bm.faces.new(rows[0]); bm.faces.new(rows[-1])
    o = add(bm, mat, bevel)
    if smooth: soften(o, 35)
    return o

def beam(points, wide, thick, mat, face=None, bevel=.03, closed=False, chamfer=.24):
    """A bar along a path. wide and thick: numbers, or a function of 0..1. face: which way its thickness goes, at each point (else away from the mast)."""
    pts = [V(p) for p in points]; n = len(pts); loops = []
    for i, p in enumerate(pts):
        a, b = (pts[(i - 1) % n], pts[(i + 1) % n]) if closed else (pts[max(i - 1, 0)], pts[min(i + 1, n - 1)])
        d = (b - a).normalized(); k = i / max(n - 1, 1)
        out = V(face(p, k)) if face else V((p.x, p.y, 0)) if Vector((p.x, p.y)).length > .01 else V((1, 0, 0))
        out = (out - d * out.dot(d)).normalized(); w = d.cross(out)
        W = (wide(k) if callable(wide) else wide) / 2; T = (thick(k) if callable(thick) else thick) / 2
        if mat == "FRAME": W, T = W * 1.35, T * 1.3
        c = min(W, T) * chamfer * 2
        loops.append([tuple(p + w * x + out * y) for x, y in ((W, T - c), (W - c, T), (-W + c, T), (-W, T - c), (-W, -T + c), (-W + c, -T), (W - c, -T), (W, -T + c))])
    return loft(loops, mat, bevel, closed)

def sheet(f, us, vs, thick, mat, bevel=0.0):
    """A curved plate: f(u, v) -> a point."""
    P = [[V(f(u, v)) for v in vs] for u in us]; U, W = len(us), len(vs)
    def nor(i, j):
        a = P[min(i + 1, U - 1)][j] - P[max(i - 1, 0)][j]; b = P[i][min(j + 1, W - 1)] - P[i][max(j - 1, 0)]; return a.cross(b).normalized()
    bm = bmesh.new(); top = [[bm.verts.new(at(P[i][j] + nor(i, j) * thick / 2)) for j in range(W)] for i in range(U)]; low = [[bm.verts.new(at(P[i][j] - nor(i, j) * thick / 2)) for j in range(W)] for i in range(U)]
    for g, s in ((top, 1), (low, -1)):
        for i in range(U - 1):
            for j in range(W - 1): bm.faces.new([g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]][::s])
    for i in range(U - 1):
        for j in (0, W - 1): bm.faces.new((top[i][j], top[i + 1][j], low[i + 1][j], low[i][j]))
    for j in range(W - 1):
        for i in (0, U - 1): bm.faces.new((top[i][j], top[i][j + 1], low[i][j + 1], low[i][j]))
    o = add(bm, mat, bevel); soften(o, 30); return o

def pane(f, nu=14, nv=10, thick=.09, inset=.09, lines=()):
    sheet(f, span(0, 1, nu), span(0, 1, nv), thick, "GLASS")
    a, b = inset, 1 - inset; c = .10; up = lambda p, k: off(k)
    path = [(u, a) for u in span(a + c, b - c, nu)] + [(b, v) for v in span(a + c, b - c, nv)] + [(u, b) for u in span(b - c, a + c, nu)] + [(a, v) for v in span(b - c, a + c, nv)]
    def nor(u, v):
        e = .01; return (V(f(min(u + e, 1), v)) - V(f(max(u - e, 0), v))).cross(V(f(u, min(v + e, 1))) - V(f(u, max(v - e, 0)))).normalized()
    beam([f(u, v) for u, v in path], .075, thick + .04, "GLOW", lambda p, k: nor(*path[min(round(k * (len(path) - 1)), len(path) - 1)]), 0, True)
    for l in lines: beam([f(u, v) for u, v in l], .055, thick + .03, "GLOW", lambda p, k, l=l: nor(*l[min(round(k * (len(l) - 1)), len(l) - 1)]), 0)

def span(a, b, n): return [a + (b - a) * i / n for i in range(n + 1)]
def tube(points, r, mat, n=8): 
    pts = [V(p) for p in points]; loops = []; side = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); q = side if side else (V((0, 0, 1)) if abs(d.z) < .8 else V((1, 0, 0)))
        side = (q - d * q.dot(d)).normalized(); w = d.cross(side); loops.append([tuple(p + side * r * cos(k * tau / n) + w * r * sin(k * tau / n)) for k in range(n)])
    loft(loops, mat, 0, False, True)
def curve(ps, n=24):
    """A smooth path through some points."""
    ps = [V(p) for p in ps]; q = [ps[0] * 2 - ps[1]] + ps + [ps[-1] * 2 - ps[-2]]; out = []
    for i in range(1, len(q) - 2):
        m = max(2, round(n / (len(q) - 3)))
        for k in range(m):
            t = k / m; a, b, c, d = q[i - 1:i + 3]
            out.append(tuple(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out + [tuple(ps[-1])]
def drum(profile, n, mat, bevel=.03, turn=None, smooth=False): return post(0, 0, profile, n, mat, bevel, pi / n if turn is None else turn, smooth)
def band(r, u, wide, thick, mat, t0=0, t1=tau, n=72, bevel=.03, tilt=0):
    """Part of a ring: wide is up and down, thick is outwards."""
    whole = abs(t1 - t0 - tau) < 1e-6
    pts = [pol(r, t, u) for t in (span(t0, t1, n)[:-1] if whole else span(t0, t1, n))]
    return beam(pts, wide, thick, mat, (lambda p, k: (p.x, p.y, tilt * r)) if tilt else None, bevel, whole)
def lamp(r, t, u, w, h, d=.08, mat="GLOW"):
    c, s = cos(t), sin(t); hull([(a * c - b * s, a * s + b * c, u + z) for a in (r - d, r + d) for b in (-w / 2, w / 2) for z in (-h / 2, h / 2)], mat, .015)
def chunk(t, pts, mat, bevel=.04):
    """The solid round some points given as (out, across, up), turned to face t. Pass only one side: it's mirrored."""
    c, s = cos(t), sin(t); hull([(r * c - k * w * s, r * s + k * w * c, u) for r, w, u in pts for k in (1, -1)], mat, bevel)

# --- crystals: hexagonal ones that grow outwards, in layers. Those nearest hold on to the mount, and the rest to them
_gem = None
crystals = 0
def gem(p, way, r=.50, long=1.0):
    global _gem, crystals
    crystals += 1
    if not _gem:
        bm = bmesh.new(); rings = [[bm.verts.new((q * cos(i * tau / 6), q * sin(i * tau / 6), z)) for i in range(6)] for z, q in ((-.55, .55), (-.32, 1.0), (.34, 1.0), (.62, .45))]
        for a, b in zip(rings, rings[1:]):
            for i in range(6): bm.faces.new((a[i], a[(i + 1) % 6], b[(i + 1) % 6], b[i]))
        bm.faces.new(rings[0]); bm.faces.new(rings[-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        _gem = bpy.data.meshes.new("gem"); bm.to_mesh(_gem); bm.free(); _gem.materials.append(mats["CRYSTAL"])
    o = bpy.data.objects.new("gem", _gem); bpy.context.collection.objects.link(o)
    d = at(way) - at((0, 0, 0)); d.z = way[2]; o.location = at(p)
    lean = Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))) * .10
    o.rotation_mode = "QUATERNION"; o.rotation_quaternion = (d.normalized() + lean).to_track_quat("Z", "Y"); k = random.uniform(.92, 1.06); o.scale = (r * k, r * k, r * long * random.uniform(1.15, 1.75))
def barrel(radius, u0, u1, layers=2, step=.96, skip=None, gap=.86):
    """Crystals all round an upright spindle. radius: a function of height, of the outer layer's middle."""
    rows = round((u1 - u0) / (step * .87)); 
    for l in range(layers):
        for i in range(rows + 1):
            u = u0 + (u1 - u0) * i / rows; r = radius(u) - l * gap
            if r < .55: continue
            n = max(3, round(tau * r / step))
            for k in range(n):
                t = (k + .5 * (i % 2)) * tau / n
                if skip and skip(t, u): continue
                d = .15; slope = (radius(u + d) - radius(u - d)) / (2 * d); gem(pol(r, t, u), pol(1, t, -max(-1.6, min(1.6, slope))))
def ball(c, R, layers=2, step=.96, skip=None, gap=.86, size=.50):
    for l in range(layers):
        r = R - l * gap; n = round(4 * pi * r * r / (step * step * .87))
        for i in range(n):
            z = 1 - 2 * (i + .5) / n; t = i * pi * (3 - 5 ** .5); s = (1 - z * z) ** .5; way = (s * cos(t), s * sin(t), z)
            if skip and skip(way): continue
            gem(tuple(V(c) + V(way) * r), way, size)

# --- shared bits
def foot(r=2.3, h=.9, legs=6, turn=0.0):
    drum([(0, r), (h * .45, r * .96), (h * .6, r * .80), (h, r * .74)], 12, "FRAME", .05)
    band(r * .885, h * .56, .10, .10, "GLOW", n=48)
    for i in range(legs):
        t = turn + i * tau / legs
        chunk(t, [(r * .55, .42, h * 1.9), (r * .72, .42, h * 1.5), (r * 1.22, .50, h * .35), (r * 1.28, .50, 0), (r * .5, .5, 0)], "HULL", .06)
        chunk(t, [(r * 1.02, .20, h * .98), (r * 1.10, .20, h * .82), (r * .95, .20, h * .8)], "TRIM", .02)
        for w in (-.3, .3): stud((*[r * 1.18 * cos(t) - w * sin(t), r * 1.18 * sin(t) + w * cos(t)], h * .52), Vector((cos(t), sin(t), 1.6)).normalized(), .08, .05, "STEEL", 6)
def mast(u0, u1, r0, r1, n=8, lights=4):
    drum([(u0, r0), (u1, r1)], n, "FRAME", .06)
    for k in (.18, .55, .86):
        u = u0 + (u1 - u0) * k; r = r0 + (r1 - r0) * k; drum([(u - .22, r * 1.05), (u - .16, r * 1.17), (u + .16, r * 1.17), (u + .22, r * 1.05)], n, "STEEL", .02)
    for i in range(lights):
        t = i * tau / lights
        chunk(t, [(r0 * 1.02, .26, u0 + (u1 - u0) * .24), (r0 * 1.16, .20, u0 + (u1 - u0) * .27), (r1 * 1.18, .18, u0 + (u1 - u0) * .50), (r1 * 1.0, .24, u0 + (u1 - u0) * .52)], "HULL", .03)
        lamp((r0 + r1) / 2 * 1.02, t + pi / lights, u0 + (u1 - u0) * .38, .10, (u1 - u0) * .26, .07)
def spindle(u0, u1, r, n=8):
    drum([(u0, r), (u1, r)], n, "TRIM", .02)
    for u in span(u0, u1, max(2, round((u1 - u0) / 1.1))): drum([(u - .09, r * 1.0), (u - .06, r * 1.25), (u + .06, r * 1.25), (u + .09, r)], n, "STEEL", .015)

# ================= towers =================
def parasol():
    """Nearest to the old one: glass petals held out by ribs, a hole on top, and a visor down one side."""
    foot(); mast(.8, 6.0, .95, .62); spindle(5.8, 11.0, .42)
    barrel(lambda u: 2.05, 6.5, 10.6)
    N = 6
    def top(r): return 12.4 - 3.7 * (max(0, r - 2.9) / 5.7) ** 1.7
    ring0, ring1 = 2.9, 8.6
    band(ring0, top(ring0), .34, .5, "FRAME", n=60); band(ring0 - .30, top(ring0) - .02, .12, .10, "GLOW", n=60)
    for i in range(N):
        t0 = (i + .5) * tau / N; t1 = t0 + tau / N; low = .55 if i % 2 else 0.0
        reach = ring1 - (.0 if i % 2 else .7)
        # ribs, up from under the crystals and out over the canopy
        rib = curve([pol(.6, t0, 4.7), pol(2.6, t0, 5.0), pol(3.6, t0, 7.2), pol(3.05, t0, 10.4), pol(2.95, t0, 12.2)], 20)
        if i % 2 == 0: beam(rib, lambda k: .85 - .4 * k, lambda k: .7 - .3 * k, "FRAME", lambda p, k: (p.x, p.y, -.6 * (1 - k) * 4), .04)
        beam([pol(r, t0, top(r) + .14) for r in span(ring0 - .1, ring1 - .05, 12)], lambda k: 1.05 - .4 * k, .46, "HULL", lambda p, k: (0, 0, 1), .05)
        beam([pol(r, t0, top(r) + .38) for r in span(ring0 + .9, ring1 - 1.4, 8)], .16, .10, "GLOW", lambda p, k: (0, 0, 1), .02)
        pad = .05
        pane(lambda u, v, t0=t0, t1=t1, reach=reach: pol(ring0 + .2 + (reach - ring0 - .2) * v, t0 + pad + (t1 - t0 - 2 * pad) * u, top(ring0 + .2 + (reach - ring0 - .2) * v)), lines=[[(.5, v) for v in span(.09, .42, 5)], [(.5 + x * .5, .42 + abs(x)) for x in span(-.18, 0, 2)], [(.5 + x * .5, .42 + abs(x)) for x in span(0, .18, 2)]])
        band(reach, top(reach), .42, .34, "FRAME", t0, t1, 14, .04); band(reach + .19, top(reach), .09, .05, "GLOW", t0 + .12, t1 - .12, 12, .01)
        if i % 2 == 0: # plates where a petal's shorter
            chunk((t0 + t1) / 2, [(reach - .25, 1.0, top(reach) + .30), (reach + .35, .8, top(reach) + .22), (reach + .42, .7, top(reach) - .30), (reach - .2, .9, top(reach) - .25)], "HULL", .06)
        else:
            for z in (.32, .68): beam([pol(ring0 + .2 + (reach - ring0 - .2) * z, t, top(ring0 + .2 + (reach - ring0 - .2) * z) + .03) for t in span(t0 + pad, t1 - pad, 12)], .10, .10, "TRIM", lambda p, k: (0, 0, 1), .01)
    # the visor
    for i, (a, b) in enumerate(((-1.62, -.60), (-.56, .56), (.60, 1.62))):
        o = radians(152); d = 2.7 if i == 1 else 1.9
        f = lambda u, v, a=a, b=b, d=d: pol(8.75 - .5 * v * v, o + a + (b - a) * u, top(ring1) - .45 - d * v)
        a2, b2 = a, b
        pane(f, 14, 5, inset=.13)
        for v in (0, 1): beam([f(u, v) for u in span(0, 1, 14)], .28, .26, "FRAME", None, .03)
        for u in (0, 1): beam([f(u, v) for v in span(0, 1, 5)], .28, .26, "FRAME", None, .03)
        beam([tuple(V(f(u, 1)) + V(pol(.16, o + a + (b - a) * u, .0))) for u in span(.32, .68, 6)], .62, .34, "HULL", None, .06, chamfer=.38)

def lantern():
    """A hurricane lamp: three armoured columns bowed round the crystals. Glass above, windows below."""
    foot(2.6, 1.0, 6, pi / 6); mast(.9, 4.6, 1.25, .95); spindle(4.4, 12.6, .5)
    barrel(lambda u: 1.35 + 1.25 * max(0, sin(pi * (u - 4.9) / 7.0)) ** .8, 5.7, 11.1)
    drum([(4.3, 1.1), (4.7, 2.5), (5.0, 2.55), (5.1, 1.2)], 12, "FRAME", .05); band(2.56, 4.85, .10, .08, "GLOW")
    bow = [(1.5, 1.0), (3.0, 2.6), (4.75, 5.4), (5.15, 8.4), (4.2, 11.4), (2.5, 13.3)]
    prof = curve([(r, 0, u) for r, u in bow], 40)
    def rad(u):
        for a, b in zip(prof, prof[1:]):
            if a[2] <= u <= b[2]: return a[0] + (b[0] - a[0]) * (u - a[2]) / (b[2] - a[2])
        return prof[-1][0]
    for i in range(3):
        t = radians(60) + i * tau / 3; path = [pol(r, t, u) for r, _, u in prof]
        beam(path, lambda k: 1.15 - .35 * k, lambda k: .75 - .25 * k, "FRAME", None, .06)
        m = len(path)
        for a, b in ((.06, .30), (.34, .66), (.70, .94)):
            seg = [tuple(V(p) + V(pol(.32, t, 0))) for p in path[round(a * m):round(b * m)]]; beam(seg, lambda k: 1.5 - .5 * abs(k - .5), .42, "HULL", None, .08, chamfer=.38)
            beam([tuple(V(p) + V(pol(.24, t, 0))) for p in seg[2:-2]], .16, .10, "GLOW", None, .02)
        w = tau / 3; h = .16
        g = lambda u, v, t=t: pol(rad(8.9 + 4.1 * v) - .05, t + h + (w - 2 * h) * u, 8.9 + 4.1 * v)
        pane(lambda u, v, g=g: g(u * .485, v), 9, 8); pane(lambda u, v, g=g: g(.515 + u * .485, v), 9, 8)
        beam([g(u, 0) for u in span(0, 1, 18)], .34, .34, "FRAME", None, .04); beam([tuple(V(g(u, 0)) + V((0, 0, -.22))) for u in span(.05, .95, 16)], .08, .12, "GLOW", None, .01)
        beam([g(.5, v) for v in span(0, 1, 8)], .16, .16, "FRAME", None, .02)
        k = lambda u, t=t: pol(rad(5.35), t + h + .04 + (w - 2 * h - .08) * u, 5.35)
        beam([k(u) for u in span(0, 1, 18)], .42, .42, "FRAME", None, .04)
        for a, b in ((.05, .33), (.36, .64), (.67, .95)): beam([tuple(V(k(u)) + V(pol(.26, t + h + (w - 2 * h) * u, .34))) for u in span(a, b, 8)], 1.0, .28, "HULL", None, .06, chamfer=.4); beam([tuple(V(k(u)) + V(pol(.40, t + h + (w - 2 * h) * u, .34))) for u in span(a + .06, b - .06, 6)], .10, .08, "GLOW", None, .01)
    drum([(12.9, 2.2), (12.9, 3.0), (13.3, 3.15), (13.9, 2.5), (14.1, 1.75), (13.7, 1.6)], 12, "HULL", .06); band(1.72, 14.12, .10, .14, "GLOW")
    for i in range(3): 
        t = radians(0) + i * tau / 3; beam([pol(.4, t, 12.4), pol(2.2, t, 13.2)], .3, .3, "FRAME", lambda p, k: (0, 0, 1), .03)
        chunk(t, [(2.3, .5, 14.0), (3.3, .55, 13.3), (3.35, .5, 12.95), (2.6, .5, 13.0)], "FRAME", .05); lamp(3.32, t, 13.15, .5, .12)

def tulip():
    """Opens to the sky: glass petals of different heights round a spire of crystals. You shoot between them, or from above."""
    foot(2.2, .9, 4, pi / 4); mast(.8, 4.4, 1.0, .72)
    drum([(4.2, .7), (4.7, 1.5), (5.4, 1.75), (5.9, 1.3), (6.1, .6)], 10, "FRAME", .05); band(1.74, 5.35, .12, .10, "GLOW"); spindle(6.0, 12.6, .40)
    barrel(lambda u: 2.45 - 1.75 * ((u - 6.4) / 6.2) ** 1.25, 6.7, 12.3); gem((0, 0, 13.1), (0, 0, 1), .5, 1.5)
    P = curve([(1.5, 0, 5.0), (3.3, 0, 5.5), (4.9, 0, 7.2), (5.7, 0, 9.6), (6.5, 0, 12.0), (7.7, 0, 14.2)], 40)
    def spot(k): i = min(k, .9999) * (len(P) - 1); a, b = P[int(i)], P[int(i) + 1]; return V(a) + (V(b) - V(a)) * (i - int(i))
    for i, (deg, tall, half) in enumerate(((180, 1.0, .74), (62, .70, .60), (-62, .70, .60), (121, .84, .28), (-121, .84, .28)) if False else ((180, 1.0, .62), (90, .74, .56), (0, .56, .50), (-90, .74, .56))):
        t = radians(deg)
        def f(u, v, t=t, tall=tall, half=half):
            p = spot(v * tall); w = half * (sin(pi * min(1, .18 + .62 * v)) ** .8) * (1 - .55 * max(0, v - .72) / .28 if v > .72 else 1); x = 2 * u - 1
            return pol(p.x - .25 * x * x, t + w * x, p.z - .5 * tall * x * x * v)
        for x0, x1 in ((0, .47), (.53, 1)): pane(lambda u, v, f=f, x0=x0, x1=x1: f(x0 + (x1 - x0) * u, .14 + .86 * v), 8, 18, inset=.12)
        beam([tuple(V(f(.5, v)) + V(pol(.12, t, -.05))) for v in span(0, .97, 22)], lambda k: .95 - .62 * k, lambda k: .55 - .25 * k, "FRAME", None, .05)
        beam([tuple(V(f(.5, v)) + V(pol(.36, t, -.12))) for v in span(.10, .62, 14)], lambda k: 1.05 - .55 * k, .30, "HULL", None, .07, chamfer=.4)
        beam([tuple(V(f(.5, v)) + V(pol(.27, t, -.05))) for v in span(.68, .93, 8)], .14, .10, "GLOW", None, .02)
        edge = [f(0, v) for v in span(.10, 1, 18)] + [f(u, 1) for u in span(.1, .9, 8)] + [f(1, v) for v in span(1, .10, 18)]
        beam(edge, .36, .34, "FRAME", None, .03)
        tip = f(.5, 1); chunk(t, [(V(tip).xy.length - .35, .5, tip[2] - .55), (V(tip).xy.length + .30, .36, tip[2] - .1), (V(tip).xy.length + .15, .15, tip[2] + .55), (V(tip).xy.length - .2, .3, tip[2] + .15)], "HULL", .06)

# --- the tulip's children. The same from both ends, as two teams come at them from opposite ways: forward is along the bridge
def leaf(P, deg, half, v0=.06, tip=True, plates=((.08, .40), (.45, .72)), split=.03, curl=.25, wide=1.0, dip=.5):
    """A glass petal along a path given as (out, 0, up). half: how far round it goes each way, in metres, at 0..1 along it."""
    t = radians(deg)
    def spot(k): i = max(0, min(k, .9999)) * (len(P) - 1); a, b = P[int(i)], P[int(i) + 1]; return V(a) + (V(b) - V(a)) * (i - int(i))
    def f(u, v):
        p = spot(v); x = 2 * u - 1; w = half(v) * x; r = p.x - curl * x * x; return (r * cos(t) - w * sin(t), r * sin(t) + w * cos(t), p.z - dip * x * x * v)
    def nor(k):
        d = (spot(k + .02) - spot(k - .02)).normalized(); n = V((d.z, 0, -d.x)); return V((n.x * cos(t), n.x * sin(t), n.z))
    def along(a, b, n, d): return [tuple(V(f(.5, v)) + nor(v) * d) for v in span(a, b, n)]
    def face(a, b): return lambda p, k: nor(a + (b - a) * k)
    for x0, x1 in ((0, .5 - split), (.5 + split, 1)): pane(lambda u, v: f(x0 + (x1 - x0) * u, v0 + (1 - v0) * v), 8, 18, inset=.12)
    beam(along(0, .97, 26, .10), lambda k: wide * (1.0 - .62 * k), lambda k: .6 - .28 * k, "FRAME", face(0, .97), .05)
    for a, b in plates:
        beam(along(a, b, 12, .42 - .14 * a), lambda k: wide * (1.35 - .9 * (a + (b - a) * k)), .34, "HULL", face(a, b), .07, chamfer=.4)
        beam(along(a + .04, b - .04, 8, .60 - .14 * a), .13, .08, "GLOW", face(a + .04, b - .04), .02)
    beam([f(0, v) for v in span(v0, 1, 22)] + [f(u, 1) for u in span(.1, .9, 8)] + [f(1, v) for v in span(1, v0, 22)], .36, .34, "FRAME", None, .03)
    if v0 > .1: beam([f(u, v0) for u in span(0, 1, 10)], .36, .34, "FRAME", None, .03)
    if tip:
        q = V(f(.5, 1)); r = q.xy.length; chunk(t, [(r - .35, .5, q.z - .6), (r + .30, .36, q.z - .15), (r + .12, .15, q.z + .6), (r - .22, .3, q.z + .15)], "HULL", .06)
    return f
def blade(most, foot_, end, at_=.5):
    """How wide a petal is along it: foot_ at the bottom, most at at_, and end at the tip."""
    return lambda v: foot_ + (most - foot_) * sin(pi / 2 * v / at_) if v < at_ else end + (most - end) * cos(pi / 2 * (v - at_) / (1 - at_)) ** .8

def lily():
    """Wide open. Two petals lie down as ramps, one for each team, and the other four stand up as cover."""
    drum([(0, 3.0), (.5, 2.9), (.9, 2.4), (1.5, 2.2), (2.1, 2.6), (2.35, 2.5), (2.35, 1.0)], 12, "FRAME", .06); band(2.62, 2.08, .10, .10, "GLOW"); band(2.93, .30, .10, .08, "GLOW")
    spindle(2.3, 9.4, .42); barrel(lambda u: 2.15 - 1.35 * max(0, (u - 3.0) / 6.4) ** 1.3, 3.0, 9.1); gem((0, 0, 9.9), (0, 0, 1), .5, 1.5)
    for t in (0, pi):
        c, s = cos(t), sin(t); turn = lambda r, w, u: (r * c - w * s, r * s + w * c, u)
        up = lambda r: 2.3 * (.5 + .5 * cos(pi * max(0, min(1, (r - 2.4) / 6.0)))) + .10; half = lambda r: 1.7 + .75 * sin(pi * min(1, (r - 2.2) / 6.6)) - max(0, r - 7.4) * .75
        R = span(2.3, 8.7, 20)
        sheet(lambda u, v: turn(2.3 + 6.4 * v, half(2.3 + 6.4 * v) * (2 * u - 1), up(2.3 + 6.4 * v) + .16 * (2 * u - 1) ** 2), span(0, 1, 10), span(0, 1, 22), .22, "TRIM")
        for x in (-1, 1): beam([turn(r, x * half(r), up(r) + .16) for r in R], .42, .36, "FRAME", lambda p, k: (0, 0, 1), .04); beam([turn(r, x * (half(r) - .34), up(r) + .24) for r in R[1:-1]], .08, .10, "GLOW", lambda p, k: (0, 0, 1), .01)
        for r in (3.6, 4.8, 6.0, 7.2): # arrows up it
            for x in (-1, 1): beam([turn(r + .55, x * .95, up(r + .55) + .16), turn(r, 0, up(r) + .14)], .30, .08, "HULL", lambda p, k: (0, 0, 1), .01)
        for r in (3.2, 5.4): hull([turn(r + a, w, u) for a in (-.35, .35) for w in (-.9, .9) for u in (0, up(r) - .2)], "FRAME", .04)
    P = curve([(1.9, 0, 1.6), (3.6, 0, 2.5), (5.0, 0, 4.6), (5.6, 0, 7.4), (6.4, 0, 9.6), (7.6, 0, 11.4)], 40)
    for d in (58, 122, -58, -122): leaf(P, d, blade(2.15, .85, .8, .55))

def crocus():
    """Its petals come up out of the ground, round a yard you drive into. They're cover from far off; once inside, all of it's in reach."""
    foot(1.75, .7, 4, 0); mast(.6, 3.1, .85, .68); drum([(2.7, .7), (3.0, 1.35), (3.35, 1.4), (3.55, .7)], 10, "FRAME", .05); band(1.38, 3.2, .10, .08, "GLOW"); spindle(3.4, 11.0, .40)
    barrel(lambda u: .75 + 1.5 * max(0, sin(pi * min(1, (u - 2.6) / 9.6) ** .8)) ** .8, 4.0, 10.6); gem((0, 0, 11.5), (0, 0, 1), .5, 1.5)
    band(4.0, .05, .08, .5, "GLOW"); band(4.3, .05, .10, .12, "STEEL")
    P = curve([(6.0, 0, .1), (6.9, 0, 2.6), (7.1, 0, 5.4), (6.5, 0, 8.4), (5.7, 0, 10.8), (5.6, 0, 12.6)], 40); Q = [(p[0], 0, p[2] * .86) for p in P]
    for d in (0, 180, 90, -90):
        leaf(P if d in (0, 180) else Q, d, blade(3.0, 1.6, .85, .42), .07, plates=((.05, .24), (.28, .50), (.54, .76)))
        t = radians(d); chunk(t, [(5.3, 1.5, 0), (7.0, 1.7, 0), (6.9, 1.25, .8), (6.7, 1.0, 1.3), (5.6, 1.1, 1.1)], "HULL", .08); lamp(6.93, t, .5, 1.6, .10)
        beam([pol(1.6, t, .06), pol(5.4, t, .06)], .5, .12, "FRAME", lambda p, k: (0, 0, 1), .02); beam([pol(2.2, t, .13), pol(5.2, t, .13)], .12, .06, "GLOW", lambda p, k: (0, 0, 1), .01)

def fuchsia():
    """A flower both ways up: crystals underneath for whoever's on the ground, and on top for whoever's in the air."""
    foot(1.8, .7, 4, 0); mast(.6, 2.2, .85, .7); spindle(2.0, 6.6, .42); barrel(lambda u: 1.05 + 1.05 * ((u - 2.5) / 3.6) ** .8, 2.7, 6.1)
    drum([(6.4, .8), (6.8, 2.2), (7.3, 2.65), (7.8, 2.4), (8.2, 1.2)], 12, "FRAME", .06); band(2.62, 7.3, .14, .12, "GLOW"); spindle(8.0, 13.4, .38)
    barrel(lambda u: 1.95 - 1.2 * max(0, (u - 8.7) / 4.4) ** 1.2, 8.8, 12.9); gem((0, 0, 13.7), (0, 0, 1), .5, 1.5)
    D = curve([(2.2, 0, 7.4), (3.7, 0, 7.5), (5.2, 0, 6.2), (6.1, 0, 3.6), (6.5, 0, .2)], 36); U = curve([(2.2, 0, 7.3), (3.6, 0, 8.2), (4.5, 0, 10.2), (5.0, 0, 11.9), (5.9, 0, 13.4)], 36)
    for i in range(4):
        d = 45 + 90 * i; t = radians(d)
        E = D[::-1]; leaf(E, d, blade(1.75, .8, .85, .55), .22, False, ((.06, .30), (.36, .62), (.68, .92)), dip=0, wide=.9)
        chunk(t, [(5.9, .75, 0), (7.3, .85, 0), (7.0, .5, .9), (6.2, .5, 1.1)], "HULL", .07)
        leaf(U, d + 45, blade(2.0, .9, .8, .5), .12)
    band(3.6, .05, .08, .5, "GLOW")

# --- simple holders: smooth, and next to nothing over the crystals
def sleek(points, wide, thick, mat, face=None, closed=False, out=0.0, sharp=2.6, n=20):
    """A smooth bar with a rounded section. wide, thick: numbers, or functions of 0..1. face: which way its thickness goes. out: how far to shift it that way."""
    pts = [V(p) for p in points]; m = len(pts); loops = []; g = lambda x, k: x(k) if callable(x) else x; r = lambda x: abs(x) ** (2 / sharp) * (1 if x > 0 else -1)
    for i, p in enumerate(pts):
        a, b = (pts[(i - 1) % m], pts[(i + 1) % m]) if closed else (pts[max(i - 1, 0)], pts[min(i + 1, m - 1)])
        k = i / max(m - 1, 1); d = (b - a).normalized(); o = V(face(p, k)); o = (o - d * o.dot(d)).normalized(); w = d.cross(o); W, T = g(wide, k) / 2, g(thick, k) / 2
        loops.append([tuple(p + o * out + w * W * r(cos(j * tau / n)) + o * T * r(sin(j * tau / n))) for j in range(n)])
    return loft(loops, mat, 0, closed, True)
def turned(ps, mat, n=30): return drum([(p[2], p[0]) for p in curve([(r, 0, u) for r, u in ps], n)], 56, mat, 0, 0, True)
def cut(l, a, b): return l[round(a * (len(l) - 1)):round(b * (len(l) - 1)) + 1]
def base(r=2.6, neck=.75, top=2.0):
    """A smooth trumpet of a foot."""
    turned([(r + .25, 0), (r + .2, .22), (r - .05, .34)], "FRAME", 8); band(r - .02, .36, .08, .12, "GLOW"); turned([(r - .1, .3), (r * .72, .62), (neck * 1.35, top * .62), (neck, top)], "HULL"); band(r * .72 + .02, .63, .12, .07, "FRAME", tilt=.6)
def pin(u0, u1, r=.34): turned([(r, u0), (r, (u0 + u1) / 2), (r, u1)], "FRAME", 4)
def away(c): return lambda p, k: p - V(c)

def joints(points, ks, wide, thick, face, closed=False, mat="FRAME", long=.022):
    """Dark collars where a bar's lengths meet."""
    g = lambda x, k: x(k) if callable(x) else x
    for k in ks:
        q = cut(points, max(0, k - long / 2), min(1, k + long / 2)); w, t = g(wide, k) + .09, g(thick, k) + .09
        sleek(q, w, t, mat, face)
def cradle():
    """One crescent, with the ball sat in it."""
    c = (0, 0, 6.3); base(2.5, .8, 2.3); ball(c, 2.75, 2, skip=lambda w: w[2] < -.95); pin(1.8, 6)
    arc = [(0, 4.15 * cos(a), c[2] + 4.15 * sin(a)) for a in span(radians(-90 - 128), radians(-90 + 128), 72)]; full = lambda k: max(0, sin(pi * k)) ** .62
    sleek(arc, lambda k: .16 + 1.75 * full(k), lambda k: .12 + .95 * full(k), "HULL", away(c))
    joints(arc, (.17, .335, .665, .83), lambda k: .16 + 1.75 * full(k), lambda k: .12 + .95 * full(k), away(c)); turned([(.95, 1.75), (1.25, 1.95), (1.3, 2.3), (1.0, 2.6)], "FRAME", 10)
    sleek(cut(arc, .06, .94), lambda k: .10 + .95 * full(k), lambda k: .10 + .5 * full(k), "FRAME", away(c), out=-.30); sleek(cut(arc, .10, .90), .12, .10, "GLOW", away(c), out=-.60)
def hoop():
    """One ring stood on end, with the ball hung in the middle. The Halo's little brother."""
    c = (0, 0, 5.9); ball(c, 2.6, 2, skip=lambda w: abs(w[2]) > .96)
    ring = [(0, 4.5 * cos(a), c[2] + 4.5 * sin(a)) for a in span(-pi / 2, pi * 1.5, 120)[:-1]]
    sleek(ring, 1.35, .72, "HULL", away(c), True); sleek(ring, .8, .5, "FRAME", away(c), True, -.20); sleek(ring, .14, .10, "GLOW", away(c), True, -.47)
    joints(ring, (.125, .25, .375, .625, .75, .875), 1.35, .72, away(c), long=.03)
    for k in (.1875, .3125, .6875, .8125): joints(ring, (k,), 1.35, .72, away(c), mat="STEEL", long=.09)
    turned([(2.9, 0), (2.8, .25), (2.2, .55), (1.45, 1.05), (1.2, 1.5)], "FRAME"); band(2.62, .40, .08, .14, "GLOW")
    pin(1.5, 10.2, .26)
    for s in (-1, 1): turned([(.62, c[2] + s * 4.15), (.55, c[2] + s * 3.8), (.95, c[2] + s * 3.05), (.8, c[2] + s * 2.7)], "HULL", 12)
def prongs():
    """Held like the stone in a ring: four slim prongs."""
    c = (0, 0, 5.9); base(2.5, 1.0, 1.7); pin(1.5, 6); ball(c, 2.75, 2, skip=lambda w: w[2] < -.95)
    turned([(.9, 1.5), (1.3, 1.9), (1.25, 2.3), (.7, 2.5)], "FRAME", 14)
    for i in range(4):
        t = i * tau / 4; q = curve([pol(.7, t, 1.9), pol(2.0, t, 2.15), pol(3.35, t, 3.5), pol(3.75, t, 5.7), pol(3.2, t, 7.7), pol(2.35, t, 8.75)], 44)
        sleek(q, lambda k: .85 - .55 * k, lambda k: .62 - .36 * k, "HULL", away(c)); joints(q, (.20, .58), lambda k: .85 - .55 * k, lambda k: .62 - .36 * k, away(c), long=.05); sleek(cut(q, .25, .54), .10, .08, "GLOW", away(c), out=.24); sleek(cut(q, .63, .90), .08, .08, "GLOW", away(c), out=.15)
def ribbon():
    """Two ribbons wind up round a column."""
    base(2.5, .9, 1.9); pin(1.7, 10.2); barrel(lambda u: 1.35 + .75 * max(0, sin(pi * (u - 2.4) / 7.2)), 2.9, 9.1)
    turned([(.5, 9.75), (1.15, 9.9), (1.2, 10.25), (.6, 10.75), (.05, 10.95)], "HULL", 14); band(1.2, 10.08, .10, .10, "GLOW")
    for i in range(2):
        r = lambda k: 1.0 + 2.25 * max(0, sin(pi * k)) ** .55; q = [pol(r(k), i * pi + k * tau * .80, 1.75 + 8.4 * k) for k in span(0, 1, 90)]; face = lambda p, k: (p.x, p.y, 0)
        full = lambda k: max(0, sin(pi * k)) ** .5
        sleek(q, lambda k: .4 + .75 * full(k), lambda k: .24 + .14 * full(k), "HULL", face); sleek(cut(q, .06, .94), .12, .08, "GLOW", face, out=.19); joints(q, (.12, .37, .63, .88), lambda k: .4 + .75 * full(k), lambda k: .24 + .14 * full(k), face, long=.03)
def goblet():
    """A dish on a stem, heaped with crystals. Nothing over them at all."""
    turned([(2.75, 0), (2.7, .22), (2.45, .34)], "FRAME", 8); band(2.48, .36, .08, .12, "GLOW")
    turned([(2.4, .3), (1.6, .62), (.85, 1.35), (.78, 2.0), (1.5, 2.5), (2.9, 3.1), (3.75, 4.1), (3.7, 4.25), (3.4, 4.2), (2.3, 3.45), (.5, 3.2)], "HULL", 60); band(2.52, 2.86, .16, .10, "FRAME", tilt=-.9); band(1.62, .63, .12, .07, "FRAME", tilt=.6); band(3.56, 4.25, .10, .16, "GLOW")
    pin(3.2, 7.5); ball((0, 0, 5.75), 2.85, 2, skip=lambda w: w[2] < -.72)
def bobbin():
    """A column between two smooth ends."""
    turned([(3.0, 0), (2.95, .22), (2.7, .34)], "FRAME", 8); band(2.72, .36, .08, .12, "GLOW")
    turned([(2.65, .3), (1.9, .6), (1.2, 1.3), (1.15, 1.9), (1.75, 2.35), (1.7, 2.55), (.6, 2.6)], "HULL", 40); band(1.77, 2.42, .10, .08, "GLOW")
    pin(2.5, 9.9); barrel(lambda u: 1.55 + .85 * max(0, sin(pi * (u - 2.5) / 7.2)), 3.2, 9.0)
    turned([(.6, 9.6), (1.7, 9.65), (1.75, 9.85), (1.55, 10.2), (1.0, 10.6), (.85, 11.0)], "HULL", 30); turned([(.86, 10.95), (.95, 11.1), (.85, 11.3), (.05, 11.38)], "FRAME", 12); band(.9, 11.2, .08, .1, "GLOW"); band(1.93, .63, .12, .07, "FRAME", tilt=.6); band(1.77, 9.78, .10, .08, "GLOW")

# --- the same idea at full size: some 17 m across, round a bundle that's 5.6. Robots drive under and through them. Sideways is across the bridge
def bundle(h, R=2.3, foot_=1.7, low=0.0):
    """The ball of crystals on its own stalk."""
    turned([(foot_ + .25, low), (foot_ + .2, low + .2), (foot_ - .1, low + .32)], "FRAME", 8); band(foot_ - .05, low + .34, .08, .12, "GLOW")
    turned([(foot_ - .15, low + .28), (foot_ * .6, low + .75), (.5, low + 1.8), (.42, h - R - .75), (.95, h - R - .25), (.9, h - R + .1)], "HULL", 40); band(.60, low + 1.45, .16, .12, "FRAME")
    pin(h - R, h, .3); ball((0, 0, h), R, 3, skip=lambda w: w[2] < -.95)
def bar(q, wide, thick, face, ks=(), glow=(.05, .95), long=.02, side=-1):
    """A white bar with dark collars and one line of light along it."""
    g = lambda x, k: x(k) if callable(x) else x
    sleek(q, wide, thick, "HULL", face); joints(q, ks, wide, thick, face, long=long)
    a, b = glow; T = [V(p) + (V(face(V(p), a + (b - a) * i / max(1, len(cut(q, a, b)) - 1))).normalized() * side * g(thick, a + (b - a) * i / max(1, len(cut(q, a, b)) - 1)) * .5) for i, p in enumerate(cut(q, a, b))]
    sleek([tuple(p) for p in T], .22, .14, "GLOW", face)
def horns():
    """Two huge horns, up out of the road's edges, with the bundle between them."""
    c = (0, 0, 5.2); bundle(6.0)
    for s in (-1, 1):
        arc = [(0, s * 9.2 * cos(a), c[2] + 9.2 * sin(a)) for a in span(radians(-38), radians(66), 60)]
        bar(arc, lambda k: .2 + 2.5 * (1 - k) ** .7, lambda k: .18 + 1.5 * (1 - k) ** .7, away(c), (.30, .62), (.12, .93), .03)
    for s in (-1, 1): hull([(f, s * y, u) for f in (-1.7, 1.7) for y, u in ((6.9, 0), (9.9, 0))] + [(f, s * y, u) for f in (-1.35, 1.35) for y, u in ((7.2, .5), (9.6, 1.5))], "FRAME", .15)
def ring():
    """One huge ring across the bridge. You drive through it, either side of the bundle."""
    R = 9.4; c = (0, 0, 6.0); q = [(0, R * cos(a), c[2] + R * sin(a)) for a in span(-pi / 2, pi * 1.5, 160)[:-1]]
    sleek(q, 2.3, 1.4, "HULL", away(c), True); joints(q, (.125, .375, .625, .875), 2.3, 1.4, away(c), long=.015)
    for k in (.25, .75): joints(q, (k,), 2.3, 1.4, away(c), mat="STEEL", long=.13)
    sleek(q, .22, .14, "GLOW", away(c), True, -.73); bundle(c[2])
    turned([(.7, 14.9), (.85, 14.4), (.42, 12.4), (.42, 10.3), (.95, 9.0), (.9, 8.5)], "HULL", 40); band(.46, 11.4, .3, .12, "FRAME")
    for s in (-1, 1): hull([(f, s * y, u) for f in (-1.7, 1.7) for y, u in ((6.9, 0), (9.9, 0))] + [(f, s * y, u) for f in (-1.35, 1.35) for y, u in ((7.2, .5), (9.6, 1.5))], "FRAME", .15)
def arches():
    """Two arches that cross over the bundle. You drive in under them."""
    bundle(6.0); m = (0, 0, 2.0)
    for i in range(2):
        t = (radians(62), radians(118))[i]; q = [pol(8.6 * cos(a), t, .1 + 11.6 * max(0, sin(a)) ** .86) for a in span(0, pi, 100)]; thin = lambda k: abs(2 * k - 1) ** 1.3
        bar(q, lambda k: 1.0 + .95 * thin(k), lambda k: .75 + .65 * thin(k), away(m), (.13, .33, .67, .87), (.04, .96), .02, -1)
        turned_at(t, 8.6); turned_at(t + pi, 8.6)
    turned([(.1, 12.35), (1.0, 12.3), (1.5, 11.95), (1.55, 11.5), (1.0, 11.1), (.1, 11.05)], "FRAME", 24); band(1.57, 11.7, .12, .08, "GLOW")
def turned_at(t, r):
    x, y, _ = pol(r, t, 0); post(x, y, [(0, 1.35), (.3, 1.25), (.75, .95), (1.0, .85)], 32, "FRAME", 0, 0, True)
def swirl():
    """Two long ribbons that sweep right out and back in overhead."""
    bundle(6.0)
    turned([(.1, 12.9), (.8, 12.75), (1.05, 12.35), (.7, 12.0), (.1, 11.9)], "FRAME", 20)
    for i in range(2):
        full = lambda k: max(0, sin(pi * k)); r = lambda k: .5 + 8.0 * full(k) ** .8; q = [pol(r(k), pi / 2 + i * pi + (k - .42) * tau * .62, 3.0 + 9.4 * k) for k in span(0, 1, 110)]
        bar(q, lambda k: .6 + 1.25 * full(k), lambda k: .35 + .45 * full(k), lambda p, k: (p.x, p.y, 0), (.14, .38, .62, .86), (.06, .94), .02, 1)
def corona():
    """A great ring lying flat overhead, on three curved arms. The old mushroom's size, with nothing in the way."""
    bundle(5.9, foot_=2.2); H = 10.6; R = 8.4; q = [pol(R, a, H) for a in span(0, tau, 150)[:-1]]; face = lambda p, k: (p.x, p.y, 0)
    sleek(q, .85, 1.9, "HULL", face, True); sleek(q, .22, .14, "GLOW", face, True, -.98); joints(q, [(i + .5) / 4 for i in range(4)], .85, 1.9, face, long=.03)
    for i in range(2):
        t = pi / 2 + i * pi; a = curve([pol(7.5, t, -.2), pol(8.7, t, 2.4), pol(9.2, t, 5.2), pol(8.95, t, 8.0), pol(8.45, t, 10.5)], 50); bar(a, lambda k: 2.4 - 1.3 * k, lambda k: 1.3 - .6 * k, away((0, 0, 9)), (.3, .72), (.1, .9), .03, -1)
    for s in (-1, 1): hull([(f, s * y, u) for f in (-1.7, 1.7) for y, u in ((6.9, 0), (9.9, 0))] + [(f, s * y, u) for f in (-1.35, 1.35) for y, u in ((7.2, .5), (9.6, 1.5))], "FRAME", .15)
def trumpet():
    """One smooth stem that opens out wide at the top. The only one with cover from above."""
    turned([(3.2, 0), (3.1, .3), (2.8, .45)], "FRAME", 8); band(2.85, .46, .08, .14, "GLOW"); turned([(2.75, .4), (1.7, .8), (1.0, 1.7), (.95, 2.3), (1.5, 2.75), (1.45, 2.95), (.5, 3.0)], "HULL", 40)
    pin(2.8, 9.2, .4); barrel(lambda u: 1.35 + 1.0 * max(0, sin(pi * (u - 2.9) / 6.4)), 3.6, 8.3)
    turned([(.5, 8.9), (1.3, 8.95), (1.35, 9.2), (1.15, 9.8), (1.7, 10.9), (3.6, 11.9), (6.4, 12.5), (8.6, 13.1), (8.7, 13.3), (8.5, 13.4), (6.3, 12.9), (3.4, 12.4), (1.2, 11.9), (.1, 11.8)], "HULL", 90)
    band(8.62, 13.05, .12, .14, "GLOW"); band(1.24, 9.75, .3, .12, "FRAME"); band(5.1, 12.18, .22, .16, "FRAME", tilt=-3); band(1.34, 9.08, .10, .10, "GLOW")

# --- the trumpet, opened to the sky
def stem():
    turned([(3.2, 0), (3.1, .3), (2.8, .45)], "FRAME", 8); band(2.85, .46, .08, .14, "GLOW"); turned([(2.75, .4), (1.7, .8), (1.0, 1.7), (.95, 2.3), (1.5, 2.75), (1.45, 2.95), (.5, 3.0)], "HULL", 40); band(1.05, 1.7, .22, .1, "FRAME")
UP = lambda p, k: (0, 0, 1)
def funnel():
    """The bell of a trumpet, open at the top. The crystals run up through its neck, so fliers can dive in after them."""
    stem(); pin(2.8, 11.2, .4); barrel(lambda u: 2.15 - .55 * max(0, (u - 8.0) / 3.6) if u > 8 else 1.45 + .7 * sin(pi / 2 * min(1, (u - 3.4) / 2.6)), 3.6, 11.2); gem((0, 0, 11.9), (0, 0, 1), .5, 1.3)
    P = curve([(3.15, 0, 8.7), (3.25, 0, 9.5), (4.0, 0, 10.7), (5.6, 0, 11.8), (7.4, 0, 12.5), (8.9, 0, 12.8)], 40); n = len(P) - 1
    sheet(lambda u, v: pol(P[round(v * n)][0], u * tau, P[round(v * n)][2]), span(0, 1, 96), span(0, 1, n), .30, "HULL")
    band(8.9, 12.8, .34, .34, "FRAME"); band(9.17, 12.8, .12, .06, "GLOW"); band(3.15, 8.65, .50, .44, "FRAME"); band(3.40, 8.65, .12, .06, "GLOW")
    for k in (.42, .72): p = P[round(k * n)]; band(p[0], p[2], .16, .40, "FRAME", tilt=0)
    for i in range(4):
        t = pi / 4 + i * pi / 2; sleek(curve([pol(1.2, t, 2.5), pol(2.6, t, 2.9), pol(3.45, t, 4.6), pol(3.35, t, 8.6)], 30), lambda k: .75 - .2 * k, .36, "HULL", away((0, 0, 6))); sleek(curve([pol(3.05, t, 3.35), pol(3.63, t, 4.7), pol(3.56, t, 8.2)], 20), .1, .08, "GLOW", away((0, 0, 6)))
def neck(top):
    """The narrow bit over the crystals, that opens out."""
    turned([(.5, top), (1.3, top + .05), (1.35, top + .3), (1.1, top + .9), (1.25, top + 1.6), (1.0, top + 2.1), (.1, top + 2.2)], "HULL", 40); band(1.34, top + .18, .10, .10, "GLOW"); band(1.18, top + .85, .28, .12, "FRAME")
def twist():
    """The top's in two halves, each of them climbing as it goes round, so there's a tall gap where one ends and the other begins."""
    stem(); pin(2.8, 11.6, .4); barrel(lambda u: 1.35 + .95 * max(0, sin(pi * min(.86, (u - 2.9) / 9.6))), 3.6, 10.8); gem((0, 0, 11.7), (0, 0, 1), .5, 1.4)
    U, W = span(0, 1, 60), span(0, 1, 14)
    for i in range(2):
        t0 = i * pi + radians(6)
        def f(u, v, t0=t0):
            e = 1 - .16 * (abs(2 * u - 1) ** 5); w = v * e; return pol(3.6 + 5.4 * w, t0 + u * pi * 1.02, 8.7 + 2.0 * w ** .9 + 3.7 * u ** 1.3 * (.25 + .75 * w))
        sheet(f, U, W, .36, "HULL"); edge = [f(u, 1) for u in U] + [f(1, v) for v in W[-2::-1]] + [f(u, 0) for u in U[-2::-1]] + [f(0, v) for v in W[1:-1]]
        sleek(edge, .42, .44, "FRAME", UP, True); sleek([tuple(V(f(u, 1)) + V((V(f(u, 1)).x, V(f(u, 1)).y, 0)).normalized() * .2) for u in U], .14, .10, "GLOW", UP); sleek([f(u, .5) for u in U], .16, .44, "FRAME", UP)
        for u in (.16, .80):
            q0 = f(u, 0); t = t0 + u * pi * 1.02; q = curve([pol(1.2, t, 2.5), pol(2.8, t, 2.9), pol(3.65, t, 4.9), pol(3.7, t, q0[2])], 34); sleek(q, lambda k: .8 - .2 * k, .38, "HULL", away((0, 0, 6.5))); sleek([tuple(V(p) + V(pol(.2, t, 0))) for p in cut(q, .35, .92)], .1, .08, "GLOW", away((0, 0, 6.5)))
def saddle():
    """The top's a smooth wave with a big hole in it, and the crystals come up through the hole."""
    stem(); pin(2.8, 11.6, .4); barrel(lambda u: 1.35 + .95 * max(0, sin(pi * min(.86, (u - 2.9) / 9.6))) , 3.6, 10.8); gem((0, 0, 11.7), (0, 0, 1), .5, 1.4)
    f = lambda u, v: (lambda r, a: pol(r, a, 9.0 + 2.1 * ((r - 3.7) / 5.2) ** 1.0 + 1.9 * ((r - 1.5) / 7.4) ** 1.6 * cos(2 * a)))(3.7 + 5.2 * v, u * tau)
    sheet(f, span(0, 1, 120), span(0, 1, 16), .36, "HULL")
    for v, w, m in ((1, .42, "FRAME"), (0, .46, "FRAME"), (.55, .16, "FRAME")): sleek([f(u, v) for u in span(0, 1, 150)[:-1]], w, w if v != .55 else .44, m, UP, True)
    sleek([tuple(V(f(u, 1)) + V(pol(.2, u * tau, 0))) for u in span(0, 1, 150)[:-1]], .14, .10, "GLOW", UP, True)
    for i in range(4):
        t = pi / 4 + i * pi / 2; h = f(t / tau, 0)[2]; q = curve([pol(1.2, t, 2.5), pol(2.8, t, 2.9), pol(3.7, t, 4.9), pol(3.8, t, h)], 34); sleek(q, lambda k: .8 - .2 * k, .38, "HULL", away((0, 0, 6.5))); sleek([tuple(V(p) + V(pol(.2, t, 0))) for p in cut(q, .35, .92)], .1, .08, "GLOW", away((0, 0, 6.5)))
def ripple():
    """The trumpet's outline drawn in three floating rings. You see the sky through all of it."""
    stem(); pin(2.8, 9.2, .4); barrel(lambda u: 1.35 + 1.05 * max(0, sin(pi * (u - 2.9) / 6.4)), 3.6, 8.3); neck(8.9)
    prof = lambda r: 10.0 + 3.0 * (1 - (1 - (r - 1.0) / 8.0) ** 1.8)
    for r, w in ((3.3, .75), (5.9, 1.0), (8.6, 1.3)):
        q = [pol(r, a, prof(r)) for a in span(0, tau, 140)[:-1]]; sleek(q, w, .42, "HULL", UP, True); band(r + w / 2 + .0, prof(r), .10, .10, "GLOW"); joints(q, [(i + .5) / 4 for i in range(4)], w, .42, UP, long=.02)
    for i in range(4):
        t = i * pi / 2 + pi / 4; sleek([pol(r, t, prof(r) - .18) for r in span(.9, 8.7, 24)], lambda k: .7 - .35 * k, lambda k: .6 - .25 * k, "FRAME", UP)

# --- a tower and a reactor out of the same parts: ball, foot, two arms, and rings cut in two whose halves climb. The tower has one ring, the reactor two
def tilt(C, lean):
    """From a ring's own place to the tower's. It leans about the line through its arms, which is sideways."""
    c, s = cos(lean), sin(lean); return lambda p: (p[0] * c + p[2] * s + C[0], p[1] + C[1], -p[0] * s + p[2] * c + C[2])
def half_ring(C, r0, r1, climb, cone=0.0, lean=0.0, thick=.5, k=1.0):
    """Both halves. r0 to r1: how wide a band it is. climb: how much higher each half ends than it starts. cone: how much higher its outside is. k: the size of its trimmings."""
    T = tilt(C, lean); U, W = span(0, 1, 70), span(0, 1, 12); up = V(T((0, 0, 1))) - V(C); face = lambda p, q: up; wide = r1 - r0
    for i in range(2):
        t0 = i * pi
        def f(u, v, dz=0.0):
            end = abs(2 * u - 1) ** 7; w = .5 + (v - .5) * (1 - .45 * end); r = r0 + wide * w; return T(pol(r, t0 + u * pi * 1.03, cone * (w - .5) + climb * (u - .5) * (.5 + .5 * w) + dz))
        sheet(f, U, W, thick, "HULL"); edge = [f(u, 1) for u in U] + [f(1, v) for v in W[-2::-1]] + [f(u, 0) for u in U[-2::-1]] + [f(0, v) for v in W[1:-1]]
        sleek(edge, .40 * k, thick + .10 * k, "FRAME", face, True)
        out = lambda u, v, d: tuple(V(f(u, v)) + (V(f(u, 1)) - V(f(u, 0))).normalized() * d)
        sleek([out(u, 1, .22 * k) for u in U[2:-2]], .16 * k, .13 * k, "GLOW", face); sleek([out(u, 0, -.22 * k) for u in U[2:-2]], .16 * k, .13 * k, "GLOW", face)
        for u in (.2, .8): sleek([f(u, v) for v in W], .5 * k, thick + .10 * k, "FRAME", face)
        if wide > 3.5 * k: sleek([f(u, .5) for u in U[2:-2]], .14 * k, thick + .06 * k, "FRAME", face)
def arms(r, h, u0, k=1.0, low=0.0):
    """Two of them, from the foot out to the middle of each half."""
    for t in (pi / 2, -pi / 2):
        q = curve([pol(1.0 * k, t, u0), pol(r * .48, t, u0 + .35 * k + low), pol(r * .86, t, u0 + (h - u0) * .42), pol(r, t, h)], 50); m = away((0, 0, h + 2 * k))
        sleek(q, lambda x: (1.5 - .5 * x) * k, lambda x: (.8 - .2 * x) * k, "HULL", m); joints(q, (.34, .72), lambda x: (1.5 - .5 * x) * k, lambda x: (.8 - .2 * x) * k, m, long=.03)
        sleek([tuple(V(p) + (V(p) - V((0, 0, h + 2 * k))).normalized() * (.42 - .1 * j / len(q)) * k) for j, p in enumerate(q)][4:-4], .16 * k, .12 * k, "GLOW", m)
        for a, b, c, m2 in ((-.42, .42, .58, "FRAME"), (-.52, .52, .34, "GLOW")): hull([((c * k) * cos(j * tau / 16), (r + x * k) * sin(t), h + c * k * sin(j * tau / 16)) for x in (a, b) for j in range(16)], m2, .04)
def foot2(k=1.0):
    K = lambda ps: [(r * k, u * k) for r, u in ps]
    turned(K([(3.2, 0), (3.1, .3), (2.8, .45)]), "FRAME", 8); band(2.85 * k, .46 * k, .08 * k, .14 * k, "GLOW"); turned(K([(2.75, .4), (1.7, .8), (1.0, 1.7), (.95, 2.3), (1.5, 2.8), (1.45, 3.0), (.5, 3.05)]), "HULL", 40); band(1.05 * k, 1.7 * k, .22 * k, .1 * k, "FRAME"); band(1.52 * k, 2.86 * k, .12 * k, .08 * k, "GLOW")
def tower(r0, r1, climb, cone, h, thick):
    foot2(); pin(2.8, 6.4, .4); ball((0, 0, 6.1), 2.7, 2, skip=lambda w: w[2] < -.95); half_ring((0, 0, h), r0, r1, climb, cone, 0, thick); arms((r0 + r1) / 2, h - .1, 2.7, 1.0, .75)
def reactor(r0, r1, climb, cone, thick, a, b, lean1, lean2):
    """a, b: the inner ring's band."""
    k = 1.7; C = (0, 0, 13.6); foot2(k); pin(4.8, 13, .6); turned([(2.3, 4.9), (1.5, 5.6), (1.15, 6.6), (1.3, 7.6), (2.1, 8.5), (2.0, 9.0)], "HULL", 30); band(1.2, 6.7, .3, .16, "FRAME"); ball(C, 5.0, 2, 1.36, lambda w: w[2] < -.95, 1.2, .71); m = (r0 + r1) / 2
    half_ring(C, r0, r1, climb, cone, lean1, thick, 1.4); half_ring(C, a, b, climb * .6, cone * .4, lean2, thick * .8, 1.1); arms(m, C[2], 4.6, 1.55)
    for s in (-1, 1): sleek([(0, s * 5.2, C[2]), (0, s * (r0 + .3), C[2] - cone * .45)], .55, .55, "STEEL", UP)
    turned([(.05, 18.0), (1.6, 18.05), (1.7, 18.5), (1.1, 19.0), (.3, 19.3)], "HULL", 24); band(1.66, 18.3, .16, .1, "GLOW"); drum([(19.2, .2), (42, .12)], 12, "GLOW", 0)
def t1(): tower(7.9, 9.3, 3.4, 0, 9.3, .8)
def t2(): tower(6.0, 9.4, 3.6, 1.3, 9.3, .45)
def t3(): tower(3.7, 9.2, 3.8, 2.4, 10.0, .36)
def h1(): reactor(10.2, 12.2, 3.2, 0, 1.1, 7.6, 9.1, radians(24), radians(-62))
def h2(): reactor(8.9, 13.0, 3.8, 1.2, .6, 6.7, 8.5, radians(20), radians(-64))
def h3(): reactor(7.6, 13.6, 4.6, 2.2, .5, 6.3, 7.3, radians(14), radians(-68))
def pair(n):
    had = set(bpy.context.scene.objects); side = V((-.629, .777, 0))
    for make, d, guests in ((globals()["t" + n], -14.5, ((5.0, -4.4, 185),)), (globals()["h" + n], 13.0, ((13, 6.0, 205),))):
        make()
        for f, s, a in guests: robot(f, s, radians(a))
        bpy.context.view_layer.update(); new = [o for o in bpy.context.scene.objects if o not in had]; had |= set(new); m = Matrix.Translation(at(tuple(side * d)))
        for o in new: o.matrix_world = m @ (Matrix.LocRotScale(o.location, o.rotation_quaternion, o.scale) if o.rotation_mode == "QUATERNION" else o.matrix_world)
def pair1(): pair("1")
def pair2(): pair("2")
def pair3(): pair("3")

def gibbet():
    """The yard's own: a crane's arm bent over, with the crystals hanging in a bunch under a glass hood."""
    b = -5.2
    for s in (-1, 1): hull([(b + x, s * y, u) for x, y, u in ((-2.6, .5, 0), (3.4, .6, 0), (-2.6, 2.3, 0), (3.2, 2.7, 0), (-2.0, .5, 1.1), (1.6, .5, 1.3), (-2.0, 1.7, .9), (1.4, 1.9, .9))], "FRAME", .07)
    hull([(b + x, s * y, u) for s in (-1, 1) for x, y, u in ((-1.7, 1.2, .6), (1.4, 1.2, .6), (-1.3, .95, 2.6), (.9, .95, 2.6))], "HULL", .1)
    for s in (-1, 1): box(b - .2, s * 1.12, 1.6, (1.4, .12, .16), "GLOW")
    path = curve([(b, 0, 2.2), (b - .9, 0, 5.4), (b - .4, 0, 9.4), (b + 1.9, 0, 12.9), (-.9, 0, 14.4), (1.6, 0, 14.0)], 50); m = len(path); mid = V((-.2, 0, 7.5)); face = lambda p, k: p - mid
    beam(path, lambda k: 1.35 - .5 * k, lambda k: 1.5 - .8 * k, "FRAME", face, .07)
    for a, c in ((.10, .30), (.34, .55), (.59, .80)):
        seg = [tuple(V(p) + (V(p) - mid).normalized() * (.62 - .22 * a)) for p in path[round(a * m):round(c * m)]]; beam(seg, lambda k: 1.75 - .5 * a, .5, "HULL", face, .09, chamfer=.38)
        beam([tuple(V(p) + (V(p) - mid).normalized() * .28) for p in seg[2:-2]], .18, .08, "GLOW", face, .02)
    for s in (-1, 1): tube([tuple(V(p) + V((0, s * (.72 - .012 * i), 0)) - (V(p) - mid).normalized() * .35) for i, p in enumerate(path[4:-4])], .10, "RUBBER")
    # a ram inside the bend
    tube([(b + .9, 0, 2.4), (b + 1.35, 0, 6.6)], .26, "STEEL", 12); tube([(b + 1.35, 0, 6.6), (b + 2.0, 0, 11.4)], .16, "BRONZE", 12)
    # the hood
    c = 14.0
    drum([(13.3, .5), (13.4, 1.0), (14.1, 1.05), (14.5, .6)], 12, "FRAME", .05)
    prof = lambda r: 13.6 - 2.5 * (r / 6.2) ** 2.0
    for i in range(8):
        t0 = i * tau / 8 + pi / 8
        if i % 2 == 0 or True: beam([pol(r, t0, prof(r) + .05) for r in span(.8, 6.2, 12)], lambda k: .8 - .3 * k, .40, "FRAME" if i % 2 else "HULL", lambda p, k: (0, 0, 1), .04)
        if i not in (0, 1, 6, 7) or i % 2 == 0: pass
        pane(lambda u, v, t0=t0: pol(1.2 + 4.95 * v, t0 + .04 + (tau / 8 - .08) * u, prof(1.2 + 4.95 * v)), 8, 9)
    band(6.2, prof(6.2), .40, .34, "FRAME"); band(6.4, prof(6.2), .10, .06, "GLOW"); None
    spindle(6.2, 13.4, .34)
    barrel(lambda u: 2.25 * max(.1, sin(pi * min(1, ((u - 5.3) / 6.4)) ** .72)) ** .75 + .35, 6.2, 10.9); gem((0, 0, 5.45), (0, 0, -1), .5, 1.5)
    for i in range(3): t = i * tau / 3 + pi / 3; tube([pol(.95, t, 13.4), pol(1.15, t, 12.0), pol(.4, t, 11.5)], .09, "STEEL")
    drum([(11.2, .4), (11.4, 1.35), (11.7, 1.35), (11.9, .5)], 10, "HULL", .05)
    # where it stands: a landing mark under the bunch
    drum([(0, 2.6), (.16, 2.5)], 24, "FRAME", .03); band(2.1, .18, .06, .16, "GLOW")

# ================= reactors =================
def podium(r, gates=4, turn=pi / 4):
    drum([(0, r + .9), (.5, r + .1), (.75, r - .1), (.75, r - .5)], 48, "FRAME", .05, 0, True); drum([(.5, r - .4), (.62, r - .6), (.62, 1)], 48, "TRIM", 0, 0)
    band(r - .28, .80, .10, .22, "GLOW", n=96); band(r * .55, .66, .10, .16, "GLOW", n=72)
    for i in range(gates * 3):
        t = turn + i * tau / (gates * 3)
        beam([pol(r * .58, t, .70), pol(r - .55, t, .70)], .16, .12, "STEEL", lambda p, k: (0, 0, 1), .02)
        if i % 3 == 0: chunk(t, [(r - .7, 1.5, .85), (r + .2, 1.5, .85), (r + 2.4, 1.7, 0), (r - .7, 1.7, 0)], "HULL", .06); lamp(r + .25, t, .84, 2.2, .06, .10)
def crown():
    """Four great blades lean in over it, with the beam between them. The crystals are in one drum, on four racks."""
    podium(8.6, 4, 0)
    drum([(.6, 3.2), (1.5, 2.7), (2.4, 2.0), (3.0, 1.9)], 16, "FRAME", .06); band(2.45, 2.0, .16, .12, "GLOW", tilt=.0); spindle(2.9, 11.4, 1.35, 12)
    for i in range(4):
        t = i * tau / 4 + pi / 4; chunk(t, [(1.3, .28, 3.0), (1.75, .28, 3.0), (1.75, .28, 11.2), (1.3, .28, 11.2)], "STEEL", .03)
        blade = curve([pol(6.9, t, .5), pol(7.2, t, 4.0), pol(6.4, t, 9.0), pol(4.2, t, 13.6), pol(2.7, t, 18.6)], 30)
        beam(blade, lambda k: 2.3 - 1.7 * k ** 1.4, lambda k: 1.9 - 1.25 * k, "FRAME", None, .08)
        n = len(blade)
        for a, b, x in ((.03, .34, .85), (.38, .66, .72), (.70, .93, .5)):
            beam([tuple(V(p) + V(pol(x, t, .1))) for p in blade[round(a * n):round(b * n)]], lambda k: 2.7 - 1.9 * a - .5 * k, .62, "HULL", None, .1, chamfer=.38)
        beam([tuple(V(p) + V(pol(-.93 + .52 * i2 / n, t, 0))) for i2, p in enumerate(blade[3:-2])], .24, .12, "GLOW", None, .03)
        for s in (-1, 1): chunk(t + s * .0, [(7.4, 1.6, .6), (8.6, 1.5, .6), (7.4, 1.4, 2.6), (8.0, 1.3, 1.9)], "HULL", .08)
        g = lambda u, v, t=t: pol(6.7 - 1.0 * v, t + .30 + (tau / 4 - .60) * u, 11.0 + .9 * v + .0)
    barrel(lambda u: 3.5, 3.9, 10.6, 2)
    drum([(11.3, 1.2), (11.5, 2.4), (12.0, 2.4), (12.6, 1.1), (12.6, .6)], 16, "FRAME", .06); band(2.42, 11.75, .16, .1, "GLOW")
    # glass collar
    for i in range(4):
        t = i * tau / 4 + pi / 4; g = lambda u, v, t=t: pol(6.2 - 2.1 * v, t + .22 + (tau / 4 - .44) * u, 10.3 + 3.4 * v)
        pane(g, 14, 6)
        for v in (0, 1): beam([g(u, v) for u in span(0, 1, 14)], .28, .28, "FRAME", None, .03)
    drum([(12.6, .22), (24, .16)], 12, "BEAM" if "BEAM" in mats else "GLOW", 0)
def halo():
    """A ball of crystals hung in the middle of two tilted rings, like a gyroscope."""
    podium(8.6, 3, pi / 6); C = 9.4
    drum([(.6, 3.0), (1.6, 2.6), (3.0, 1.3), (5.2, 1.0)], 12, "FRAME", .06); band(2.0, 2.35, .16, .12, "GLOW"); spindle(5.0, C + 4.6, .8, 10)
    ball((0, 0, C), 3.9, 2, skip=lambda w: abs(w[2]) > .975)
    drum([(C + 4.3, .7), (C + 4.6, 1.5), (C + 5.0, 1.4), (C + 5.4, .6)], 12, "HULL", .06); drum([(C - 5.0, 1.0), (C - 4.7, 1.7), (C - 4.4, 1.5), (C - 4.2, .8)], 12, "HULL", .06)
    def hoop(R, lean, turn, w, th, plates, off):
        def P(a, r=R):
            p = V((r * cos(a), r * sin(a), 0)); p = V((p.x, p.y * cos(lean), p.y * sin(lean))); return tuple(V((p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn), p.z + C)))
        face = lambda p, k: p - V((0, 0, C)); beam([P(a) for a in span(0, tau, 96)[:-1]], w, th, "FRAME", face, .06, True)
        beam([P(a, R - th / 2 - .02) for a in span(0, tau, 96)[:-1]], w * .28, .1, "GLOW", face, .02, True)
        for i in range(plates):
            a0 = off + i * tau / plates; beam([P(a, R + th / 2) for a in span(a0 + .10, a0 + tau / plates - .10, 12)], w * 1.25, .42, "HULL", face, .09, chamfer=.38)
        return P
    P = hoop(6.9, radians(28), radians(20), 1.15, .75, 6, .1); Q = hoop(5.5, radians(74), radians(-28), .8, .55, 5, .3)
    for a in (0, pi): # where the small ring turns in the big one, and glass between
        pass
    for t in (radians(20), radians(200)): # on the line the big ring tilts about
        leg = curve([pol(7.6, t, .5), pol(9.7, t, 3.6), pol(10.0, t, 7.0), pol(8.7, t, C)], 22)
        beam(leg, lambda k: 2.0 - .9 * k, lambda k: 1.5 - .6 * k, "FRAME", None, .07); beam([tuple(V(p) + V(pol(.75, t, 0))) for p in leg[1:16]], lambda k: 2.7 - 1.0 * k, .5, "HULL", None, .09, chamfer=.38); beam([tuple(V(p) + V(pol(1.02, t, 0))) for p in leg[4:14]], .2, .1, "GLOW", None, .02)
        c, sn = cos(t), sin(t)
        for ra, rb, q, m in ((7.0, 9.3, .85, "STEEL"), (8.2, 9.6, 1.25, "HULL"), (9.55, 9.72, .7, "GLOW")): hull([(x * c - q * sin(k * tau / 12) * sn, x * sn + q * sin(k * tau / 12) * c, C + q * cos(k * tau / 12)) for x in (ra, rb) for k in range(12)], m, .06)
    drum([(C + 5.2, .2), (24, .15)], 12, "GLOW", 0)
def stack():
    """A fusion bottle stood on end: thick coils with a belt of crystals in each gap. Three belts, so you can see how far through it is."""
    podium(8.6, 4, pi / 4); spindle(.6, 17.0, 1.5, 12)
    drum([(.6, 4.6), (1.3, 4.3), (2.0, 3.4), (2.4, 3.2)], 16, "FRAME", .06)
    levels = [2.9, 7.0, 11.1, 15.2]
    for j, u in enumerate(levels):
        R = 3.9 - .25 * j
        lathe([(u + .85 * sin(a), R + .85 * cos(a)) for a in span(0, tau, 10)[:-1]], 48, "BRONZE", True, 0, 0, True, lambda a, x, y: (x, y, a))
        for i in range(8):
            t = i * tau / 8 + pi / 8; beam([pol(R + 1.02 * cos(a), t, u + 1.02 * sin(a)) for a in span(-2.2, 2.2, 12)], .85 if i % 2 else .6, .32, "HULL" if i % 2 else "FRAME", (lambda R, u, t: lambda p, k: p - V(pol(R, t, u)))(R, u, t), .05)
        band(R + .92, u, .16, .10, "GLOW")
        drum([(u - .5, 1.6), (u - .5, R - .5), (u + .5, R - .5), (u + .5, 1.6)], 16, "TRIM", .03)
    for j in range(3): barrel(lambda u: 3.15 - .2 * j, levels[j] + 1.25, levels[j + 1] - 1.25, 2)
    for i in range(4):
        t = i * tau / 4; path = curve([pol(7.4, t, .5), pol(6.9, t, 4.0), pol(5.55, t, 9.0), pol(5.2, t, 13.5), pol(4.3, t, 16.6)], 26)
        beam(path, lambda k: 1.0 - .35 * k, lambda k: .9 - .3 * k, "FRAME", None, .06); n = len(path)
        for a, b in ((.04, .36), (.62, .92)): beam([tuple(V(p) + V(pol(.42, t, 0))) for p in path[round(a * n):round(b * n)]], lambda k: 1.5 - .5 * a - .2 * k, .42, "HULL", None, .08, chamfer=.38)
        for j, u in enumerate(levels[1:]): beam([pol(4.4, t, u), pol(5.6 if j < 2 else 4.9, t, u)], .5, .5, "STEEL", lambda p, k: (0, 0, 1), .04)
        s = lambda u, v, t=t: pol(5.6 - .35 * v, t + .16 + (tau / 4 - .32) * u, 8.0 + 2.1 * v)
    prof = lambda r: 19.2 - 2.2 * (max(0, r - 1.8) / 4.4) ** 1.6
    for i in range(8):
        t0 = i * tau / 8; beam([pol(r, t0, prof(r) + .05) for r in span(1.7, 6.2, 10)], lambda k: .5 - .2 * k, .32, "HULL" if i % 2 == 0 else "FRAME", lambda p, k: (0, 0, 1), .05)
        pane(lambda u, v, t0=t0: pol(1.9 + 4.2 * v, t0 + .05 + (tau / 8 - .1) * u, prof(1.9 + 4.2 * v)), 8, 8)
        if i % 2 == 0: beam(curve([pol(2.6, t0, 16.0), pol(3.6, t0, 17.0), pol(4.0, t0, prof(4.0) - .1)], 8), .4, .4, "FRAME", None, .04)
    band(1.75, prof(1.8), .4, .4, "FRAME"); band(6.2, prof(6.2), .42, .36, "FRAME"); band(6.4, prof(6.2), .1, .06, "GLOW")
    drum([(17.0, 1.6), (17.6, 1.0), (17.6, .3)], 12, "FRAME", .05); drum([(17.4, .22), (26, .15)], 12, "GLOW", 0)

def robot(f, s, turn, up=0, pitch=0):
    """A 9 x 5 block robot, for its size."""
    made = len(kit.pieces); b = .5
    for x in range(-4, 5):
        for y in range(-2, 3):
            if abs(x) > 3 and abs(y) > 1: continue
            box(x * b, y * b, 1.0, (b * .98, b * .98, b * .98), "HULL", .02)
            if abs(x) < 3 and abs(y) < 2: box(x * b, y * b, 1.5, (b * .98, b * .98, b * .98), "HULL" if (x + y) % 3 else "FRAME", .02)
    box(0, 0, 1.95, (1.2, .8, .4), "FRAME", .08); box(1.2, 0, 2.0, (1.9, .26, .26), "STEEL", .05); box(2.1, 0, 2.0, (.12, .2, .2), "GLOW", .01)
    for x in (-1.5, 1.5):
        for y in (-1.75, 1.75): lathe([(-.3, .3), (-.3, .62), (-.2, .72), (.2, .72), (.3, .62), (.3, .3)], 20, "RUBBER", False, 0, 0, True, lambda a, p, q, x=x, y=y: (x + p, y + a, .72 + q)); 
    m = Matrix.Translation(at((f, s, up))) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(-pitch, 4, "X")
    for o in kit.pieces[made:]: o.matrix_world = m @ o.matrix_world
from mathutils import Matrix

REACTOR = WHICH in ("crown", "halo", "stack")
PAIR = WHICH.startswith("pair")
globals()[WHICH]()
print("CRYSTALS", WHICH, crystals)
TURN = {"gibbet": 100, "parasol": 62, "tulip": -25, "crown": 24, "lantern": 34, "halo": 82, "lily": 52, "crocus": 0, "fuchsia": 14, "cradle": 12, "hoop": 8, "prongs": 14, "ribbon": 30, "horns": 12, "ring": 10, "arches": 12, "swirl": 14, "corona": 12, "trumpet": 12, "funnel": 12, "twist": 12, "saddle": 30, "ripple": 12, "t1": 12, "t2": 12, "t3": 12}.get(WHICH, 0)
for o in bpy.context.scene.objects: o.matrix_world = Matrix.Rotation(radians(TURN), 4, "Z") @ o.matrix_world if o.rotation_mode != "QUATERNION" else Matrix.Rotation(radians(TURN), 4, "Z") @ Matrix.LocRotScale(o.location, o.rotation_quaternion, o.scale)
if os.environ.get("MEASURE"):
    from mathutils.bvhtree import BVHTree
    vs, fs, who, gems = [], [], [], []
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.data.name.startswith("Cube") and not o.data.polygons: continue
        bpy.context.view_layer.update(); k = len(vs); me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data if o.data != _gem else _gem; g = len(gems) if o.data == _gem else -1
        if g >= 0: gems.append(o.matrix_world.copy())
        vs += [o.matrix_world @ v.co for v in me.vertices]; fs += [[k + i for i in p.vertices] for p in me.polygons]; who += [g] * len(me.polygons)
    c = radians(-TURN); low = [(at((0, 0, 0)), v) for v in ()]; low = []
    for f, w in zip(fs, who): # what's in a robot's way, straight along the road
        P = [vs[i] for i in f]
        if max(p.z for p in P) > .3 and min(p.z for p in P) < 2.6: Y = [p.x * cos(c) - p.y * sin(c) for p in P]; low.append((min(Y), max(Y)))
    free, y = [], 0
    for a, b in sorted((max(a, 0), b) for a, b in low if b > 0) + [(10.6, 10.6)]:
        if a - y > .5: free.append(f"{y:.1f} to {min(a, 8):.1f}")
        y = max(y, b)
    print("LANES", WHICH, "each side of the middle:", free)
    tree = BVHTree.FromPolygons(vs, fs); wall = BVHTree.FromPolygons(vs, [f for f, w in zip(fs, who) if w < 0]); names = []
    def seen(eye):
        """How much of all the crystals can be hit from there."""
        got = 0; out = 0
        for i, m in enumerate(gems):
            for o in ((0, 0, .5), (.7, 0, .1), (-.7, 0, .1), (0, .7, .1), (0, -.7, .1)):
                d = (m @ Vector(o)) - eye; h = tree.ray_cast(eye, d.normalized(), d.length + .3)
                if h[2] is not None and who[h[2]] == i: got += 1; break
        return got / len(gems)
    for name, r, u in (("inside", 4.6, 2), ("close", 9, 2), ("middling", 18, 2), ("far", 45, 2), ("flier", 14, 16), ("overhead", 2, 24)):
        x = []
        for k in range(16):
            a = (k + .5) * tau / 16; p = Vector((r * cos(a), r * sin(a), u))
            if u == 2:
                h = wall.ray_cast(Vector((p.x, p.y, 3.0)), Vector((0, 0, -1)), 3.0); p.z = 2 + (h[0].z if h[0] else 0)
            x.append(seen(p))
        names.append(f"{name} {100 * sum(x) / 16:.0f}% ({100 * min(x):.0f}-{100 * max(x):.0f})")
    print("SEEN", WHICH, len(gems), " | ".join(names)); sys.exit()
BIG = WHICH in ("horns", "ring", "arches", "swirl", "corona", "trumpet", "funnel", "twist", "saddle", "ripple", "t1", "t2", "t3")
if BIG: # how wide the bridge's road is
    made = len(kit.pieces); box(0, 0, -.09, (70, 16, .2), "TRIM", 0)
    for s in (-1, 1): box(0, s * 7.8, .02, (70, .14, .03), "HULL", 0)
    for o in kit.pieces[made:]: o.matrix_world = Matrix.Rotation(radians(TURN), 4, "Z") @ o.matrix_world
    c = radians(TURN)
    for f, s, a in ((4.5, -4.6, 185), (2.6, 5.0, 172)): robot(f * cos(c) - s * sin(c), f * sin(c) + s * cos(c), radians(a) + c)
GUESTS = {"lily": (6.3, 0, 180, .75, 21), "crocus": (3.3, 3.5, 215, 0, 0), "fuchsia": (4.4, -.6, 80, 0, 0)}.get(WHICH)
if GUESTS: f, s, a, u, q = GUESTS; c = radians(TURN); robot(f * cos(c) - s * sin(c), f * sin(c) + s * cos(c), radians(a) + c, u, radians(q))
elif BIG or PAIR: pass
elif REACTOR: robot(12.6, 2.2, radians(20))
else: robot(*((6.6, .9) if VIEW == "near" else (8.0, .6)), radians(20))

# --- how it's shown
def node(m, kind): return m.node_tree.nodes.new(kind)
for name in ("GLOW", "AMBER", "PLASMA"):
    b = mats[name].node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (*TINT, 1); b.inputs["Base Color"].default_value = (*TINT, 1); b.inputs["Emission Strength"].default_value = 2.6
b = mats["CRYSTAL"].node_tree.nodes["Principled BSDF"]; t = mats["CRYSTAL"].node_tree
b.inputs["Base Color"].default_value = (*[c * .8 for c in TINT], 1); b.inputs["Roughness"].default_value = .14; b.inputs["Emission Color"].default_value = (*TINT, 1); b.inputs["Coat Weight"].default_value = .6
info = node(mats["CRYSTAL"], "ShaderNodeObjectInfo"); mp = node(mats["CRYSTAL"], "ShaderNodeMapRange"); mp.inputs[3].default_value = .08; mp.inputs[4].default_value = .55; t.links.new(info.outputs["Random"], mp.inputs[0]); t.links.new(mp.outputs[0], b.inputs["Emission Strength"])
g = mats["GLASS"]; b = g.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*[.35 * c + .25 for c in TINT], 1); b.inputs["Roughness"].default_value = .06; b.inputs["Emission Color"].default_value = (*TINT, 1); b.inputs["Emission Strength"].default_value = .10
fr = node(g, "ShaderNodeLayerWeight"); fr.inputs[0].default_value = .35; m2 = node(g, "ShaderNodeMapRange"); m2.inputs[3].default_value = .16; m2.inputs[4].default_value = .62; g.node_tree.links.new(fr.outputs["Facing"], m2.inputs[0]); g.node_tree.links.new(m2.outputs[0], b.inputs["Alpha"])
for name, dark in (("HULL", .72), ("FRAME", .6), ("STEEL", .7), ("BRONZE", .6)): # grime and patches, so it isn't plain plastic
    m = mats[name]; t = m.node_tree; b = t.nodes["Principled BSDF"]; c = LOOK[name]; co = node(m, "ShaderNodeTexCoord"); no = node(m, "ShaderNodeTexNoise"); no.inputs["Scale"].default_value = 1.3; no.inputs["Detail"].default_value = 8; t.links.new(co.outputs["Object"], no.inputs["Vector"])
    ra = node(m, "ShaderNodeValToRGB"); ra.color_ramp.elements[0].position = .32; ra.color_ramp.elements[0].color = (*[x * dark for x in c], 1); ra.color_ramp.elements[1].position = .58; ra.color_ramp.elements[1].color = (*c, 1)
    t.links.new(no.outputs[0], ra.inputs[0]); t.links.new(ra.outputs[0], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = .5 if name == "HULL" else .42; b.inputs["Metallic"].default_value = 0 if name == "HULL" else .7
for name in ("TRIM", "RUBBER"): mats[name].node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .6

sc = bpy.context.scene
gm = bpy.data.materials.new("ground"); gm.use_nodes = True; gb = gm.node_tree.nodes["Principled BSDF"]; gb.inputs["Base Color"].default_value = (.15, .14, .125, 1); gb.inputs["Roughness"].default_value = .9
bpy.ops.mesh.primitive_plane_add(size=600); bpy.context.object.data.materials.append(gm)
big = 1.42 if REACTOR or BIG else 1.0
eye, to, lens = {"main": ((17, -21, 5.6), (0, 0, 6.4), 47), "close": ((8.5, -11, 2.2), (0, 0, 8.3), 34), "near": ((14.5, -17.5, 4.6), (0, 0, 5.5), 50), "above": ((14, -18, 24), (0, 0, 7.6), 42)}[VIEW]
eye, to = [Vector(x) * big for x in (eye, to)]
if REACTOR and VIEW == "main": to.z = 8.8; eye.z = 7.5
if BIG and VIEW == "main": to.z = 6.9; eye.z = 6.0; pass
if PAIR: d = Vector((.629, -.777, 0)) * (84 if VIEW == "main" else 66); eye = d + Vector((0, 0, 9 if VIEW == "main" else 50)); to = Vector((0, 0, 11.4 if VIEW == "main" else 8)); lens = 50
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); bpy.context.collection.objects.link(cam); sc.camera = cam; cam.location = eye; cam.rotation_euler = (to - eye).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = lens
sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); sun.data.energy = 3.0; sun.data.angle = .03; sun.data.color = (1, .93, .83); sun.rotation_euler = (radians(52), radians(8), radians(38)); bpy.context.collection.objects.link(sun)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; t = w.node_tree; bg = t.nodes["Background"]; tc = t.nodes.new("ShaderNodeTexCoord"); sp = t.nodes.new("ShaderNodeSeparateXYZ"); rp = t.nodes.new("ShaderNodeValToRGB"); t.links.new(tc.outputs["Generated"], sp.inputs[0]); t.links.new(sp.outputs[2], rp.inputs[0]); t.links.new(rp.outputs[0], bg.inputs[0])
rp.color_ramp.elements[0].color = (.33, .37, .42, 1); rp.color_ramp.elements[1].color = (.05, .085, .15, 1); rp.color_ramp.elements[1].position = .6; bg.inputs[1].default_value = .75
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = SAMPLES; sc.cycles.use_denoising = True; sc.cycles.transparent_max_bounces = 16; sc.cycles.max_bounces = 5; sc.render.threads_mode = "FIXED"; sc.render.threads = 5
sc.render.resolution_x, sc.render.resolution_y = (960, 960) if VIEW in ("main", "near") else (1000, 800)
if PAIR: sc.render.resolution_x, sc.render.resolution_y = (1500, 760)
sc.view_settings.view_transform = "AgX"; sc.view_settings.exposure = .25; sc.render.filepath = OUT
if len(A) > 5: bpy.ops.wm.save_as_mainfile(filepath=A[5], compress=True)
bpy.ops.render.render(write_still=True)
