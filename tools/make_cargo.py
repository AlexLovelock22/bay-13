"""Models what's left of the freighter's cargo -> art/wreck_cargo.blend, from its concept sheet.

    blender -b --python tools/make_cargo.py          (REPLACES art/wreck_cargo.blend)

Then tools/bake_wreck.py paints it, and tools/export_wreck.py takes it into the game, where RCWreck.part() puts it down. x runs along
each, y 0 is what it stands on, and its middle's at x 0, z 0. All painted as one, Cargo, and each of these taken out of it:

    CargoCrate      4 x 3 x 3 m (long, high, wide). They stack
    CargoLong       9 x 3.4 x 4
    CargoTank       6 x 3.5 x 3.5, eight-sided, in a cradle
    CargoMachine    5 x 3 x 3, on a skid, half under a tarpaulin
    CargoStack      3 x 1.2 x 3: cases strapped to a pallet
    CargoBurst      a crate with its z > 0 side burst open, and what was in it coming out
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_crane import *
import make_wreck as wreck

for name, color in {"SLATE": (.23, .28, .33), "BONE": (.50, .47, .41), "IRON": (.15, .17, .19), "CANVAS": (.30, .29, .18), "STRAP": (.20, .17, .10)}.items():
    m = kit.mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
FOOT_ = .14                                                               # what a crate stands on


def strip(f, a, b, w, d0, d1, mat, bevel=.015):
    """A flat bar on a face, between two spots on it."""
    long = math.dist(a, b)
    nx, ns = -(b[1] - a[1]) / long * w / 2, (b[0] - a[0]) / long * w / 2
    hull([f.at(x + k * nx, s + k * ns, d) for x, s in (a, b) for k in (-1, 1) for d in (d0, d1)], mat, bevel)


def hole(f, x, s, r, mat):
    """A lifting eye: a raised rim, and the dark in it."""
    ring(f, x, s, 0, [(-.02, r * 1.5), (.035, r * 1.42), (.035, r)], 8, mat, math.pi / 8)
    ring(f, x, s, 0, [(.012, r * 1.02), (.013, 0)], 8, "VOID", math.pi / 8)


def warning(f, x0, x1, s0, s1):
    """Worn yellow and black up a corner."""
    pad(f, x0, x1, s0, s1, -.02, .012, "HAZARD", .004, 0, 0)
    w, s = x1 - x0, s0 + .05
    while s + w * .8 + .17 < s1:
        hull([f.at(x, y, d) for x, y in ((x0, s), (x0, s + .17), (x1, s + w * .8 + .17), (x1, s + w * .8)) for d in (0, .017)], "CABLE", 0)
        s += .34


def clamp(f, x, s, k=1.0):
    """A lid's clamp: a plate either side of the split, and a hoop from one over the other."""
    pad(f, x - .20 * k, x + .20 * k, s + .06, s + .42 * k, -.10, .05, "IRON", .015, .06)
    pad(f, x - .24 * k, x + .24 * k, s - .62 * k, s - .06, -.12, .04, "IRON", .015, .06)
    hoop = [(-.15, .30), (.15, .30), (.15, -.42), (-.15, -.42)]
    tube([f.at(x + a * k, s + b * k, .10) for a, b in hoop + hoop[:2]], .035 * k, 6, "STEEL")
    pad(f, x - .10 * k, x + .10 * k, s - .50 * k, s - .22 * k, 0, .15, "STEEL", .02)


