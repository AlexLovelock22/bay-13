"""Shapes the ground of the breaker's yard, the map with the wreck across the river, from measurements: no heightmap needed.
Writes a raw 16 bit heightmap and a rock mask like World Machine's, for tools/build_canyon.gd. "Update yard.bat" runs both.
  python shape_yard.py folder
Metres: x east, z south, the river's surface at 17. Where robots drive is the same on both sides, only the cliffs' edges differ.
What stands on it, and where, is in build/yard.gd: they have to agree.
It follows art/concepts/yard.png: "Concept view.bat" looks at it from where that was drawn."""
import sys
import zlib, struct
import numpy as np

SIZE = 2048                     # points, half a metre apart
TALL, WATERLINE, DEEPEST = 140.0, 0.20, 6.0      # as given to build_canyon.gd
WATER = 17.0
SOUTH, YARD, LEDGE, TOP = 24.0, 28.0, 43.0, 74.0  # the levels: the south bank, the yards, the shelf by the wreck, and the clifftop
EXTENT = 312.0                                   # where the higher ground round it all begins to climb again
rng = np.random.default_rng(8)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(apart):
    """Smooth noise, -1 to 1 or so, with lumps about this many metres apart."""
    n = int(SIZE / 2 / apart) + 4
    g = rng.standard_normal((n, n)) * 0.6
    at = np.arange(SIZE) / 2 / apart
    i = at.astype(int)
    t = at - i
    t = t * t * t * (t * (t * 6 - 15) + 10)
    rows = g[:, i] * (1 - t) + g[:, i + 1] * t
    return rows[i] * (1 - t)[:, None] + rows[i + 1] * t[:, None]


def layers(apart, count):
    return sum(noise(apart / 2 ** k) / 2 ** k for k in range(count))


def edges():
    """How far a cliff's edge wanders: broad bends, and buttresses that stand out from it with sharp clefts between."""
    folds = 1 - np.abs(layers(15, 2)) * 1.7
    return layers(34, 3) * 3.4 + folds * 2.6 - 1.4


upper, lower = edges(), edges()                   # a cliff's top half and its bottom half wander on their own, so its ledges
gap = 2.0 + layers(40, 2) * 3.5                   # come and go: wide in one place, and none at all in another


def cliff(d, wide, rubbly=1.0):
    """0 to 1 as d goes past 0, over about this many metres each: two sheer faces, one set back from the other, and rubble."""
    foot = np.clip((d + lower) / wide + 0.5, 0, 1)
    head = np.clip((d + upper * 0.8 - np.maximum(gap, 0)) / wide + 0.5, 0, 1)
    rubble = rubbly * 0.10 * smooth(-9, 0, d + lower) * np.clip(0.55 + layers_rubble, 0, 1.2)
    return np.maximum(0.52 * smooth(0, 1, foot) + 0.48 * smooth(0, 1, head), rubble)


layers_rubble = layers(13, 3)
axis = (np.arange(SIZE) + 0.5) / 2 - SIZE / 4
x, z = np.meshgrid(axis, axis)
beyond = np.maximum(np.abs(z) - EXTENT + 6, 0) * 1.24    # past the map's south end the river winds away out of sight, through a narrowing gorge
wind = 55 * np.sin(beyond / 34) * smooth(0, 60, beyond) * (1 - smooth(110, 190, beyond)) + 150 * smooth(90, 230, beyond)
# To the north it swings east and back, in a wide gorge, and goes on to the mountains: RCRiver.COURSE carries on from here.
course = np.interp(-z, [100, 171, 241, 348, 430, 512], [0, 12, 34, 74, 70, 48])
course = np.convolve(np.pad(course[:, 0], 60, "edge"), np.ones(121) / 121, "valid")[:, None]
x_river = np.where(z > 0, x - wind, x - course)
ax = np.abs(x)
rolling = layers(48, 3)


def sway(along, apart, much, start):
    """The cliffs' lines bend to and fro, the same on both sides."""
    return much * (np.sin(along / apart + start) + 0.5 * np.sin(along / apart * 2.3 + start * 2))


def nearest(*sides):
    """How far inside all of these, with the corners between them rounded off."""
    return -8 * np.log(sum(np.exp(-np.clip(d, -200, 200) / 8) for d in sides))


# The yards, falling to the south bank.
land = YARD + (SOUTH - YARD) * smooth(48, 126, z) + rolling * 0.5
# A shelf by the wreck, that a gangway goes from to its roof.
shelf_in = nearest(-84 - z, 122 - ax, ax - 66)
land = land + (LEDGE + rolling * 0.3 - land) * cliff(shelf_in + sway(ax, 27, 2.0, 0.6), 5)
# The clifftop, one sheer drop to the yards and to the gorge. It comes further forward to the sides, and most on the right.
front = np.interp(ax, [90, 172, 265, 316], [-152, -143, -96, -84])
front = front + 16 * smooth(118, 151, x) * (1 - smooth(214, 229, x))
gorge = 84 + 14 * smooth(-260, -375, z) + 5 * smooth(-171, -241, z) * np.sign(x)
bold = 1.0 + 0.9 * smooth(-60, -90, z)            # big buttresses, and deep clefts between
upper, lower = upper * bold, lower * bold
clifftop = nearest(front - z + sway(ax, 31, 3.0, 2.6), np.abs(x_river) - gorge)
back = smooth(-201, -375, z)
land = land + (TOP + rolling * 1.2 + 9 * back - land) * cliff(clifftop, 5)

