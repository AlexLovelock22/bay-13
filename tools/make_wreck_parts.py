"""Models the rest of the wreck kit -> art/wreck_parts.blend: what isn't a plain slice of hull (tools/make_wreck.py, whose tools these use).

    blender -b --python tools/make_wreck_parts.py          (REPLACES art/wreck_parts.blend)

Then tools/bake_wreck.py paints it, and tools/export_wreck.py takes it into the game, where build/wreck.gd puts it together.

    Open    a slice's z > 0 side, inside and out, its roof cut away from z 10.2 to 20.2 for a ramp to come up through
    Door    the same, with a way in through its side too, 9.4 m wide and 6.8 m high
    Holed   a side with a ragged hole through its roof
    Frame   the clean edge where the ship was cut across: goes on before x 0
    Parts   everything smaller, painted as one. Each is taken out of it as a piece of its own:
        Bulkhead        a wall across the hold from z -4 to its z > 0 side, its middle at x 0
        Gate            the same with its upper corner left out, z 10.4 on and y 10 up, for that ramp to go through
        Lintel          across the end of the open roof, its top at y 0
        Trestle         8 m of support for a ramp, across z, its foot at y 0
        Soles           what its feet stand on
        Girder          11 m of truss along x, hanging from y 0
        Deck, SideDeck  11 m of deck, 9.5 m wide, on girders; SideDeck has brackets to a wall at z 4.75
        Rail            11 m of railing along x, standing on y 0
        Ramp            11 m of ramp, 10 m wide, its top at y 0
        Stairs          up 8 m, towards x
        LegTop, LegFoot what a prop hangs from, at y 0, and stands on, each with a hinge along z, 1.5 m down and 1.75 m up
        LegSleeve, LegRod   between them: down from the upper hinge, up from the lower, one sliding in the other, 9 to 15 m
        Beacon, Flood, Louvre, Cover, Pipes     fixed to a wall at z 0
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_wreck import *
import make_wreck as wreck
import bmesh


def pierced(face, x0, x1, s0, s1, blob, mat, seed, bend=.7):
    """A plate with a ragged hole in it, in four, bent in and out round the hole. blob: its (middle x, s, half its width, height)."""
    r = random.Random(seed)
    cx, cs, w, h = blob
    n = 72
    turns = [math.tau * i / n for i in range(n)]
    # Long tongues and deep bites of all widths, each curled its own way, with a finer raggedness on top.
    spots, i = [], 0
    while i < n:
        spots.append((i, r.choice((-.24, -.10, .02, .14, .26)) + r.uniform(-.05, .05), r.choice((-1.5, -.9, -.3, .5)) * bend))
        i += r.choice((2, 3, 4, 6, 8))
    spots.append((n, *spots[0][1:]))
    def lump(i, what):
        for a, b in zip(spots, spots[1:]):
            if a[0] <= i <= b[0]:
                return a[what] + (b[what] - a[what]) * (i - a[0]) / (b[0] - a[0])
    teeth = [1 + .08 * math.sin(2 * t + 1) + lump(i, 1) + r.uniform(-.025, .025) for i, t in enumerate(turns)]
    curl = [lump(i, 2) for i in range(n)]
    def rim(t):                                                           # out from the middle to the plate's edge
        c, s = math.cos(t), math.sin(t)
        k = min(((x1 if c > 0 else x0) - cx) / c if abs(c) > 1e-6 else 99, ((s1 if s > 0 else s0) - cs) / s if abs(s) > 1e-6 else 99)
        return cx + c * k, cs + s * k
    corners = sorted(math.atan2(s - cs, x - cx) % math.tau for x in (x0, x1) for s in (s0, s1))
    cuts = [min(range(n), key=lambda i: abs(turns[i] - c)) for c in corners]
    for a, b in zip(cuts, cuts[1:] + [cuts[0] + n]):
        top, low, tears = [], [], []
        for i in range(a, b + 1):
            k = i % n
            ox, os_ = rim(corners[cuts.index(k)] if k in cuts else turns[k])
            ix, is_ = cx + math.cos(turns[k]) * w * teeth[k], cs + math.sin(turns[k]) * h * teeth[k]
            far = math.hypot(ix - ox, is_ - os_)
            up, down = [], []
            for j in range(7):
                f = j / 6
                left = far * (1 - f)
                near = max(0, 1 - left / 1.7)
                d = curl[k] * near * near
                up.append(face.at(ox + (ix - ox) * f, os_ + (is_ - os_) * f, d))
                down.append(face.at(ox + (ix - ox) * f, os_ + (is_ - os_) * f, d - .10))
                tears.append(max(0, 1 - left / 1.1))
            top.append(up)
            low.append(down)
        o = sheet(top, low, mat, 0, False)
        o.data.attributes.new("tear", "FLOAT", "POINT").data.foreach_set("value", tears * 2)
        wreck.mark(face, x0, x1, s0, s1)


OPENING = (-1, LONG + 1, 10.2, 20.2)


def open_roof(seed):
    """The roof either side of the opening, and the girders along its edges."""
    middle, edge = Face((ROOF, 0), (ROOF, OPENING[2]), (1, 0), 1), Face((ROOF, OPENING[3]), (ROOF, HALF - SLANT), (1, 0), 1)
    bands([middle, edge], seed)
    plating(middle, [(0, OPENING[2] - .35)], [[5.5]], None, seed)
    pad(edge, E0, E1, .2, .77, -.32, -.02, "OCHRE", .03)
    for z0, z1, low in ((OPENING[2] - .36, OPENING[2] + .04, 18.3), (OPENING[3] - .04, OPENING[3] + .3, 18.9)):
        box(0, LONG, low, ROOF + .20, z0, z1, "RIB", .03)
        for i in range(4):
            box(.7 + 2.75 * i, 2.05 + 2.75 * i, ROOF + .1, ROOF + .215, z0 + .04, z1 - .04, "HAZARD", 0)


def opened():
    """Cut open by the yard, to get at the hold. Plain outside: it's next to the door."""
    faces = roof, slant, wall, low, belly = outer(1)
    shell(1, LONG, [], OPENING)
    bands(faces[1:], 121)
    open_roof(122)
    lay(wall, [(E0, 6.2, 0, 9.2, "OCHRE", 0, [(3.2, 5.8, 1.4, .16)]), (6.2, E1, 0, 9.2, "OCHRE", -.05, []),
               (E0, 4.4, 11.2, 17.3, "OCHRE", -.05, []), (4.4, E1, 11.2, 17.3, "OCHRE", 0, [(7.8, 14.6, 1.5, .18)]), (E0, E1, 17.3, 19, "OCHRE", -.05, [])])
    slot(wall, None, [(E0 + .15, 4.0)])
    hatch(wall, 1.3, 3.5, 12.4, 15.4)
    fender(wall, E0, E1, 18.15, (1,))
    lay(slant, [(E0, 6.2, 0, slant.long, "OCHRE", -.05, []), (6.2, E1, 0, slant.long, "OCHRE", 0, [])])
    plating(low, [(0, low.long)], [[]], None, 123)
    plating(belly, [(0, 10.5), (10.5, 21)], [[], [4.5]], None, 124)
    inside(1, above=OPENING)
    done("Open", True)