def crate(L, H, W, c, corner, fronts, tops, clamps, striped, burst=False):
    """`c`: how big its corners are. `fronts`: what its panels along a side are, front and back, and `tops` on its lid."""
    hx, hz, e = L / 2, W / 2, .15
    lid = H - c - .14                                                     # where it opens
    sides = [Flat((0, 0, k * hz), (k, 0, 0), (0, 1, 0), (0, 0, k)) for k in (1, -1)]
    ends = [Flat((k * hx, 0, 0), (0, 0, -k), (0, 1, 0), (k, 0, 0)) for k in (1, -1)]
    top = Flat((0, H, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0))
    gap = (-.55, 1.45)                                                    # where it's burst, along its front
    if burst:                                                             # its walls, so there's an inside
        box(-hx + .16, hx - .16, FOOT_ + .05, .34, -hz + .16, hz - .16, "RIB", 0)
        box(-hx + .16, hx - .16, .3, H - .16, -hz + .16, -hz + .26, "RIB", 0)
        for k in (-1, 1):
            box(*sorted((k * (hx - .16), k * (hx - .26))), .3, H - .16, -hz + .16, hz - .16, "RIB", 0)
        box(-hx + .16, hx - .16, H - .24, H - .14, -hz + .16, .1, "RIB", 0)
        for x in (-1.2, 0, 1.2):
            box(x - .06, x + .06, .3, H - .2, -hz + .24, -hz + .38, "IRON", .01)
    else:
        box(-hx + .16, hx - .16, FOOT_ + .05, H - .14, -hz + .16, hz - .16, "IRON", 0)
    # Its frame, and the corners that hold it together.
    b = c * .62
    for i in (-1, 1):
        for y0, y1 in ((FOOT_, FOOT_ + b), (H - b, H)):
            z0, z1 = sorted((i * (hz - .03), i * (hz - b)))
            if burst and i > 0 and y0 > 1:
                box(-hx + .2, gap[0] - .15, y0, y1 - .02, z0, z1, "IRON", .025)
                hull([g(x, y + dy, z + dz) for x, dy, dz in ((gap[0] - .2, 0, 0), (gap[0] + .35, .10, .22)) for y in (y0 + .05, y1 - .05) for z in (z0 + .05, z1 - .02)], "IRON", .01)
                box(gap[1] + .1, hx - .2, y0, y1 - .02, z0, z1, "IRON", .025)
            else:
                box(-hx + .2, hx - .2, y0, y1 - .02, z0, z1, "IRON", .025)
            x0, x1 = sorted((i * (hx - .03), i * (hx - b)))
            box(x0, x1, y0, y1 - .02, -hz + .2, hz - .2, "IRON", .025)
        for j in (-1, 1):
            box(*sorted((i * (hx - .03), i * (hx - b))), FOOT_ + .2, H - .2, *sorted((j * (hz - .03), j * (hz - b))), "IRON", .025)
            for y0 in (FOOT_, H - c):
                q = c * .24                                               # cut off at the corner that's furthest out
                lo = y0 == FOOT_
                yo, yi = (y0, y0 + c) if lo else (y0 + c, y0)
                yq = yo + (q if lo else -q)
                X, Z, xi, zi = i * hx, j * hz, i * (hx - c), j * (hz - c)
                hull([g(*p) for p in ((X - i * q, yo, Z), (X, yq, Z), (X, yo, Z - j * q), (X - i * q, yo, zi), (X, yo, zi), (xi, yo, Z), (xi, yo, zi), (X, yi, Z), (xi, yi, Z), (X, yi, zi), (xi, yi, zi))], corner, .03)
            box(*sorted((i * (hx - .08), i * (hx - c + .04))), 0, FOOT_ + .02, *sorted((j * (hz - .08), j * (hz - c + .04))), "RIB", .02)
    for f, half in [(f, hx) for f in sides] + [(f, hz) for f in ends]:
        for i in (-1, 1):
            for s in (FOOT_ + c * .56, H - c * .56):
                hole(f, i * (half - c * .52), s, c * .15, corner)
    for i in (-1, 1):
        for j in (-1, 1):
            hole(top, i * (hx - c * .56), j * (hz - c * .56), c * .15, corner)
    # Along its sides: panels sunk between ribs, and the lid's edge over them.
    for f, looks in zip(sides, fronts):
        front = burst and f is sides[0]
        x0, x1 = -hx + b, hx - b
        n = len(looks)
        if front:
            tear = rip(.30, 5)
            pad(f, x0 + .02, 3, FOOT_ + b + .03, lid - .08, -.18, -.06, looks[0], .02, 0, .015, tear)
            other = Flat((0, 0, hz), (-1, 0, 0), (0, 1, 0), (0, 0, 1))
            pad(other, x0 + .02, 3, FOOT_ + b + .03, lid - .08, -.18, -.06, looks[-1], .02, 0, .015, rip(.95, 8))
            pad(f, x0 + .02, 3, lid + .02, H - b + .02, -.18, -.04, looks[0], .02, 0, .015, rip(.45, 9))
            pad(other, x0 + .02, 3, lid + .02, H - b + .02, -.18, -.04, looks[-1], .02, 0, .015, rip(1.15, 10))
            clamp(f, -hx + .95, lid)
            continue
        for i, mat in enumerate(looks):
            a, z = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
            pad(f, a + .07, z - .07, FOOT_ + b + .05, lid - .12, -.18, -.065, mat, .02, .05, .02)
            if i:
                pad(f, a - .065, a + .065, FOOT_ + b - .02, lid - .05, -.18, -.02, "IRON", .015, 0, .012)
            if L > 6 or i % 2 == 0:
                studs(f, [(q, s) for q in (a + .2, z - .2) for s in (FOOT_ + b + .18, lid - .25)], -.065, .032, mat)
        pad(f, x0 - .1, x1 + .1, lid - .07, lid - .015, -.18, -.03, "IRON", .012, 0, .01)
        pad(f, x0 - .1, x1 + .1, lid + .015, H - b + .06, -.18, -.045, "SLATE", .02, 0, .03)
        for x in clamps:
            clamp(f, x, lid, 1.0 if L < 6 else 1.2)
        if L > 6:                                                         # a grip in the lid, and skids for a fork under it
            pad(f, -.55, .55, lid + .12, lid + .34, -.05, .02, "IRON", .015, .06)
            pad(f, -.42, .42, lid + .17, lid + .29, 0, .024, "VOID", 0, .03, 0)
        for x in (-hx * .36, hx * .36):
            pad(f, x - .28, x + .28, .03, FOOT_ + .1, -.3, -.02, "RIB", .015)
    # Its ends: a big pressed plate, braced from corner to corner.
    for f in ends:
        w, s0, s1 = hz - b, FOOT_ + b, H - b
        m = (s0 + s1) / 2
        pad(f, -w, w, s0, s1, -.18, -.10, "SLATE" if L < 6 else "BONE", .01, .1)
        for i in (-1, 1):
            for j in (-1, 1):
                strip(f, (i * w * .30, m + j * (s1 - s0) * .16), (i * (w - .08), m + j * ((s1 - s0) / 2 - .08)), .26, -.12, -.03, "SLATE" if L < 6 else "BONE", .03)
        hull([f.at(x * k, m + s * k, d) for x, s in octagon(w * .62, (s1 - s0) * .30, .22) for k, d in ((1, -.12), (.94, -.02))], "SLATE" if L < 6 else "BONE", .02)
        studs(f, [(i * w * .45, m + j * (s1 - s0) * .19) for i in (-1, 1) for j in (-1, 1)], -.02, .035, "STEEL")
        if L < 6:
            for i in (-1, 1):
                pad(f, i * .5 - .16, i * .5 + .16, lid - .13, lid + .07, -.12, .0, "IRON", .015, .04)
    if striped:
        for f in sides:
            for i in ((-1, 1) if f is sides[0] else (1,)):
                warning(Flat(f.o - f.d * .03, f.x, f.s, f.d), *sorted((i * (hx - .05), i * (hx - b + .03))), H * .30, H * .68)
    # Its lid.
    n = len(tops)
    for i, mat in enumerate(tops):
        a, z = -hx + b + (L - 2 * b) * i / n, -hx + b + (L - 2 * b) * (i + 1) / n
        s0, s1 = -hz + b, hz - b
        if burst and i:
            f = Flat((0, H, -hz), (0, 0, 1), (1, 0, 0), (0, 1, 0))
            pad(f, b, 6, a + .05, z - .05, -.2, -.06, mat, .02, 0, .015, rip(-1.95 if i == 1 else -1.35, 12 + i))
        else:
            pad(top, a + .05, z - .05, s0 + .04, s1 - .04, -.2, -.05, mat, .02, .06, .03)
        if i:
            pad(top, a - .08, a + .08, s0, s1 if not burst else -.1, -.2, .0, "IRON", .015, 0, .02)


