"""Draws the lettering and panel lines of tiers 1, 2, 3 and 5's hoverblades -> art/hover1_marks.png, hover1_dents.png and so on.

    python tools/hovers_markings.py      (needs Pillow; then run tools/bake_part.py -- hover1, hover2, hover3 and hover5)

Seen from above, with the block it's fixed to at the top. Only the front quarter of the ring is used. The HB-04 has hover_markings.py.
"""
import math, os
from PIL import Image, ImageDraw, ImageFont

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
WIDE, MM = 1.50, 2.0                                                     # as in bake_part.py; pixels to a millimetre
W = int(WIDE * 1000 * MM)
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))

# Tier -> the disc's middle (C in make_hovers.py), seams across the armour (degrees), panel lines round it (radius, from, to), short notches
# in from its inner edge (radius, degrees), and words (words, height in mm, radius, degrees)
TIERS = {
    1: (.070, (), (), ((.320, 0),), (("HB-01", 20, .339, -15), ("ANTI-GRAV", 9, .339, 13))),
    2: (.060, (), ((.361, -41, -4), (.361, 4, 41)), ((.356, -22.5), (.356, 22.5)), (("HB-02", 20, .378, -22), ("CAUTION: MAG FIELD", 8, .378, 22))),
    3: (.046, (-15, 15), ((.364, -31, -17), (.364, 17, 31)), ((.358, -10), (.358, 10)), (("HB-03", 19, .378, -23.5), ("CAUTION:", 9, .374, 23.5), ("HIGH MAG FIELD", 7.5, .386, 23.5))),
    5: (.060, (-9, 9), ((.476, -25, -11), (.476, 11, 25)), ((.470, -5.5), (.470, 5.5)), (("HB-05", 25, .500, -17.5), ("ANTI-GRAV", 11, .522, -17.5), ("CAUTION:", 13, .496, 17.5), ("HIGH MAG FIELD", 10, .514, 17.5))),
}
for tier, (C, seams, lines, notches, words) in TIERS.items():
    ink, dent = Image.new("RGBA", (W, W), CLEAR), Image.new("L", (W, W), 255)
    d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)

    def spot(r, degrees):
        t = math.radians(degrees)
        return W / 2 + r * math.sin(t) * 1000 * MM, W / 2 + (C + r * math.cos(t)) * 1000 * MM

    for t in seams:
        g.line([spot(r, t) for r in (.30, .60)], fill=0, width=int(2.6 * MM))
    for r, lo, hi in lines:
        g.line([spot(r, lo + (hi - lo) * i / 20) for i in range(21)], fill=0, width=int(1.8 * MM), joint="curve")
    for r, t in notches:
        for draw, fill in ((g, 0), (d, (12, 12, 13, 255))):
            draw.line([spot(r, t), spot(r + .013, t)], fill=fill, width=int(5 * MM))
    for text, size, r, degrees in words:
        box = font(size).getbbox(text)
        tile = Image.new("RGBA", (box[2] - box[0] + 8, box[3] - box[1] + 8), CLEAR)
        ImageDraw.Draw(tile).text((4 - box[0], 4 - box[1]), text, font=font(size), fill=BLACK)
        tile = tile.rotate(degrees, expand=True, resample=Image.BICUBIC)
        x, y = spot(r, degrees)
        ink.alpha_composite(tile, (int(x - tile.width / 2), int(y - tile.height / 2)))
    ink.save(os.path.join(ART, "hover%d_marks.png" % tier))
    dent.save(os.path.join(ART, "hover%d_dents.png" % tier))
