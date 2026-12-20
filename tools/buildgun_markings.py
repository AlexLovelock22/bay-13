"""Draws the build gun's lettering and panel lines -> art/buildgun_marks.png, buildgun_dents.png.

    python tools/buildgun_markings.py      (needs Pillow; then run tools/bake_part.py -- buildgun)

Three bands, bottom to top: what's seen from the gun's +side, from its other side, and from above.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, WIDE = (-0.45, 0.45), 0.50                                         # as in bake_part.py: along the gun, and each band's height
MM = 3                                                                   # pixels
W, H = int((LONG[1] - LONG[0]) * 1000 * MM), int(WIDE * 1000 * MM)
BLACK = (20, 20, 22, 235)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda v: H / 2 - v * 1000 * MM                                      # v: up, or sideways in the top band
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def band(lines, slots, rivets):
    ink, dent = Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255)
    d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
    for points in lines:
        g.line([(X(f), Y(v)) for f, v in points], fill=0, width=int(2.2 * MM), joint="curve")
    for f, v, length, lean in slots:                                     # short dark slots
        for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
            draw.line([(X(f), Y(v)), (X(f + lean), Y(v + length))], fill=fill, width=int(6 * MM))
    for f, v in rivets:
        x, y, r = X(f), Y(v), 3 * MM
        g.ellipse([x - r, y - r, x + r, y + r], fill=90, outline=0, width=MM)
    return ink, dent


def letter(ink, text, size, f, v, flip, tall=1.0):
    """Centred at (f, v). From the +side the gun points left, so it's drawn the other way round there."""
    box = font(size).getbbox(text)
    tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), (20, 20, 22, 0))
    ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
    place(ink, tile.resize((tile.width, int(tile.height * tall))), f, v, flip)


def place(ink, tile, f, v, flip):
    ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(X(f) - tile.width / 2), int(Y(v) - tile.height / 2)))


sides = []
for flip in (True, False):
    ink, dent = band(
        [[(-.084, .25), (-.084, .118)], [(-.084, -.25), (-.084, -.098)], [(.400, -.078), (.180, -.078), (.150, -.108), (.090, -.108)], [(.146, .118), (.060, .118), (.040, .098), (-.040, .098)],
         [(-.372, -.060), (-.230, -.060)]],
        [(-.340, .010, .022, .006), (-.356, .010, .022, .006), (.345, -.118, .018, .0), (.357, -.118, .018, .0), (.369, -.118, .018, .0)], [(.160, -.126), (.040, -.126)])
    letter(ink, "BG-13 BUILD", 30, .250, .078, flip, 1.05)
    letter(ink, "FIELD ASSEMBLY", 10, .318, -.056, flip)
    turn = -1 if flip else 1                                             # the triangle comes first as it's read
    sign = Image.new("RGBA", (46 * MM, 42 * MM), (20, 20, 22, 0))
    t = ImageDraw.Draw(sign)
    t.polygon([(23 * MM, 2 * MM), (2 * MM, 40 * MM), (44 * MM, 40 * MM)], fill=(235, 150, 8, 255), outline=BLACK, width=3 * MM)
    t.rectangle([21 * MM, 14 * MM, 25 * MM, 28 * MM], fill=BLACK)
    t.rectangle([21 * MM, 31 * MM, 25 * MM, 35 * MM], fill=BLACK)
    place(ink, sign.resize((30 * MM, 27 * MM)), .108, .000, flip)
    letter(ink, "CAUTION:", 18, -.225 - turn * .022, .036, flip)
    letter(ink, "ASSEMBLY TOOL", 13, -.225, .014, flip)
    sides.append((ink, dent))
above = band([[(-.084, k * a) for a in (.0, .25)] for k in (1, -1)] + [[(.388, k * .066), (.05, k * .066)] for k in (1, -1)] + [[(-.225, k * a) for a in (.0, .25)] for k in (1, -1)],
             [(-.365, k * .050, k * .016, 0) for k in (1, -1)], [])
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "buildgun_%s.png" % name))
