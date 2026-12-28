"""Draws the nano healers' lettering, dials and panel lines -> art/nano3_marks.png, nano3_dents.png, nano4's and nano's, which is tier 5's.

    python tools/nano_markings.py      (needs Pillow; then run tools/bake_part.py -- nano3, and so on)

Three bands, bottom to top: what's seen from its +side, from its other side, and from above. Every tier's are in the NH-05's sizes, as in
make_nano.py: FLAT in bake_part.py is what makes the others' smaller.
"""
import math, os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
LONG, MIDDLE, TALL = (-.50, 1.30), .30, 1.0                              # as in bake_part.py: along the gun, and each band's middle and height
AXIS = .185                                                              # heights here are from the beam's axis, as in make_nano.py
MM = 2.0                                                                 # pixels
W, H = int(1800 * MM), int(1000 * MM)
X = lambda f: (f - LONG[0]) * 1000 * MM
Y = lambda u: H / 2 - (u + AXIS - MIDDLE) * 1000 * MM
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)
font = lambda size: ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * MM))


def place(ink, tile, x, y, flip):
    ink.alpha_composite(ImageOps.mirror(tile) if flip else tile, (int(x - tile.width / 2), int(y - tile.height / 2)))


def letter(ink, text, size, x, y, flip, tall=1.0):
    box = font(size).getbbox(text)
    tile = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), CLEAR)
    ImageDraw.Draw(tile).text((2 - box[0], 2 - box[1]), text, font=font(size), fill=BLACK)
    place(ink, tile.resize((tile.width, int(tile.height * tall))), x, y, flip)


def draw(name, called):
    sides = []
    for flip in (True, False):
        ink, dent = Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255)
        d, g = ImageDraw.Draw(ink), ImageDraw.Draw(dent)
        for line in ([(.148, .062), (.080, .062), (.062, .046), (-.240, .046)], [(-.168, .046), (-.168, -.20)], [(.030, .30), (.030, .140)]):
            g.line([(X(f), Y(u)) for f, u in line], fill=0, width=int(2.2 * MM), joint="curve")
        for f, u in ((.135, .050), (-.155, .030), (-.225, .062), (-.155, -.085)):
            g.ellipse([X(f) - 3 * MM, Y(u) - 3 * MM, X(f) + 3 * MM, Y(u) + 3 * MM], fill=90, outline=0, width=int(MM))
        letter(ink, called, 38, X(-.020), Y(.098), flip, .9)
        letter(ink, "REPAIR SYSTEM", 12, X(-.020), Y(.066), flip)
        if name != "nano3":                                              # its armour's above and below, not here
            turn = -1 if flip else 1                                         # the triangle comes first as it's read
            n = lambda v: int(v * MM)
            sign = Image.new("RGBA", (n(36), n(33)), CLEAR)
            t = ImageDraw.Draw(sign)
            t.polygon([(n(18), n(2)), (n(2), n(31)), (n(34), n(31))], fill=(235, 120, 8, 255), outline=BLACK, width=n(2.5))
            t.rectangle([n(16.5), n(11), n(19.5), n(21)], fill=BLACK)
            t.rectangle([n(16.5), n(23.5), n(19.5), n(26.5)], fill=BLACK)
            place(ink, sign, X(.535 - turn * .048), Y(-.090), flip)
            letter(ink, "CAUTION", 15, X(.535 + turn * .016), Y(-.082), flip)
            letter(ink, "NANITE FLUX", 10, X(.535 + turn * .016), Y(-.100), flip)
        for f, at in ((.224, -40), (.268, 35)):                              # the dials
            x, y, r = X(f), Y(-.048), 14 * MM
            for i in range(9):
                a = math.radians(-120 + i * 30)
                d.line([(x + math.sin(a) * r * k, y - math.cos(a) * r * k) for k in (.68, .92)], fill=BLACK, width=int(2 * MM))
            a = math.radians(at)
            d.line([(x, y), (x + math.sin(a) * r * .75, y - math.cos(a) * r * .75)], fill=(200, 60, 8, 255), width=int(3 * MM))
            d.ellipse([x - 3 * MM, y - 3 * MM, x + 3 * MM, y + 3 * MM], fill=BLACK)
        sides.append((ink, dent))
    ink, dent = Image.new("RGBA", (W, H), CLEAR), Image.new("L", (W, H), 255)
    g = ImageDraw.Draw(dent)
    S = lambda s: H / 2 - s * 1000 * MM
    for k in (1, -1):                                                        # the body's top, and the top vane
        g.line([(X(f), S(k * s)) for f, s in ((.185, .0), (.185, .070), (.150, .100))], fill=0, width=int(2.6 * MM), joint="curve")
    g.line([(X(.030), S(-.2)), (X(.030), S(.2))], fill=0, width=int(2.2 * MM))
    for what, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
        sheet = Image.new(mode, (W, H * 3))
        for i, b in enumerate(((ink, dent), sides[1], sides[0])):            # images start at the top
            sheet.paste(b[n], (0, H * i))
        sheet.save(os.path.join(ART, "%s_%s.png" % (name, what)))


for name, called in (("nano3", "NH-03"), ("nano4", "NH-04"), ("nano", "NH-05")):
    draw(name, called)
