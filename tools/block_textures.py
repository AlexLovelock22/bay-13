"""Draws the building blocks' textures -> parts/block_mask.png, block_normal.png, paint_noise.png.

    python tools/block_textures.py      (needs Pillow and numpy)

block_mask: red = edges, where a little grime sits; green = panel lines; blue = bolts. Laid out as the blocks' UVs are.
paint_noise: tiles. Red = broad blotches, green = fine, blue = specks. build/block_paint.gdshader puts them together, with
the noise moved about for every face of every block, so no two look the same.
"""
import math, os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "parts")
SIZE, UP = 2048, 2                                                       # drawn at twice the size, then halved
N = SIZE * UP
METRES = 0.5 / 0.306                                                     # how much one whole texture covers
LINE = 0.040                                                             # the panel line, this far in from a block's edge
SHAPES = [                                                               # corners in UV, anticlockwise
    [(.019, .675), (.325, .675), (.325, .981), (.019, .981)],            # a square face
    [(.019, .347), (.454, .347), (.454, .653), (.019, .653)],            # a wedge's slope
    [(.494, .179), (.925, .179), (.7095, .552)],                         # a corner's slope
    [(.019, .019), (.321, .019), (.019, .321)],                          # half a square
]
u, v = np.meshgrid((np.arange(N) + .5) / N, 1 - (np.arange(N) + .5) / N)
edge, groove, bolts, height = (np.zeros((N, N), np.float32) for _ in range(4))
smooth = lambda x, a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

for shape in SHAPES:
    box = [f(p[i] for p in shape) for i in (0, 1) for f in (min, max)]
    y0, y1 = int((1 - box[3] - .012) * N), int((1 - box[2] + .012) * N)
    x0, x1 = max(int((box[0] - .012) * N), 0), int((box[1] + .012) * N)
    at = np.s_[max(y0, 0):y1, x0:x1]
    sides = []
    for (ax, ay), (bx, by) in zip(shape, shape[1:] + shape[:1]):
        long = math.hypot(bx - ax, by - ay)
        sides.append(((by - ay) / -long, (bx - ax) / long, ax, ay))      # facing inwards
    far = [((u[at] - ax) * nx + (v[at] - ay) * ny) * METRES for nx, ny, ax, ay in sides]
    near = np.min(far, 0)
    panel = near - LINE
    for i, (ax, ay) in enumerate(shape):                                 # the panel's corners are cut off
        (px, py, *_), (qx, qy, *_) = sides[i - 1], sides[i]
        nx, ny = px + qx, py + qy
        long = math.hypot(nx, ny)
        nx, ny = nx / long, ny / long
        half = nx * qx + ny * qy                                         # sine of half the corner's angle
        panel = np.minimum(panel, ((u[at] - ax) * nx + (v[at] - ay) * ny) * METRES - LINE / half - .014)
        if len(shape) == 4:
            c = (.060 / half) / METRES                                   # a bolt just inside each corner of the panel
            r = np.hypot(u[at] - ax - nx * c, v[at] - ay - ny * c) * METRES
            bolts[at] = np.maximum(bolts[at], 1 - smooth(r, .0062, .0072))
            height[at] += .0030 * (1 - smooth(r, .0050, .0072)) - .0012 * (1 - smooth(r, .0018, .0030))
    edge[at] = np.maximum(edge[at], (1 - smooth(near, .005, .015)) ** 1.5)
    line = 1 - smooth(np.abs(panel), .0010, .0024)
    groove[at] = np.maximum(groove[at], line)
    height[at] += .0011 * smooth(panel, -.001, .002) - .0022 * line


def halve(a):
    return a.reshape(SIZE, UP, SIZE, UP).mean((1, 3))


def save(name, *channels):
    Image.fromarray((np.clip(np.stack(channels, -1), 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, name))


save("block_mask.png", halve(edge), halve(groove), halve(bolts))
step = METRES / N
dy, dx = np.gradient(height, step)
k = 1 / np.sqrt(dx * dx + dy * dy + 1)
save("block_normal.png", halve(-dx * k) * .5 + .5, halve(dy * k) * .5 + .5, halve(k) * .5 + .5)

rng = np.random.default_rng(26)
M = 1024
freq = np.hypot(*np.meshgrid(np.fft.fftfreq(M) * M, np.fft.fftfreq(M) * M))


def noise(low, high, slope):
    """Tiling noise between two sizes (waves across the tile), spread evenly from 0 to 1."""
    f = np.fft.fft2(rng.normal(size=(M, M))) * np.where((freq >= low) & (freq <= high), np.maximum(freq, 1) ** -slope, 0)
    x = np.fft.ifft2(f).real
    flat = np.empty(M * M)
    flat[np.argsort(x, None)] = np.linspace(0, 1, M * M)
    return flat.reshape(M, M)


save("paint_noise.png", noise(1, 40, 1.7), noise(14, 400, 1.25), noise(40, 220, .6))
print("BLOCK TEXTURES DONE")