class rip(Tear):
    """A tear small enough for a crate."""
    def __init__(self, middle, seed):
        super().__init__(0, .30, .75, seed)
        self.lines = {k: [(q * .42, -middle + x * .55, b * .30) for q, x, b in ps] for k, ps in self.lines.items()}


def turned(o, way):
    """A place() for kit.lathe: round an axis from o along `way`."""
    o, n = Vector(o), Vector(way).normalized()
    u = n.orthogonal().normalized()
    v = n.cross(u)
    return lambda t, p, q: g(*(o + n * t + u * p + v * q))


def small_crate():
    crate(4, 3, 3, .56, "SLATE", (("SLATE", "BONE", "SLATE"), ("BONE", "SLATE", "SLATE")), ("BONE", "BONE", "SLATE"), (-1.0, 1.0), True)


def long_crate():
    crate(9, 3.4, 4, .78, "PRIMER", (("BONE", "BONE", "SLATE", "BONE", "BONE"), ("SLATE", "BONE", "BONE", "BONE", "SLATE")), ("BONE", "BONE", "SLATE", "BONE", "BONE"), (-3.1, -1.75, 1.75, 3.1), False)


def burst_crate():
    crate(4, 3, 3, .56, "SLATE", (("BONE", "SLATE", "SLATE"), ("SLATE", "BONE", "SLATE")), ("BONE", "SLATE", "BONE"), (-1.0, 1.0), True, True)
    # A gearbox, half out of it, and what broke off.
    put = turned((.25, 1.25, -.2), (.16, -.33, 1))
    kit.lathe([(-.6, 0), (-.6, .55), (0, .62), (.1, .80), (.35, .80), (.42, .62), (.95, .58), (1.0, .72), (1.2, .72), (1.26, .50), (1.75, .44), (1.8, .30), (2.25, .28), (2.25, 0)], 20, "RIB", place=put)
    for i in range(12):
        t = math.tau * i / 12
        hull([put(a, r * math.cos(t) - w * math.sin(t), r * math.sin(t) + w * math.cos(t)) for a in (.12, .33) for r in (.7, .95) for w in (-.09, .09)], "STEEL", .01)
    for i in range(8):
        t = math.tau * i / 8
        stud(put(1.2, .6 * math.cos(t), .6 * math.sin(t)), tuple(q - p for p, q in zip(put(1.2, 0, 0), put(2.2, 0, 0))), .05, .05, "STEEL")
    kit.lathe([(-.5, 0), (-.5, .42), (.5, .42), (.5, 0)], 16, "GREY", place=turned((-.35, .78, .25), (1, .1, .5)))
    kit.lathe([(-.7, 0), (-.7, .26), (.7, .26), (.7, 0)], 12, "STEEL", place=turned((.95, .62, .55), (.4, .05, 1)))
    rod(g(-.5, .10, 2.05), g(.5, .10, 1.72), .09, 8, "STEEL")
    for x, z, a, w in ((-.95, 1.85, .4, .26), (1.35, 1.95, 1.1, .2), (.75, 2.35, .2, .14)):
        cs, sn = math.cos(a), math.sin(a)
        hull([g(x + p * cs - q * sn, y, z + p * sn + q * cs) for p, q in ((-w * 1.4, -w), (w, -w * .7), (w * 1.3, w * .6), (-w * .6, w)) for y in (.0, .07)], "SLATE", .01)


