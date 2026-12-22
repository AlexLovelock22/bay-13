"""Shapes the ground of the breaker's yard, the map with the wreck across the river, from measurements: no heightmap needed.
Writes a raw 16 bit heightmap and a rock mask like World Machine's, for tools/build_canyon.gd. "Update yard.bat" runs both.
  python shape_yard.py folder
Metres: x east, z south, the river's surface at 17. Where robots drive is the same on both sides, only the cliffs' edges differ.
What stands on it, and where, is in build/yard.gd: they have to agree."""
import sys
import zlib, struct
import numpy as np

SIZE = 2048                     # points, half a metre apart
TALL, WATERLINE, DEEPEST = 110.0, 0.20, 6.0      # as given to build_canyon.gd
WATER = 17.0
SOUTH, YARD, LEDGE, TOP = 24.0, 28.0, 43.0, 57.0  # the levels: the south bank, the yards, half way up the north cliff, and its top
EXTENT = 262.0                                   # as RCRiver.SITES has it: how far out robots can go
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
beyond = np.maximum(np.abs(z) - EXTENT + 6, 0)    # past the map the river winds away out of sight, through a narrowing gorge
wind = 55 * np.sin(beyond / 34) * smooth(0, 60, beyond) * (1 - smooth(110, 190, beyond)) + 150 * smooth(90, 230, beyond)
x_river = x - wind * np.sign(z)
ax = np.abs(x)
rolling = layers(48, 3)


def sway(along, apart, much, start):
    """The cliffs' lines bend to and fro, the same on both sides."""
    return much * (np.sin(along / apart + start) + 0.5 * np.sin(along / apart * 2.3 + start * 2))


# The yards, falling to the south bank; and to the north the ledge, and the clifftop.
land = YARD + (SOUTH - YARD) * smooth(48, 108, z) + rolling * 0.5
land = land + (LEDGE + rolling * 0.3 - land) * cliff(-84 - z + sway(ax, 27, 3.5, 0.6), 5)
land = land + (TOP + rolling * 0.8 - land) * cliff(-113 - z + sway(ax, 31, 4.0, 2.6), 5)

def outside(along, wide, long, corner):
    """How far outside a box with round corners, this far from the middle to its sides and its end. Less than 0 inside it."""
    qx, qz = ax - wide + corner, along - long + corner
    return np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0) - corner


# Higher ground all round, so the edges aren't bare walls. Its corners are round, or they'd be a long way from anything. The
# invisible walls, EDGE in build/yard.gd, are a little way behind.
north = outside(-z, 250 - 22 * smooth(70, 140, -z), 228, 90)
south = outside(z, 250, 200 + 35 * (1 - smooth(72, 112, ax)), 110)
bends = sway(z - ax * 0.8, 37, 4, 2.0)
rim = np.where(z < 0, cliff(north + bends, 7) * np.where(z < -150, smooth(62, 82, np.abs(x_river)), 1), cliff(south + bends, 7))
far = np.maximum(np.maximum(ax, np.abs(z)) - EXTENT - 5, 0)
hills = 13 + layers(90, 3) * 7 + 13 * cliff(far - 70 + layers(70, 2) * 45, 12) + 12 * cliff(far - 150 + layers(80, 2) * 50, 12)
land = land + rim * hills

# In front of each base, a rocky outcrop, so nobody shoots from one to the other.
out = np.hypot(ax - 155, (z + 1) / 1.35)
land = land + 10.0 * cliff(17.0 - out + lower * -0.5, 5)

# The river, in a gorge.
half = 44 + 5 * smooth(75, 135, z) + sway(z, 29, 3, 0.9) * smooth(26, 60, np.abs(z)) + 2 * smooth(-75, -115, z)
half = half + (17 - half) * smooth(60, 200, beyond)
from_edge = np.abs(x_river) - half - 1.5
low = smooth(-76, -50, z)                         # from the yards south its cliffs are low: one sheer face, or they'd be smoothed away
bank = cliff(from_edge, 6, 0.0) * (1 - low) + np.clip((from_edge + lower) / 1.6 + 0.5, 0, 1) * low
bed = 11.5 + rolling * 0.8
# Beaches along the foot of its cliffs, wide in some places and none in others. What's this near the water is painted as sand.
from_foot = from_edge + lower + 3 - 2.2 * low                 # less than 0 out in the river
beach = np.clip(5.5 + layers(30, 2) * 8, -6, 12) * (1 - smooth(0, 60, beyond))   # how wide it is, in metres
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


land = ramp(land, z, ax - 212, -40, -102, YARD, LEDGE, 10, 7)     # from each base up to the ledge
land = ramp(land, z, ax - 150, -102, -160, LEDGE, TOP, 10, 7)      # and from there to the top
land = ramp(land, z, ax - 110, -52, -90, YARD, LEDGE, 6.5, 5)     # the short, steep ways up, nearer the wreck
land = ramp(land, z, ax - 95, -100, -134, LEDGE, TOP, 6.5, 5)
land = ramp(land, ax, z + 60, 29, 82, 14.5, YARD, 8, 7)           # out of the river, north of the wreck
land = ramp(land, ax, z - 180, 29, 80, 14.5, SOUTH, 10, 9)        # and south of the south bridge


def level(land, d, y):
    """Made level, y high, where d is less than 0, over the 12 m round it."""
    return land + (y - land) * (1 - smooth(0, 12, d))


land = level(land, np.hypot(np.maximum(np.abs(ax - 212) - 20, 0), np.maximum(np.abs(z) - 30, 0)), YARD)       # the bases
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
