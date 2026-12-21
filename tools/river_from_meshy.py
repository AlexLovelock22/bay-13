"""Step 2 of making the river map: turns what tools/river_bake.py saw of the Meshy model into the game's ground,
maps/river.json (how high it is every STEP metres) and maps/river_ground.png (what it looks like from above).

The model's left half is used for both sides, mirrored, so the map is fair. Trees and the bridges' decks are taken off the
ground (the game builds its own bridges), the river is given a bed, and the model's plinth is turned into high ground.

  python tools/river_from_meshy.py <folder river_bake.py wrote to> [preview.png]
"""
import json, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
MAPS = os.path.join(HERE, "..", "maps")
HALF = 0.952  # the model's half width
N = 512  # the height grid's size
SCALE = 475.0  # metres in a model unit: the bases end up about 560 m apart
STEP = 4.0
EXTENT = 424.0  # metres either side of the middle that the ground covers
TREES = 6  # pixels: bumps narrower than twice this are taken off
DEEP = 12.5  # metres, the river at its deepest
CLIFF = 0.09  # where the plinth was, in model units

# The bridges, in the height grid's pixels: column from, column to, row from, row to. The left half only; the north
# and south ones cross the middle, the one from the base to the fort is mirrored.
DOME = (-321.75, -5.0)  # metres: where the dome in the left base is
# Ramps up the hills, on the left: x at the top, x at the foot, and z.
RAMPS = [(-142.5, -82.5, -167.5)]  # the north hills'; the perches have their own way up
RAMP_HALF = 10.0
BRIDGES = {"north": (226, 286, 123, 137), "south": (222, 290, 389, 403), "middle": (180, 238, 242, 256)}


def shift_min(a, r, axis):
    out = a.copy()
    for d in range(1, r + 1):
        out = np.minimum(out, np.roll(a, d, axis))
        out = np.minimum(out, np.roll(a, -d, axis))
    return out


def shift_max(a, r, axis):
    out = a.copy()
    for d in range(1, r + 1):
        out = np.maximum(out, np.roll(a, d, axis))
        out = np.maximum(out, np.roll(a, -d, axis))
    return out


def erode(a, r):
    return shift_min(shift_min(a, r, 0), r, 1)


def dilate(a, r):
    return shift_max(shift_max(a, r, 0), r, 1)


