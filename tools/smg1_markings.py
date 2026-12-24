"""Draws the SG-01's lettering and panel lines -> art/smg1_marks.png, smg1_dents.png.

    python tools/smg1_markings.py      (needs Pillow; then run tools/bake_part.py -- smg1)

Three bands, bottom to top: what's seen from the gun's +side, from its other side, and from above.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, WIDE = (-0.15, 0.25), 0.25                                         # along the gun, and each band's height, before make_smg1.py makes it BIGGER
MM = 8                                                                   # pixels
W, H = int((LONG[1] - LONG[0]) * 1000 * MM), int(WIDE * 1000 * MM)
BLACK = (20, 20, 22, 235)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda v: H / 2 - v * 1000 * MM                                      # v: up, or sideways in the top band
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def band(lines, slots, rivets):
    ink, dent = Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255)
    d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
    for points in lines:
        g.line([(X(f), Y(v)) for f, v in points], fill=0, width=int(1.0 * MM), joint="curve")
    for f, v, length in slots:                                           # short dark slots
        for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
            draw.line([(X(f), Y(v)), (X(f), Y(v + length))], fill=fill, width=int(2.2 * MM))
    for f, v in rivets:
        x, y, r = X(f), Y(v), 1.3 * MM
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
        [[(.062, .12), (.062, -.12)], [(-.088, .024), (-.088, .12)]],
        [(f, v, .008) for f in (.2065, .2125) for v in (.013, -.031)],
        [(.069, .036), (.055, .036), (.150, .034), (.150, -.040), (.130, -.026), (.070, -.045), (-.113, .012), (-.113, -.026), (.165, .034), (.165, -.026)])
    letter(ink, "SG-01", 25, .117, .0475, flip, .8)                      # on the slope, so it's seen at an angle from the side
    turn = -1 if flip else 1                                             # the triangle comes first as it's read
    sign = Image.new("RGBA", (18 * MM, 17 * MM), (20, 20, 22, 0))
    t = ImageDraw.Draw(sign)
    at = lambda points: [(a * MM * .39, b * MM * .39) for a, b in points]
    t.polygon(at([(23, 2), (2, 40), (44, 40)]), fill=(235, 120, 8, 255), outline=BLACK, width=int(1.2 * MM))
    t.polygon(at([(24, 12), (18, 26), (23, 26), (21, 36), (29, 22), (24, 22), (26, 12)]), fill=BLACK)
    place(ink, sign, .006 - turn * .027, -.0065, flip)
    letter(ink, "CAUTION", 9.5, .006 + turn * .0125, -.007, flip)
    sides.append((ink, dent))
above = band([[(.062, k * .024), (.062, k * .12)] for k in (1, -1)] + [[(.062, k * .057), (.020, k * .057), (.010, k * .047), (-.124, k * .047)] for k in (1, -1)],
             [(f, k * .046, k * .008) for k in (1, -1) for f in (.2065, .2125)],
             [(f, k * s) for k in (1, -1) for f, s in ((.070, .034), (.150, .034), (.150, .058), (.054, .062), (-.110, .056), (.165, .034))])
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "smg1_%s.png" % name))