def tank():
    cy, r = 1.88, 1.52 / math.cos(math.pi / 8)
    round_ = lambda profile, mat, n=8, smooth=False: kit.lathe(profile, n, mat, turn=math.pi / 8, smooth=smooth, place=lambda t, p, q: g(t, cy + p, q))
    round_([(-2.78, 0), (-2.78, r * .62), (-2.25, r), (2.25, r), (2.78, r * .62), (2.78, 0)], "BONE")
    for k in range(8):                                                    # plated: a panel on each flat, between the bands
        t = math.tau * k / 8
        n = Vector((0, math.cos(t), math.sin(t)))
        f = Flat(Vector((0, cy, 0)) + n * 1.52, (1, 0, 0), (0, -math.sin(t), math.cos(t)), n)
        half = 1.52 * math.tan(math.pi / 8) - .05
        for x0, x1 in ((-2.18, -1.62), (-1.18, 1.18), (1.62, 2.18)):
            pad(f, x0, x1, -half, half, -.03, .05, "BONE", .015, .05, .02)
            if x1 - x0 > 1:
                studs(f, [(x, s) for x in (x0 + .15, x1 - .15) for s in (-half + .15, half - .15)], .05, .032, "STEEL")
        if k in (2, 6):
            pad(f, -.45, .45, -.32, .32, 0, .11, "BONE", .02, .1)
            studs(f, [(a * .34, b * .22) for a in (-1, 1) for b in (-1, 1)], .11, .035, "STEEL")
        for i in (-1, 1):                                                 # its ends' slanting plates
            m = Vector((i, 0, 0)) * math.sin(.75) + n * math.cos(.75)
            a, b = Vector((i * 2.27, cy, 0)) + n * 1.50, Vector((i * 2.75, cy, 0)) + n * .97
            w = Vector((0, -math.sin(t), math.cos(t)))
            d = ((b - a).cross(w)).normalized()
            d = d if d.x * i > 0 else -d
            hull([g(*(p + w * j * q + d * e)) for p, q in ((a.lerp(b, .08), .55), (a.lerp(b, .92), .36)) for j in (-1, 1) for e in (-.02, .035)], "BONE", .012)
    for x in (-1.4, 0, 1.4):
        if x:
            round_([(x - .20, r - .02), (x - .20, r + .12), (x + .20, r + .12), (x + .20, r - .02)], "IRON")
    for x in (-2.25, 2.25):
        round_([(x - .06, r - .06), (x - .06, r + .05), (x + .06, r + .05), (x + .06, r - .06)], "IRON")
    for i in (-1, 1):                                                     # a flange on each end, and pipes from one
        f = Flat((i * 2.78, cy, 0), (0, 0, -i), (0, 1, 0), (i, 0, 0))
        ring(f, 0, 0, 0, [(-.02, .66), (.10, .66), (.12, .62), (.12, .46), (.20, .44), (.20, 0)], 20, "IRON")
        studs(f, [(.55 * math.cos(math.tau * j / 10), .55 * math.sin(math.tau * j / 10)) for j in range(10)], .12, .045, "STEEL")
    for y, z, up_ in ((.2, -.18, .5), (.2, .2, .35), (-.18, 0, .25)):
        p = [(-2.9, cy + y, z), (-3.12, cy + y, z), (-3.2, cy + y + .06, z), (-3.2, cy + y + up_, z)]
        tube(kit.curve([g(*q) for q in p], 4), .065, 8, "STEEL")
        ring(Flat((-3.2, cy + y + up_, z), (1, 0, 0), (0, 0, 1), (0, 1, 0)), 0, 0, -.02, [(0, .10), (.07, .10), (.07, 0)], 8, "PRIMER")
    lid = Flat((.1, cy + 1.52, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0))
    ring(lid, 0, 0, 0, [(-.02, .52), (.14, .52), (.16, .47), (.17, 0)], 16, "IRON")
    # What it lies in.
    for z in (-1.42, 1.42):
        box(-2.95, 2.95, 0, .10, z - .19, z + .19, "IRON", .012)
        box(-2.95, 2.95, .10, .28, z - .07, z + .07, "IRON", 0)
        box(-2.95, 2.95, .28, .36, z - .19, z + .19, "IRON", .012)
    for x in (-1.4, 1.4):
        box(x - .16, x + .16, .06, .34, -1.4, 1.4, "IRON", .015)
        for k in (-1, 1):
            f = Flat((x, 0, k * 1.42), (1, 0, 0), (0, 1, 0), (0, 0, k))
            for d in (-.02,):
                strip(f, (-.75, .36), (-.12, 1.75), .17, d, d + .20, "IRON")
                strip(f, (.75, .36), (.12, 1.75), .17, d, d + .20, "IRON")
                strip(f, (-.45, .85), (.45, .85), .14, d + .02, d + .16, "IRON")
                pad(f, -.27, .27, 1.55, 2.12, -.02, .27, "IRON", .02, .08)
                studs(f, [(0, 1.92), (-.6, .55), (.6, .55)], .27, .07, "STEEL")
            hull([g(x + w, y, k * z) for w in (-.12, .12) for y, z in ((.3, 1.3), (.3, .35), (.42, .35), (1.15, 1.3))], "IRON", .015)
            pad(Flat((x, 0, k * 1.42), (1, 0, 0), (0, 1, 0), (0, 0, k)), -.95, .95, .34, .42, -.2, .2, "IRON", .015)


