"""Draws the thruster's lettering and panel lines -> art/thruster_marks.png, thruster_dents.png.

    python tools/thruster_markings.py      (needs Pillow; then run tools/bake_part.py -- thruster)

Three bands, bottom to top: what's seen from its +side, from its other side, and from above (nothing).
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, TALL = (-1.25, 1.25), (-.25, 1.25)                                 # as in make_thruster.py, in metres, before it's slimmed
MM = 1.6                                                                 # pixels
W, H = int(2500 * MM), int(1500 * MM)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda u: (TALL[1] - u) * 1000 * MM
SLIM = 2.6 / 3                                                            # so things are drawn this much too tall
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def place(ink, tile, f, u, flip):
    tile = tile.resize((tile.width, round(tile.height / SLIM)), Image.LANCZOS)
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
    for line in ([(1.10, .440), (.62, .440), (.56, .380)], [(1.10, .880), (.40, .880)],                                   # the nose
                 [(-.72, .600), (-.16, .600), (-.10, .540), (.45, .540)], [(-.10, .540), (-.10, 1.0)], [(-.72, .235), (.02, .235), (.08, .175), (.08, .04)]):  # the cheek
        g.line([(X(f), Y(u)) for f, u in line], fill=0, width=int(4.5 * MM), joint="curve")
    letter(ink, "PC-08", 128, .725, .690, flip)
    letter(ink, "WEDGE-THRUST", 42, .735, .575, flip)
    letter(ink, "SEC-13", 48, .260, .130, flip)
    letter(ink, "T-10 / CARBON-6", 40, -.375, .800, flip)
    letter(ink, "CAUTION:", 35, -.330, .715, flip)
    letter(ink, "HIGH DISCHARGE", 26, -.330, .666, flip)
    n = lambda v: int(v * MM)
    sign = Image.new("RGBA", (n(92), n(84)), CLEAR)
    t = ImageDraw.Draw(sign)
    t.polygon([(n(46), n(4)), (n(4), n(80)), (n(88), n(80))], fill=(235, 150, 8, 255), outline=BLACK, width=n(6))
    t.rectangle([n(42), n(28), n(50), n(56)], fill=BLACK)
    t.rectangle([n(42), n(62), n(50), n(70)], fill=BLACK)
    place(ink, sign, -.590, .695, flip)
    sides.append((ink, dent))
above = (Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255))
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "thruster_%s.png" % name))
