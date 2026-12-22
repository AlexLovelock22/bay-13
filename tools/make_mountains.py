"""Shapes the mountains round the maps -> maps/<map>.mountains and maps/textures/<map>_mountains.png.

    godot --headless --path . -s tools/dump_mountains.gd -- <folder>
    python tools/make_mountains.py <folder>          (needs numpy; REPLACES them)

RCRiver.ground's mountains are smooth and far too steep. Here their slopes are brought down to what rock stands at, and water
runs off them for a while and cuts ridges and gullies. The first file is how much higher or lower that makes them, for RCRiver._mountain_mesh:
768 x 768 metres in 16 bits over 12 km, zlib. The picture's finer than the mesh, for maps/far_hills.gdshader: which way the land faces, x and z, how much of
it the sun gets to, and how much snow lies there.
"""
import math, os, struct, sys, zlib
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REACH, SMALL, BIG, END = 6000.0, 768, 1536, 510.0
SUN = np.array((0.3346, 0.7431, -0.5795))                                 # the way to it: maps/haze.gdshaderinc


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def resize(a, n):
    """To n x n, smoothly."""
    m = a.shape[0]
    at = np.clip((np.arange(n) + .5) * m / n - .5, 0, m - 1)
    i = np.minimum(at.astype(int), m - 2)
    f = (at - i).astype(np.float32)
    a = a[i] * (1 - f)[:, None] + a[i + 1] * f[:, None]
    return a[:, i] * (1 - f) + a[:, i + 1] * f


def blur(a, r):
    for axis in (0, 1):
        for _ in range(3):
            k = 2 * r + 1
            p = np.concatenate([np.repeat(np.take(a, [0], axis), r + 1, axis), a, np.repeat(np.take(a, [-1], axis), r, axis)], axis).cumsum(axis, dtype=np.float64)
            a = ((np.take(p, range(k, p.shape[axis]), axis) - np.take(p, range(0, p.shape[axis] - k), axis)) / k).astype(np.float32)
    return a


