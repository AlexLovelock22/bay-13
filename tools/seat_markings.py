"""Draws the pilot seat's lettering and panel lines -> art/seat_marks.png, seat_dents.png.

    python tools/seat_markings.py      (needs Pillow; then run tools/bake_part.py -- seat)

Three bands, bottom to top: what's seen from its +side, from its other side, and from above (nothing).
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, TALL = (-0.25, 0.75), (-0.25, 1.25)                                # as in bake_part.py, from the seat's origin
MM = 2                                                                   # pixels
W, H = 1000 * MM, 1500 * MM
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda u: H - u * 1000 * MM                                          # up from its floor, as in make_seat.py
BLACK = (20, 20, 22, 235)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def place(ink, tile, f, u, flip):
    ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(X(f) - tile.width / 2), int(Y(u) - tile.height / 2)))


def letter(ink, text, size, f, u, flip):
    box = font(size).getbbox(text)
    tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), (20, 20, 22, 0))
    ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
    place(ink, tile, f, u, flip)


sides = []
for flip in (True, False):
    ink, dent = Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255)
    g = ImageDraw.Draw(dent)
    for line in ([(-.25, 1.125), (-.10, 1.125)], [(-.25, .985), (-.06, .985)], [(-.25, .540), (-.165, .540), (-.05, .425), (.12, .425)], [(.02, .345), (.14, .345)]):
        g.line([(X(f), Y(u)) for f, u in line], fill=0, width=int(2.6 * MM), joint="curve")
    letter(ink, "PC-68", 36, -.177, 1.052, flip)
    letter(ink, "PILOT SEAT", 14, -.177, 1.018, flip)
    sign = Image.new("RGBA", (46 * MM, 42 * MM), (20, 20, 22, 0))
    t = ImageDraw.Draw(sign)
    t.polygon([(23 * MM, 2 * MM), (2 * MM, 40 * MM), (44 * MM, 40 * MM)], fill=(235, 150, 8, 255), outline=BLACK, width=3 * MM)
    t.rectangle([21 * MM, 14 * MM, 25 * MM, 28 * MM], fill=BLACK)
    t.rectangle([21 * MM, 31 * MM, 25 * MM, 35 * MM], fill=BLACK)
    place(ink, sign, .045, .385, flip)
    sides.append((ink, dent))
above = (Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255))
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "seat_%s.png" % name))
