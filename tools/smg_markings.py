"""Draws the SMG's lettering and panel lines -> art/smg_marks.png, smg_dents.png.

    python tools/smg_markings.py      (needs Pillow; then run tools/bake_part.py -- smg)
    python tools/smg_markings.py smg5   the tier 5 one's -> art/smg5_marks.png, smg5_dents.png

Three bands, bottom to top: what's seen from the gun's +side, from its other side, and from above.
"""
import os, sys
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
FIVE = "smg5" in sys.argv
LONG, WIDE = (-0.50, 1.10), 1.00 if FIVE else 0.50                                         # as in bake_part.py: along the gun, and each band's height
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
        [[(.405, .25), (.405, .062), (.385, .045), (.385, -.25)], [(.130, .25), (.130, .075)], [(.70, .25), (.70, .03)], [(.64, -.25), (.64, -.03)],
         [(.06, -.25), (.06, -.095)], [(-.135, .062), (.130, .075)]],
        [(1.002, .032, .020, .006), (1.017, .032, .020, .006), (.490, .032, .016, .0), (.502, .032, .016, .0)],
        [(.430, .075), (.430, -.075), (.150, .085), (.480, -.045), (.927, -.045), (.720, .045), (.957, .045)])
    if FIVE:
        letter(ink, "SG-20", 42, .262, .109, flip, .72)                  # higher up, clear of the breathers
    else:
        letter(ink, "SG-12", 54, .268, .086, flip, .8)
    turn = -1 if flip else 1                                             # the triangle comes first as it's read
    sign = Image.new("RGBA", (46 * MM, 42 * MM), (20, 20, 22, 0))
    t = ImageDraw.Draw(sign)
    t.polygon([(23 * MM, 2 * MM), (2 * MM, 40 * MM), (44 * MM, 40 * MM)], fill=(235, 120, 8, 255), outline=BLACK, width=3 * MM)
    t.polygon([(a * MM, b * MM) for a, b in ((24, 12), (18, 26), (23, 26), (21, 36), (29, 22), (24, 22), (26, 12))], fill=BLACK)
    place(ink, sign, .085 - turn * .062, -.016, flip)
    letter(ink, "CAUTION", 21, .085 + turn * .026, -.016, flip)
    sides.append((ink, dent))
pods = [[(f, k * a) for a in (.235, .46)] for k in (1, -1) for f in (.176, .004)] if FIVE else []   # across the tops of its breathers
above = band(pods + [[(.70, k * a) for a in (.0, .25)] for k in (1, -1)] + [[(.48, k * .112), (.66, k * .112), (.685, k * .085), (.967, k * .085)] for k in (1, -1)]
             + [[(.130, k * a) for a in (.04, .25)] for k in (1, -1)] + [[(.130, k * .095), (.405, k * .095)] for k in (1, -1)] + [[(.405, k * a) for a in (.04, .25)] for k in (1, -1)],
             [(f, k * .125, k * .028, 0) for k in (1, -1) for f in (1.002, 1.019, .545, .560)] + ([(f, k * .385, k * .022, 0) for k in (1, -1) for f in (.150, .030)] if FIVE else []),
             [(f, k * s) for k in (1, -1) for f, s in ((.485, .075), (.485, .150), (.952, .150), (.720, .070), (.425, .075), (.425, .140), (.150, .070))])
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "%s_%s.png" % ("smg5" if FIVE else "smg", name)))
