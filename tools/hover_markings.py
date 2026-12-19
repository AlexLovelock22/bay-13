"""Draws the hoverblade's lettering and panel lines -> art/hover_marks.png, hover_dents.png.

    python tools/hover_markings.py      (needs Pillow; then run tools/bake_part.py -- hover)

Seen from above, with the block it's fixed to at the top. Only the front quarter of the ring is used.
"""
import math, os
from PIL import Image, ImageDraw, ImageFont

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
WIDE, MM, C = 1.50, 2.0, .06                                             # as in bake_part.py; pixels; as in make_hover.py
W = int(WIDE * 1000 * MM)
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
ink, dent = Image.new("RGBA", (W, W), CLEAR), Image.new("L", (W, W), 255)
d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def spot(r, degrees):
    t = math.radians(degrees)
    return W / 2 + r * math.sin(t) * 1000 * MM, W / 2 + (C + r * math.cos(t)) * 1000 * MM


def text(words, size, r, degrees):
    box = font(size).getbbox(words)
    tile = Image.new("RGBA", (box[2] - box[0] + 8, box[3] - box[1] + 8), CLEAR)
    ImageDraw.Draw(tile).text((4 - box[0], 4 - box[1]), words, font=font(size), fill=BLACK)
    tile = tile.rotate(degrees, expand=True, resample=Image.BICUBIC)
    x, y = spot(r, degrees)
    ink.alpha_composite(tile, (int(x - tile.width / 2), int(y - tile.height / 2)))


for t in (-14.5, 14.5):                                                  # seams between the armour's segments
    g.line([spot(r, t) for r in (.40, .60)], fill=0, width=int(3 * MM))
for lo, hi in ((-32.5, -16.5), (16.5, 32.5)):                            # and a line round the inside of each
    g.line([spot(.478, lo + (hi - lo) * i / 20) for i in range(21)], fill=0, width=int(2 * MM), joint="curve")
for t in (-10.5, 10.5):                                                  # short notches in from the edge
    for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
        draw.line([spot(.470, t), spot(.486, t)], fill=fill, width=int(6 * MM))
text("HB-04", 25, .500, -24)
text("ANTI-GRAV", 12, .524, -24)
text("CAUTION:", 13, .496, 24)
text("HIGH MAG FIELD", 11, .514, 24)
ink.save(os.path.join(ART, "hover_marks.png"))
dent.save(os.path.join(ART, "hover_dents.png"))
