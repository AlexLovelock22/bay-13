"""Builds the wheels of the other tiers from scratch, WH-01, WH-02, WH-03 and WH-05 -> art/wheel<tier>.blend. The tier 4 one is the WH-04 (make_wheel.py), and these
are made just as it is: a third of the tyre and rim, and the suspension in the pieces that move. For each tier:

    blender -b --python tools/make_wheels.py -- 1               the model (REPLACES art/wheel1.blend)
    python tools/wheels_markings.py 1                           its lettering and panel lines
    blender -b art/wheel1.blend --python tools/bake_part.py -- wheel1   its textures -> parts/wheel1_*.png

To change a model by hand, edit the .blend and run only the last.

They all have the curved blades, the lit rim, the hexagon hub and the plates on the tyre: the lower the tier, the less of each. Their sizes are in wheel_tiers.py.
Everything is given as in make_wheel.py: side - is out, where the rim shows, and + is in, towards the block. The swinging pieces have their origin on
their pivot and lie towards -side. Tier 1 has no upper arm.
"""
import bisect, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from math import sin, cos, radians, tau
from wheel_tiers import SIZES, MAIN, ALONG

TIER = int(sys.argv[sys.argv.index("--") + 1])
W = SIZES[TIER]
R, HW, H, L, K = W.radius, W.half, W.tread, W.long, W.k
THIRD, N_TREAD = tau / 3, 12
SMALL = R / .75                                                          # what's on the tyre is this much of the WH-04's size
FINE = SMALL ** .5                                                       # and bolts and so on this much


def name(piece):
    return "Wheel%d%s" % (TIER, piece)


def pol(x, r, t):
    """x out from the middle of the tyre, r from the axle, t round it from the top."""
    return Vector((r * sin(t), -x, r * cos(t)))


def ring(profile, n, mat, closed=True):
    """A third of a ring round the axle. Profile: (out, radius)."""
    o = lathe(profile, n, mat, closed, place=lambda a, x, y: (x, -a, y))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    def outside(f):
        c = f.calc_center_median()                                       # Blender's y is backwards
        return math.atan2(-c.y, c.z) % tau > THIRD
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if outside(f)], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    soften(o)


def arc(x0, x1, r0, r1, t0, t1, n, mat, bevel=.002):
    grid = [[[pol(x, r, t0 + (t1 - t0) * j / n) for j in range(n + 1)] for r in (r0, r1)] for x in (x1, x0)]
    sheet(grid[0], grid[1], mat, bevel)


# ================================================================ the tyre. Its outline is the WH-04's, narrower
def outline():
    w, k = HW / R, (R - H) / .93
    half = [(w - .025, .715), (w, .76), (w, .835), (w - .035, .89), (w - .14, .916), (w * .62, .927)]
    return [Vector((x * R, r * k)) for x, r, _ in curve([(x, r, 0) for x, r in half] + [(0, .93, 0)] + [(-x, r, 0) for x, r in reversed(half)], 24)]


DENSE = outline()
CUM = [0.0]
for a, b in zip(DENSE, DENSE[1:]):
    CUM.append(CUM[-1] + (b - a).length)


def skin(u):
    """u from 1 (the outer edge) to -1 (the inner). Returns the spot and which way it faces, both (out, radius)."""
    a = min(max((1 - u) / 2, 0), 1) * CUM[-1]
    i = min(max(bisect.bisect_right(CUM, a) - 1, 0), len(DENSE) - 2)
    p = DENSE[i].lerp(DENSE[i + 1], (a - CUM[i]) / max(CUM[i + 1] - CUM[i], 1e-9))
    d = (DENSE[min(i + 4, len(DENSE) - 1)] - DENSE[max(i - 3, 0)]).normalized()
    return p, Vector((d.y, -d.x))


def on_tyre(u, f, h, k):
    p, n = skin(u)
    t = (k + f) * tau / N_TREAD
    q = p + n * h
    return pol(q.x, q.y, t), pol(n.x, n.y, t)


def tread(stations, mat, k, side=1, bottom=-.012, nth=2, bevel=.006, step=.12):
    """A block of tread. Stations: across the tyre, from, to (in treads round it), height."""
    rows = []
    for a, b in zip(stations, stations[1:]):
        n = max(1, math.ceil(abs(b[0] - a[0]) / step))
        rows += [tuple(a[q] + (b[q] - a[q]) * i / n for q in range(4)) for i in range(n)]
    rows.append(stations[-1])
    grids = [[[on_tyre(u * side, lo + (hi - lo) * j / nth, h if up else bottom, k)[0] for j in range(nth + 1)] for u, lo, hi, h in rows] for up in (1, 0)]
    sheet(*grids, mat, bevel)


def c(u):
    return W.slant * abs(u)


def block(u0, u1, shift, k, side=1, long=L, high=H):
    """A tread block two steps high, with the top one smaller: a crisp edge that catches the light."""
    for inset, h, low in ((0, high - .006 * FINE, -.015), (.052, high, high - .012)):
        e, v = inset * .55, long - inset
        if u0 < 0 < u1:
            rows = [(u0 + e, c(u0 + e) - v, c(u0 + e) + v, h), (0, -v, v, h), (u1 - e, c(u1 - e) - v, c(u1 - e) + v, h)]
        else:
            rows = [(u, shift + c(u) - v, shift + c(u) + v, h) for u in (u0 + e, u1 - e)]
        tread(rows, "RUBBER", k, side, low, bevel=(.0025 if inset else .0045) * FINE)