def door():
    """A side with a door in it. The door itself is long gone: a ramp goes there."""
    faces = roof, slant, wall, low, belly = outer(1)
    d0, d1, top = .8, 10.2, 9.7
    shell(1, LONG, [(d0 - .3, d1 + .3, top - .3, 16.9)], OPENING)
    bands([slant, low, belly], 101)
    open_roof(105)
    for x0, x1 in ((0, BAND), (LONG - BAND, LONG)):                       # the raised bands stop at its frame
        pad(wall, x0, x1, 0, 9.0, -.34, .05, "RIB", .02, 0, 0)
        pad(wall, x0 if x0 == 0 else x0 + .06, x1 - .06 if x0 == 0 else x1, .12, 8.9, 0, .15, "OCHRE", .025, 0, .03)
        bolts(wall, [((x0 + x1) / 2, s) for s in (1.2, 4.5, 7.8)], .15, .09)
    lay(wall, [(E0, 5.5, 0, 9.0, "OCHRE", 0, []), (5.5, E1, 0, 9.0, "OCHRE", -.05, [(8.0, 3.0, 1.3, .15)]), (0, LONG, 17.0, 19, "OCHRE", -.05, [])])
    # Its frame: heavy, and right through the wall.
    for x0, x1 in ((0, d0), (d1, LONG)):
        solid(wall, x0, x1, 9.0, 17.0, -2.35, .22, "RIB")
        for s0, s1 in ((9.75, 12.0), (12.15, 14.4), (14.55, 16.85)):
            pad(wall, x0 + .10, x1 - .10, s0, s1, .2, .36, "OCHRE", .03, 0, .03)
            bolts(wall, [((x0 + x1) / 2, s) for s in (s0 + .35, s1 - .35)], .36, .08)
    solid(wall, 0, LONG, 9.02, top, -2.35, .22, "RIB")
    pad(wall, .1, LONG - .1, 9.08, top - .06, .2, .42, "GREY", .03, 0, .04)
    for x in (1.6, 3.55, 5.5, 7.45, 9.4):
        pad(wall, x - .55, x + .55, 9.14, 9.62, .40, .435, "HAZARD", 0, 0, 0)
    solid(wall, d0, d1, 16.5, 17.0, -2.55, .22, "DECK")                   # its sill
    for x in (1.7, 9.3):                                                  # what the ramp's hinged on
        ring_x(wall, x, 16.95, .35, .30, 1.1)
    lay(slant, [(E0, 5.5, 0, slant.long, "OCHRE", -.05, []), (5.5, E1, 0, slant.long, "OCHRE", 0, [])])
    plating(low, [(0, low.long)], [[]], None, 103)
    plating(belly, [(0, 10.5), (10.5, 21)], [[5.0], []], None, 104)
    inside(1, above=OPENING, door=(d0, d1, 8.9))
    box(0, LONG, 6.8, 7.3, 22.4, 23.6, "RIB", .02)                        # a girder over it, that the cut ribs stand on
    for x0, x1 in ((0, d0), (d1, LONG)):
        box(x0, x1, 0, 6.8, 22.5, 23.4, "RIB", .02)
    done("Door", True)


