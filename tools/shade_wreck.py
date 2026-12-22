"""Works out how shut in every spot in the yard's wreck is, by all that stands in it -> maps/wreck/nooks.png, a 3D texture in slices.

    python tools/shade_wreck.py parts.json          (from tools/note_wreck.gd, which says when. Needs numpy, as Blender's python has)

The kit's pieces are baked one by one, so a wall standing on the hold's floor leaves no shade on it: this is that shade. Grey is how
open it is with only the parts there, for the hull, whose own shade is baked. Alpha is with the hull too, for the parts. Light comes from
all round, and what's further than a few metres off hardly shuts it out. Only the right half: the left's its mirror image.
"""
import json, math, os, struct, sys, zlib
import numpy as np

CELL = .25
FROM = np.array([0., 28.5, -25.5])                                        # as in maps/wreck/hull.gdshader, and so is the size
SIZE = np.array([108., 22., 51.])
FLOOR = 29.5
REACH = 5.0                                                               # metres: how far off things shut it out
ACROSS = 8                                                                # slices in a row, as in nooks.png.import
# What each part takes up, thinner than what's hit, so a spot just off its face is outside.
BOXES = {
    "Bulkhead": [((-.22, 0, -4.4), (.22, 19.2, 23.3)), ((-.55, 0, -4.4), (.55, 19.2, -3.7))],
    "Gate": [((-.22, 0, -4.4), (.22, 10, 23.3)), ((-.22, 10, -4.4), (.22, 19.2, 10.4)), ((-.55, 0, -4.4), (.55, 19.2, -3.7))],
    "Lintel": [((-.3, -2.3, -5), (.3, 0, 5))],
    "Trestle": [((-.4, 0, -4.45), (.4, 8, -3.75)), ((-.4, 0, 3.75), (.4, 8, 4.45))],
    "Deck": [((0, -.5, -4.7), (11, -.1, 4.7))], "SideDeck": [((0, -.5, -4.7), (11, -.1, 4.7))],
    "Ramp": [((0, -.5, -4.9), (11, -.1, 4.9))],
    "CargoCrate": [((-1.85, .1, -1.35), (1.85, 2.9, 1.35))], "CargoBurst": [((-1.85, .1, -1.35), (1.85, 2.9, 1.35))],
    "CargoLong": [((-4.35, .1, -1.85), (4.35, 3.3, 1.85))], "CargoStack": [((-1.35, .1, -1.35), (1.35, 1.1, 1.35))],
    "CargoTank": [((-2.4, .5, -1.2), (2.4, 3.3, 1.2)), ((-2.4, 1.2, -1.45), (2.4, 2.5, 1.45))], "CargoMachine": [((-2.2, .3, -1.0), (1.8, 2.7, 1.0))],
}


def spots(shape):
    return [FROM[k] + (np.arange(shape[k], dtype=np.float32) + .5) * CELL for k in range(3)]


def fill(full, box, m, at):
    """Marks the cells whose middles are in a turned box."""
    lo, hi = np.array(box[0]), np.array(box[1])
    corners = np.array([[(lo, hi)[i][0], (lo, hi)[j][1], (lo, hi)[k][2]] for i in (0, 1) for j in (0, 1) for k in (0, 1)]) @ m + at
    a = np.maximum(np.floor((corners.min(0) - FROM) / CELL).astype(int), 0)
    b = np.minimum(np.ceil((corners.max(0) - FROM) / CELL).astype(int), full.shape)
    if (a >= b).any():
        return
    axes = [FROM[k] + (np.arange(a[k], b[k]) + .5) * CELL for k in range(3)]
    p = np.stack(np.meshgrid(*axes, indexing="ij"), -1) - at
    q = p @ np.linalg.inv(m)
    full[a[0]:b[0], a[1]:b[1], a[2]:b[2]] |= ((q >= lo - .01) & (q <= hi + .01)).all(-1)


def hull(shape):
    """The ship itself, up to its lining: ribs aren't in it."""
    x, y, z = np.meshgrid(*spots(shape), indexing="ij", sparse=True)
    y, z = y - FLOOR, np.abs(z)
    inside = (y < 19.2) & (z < 23.4) & (y + z < 19.2 + 20.2)
    solid = (x < 105.4) & (y > 0) & (y < 20.5) & (z < 25) & (y + z < 41.5) & ~inside & (x > 22.5)
    zz = np.meshgrid(*spots(shape), indexing="ij", sparse=True)[2]
    solid = solid & ~((x > 50) & (x < 83) & (zz > 10.2) & (zz < 20.2) & (y > 17))    # the open roof, and the door
    solid = solid & ~((x > 61.8) & (x < 71.2) & (zz > 20) & (y < 6.8))
    return solid | ((y <= 0) & (x < 105.6))