def lug(k, side):
    """Rubber over the shoulder, with a raised middle down the side."""
    tread([(.59, c(.59) - L, c(.59) + L, H - .006), (.78, c(.78) - L, c(.78) + L, H * .9 - .006), (.95, c(.95) - .18, c(.95) + L, .016 * SMALL)], "RUBBER", k, side, step=.07, bevel=.0045 * FINE)
    tread([(.615, c(.615) - L + .05, c(.615) + L - .05, H), (.78, c(.78) - L + .05, c(.78) + L - .05, H * .9), (.925, c(.925) - .10, c(.925) + L - .05, .0215 * SMALL)],
          "RUBBER", k, side, .008 * SMALL, step=.07, bevel=.0025 * FINE)


def armour(k, side):
    """An armour plate, on a dark bracket that grips the tyre."""
    z, g = SMALL, .035
    tread([(.585, c(.585) - L, c(.585) + L, .030 * z), (.78, c(.78) - L, c(.78) + L, .028 * z), (.955, c(.955) - .19, c(.955) + L, .013 * z)], "FRAME", k, side, step=.07, bevel=.003 * FINE)
    tread([(.60, c(.60) - L + g, c(.60) + L - g, .0440 * z), (.78, c(.78) - L + g, c(.78) + L - g, .0395 * z), (.935, c(.935) - .16 + g, c(.935) + L - g, .021 * z)],
          "HULL", k, side, .010 * z, 3, step=.045, bevel=.0045 * FINE)
    for u, f, h in ((.645, -.23, .0405), (.645, .23, .0405), (.895, -.02, .0235), (.895, .23, .0235)):
        stud(*on_tyre(u * side, c(u) + f, h * z, k), .0105 * FINE, .005 * FINE, "STEEL", 6, True)


def fang(k, side):
    """Tier 5's armour: a plate that sweeps forward to a dark point, like the SMGs' fins."""
    f = lambda u: c(u) + .30 * (u - .5)
    tread([(.50, f(.50) - .30, f(.50) + .40, .036), (.72, f(.72) - .50, f(.72) + .40, .036), (.985, f(.985) - .10, f(.985) + .40, .014)], "FRAME", k, side, step=.06, bevel=.003)
    tread([(.525, f(.525) - .12, f(.525) + .35, .054), (.74, f(.74) - .74, f(.74) + .35, .066), (.965, f(.965) - .06, f(.965) + .35, .046)], "HULL", k, side, .010, 6, step=.036, bevel=.005)
    tread([(.690, f(.69) - .66, f(.69) - .575, .066), (.74, f(.74) - .92, f(.74) - .56, .072), (.792, f(.792) - .66, f(.792) - .565, .066)], "TRIM", k, side, .0, 3, step=.026, bevel=.004)
    for a, b in ((.13, .175), (.215, .26)):                              # two slots cut in it
        tread([(.665, f(.665) + a, f(.665) + b, .0650), (.735, f(.735) + a, f(.735) + b, .0685), (.80, f(.80) + a, f(.80) + b, .0650)], "TRIM", k, side, .04, 1, step=.02, bevel=0)
    for u, a, h in ((.60, -.10, .0575), (.60, .28, .0575), (.90, .02, .053), (.90, .28, .053)):
        stud(*on_tyre(u * side, f(u) + a, h, k), .0105, .006, "STEEL", 6, True)


ring([(p.x, p.y) for p, _ in (skin(1 - i / 9) for i in range(19))], 48, "RUBBER", False)
edge = DENSE[0]
for s in (1, -1):                                                        # the side of the tyre, down to the rim, with two ribs round it
    r0, r1 = edge.y, W.rim - .004
    x = lambda q: s * (edge.x + .004 - .012 * q)
    rib = [(q + d, h) for q in ((.34, .72) if r0 - r1 > .06 else (.55,)) for d, h in ((-.07, 0), (-.045, .004), (.045, .004), (.07, 0))]
    ring([(s * edge.x, r0)] + [(x(q) + s * h, r0 + (r1 - r0) * q) for q, h in [(.12, 0)] + rib + [(.97, 0)]] + [(s * (edge.x - .040), r1)], 72, "RUBBER", False)