def machine():
    for z in (-1.15, 1.15):                                               # a skid, turned up at its ends
        hull([g(x, y, z + w) for w in (-.17, .17) for x, y in ((-2.1, 0), (2.1, 0), (2.5, .22), (2.5, .42), (-2.5, .42), (-2.5, .22))], "IRON", .02)
        for x in (-2.32, 2.32):
            f = Flat((x, .32, z + math.copysign(.17, z)), (1, 0, 0), (0, 1, 0), (0, 0, math.copysign(1, z)))
            ring(f, 0, 0, 0, [(.004, .06), (.005, 0)], 8, "VOID")
    for x in (-1.9, -.8, .5, 1.8):
        box(x - .15, x + .15, .12, .38, -1.1, 1.1, "IRON", .02)
    cy, r = 1.50, .98
    ax = lambda profile, mat, n=24, y=0, z=0: kit.lathe(profile, n, mat, place=lambda t, p, q: g(t, cy + y + p, z + q))
    for x in (-1.45, 1.15):                                               # saddles
        hull([g(x + w, y, z) for w in (-.16, .16) for y, z in ((.36, -.95), (.36, .95), (1.1, .98), (1.1, -.98))], "RIB", .02)
    ax([(-2.25, 0), (-2.25, .30), (-1.95, .42), (-1.95, .74), (-2.32, .80), (-2.35, .90), (-2.25, .97), (-1.95, .97), (-1.9, .88), (-1.3, .86), (-1.28, r), (-1.1, r), (-1.08, .84), (.0, .84), (.02, r), (.2, r), (.22, .82), (.9, .78),
        (.92, .95), (1.1, .95), (1.12, .70), (1.7, .62), (1.72, .78), (1.88, .78), (1.9, .50), (2.3, .42), (2.3, 0)], "RIB", 28)
    for x in (.11, 1.01, 1.8):
        q = {.11: .91, 1.01: .87, 1.8: .70}[x]
        for i in range(12):
            t = math.tau * (i + .5) / 12
            hull([g(x + a, cy + b * math.cos(t) - w * math.sin(t), b * math.sin(t) + w * math.cos(t)) for a in (-.13, .13) for b in (q - .07, q + .02) for w in (-.045, .045)], "STEEL", 0)
    for z, y, x0, x1, q, mat in ((-.42, 1.02, -1.2, 2.0, .26, "GREY"), (.38, 1.06, -1.2, 1.7, .24, "RIB"), (.95, .42, .3, 1.75, .22, "GREY"), (-.95, .45, .3, 2.1, .20, "RIB")):   # pipes along it
        ax([(x0, 0), (x0, q), (x1 - .35, q), (x1 - .33, q * 1.25), (x1 - .2, q * 1.25), (x1 - .18, q), (x1, q * .9), (x1, 0)], mat, 14, y, z)
        for x in (.45, 1.0):
            ax([(x - .06, q), (x - .06, q * 1.18), (x + .06, q * 1.18), (x + .06, q)], "STEEL", 14, y, z)
    tube(kit.curve([g(1.9, 2.5, -.42), g(2.25, 2.45, -.42), g(2.35, 2.1, -.35), g(2.2, 1.75, -.25)], 4), .12, 8, "STEEL")
    tube(kit.curve([g(1.6, 2.56, .38), g(2.0, 2.5, .42), g(2.05, 2.1, .5), g(1.8, 1.95, .5)], 4), .10, 8, "PRIMER")
    # The tarpaulin over its front half, hanging in folds.
    x0, x1, nx, nw = -2.42, .32, 34, 44
    r = random.Random(3)
    p1, p2, p3 = (r.random() * 6 for _ in range(3))
    wide = 1.16
    turn = wide * math.pi / 2
    over, under = [], []
    for i in range(nx + 1):
        x = x0 + (x1 - x0) * i / nx
        a, b = [], []
        for j in range(nw + 1):
            u = 2 * j / nw - 1
            k = 1 if u > 0 else -1
            drop = (.95 if k > 0 else .75) + .16 * math.sin(x * 2.3 + p1 * k) + .07 * math.sin(x * 6.1 + p2)
            w = abs(u) * (turn + drop)
            if w < turn:
                t = w / wide
                y, z = math.cos(t) ** .75 * 1.42 if t < math.pi / 2 - 1e-6 else 0, math.sin(t) ** .8 * wide
                h = max(0, t - .7) * .5
            else:
                y, z, h = turn - w, wide, .43 + (w - turn) * .9
            fold = math.sin(x * 7.5 + p3 + .8 * math.sin(x * 2.1 + k)) * .10 * h + math.sin(x * 3.1 + p2 * k) * .06 * h
            sag = .035 * math.sin(x * 4.2 + p1) * math.cos(u * 5)
            z += fold + h * .06
            for grid, off in ((a, .02), (b, -.02)):
                grid.append(g(x + .05 * math.sin(u * 9 + p1) * (1 if i in (0, nx) else 0), cy + y + sag + (off if w < turn else 0), k * (z + (off if w >= turn * .6 else 0))))
        over.append(a)
        under.append(b)
    sheet(over, under, "CANVAS", 0, False)
    for x, q in ((-1.55, 1.255), (-.25, 1.255), (1.3, 1.22)):                # straps, down to the skid
        path = [(.42, 1.42), (cy - .35, q + .06)] + [(cy + math.cos(t) ** .75 * 1.47, math.sin(t) ** .8 * q) for t in (1.45, 1.15, .85, .55, .25)] + [(cy + 1.47, 0)]
        path += [(y, -z) for y, z in path[-2::-1]]
        for (y0, z0), (y1, z1) in zip(path, path[1:]):
            m = Vector((0, (y0 + y1) / 2 - cy, (z0 + z1) / 2))
            beam((x, y0, z0), (x, y1, z1), .15, .035, "STRAP", 0, m)
        for k in (-1, 1):
            f = Flat((x, 0, k * 1.32), (1, 0, 0), (0, 1, 0), (0, 0, k))
            pad(f, -.13, .13, .30, .50, -.1, .13, "STEEL", .015)
            pad(f, -.12, .12, .78, 1.02, .0, .10, "IRON", .015)


