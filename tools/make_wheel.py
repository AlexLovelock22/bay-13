"""Builds the wheel (WH-04) from scratch -> art/wheel.blend: a third of the tyre and rim, and the suspension in the pieces that move.

    blender -b --python tools/make_wheel.py                     the model (REPLACES art/wheel.blend)
    python tools/wheel_markings.py                              its lettering and panel lines
    blender -b art/wheel.blend --python tools/bake_part.py -- wheel   its textures -> parts/wheel_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"     into parts/parts.glb

To change the model by hand, edit the .blend and run only the last two.

Sizes are RC26's: 0.75 m radius, the block's face 1.3125 m from the tyre's middle, and nothing near the block reaches
past it (0.25 m up or down). side: - is out, where the rim shows; + is in, towards the block. The tyre repeats every
third of a turn, so only a third is made and painted, and make_parts.py puts three together.
The swinging pieces have their origin on their pivot and lie towards -side; RCRobot.pose_suspension lays them in place.
"""
import bisect, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *
from math import sin, cos, pi, radians, tau

THIRD = tau / 3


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


# ---------------------------------------------------------------- the tyre's outline, from RC26's make_wheel.py
R = .75
HW = .725
HALF = [(HW - .025, .715), (HW, .76), (HW, .835), (HW - .035, .89), (HW - .14, .916), (.45, .927)]
DENSE = [Vector((x * R, r * R)) for x, r, _ in curve([(x, r, 0) for x, r in HALF] + [(0, .93, 0)] + [(-x, r, 0) for x, r in reversed(HALF)], 24)]
CUM = [0.0]
for a, b in zip(DENSE, DENSE[1:]):
    CUM.append(CUM[-1] + (b - a).length)
N_TREAD = 12
SWEEP, L, H = .6, .37, .0525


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
    return SWEEP * abs(u)


