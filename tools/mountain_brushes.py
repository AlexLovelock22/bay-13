"""Makes sculpting brushes that pull up whole mountains: heights with ridges, worn down by simulated rain, each a brush
to drag out to size. They go in a .blend in Blender's asset library, so they're in the brush list of every file.
    blender -b --factory-startup --python tools/mountain_brushes.py -- <library folder> [picture.png]"""
import math, os, sys
import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.join(args[0], "mountain_brushes.blend")
N = 512
RIVER = .31 # how hard the river brush digs
line = np.linspace(-1, 1, N, dtype=np.float32)
X, Y = np.meshgrid(line, line)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(rng, x, y):
    """Gradient noise, about -1 to 1."""
    turn = rng.uniform(0, math.tau, (64, 64))
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - xi, y - yi
    def corner(i, j):
        a = turn[(yi + j) % 64, (xi + i) % 64]
        return np.cos(a) * (fx - i) + np.sin(a) * (fy - j)
    u, v = fx ** 3 * (fx * (fx * 6 - 15) + 10), fy ** 3 * (fy * (fy * 6 - 15) + 10)
    low = corner(0, 0) * (1 - u) + corner(1, 0) * u
    return (low * (1 - v) + (corner(0, 1) * (1 - u) + corner(1, 1) * u) * v) * 1.5


def ridges(rng, scale, layers=6):
    x = X * scale + .35 * noise(rng, X * scale * .8 + 9, Y * scale * .8)
    y = Y * scale + .35 * noise(rng, X * scale * .8, Y * scale * .8 + 5)
    total, size, keep, most = 0, 1.0, 1.0, 0
    for i in range(layers):
        r = (1 - np.abs(noise(rng, x * 2 ** i + 31.7, y * 2 ** i + 17.3))) ** 2
        total, most = total + r * size * keep, most + size
        keep, size = np.clip(r * 1.4, 0, 1), size * .48
    return total / most


def blur(h):
    p = np.pad(h, 1, mode="edge")
    return (p[1:-1, 1:-1] * 4 + (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]) * 2 + p[:-2, :-2] + p[2:, 2:] + p[:-2, 2:] + p[2:, :-2]) / 16