def ring_x(face, x, s, d, r, long):
    """A hinge: a drum lying along the ship."""
    rod(face.at(x - long / 2, s, d), face.at(x + long / 2, s, d), r, 14, "GREY")
    rod(face.at(x - long / 2 - .08, s, d), face.at(x + long / 2 + .08, s, d), r * .55, 10, "STEEL")


def holed():
    """Its roof is holed, right into the hold: light comes in, and shots."""
    faces = roof, slant, wall, low, belly = outer(1)
    hole = (1.5, 9.5, 5.2, 16.2)
    shell(1, LONG, [], (hole[0] - .3, hole[1] + .3, hole[2] - .3, hole[3] + .3))
    bands(faces, 111, lost=.12)
    pierced(roof, E0 + .03, E1 - .03, 3.0, 18.4, (5.5, 10.7, 3.35, 4.7), "OCHRE", 5)
    lay(roof, [(E0, E1, 0, 3.0, "OCHRE", -.05, []), (E0, E1, 18.4, 21, "OCHRE", 0, [])])
    for i, (x, s, a, b) in enumerate(((2.3, 7.5, 1.6, .3), (8.8, 9.0, -1.8, -.4), (8.6, 13.6, -1.3, .6), (2.4, 13.2, 1.9, -.5))):   # broken girders in it
        hull([roof.at(x + k * a + (k * 0), s + k * b + w, -.75 - k * k * .5 + h) for k in (-.6, 1) for w in (-.13, .13) for h in (-.16, .16)], "RIB", .015)
    lay(wall, [(E0, 5.0, 0, 9.2, "OCHRE", -.05, []), (5.0, E1, 0, 9.2, "OCHRE", 0, [(7.6, 3.4, 1.5, .18)]),
               (E0, 7.2, 11.2, 17.3, "OCHRE", 0, [(3.4, 13.6, 1.5, .18)]), (7.2, E1, 11.2, 17.3, "OCHRE", -.05, []), (E0, E1, 17.3, 19, "OCHRE", -.05, [])])
    slot(wall, None, [(6.6, E1 - .15)])
    patch(wall, 8.9, 14.4, .85, 1.1, -.06, "PRIMER", -.05)
    fender(wall, E0, E1, 18.15, (0,))
    lay(slant, [(E0, E1, 0, slant.long, "OCHRE", 0, [(7.4, 2.8, 1.2, .13)])])
    plating(low, [(0, low.long)], [[]], None, 113)
    plating(belly, [(0, 10.5), (10.5, 21)], [[], [6.5]], None, 114)
    inside(1, above=hole)
    ceiling = inner(1)[0]
    for x, s, drop in ((3.2, 7.0, 3.6), (7.7, 12.6, 5.0), (6.0, 14.6, 2.6)):   # wires hanging into the hold
        tube(kit.curve([ceiling.at(x, s, -.4), ceiling.at(x + .1, s, .5), ceiling.at(x + .3, s + .2, drop * .6), ceiling.at(x + .1, s + .1, drop)], 4), .07, 6, "CABLE")
    done("Holed", True)


