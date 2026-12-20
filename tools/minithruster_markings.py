"""Draws the mini thruster's lettering and panel lines -> art/minithruster_marks.png, minithruster_dents.png.

    python tools/minithruster_markings.py      (needs Pillow; then run tools/bake_part.py -- minithruster)

Three bands, bottom to top: what's seen from its +side, from its other side, and from above (nothing).
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, TALL = (-1.05, .80), (-.25, .65)                                   # as in make_minithruster.py, in metres
MM = 2.0                                                                 # pixels
W, H = int(1850 * MM), int(900 * MM)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda u: (TALL[1] - u) * 1000 * MM
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def place(ink, tile, f, u, flip):
    ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(X(f) - tile.width / 2), int(Y(u) - tile.height / 2)))


def letter(ink, text, size, f, u, flip):
    box = font(size).getbbox(text)
    tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), CLEAR)
    ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
    place(ink, tile, f, u, flip)


sides = []
for flip in (True, False):
    ink, dent = Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255)
    g = ImageDraw.Draw(dent)
    for line in ([(.70, .445), (.17, .445), (.10, .50)], [(.70, .215), (.42, .215), (.36, .155)],                          # the nose
                 [(-.60, .375), (-.22, .375), (-.17, .325), (.05, .325)], [(-.22, .375), (-.22, .56)], [(-.60, .115), (-.06, .115), (-.02, .075), (-.02, -.03)]):  # the cheek
        g.line([(X(f), Y(u)) for f, u in line], fill=0, width=int(3.2 * MM), joint="curve")
    letter(ink, "PC-08", 102, .350, .372, flip)
    letter(ink, "BABY-THRUSTER", 30, .370, .280, flip)
    letter(ink, "SEC-13", 36, .080, .035, flip)
    letter(ink, "MICRO-1 / T-1", 34, -.390, .478, flip)
    letter(ink, "CAUTION:", 24, -.370, .424, flip)
    letter(ink, "HIGH DISCHARGE", 17, -.370, .397, flip)
    n = lambda v: int(v * MM)
    sign = Image.new("RGBA", (n(50), n(46)), CLEAR)
    t = ImageDraw.Draw(sign)
    t.polygon([(n(25), n(2)), (n(2), n(43)), (n(48), n(43))], fill=(235, 150, 8, 255), outline=BLACK, width=n(3.5))
    t.rectangle([n(23), n(15), n(27), n(30)], fill=BLACK)
    t.rectangle([n(23), n(33), n(27), n(37)], fill=BLACK)
    place(ink, sign, -.520, .418, flip)
    sides.append((ink, dent))
above = (Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255))
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "minithruster_%s.png" % name))
