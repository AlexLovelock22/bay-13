"""Draws the rail gun's lettering and panel lines -> art/rail_marks.png, rail_dents.png.

    python tools/rail_markings.py      (needs Pillow; then run tools/bake_part.py -- rail)

With 5 after it, the tier 5 one's -> art/rail5_marks.png, rail5_dents.png. Tiers 2 and 3 have rails_markings.py.

Three bands, bottom to top: what's seen from the gun's +side, from its other side, and from above.
"""
import os, sys
from PIL import Image, ImageDraw, ImageFont, ImageOps

FIVE = "5" in sys.argv[1:]
ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, WIDE = (-0.55, 2.14), 0.60                                         # as in bake_part.py: along the gun, and each band's height
MM = 2.5                                                                 # pixels
W, H = int((LONG[1] - LONG[0]) * 1000 * MM), int(WIDE * 1000 * MM)
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda v: H / 2 - v * 1000 * MM                                      # v: up, or sideways in the top band
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def band(lines, slots, rivets):
    ink, dent = Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255)
    d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
    for points in lines:
        g.line([(X(f), Y(v)) for f, v in points], fill=0, width=int(2.4 * MM), joint="curve")
    for f, v, length, lean in slots:                                     # short dark slots
        for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
            draw.line([(X(f), Y(v)), (X(f + lean), Y(v + length))], fill=fill, width=int(9 * MM))
    for f, v in rivets:
        x, y, r = X(f), Y(v), 3.2 * MM
        g.ellipse([x - r, y - r, x + r, y + r], fill=90, outline=0, width=int(MM))
    return ink, dent


def place(ink, tile, f, v, flip):
    """Centred at (f, v). From the +side the gun points left, so it's drawn the other way round there."""
    ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(X(f) - tile.width / 2), int(Y(v) - tile.height / 2)))


def letter(ink, text, size, f, v, flip, tall=1.0):
    box = font(size).getbbox(text)
    tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), CLEAR)
    ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
    place(ink, tile.resize((tile.width, int(tile.height * tall))), f, v, flip)


def warning(size, color):
    s = size * MM / 46
    sign = Image.new("RGBA", (int(46 * s), int(42 * s)), CLEAR)
    t = ImageDraw.Draw(sign)
    t.polygon([(23 * s, 2 * s), (2 * s, 40 * s), (44 * s, 40 * s)], fill=color, outline=BLACK, width=int(3.5 * s))
    t.polygon([(a * s, b * s) for a, b in ((24, 12), (18, 26), (23, 26), (21, 36), (29, 22), (24, 22), (26, 12))], fill=BLACK)
    return sign


ORANGE, YELLOW = (235, 120, 8, 255), (235, 180, 20, 255)
sides = []
for flip in (True, False):
    turn = -1 if flip else 1                                             # what comes first as it's read
    ink, dent = band(
        [[(.600, .30), (.600, .018)], [(.590, -.30), (.590, -.018)], [(1.905, .30), (1.905, .040)], [(1.905, -.30), (1.905, -.040)], [(.850, .30), (.850, .078), (1.795, .078), (1.815, .30)],
         [(.470, .046), (.200, .046)], [(.185, -.05), (.480, -.05)], [(.012, -.30), (.012, -.072)], [(.034, -.072), (.034, .035), (.150, .035)],
         [(-.222, -.06), (-.222, .30)], [(.290, .186), (.385, .186)]],
        [(1.970, .052, .024, 0), (1.993, .052, .024, 0), (1.970, -.076, .024, 0), (1.993, -.076, .024, 0), (.560, -.050, .014, .012)],
        [(2.040, .070), (2.040, -.070), (.620, .070), (.515, .048), (.190, .048), (.160, -.065), (.480, -.065), (-.245, .030), (-.245, -.030), (.110, -.070)])
    if FIVE:                                                             # its second row of capacitors is where the others have a warning
        letter(ink, "RG-20", 27, .050, .083, flip, .95)
    else:
        place(ink, warning(27, YELLOW), .355 - turn * .115, .080, flip)
        letter(ink, "HIGH VOLTAGE", 17, .355 + turn * .025, .081, flip)
        letter(ink, "RG-16", 29, .079, .083, flip, .95)
    place(ink, warning(34, ORANGE), -.101 - turn * .040, -.015, flip)
    letter(ink, "DANGER", 13, -.101 + turn * .016, -.015, flip, 1.3)
    letter(ink, "LINEAR ACCELERATOR", 12, 1.34, .070, flip)
    letter(ink, "RG-20" if FIVE else "RG-16", 15, .325, .236, flip)
    sides.append((ink, dent))
above = band([[(.600, k * a) for a in (.0, .30)] for k in (1, -1)] + [[(1.905, k * a) for a in (.0, .30)] for k in (1, -1)]
             + [[(.034, k * a) for a in (.0, .075)] for k in (1, -1)] + [[(-.02, k * .155), (-.222, k * .155)] for k in (1, -1)]
             + [[(.290, k * a) for a in (0, .05)] for k in (1, -1)] + [[(-.222, k * a) for a in (.0, .30)] for k in (1, -1)],
             [(f, k * .034, k * .026, 0) for k in (1, -1) for f in (1.920, 1.897)] + [(f, k * .118, k * .016, 0) for k in (1, -1) for f in (.060, .036)],
             [(f, k * s) for k in (1, -1) for f, s in ((.625, .055), (.515, .060), (.190, .060), (.105, .075), (-.205, .062), (-.205, .105), (.395, .036))])
sheet_parts = (above, sides[1], sides[0])                                # images start at the top
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate(sheet_parts):
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "rail%s_%s.png" % ("5" if FIVE else "", name)))
