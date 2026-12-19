"""Draws the plasma cannon's markings and panel lines, unrolled from its drum -> art/plasma_marks.png, plasma_dents.png.

    python tools/plasma_markings.py      (needs Pillow; then run tools/bake_part.py -- plasma)
"""
import math, os
from PIL import Image, ImageDraw, ImageFont

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
DRUM = (-0.14, 0.36)                                                     # as in bake_part.py


def markings():
    mm = 4                                                               # pixels
    w, h = int((DRUM[1] - DRUM[0]) * 1000 * mm), int(math.tau * 200 * mm)
    ink, dent = Image.new("RGBA", (w, h), (20, 20, 22, 0)), Image.new("L", (w, h), 255)
    d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
    X = lambda f: (f - DRUM[0]) * 1000 * mm
    Y = lambda deg: h * (.5 - deg / 360)                                 # 0 is the top of the gun, 90 its +side
    def line(points, wide=2.2):
        g.line([(X(f), Y(a)) for f, a in points], fill=0, width=int(wide * mm), joint="curve")
    for s in (1, -1):
        line([(.335, s * 33), (.262, s * 33), (.245, s * 40), (.138, s * 40)])
        line([(.335, s * 122), (.230, s * 122), (.214, s * 115), (.138, s * 115)])
        line([(.126, s * 60), (.050, s * 60)])
        line([(.126, s * 112), (.060, s * 112)])
        line([(.310, s * 40), (.310, s * 33)])
        for f, a in ((.322, 40), (.150, 47), (.322, 115), (.150, 108), (.112, 66), (.112, 106)):
            x, y = X(f), Y(s * a)
            g.ellipse([x - 3 * mm, y - 3 * mm, x + 3 * mm, y + 3 * mm], fill=90, outline=0, width=mm)
    font = lambda n, size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", n), int(size * mm))
    tile = Image.new("RGBA", (150 * mm, 132 * mm), (20, 20, 22, 0))
    t = ImageDraw.Draw(tile)
    black = (20, 20, 22, 235)
    t.text((4 * mm, 0), "PC-08", font=font("arialbd.ttf", 43), fill=black)
    t.text((5 * mm, 47 * mm), "PLASMA", font=font("arialbd.ttf", 15), fill=black)
    t.text((5 * mm, 62 * mm), "CANNON", font=font("arialbd.ttf", 15), fill=black)
    t.polygon([(27 * mm, 88 * mm), (5 * mm, 126 * mm), (49 * mm, 126 * mm)], fill=(235, 120, 8, 255), outline=black, width=3 * mm)
    t.polygon([(28 * mm, 98 * mm), (22 * mm, 112 * mm), (27 * mm, 112 * mm), (25 * mm, 122 * mm), (33 * mm, 108 * mm), (28 * mm, 108 * mm), (30 * mm, 98 * mm)], fill=black)
    t.text((56 * mm, 92 * mm), "CAUTION", font=font("arialbd.ttf", 16), fill=black)
    t.text((56 * mm, 109 * mm), "HIGH ENERGY", font=font("arialbd.ttf", 11), fill=black)
    tile = tile.resize((int(tile.width * 1.2), int(tile.height * 1.2)), Image.LANCZOS)
    for s in (1, -1):                                                    # upright, reading left to right, from either side
        at = tile.rotate(180) if s > 0 else tile
        ink.paste(at, (int(X(.246) - tile.width / 2), int(Y(s * 82) - tile.height / 2)))
    ink.save(os.path.join(ART, "plasma_marks.png"))
    dent.save(os.path.join(ART, "plasma_dents.png"))


markings()
