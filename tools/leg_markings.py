"""Draws the walker leg's lettering and panel lines -> art/leg_marks.png, leg_dents.png.

    python tools/leg_markings.py      (needs Pillow; then run tools/bake_part.py -- leg)

Three bands, bottom to top: what's seen from its +side, from its other side, and from above (nothing).
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, TALL = (-0.2, 0.8), (-1.0, 0.3)                                    # as in bake_part.py, from each piece's origin, before it's grown (make_leg.py's GIRTH)
MM = 2                                                                   # pixels
W, H = 1000 * MM, 1300 * MM
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda u: (TALL[1] - u) * 1000 * MM                                  # the thigh lies at the top, the shin hangs under it
BLACK = (20, 20, 22, 235)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def place(ink, tile, f, u, flip):
    ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(X(f) - tile.width / 2), int(Y(u) - tile.height / 2)))


def letter(ink, text, size, f, u, flip):
    box = font(size).getbbox(text)
    tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), (20, 20, 22, 0))
    ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
    place(ink, tile, f, u, flip)


sides = []
for flip in (True, False):
    ink, dent = Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255)
    g = ImageDraw.Draw(dent)
    for line in ([(.230, -.16), (.230, -.040), (.250, -.020), (.250, .16)], [(.505, .16), (.505, .020), (.485, .0), (.485, -.16)], [(-.15, -.217), (.15, -.217)], [(-.15, -.316), (.0, -.316), (.025, -.294), (.15, -.294)],
                 [(-.15, -.449), (.15, -.449)], [(-.15, -.580), (.15, -.580)]):
        g.line([(X(f), Y(u)) for f, u in line], fill=0, width=int(2.6 * MM), joint="curve")
    letter(ink, "PC-08", 44, .368, .022, flip)
    letter(ink, "WALKER LEG", 15, .368, -.022, flip)
    letter(ink, "08", 66, .0, -.262, flip)
    letter(ink, "KEEP CLEAR", 12, .010, -.552, flip)
    sign = Image.new("RGBA", (46 * MM, 42 * MM), (20, 20, 22, 0))
    t = ImageDraw.Draw(sign)
    t.polygon([(23 * MM, 2 * MM), (2 * MM, 40 * MM), (44 * MM, 40 * MM)], fill=(235, 150, 8, 255), outline=BLACK, width=3 * MM)
    t.rectangle([21 * MM, 14 * MM, 25 * MM, 28 * MM], fill=BLACK)
    t.rectangle([21 * MM, 31 * MM, 25 * MM, 35 * MM], fill=BLACK)
    place(ink, sign.resize((60 * MM, 55 * MM)), .010, -.503, flip)
    sides.append((ink, dent))
above = (Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255))
for name, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
    sheet = Image.new(mode, (W, H * 3))
    for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
        sheet.paste(b[n], (0, H * i))
    sheet.save(os.path.join(ART, "leg_%s.png" % name))