def rain(rng, h, drops, steps=70):
    """Drops run downhill, cutting where they're fast and leaving what they carry where they're slow."""
    h = h.astype(np.float64) * N * .30
    for shower in range(10):
        count = drops // 10
        px, py = rng.uniform(2, N - 3, count), rng.uniform(2, N - 3, count)
        dx = np.zeros(count); dy = np.zeros(count); speed = np.ones(count); water = np.ones(count); load = np.zeros(count)
        for step in range(steps):
            ix, iy = px.astype(int), py.astype(int)
            u, v = px - ix, py - iy
            a, b, c, d = h[iy, ix], h[iy, ix + 1], h[iy + 1, ix], h[iy + 1, ix + 1]
            gx, gy = (b - a) * (1 - v) + (d - c) * v, (c - a) * (1 - u) + (d - b) * u
            here = (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v
            dx, dy = dx * .1 - gx * .9, dy * .1 - gy * .9
            far = np.maximum(np.hypot(dx, dy), 1e-6)
            dx, dy = dx / far, dy / far
            nx, ny = np.clip(px + dx, 1, N - 3), np.clip(py + dy, 1, N - 3)
            jx, jy = nx.astype(int), ny.astype(int)
            s, t = nx - jx, ny - jy
            there = (h[jy, jx] * (1 - s) + h[jy, jx + 1] * s) * (1 - t) + (h[jy + 1, jx] * (1 - s) + h[jy + 1, jx + 1] * s) * t
            fall = there - here
            holds = np.maximum(-fall, .01) * speed * water * 4
            drop = np.where(fall > 0, np.minimum(fall, load), np.where(load > holds, (load - holds) * .3, -np.minimum((holds - load) * .3, -fall)))
            drop *= .5
            load -= drop
            spots = np.concatenate([iy * N + ix, iy * N + ix + 1, (iy + 1) * N + ix, (iy + 1) * N + ix + 1])
            parts = np.concatenate([(1 - u) * (1 - v), u * (1 - v), (1 - u) * v, u * v]) * np.tile(drop, 4)
            h += np.bincount(spots, parts, N * N).reshape(N, N)
            speed = np.sqrt(np.maximum(speed ** 2 - fall, .01))
            water *= .98
            px, py = nx, ny
        h = h * .8 + blur(h) * .2
    return (h / (N * .30)).astype(np.float32)


R = np.hypot(X, Y)
def peak(rng):
    lean = R + .10 * noise(rng, X * 2 + 3, Y * 2 + 3)
    return np.clip(1 - lean * 1.08, 0, 1) ** 1.25 * (.50 + .85 * ridges(rng, 1.7))

def ridge(rng):
    y = Y + .16 * noise(rng, X * 1.6 + 7, X * 0 + 2.5)
    spine = np.clip(1 - np.abs(y) / .60, 0, 1) ** 1.15 * smooth(1.0, .35, np.abs(X))
    return spine * (.50 + .85 * ridges(rng, 2.1))

def range_(rng):
    return smooth(1.0, .30, R) * np.clip(ridges(rng, 2.5) - .12, 0, 1) * 1.4

def hills(rng):
    return smooth(1.0, .25, R) * (.55 + .45 * noise(rng, X * 1.9 + 4, Y * 1.9 + 8) + .10 * noise(rng, X * 5, Y * 5))

def mesa(rng):
    far = R + .13 * noise(rng, X * 2.2 + 5, Y * 2.2 + 1) + .035 * noise(rng, X * 8, Y * 8)
    return .30 * smooth(.95, .55, far) + .70 * smooth(.66, .55, far) + .03 * noise(rng, X * 5 + 2, Y * 5) * smooth(.66, .5, far)

# name, what makes it, raindrops, strength
KINDS = [("Mountain Peak", peak, 90000, .7), ("Mountain Ridge", ridge, 90000, .6), ("Mountain Range", range_, 90000, .5),
         ("Rolling Hills", hills, 0, .38), ("Mesa", mesa, 15000, .6)]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_grid_add()
bpy.ops.object.mode_set(mode="SCULPT") # some brush settings only exist while sculpting
pictures, brushes = [], set()
for i, (name, make, drops, strength) in enumerate(KINDS):
    rng = np.random.default_rng(40 + i)
    h = make(rng)
    if drops:
        h = rain(rng, h, drops)
    h = np.clip(h, 0, None) * smooth(.99, .86, R) # nothing at the brush's edge, so it leaves no step
    h /= h.max()
    pictures.append(h)
    image = bpy.data.images.new(name, N, N, float_buffer=True, is_data=True)
    image.pixels.foreach_set(np.stack([h, h, h, np.ones_like(h)], -1).astype(np.float32).ravel())
    image.pack()
    tex = bpy.data.textures.new(name, "IMAGE")
    tex.image, tex.extension = image, "CLIP"
    b = bpy.data.brushes.new(name, mode="SCULPT")
    b.sculpt_brush_type, b.stroke_method, b.sculpt_plane = "DRAW", "ANCHORED", "Z"
    b.curve_distance_falloff_preset = "CONSTANT"
    b.texture, b.texture_slot.map_mode = tex, "AREA_PLANE"
    b.strength, b.use_pressure_strength, b.use_pressure_size = strength, False, False
    b.asset_mark()
    b.asset_data.description = "Drag from the middle outwards to pull it up to size"
    b.asset_data.author = "Bay 13"
    gy, gx = np.gradient(h * 60) # a hillshade for its picture in the list
    lit = np.clip((gx * .55 - gy * .55 + .65) / np.sqrt(gx ** 2 + gy ** 2 + 1), .02, 1)
    small = lit[::4, ::4] * (.35 + .65 * smooth(1, .9, R[::4, ::4]))
    p = b.preview_ensure()
    p.image_size = (128, 128)
    p.image_pixels_float.foreach_set(np.stack([small, small, small, np.ones_like(small)], -1).astype(np.float32).ravel())
    brushes.add(b)

# And one to drag along the ground, which digs a river. Blender shares one size between brushes unless told
# not to, so how wide it is comes from there.
b = bpy.data.brushes.new("River", mode="SCULPT")
b.sculpt_brush_type, b.stroke_method, b.sculpt_plane, b.direction = "DRAW", "SPACE", "Z", "SUBTRACT"
b.curve_distance_falloff_preset = "SMOOTH"
b.strength, b.spacing, b.use_pressure_strength, b.use_pressure_size = RIVER, 8, False, False
b.use_smooth_stroke, b.smooth_stroke_radius, b.smooth_stroke_factor = True, 40, .85 # it trails the mouse, for smooth bends
b.asset_mark()
b.asset_data.description = "Drag along the ground to dig a river. Go over it again to dig deeper"
b.asset_data.author = "Bay 13"
bend = np.abs(X[::4, ::4] - .35 * np.sin(Y[::4, ::4] * 3))
blue = smooth(.30, .24, bend)[..., None]
seen = (1 - blue) * (np.array([.62, .52, .34]) * smooth(.5, .4, bend)[..., None] + np.array([.28, .40, .14]) * smooth(.4, .5, bend)[..., None]) + blue * np.array([.10, .38, .45])
p = b.preview_ensure()
p.image_size = (128, 128)
p.image_pixels_float.foreach_set(np.concatenate([seen, np.ones((128, 128, 1))], -1).astype(np.float32).ravel())
brushes.add(b)

# And one that levels: what it's dragged over goes to the height of the ground where the stroke started.
b = bpy.data.brushes.new("Level Ground", mode="SCULPT")
b.sculpt_brush_type, b.stroke_method, b.sculpt_plane = "PLANE", "SPACE", "AREA"
b.curve_distance_falloff_preset = "SMOOTH"
b.use_original_plane = b.use_original_normal = True
b.stabilize_plane = b.stabilize_normal = 1.0 # holds the height it started at, which Blender only does with AREA above
b.plane_height = b.plane_depth = 1.0 # reaches as far up and down as the brush is wide
b.normal_radius_factor, b.area_radius_factor = 2.0, .1 # the height of the very spot that's clicked, but the slope of all
# around it, so starting on a bump doesn't level at a tilt
b.strength, b.spacing, b.use_pressure_strength, b.use_pressure_size = .7, 8, False, False
b.asset_mark()
b.asset_data.description = "Start on ground that's the height you want, then drag over what's too high or too low"
b.asset_data.author = "Bay 13"
line_at = np.where(X[::4, ::4] < 0, .1, .1 + .45 * np.abs(np.sin(X[::4, ::4] * 7)))
under = smooth(-.02, .02, line_at - Y[::4, ::4])[..., None]
seen = under * np.array([.28, .42, .14]) + (1 - under) * np.array([.45, .55, .68])
p = b.preview_ensure()
p.image_size = (128, 128)
p.image_pixels_float.foreach_set(np.concatenate([seen, np.ones((128, 128, 1))], -1).astype(np.float32).ravel())
brushes.add(b)

os.makedirs(args[0], exist_ok=True)
bpy.data.libraries.write(OUT, brushes, fake_user=True, compress=True)
print("BRUSHES saved", OUT, os.path.getsize(OUT) // 1024, "KB")
if len(args) > 1:
    shades = []
    for h in pictures:
        gy, gx = np.gradient(h * 60)
        shades.append(np.clip((gx * .55 - gy * .55 + .65) / np.sqrt(gx ** 2 + gy ** 2 + 1), 0, 1))
    row = np.concatenate(shades, 1)
    im = bpy.data.images.new("sheet", row.shape[1], N)
    im.pixels.foreach_set(np.stack([row, row, row, np.ones_like(row)], -1).astype(np.float32).ravel())
    im.scale(row.shape[1] // 2, N // 2)
    im.filepath_raw, im.file_format = args[1], "PNG"
    im.save()
