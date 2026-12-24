"""Makes the faint marks on the breaker's yard's loading screen -> build/curtain_ground.png (build/curtain.gdshader). It repeats both ways.
Red is rock, split into flat faces, and green is blades of grass. Half way is no mark at all.

    python tools/make_curtain_ground.py      (needs numpy and pillow)
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
rng = np.random.default_rng(13)


def faces(many, wide):
    """Flat faces, each a shade of its own and a little lighter towards one side. Wide ones, like layers of rock."""
    y, x = np.mgrid[0:SIZE, 0:SIZE] / SIZE
    near, which, over = np.full((SIZE, SIZE), 9.0), np.zeros((SIZE, SIZE), int), np.zeros((SIZE, SIZE))
    for i, (px, py) in enumerate(rng.random((many, 2))):
        dx, dy = (x - px + .5) % 1 - .5, (y - py + .5) % 1 - .5
        far = np.abs(dx + dy * .4) / wide + np.abs(dy - dx * .3) * wide
        closer = far < near
        near[closer], which[closer], over[closer] = far[closer], i, (dx * .5 - dy)[closer]
    shade, tilt = rng.random(many), rng.uniform(-1, 1, many)
    return shade[which] + over * tilt[which] * 3


def blades(many):
    """Long thin blades, each a shade of its own, in tufts."""
    big = 2
    made = Image.new("L", (SIZE * big, SIZE * big), 110)
    draw = ImageDraw.Draw(made)
    roots = rng.random((many // 14, 2))
    for i in range(many):
        x, y = (roots[i % len(roots)] + rng.normal(0, .022, 2)) % 1 * SIZE * big
        tall, lean = rng.uniform(.07, .19) * SIZE * big, rng.normal(.10, .28)
        t = np.linspace(0, 1, 9)
        half = rng.uniform(3, 6.5) * (1 - t) ** .8
        along = x + lean * tall * t ** 1.8
        up = y - tall * t
        shape = list(zip(along - half, up)) + list(zip(along + half, up))[::-1]
        shade = int(rng.uniform(40, 235))
        for ox in (-SIZE * big, 0, SIZE * big):
            for oy in (0, SIZE * big):
                draw.polygon([(a + ox, b + oy) for a, b in shape], fill=shade)
    return np.asarray(made.resize((SIZE, SIZE), Image.LANCZOS), float) / 255


def even(x):
    return np.clip(.5 + (x - np.median(x)) / (np.percentile(x, 98) - np.percentile(x, 2)), 0, 1)


rock = even(faces(46, 1.35) * .7 + faces(210, 1.25) * .3)
Image.fromarray((np.stack([rock, even(blades(2600)), rock * 0], 2) * 255).round().astype(np.uint8)).save(
    Path(__file__).resolve().parent.parent / "build" / "curtain_ground.png", optimize=True)
print("MADE curtain_ground")