def rough(n, metres, seed):
    """Smooth noise from -1 to 1, its lumps that far apart."""
    m = max(4, int(2 * REACH / metres))
    a = np.random.default_rng(seed).uniform(-1, 1, (m, m)).astype(np.float32)
    return blur(resize(a, n), max(1, n // m // 3))


NEAR = [(dy, dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dy or dx]


def moved(a, dy, dx):
    return np.pad(a, 1, mode="edge")[1 + dy:1 + dy + a.shape[0], 1 + dx:1 + dx + a.shape[1]]


def stand(h, slope, cell, rounds):
    """Brings down what's steeper than it can stand."""
    for _ in range(rounds):
        for dy, dx in NEAR:
            h = np.minimum(h, moved(h, dy, dx) + slope * cell * math.hypot(dy, dx))
    return h


def rain(h, cell, rounds, cuts, slope, dice):
    """Water runs down the steepest way from everywhere, and cuts more the more of it there is."""
    n = h.shape[0]
    index = np.arange(n * n).reshape(n, n)
    soft = np.clip(1 + 1.5 * rough(n, 420, 30) + 1.1 * rough(n, 150, 31), .12, 2.4)  # so its gullies aren't all alike
    for turn in range(rounds):
        best, to = np.zeros_like(h), index.copy()
        for dy, dx in NEAR:
            fall = (h - moved(h, dy, dx)) / (cell * math.hypot(dy, dx)) * dice.uniform(.75, 1.25, h.shape).astype(np.float32)
            down = fall > best
            best = np.where(down, fall, best)
            to = np.where(down, moved(index, dy, dx), to)
        ends = to == index
        water, way = np.ones(n * n), to.ravel().copy()
        way[ends.ravel()] = n * n                                         # out of it
        for _ in range(11):                                               # twice as far down each time
            water = water + np.bincount(way, water, n * n + 1)[:-1]
            way = np.append(way, n * n)[way]
        below = h.ravel()[to]
        cut = cuts * soft * np.sqrt(water.reshape(n, n) * cell * cell) * np.minimum(best, 1.2)
        h = np.where(ends, h, np.maximum(h - cut, below + (h - below) * .25)).astype(np.float32)
        h = stand(h, slope, cell, 1)
    return h


def shape(name, folder):
    dice = np.random.default_rng(4)
    was = np.fromfile(os.path.join(folder, name + "_land.f32"), np.float32).reshape(SMALL, SMALL)
    at = (np.arange(SMALL) + .5 - SMALL / 2) * 2 * REACH / SMALL
    x, z = np.meshgrid(at, at)
    past = np.hypot(x - np.clip(x, -END, END), z - np.clip(z, -END, END))
    ours = step(500, 1150, past) * step(70, 190, blur(was, 3))            # not the hills by the map, nor the river's gorge
    n = SMALL // 2
    high = blur(was, 5)
    h = resize(high, n)
    tall = step(150, 600, h)
    h = h + tall * (rough(n, 700, 1) * 130 + rough(n, 330, 2) * 95 + rough(n, 160, 3) * 28)
    for size, rounds, cuts in ((n, 70, .012), (SMALL, 45, .009), (BIG, 22, .006)):
        cell = 2 * REACH / size
        if h.shape[0] != size:
            h = resize(h, size) + step(150, 600, resize(high, size)) * rough(size, cell * 7, size) * cell * .45
        slope = 1.0 + .32 * rough(size, 520, 9) + .22 * rough(size, 170, 10)  # some rock stands steeper
        h = stand(h, slope, cell, 60 if size == n else 12)
        h = rain(h, cell, rounds, cuts, slope, dice)
    fine = h = h + np.maximum(h - 140, 0) * step(140, 420, h) * .6           # taller, to show over the cliffs
    h = h.reshape(SMALL, 2, SMALL, 2).mean((1, 3))
    more = (h - was) * ours
    land = resize(was, BIG) * (1 - resize(ours, BIG)) + fine * resize(ours, BIG)
    raw = np.clip(np.round(more), -32000, 32000).astype("<i2").tobytes()
    open(os.path.join(ROOT, "maps", name + ".mountains"), "wb").write(zlib.compress(raw, 9))

    cell = 2 * REACH / BIG
    dz, dx = np.gradient(land, cell)
    long = np.sqrt(1 + dx * dx + dz * dz)
    lit = np.ones_like(land)                                              # shade: walk towards the sun
    flat = math.hypot(SUN[0], SUN[2])
    ys, xs = np.mgrid[0:BIG, 0:BIG]
    for k in range(1, 90):
        far = k * 1.6 * (1 + k * .012)
        i, j = np.clip((xs + SUN[0] / flat * far).astype(int), 0, BIG - 1), np.clip((ys + SUN[2] / flat * far).astype(int), 0, BIG - 1)
        over = land + far * cell * SUN[1] / flat - land[j, i]
        lit = np.minimum(lit, step(-6, 6 + far * .5, over))
    hollow = blur(land, 5) - land                                         # above 0 in gullies
    cold = land + rough(BIG, 900, 20) * 90 + rough(BIG, 120, 21) * 45 + hollow * 5 + (-SUN[0] * dx - SUN[2] * dz) * -60
    snow = step(400, 700, cold) * (1 - step(1.25, 2.05, np.hypot(dx, dz) + rough(BIG, 60, 22) * .18 - hollow * .02))
    look = np.stack([-dx / long * .5 + .5, -dz / long * .5 + .5, lit, snow], 2)
    rows = b"".join(b"\0" + r.tobytes() for r in np.clip(look * 255 + .5, 0, 255).astype(np.uint8))
    part = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    open(os.path.join(ROOT, "maps", "textures", name + "_mountains.png"), "wb").write(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", BIG, BIG, 8, 6, 0, 0, 0)) + part(b"IDAT", zlib.compress(rows, 7)) + part(b"IEND", b""))
    print("MADE", name, "highest", int(was.max()), "->", int(land.max()), "steepest", round(math.degrees(math.atan(np.percentile(np.hypot(dx, dz), 99.5)))), "snow", round(float(snow.mean()), 3), len(raw), flush=True)


for one in ("yard", "river"):
    if len(sys.argv) < 3 or one in sys.argv[2:]:
        shape(one, sys.argv[1])