def stack():
    for z in (-1.32, 0, 1.32):                                            # a heavy pallet
        for x in (-1.28, 0, 1.28):
            box(x - .2, x + .2, 0, .22, z - .17, z + .17, "IRON", .015)
        box(-1.5, 1.5, .20, .30, z - .17, z + .17, "IRON", .012)
    for i in range(7):
        x = -1.32 + 2.64 * i / 6
        box(x - .16, x + .16, .30, .38, -1.5, 1.5, "RIB", .012)
    for x, z, lx, lz, h, mat, tilt in ((-.68, -.70, 1.28, 1.2, .78, "SLATE", .02), (.70, -.66, 1.22, 1.28, .70, "CANVAS", -.03), (-.66, .70, 1.24, 1.16, .62, "BONE", -.02), (.72, .72, 1.18, 1.16, .80, "SLATE", .04)):
        c, sn = math.cos(tilt), math.sin(tilt)
        ex, ez = Vector((c, 0, sn)), Vector((-sn, 0, c))
        o = Vector((x, .38, z))
        cut = lambda y0, y1, a, m, bevel=.03: hull([g(*(o + ex * p * (lx / 2 + a) + ez * q * (lz / 2 + a) + Vector((0, y, 0)))) for p in (-1, 1) for q in (-1, 1) for y in (y0, y1)], m, bevel)
        cut(0, h * .62, 0, mat, .05)
        cut(h * .66, h, 0, mat, .05)
        cut(h * .1, h * .9, -.03, "VOID", 0)
        cut(h * .57, h * .63, .025, "IRON", .01)
        cut(h * .655, h * .71, .025, "IRON", .01)
        t = Flat(o + Vector((0, h, 0)), ex, ez, (0, 1, 0))
        for p in (-.27, .27):
            pad(t, p * lx - .07, p * lx + .07, -lz / 2 + .12, lz / 2 - .12, -.02, .03, mat, .012, 0, .02)
        for a, b, w in ((ez, ex, lz), (-ez, -ex, lz), (ex, -ez, lx), (-ex, ez, lx)):
            f = Flat(o + a * w / 2, b, (0, 1, 0), a)
            for p in (-.36, .36):
                pad(f, p - .07, p + .07, h * .42, h * .82, -.02, .055, "IRON", .012, .02)
            pad(f, -.17, .17, h * .20, h * .46, -.02, .03, "IRON", .012, .04)
            pad(f, -.11, .11, h * .26, h * .40, 0, .034, "VOID", 0, .02, 0)
    for x in (-.68, .70):                                                 # strapped down
        ys = {-.68: (.80, .64), .70: (.72, .82)}[x]
        path = [(.24, -1.50), (.38 + ys[0] - .06, -1.36), (.38 + ys[0] + .04, -1.22), (.38 + ys[0] + .04, -.12), (.38 + ys[1] + .04, .16), (.38 + ys[1] + .04, 1.24), (.38 + ys[1] - .06, 1.36), (.24, 1.50)]
        for (y0, z0), (y1, z1) in zip(path, path[1:]):
            beam((x, y0, z0), (x, y1, z1), .13, .03, "STRAP", 0, (0, (y0 + y1) / 2 - .5, (z0 + z1) / 2))
        box(x - .10, x + .10, .16, .34, 1.44, 1.56, "STEEL", .012)
        box(x - .10, x + .10, .16, .34, -1.56, -1.44, "STEEL", .012)


PIECES = [("CargoCrate", small_crate), ("CargoLong", long_crate), ("CargoTank", tank), ("CargoMachine", machine), ("CargoStack", stack), ("CargoBurst", burst_crate)]
APART = 60.0
wreck.finer = lambda piece, mat, n: .3 if n.z < -.85 else 1.0

if __name__ == "__main__":
    for i, (name, make) in enumerate(PIECES):
        wreck.shift[0] = APART * i
        make()
    wreck.shift[0] = 0.0
    done("Cargo", False)
    whole = bpy.data.objects["Cargo"]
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
        print("   PART", name, size, sum(len(p.vertices) - 2 for p in me.polygons), "triangles", round(sum(p.area for p in me.polygons)), "m2", flush=True)
    kit.save("wreck_cargo.blend")
