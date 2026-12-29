"""Draws the tesla blades' lettering and panel lines -> art/tesla_marks.png, tesla_dents.png, and tesla4's, which is tier 4's.

    python tools/tesla_markings.py      (needs Pillow; then run tools/bake_part.py -- tesla, or tesla4)

Only the arm has any. Three bands, bottom to top: its underneath, nothing (its sides), and its top. The arm's rolled over for the
other side, so its underneath is that one's top: lettered to be read from there, and from behind, by whoever's driving.
"""
import math, os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, TALL = (0.0, 1.0), .25                                             # as in bake_part.py: along the arm, and each band's height
MM = 4                                                                   # pixels. All the sizes here are for half as big: tools/make_tesla.py
W, H = int(1000 * MM), int(250 * MM)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda s: H / 2 - s * 1000 * MM
BLACK, CLEAR, ORANGE = (20, 20, 22, 235), (20, 20, 22, 0), (235, 120, 8, 255)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))
n = lambda v: int(v * MM)


def band(flip, short):
    ink, dent = Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255)
    g = ImageDraw.Draw(dent)

    def place(tile, f, s):
        ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(X(f) - tile.width / 2), int(Y(s) - tile.height / 2)))

    def letter(text, size, f, s, tall=1.0):
        box = font(size).getbbox(text)
        tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), CLEAR)
        ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
        place(tile.resize((tile.width, int(tile.height * tall))), f, s)

    if short:
        letter("TB-16", 30, .384, .008, .95)
        letter("TESLA BLADE", 9.5, .384, -.018)
    else:
        letter("TB-20", 42, .425, .006, .95)
        letter("TESLA BLADE", 11.5, .425, -.027)
    sign = Image.new("RGBA", (n(46), n(42)), CLEAR)                      # high voltage
    t = ImageDraw.Draw(sign)
    t.polygon([(n(23), n(2)), (n(2), n(40)), (n(44), n(40))], fill=ORANGE, outline=BLACK, width=n(3))
    t.polygon([(n(x), n(y)) for x, y in ((25, 12), (17, 26), (22, 26), (19.5, 36), (29, 22.5), (24, 22.5), (27.5, 12))], fill=BLACK)
    place(sign, .270, -.004)
    letter("DANGER", 9, .270, -.032)
    if not short:
        letter("ARC", 9, .660, -.052)
    d = ImageDraw.Draw(ink)
    for i in range(3):                                                   # which emitter's which
        f = (.265, .545)[min(i, 1)]
        if i < (1 if short else 2):
            d.rectangle([X(f) - n(12), Y(-.062), X(f) + n(12), Y(-.066)], fill=BLACK)
    lines = [[(.350, .040), (.426, .040)], [(.220, .030), (.318, .030)], [(.350, -.043), (.410, -.043), (.426, -.060)]] if short else ([(.350, .040), (.566, .040), (.590, .018), (.590, -.060)], [(.500, .040), (.500, .070)], [(.220, .030), (.318, .030)],
                 [(.350, -.043), (.505, -.043), (.520, -.060)])
    for line in lines:
        g.line([(X(f), Y(s)) for f, s in line], fill=0, width=n(2.2), joint="curve")
    for f, s in ((.352, .029), (.225, .018), (.314, .018), (.352, -.032)) if short else ((.352, .029), (.576, .029), (.225, .018), (.314, .018), (.352, -.032), (.575, -.048)):
        g.ellipse([X(f) - n(3), Y(s) - n(3), X(f) + n(3), Y(s) + n(3)], fill=90, outline=0, width=n(1))
    return ink, dent


for which in ("tesla", "tesla4"):
    top, under = band(False, which == "tesla4"), band(True, which == "tesla4")
    for name, i, mode, blank in (("marks", 0, "RGBA", CLEAR), ("dents", 1, "L", 255)):
        sheet = Image.new(mode, (W, H * 3), blank)
        sheet.paste(top[i], (0, 0))                                      # images start at the top
        sheet.paste(under[i], (0, H * 2))
        sheet.save(os.path.join(ART, "%s_%s.png" % (which, name)))