def frame():
    """Where the ship was cut across, squared off and closed up: heavy frames all round, with castings at the corners."""
    out = [(20.62, 0), (20.62, 21.05), (16.55, 25.12), (-2.55, 25.12), (-6.62, 21.05), (-6.62, 0)]
    inn = [(18.35, 0), (18.35, 19.95), (15.75, 22.55), (-.02, 22.55), (-.02, 0)]
    def slab(points, x0, x1, side, mat, bevel):
        hull([g(x, y, z * side) for x in (x0, x1) for y, z in points], mat, bevel)
    lerp = lambda a, b, t: (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
    for side in (1, -1):
        rings = [(out[0], out[1], inn[0], inn[1]), (out[1], out[2], inn[1], inn[2]), (out[2], out[3], inn[2], inn[3])]
        for k, (a, b, c, d) in enumerate(rings):
            slab((a, b, c, d), -.34, .02, side, "RIB", .02)
            n = (4, 1, 3)[k]
            for i in range(n):                                            # heavy blocks along it
                t0, t1 = (i + .06 / n * 2) / n, (i + 1 - .06 / n * 2) / n
                edge = [lerp(lerp(a, b, t), lerp(c, d, t), m) for t in (t0 + (.07 if k == 1 else 0), t1 - (.07 if k == 1 else 0)) for m in (.12, .88)]
                slab(edge, -.62, -.30, side, "GREY" if k == 1 else "OCHRE", .05)
                m = [sum(p[j] for p in edge) / 4 for j in (0, 1)]
                for w in (-.6, .6):
                    y, z = lerp(m, (edge[2] if i % 2 else edge[0]), .5 * w)
                    stud(g(-.62, y, z * side), tuple(q - p for p, q in zip(g(0, 0, 0), g(-1, 0, 0))), .13, .08)
        slab((inn[4], inn[3], out[3], out[4], out[5]), -.34, .02, side, "RIB", .02)          # below the floor: a wall of girders
        slab([(-.02, 0), (-.02, 22.4), (-.62, 22.4), (-.62, 0)], -.5, -.3, side, "DECK", .02)
        for i in range(5):
            z0, z1 = .25 + 4.35 * i, 4.35 * (i + 1) - .1
            slab([(-.95, z0), (-.95, z1), (-5.9 if i < 4 else -4.6, z1 - (0 if i < 4 else .3)), (-5.9, z0)], -.44, -.3, side, "OCHRE" if i % 2 else "PALE", .04)
            slab([(-.7, z1 - .02), (-.7, z1 + .28), (-6.2 if i < 4 else -4, z1 + .28), (-6.2 if i < 4 else -4, z1 - .02)], -.62, -.3, side, "RIB", .03)
        slab([(-3.1, 0), (-3.1, 23.6), (-3.5, 23.4), (-3.5, 0)], -.56, -.3, side, "RIB", .02)
        slab([(-.75, 22.3), (-.75, 24.9), (-2.4, 24.9), (-3.9, 23.4), (-3.9, 22.3)], -.66, -.3, side, "GREY", .05)
    done("Frame", False)


# ---------------------------------------------------------------- the smaller parts, 40 m apart
def beam(p, q, w, h, mat, bevel=.02, up=(0, 1, 0)):
    """A square girder from p to q."""
    a, b, u = Vector(p), Vector(q), Vector(up)
    n = (b - a).normalized()
    s = n.cross(u).normalized()
    t = s.cross(n)
    hull([g(*(e + s * i * w / 2 + t * j * h / 2)) for e in (a, b) for i in (-1, 1) for j in (-1, 1)], mat, bevel)


class Across:
    """A side of a wall across the ship, for mark(): x is along the wall here, and s down it."""
    def __init__(self, k):
        self.k = k

    def at(self, x, s, d):
        return g(d * self.k, 19 - s, x)


def bulkhead(gate=False):
    z0, z1, zc, top, turn = -4.0, 23.3, 20.1, 19.15, 16.0
    step, cut = 10.0, 10.4                                                # where the gate's corner is: up, and across
    if gate:
        for edge in ([(-.1, z0), (step, z0), (step, z1), (-.1, z1)], [(step, z0), (top, z0), (top, cut), (step, cut)]):
            hull([g(x, y, z) for x in (-.18, .18) for y, z in edge], "LINING", .01)
    else:
        hull([g(x, y, z) for x in (-.18, .18) for y, z in [(-.1, z0), (top, z0), (top, zc), (turn, z1), (-.1, z1)]], "LINING", .01)
    def rail_(a, b, w, deep, mat="RIB"):
        for k in (-1, 1):
            p, q = (k * (.16 + deep / 2), *a), (k * (.16 + deep / 2), *b)
            beam(p, q, w, deep, mat, .025, (1, 0, 0))
    r = random.Random(8 if gate else 5)
    ys, zs = (0.5, 6.4, 12.6, 18.9), (z0 + .5, 2.4, 8.2, 14.0, 19.8)
    for i, (za, zb) in enumerate(zip(zs, zs[1:])):                        # plates between its girders
        for j, (ya, yb) in enumerate(zip(ys, ys[1:])):
            if gate and zb > cut and j:
                if j > 1:
                    continue
                yb = step + .1
            for k in (-1, 1):
                mat = "OCHRE" if (i + j) % 3 else "PALE"
                if r.random() < .12:
                    continue
                hull([g(x * k, y, z) for x in (.17, .27) for y in (ya + .55, yb - .55) for z in (za + .55, zb - .55)], mat, .03)
                wreck.mark(Across(k), za + .55, zb - .55, 19 - yb + .55, 19 - ya - .55)
                for y in (ya + .9, yb - .9):
                    for z in (za + .9, zb - .9):
                        stud(g(.27 * k, y, z), tuple(q - p for p, q in zip(g(0, 0, 0), g(k, 0, 0))), .09, .05)
    for z in zs[1:]:
        rail_((0, z), (step if gate and z > cut else top - .05, z), .5, .42)
    for y in ys[1:3]:
        rail_((y, z0), (y, cut if gate and y > step else z1 - .1), .42, .34)
    rail_((.35, z0), (.35, z1 - .1), .7, .5, "GREY")
    if gate:
        rail_((top - .3, z0), (top - .3, cut), .6, .5)
        rail_((step - .25, cut - .5), (step - .25, z1 - .1), .5, .44, "GREY")
        rail_((step - .5, cut - .25), (top, cut - .25), .5, .44, "GREY")
        box(-.68, .68, step - .58, step + .06, cut - .58, cut + .06, "GREY", .05)      # a casting over the corner where they meet
    else:
        rail_((top - .3, z0), (top - .3, zc), .6, .5)
        rail_((top - .2, zc - .1), (turn - .1, z1 - .2), .6, .5)
    # How it's fixed: a bolted sole along the floor, a channel along the ceiling, and gussets into both at every upright.
    up, down = (tuple(q - p for p, q in zip(g(0, 0, 0), g(0, k, 0))) for k in (1, -1))
    end = cut if gate else zc
    for k in (-1, 1):
        a, b = sorted((k * .5, k * 1.05))
        box(a, b, -.05, .09, z0 - .75, z1 - .75, "GREY", .02)
        box(a, b, top - .14, top + .10, z0 - .75, end - .1, "GREY", .02)
        box(*sorted((k * .93, k * 1.05)), top - .42, top, z0 - .75, end - .1, "RIB", .02)
        for i in range(17):
            z = z0 + .1 + (z1 - z0 - 1.4) * i / 16
            stud(g(k * .86, .09, z), up, .09, .07)
            if z < end - .4:
                stud(g(k * .74, top - .14, z), down, .08, .06)
        for z in zs[1:]:
            for y, way, high in ((.09, 1, 1.25), (top - .14, -1, 1.0)):
                if way < 0 and z > end:
                    continue
                hull([g(k * x, y + way * h, z + w) for w in (-.07, .07) for x, h in ((.5, 0), (1.0, 0), (1.0, .12), (.62, high), (.5, high))], "RIB", .015)
    box(-1.0, 1.0, -.05, .14, z0 - .85, z0 + .75, "GREY", .03)            # the post's own shoes
    box(-1.0, 1.0, top - .22, top + .10, z0 - .85, z0 + .75, "GREY", .03)
    for k in (-1, 1):
        for z in (z0 - .65, z0 + .55):
            stud(g(k * .82, .14, z), up, .12, .10)
            stud(g(k * .82, top - .22, z), down, .12, .09)
    box(-.62, .62, -.05, top, z0 - .45, z0 + .35, "GREY", .06)            # its free end: a post, striped where robots come round it
    for i in range(4):
        y = .5 + i * 1.05
        box(-.64, .64, y, y + .5, z0 - .47, z0 + .37, "HAZARD", .02)


def lintel():
    box(-.35, .35, -2.3, .04, -5.0, 5.0, "RIB", .04)
    for y in (-2.2, -.35):
        box(-.48, .48, y, y + .3, -5.04, 5.04, "GREY", .03)
    for i in range(5):
        box(-.30, .30, 0, .055, -4.6 + 1.9 * i, -3.6 + 1.9 * i, "HAZARD", 0)


def trestle():
    for k in (-1, 1):
        for x in (-.36, .36):
            box(x - .10, x + .10, 0, 8, *sorted((k * 3.75, k * 4.45)), "RIB", .02)
        box(-.30, .30, 0, 8, *sorted((k * 4.02, k * 4.18)), "RIB", 0)
        for y in (.05, 7.35):
            box(-.52, .52, y, y + .6, *sorted((k * 3.65, k * 4.55)), "GREY", .03)
    for y in (.35, 7.65):
        beam((0, y, -4), (0, y, 4), .36, .42, "OCHRE", .02)
    beam((.14, .6, -3.9), (.14, 7.4, 3.9), .2, .30, "OCHRE", .02, (1, 0, 0))
    beam((-.14, .6, 3.9), (-.14, 7.4, -3.9), .2, .30, "OCHRE", .02, (1, 0, 0))
    box(-.30, .30, 3.5, 4.5, -.55, .55, "GREY", .03)


def soles():
    """What a trestle's two feet stand on."""
    for k in (-1, 1):
        box(-1.0, 1.0, -.25, .10, k * 4.1 - .9, k * 4.1 + .9, "GREY", .03)
        for x in (-.8, .8):
            for z in (-.7, .7):
                stud(g(x, .10, k * 4.1 + z), tuple(q - p for p, q in zip(g(0, 0, 0), g(0, 1, 0))), .11, .09)
        for j in (-1, 1):
            hull([g(j * x, h, k * 4.1 + w) for w in (-.06, .06) for x, h in ((.45, .08), (.88, .08), (.88, .18), (.52, .85), (.45, .85))], "RIB", .015)


def girder():
    for y in (-.22, -2.6):
        beam((0, y, 0), (11, y, 0), .6, .42, "OCHRE")
    for i in range(5):
        a, b = .15 + i * 2.14, .15 + (i + 1) * 2.14
        beam((a, -.4 if i % 2 else -2.4, 0), (b, -2.4 if i % 2 else -.4, 0), .3, .3, "RIB")
        beam((a, -.4, 0), (a, -2.4, 0), .3, .3, "RIB", .02, (1, 0, 0))


def deck(braced):
    w = 4.75
    for z in (-w + .2, w - .2):
        beam((0, -.28, z), (11, -.28, z), .4, .56, "OCHRE")
    for x in (.18, 3.66, 7.34, 10.82):
        beam((x, -.30, -w + .3), (x, -.30, w - .3), .34, .48, "RIB")
    beam((0, -.28, 0), (11, -.28, 0), .3, .46, "RIB")
    for x0, x1 in ((.36, 3.48), (3.84, 7.16), (7.52, 10.64)):             # gratings, over the dark
        for a, b in ((-w + .42, -.17), (.17, w - .42)):
            box(x0, x1, -.20, -.12, a, b, "RIB", 0)
            n = 9
            for i in range(n):
                z = a + (b - a) * (i + .5) / n
                box(x0, x1, -.13, 0, z - .14, z + .14, "DECK", 0)
            for x in (x0 + .05, (x0 + x1) / 2, x1 - .05):
                box(x - .06, x + .06, -.13, -.012, a, b, "STEEL", 0)
    for z in (-w + .2, w - .2) if not braced else (-w + .2,):             # the girder under each side
        beam((.4, -1.25, z), (10.6, -1.25, z), .28, .28, "RIB")
        for i in range(6):
            a, b = .5 + i * 1.667, .5 + (i + 1) * 1.667
            beam((a, -.5 if i % 2 else -1.2, z), (b, -1.2 if i % 2 else -.5, z), .17, .17, "RIB", .01)
    if braced:
        for x in (1.8, 9.2):
            beam((x, -.72, -w + .5), (x, -.72, w), .42, .36, "RIB")
            beam((x, -.75, -w + 1.6), (x, -5.0, w - .1), .42, .42, "OCHRE")
            box(x - .55, x + .55, -5.8, -.4, w - .22, w, "GREY", .03)
            for y in (-5.5, -4.2, -1.2):
                for dx in (-.35, .35):
                    stud(g(x + dx, y, w - .22), tuple(q - p for p, q in zip(g(0, 0, 0), g(0, 0, -1))), .09, .06)


def rail():
    for i in range(5):
        x = .12 + 2.69 * i
        box(x - .07, x + .07, 0, 1.1, -.07, .07, "OCHRE", .01)
        box(x - .16, x + .16, 0, .06, -.16, .16, "RIB", .01)
    for y, r in ((1.1, .075), (.62, .05)):
        rod(g(0, y, 0), g(11, y, 0), r, 8, "OCHRE")
    box(0, 11, .03, .26, -.025, .025, "RIB", 0)


def ramp():
    for k in (-1, 1):
        box(0, 11, -.62, .24, *sorted((k * 5.0, k * 4.62)), "OCHRE", .04)
        beam((0, -.42, k * 2.3), (11, -.42, k * 2.3), .3, .5, "RIB")
        box(0, 11, -.16, 0, *sorted((k * .16, k * 4.62)), "DECK", 0)
        for i in range(16):                                               # cleats, to grip on
            x = .35 + 10.3 * i / 15
            box(x - .10, x + .10, -.02, .05, *sorted((k * .42, k * 4.36)), "STEEL", .015)
        for x in (.5, 5.5, 10.5):
            bolts(Face((.24, 0), (.24, k), (1, 0), 1), [(x, 4.81)], 0, .08)
    box(0, 11, -.5, .015, -.16, .16, "RIB", .01)
    for x in (.15, 5.5, 10.85):
        beam((x, -.36, -4.7), (x, -.36, 4.7), .28, .36, "RIB")


def stairs():
    rise, run, n, w = 8.0, 8.0, 27, .95
    for k in (-1, 1):
        beam((0, 0, k * w), (run, rise, k * w), .10, .42, "OCHRE")
        beam((0, 1.25, k * w), (run, rise + 1.25, k * w), .08, .08, "OCHRE", .01)
        for i in range(5):
            x = .3 + (run - .6) * i / 4
            beam((x, x, k * w), (x, x + 1.25, k * w), .08, .08, "OCHRE", .01, (1, 0, 0))
    for i in range(n):
        t = (i + .5) / n
        box(run * t - .17, run * t + .17, rise * t - .03, rise * t + .03, -w, w, "DECK", 0)


def lathe_y(x, z, profile, n, mat, turn=0.0):
    kit.lathe(profile, n, mat, place=lambda t, p, q: g(x + p, t, z + q), turn=turn, smooth=n > 8)


def leg_top():
    box(-1.7, 1.7, -.45, 0, -1.7, 1.7, "GREY", .06)
    for x in (-1.35, 1.35):
        for z in (-1.35, 1.35):
            stud(g(x, -.45, z), tuple(q - p for p, q in zip(g(0, 0, 0), g(0, -1, 0))), .16, .12)
    for k in (-1, 1):                                                     # the fork it hangs in
        hull([g(x, y, z) for z in (k * .95, k * 1.3) for x, y in ((-1.1, -.4), (1.1, -.4), (.55, -2.1), (-.55, -2.1))], "RIB", .04)
    rod(g(0, -1.5, -1.45), g(0, -1.5, 1.45), .36, 16, "STEEL")


def leg_sleeve():                                                         # measured from y 0 of the top: moved up to its hinge below
    box(-.75, .75, -2.3, -1.0, -.85, .85, "RIB", .06)
    lathe_y(0, 0, [(-2.1, .0), (-2.1, 1.0), (-2.5, 1.15), (-9.4, 1.15), (-9.4, .8), (-9.0, .8), (-9.0, 0)], 24, "OCHRE")
    for y, r, h in ((-2.9, 1.28, .35), (-6.0, 1.24, .28), (-9.6, 1.34, .7)):
        lathe_y(0, 0, [(y, 0.8), (y, r), (y + h, r), (y + h, .8)], 24, "RIB")
    for a in (.6, 2.5):                                                   # the pipe that feeds it
        x, z = math.cos(a) * 1.36, math.sin(a) * 1.36
        tube([g(x * .8, -2.2, z * .8), g(x, -2.7, z), g(x, -8.6, z), g(x * .85, -8.9, z * .85)], .10, 8, "STEEL")


def leg_foot():
    box(-2.3, 2.3, 0, .42, -2.3, 2.3, "GREY", .07)
    box(-1.7, 1.7, .4, .75, -1.7, 1.7, "RIB", .05)
    for k in (-1, 1):
        hull([g(x, y, z) for z in (k * .85, k * 1.2) for x, y in ((-1.5, .7), (1.5, .7), (.55, 2.3), (-.55, 2.3))], "OCHRE", .04)
        for j in (-1, 1):
            stud(g(k * 1.95, .42, j * 1.95), tuple(q - p for p, q in zip(g(0, 0, 0), g(0, 1, 0))), .17, .14)
    rod(g(0, 1.75, -1.35), g(0, 1.75, 1.35), .36, 16, "STEEL")


def leg_rod():
    box(-.7, .7, 1.1, 2.7, -.75, .75, "RIB", .06)
    lathe_y(0, 0, [(2.6, 0), (2.6, .95), (3.0, .95), (3.0, .74), (9.6, .74), (9.6, 0)], 24, "STEEL")


W = Face((0, 0), (-10, 0), (0, 1), 1)                                     # a wall at z 0: s goes down it


def beacon():
    pad(W, -.55, .55, -.55, .55, 0, .14, "GREY", .02, .12)
    bolts(W, [(x, s) for x in (-.38, .38) for s in (-.38, .38)], .14, .06)
    ring(W, 0, 0, .12, [(0, .40), (.16, .40), (.16, 0)], 16, "RIB")
    ring(W, 0, 0, .27, [(0, .30), (.34, .29), (.50, .20), (.56, 0)], 16, "RED")
    for t in range(4):
        a = math.tau * t / 4 + .4
        x, s = math.cos(a) * .37, math.sin(a) * .37
        tube([W.at(x, s, .2), W.at(x, s, .72), W.at(0, 0, .90)], .035, 6, "RIB")


def flood():
    pad(W, -1.5, 1.5, -.42, .42, 0, .12, "GREY", .02, .1)
    for x in (-1.0, 1.0):
        pad(W, x - .12, x + .12, -.3, .3, .1, .45, "RIB", .02)
    hull([W.at(x, s, d) for x in (-1.4, 1.4) for s, d in ((-.36, .38), (.10, .38), (.36, .66), (.10, .98), (-.36, .90))], "OCHRE", .03)
    hull([W.at(x, s, d) for x in (-1.25, 1.25) for s, d in ((.16, .42), (.36, .64), (.385, .67), (.185, .45), (.14, .96), (.18, .97))], "LIT", 0)


def louvre():
    vent(W, -1.4, 1.4, -1.0, 1.0, 6)


def cover():
    hatch(W, -1.2, 1.2, -1.0, 1.0)


def pipes():
    for i, (r, mat) in enumerate(((.19, "OCHRE"), (.14, "STEEL"), (.19, "RIB"))):
        x = (i - 1) * .62
        tube(kit.curve([W.at(x, -3.0, .30), W.at(x, -.9, .30), W.at(x + .1, -.5, .30), W.at(x + .9, .5, .30), W.at(x + 1.0, .9, .30), W.at(x + 1.0, 3.0, .30)], 4), r, 10, mat)
    for s, dx in ((-2.3, 0), (2.3, 1.0)):
        pad(W, dx - 1.0, dx + 1.0, s - .16, s + .16, 0, .56, "RIB", .02)
        bolts(W, [(dx + k, s) for k in (-.88, .88)], .56, .06)


PARTS = [("Bulkhead", bulkhead), ("Gate", lambda: bulkhead(True)), ("Lintel", lintel), ("Trestle", trestle), ("Soles", soles), ("Girder", girder), ("Deck", lambda: deck(False)), ("SideDeck", lambda: deck(True)), ("Rail", rail), ("Ramp", ramp), ("Stairs", stairs), ("LegTop", leg_top),
         ("LegFoot", leg_foot), ("LegSleeve", leg_sleeve), ("LegRod", leg_rod), ("Beacon", beacon), ("Flood", flood), ("Louvre", louvre), ("Cover", cover), ("Pipes", pipes)]


def parts():
    for i, (name, make) in enumerate(PARTS):
        wreck.shift[0] = 40.0 * i
        make()
    wreck.shift[0] = 0.0
    done("Parts", False)
    whole = bpy.data.objects["Parts"]
    for i, (name, _) in enumerate(PARTS):                                 # each on its own, painted alike
        me = whole.data.copy()
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not -20 < v.co.x - 40 * i < 20], context="VERTS")
        bmesh.ops.translate(bm, verts=bm.verts, vec=(-40 * i, 0, {"LegSleeve": 1.5, "LegRod": -1.75}.get(name, 0)))
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        me.name = name
        bpy.context.collection.objects.link(o)
        size = [round(max(v.co[k] for v in me.vertices) - min(v.co[k] for v in me.vertices), 1) for k in (0, 2, 1)]
        print("   PART", name, size, sum(len(p.vertices) - 2 for p in me.polygons), "triangles", flush=True)


opened()
door()
holed()
frame()
parts()
kit.save("wreck_parts.blend")