def blur(a, times):
    for _ in range(times):
        a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0)) / 3
        a = (a + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 3
    return a


def mirror(a):
    half = a.shape[1] // 2
    out = a.copy()
    out[:, half:] = a[:, :half][:, ::-1]
    return out


def noise(count, metres, seed):
    """Smooth bumps between -1 and 1, about so many metres across."""
    cells = max(int(count * STEP / metres) + 2, 2)
    coarse = np.random.default_rng(seed).random((cells, cells)) * 2 - 1
    at = np.arange(count) * (cells - 1) / (count - 1)
    i = np.clip(np.floor(at).astype(int), 0, cells - 2)
    t = at - i
    t = t * t * (3 - 2 * t)
    rows = coarse[i] * (1 - t)[:, None] + coarse[i + 1] * t[:, None]
    return rows[:, i] * (1 - t)[None, :] + rows[:, i + 1] * t[None, :]


def plinth_on_grid(plinth, count):
    metres = -EXTENT + np.arange(count) * STEP
    pixel = np.clip(np.round((metres / SCALE + HALF) / (2 * HALF) * N - 0.5).astype(int), 0, N - 1)
    return plinth[pixel][:, pixel]


def box_out(left, z, x0, x1, z0, z1):
    """How far each point is outside a box, on the left side (left is x made negative, so both sides match)."""
    return np.hypot(np.maximum(np.maximum(x0 - left, left - x1), 0), np.maximum(np.maximum(z0 - z, z - z1), 0))


def box_in(left, z, x0, x1, z0, z1):
    """How far each point is inside a box: 0 outside it."""
    return np.maximum(np.minimum(np.minimum(left - x0, x1 - left), np.minimum(z - z0, z1 - z)), 0)


def flatten(grid, out, height, slope):
    """Level ground at height inside, cut or banked up outside, at slope metres up for each metre out."""
    grid[:] = height + np.clip(grid - height, -out * slope, out * slope)


def road(grid, left, z, points, half):
    """A road along points (x, z, height) on the left: cut into what's higher, on a bank where it's lower."""
    best = np.full(grid.shape, np.inf)
    top = np.zeros(grid.shape)
    for (ax, az, ah), (bx, bz, bh) in zip(points, points[1:]):
        dx, dz = bx - ax, bz - az
        t = np.clip(((left - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
        away = np.hypot(left - ax - t * dx, z - az - t * dz)
        closer = away < best
        best[closer] = away[closer]
        top[closer] = (ah + t * (bh - ah))[closer]
    on = best <= half
    grid[on] = top[on]
    bank = (best > half) & (best < half + 30)
    grid[bank] = np.maximum(grid[bank], top[bank] - (best[bank] - half) * 1.2)


def shape(grid, x, z, count, plinth):
    """The block-out's changes to the model's ground, the same both sides. Returns how much of each point is bare rock."""
    left = -np.abs(x)
    rough = noise(count, 60, 7) * 0.7 + noise(count, 20, 8) * 0.3

    # The north hills lower, about 30 m: the close-range side.
    north = (box_in(left, z, -245, -110, -220, -125) > 0) & (grid > 26)
    grid[north] = np.minimum(grid[north], 29 + (grid[north] - 29) * 0.15)
    # The south hills raised into sniper perches, about 68 m, with sheer sides.
    perch = box_in(left, z, -275, -160, 150, 250) > 0
    grid[perch] += 26 * np.clip((grid[perch] - 30) / 8, 0, 1)
    # The fort a little higher, about 30 m.
    fort = (box_in(left, z, -55, 10, -70, 55) > 0) & (grid > 12)
    grid[fort] += 7 * np.clip((grid[fort] - 12) / 6, 0, 1)
    # Ledges, a step down from each base either side of the way out of it.
    for z0, z1 in ((-78, -26), (26, 78)):
        flatten(grid, box_out(left, z, -232, -196, z0, z1), 29, 1.1)
    # Beaches under the north and south bridges, and a way down to each.
    for z0, z1, way in ((-300, -175, -258), (195, 290, 222)):
        flatten(grid, box_out(left, z, -64, -44, z0, z1), 2, 0.9)
        road(grid, left, z, [(-108, way, 13), (-62, way, 2)], 7)

    # The corners nobody needs shut off, and a ring of cliffs round the edge, over the river's ends too.
    inside = np.maximum.reduce([box_in(left, z, -500, -282, 100, 500), box_in(left, z, -500, -152, 262, 500),
                                box_in(left, z, -500, -78, 290, 500), 28 - np.minimum(EXTENT - np.abs(left), EXTENT - np.abs(z)),
                                150 - (EXTENT - np.abs(left)) - (EXTENT - np.abs(z))])  # and the corners
    inside = np.maximum(inside, 0)
    wall = np.clip(inside / 28, 0, 1)
    wall = wall * wall * (3 - 2 * wall)
    grid[:] = np.maximum(grid, grid + (72 + rough * 10 - grid) * wall)
    grid[plinth] = np.maximum(grid[plinth], 62 + rough[plinth] * 8)  # the model's plinth, where it was left
    rock = np.maximum(wall, plinth.astype(float))

    # The north hills' ramps, then the way up each perch: along its east side, then round its south side to the top.
    for top_x, foot_x, middle_z in RAMPS:
        for side in (-1, 1):
            j = int(round((middle_z + EXTENT) / STEP))
            top = grid[j, int(round((-side * (top_x - 10) + EXTENT) / STEP))]
            foot = grid[j, int(round((-side * foot_x + EXTENT) / STEP))]
            along = np.clip((-x * side - top_x) / (foot_x - top_x), 0, 1)
            surface = top + (foot - top) * along
            out = np.maximum(np.abs(z - middle_z) - RAMP_HALF, 0) + np.maximum(np.maximum(top_x + x * side, -x * side - foot_x), 0)
            on = out == 0
            grid[on] = surface[on]
            bank = (out > 0) & (out < 20)
            grid[bank] = np.maximum(grid[bank], (surface - out * 1.2)[bank])
    road(grid, left, z, [(-122, 150, 21), (-140, 246, 45), (-208, 240, 67)], 8)
    return rock


def main():
    source = sys.argv[1]
    height = np.fromfile(os.path.join(source, "height512.bin"), "<f4").reshape(N, N).astype(np.float64)
    big = Image.open(os.path.join(source, "albedo.png")).convert("RGB")
    color = np.asarray(big.resize((N, N), Image.BILINEAR)).astype(np.float64)
    r, g, b = color[..., 0], color[..., 1], color[..., 2]

    rows, cols = np.mgrid[0:N, 0:N]
    edge = np.minimum(np.minimum(rows, N - 1 - rows), np.minimum(cols, N - 1 - cols))
    corner = np.minimum(rows, N - 1 - rows) + np.minimum(cols, N - 1 - cols)
    plinth = (height < -0.5) | ((edge < 30) & (color.max(axis=2) < 60)) | (edge < 14) | (corner < 95)
    plinth |= (edge < 45) & (height < -0.03) & ~((b - r > 40) & (g - r > 30))
    height[plinth] = CLIFF
    for c0, c1, r0, r1 in BRIDGES.values():  # the decks off, by filling in between the ground either side
        above = height[r0 - 2, c0:c1 + 1]
        below = height[r1 + 2, c0:c1 + 1]
        for row in range(r0 - 1, r1 + 2):
            t = (row - (r0 - 2)) / (r1 + 2 - (r0 - 2))
            height[row, c0:c1 + 1] = above * (1 - t) + below * t
    water = (b - r > 40) & (g - r > 30) & (b > 60) & ~plinth

    height = mirror(height)
    water = mirror(water)
    level = float(np.median(height[water]))

    # Trees and bridge decks off: an opening, which keeps everything wider than the trees.
    ground = dilate(erode(height, TREES), TREES)
    # Under the bridges is river too.
    water = erode(dilate(water.astype(np.float64), 10), 10) > 0.5
    water &= ground < level + 0.012
    # The river's bed: deeper further from the bank.
    shore = np.zeros_like(ground)
    inside = water.astype(np.float64)
    for _ in range(12):
        shore += inside
        inside = erode(inside, 1)
    bed = level - np.minimum(shore * 1.5, DEEP) / SCALE
    ground = np.where(water, np.minimum(bed, ground), ground)
    ground = blur(ground, 2)
    ground[plinth] = np.maximum(ground[plinth], CLIFF)
    plinth = mirror(plinth)

    # To the game's grid: x to the right, z towards the bottom of the picture, y up from the water.
    count = int(EXTENT * 2 / STEP) + 1
    metres = -EXTENT + np.arange(count) * STEP
    pixel = (metres / SCALE + HALF) / (2 * HALF) * N - 0.5
    i0 = np.clip(np.floor(pixel).astype(int), 0, N - 2)
    t = pixel - i0
    rows_ = ground[i0] * (1 - t)[:, None] + ground[i0 + 1] * t[:, None]  # z from the picture's top
    grid = rows_[:, i0] * (1 - t)[None, :] + rows_[:, i0 + 1] * t[None, :]
    grid = (grid - level) * SCALE

    # The domes in the bases are taken off: the game puts its own there.
    z, x = np.mgrid[0:count, 0:count] * STEP - EXTENT
    for side in (-1, 1):
        away = np.hypot(x - side * DOME[0], z - DOME[1])
        grid[away < 27.5] = np.median(grid[(away > 32.5) & (away < 42.5)])
    # The river goes on to the edge, so the only ways across are the bridges.
    grid[((z < -EXTENT + 40) | (z > EXTENT - 40)) & (np.abs(x) < 60)] = -DEEP
    grid[(np.abs(z) > 312.5) & (np.abs(x) < 30)] = -DEEP
    before = grid.copy()
    rock = shape(grid, x, z, count, plinth_on_grid(plinth, count))
    def to_metres(col, row):
        return (((col + 0.5) / N * 2 * HALF) - HALF) * SCALE, (((row + 0.5) / N * 2 * HALF) - HALF) * SCALE

    def ground_at(x, z, heights=grid):
        i = int(round((x + EXTENT) / STEP))
        j = int(round((z + EXTENT) / STEP))
        return float(heights[min(max(j, 0), count - 1), min(max(i, 0), count - 1)])

    bridges = []
    for name, (c0, c1, r0, r1) in BRIDGES.items():
        x0, z0 = to_metres(c0, r0)
        x1, z1 = to_metres(c1, r1)
        across = abs(x1 - x0) > abs(z1 - z0)
        middle = (z0 + z1) / 2
        if name != "middle":  # across the middle, from bank to bank: out past the beaches, level
            for _ in range(25):
                if abs(ground_at(x0, middle) - ground_at(x0, middle, before)) < 1.0:
                    break
                x0 -= STEP
            x1 = -x0
        ends = [ground_at(x0, middle), ground_at(x1, middle)]
        bridges.append({"name": name, "from": [round(x0, 1), round(z0, 1)], "to": [round(x1, 1), round(z1, 1)],
                        "ends": [round(e, 2) for e in ends], "middle": name != "middle"})
    data_dome = [round(-DOME[0], 1), round(DOME[1], 1), round(ground_at(DOME[0], DOME[1]), 2)]

    data = {"step": STEP, "extent": EXTENT, "count": count, "deep": DEEP,
            "heights": [int(round(v * 100)) for v in grid.flatten()], "bridges": bridges, "dome": data_dome}
    with open(os.path.join(MAPS, "river.json"), "w", newline="\n") as f:
        json.dump(data, f, separators=(",", ":"))

    # What it looks like: the same square of the picture, mirrored too.
    pixels = np.asarray(big)
    pixels = mirror(pixels)
    size = pixels.shape[0]
    lo = int(round(((-EXTENT / SCALE) + HALF) / (2 * HALF) * size))
    hi = int(round(((EXTENT / SCALE) + HALF) / (2 * HALF) * size))
    picture = np.asarray(Image.fromarray(pixels[lo:hi, lo:hi]).resize((2048, 2048), Image.LANCZOS)).astype(np.float64)
    # Bare rock where the ground was shut off or the plinth was, a little mottled.
    cover = np.asarray(Image.fromarray((rock * 255).astype(np.uint8)).resize((2048, 2048), Image.BILINEAR)) / 255.0
    pixel = EXTENT * 2 / 2048  # metres
    mottle = (noise(2048, 30 * STEP / pixel, 9) * 0.6 + noise(2048, 6 * STEP / pixel, 10) * 0.4 + 1) / 2
    stone = np.array([118, 116, 108])[None, None, :] * (0.8 + 0.4 * mottle)[..., None]
    picture = picture * (1 - cover[..., None]) + stone * cover[..., None]
    Image.fromarray(np.clip(picture, 0, 255).astype(np.uint8)).save(os.path.join(MAPS, "river_ground.png"))
    print("water level", round(level, 4), "grid", count, "heights", round(float(grid.min()), 1), "to", round(float(grid.max()), 1))
    for bridge in bridges:
        print(bridge)

    if len(sys.argv) > 2:
        shade = np.clip((grid + 8) / 40, 0, 1)
        picture = np.stack([shade * 255] * 3, axis=2).astype(np.uint8)
        Image.fromarray(picture).resize((684, 684), Image.NEAREST).save(sys.argv[2])


main()
