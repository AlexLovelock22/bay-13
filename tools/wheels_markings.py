"""Draws the lettering and panel lines of the wheels make_wheels.py makes -> art/wheel<tier>_marks.png, wheel<tier>_dents.png.

    python tools/wheels_markings.py 1      (needs Pillow; then run tools/bake_part.py -- wheel1)

As wheel_markings.py does the WH-04's: seen from outside, straight along the axle, and only the first third of a turn is used. On the rubber,
dark in the dents picture means raised.
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont
from wheel_tiers import SIZES, MAIN

TIER = int(sys.argv[1])
TYRE = SIZES[TIER]
ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
WIDE, MM = 1.50, 2.0                                                     # as in bake_part.py; pixels
W = int(WIDE * 1000 * MM)
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
ink, dent = Image.new("RGBA", (W, W), CLEAR), Image.new("L", (W, W), 255)
d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))
FIRST, LAST, HUB, TIP, SHIFT0, SHIFT1 = {1: (.175, .456, 43, 19, 0, 0), 2: (.172, .456, 51, 27, 0, 0), 3: (.170, .450, 58, 34, 2.5, 1), 5: (.170, .430, 58, 34.5, 3, 1.2)}[TIER]   # its blade() in make_wheels.py


def spot(r, t):
    return W / 2 + r * math.sin(t) * 1000 * MM, W / 2 - r * math.cos(t) * 1000 * MM


def blade(r, across):
    """On the painted blade: how far out, as if the WH-04's, and how far across it from its middle (-1 to 1)."""
    s = (r - FIRST) / (LAST - FIRST)
    half = math.radians(HUB + (TIP - HUB) * s ** .9) / 2
    return spot(r * TYRE.k, MAIN + TYRE.swept(r * TYRE.k) + math.radians(SHIFT0 + (SHIFT1 - SHIFT0) * s) + across * half)


def line(points, wide=2.6):
    g.line(points, fill=0, width=int(wide * MM * max(TYRE.k, .75)), joint="curve")


def words(what, size, at, turn, onto, fill):
    box = font(size).getbbox(what)
    tile = Image.new("RGBA", (box[2] - box[0] + 8, box[3] - box[1] + 8), (0, 0, 0, 0))
    ImageDraw.Draw(tile).text((4 - box[0], 4 - box[1]), what, font=font(size), fill=fill)
    tile = tile.rotate(turn, expand=True, resample=Image.BICUBIC)
    onto.paste(tile, (int(at[0] - tile.width / 2), int(at[1] - tile.height / 2)), tile)


def across(r, a, b):
    line([blade(r, a + (b - a) * i / 20) for i in range(21)])


def slots(r, a, b, n, step=.022, wide=8):
    """A few slots in the blade."""
    for i in range(n):
        ends = blade(r + i * step, a), blade(r + i * step, b)
        for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
            draw.line(ends, fill=fill, width=int(wide * MM * TYRE.k))


def label(size, r, a, b):
    """The wheel's name, along a line across the blade."""
    (x0, y0), (x1, y1) = blade(r, a), blade(r, b)
    words("WH-0%d" % TIER, size, ((x0 + x1) / 2, (y0 + y1) / 2), -math.degrees(math.atan2(y1 - y0, x1 - x0)), ink, BLACK)


if TIER == 1:                                                            # the plainest: one line, and its name
    across(.400, -.97, .97)
    label(13, .345, -.6, .6)
elif TIER == 2:
    across(.225, -.97, .97)
    across(.418, -.97, .97)
    label(13.5, .368, -.12, .92)
    slots(.262, .28, .66, 2, .026)
elif TIER == 3:
    across(.232, -.98, .98)
    across(.402, -.98, .98)
    line([blade(.232 + .17 * i / 20, .66) for i in range(21)])
    slots(.272, .02, .40, 2, .024)
    label(23, .367, -.58, .34)
else:                                                                    # beside its spine
    across(.222, -.98, .98)
    line([blade(.222 + .172 * i / 20, -.66) for i in range(21)])
    across(.394, -.98, .20)
    slots(.252, -.46, -.12, 3, .022)
    label(21, .362, -.56, .16)
if TIER == 1:                                                            # on the side of the tyre, which is bare
    middle = TYRE.rim + (TYRE.radius - TYRE.tread) * .053 + .035
    for t, what in ((math.radians(30), "RC26"), (math.radians(90), "AT-490")):
        words(what, 17, spot(middle, t), -math.degrees(t), dent, (0, 0, 0, 255))
else:                                                                    # on the rubber lugs
    for k, what in ((1, "RC26"), (3, "AT-%d" % (round(TYRE.radius * 100) * 10))):
        t = (k + .60 * TYRE.slant / .6 + .02) * math.tau / 12
        words(what, 21 if TIER > 2 else 13, spot(.829 * TYRE.radius, t), -math.degrees(t), dent, (0, 0, 0, 255))
ink.save(os.path.join(ART, "wheel%d_marks.png" % TIER))
dent.save(os.path.join(ART, "wheel%d_dents.png" % TIER))
