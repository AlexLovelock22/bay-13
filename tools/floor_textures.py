"""Draws the Bay 13 floor: 4.5 m of dark steel deck that tiles -> hangar/floor_color.png, _orm.png, _normal.png;
the paint and wear over the whole floor -> hangar/floor_marks.png (red yellow paint, green white paint, blue stains, alpha seams);
and the fine grain on the walls, 1.6 m that tiles -> hangar/detail.png (red, green bumps; blue light and dark).

    python tools/floor_textures.py      (needs Pillow and numpy)
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "hangar")
N, TILE = 2048, 4.5
rng = np.random.default_rng(13)
x, y = np.meshgrid((np.arange(N) + .5) / N * TILE, (np.arange(N) + .5) / N * TILE)
freq = np.hypot(*np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N))
smooth = lambda v, a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))


def noise(low, high, slope):
    f = np.fft.fft2(rng.normal(size=(N, N))) * np.where((freq >= low) & (freq <= high), np.maximum(freq, 1) ** -slope, 0)
    v = np.fft.ifft2(f).real
    flat = np.empty(N * N)
    flat[np.argsort(v, None)] = np.linspace(0, 1, N * N)
    return flat.reshape(N, N)


broad, fine, patch = noise(1, 60, 1.6), noise(30, 900, 1.1), noise(2, 200, 1.5)
# Deck plates: two rows, the joints of one halfway along the plates of the other.
near = np.full((N, N), 9.0)
shade = np.zeros((N, N))
height = np.zeros((N, N))
for r in range(2):
    for c in range(2):
        cx, cy = (c + .5 + r * .5) * 2.25, (r + .5) * 2.25
        dx = np.abs((x - cx + TILE / 2) % TILE - TILE / 2)
        dy = np.abs(y - cy)
        inside = (dx <= 1.125) & (dy <= 1.125)
        edge = np.minimum(1.125 - dx, 1.125 - dy)
        near = np.where(inside, edge, near)
        shade = np.where(inside, (-.12, .10, .05, -.06)[r * 2 + c], shade)
        bolt = np.hypot(dx - 1.02, dy - 1.02)
        height += np.where(inside, .003 * (1 - smooth(bolt, .016, .022)), 0)
joint = 1 - smooth(near, .007, .013)
rim = smooth(near, .05, .012) * (1 - joint)
grime = np.clip(smooth(near, .16, 0) * .5 * patch + smooth(broad, .55, 1) * .6, 0, 1)
tone = (.062 * (1 + shade) * (1 + (fine - .5) * .22) * (1 + (broad - .5) * .35) + rim * fine * .035) * (1 - .45 * grime)
tone = np.where(joint > .5, .010, tone)
color = np.stack([tone * 1.0, tone * 1.02, tone * 1.06], -1)
rough = np.clip(.20 + .20 * patch + .10 * (fine - .5) + .22 * grime - rim * .04 + joint * .4, .12, .9)
height += -.014 * joint - .004 * (1 - smooth(near, .010, .045)) + .0005 * (fine - .5) + .005 * (noise(1, 12, 1.5) - .5)


def save(name, a):
    Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, name))


save("floor_color.png", np.where(color <= .0031308, color * 12.92, 1.055 * np.maximum(color, 1e-6) ** (1 / 2.4) - .055))
save("floor_orm.png", np.stack([1 - joint * .8, rough, np.full((N, N), .35) * (1 - joint)], -1))
step = TILE / N
dx, dy = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * step), (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * step)
k = 1 / np.sqrt(dx * dx + dy * dy + 1)
save("floor_normal.png", np.stack([-dx * k, dy * k, k], -1) * .5 + .5)


# ---------------------------------------------------------------- what's painted on it: seen from above with the window to the right
W, H = 6144, 3584
X0, X1, Z0, Z1 = -10.7, 10.7, -17.6, 19.2                                 # the same numbers are in floor.gdshader
px, py = W / (Z1 - Z0), H / (X1 - X0)
to = lambda x, z: ((z - Z0) * px, (X1 - x) * py)
yellow, white, seams = (Image.new("L", (W, H)) for _ in range(3))
Y, T, S = (ImageDraw.Draw(i) for i in (yellow, white, seams))


def rect(d, x0, x1, z0, z1, v=255):
    (a, b), (c, e) = to(x1, z0), to(x0, z1)
    d.rectangle([min(a, c), min(b, e), max(a, c), max(b, e)], fill=v)


def stripes(x0, x1, z0, z1, wide=.22):
    """Hazard stripes with a thin border."""
    (a, b), (c, e) = to(x1, z0), to(x0, z1)
    a, b, c, e = map(int, (a, b, c, e))
    gx, gy = np.meshgrid(np.arange(a, c) / px, np.arange(b, e) / py)
    on = ((gx + gy) / wide) % 2 < 1
    yellow.paste(Image.fromarray((on * 255).astype(np.uint8)), (a, b))


def text(words, x, z, size, way):
    """Centred at x, z; way: 1 to be read facing the window, -1 facing the blast door."""
    f = ImageFont.truetype(os.path.join(os.environ["WINDIR"], "Fonts", "ARIALNB.TTF" if os.path.exists(os.path.join(os.environ["WINDIR"], "Fonts", "ARIALNB.TTF")) else "arialbd.ttf"), int(size * 1.38 * px))
    l, t, r, b = f.getbbox(words)
    im = Image.new("L", (r - l + 8, b - t + 8))
    d = ImageDraw.Draw(im)
    d.text((4 - l, 4 - t), words, font=f, fill=255)
    n = im.width                                                          # stencilled: thin bridges across the letters
    for k in (.5,):
        d.rectangle([0, im.height * k - 3, n, im.height * k + 3], fill=0)
    im = im.rotate(-90 if way > 0 else 90, expand=True)
    cx, cy = to(x, z)
    white.paste(im, (int(cx - im.width / 2), int(cy - im.height / 2)), im)


for s in (-1, 1):
    a = lambda x0, x1: sorted((s * x0, s * x1))
    rect(Y, *a(7.78, 7.86), -16.2, 17.9)                                  # the walkway's double line
    for k in range(17):
        rect(Y, *a(7.60, 7.68), -15.8 + k * 2, -14.6 + k * 2)
    for z in (-13.9, 4.4):                                                # keep clear of the doors
        stripes(*a(8.05, 8.45), z - 1.75, z + 1.75)
        for e in (-1.75, 1.67):
            rect(Y, *a(8.45, 9.85), z + e, z + e + .08)
    for z0, z1 in ((-16.6, -15.6), (-9.4, -8.4), (10.2, 11.2), (16.9, 17.9)):
        stripes(*a(6.2, 6.75), z0, z1, .16)
    for c in (-1, 1):                                                     # corner brackets round the pad
        x, z = s * 7.18, c * 7.30
        rect(Y, *sorted((x, x - s * .13)), *sorted((z, z - c * 1.7)))
        rect(Y, *sorted((x, x - s * 1.7)), *sorted((z, z - c * .13)))
    for z in (-12.0, -4.0, 9.0, 15.0):                                    # service plates let into the deck
        x0, x1 = a(3.9, 5.3) if abs(z) > 8 else a(8.7, 9.9)
        for g, v in ((0, 255), (.022, 0)):
            rect(S, x0 + g, x1 - g, z - .7 + g, z + .7 - g, v)
        for bx in (x0 + .1, x1 - .1):
            for bz in (z - .6, z + .6):
                cx, cy = to(bx, bz)
                S.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=200)
        for k in range(6):
            rect(S, x0 + .42, x1 - .42, z - .33 + k * .12, z - .285 + k * .12)
stripes(-6.2, 6.2, -16.4, -15.5, .30)                                     # in front of the blast door
rect(Y, -6.2, 6.2, -15.36, -15.28)
text("KEEP CLEAR", 0, -14.1, .75, -1)
text("BAY 13", 0, 12.9, 1.7, 1)
for x in (-3.4, 3.4):                                                     # arrows from the door to the pad
    for z in (-10.9, -9.6):
        T.polygon([to(x - .5, z), to(x, z + .62), to(x + .5, z), to(x + .5, z - .28), to(x, z + .34), to(x - .5, z - .28)], fill=230)
rect(T, -.04, .04, 7.6, 9.4, 200)
for z in (7.6, 8.5, 9.4):
    rect(T, -.35, .35, z - .04, z + .04, 200)

tracks = Image.new("L", (W, H))                                           # years of wheels, from the blast door to the pad and round it
K = ImageDraw.Draw(tracks)
for i in range(46):
    x, drift, gauge = rng.normal(0, 2.4), rng.normal(0, 1.2), rng.uniform(.9, 1.5)
    z0, z1 = (-17.6, rng.uniform(-9, -6.5)) if i % 3 else (rng.uniform(6.5, 9), rng.uniform(13, 19))
    for side in (-gauge, gauge):
        path = [to(x + side + drift * np.sin(t * 1.5) ** 2, z0 + (z1 - z0) * t) for t in np.linspace(0, 1, 24)]
        K.line(path, fill=int(rng.uniform(25, 90)), width=int(rng.uniform(16, 34)))


def big(low, high, slope):
    """Noise over the whole floor."""
    fx, fy = np.meshgrid(np.fft.rfftfreq(W // 2) * (W // 2), np.fft.fftfreq(H // 2) * (H // 2) * W / H)
    q = np.hypot(fx, fy)
    v = np.fft.irfft2(np.fft.rfft2(rng.normal(size=(H // 2, W // 2))) * np.where((q >= low) & (q <= high), np.maximum(q, 1) ** -slope, 0), s=(H // 2, W // 2))
    v = np.clip((v - v.mean()) / v.std() * .28 + .5, 0, 1)
    return np.asarray(Image.fromarray((v * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255.


wear, flakes, stain = big(4, 900, 1.15), big(120, 3000, .7), big(3, 700, 1.5)
left = smooth(wear * .62 + flakes * .55, .36, .47)
track = np.asarray(tracks) / 255.
left = left * (1 - track * .9)
out = np.stack([np.asarray(yellow) / 255. * left, np.asarray(white) / 255. * left, np.clip(smooth(stain, .42, 1.0) * .75 + track * .55, 0, 1), np.asarray(seams) / 255.], -1)
save("floor_marks.png", out)

# ---------------------------------------------------------------- the walls' grain
grain, pits, cloud = noise(60, 1000, .8), noise(40, 500, .5), noise(2, 60, 1.3)
bump = .00022 * (grain - .5) - .0010 * smooth(pits, .975, .998)
marks = Image.new("L", (N * 2, N * 2))                                    # hairline scratches and rubs
M = ImageDraw.Draw(marks)
for i in range(260):
    x, y, t, long = rng.uniform(0, N * 2), rng.uniform(0, N * 2), rng.normal(0, .5) + (np.pi / 2 if i % 3 else 0), rng.exponential(130) + 15
    v, w = int(rng.uniform(40, 200)), 1 if i % 6 else 3
    for ox in (-N * 2, 0, N * 2):
        for oy in (-N * 2, 0, N * 2):
            M.line([x + ox, y + oy, x + ox + np.cos(t) * long, y + oy + np.sin(t) * long], fill=v, width=w)
scratch = np.asarray(marks.resize((N, N), Image.LANCZOS)) / 255.
bump -= .0004 * scratch
step = 1.6 / N
dx, dy = (np.roll(bump, -1, 1) - np.roll(bump, 1, 1)) / (2 * step), (np.roll(bump, -1, 0) - np.roll(bump, 1, 0)) / (2 * step)
tone = .5 + (grain - .5) * .12 + (cloud - .5) * .07 - .28 * smooth(pits, .965, .995) - scratch * .22
save("detail.png", np.stack([.5 - dx * .9, .5 + dy * .9, tone], -1))
print("FLOOR DONE")
