"""Makes the marks shots leave (build/scorch.gd) from scratch -> build/scorch_*.png, and what glows in them -> build/scorch_*_hot.png.

    python tools/make_scorch.py      (needs numpy and Pillow)
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build")
rng = np.random.default_rng(14)


def cloud(n, rough, coarse=1.0):
    """Cloudy noise from 0 to 1. The higher rough is, the softer."""
    f = np.hypot(np.fft.fftfreq(n)[:, None], np.fft.fftfreq(n)[None]) * n
    x = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) / np.maximum(f, coarse) ** rough * (f > 0)).real
    return np.clip(.5 + x / x.std() * .22, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def round_(n):
    y, x = (np.mgrid[:n, :n] + .5) / n * 2 - 1
    return np.hypot(x, y), np.arctan2(y, x)


def rays(angle, many, wide):
    """Streaks thrown outwards, by direction: how far each reaches."""
    reach = np.zeros_like(angle)
    for _ in range(many):
        off = np.abs((angle - rng.uniform(-np.pi, np.pi) + np.pi) % (2 * np.pi) - np.pi)
        reach = np.maximum(reach, rng.uniform(.3, 1) * np.exp(-(off / rng.uniform(wide * .4, wide)) ** 2))
    return reach


def save(name, rgb, alpha):
    img = np.dstack([np.broadcast_to(c, alpha.shape) for c in rgb] + [alpha])
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "scorch_%s.png" % name))


def heat(name, x):
    """Black, through red and orange, to nearly white."""
    x = np.clip(x, 0, 1)
    save(name + "_hot", (np.clip(x * 1.9, 0, 1), np.clip(x * 1.25 - .22, 0, 1) ** 1.2, np.clip(x * 1.3 - .75, 0, 1)), np.ones_like(x))


def cracks(n, wide):
    return np.exp(-(np.abs(cloud(n, 1.7, 3) - .5) / wide) ** 2)


if __name__ == "__main__":
    for i in (1, 2):                                                        # what plasma leaves
        n = 512
        d, angle = round_(n)
        big, small = cloud(n, 1.7, 2), cloud(n, 1.0, 8)
        edge = d + (big - .5) * .45 - .30 * rays(angle, 26, .10)
        soot = step(.80, .22, edge) * (.62 + .5 * small)
        soot = np.maximum(soot, step(.50, .20, d + (big - .5) * .3) * .94) * step(1, .84, d)
        ash = step(.30, .05, d + (small - .5) * .3) * .055                  # paler in the middle, where it's burnt right away
        tone = .012 + ash + .02 * small
        save("burn_%d" % i, (tone * 1.05, tone, tone * .95), soot)
        heat("burn_%d" % i, (cracks(n, .035) * step(.62, .15, d + (big - .5) * .4) + .35 * step(.35, .0, d + (small - .5) * .4)) * step(.8, .5, d))
    n = 128
    d, angle = round_(n)                                                    # a rail's hole
    small = cloud(n, 1.2, 3)
    hole = step(.26, .19, d + (small - .5) * .10)
    soot = step(.75, .16, d + (small - .5) * .5 - .28 * rays(angle, 14, .12)) * .80
    lip = np.exp(-((d - .27 - (small - .5) * .08) / .05) ** 2)
    save("hole", [.010 + .16 * lip * (1 - hole)] * 3, np.maximum(np.maximum(hole, soot), lip * .8) * step(1, .85, d))
    heat("hole", 1.1 * step(.30, .10, d + (small - .5) * .12) + .8 * lip + .25 * step(.5, .2, d))
    small = cloud(n, 1.2, 3)                                                # and an SMG's pock
    pit = step(.34, .16, d + (small - .5) * .25)
    chipped = np.exp(-((d - .42 - (small - .5) * .3) / .10) ** 2) * (.4 + .8 * small)
    save("pock", [.015 + .30 * chipped * (1 - pit)] * 3, np.maximum(np.maximum(pit * .92, step(.85, .3, d + (small - .5) * .5) * .45), chipped * .6) * step(1, .85, d))
    heat("pock", .9 * step(.30, .06, d + (small - .5) * .2))