def outside(along, wide, long, corner):
    """How far outside a box with round corners, this far from the middle to its sides and its end. Less than 0 inside it."""
    qx, qz = ax - wide + corner, along - long + corner
    return np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0) - corner


# Higher ground all round, so the edges aren't bare walls: as high as the clifftop beside the yards, and lower to the south. Its
# corners are round, or they'd be a long way from anything. The invisible walls, EDGE in build/yard.gd, are a little way behind.
north = outside(-z, 301 - 22 * smooth(70, 155, -z), 275, 90)
south = outside(z, 301, 244 + 40 * (1 - smooth(72, 112, ax)), 110)
bends = sway(z - ax * 0.8, 37, 4, 2.0)
far = np.maximum(np.maximum(ax, np.abs(z)) - EXTENT - 5, 0)
round_about = TOP - 4 - 27 * smooth(56, 181, z) + layers(90, 3) * 5 + 12 * cliff(far - 70 + layers(70, 2) * 45, 12) + 8 * cliff(far - 150 + layers(80, 2) * 50, 12)
rim = np.where(z < 0, cliff(north + bends, 7) * np.where(z < -171, smooth(100, 130, np.abs(x_river)), 1), cliff(south + bends, 7))
over = np.maximum(round_about, land + np.where(z < -100, 12.5 + layers(60, 2) * 3, 13))
land = land + rim * (over - land)

# The mountain on the left: behind the base, to the gap the road up goes through. The corner south of it is as on the right.
FOOT = [(-316, 143), (-297, 74), (-296, -34), (-309, -62), (-347, -84), (-477, -112), (-477, 309), (-367, 231)]


def inside(points):
    """How far inside a shape everything is. Less than 0 outside it."""
    near, within = np.full(x.shape, 1e9), np.zeros(x.shape, bool)
    for (ax0, az0), (ax1, az1) in zip(points, points[1:] + points[:1]):
        t = np.clip(((x - ax0) * (ax1 - ax0) + (z - az0) * (az1 - az0)) / ((ax1 - ax0) ** 2 + (az1 - az0) ** 2), 0, 1)
        near = np.minimum(near, np.hypot(x - ax0 - t * (ax1 - ax0), z - az0 - t * (az1 - az0)))
        if az0 != az1:
            within ^= ((az0 > z) != (az1 > z)) & (x < ax0 + (z - az0) * (ax1 - ax0) / (az1 - az0))
    return np.where(within, near, -near)


mountain = np.interp(z, [-60, 62, 143, 244], [70, 67, 60, 48]) + rolling * 1.5 + 5 * smooth(-326, -387, x)
land = land + (np.maximum(mountain, land) - land) * cliff(inside(FOOT) + sway(x + z, 23, 2.0, 1.1), 5)

# South of each base, a hill: an even slope up from the outer corner, to a rocky edge that looks out over the middle.
up = (201 - ax) * 0.75 + (129 - z) * 0.66         # how far up it, from its middle
across = (ax - 201) * 0.66 - (z - 129) * 0.75
hill = 25 + 14 * np.clip((up + 44) / 62, 0, 1) + rolling * 0.4
land = land + np.maximum(hill - land, 0) * cliff(nearest(26 - up, 28 - np.abs(across), up + 60), 5)

# The river, in a gorge.
half = 44 - 4 * smooth(40, 101, z) + 4 * smooth(168, 212, z) + sway(z, 29, 3, 0.9) * smooth(26, 60, np.abs(z)) + 6 * smooth(-112, -298, z)
half = half - 13 * smooth(64, 98, z) * (1 - smooth(123, 148, z)) * (x > 0)        # the spit the engines are on
half = half + (17 - half) * smooth(60, 200, beyond) * (z > 0)
from_edge = np.abs(x_river) - half - 1.5
low = smooth(-76, -50, z)                         # from the yards south its cliffs are low: one sheer face, or they'd be smoothed away
bank = cliff(from_edge, 6, 0.0) * (1 - low) + np.clip((from_edge + lower) / 1.6 + 0.5, 0, 1) * low
bed = 11.5 + rolling * 0.8
# Beaches along the foot of its cliffs, wide in some places and none in others. What's this near the water is painted as sand.
from_foot = from_edge + lower + 3 - 2.2 * low                 # less than 0 out in the river
beach = np.clip(5.5 + layers(30, 2) * 8, -6, 12) * (1 - smooth(0, 60, beyond)) * (1 - 0.8 * low)   # how wide it is, in metres
shelf = WATER + np.minimum((beach + from_foot) * 0.17, 1.5 - 0.6 * low)
shelf = np.where(shelf < WATER, WATER + (shelf - WATER) * 2.2, shelf)             # steeper once it's under water
bed = np.maximum(bed, shelf)
land = bed + (land - bed) * bank


