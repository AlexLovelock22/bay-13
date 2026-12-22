"""Presses wheels into the breaker's yard's dirt roads -> maps/textures/yard_roads.png, which maps/canyon.gdshader lays over the ground.

    "<Blender>/5.0/python/bin/python.exe" tools/make_yard_roads.py        (needs numpy, which Blender's python has)

The roads are build/yard.gd's ROADS, with their corners rounded off as tools/build_canyon.gd does it, so run this again when they
change. One picture for the whole yard, 640 m across. Red and green: which way the dirt faces, east and south. Blue: how light it is,
dark down in the ruts and pale on the ridges. Alpha: how wet it is, half for damp, and 1 for a puddle.
"""
import os, re, struct, zlib
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ACROSS, WIDE = 4096, 640.0
PX = WIDE / ACROSS
rng = np.random.default_rng(12)


def roads():
    text = open(os.path.join(ROOT, "build", "yard.gd"), encoding="utf8").read()
    points = lambda s: [(float(a), float(b)) for a, b in re.findall(r"Vector2\((-?[\d.]+), (-?[\d.]+)\)", s)]
    first = points(re.search(r"const ROAD := \[(.*?)\]\r?\n", text, re.S)[1])
    rest = re.search(r"const ROADS := \[(.*?)\n\]", text, re.S)[1]
    every = [first] + [points(line) for line in rest.split("\n") if "Vector2" in line]
    for side in (1, -1):
        for road in every:
            p = np.array([(x * side, y) for x, y in road])
            for _ in range(3):
                q = [p[0]]
                for a, b in zip(p, p[1:]):
                    q += [a * .75 + b * .25, a * .25 + b * .75]
                p = np.array(q + [p[-1]])
            yield p


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise1(seed, x):
    g = np.random.default_rng(seed).uniform(-1, 1, 512)
    i = np.floor(x).astype(int)
    f = smooth(0, 1, x - i)
    return g[i % 512] * (1 - f) + g[(i + 1) % 512] * f


def noise2(seed, x, y):
    g = np.random.default_rng(seed).uniform(-1, 1, (256, 256)).astype(np.float32)
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    f, h = smooth(0, 1, x - i), smooth(0, 1, y - j)
    i0, i1, j0, j1 = i % 256, (i + 1) % 256, j % 256, (j + 1) % 256
    return (g[j0, i0] * (1 - f) + g[j0, i1] * f) * (1 - h) + (g[j1, i0] * (1 - f) + g[j1, i1] * f) * h


high = np.zeros((ACROSS, ACROSS), np.float32)
wet = np.zeros((ACROSS, ACROSS), np.float32)
for r, road in enumerate(roads()):
    near = np.full((ACROSS, ACROSS), 99, np.float32)                      # how far to the side of it, and how far along
    along = np.zeros((ACROSS, ACROSS), np.float32)
    gone = 0.0
    for a, b in zip(road, road[1:]):
        long = np.hypot(*(b - a))
        lo, hi = np.minimum(a, b) - 10, np.maximum(a, b) + 10
        x0, y0 = np.clip(((lo + WIDE / 2) / PX).astype(int), 0, ACROSS)
        x1, y1 = np.clip(((hi + WIDE / 2) / PX).astype(int), 0, ACROSS)
        x = (np.arange(x0, x1) + .5) * PX - WIDE / 2
        y = ((np.arange(y0, y1) + .5) * PX - WIDE / 2)[:, None]
        d = (b - a) / long
        s = np.clip((x - a[0]) * d[0] + (y - a[1]) * d[1], 0, long)
        t = (x - a[0]) * -d[1] + (y - a[1]) * d[0]
        far = np.hypot(x - a[0] - d[0] * s, y - a[1] - d[1] * s)
        here = near[y0:y1, x0:x1]
        nearer = far < np.abs(here)
        here[nearer] = (np.where(t < 0, -1, 1) * far)[nearer]
        along[y0:y1, x0:x1][nearer] = (gone + s)[nearer]
        gone += long
    on = np.nonzero(np.abs(near) < 9)
    t, s = near[on], along[on]
    x, y = on[1] * PX, on[0] * PX
    h = .10 * noise2(1, x / 2.6, y / 2.6) + .05 * noise2(2, x / .9, y / .9) + .025 * noise2(3, x / .4, y / .4)   # churned up
    for k, middle in enumerate((-2.7, 2.4, -1.1, 1.5, .1)):               # who drove by, the last on top
        seed = r * 40 + k * 4 + 100
        c = middle + 1.3 * noise1(seed, s / 34) + .35 * noise1(seed + 1, s / 9)
        deep = .55 + .45 * noise1(seed + 2, s / 23)
        for wheel in (-1.9, 1.9):
            v = (t - c - wheel) / .72
            u = np.abs(v)
            inside = 1 - smooth(.75, 1.05, u)
            tread = np.where(np.abs(((s / 1.05 + u * .5 + (v > 0) * .5) % 1) - .5) < .26, 1.0, 0.0)
            h = h * (1 - inside * .75) + deep * (-.34 * inside + .15 * tread * inside + .15 * np.exp(-((u - 1.32) / .27) ** 2) * (1 + .5 * noise2(4, x / .7, y / .7)))
    edge = (1 - smooth(5.6, 8.2, np.abs(t) + 1.2 * noise2(5, x / 5, y / 5))) * smooth(0, 9, s) * smooth(0, 9, gone - s)
    dips = noise2(6, x / 17, y / 17) * .7 + noise2(7, x / 6, y / 6) * .3   # where rain stands
    level = -.62 + .62 * smooth(.18, .62, dips)
    full = smooth(0, .05, level - h) * smooth(.30, .42, dips) * edge
    damp = smooth(-.22, .12, level + .14 - h) * smooth(.02, .35, dips) * edge
    h = np.where(full > .5, np.maximum(h, level), h) * edge
    was = high[on]                                                        # where roads cross, the deeper mark shows
    high[on] = np.where(np.abs(h) > np.abs(was), h, was)
    wet[on] = np.maximum(wet[on], np.maximum(damp * .5, full))
    print("ROAD", r, "%.0f m" % gone, "puddles %.1f%%" % (100 * (full > .5).mean()), flush=True)

gy, gx = np.gradient(high, PX)
n = 1 / np.sqrt(gx * gx + gy * gy + 1)
out = np.empty((ACROSS, ACROSS, 4), np.uint8)
flat = 1 - smooth(.7, 1, wet)
out[..., 0] = np.clip((-gx * n * flat * .5 + .5) * 255 + .5, 0, 255)
out[..., 1] = np.clip((-gy * n * flat * .5 + .5) * 255 + .5, 0, 255)
out[..., 2] = np.clip((.5 + high * 1.15) * 255, 0, 255)
out[..., 3] = np.clip(wet * 255, 0, 255)
raw = np.zeros((ACROSS, ACROSS * 4 + 1), np.uint8)                        # each row as the change from pixel to pixel
rows = out.reshape(ACROSS, -1)
raw[:, 0] = 1
raw[:, 1:5] = rows[:, :4]
raw[:, 5:] = rows[:, 4:] - rows[:, :-4]
chunk = lambda name, data: struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
path = os.path.join(ROOT, "maps", "textures", "yard_roads.png")
with open(path, "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", ACROSS, ACROSS, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw.tobytes(), 6)) + chunk(b"IEND", b""))
print("MADE", path, os.path.getsize(path) // 1024, "KB")