def openness(full):
    """Light from all round, going a step at a time through what's empty, and fading back in as it leaves what blocked it."""
    n = 60
    total = np.zeros(full.shape, np.float32)
    clear = 1.0 - full.astype(np.float32)
    for i in range(n):
        h = 1 - 2 * (i + .5) / n
        a = i * math.pi * (3 - math.sqrt(5))
        d = np.array([math.cos(a) * math.sqrt(1 - h * h), h, math.sin(a) * math.sqrt(1 - h * h)])
        k = int(np.argmax(np.abs(d)))
        others = [j for j in range(3) if j != k]
        step = [d[j] / abs(d[k]) for j in others]
        gain = 1 - math.exp(-CELL / abs(d[k]) / REACH)
        c = np.moveaxis(clear, k, 0)
        t = np.moveaxis(total, k, 0)
        order = range(c.shape[0]) if d[k] > 0 else range(c.shape[0] - 1, -1, -1)
        light = np.ones(c.shape[1:], np.float32)
        whole = [math.floor(-s) for s in step]
        part = [-s - w for s, w in zip(step, whole)]
        for q in order:
            t[q] += light
            out = light * c[q]
            out = out + (1 - out) * gain
            padded = np.pad(out, 2, constant_values=1.0)
            A, B = c.shape[1:]
            pick = lambda u, v: padded[2 + whole[0] + u:2 + whole[0] + u + A, 2 + whole[1] + v:2 + whole[1] + v + B]
            light = (pick(0, 0) * (1 - part[0]) + pick(1, 0) * part[0]) * (1 - part[1]) + (pick(0, 1) * (1 - part[0]) + pick(1, 1) * part[0]) * part[1]
    return total / n


def spread(light, full):
    """Gives cells that are full their open neighbours' light, so none of their dark leaks out when it's sampled between cells."""
    light, known = np.where(full, 0, light), (~full).astype(np.float32)
    for _ in range(2):
        a, b = light * known, known
        for k in range(3):
            a = a + np.roll(a, 1, k) + np.roll(a, -1, k)
            b = b + np.roll(b, 1, k) + np.roll(b, -1, k)
        light = np.where(known > 0, light, a / np.maximum(b, 1e-6))
        known = np.maximum(known, (b > 0).astype(np.float32))
    return np.where(known > 0, light, 1)


def png(path, pixels):
    h, w, n = pixels.shape
    rows = b"".join(b"\0" + pixels[y].tobytes() for y in range(h))
    block = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + block(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 4, 0, 0, 0)) + block(b"IDAT", zlib.compress(rows, 6)) + block(b"IEND", b""))


shape = tuple((SIZE / CELL).round().astype(int))
parts = np.zeros(shape, bool)
used = 0
for name, (bx, by, bz, at), stretch in json.load(open(sys.argv[1])):
    m = np.array([bx, by, bz])
    for lo, hi in BOXES.get(name, []):
        box = (np.array(lo) * stretch, np.array(hi) * stretch)
        fill(parts, box, m, np.array(at))
        used += 1
everything = parts | hull(shape)
# With only the parts, nothing's under the floor: a spot on it next to a wall sees half of all round. With all, a flat face does.
# Both are deepened a little past what's real, to read from a robot's height.
bare = np.clip(spread(openness(parts), parts), 0, 1) ** 3.6
both = np.clip(spread(openness(everything), everything) * 1.6, 0, 1) ** 2.6
print("SHADED", shape, used, "boxes; hull", np.percentile(bare, (1, 10, 50)).round(2), "parts", np.percentile(both[~everything], (1, 10, 50)).round(2))
down = math.ceil(shape[1] / ACROSS)
sheet = np.full((down * shape[2], ACROSS * shape[0], 2), 255, np.uint8)
for y in range(shape[1]):
    r, c = divmod(y, ACROSS)
    sheet[r * shape[2]:(r + 1) * shape[2], c * shape[0]:(c + 1) * shape[0]] = np.stack([bare[:, y].T, both[:, y].T], -1) * 255 + .5
png(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "maps", "wreck", "nooks.png"), sheet)
