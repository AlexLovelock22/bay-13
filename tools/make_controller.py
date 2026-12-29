"""Makes build/controller.png, the controller on the controls page (build/pad_board.gd), from a photo:
    python tools/make_controller.py Microsoft-Xbox-One-controller.jpg
The photo's by Evan-Amos and in the public domain: https://commons.wikimedia.org/wiki/File:Microsoft-Xbox-One-controller.jpg
It's cut out, turned level, and the logo's painted out, as that's a trademark whoever took the photo. Prints SPOTS for pad_board.gd.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TURN = np.array([[10.665, 3.608, 950.124], [-3.608, 10.665, 531.775], [0.0, 0.0, 1.0]])  # level millimetres or so -> the photo
SCALE = 7.6  # pixels to one of those
SEEN = 2073 / 2016  # the places below were measured on a smaller copy
LOGO, LOGO_SIZE = (823 * SEEN, 326 * SEEN), 86
SPOTS = {  # where each button is, and how big
    "JOY_BUTTON_LEFT_SHOULDER": (365, 372, 60), "JOY_BUTTON_RIGHT_SHOULDER": (1135, 128, 60),
    "JOY_BUTTON_BACK": (800, 549, 44), "JOY_BUTTON_START": (1034, 473, 44),
    "JOY_BUTTON_Y": (1273, 270, 62), "JOY_BUTTON_B": (1429, 360, 62), "JOY_BUTTON_A": (1380, 495, 62), "JOY_BUTTON_X": (1220, 415, 62),
    "RCPadIcons.LEFT": (537, 595, 102), "JOY_BUTTON_LEFT_STICK": (505, 635, 146), "RCPadIcons.RIGHT": (1290, 645, 102), "JOY_BUTTON_RIGHT_STICK": (1260, 685, 146),
    "JOY_BUTTON_DPAD_UP": (790, 768, 42), "JOY_BUTTON_DPAD_RIGHT": (922, 820, 42), "JOY_BUTTON_DPAD_DOWN": (875, 948, 42), "JOY_BUTTON_DPAD_LEFT": (745, 888, 42),
}

photo = Image.open(sys.argv[1]).convert("RGB")
wide, tall = photo.size
flood = photo.copy()
for corner in [(0, 0), (wide - 1, 0), (0, tall - 1), (wide - 1, tall - 1)]:
    ImageDraw.floodfill(flood, corner, (255, 0, 255), thresh=30)
outside = (np.asarray(flood) == (255, 0, 255)).all(axis=2)
pixels = np.asarray(photo).astype(float)
near = np.asarray(Image.fromarray((outside * 255).astype("uint8")).filter(ImageFilter.MaxFilter(9))) > 0
alpha = np.ones((tall, wide))
alpha[near] = np.clip((255 - pixels.mean(axis=2)[near]) / (255 - 60), 0, 1)
alpha[outside] = 0
pixels[near] = np.minimum(pixels[near], 45)  # no white left round the edge

# The panel's own shade, carried across from round the logo.
y, x = np.mgrid[0:tall, 0:wide]
part = tuple(slice(int(c - LOGO_SIZE - 3), int(c + LOGO_SIZE + 3)) for c in reversed(LOGO))
hole = ((x - LOGO[0]) ** 2 + (y - LOGO[1]) ** 2 < LOGO_SIZE ** 2)[part]
patch = pixels[part].copy()
patch[hole] = patch[~hole].mean(axis=0)
for _ in range(4000):
    patch[hole] = ((np.roll(patch, 1, 0) + np.roll(patch, -1, 0) + np.roll(patch, 1, 1) + np.roll(patch, -1, 1)) / 4)[hole]
pixels[part] = patch

pixels = 255 * (pixels / 255) ** 0.8  # it's black, on a dark page
cut = Image.fromarray(np.dstack([pixels * alpha[..., None], alpha * 255]).clip(0, 255).astype("uint8"), "RGBA")
middle = 700
to = TURN @ np.array([[1 / SCALE / 2, 0, -middle / SCALE], [0, 1 / SCALE / 2, -middle / SCALE], [0, 0, 1]])
level = cut.transform((middle * 4, middle * 4), Image.PERSPECTIVE, to.flatten()[:8], Image.BICUBIC).resize((middle * 2, middle * 2), Image.BOX)
box = level.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
done = np.asarray(level.crop(box)).astype(float)
done[..., :3] = np.where(done[..., 3:] > 0, done[..., :3] * 255 / np.maximum(done[..., 3:], 1), 0)
picture = Image.fromarray(done.clip(0, 255).astype("uint8"), "RGBA")
picture.save(os.path.join(os.path.dirname(__file__), "..", "build", "controller.png"))
print("SIZE", picture.size)
back = np.linalg.inv(TURN)
for name, (u, v, r) in SPOTS.items():
    at = back @ np.array([u * SEEN, v * SEEN, 1.0]) * SCALE + middle
    print("\t%s: [Vector2(%d, %d), %.0f.0]," % (name, round(at[0] - box[0]), round(at[1] - box[1]), r * SEEN / 11.26 * SCALE))
