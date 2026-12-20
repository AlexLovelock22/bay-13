"""Draws the aerorods' lettering -> art/rod_marks.png, rod_dents.png.

    python tools/rod_markings.py      (needs Pillow; then run tools/bake_part.py -- rod)

Three bands, bottom to top: what's seen of an end plate from its +side, from its other side, and from above (nothing).
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
MM = 3.0                                                                 # pixels
W, H = int(500 * MM), int(600 * MM)                                      # forward -0.25 to 0.25; up 0.3 either side of the plate's middle
X = lambda f: (f + .25) * 1000 * MM
Y = lambda u: (.30 - u) * 1000 * MM
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def letter(ink, text, size, f, u, flip):
    box = font(size).getbbox(text)
    tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), CLEAR)
    ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
    ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(X(f) - tile.width / 2), int(Y(u) - tile.height / 2)))


sides = []
for flip in (True, False):
    ink, dent = Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255)
    letter(ink, "PC-08", 56, 0, .002, flip)
    sides.append((ink, dent))
above = (Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255))
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "rod_%s.png" % name))
