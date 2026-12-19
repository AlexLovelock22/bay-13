"""Draws the wheel's lettering and panel lines -> art/wheel_marks.png, wheel_dents.png.

    python tools/wheel_markings.py      (needs Pillow; then run tools/bake_part.py -- wheel)

Seen from outside, straight along the axle. Only the first third of a turn is used. On the rubber, dark in the dents
picture means raised.
"""
import math, os
from PIL import Image, ImageDraw, ImageFont

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
WIDE, MM = 1.50, 2.0                                                     # as in bake_part.py; pixels
W = int(WIDE * 1000 * MM)
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
MAIN = math.radians(52)                                                  # as in make_wheel.py
ink, dent = Image.new("RGBA", (W, W), CLEAR), Image.new("L", (W, W), 255)
d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def spot(r, t):
    return W / 2 + r * math.sin(t) * 1000 * MM, W / 2 - r * math.cos(t) * 1000 * MM


def blade(r, across):
    """On the white blade: how far out, and how far across it from its middle (-1 to 1)."""
    s = (r - .170) / .278
    half = math.radians(62 + (37 - 62) * s ** .9) / 2
    return spot(r, MAIN - .62 * max((r - .165) / .29, 0) ** 1.35 + math.radians(2.5 - 1.5 * s) + across * half)


def line(points, wide=2.6):
    g.line(points, fill=0, width=int(wide * MM), joint="curve")


def text(words, size, r, t, turn, onto, fill):
    box = font(size).getbbox(words)
    tile = Image.new("RGBA", (box[2] - box[0] + 8, box[3] - box[1] + 8), (0, 0, 0, 0))
    ImageDraw.Draw(tile).text((4 - box[0], 4 - box[1]), words, font=font(size), fill=fill)
    tile = tile.rotate(turn, expand=True, resample=Image.BICUBIC)
    x, y = spot(r, t) if t is not None else r
    onto.paste(tile, (int(x - tile.width / 2), int(y - tile.height / 2)), tile)


steps = [i / 20 for i in range(21)]
line([blade(.232, -.98 + 1.96 * s) for s in steps])                      # across the blade near the hub, and near the tip
line([blade(.402, -.98 + 1.96 * s) for s in steps])
line([blade(.232 + .17 * s, .62) for s in steps])
for i in range(3):                                                       # three slots
    a, b = blade(.262 + i * .022, .40), blade(.262 + i * .022, .02)
    for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
        draw.line([a, b], fill=fill, width=int(8 * MM))
(x0, y0), (x1, y1) = blade(.372, -.5), blade(.372, .3)
text("WH-04", 25, blade(.367, -.10), None, -math.degrees(math.atan2(y1 - y0, x1 - x0)), ink, BLACK)
for k, words in ((1, "RC26"), (3, "AT-750")):                            # on the rubber lugs
    t = (k + .60) * math.tau / 12
    text(words, 21, .622, t, -math.degrees(t), dent, (0, 0, 0, 255))
ink.save(os.path.join(ART, "wheel_marks.png"))
dent.save(os.path.join(ART, "wheel_dents.png"))
