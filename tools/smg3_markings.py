"""Draws the SG-03's lettering and panel lines -> art/smg3_marks.png, smg3_dents.png.

    python tools/smg3_markings.py      (needs Pillow; then run tools/bake_part.py -- smg3)

Three bands, bottom to top: what's seen from the gun's +side, from its other side, and from above.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, WIDE = (-0.40, 1.00), 0.45                                         # along the gun, and each band's height: FLAT in bake_part.py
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
        [[(.142, .2), (.142, .040), (.128, .026), (.128, -.2)], [(-.140, .036), (-.140, .2)]],
        [(f, v, .015) for f in (.709, .721) for v in (.030, -.062)],
        [(.157, .040), (.305, .040), (.305, -.040), (.157, -.068), (.305, -.068), (.180, -.040), (.657, .034), (.350, .034), (.350, -.034), (.510, -.034), (.510, .034), (.115, .054), (-.120, .054)])
    letter(ink, "SG-03", 40, .228, .072, flip, .8)                       # on the slope, so it's seen at an angle from the side
    turn = -1 if flip else 1                                             # the triangle comes first as it's read
    sign = Image.new("RGBA", (28 * MM, 26 * MM), (20, 20, 22, 0))
    t = ImageDraw.Draw(sign)
    at = lambda points: [(a * MM * .60, b * MM * .60) for a, b in points]
    t.polygon(at([(23, 2), (2, 40), (44, 40)]), fill=(235, 120, 8, 255), outline=BLACK, width=int(1.8 * MM))
    t.polygon(at([(24, 12), (18, 26), (23, 26), (21, 36), (29, 22), (24, 22), (26, 12)]), fill=BLACK)
    place(ink, sign, -.052 - turn * .041, -.011, flip)
    letter(ink, "CAUTION", 15, -.052 + turn * .019, -.012, flip)
    sides.append((ink, dent))
above = band([[(.142, k * .036), (.142, k * .2)] for k in (1, -1)] + [[(.142, k * .098), (.060, k * .098), (.044, k * .082), (-.212, k * .082)] for k in (1, -1)] + [[(.500, k * .040), (.500, k * .2)] for k in (1, -1)],
             [(f, k * .080, k * .015) for k in (1, -1) for f in (.709, .721)],
             [(f, k * s) for k in (1, -1) for f, s in ((.157, .058), (.305, .058), (.305, .098), (.128, .108), (-.195, .094), (.346, .066), (.346, .118), (.660, .066), (.660, .118), (.487, .066), (.513, .118))])
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "smg3_%s.png" % name))