for k in range(N_TREAD // 3):
    if TIER == 1:                                                        # plain squares
        block(-.20, .20, 0, k)
        for side in (1, -1):
            block(.265, .56, .5, k, side)
            tread([(.625, -.32, .32, H - .005), (.80, -.28, .28, H * .8 - .004), (.93, -.24, .24, .008)], "RUBBER", k, side, step=.07, bevel=.004)
            tread([(.65, -.27, .27, H), (.80, -.23, .23, H * .8), (.90, -.20, .20, .011)], "RUBBER", k, side, .004, step=.07, bevel=.002)
        continue
    if TIER < 5:
        block(-.22, .22, 0, k)
    for side in (1, -1):
        if TIER == 5:
            block(.125, .31, 0, k, side, .40)
            block(.345, .56, .5, k, side)
            fang(k, side) if (k + (side < 0)) % 2 == 0 else lug(k, side)
        else:
            block(.27, .54, .5, k, side)
            armour(k, side) if side > 0 and k % (4 if TIER == 2 else 2) == 0 else lug(k, side)
if TIER == 5:                                                            # split round the middle: a dark channel with light at the bottom
    p, w = skin(0)[0].y, .056
    for s in (1, -1):
        ring([(s * w, p - .02), (s * w, p + .040), (s * (w - .006), p + .046), (s * (w - .014), p + .046), (s * (w - .02), p + .038), (s * (w - .02), p - .02)], 96, "FRAME")
    ring([(-.037, p + .004), (.037, p + .004), (.037, p - .02), (-.037, p - .02)], 96, "TRIM")
    for i in range(8):
        t, e = (i + .5) * tau / 24, i * tau / 24 + radians(.001)
        for s in (1, -1):                                                # two lines of light with a rail between
            arc(s * .020 - .0115, s * .020 + .0115, p - .01, p + .018, t - radians(5.6), t + radians(5.6), 4, "GLOW", 0)
        arc(-.0055, .0055, p - .01, p + .026, t - radians(6.4), t + radians(6.4), 4, "FRAME", .002)
        arc(-.037, .037, p - .01, p + .036, e - radians(1.2), e + radians(1.2), 1, "FRAME", .002)
        for s in (1, -1):
            stud(pol(s * .021, p + .036, e), pol(0, 1, e), .006, .004)

# ================================================================ the rim: a ring in a dark channel, lit in places, a deep barrel, and works at the bottom of it
BACK = W.back


def out(x):
    """The WH-04's rim, moved to this tyre's edge."""
    return HW - .54375 + x


ring([(out(.500), .548 * K), (out(.541), .545 * K), (out(.5475), .538 * K), (out(.5475), .525 * K), (out(.541), .5205 * K), (out(.527), .5205 * K), (out(.527), .4855 * K), (out(.541), .4855 * K),
      (out(.5445), .481 * K), (out(.5445), .473 * K), (out(.536), .466 * K), (BACK, .428 * K), (BACK, .548 * K)], 72, "FRAME")
ring([(out(.5475), .5355 * K), (out(.5500), .5330 * K), (out(.5500), .5290 * K), (out(.5475), .5265 * K), (out(.540), .5265 * K), (out(.540), .5355 * K)], 72, "STEEL")
LIT = {1: (), 2: (1,), 3: (0, 2), 5: (0, 1, 2, 3)}[TIER]
deep = out(.52) - BACK
for i in range(4):
    t = (i + .5) * tau / 12
    if i in LIT:
        arc(out(.520), out(.5325), .4915 * K, .5145 * K, t - radians(11.2), t + radians(11.2), 5, "GLOW", 0)
        for k in (-1, 1):                                                # what holds each light in
            arc(out(.520), out(.5385), .4875 * K, .5185 * K, t + k * radians(11.9) - radians(.6), t + k * radians(11.9) + radians(.6), 1, "STEEL", 0)
    else:                                                                # a cover, bolted down
        arc(out(.520), out(.5375), .4885 * K, .5180 * K, t - radians(11.4), t + radians(11.4), 5, "FRAME", .002)
        for k in (-1, 1):
            stud(pol(out(.5375), .503 * K, t + k * radians(8.6)), (0, -1, 0), .0065 * FINE, .003)
    e = i * tau / 12 + radians(.001)
    arc(out(.520), out(.5455), .4835 * K, .5225 * K, e - radians(2.3), e + radians(2.3), 1, "FRAME", .003 * FINE)
    stud(pol(out(.5455), .503 * K, e), (0, -1, 0), .0085 * FINE, .0045)
    wall = lambda x: (.428 + .038 * (x - BACK) / (out(.536) - BACK)) * K  # the barrel's radius there
    f0, f1 = BACK + deep * .10, BACK + deep * .62
    arc(f0, f1, wall(f0) - .034 * K, wall(f1) + .004, e - radians(1.6), e + radians(1.6), 1, "FRAME", 0)          # ribs up the barrel
B = BACK - .225                                                          # what's at the bottom, moved to where that is here
ring([(BACK, .02), (BACK, .435 * K), (BACK - .010, .435 * K), (BACK - .010, .02)], 48, "TRIM")
thin = min((W.deep - BACK) / .12, 1)                                     # how much room there is for it under the blades
bx = lambda x: BACK + (x - .225) * thin
ring([(BACK, .345 * K), (bx(.249), .345 * K), (bx(.252), .342 * K), (bx(.252), .262 * K), (bx(.249), .259 * K), (BACK, .259 * K)], 48, "STEEL")    # the brake disc
ring([(BACK, .418 * K), (bx(.243), .418 * K), (bx(.246), .415 * K), (bx(.246), .405 * K), (bx(.238), .402 * K), (bx(.238), .383 * K), (bx(.246), .380 * K), (bx(.246), .370 * K), (bx(.243), .367 * K), (BACK, .367 * K)], 48, "FRAME")
if TIER >= 3:
    ring([(bx(.230), .400 * K), (bx(.2425), .400 * K), (bx(.2425), .385 * K), (bx(.230), .385 * K)], 48, "GLOW")
for i in range(8):
    t = (i + .5) * tau / 24
    arc(bx(.245), bx(.2545), .276 * K, .328 * K, t - radians(1.1), t + radians(1.1), 1, "TRIM", 0)
for i in range(4):
    t = i * tau / 12 + .13
    arc(BACK - .005, bx(.262), .176 * K, .250 * K, t - radians(5), t + radians(5), 1, "FRAME", .003)


# ================================================================ the blades
def blade(t0, start, end, wide0, wide1, mat, up, thick, n=8, nth=5, bevel=.004, shift0=0.0, shift1=0.0):
    """A swept blade on the rim's dish, from one radius to another (as if the WH-04's), wide0 to wide1 degrees across."""
    grids = [[], []]
    for i in range(n + 1):
        s = i / n
        r = (start + (end - start) * s) * K
        mid = t0 + W.swept(r) + radians(shift0 + (shift1 - shift0) * s)
        half = radians(wide0 + (wide1 - wide0) * s ** .9) / 2
        for g, x in zip(grids, (W.dish(r) + up, W.dish(r) + up - thick)):
            g.append([pol(x, r, mid - half + 2 * half * j / nth) for j in range(nth + 1)])
    sheet(*grids, mat, bevel * FINE, False)


def blade_spot(t0, r, across, up):
    return pol(W.dish(r * K) + up, r * K, t0 + W.swept(r * K) + radians(across))


def bolts(t0, spots, up, r=.0085):
    for at_, a in spots:
        stud(blade_spot(t0, at_, a, up), (0, -1, 0), r * FINE, .0045, "STEEL", 6, True)


def dark_arm(t0, up, wide0, wide1, thick=.030):
    """A dark arm between two blades, with three things on it."""
    blade(t0, .150, .468, wide0, wide1, "FRAME", up, thick, 8, 3)
    for r in (.250, .305, .360):
        spot = [[blade_spot(t0, r + a, b * (wide0 + wide1) * .13, up + z) for b in (-1, 1)] for z in (.0035, -.004) for a in (-.018, .018)]
        sheet(spot[:2], spot[2:], "STEEL" if r == .305 else "TRIM", .0015)
    stud(blade_spot(t0, .430, 0, up), (0, -1, 0), .009 * FINE, .005)


BETWEEN = MAIN - radians(60)
if TIER == 1:                                                            # stubby and straight
    blade(MAIN, .150, .474, 54, 27, "FRAME", -.004, .022)
    blade(MAIN, .175, .456, 43, 19, "SHELL", .008, .018, 7, 5, .004)
    bolts(MAIN, ((.200, -14), (.200, 14), (.432, -6), (.432, 6)), .008)
    dark_arm(BETWEEN, -.020, 15, 11, .018)
elif TIER == 2:                                                          # starting to curve, with a light let into each
    blade(MAIN, .150, .474, 62, 34, "FRAME", -.006, .026)
    blade(MAIN, .172, .456, 51, 27, "SHELL", .007, .020, 8, 6, .004)
    blade(MAIN, .245, .415, 7.4, 5.0, "FRAME", .0085, .012, 6, 1, .001, -13, -7.5)
    blade(MAIN, .255, .405, 3.4, 2.4, "GLOW", .0100, .012, 6, 1, 0, -12.6, -7.7)
    bolts(MAIN, ((.200, -17), (.200, 17), (.432, -9.5), (.432, 9.5)), .007)
    dark_arm(BETWEEN, -.022, 17, 12, .022)
elif TIER == 3:
    blade(MAIN, .150, .466, 70, 40, "FRAME", -.010, .030)
    blade(MAIN, .170, .450, 58, 34, "SHELL", .004, .022, 9, 6, .004, 2.5, 1)
    blade(MAIN, .215, .440, 2.6, 1.6, "GLOW", -.004, .010, 7, 1, 0, -32.2, -18.4)   # a light down its trailing edge
    bolts(MAIN, ((.188, -18), (.188, 22), (.430, -12.5), (.430, 14)), .004)
    dark_arm(BETWEEN, -.024, 20, 13)
else:                                                                    # six of them, three on top of the others
    blade(MAIN, .150, .470, 72, 40, "FRAME", -.010, .030, 10, 6)
    blade(MAIN, .170, .430, 58, 34.5, "SHELL", .010, .026, 10, 6, .005, 3, 1.2)
    blade(MAIN, .436, .468, 33.5, 31, "TRIM", .014, .026, 2, 6, .005, 1.2, 1)       # its dark tip
    blade(MAIN, .205, .450, 3.0, 2.0, "GLOW", -.002, .012, 9, 1, 0, -33.6, -19.6)
    blade(MAIN, .235, .428, 11, 7, "HULL", .021, .020, 9, 2, .005, 17, 10.5)        # a raised spine down it
    bolts(MAIN, ((.190, -20), (.418, -12.5)), .010)
    blade(BETWEEN, .150, .468, 42, 25, "FRAME", -.042, .030, 9, 4)
    blade(BETWEEN, .195, .452, 29, 17, "HULL", -.029, .022, 9, 4, .004, 1.5, 1)
    blade(BETWEEN, .225, .446, 2.8, 1.9, "GLOW", -.033, .012, 8, 1, 0, -18.4, -11)
    for r in (.300, .325, .350):
        spot = [[blade_spot(BETWEEN, r + a, 2 + b * 4.0, -.029 + z) for b in (-1, 1)] for z in (.0012, -.006) for a in (-.0055, .0055)]
        sheet(spot[:2], spot[2:], "TRIM", 0)
    bolts(BETWEEN, ((.215, 6), (.435, 5)), -.029, .0075)

# ================================================================ the hub
hx = lambda x: x + W.deep - .386
ring([(BACK - .005, .176 * K), (hx(.385), .176 * K), (hx(.395), .170 * K), (hx(.405), .170 * K), (hx(.412), .162 * K), (hx(.412), .146 * K), (hx(.404), .142 * K), (hx(.404), .128 * K), (hx(.412), .124 * K), (BACK - .005, .124 * K)], 48, "FRAME")
ring([(hx(.395), .1405 * K), (hx(.4080), .1405 * K), (hx(.4080), .1295 * K), (hx(.395), .1295 * K)], 48, "GLOW" if TIER >= 3 else "STEEL")
ring([(hx(.38), .124 * K), (hx(.418), .122 * K), (hx(.426), .114 * K), (hx(.426), .082 * K), (hx(.420), .076 * K), (hx(.38), .076 * K)], 24, "STEEL")
for i in range(2):                                                       # six bolts, and grips between them
    t = (i + .5) * tau / 6
    stud(pol(hx(.426), .098 * K, t), (0, -1, 0), .010 * FINE, .006, "FRAME", 6, True)
    arc(hx(.40), hx(.4315), .080 * K, .1175 * K, i * tau / 6 - radians(9), i * tau / 6 + radians(9), 2, "FRAME", .003 * FINE)
ring([(hx(.38), .0765 * K), (hx(.432), .072 * K), (hx(.437), .066 * K), (hx(.437), .052 * K), (hx(.428), .050 * K), (hx(.38), .050 * K)], 6, "FRAME")
ring([(hx(.42), .0505 * K), (hx(.4335), .0495 * K), (hx(.4335), .0440 * K), (hx(.42), .0430 * K)], 6, "AMBER")
ring([(hx(.38), .0435 * K), (hx(.437), .0420 * K), (hx(.440), .0380 * K), (hx(.440), .0320 * K), (hx(.430), .0300 * K), (hx(.38), .0300 * K)], 6, "FRAME")
ring([(hx(.429), .0305 * K), (hx(.4345), .0270 * K), (hx(.4365), .0)], 12, "GLOW", False)

# ================================================================ the back of it: an open cone the axle goes into
END = min(.15, HW * .3)
ring([(-HW + .0438, .548 * K), (-HW + .0058, .545 * K), (-HW - .0017, .538 * K), (-HW - .0017, .512 * K), (-HW + .0058, .503 * K), (-END - .020, .448 * K), (-END, .430 * K), (-END, .02), (-END + .015, .02), (-END + .015, .440 * K),
      (-HW + .0638, .548 * K)], 48, "FRAME")
for i in range(4):
    t = i * tau / 12 + .26
    arc(-HW + .044, -END - .005, .425 * K, .500 * K, t - radians(1.6), t + radians(1.6), 1, "FRAME", 0)
    stud(pol(-HW - .0017, .525 * K, t), (0, 1, 0), .009 * FINE, .005)
ring([(-END + .005, .335 * K), (-END - .020, .335 * K), (-END - .023, .332 * K), (-END - .023, .172 * K), (-END - .020, .169 * K), (-END + .005, .169 * K)], 48, "STEEL")
ring([(-END + .005, .160 * K), (-END - .050, .155 * K), (-END - .056, .149 * K), (-END - .056, .100 * K), (-END + .005, .100 * K)], 48, "FRAME")
count = {}
for o in part_kit.pieces:
    count[o.name.split(".")[0]] = count.get(o.name.split(".")[0], 0) + sum(len(q.vertices) - 2 for q in o.data.polygons)
print("MADE of", count)
finish(name("Tyre"), (0, 0, 0))
tyre = bpy.context.view_layer.objects.active
for i in (1, 2):                                                         # the other two thirds, only so they shade this one
    o = bpy.data.objects.new("OTHER%d" % i, tyre.data)
    bpy.context.collection.objects.link(o)
    o.parent, o.rotation_euler = tyre, (i * THIRD, 0, 0)

# ================================================================ suspension, the WH-04's or simpler
FACE, MID, JOINT = W.face, W.knuckle, W.joint
IN, UP = FACE - 1.3125, MID - .7125                                      # how far the plate's end and the knuckle's are from the WH-04's
SHOCKS = (-.078, .078) if TIER == 5 else (.075,)                         # how far forward each sits, to miss the drive shaft
SHAFT = 0.0 if TIER == 5 else -.030                                      # and that, to miss them
ONE_BAR = TIER < 3                                                       # single bars for arms


def spun(f, s, u, profile, n, mat, axis="f"):
    """Spun round a line through (f, s, u) that runs forward (f) or sideways (s)."""
    put = (lambda a, x, y: (f + a, s + x, u + y)) if axis == "f" else (lambda a, x, y: (f + x, s + a, u + y))
    lathe(profile, n, mat, place=put)


def pin(s, u, half, r=.013, f=0.0):
    """A pivot pin with a bolt head each end."""
    spun(f, s, u, [(-half, 0), (-half, r), (half, r), (half, 0)], 14, "STEEL")
    for k in (-1, 1):
        stud((f + k * half, s, u), (k, 0, 0), r * 1.55, .008)


def eye(f, s, u, half, r, mat="FRAME"):
    b = min(.004, half * .4)
    spun(f, s, u, [(-half, 0), (-half, r - b), (-half + b, r), (half - b, r), (half, r - b), (half, 0)], 18, mat)


# ---------------------------------------------------------------- the plate on the block
def slab(s0, s1, half_f, half_u, corner, mat, bevel=.004):
    hull([(a * f, s + IN, b * u) for s in (s0, s1) for a in (-1, 1) for b in (-1, 1) for f, u in ((half_f, half_u - corner), (half_f - corner, half_u))], mat, bevel)


slab(1.3125, 1.283, .248, .248, .030, "FRAME")
slab(1.290, 1.262, .240, .240, .042, "HULL", .006)
slab(1.270, 1.250, .150, .205, .030, "FRAME", .004)
HINGES = [W.lower_hinge] if TIER == 1 else [W.upper_hinge, W.lower_hinge]
for a in (-1, 1):
    for b in (-1, 1):
        stud((a * .207, 1.262 + IN, b * .207), (0, -1, 0), .014, .007, "STEEL", 6, True)
    hull([(f, s + IN, a * u) for f in (-.235, .235) for s, u in ((1.262, .060), (1.262, .095), (1.256, .065), (1.256, .090))], "TRIM", 0)
    for hinge in HINGES:                                                 # two lugs round each arm's eye
        for f in (((.064,)) if ONE_BAR else (.166, .234)):
            hull([(a * (f + w), s + IN, hinge[1] + u) for w in (-.009, .009) for s, u in ((1.265, .046), (1.265, -.046), (1.200, .034), (1.200, -.034), (1.180, .020), (1.180, -.020))], "FRAME", .003)
        if not ONE_BAR:
            pin(hinge[0], hinge[1], .038, .012, a * .200)
if ONE_BAR:
    for hinge in HINGES:
        pin(hinge[0], hinge[1], .077, .012)
for x in SHOCKS:
    for f in (x - .040, x + .040):                                       # the shock absorber's bracket
        hull([(f + w, s + IN, u) for w in (-.007, .007) for s, u in ((1.255, .235), (1.255, .120), (1.165, .217), (1.140, .205), (1.135, .180), (1.150, .160), (1.175, .155))], "FRAME", .003)
    hull([(x + a * .045, s + IN, u) for a in (-1, 1) for s, u in ((1.255, .232), (1.255, .222), (1.185, .222), (1.185, .230))], "FRAME", .002)
    pin(*W.shock_top, .048, .010, x)
slot = {1: (0,), 2: (-.020, .020)}.get(TIER, (-.040, 0, .040))            # a lit slot: longer, the higher the tier
hull([(-.118 + a * .022, s + IN, b * (u + slot[-1] - .040)) for a in (-1, 1) for b in (-1, 1) for s, u in ((1.255, .088), (1.240, .088), (1.234, .080))], "FRAME", .003)
for u in slot:
    box(-.118, 1.2335 + IN, u, (.013, .004, .030), "GLOW", 0)
spun(SHAFT, 1.255 + IN, 0, [(0, .066), (-.016, .066), (-.022, .060), (-.034, .060), (-.036, .052), (-.068, .050), (-.072, .046), (-.072, 0)], 24, "FRAME", "s")   # where the drive comes out
for i in range(6):
    t = i * tau / 6
    stud((SHAFT + .0575 * sin(t), 1.239 + IN, .0575 * cos(t)), (0, -1, 0), .006, .005)
finish(name("Plate"), (0, 0, 0))


# ---------------------------------------------------------------- the arms
def joint_end(reach):
    """Two eyes round the knuckle's."""
    for k in (1, -1):
        eye(k * .070, -reach, 0, .016, .030)
        hull([(k * f, s, u * t) for f in (.0575, .0825) for s, t in ((-reach + .075, .020), (-reach + .004, .026)) for u in (-1, 1)], "FRAME", .003)


def foot_plate(reach, thick):
    """What the shock stands on."""
    foot = -ALONG * reach
    w0, w1 = (.140, .112) if not ONE_BAR else (.118, .118)
    back = -.118 if len(SHOCKS) > 1 or not ONE_BAR else -.040
    hull([(f, s, u) for s, w in ((foot + .045, w0), (foot - .055, w1)) for f in (-w if back < -.1 else back, w) for u in (-.040, -.026)], "FRAME", .003)
    for x in SHOCKS:
        for f in (x - .038, x + .038):
            hull([(f + w, foot + s, u) for w in (-.006, .006) for s, u in ((.040, -.030), (-.040, -.030), (.022, .010), (-.022, .010), (.012, .022), (-.012, .022))], "FRAME", .003)
        pin(foot, 0, .045, .010, x)


def sunk(leg, long, mat="TRIM"):
    """A long sunken panel above and below."""
    def slots():
        for u in (-1, 1):
            hull([(f + w, s, u * t) for f, s, half in long for w in (-half, half) for t in (THICK - .005, THICK + .010)], mat, 0)
    cut(leg, slots)


def bar(piece, reach, lower):
    """A single bar, wide enough to steady the wheel by itself."""
    global THICK
    THICK = .024 if lower else .021
    eye(0, 0, 0, .052, .033)
    wide = .040 if lower and TIER == 2 else .034
    hull([(w, s, u * t) for s, half, t in ((-.022, .046, THICK * .9), (-.075, wide, THICK), (-reach + .085, wide, THICK), (-reach + .055, .078, THICK * .85)) for w in (-half, half) for u in (-1, 1)], "HULL", .005)
    sunk(part_kit.pieces[-1], [(0, -.095, .012), (0, -reach + .110, .012)])
    joint_end(reach)
    for s in (-.062, -reach + .082):
        for k in (-1, 1):
            stud((k * .023, s, THICK), (0, 0, 1), .0065, .004)
    if lower:
        foot_plate(reach, THICK)
    finish(name(piece), (0, 0, 0))


def arm(piece, reach, lower):
    """An A, open in the middle."""
    global THICK
    THICK = .024 if lower else .021
    q = reach / .4996                                                    # of the WH-04's length
    at_ = lambda s: .186 - .098 * (-s / q - .10) / .30                   # how far out each leg is
    for k in (1, -1):
        eye(k * .200, 0, 0, .0235, .033)
        hull([(k * (f + w), s, u * t) for s, f, half, t in ((-.022, .200, .021, THICK * .9), (-.10 * q, .186, .021, THICK), (-.40 * q, .088, .020, THICK), (-reach + .055, .076, .018, THICK * .85)) for w in (-half, half) for u in (-1, 1)], "HULL", .005)
        sunk(part_kit.pieces[-1], [(k * at_(-.115 * q), -.115 * q, .0095), (k * at_(-.36 * q), -.36 * q, .0090)])
        for s in (-.085 * q, -.383 * q):
            stud((k * at_(s), s, THICK), (0, 0, 1), .0075, .004)
    joint_end(reach)
    hull([(f, s, u) for f in (-.085, .085) for s in (-reach + .105, -reach + .060) for u in (-.013, .013)], "FRAME", .004)       # the tie across it
    if lower:
        foot_plate(reach, THICK)
    elif TIER == 5:                                                      # an armoured cover, standing on the legs
        top = [(-.075 * q, .150), (-.30 * q, .104), (-.36 * q, .070)]
        hull([(a * f, s, .046) for s, f in top for a in (-1, 1)] + [(a * (f + .024), s - .004, .026) for s, f in top for a in (-1, 1)], "HULL", .006)
        sunk_top = part_kit.pieces[-1]
        cut(sunk_top, lambda: [hull([(a * w, s, u) for a in (-1, 1) for s, w in ((s0, w0), (s0 - .012, w0 - .003)) for u in (.041, .060)], "TRIM", 0) for s0, w0 in ((-.150 * q, .070), (-.150 * q - .026, .063), (-.150 * q - .052, .056))])
        for a in (-1, 1):
            stud((a * .128, -.095 * q, .046), (0, 0, 1), .0085, .005, "STEEL", 6, True)
            stud((a * .074, -.330 * q, .046), (0, 0, 1), .0075, .005, "STEEL", 6, True)
            hull([(a * (at_(-.22 * q) + w), -.22 * q + s, u) for w in (-.012, .012) for s in (-.014, .014) for u in (.015, .030)], "FRAME", .002)
    else:                                                                # a hose along one leg
        tube(curve([(-.172, -.07 * q, .026), (-.150, -.16 * q, .030), (-.118, -.27 * q, .030), (-.088, -.38 * q, .028)], 4), .0065, 8, "RUBBER")
        for s, f in ((-.14 * q, -.158), (-.30 * q, -.111)):
            box(f, s, .025, (.024, .012, .016), "STEEL", .002)
    finish(name(piece), (0, 0, 0))


make = bar if ONE_BAR else arm
if TIER > 1:
    make("ArmUpper", math.dist(W.upper_hinge, W.upper_joint), False)
make("ArmLower", math.dist(W.lower_hinge, W.lower_joint), True)

# ---------------------------------------------------------------- the knuckle: holds the wheel, rides with it
J, Z = JOINT / .2175, MID - .1525                                        # its height, of the WH-04's; and where its drum starts
D = min(1.0, W.rim * .43 / .136 * .62)                                   # the drum has to fit the hole
for up in ((-1,) if TIER == 1 else (1, -1)):
    eye(0, MID, up * JOINT, .050, .030)
    pin(MID, up * JOINT, .092, .012)
for up in (1, -1):
    end = (.205 if TIER > 1 or up < 0 else .150) * J
    hull([(f, s, up * u) for f, s, u in [(a * .046, s, end) for a in (-1, 1) for s in (MID - .026, MID + .022)] + [(a * .060, s, .10 * J) for a in (-1, 1) for s in (MID - .050, MID + .016)]], "FRAME", .005)
hull([(a * f, s + UP, b * u * J) for a in (-1, 1) for b in (-1, 1) for f, s, u in ((.060, .728, .165), (.082, .722, .06), (.056, .740, .150), (.074, .740, .055))], "HULL", .005)
hull([(a * .058, s + UP, b * u * J) for a in (-1, 1) for b in (-1, 1) for s, u in ((.66, .170), (.735, .155))], "FRAME", .004)
drum = lambda ps: [(a, r * D) for a, r in ps]
spun(0, Z, 0, drum([(0, .0), (0, .128), (.006, .136), (.030, .136), (.036, .130), (.085, .130), (.092, .124), (.100, .118), (.126, .118), (.132, .110), (.132, 0)]), 36, "FRAME", "s")
spun(0, Z, 0, drum([(.030, .1395), (.034, .1425), (.052, .1425), (.056, .1395), (.056, .12), (.030, .12)]), 36, "STEEL", "s")
if TIER >= 3:
    spun(0, Z, 0, drum([(.096, .1185), (.1005, .1285), (.0915, .1285), (.090, .1185)]), 36, "GLOW", "s")      # a thin lit ring on its back edge
for i in range(10):
    t = (i + .5) * tau / 10
    stud((.126 * D * sin(t), Z + .0015, .126 * D * cos(t)), (0, -1, 0), .007 * D, .005)
E = (Z - END - .02) / .390                                               # how far it is from there into the wheel, of the WH-04's
folds = max(3, round(6 * E))
spun(0, Z, 0, [(0, .098 * D), (-.020 * E, .098 * D)] + [p for i in range(folds) for p in ((-(.028 + i * .180 / folds) * E, (.088 - i * .024 / folds) * D), (-(.028 + (i + .5) * .180 / folds) * E, (.070 - i * .024 / folds) * D))]
     + [(-.215 * E, .060 * D), (-.235 * E, .060 * D), (-.235 * E, 0)], 20, "RUBBER", "s")
spun(0, Z - .215 * E, 0, [(0, .062 * D), (-.012, .062 * D), (-.016, .050 * D), (-.200 * E - .02, .050 * D), (-.200 * E - .02, 0)], 24, "STEEL", "s")
spun(SHAFT, MID + .020, 0, [(0, .056), (.018, .056), (.026, .050), (.040, .050), (.042, .044), (.042, 0)], 24, "FRAME", "s")     # where the drive goes in
finish(name("Knuckle"), (0, 0, 0))

# ---------------------------------------------------------------- the drive shaft, laid from the plate to the knuckle
LONG = W.shaft[0] - W.shaft[1]


def boot(s, way):
    spun(SHAFT, s, 0, [(0, .0), (0, .043), (way * .010, .045), (way * .018, .045)] + [p for i in range(4) for p in ((way * (.024 + i * .016), .037 - i * .004), (way * (.031 + i * .016), .042 - i * .0045))] + [(way * .092, .023), (way * .104, .023), (way * .104, 0)], 20, "RUBBER", "s")


boot(.006, -1)
boot(-LONG - .006, 1)
spun(SHAFT, 0, 0, [(-.08, .0165), (-LONG + .08, .0165)], 16, "STEEL", "s")
spun(SHAFT, 0, 0, [(-LONG / 2 + .019, .0165), (-LONG / 2 + .015, .0215), (-LONG / 2 - .015, .0215), (-LONG / 2 - .019, .0165)], 16, "FRAME", "s")
finish(name("Shaft"), (0, 0, 0))

# ---------------------------------------------------------------- shock absorber: body from the lower arm, rod from the plate, and the spring round both
end = -(W.shock - .125)                                                  # how far up the body goes
for x in SHOCKS:
    eye(x, 0, 0, .026, .024)
    spun(x, 0, 0, [(-.018, .0), (-.018, .017), (-.034, .021), (-.044, .031), (-.066, .031), (-.072, .046), (-.076, .050), (-.084, .050), (-.087, .046), (-.087, .0305), (end + .015, .0305), (end + .010, .0335), (end + .002, .0335), (end, .031), (end, .014)], 24, "FRAME", "s")
    spun(x, 0, 0, [(-.046, .031), (-.047, .0325), (-.057, .0325), (-.058, .031)], 24, "AMBER" if TIER > 1 else "STEEL", "s")
    for i in range(5):                                                   # thread for setting the spring's height
        spun(x, 0, 0, [(-.092 - i * .009, .0300), (-.094 - i * .009, .0332), (-.097 - i * .009, .0332), (-.099 - i * .009, .0300)], 20, "STEEL", "s")
finish(name("ShockBody"), (0, 0, 0))
for x in SHOCKS:
    eye(x, 0, 0, .026, .024)
    spun(x, 0, 0, [(-.014, .0), (-.014, .020), (-.020, .046), (-.024, .050), (-.033, .050), (-.036, .046), (-.036, .014)], 24, "FRAME", "s")
    spun(x, 0, 0, [(-.030, .0145), (-W.shock + .105, .0145), (-W.shock + .105, 0)], 18, "STEEL", "s")
finish(name("ShockRod"), (0, 0, 0))

print("SPRING %.4f, shock %.4f" % (W.spring, W.shock))
turns, per, wire, wide = 6.5 * W.spring / .3319, 14, .0085, .0395
steps = int(turns * per)
for x in SHOCKS:
    bm, loops = bmesh.new(), []
    for i in range(steps + 1):
        s = i / steps
        flat = min(max((s * turns - .6) / (turns - 1.2), 0), 1)          # its ends lie flat on their seats
        a = -wire - flat * (W.spring - 2 * wire)
        t = s * turns * tau
        o = Vector((sin(t), 0, cos(t)))
        loops.append([bm.verts.new(at(Vector((x, a, 0)) + o * (wide + wire * cos(q * tau / 6)) + Vector((0, wire * sin(q * tau / 6), 0)))) for q in range(6)])
    for a, b in zip(loops, loops[1:]):
        for q in range(6):
            bm.faces.new((a[q], a[(q + 1) % 6], b[(q + 1) % 6], b[q]))
    bm.faces.new(loops[0])
    bm.faces.new(loops[-1])
    mesh(bm, "STEEL")
finish(name("Spring"), (0, 0, 0))
save("wheel%d.blend" % TIER)