ring([(p.x, p.y) for p, _ in (skin(1 - i / 9) for i in range(19))], 48, "RUBBER", False)
for k in range(N_TREAD // 3):
    # Each block is two steps high, with the top one smaller: a crisp edge that catches the light.
    for inset, h, low in ((0, H - .006, -.015), (.052, H, H - .012)):
        e = inset * .55
        v = L - inset
        tread([(-.22 + e, c(.22 - e) - v, c(.22 - e) + v, h), (0, -v, v, h), (.22 - e, c(.22 - e) - v, c(.22 - e) + v, h)], "RUBBER", k, 1, low, bevel=.0045 if not inset else .0025)
        for side in (1, -1):
            tread([(.27 + e, .5 + c(.27 + e) - v, .5 + c(.27 + e) + v, h), (.54 - e, .5 + c(.54 - e) - v, .5 + c(.54 - e) + v, h)], "RUBBER", k, side, low, bevel=.0045 if not inset else .0025)
    for side in (1, -1):
        if (k + (side < 0)) % 2 == 0:                                    # an armour plate, on a dark bracket that grips the tyre
            tread([(.585, c(.585) - L, c(.585) + L, .030), (.78, c(.78) - L, c(.78) + L, .028), (.955, c(.955) - .19, c(.955) + L, .013)], "FRAME", k, side, step=.07, bevel=.003)
            g = .035
            tread([(.60, c(.60) - L + g, c(.60) + L - g, .0440), (.78, c(.78) - L + g, c(.78) + L - g, .0395), (.935, c(.935) - .16 + g, c(.935) + L - g, .021)], "HULL", k, side, .010, 3, step=.045, bevel=.0045)
            for u, f, h in ((.645, -.23, .0405), (.645, .23, .0405), (.895, -.02, .0235), (.895, .23, .0235)):
                stud(*on_tyre(u * side, c(u) + f, h, k), .0105, .005, "STEEL", 6, True)
        else:                                                            # a rubber lug, with a raised middle down the side
            tread([(.59, c(.59) - L, c(.59) + L, H - .006), (.78, c(.78) - L, c(.78) + L, H * .9 - .006), (.95, c(.95) - .18, c(.95) + L, .016)], "RUBBER", k, side, step=.07, bevel=.0045)
            tread([(.615, c(.615) - L + .05, c(.615) + L - .05, H), (.78, c(.78) - L + .05, c(.78) + L - .05, H * .9), (.925, c(.925) - .10, c(.925) + L - .05, .0215)], "RUBBER", k, side, .008, step=.07, bevel=.0025)

# ---------------------------------------------------------------- rim: a lit ring in a dark channel, a deep barrel, and works at the bottom of it
ring([(.500, .548), (.541, .545), (.5475, .538), (.5475, .525), (.541, .5205), (.527, .5205), (.527, .4855), (.541, .4855), (.5445, .481), (.5445, .473), (.536, .466), (.225, .428), (.225, .548)], 72, "FRAME")
ring([(.5475, .5355), (.5500, .5330), (.5500, .5290), (.5475, .5265), (.540, .5265), (.540, .5355)], 72, "STEEL")
for i in range(4):
    t = (i + .5) * tau / 12
    arc(.520, .5325, .4915, .5145, t - radians(11.2), t + radians(11.2), 5, "GLOW", 0)
    for k in (-1, 1):                                                    # what holds each light in
        arc(.520, .5385, .4875, .5185, t + k * radians(11.9) - radians(.6), t + k * radians(11.9) + radians(.6), 1, "STEEL", 0)
    e = i * tau / 12 + radians(.001)
    arc(.520, .5455, .4835, .5225, e - radians(2.3), e + radians(2.3), 1, "FRAME", .003)
    stud(pol(.5455, .503, e), (0, -1, 0), .0085, .0045)
    arc(.26, .395, .395, .452, e - radians(1.6), e + radians(1.6), 1, "FRAME", 0)          # ribs up the barrel
ring([(.225, .02), (.225, .435), (.215, .435), (.215, .02)], 48, "TRIM")
ring([(.225, .345), (.249, .345), (.252, .342), (.252, .262), (.249, .259), (.225, .259)], 48, "STEEL")    # the brake disc
ring([(.225, .418), (.243, .418), (.246, .415), (.246, .405), (.238, .402), (.238, .383), (.246, .380), (.246, .370), (.243, .367), (.225, .367)], 48, "FRAME")
ring([(.230, .400), (.2425, .400), (.2425, .385), (.230, .385)], 48, "GLOW")
for i in range(8):
    t = (i + .5) * tau / 24
    arc(.245, .2545, .276, .328, t - radians(1.1), t + radians(1.1), 1, "TRIM", 0)
for i in range(4):
    t = i * tau / 12 + .13
    arc(.22, .262, .176, .250, t - radians(5), t + radians(5), 1, "FRAME", .004)


def dish(r):
    t = min(max((r / R - .15) / .46, 0), 1)
    return R * (.515 + .14 * t ** 1.5)


def blade(t0, start, end, wide0, wide1, mat, up, thick, n=8, nth=5, bevel=.004, shift0=0.0, shift1=0.0):
    """A swept blade on the rim's dish, from one radius to another, wide0 to wide1 degrees across."""
    grids = [[], []]
    for i in range(n + 1):
        s = i / n
        r = start + (end - start) * s
        at_ = (r - .165) / (.455 - .165)
        mid = t0 - .62 * max(at_, 0) ** 1.35 + radians(shift0 + (shift1 - shift0) * s)
        half = radians(wide0 + (wide1 - wide0) * s ** .9) / 2
        for g, x in zip(grids, (dish(r) + up, dish(r) + up - thick)):
            g.append([pol(x, r, mid - half + 2 * half * j / nth) for j in range(nth + 1)])
    sheet(*grids, mat, bevel, False)


def blade_spot(t0, r, across, up):
    at_ = (r - .165) / .29
    return pol(dish(r) + up, r, t0 - .62 * max(at_, 0) ** 1.35 + radians(across))


MAIN, SMALL = radians(52), radians(-14)                                  # tools/wheel_markings.py has MAIN too
blade(MAIN, .150, .462, 74, 42, "FRAME", -.010, .030)                    # dark underlayer, then the white armour on it
blade(MAIN, .170, .448, 62, 37, "SHELL", .004, .022, 9, 6, .004, 2.5, 1)
blade(MAIN, .205, .440, 2.6, 1.6, "GLOW", -.004, .010, 7, 1, 0, -34.2, -19.2)   # a light down its trailing edge
for r, a in ((.188, -20), (.188, 24), (.430, -14), (.430, 15)):
    stud(blade_spot(MAIN, r, a + (2.5 if r < .3 else 1), .004), (0, -1, 0), .0085, .0045, "STEEL", 6, True)
blade(MAIN + SMALL - radians(46), .150, .462, 22, 15, "FRAME", -.022, .030, 8, 3)   # a dark arm between each pair
for r in (.235, .290, .345):
    spot = [[blade_spot(MAIN + SMALL - radians(46), r + a, b * (4.6 - r * 4), -.022 + up) for b in (-1, 1)] for up in (.0035, -.004) for a in (-.018, .018)]
    sheet(spot[:2], spot[2:], "STEEL" if r == .290 else "TRIM", .002)
stud(blade_spot(MAIN + SMALL - radians(46), .425, 0, -.022), (0, -1, 0), .009, .005)

# ---------------------------------------------------------------- hub
ring([(.22, .176), (.385, .176), (.395, .170), (.405, .170), (.412, .162), (.412, .146), (.404, .142), (.404, .128), (.412, .124), (.22, .124)], 48, "FRAME")
ring([(.395, .1405), (.4080, .1405), (.4080, .1295), (.395, .1295)], 48, "GLOW")
ring([(.38, .124), (.418, .122), (.426, .114), (.426, .082), (.420, .076), (.38, .076)], 24, "STEEL")
for i in range(2):                                                       # six bolts, and grips between them
    t = (i + .5) * tau / 6
    stud(pol(.426, .098, t), (0, -1, 0), .010, .006, "FRAME", 6, True)
    arc(.40, .4315, .080, .1175, i * tau / 6 - radians(9), i * tau / 6 + radians(9), 2, "FRAME", .003)
ring([(.38, .0765), (.432, .072), (.437, .066), (.437, .052), (.428, .050), (.38, .050)], 6, "FRAME")
ring([(.42, .0505), (.4335, .0495), (.4335, .0440), (.42, .0430)], 6, "AMBER")
ring([(.38, .0435), (.437, .0420), (.440, .0380), (.440, .0320), (.430, .0300), (.38, .0300)], 6, "FRAME")
ring([(.429, .0305), (.4345, .0270), (.4365, .0)], 12, "GLOW", False)

# ---------------------------------------------------------------- the back of it: an open cone the axle goes into
ring([(-.500, .548), (-.538, .545), (-.5455, .538), (-.5455, .512), (-.538, .503), (-.170, .448), (-.150, .430), (-.150, .02), (-.135, .02), (-.135, .440), (-.480, .548)], 48, "FRAME")
for i in range(4):
    t = i * tau / 12 + .26
    arc(-.500, -.155, .425, .500, t - radians(1.6), t + radians(1.6), 1, "FRAME", 0)
    stud(pol(-.5455, .525, t), (0, 1, 0), .009, .005)
ring([(-.145, .335), (-.170, .335), (-.173, .332), (-.173, .172), (-.170, .169), (-.145, .169)], 48, "STEEL")
ring([(-.145, .160), (-.200, .155), (-.206, .149), (-.206, .100), (-.145, .100)], 48, "FRAME")
count = {}
for o in part_kit.pieces:
    count[o.name.split(".")[0]] = count.get(o.name.split(".")[0], 0) + sum(len(q.vertices) - 2 for q in o.data.polygons)
print("MADE of", count)
finish("WheelTyre", (0, 0, 0))
tyre = bpy.context.view_layer.objects.active
for i in (1, 2):                                                         # the other two thirds, only so they shade this one
    o = bpy.data.objects.new("OTHER%d" % i, tyre.data)
    bpy.context.collection.objects.link(o)
    o.parent, o.rotation_euler = tyre, (i * THIRD, 0, 0)

# ================================================================ suspension. Pivots as in RCRobot (side, up)
UPPER_HINGE, UPPER_JOINT = (1.2075, .15), (.7125, .2175)
LOWER_HINGE, LOWER_JOINT = (1.2075, -.1725), (.7125, -.2175)
SHOCK_TOP, SHOCK_ALONG, SHOCK = (1.165, .185), .58, .075                 # the last: how far forward it sits, to miss the drive shaft
SHAFT = -.030
FACE = 1.3125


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
    hull([(a * f, s, b * u) for s in (s0, s1) for a in (-1, 1) for b in (-1, 1) for f, u in ((half_f, half_u - corner), (half_f - corner, half_u))], mat, bevel)


slab(FACE, 1.283, .248, .248, .030, "FRAME")
slab(1.290, 1.262, .240, .240, .042, "HULL", .006)
slab(1.270, 1.250, .150, .205, .030, "FRAME", .004)
for a in (-1, 1):
    for b in (-1, 1):
        stud((a * .207, 1.262, b * .207), (0, -1, 0), .014, .007, "STEEL", 6, True)
    hull([(f, s, a * u) for f in (-.235, .235) for s, u in ((1.262, .060), (1.262, .095), (1.256, .065), (1.256, .090))], "TRIM", 0)
    for hinge in (UPPER_HINGE, LOWER_HINGE):                             # two lugs round each arm's eye
        for f in (.166, .234):
            hull([(a * (f + w), s, hinge[1] + u) for w in (-.009, .009) for s, u in ((1.265, .046), (1.265, -.046), (1.200, .034), (1.200, -.034), (1.180, .020), (1.180, -.020))], "FRAME", .003)
        pin(hinge[0], hinge[1], .038, .012, a * .200)
for f in (SHOCK - .040, SHOCK + .040):                                   # the shock absorber's bracket
    hull([(f + w, s, u) for w in (-.007, .007) for s, u in ((1.255, .235), (1.255, .120), (1.165, .217), (1.140, .205), (1.135, .180), (1.150, .160), (1.175, .155))], "FRAME", .003)
hull([(SHOCK + a * .045, s, u) for a in (-1, 1) for s, u in ((1.255, .232), (1.255, .222), (1.185, .222), (1.185, .230))], "FRAME", .002)
pin(*SHOCK_TOP, .048, .010, SHOCK)
hull([(-.118 + a * .022, s, b * u) for a in (-1, 1) for b in (-1, 1) for s, u in ((1.255, .088), (1.240, .088), (1.234, .080))], "FRAME", .003)   # a lit slot
for u in (-.040, 0, .040):
    box(-.118, 1.2335, u, (.013, .004, .030), "GLOW", 0)
spun(SHAFT, 1.255, 0, [(0, .066), (-.016, .066), (-.022, .060), (-.034, .060), (-.036, .052), (-.068, .050), (-.072, .046), (-.072, 0)], 24, "FRAME", "s")   # where the drive comes out
for i in range(6):
    t = i * tau / 6
    stud((SHAFT + .0575 * sin(t), 1.239, .0575 * cos(t)), (0, -1, 0), .006, .005)
finish("WheelPlate", (0, 0, 0))


# ---------------------------------------------------------------- the arms: an A each, open in the middle
def arm(name, reach, lower):
    thick = .024 if lower else .021
    for k in (1, -1):
        eye(k * .200, 0, 0, .0235, .033)
        hull([(k * (f + w), s, u * t) for s, f, half, t in ((-.022, .200, .021, thick * .9), (-.10, .186, .021, thick), (-.40, .088, .020, thick), (-.445, .076, .018, thick * .85)) for w in (-half, half) for u in (-1, 1)], "HULL", .005)
        leg = part_kit.pieces[-1]
        def slots():
            for u in (-1, 1):                                            # a long sunken panel above and below
                hull([(k * (f + w), s, u * t) for s, f, half in ((-.105, .1825, .0095), (-.36, .1010, .0090)) for w in (-half, half) for t in (thick - .005, thick + .01)], "TRIM", 0)
        cut(leg, slots)
        eye(k * .070, -reach, 0, .016, .030)
        hull([(k * f, s, u * t) for f in (.0575, .0825) for s, t in ((-.425, .020), (-reach + .004, .026)) for u in (-1, 1)], "FRAME", .003)
        for s in (-.085, -.378):
            f = .2 - (.112 / .378) * (abs(s) - .022) + .0
            stud((k * f, s, thick), (0, 0, 1), .0075, .004)
    hull([(f, s, u) for f in (-.085, .085) for s in (-.395, -.440) for u in (-.013, .013)], "FRAME", .004)       # the ties across it
    if lower:
        foot = -SHOCK_ALONG * reach
        hull([(f, s, u) for s, w in ((foot + .045, .140), (foot - .055, .112)) for f in (-w, w) for u in (-.040, -.026)], "FRAME", .003)
        for f in (SHOCK - .038, SHOCK + .038):
            hull([(f + w, foot + s, u) for w in (-.006, .006) for s, u in ((.040, -.030), (-.040, -.030), (.022, .010), (-.022, .010), (.012, .022), (-.012, .022))], "FRAME", .003)
        pin(foot, 0, .045, .010, SHOCK)
    else:
        tube(curve([(-.172, -.07, .026), (-.150, -.16, .030), (-.118, -.27, .030), (-.088, -.38, .028)], 4), .0065, 8, "RUBBER")
        for s, f in ((-.14, -.158), (-.30, -.111)):
            box(f, s, .025, (.024, .012, .016), "STEEL", .002)
    finish(name, (0, 0, 0))


def apart(a, b):
    return math.dist(a, b)


arm("WheelArmUpper", apart(UPPER_HINGE, UPPER_JOINT), False)
arm("WheelArmLower", apart(LOWER_HINGE, LOWER_JOINT), True)

# ---------------------------------------------------------------- the knuckle: holds the wheel, rides with it
mid = .7125
for joint in (UPPER_JOINT, LOWER_JOINT):
    up = 1 if joint[1] > 0 else -1
    eye(0, mid, joint[1], .050, .030)
    pin(mid, joint[1], .092, .012)
    hull([(f, s, up * u) for f, s, u in [(a * .046, s, .205) for a in (-1, 1) for s in (mid - .026, mid + .022)] + [(a * .060, s, .10) for a in (-1, 1) for s in (mid - .050, mid + .016)]], "FRAME", .005)
hull([(a * f, s, b * u) for a in (-1, 1) for b in (-1, 1) for f, s, u in ((.060, .728, .165), (.082, .722, .06), (.056, .740, .150), (.074, .740, .055))], "HULL", .005)
hull([(a * .058, s, b * u) for a in (-1, 1) for b in (-1, 1) for s, u in ((.66, .170), (.735, .155))], "FRAME", .004)
spun(0, .56, 0, [(0, .0), (0, .128), (.006, .136), (.030, .136), (.036, .130), (.085, .130), (.092, .124), (.100, .118), (.126, .118), (.132, .110), (.132, 0)], 36, "FRAME", "s")
spun(0, .56, 0, [(.030, .1395), (.034, .1425), (.052, .1425), (.056, .1395), (.056, .12), (.030, .12)], 36, "STEEL", "s")
spun(0, .56, 0, [(.096, .1185), (.1005, .1285), (.0915, .1285), (.090, .1185)], 36, "GLOW", "s")      # a thin lit ring on its back edge
for i in range(10):
    t = (i + .5) * tau / 10
    stud((.126 * sin(t), .5615, .126 * cos(t)), (0, -1, 0), .007, .005)
spun(0, .56, 0, [(0, .098), (-.020, .098)] + [p for i in range(6) for p in ((-.028 - i * .030, .088 - i * .004), (-.043 - i * .030, .070 - i * .004))] + [(-.215, .060), (-.235, .060), (-.235, 0)], 20, "RUBBER", "s")
spun(0, .345, 0, [(0, .062), (-.012, .062), (-.016, .050), (-.200, .050), (-.215, .044), (-.296, .044), (-.296, 0)], 24, "STEEL", "s")
spun(SHAFT, mid + .020, 0, [(0, .056), (.018, .056), (.026, .050), (.040, .050), (.042, .044), (.042, 0)], 24, "FRAME", "s")     # where the drive goes in
finish("WheelKnuckle", (0, 0, 0))

# ---------------------------------------------------------------- the drive shaft, laid from the plate to the knuckle
LONG = 1.178 - .760
def boot(s, way):
    spun(SHAFT, s, 0, [(0, .0), (0, .043), (way * .010, .045), (way * .018, .045)] + [p for i in range(4) for p in ((way * (.024 + i * .016), .037 - i * .004), (way * (.031 + i * .016), .042 - i * .0045))] + [(way * .092, .023), (way * .104, .023), (way * .104, 0)], 20, "RUBBER", "s")
boot(.006, -1)
boot(-LONG - .006, 1)
spun(SHAFT, 0, 0, [(-.08, .0165), (-LONG + .08, .0165)], 16, "STEEL", "s")
spun(SHAFT, 0, 0, [(-.190, .0165), (-.194, .0215), (-.224, .0215), (-.228, .0165)], 16, "FRAME", "s")
finish("WheelShaft", (0, 0, 0))

# ---------------------------------------------------------------- shock absorber: body from the lower arm, rod from the plate, and the spring round both
eye(SHOCK, 0, 0, .026, .024)
spun(SHOCK, 0, 0, [(-.018, .0), (-.018, .017), (-.034, .021), (-.044, .031), (-.066, .031), (-.072, .046), (-.076, .050), (-.084, .050), (-.087, .046), (-.087, .0305), (-.315, .0305), (-.320, .0335), (-.328, .0335), (-.330, .031), (-.330, .014)], 24, "FRAME", "s")
spun(SHOCK, 0, 0, [(-.046, .031), (-.047, .0325), (-.057, .0325), (-.058, .031)], 24, "AMBER", "s")
for i in range(5):                                                       # thread for setting the spring's height
    spun(SHOCK, 0, 0, [(-.092 - i * .009, .0300), (-.094 - i * .009, .0332), (-.097 - i * .009, .0332), (-.099 - i * .009, .0300)], 20, "STEEL", "s")
finish("WheelShockBody", (0, 0, 0))
eye(SHOCK, 0, 0, .026, .024)
spun(SHOCK, 0, 0, [(-.014, .0), (-.014, .020), (-.020, .046), (-.024, .050), (-.033, .050), (-.036, .046), (-.036, .014)], 24, "FRAME", "s")
spun(SHOCK, 0, 0, [(-.030, .0145), (-.350, .0145), (-.350, 0)], 18, "STEEL", "s")
finish("WheelShockRod", (0, 0, 0))

FOOT = [a + (b - a) * SHOCK_ALONG for a, b in zip(LOWER_HINGE, LOWER_JOINT)]
long = apart(FOOT, SHOCK_TOP) - .087 - .036                              # RCRobot.SPRING_LENGTH
print("SPRING %.4f, shock %.4f" % (long, apart(FOOT, SHOCK_TOP)))
bm = bmesh.new()
turns, per, wire, wide, loops = 6.5, 14, .0085, .0395, []
steps = int(turns * per)
for i in range(steps + 1):
    s = i / steps
    flat = min(max((s * turns - .6) / (turns - 1.2), 0), 1)              # its ends lie flat on their seats
    a = -wire - flat * (long - 2 * wire)
    t = s * turns * tau
    out = Vector((sin(t), 0, cos(t)))
    loops.append([bm.verts.new(at(Vector((SHOCK, a, 0)) + out * (wide + wire * cos(q * tau / 6)) + Vector((0, wire * sin(q * tau / 6), 0)))) for q in range(6)])
for a, b in zip(loops, loops[1:]):
    for q in range(6):
        bm.faces.new((a[q], a[(q + 1) % 6], b[(q + 1) % 6], b[q]))
bm.faces.new(loops[0])
bm.faces.new(loops[-1])
mesh(bm, "STEEL")
finish("WheelSpring", (0, 0, 0))
save("wheel.blend")
