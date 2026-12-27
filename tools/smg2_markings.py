"""Draws the SG-02's lettering and panel lines -> art/smg2_marks.png, smg2_dents.png.

    python tools/smg2_markings.py      (needs Pillow; then run tools/bake_part.py -- smg2)

Three bands, bottom to top: what's seen from the gun's +side, from its other side, and from above.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, WIDE = (-0.35, 0.80), 0.40                                         # along the gun, and each band's height: FLAT in bake_part.py
MM = 5                                                                   # pixels
W, H = round((LONG[1] - LONG[0]) * 1000 * MM), round(WIDE * 1000 * MM)
BLACK = (20, 20, 22, 235)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda v: H / 2 - v * 1000 * MM                                      # v: up, or sideways in the top band
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def band(lines, slots, rivets):
    ink, dent = Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255)
    d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
    for points in lines:
        g.line([(X(f), Y(v)) for f, v in points], fill=0, width=int(1.6 * MM), joint="curve")
    for f, v, length in slots:                                           # short dark slots
        for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
            draw.line([(X(f), Y(v)), (X(f), Y(v + length))], fill=fill, width=int(3.2 * MM))
    for f, v in rivets:
        x, y, r = X(f), Y(v), 2.0 * MM
        g.ellipse([x - r, y - r, x + r, y + r], fill=90, outline=0, width=MM // 2)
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
        [[(.176, .2), (.176, .036), (.158, .018), (.158, -.2)], [(.008, .046), (.008, .2)]],
        [(f, .028, .014) for f in (.416, .427)] + [(f, -.058, .012) for f in (.396, .406)],
        [(.222, .036), (.222, -.036), (.222, -.062), (.140, -.062), (.256, .031), (.366, .031), (.256, -.031), (.344, -.031), (-.105, .049), (-.004, .049)])
    letter(ink, "SG-02", 34, .092, .077, flip, .8)                       # on the slope, so it's seen at an angle from the side
    letter(ink, "TIER 2 LIGHT", 10, .092, .0575, flip, .85)
    turn = -1 if flip else 1                                             # the triangle comes first as it's read
    sign = Image.new("RGBA", (26 * MM, 24 * MM), (20, 20, 22, 0))
    t = ImageDraw.Draw(sign)
    at = lambda points: [(a * MM * .55, b * MM * .55) for a, b in points]
    t.polygon(at([(23, 2), (2, 40), (44, 40)]), fill=(235, 120, 8, 255), outline=BLACK, width=int(1.8 * MM))
    t.polygon(at([(24, 12), (18, 26), (23, 26), (21, 36), (29, 22), (24, 22), (26, 12)]), fill=BLACK)
    place(ink, sign, -.047 - turn * .037, -.010, flip)
    letter(ink, "CAUTION", 13.5, -.047 + turn * .017, -.011, flip)
    sides.append((ink, dent))
above = band([[(.176, k * .034), (.176, k * .2)] for k in (1, -1)] + [[(.176, k * .088), (.054, k * .088), (.040, k * .074), (-.190, k * .074)] for k in (1, -1)],
             [(f, k * .072, k * .014) for k in (1, -1) for f in (.416, .427)],
             [(f, k * s) for k in (1, -1) for f, s in ((.190, .052), (.222, .052), (.222, .088), (.160, .094), (-.176, .085), (.256, .060), (.256, .106), (.366, .060), (.366, .106))])
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "smg2_%s.png" % name))