def ramp(land, along, aside, a, b, low_y, high_y, half_wide, shoulder):
    """An even slope from a to b (along), blended into what's beside it."""
    t = np.clip((along - a) / (b - a), 0, 1)
    want = low_y + (high_y - low_y) * t
    much = 1 - smooth(half_wide, half_wide + shoulder, np.abs(aside) + upper * 0.25)
    much = much * smooth(-7, 0, np.minimum((along - a) * np.sign(b - a), (b - along) * np.sign(b - a)))
    return land + (want - land) * much




def road(land, points, low_y, high_y, wide_from, wide_to, shoulder):
    """An even climb along a bending line, on the right and mirrored on the left, narrowing as it goes."""
    line = np.array(points, float)
    for i in range(4):                            # its corners rounded off
        a, b = line[:-1], line[1:]
        line = np.concatenate([line[:1], np.stack([a * 0.75 + b * 0.25, a * 0.25 + b * 0.75], 1).reshape(-1, 2), line[-1:]])
    lengths = np.hypot(*np.diff(line, axis=0).T)
    so_far = np.concatenate([[0], np.cumsum(lengths)])
    here = (ax > line[:, 0].min() - 40) & (ax < line[:, 0].max() + 40) & (z > line[:, 1].min() - 40) & (z < line[:, 1].max() + 40)
    px, pz, near, along = ax[here], z[here], np.full(here.sum(), 1e9), np.zeros(here.sum())
    for i in range(len(lengths)):
        d = (line[i + 1] - line[i]) / lengths[i]
        t = np.clip((px - line[i, 0]) * d[0] + (pz - line[i, 1]) * d[1], 0, lengths[i])
        far = np.hypot(px - line[i, 0] - t * d[0], pz - line[i, 1] - t * d[1])
        along = np.where(far < near, so_far[i] + t, along)
        near = np.minimum(near, far)
    t = along / so_far[-1]
    want = low_y + (high_y - low_y) * (t * 0.7 + smooth(0, 1, t) * 0.3)
    much = 1 - smooth(0, shoulder, near - (wide_from + (wide_to - wide_from) * smooth(0, 0.6, t)) + upper[here] * 0.4)
    land = land.copy()
    land[here] += (want - land[here]) * much
    print("SHAPED a road up %.0f m long, %.1f degrees" % (so_far[-1], np.degrees(np.arctan((high_y - low_y) / so_far[-1]))))
    return land


# From behind each base, in between the mountain and the clifftop, and round the back onto it. ROAD in build/yard.gd goes along it.
land = road(land, [(255, -52), (273, -64), (301, -84), (324, -117), (325, -171), (301, -215), (255, -228)], YARD, TOP, 15, 10, 7)
land = ramp(land, z, ax - 110, -52, -90, YARD, LEDGE, 6.5, 5)     # the short, steep way up to the shelf
land = ramp(land, ax, z + 60, 29, 82, 14.5, YARD, 8, 7)           # out of the river, north of the wreck
land = ramp(land, ax, z - 219, 29, 80, 14.5, SOUTH, 10, 9)        # and south of the south bridge


def level(land, d, y):
    """Made level, y high, where d is less than 0, over the 12 m round it."""
    return land + (y - land) * (1 - smooth(0, 12, d))


land = level(land, np.hypot(np.maximum(np.abs(ax - 238) - 35, 0), np.maximum(np.abs(z - 11) - 41, 0)), YARD)       # the bases
land = level(land, np.hypot(np.maximum(np.abs(ax - 180) - 28, 0), np.maximum(np.abs(z + 254) - 18, 0)), TOP)       # under the bow, and what matches it
wreck = np.hypot(np.maximum(np.abs(ax - 93) - 34, 0), np.maximum(np.abs(z) - 34, 0))                          # under the wreck's ends
land = np.where(bank > 0.97, level(land, wreck, YARD), land)
steep = np.hypot(*np.gradient(land, 0.5))
land = land + noise(2.2) * 0.10 + (noise(5) * 0.9 + noise(2.6) * 0.5) * smooth(0.7, 1.6, steep)   # the cliffs' faces are rough

slope = np.hypot(*np.gradient(land, 0.5))
mask = np.clip((np.degrees(np.arctan(slope)) - 33) / 14, 0, 1)
above = land - WATER
above = np.where(above < 0, DEEPEST * np.log(np.maximum(1 + above / DEEPEST, 0.03)), above)
raw = np.clip((WATERLINE + above / TALL) * 65535, 0, 65535).astype("<u2")
folder = sys.argv[1]
raw.tofile(folder + "/yard_height_2048.r16")


def png(path, a):
    h, w = a.shape[:2]
    rows = b"".join(b"\0" + r.tobytes() for r in a)
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))


png(folder + "/yard_rockmask_2048.png", (mask * 255).astype(np.uint8))
print("SHAPED from %.1f to %.1f m" % (land.min(), land.max()))
