"""Draws the walker legs' lettering and panel lines -> art/leg3_marks.png, leg3_dents.png, leg's, which is tier 4's, and leg5's.

    python tools/leg_markings.py      (needs Pillow; then run tools/bake_part.py -- leg3, and so on)

Three bands, bottom to top: what's seen from its +side, from its other side, and from above (nothing).
Everything's where tier 4 has it, and on()'s where that comes on the others, whose thighs and shins are drawn out more or less.
"""
import os
import leg_rig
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


def stretch(t, start, end, drawn, before, now):
    """make_leg.py's grown(): where something a tier 4 leg has this far along goes on another tier's, both over their GIRTHs."""
    was = lambda x, long: x + (long - drawn) * min(max((x - start) / (end - start), 0.0), 1.0)
    lo, hi = 0.0, 1.5
    for _ in range(40):
        lo, hi = ((lo + hi) / 2, hi) if was((lo + hi) / 2, before) < t else (lo, (lo + hi) / 2)
    return was(lo, now)


def draw(tier, name, called):
    leg, usual = leg_rig.TIERS[tier], leg_rig.TIERS[4]
    along = lambda f: stretch(f, .22, .53, .75, usual.THIGH / usual.GIRTH, leg.THIGH / leg.GIRTH)       # the thigh
    down = lambda u: -stretch(-u, .18, .76, .95, usual.SHIN / usual.GIRTH, leg.SHIN / leg.GIRTH)        # the shin
    on = lambda f, u: (f, down(u)) if u < -.17 else (along(f), u)
    sides = []
    for flip in (True, False):
        ink, dent = Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255)
        g = ImageDraw.Draw(dent)
        lines = [[(.230, -.16), (.230, -.040), (.250, -.020), (.250, .16)], [(.505, .16), (.505, .020), (.485, .0), (.485, -.16)], [(-.15, -.217), (.15, -.217)], [(-.15, -.316), (.0, -.316), (.025, -.294), (.15, -.294)],
                 [(-.15, -.449), (.15, -.449)], [(-.15, -.580), (.15, -.580)]]
        for line in lines[:4] if tier == 3 else lines:                   # nothing's below its upper guard
            line = [(.368 + (f - .368) * .88, u) if tier == 5 and u > -.17 else (f, u) for f, u in line]       # tier 5's outer plate is shorter
            g.line([(X(f), Y(u)) for f, u in (on(*p) for p in line)], fill=0, width=int(2.6 * MM), joint="curve")
        high = .024 if tier == 5 else .0                                 # over its vents
        letter(ink, called, 44, *on(.368, .022 + high), flip)
        letter(ink, "WALKER LEG", 15, *on(.368, -.022 + high), flip)
        letter(ink, called[-2:], 66, *on(.0, -.262), flip)
        if tier > 3:
            letter(ink, "KEEP CLEAR", 11 if tier == 5 else 12, *on(.024 if tier == 5 else .010, -.552), flip)
            sign = Image.new("RGBA", (46 * MM, 42 * MM), (20, 20, 22, 0))
            t = ImageDraw.Draw(sign)
            t.polygon([(23 * MM, 2 * MM), (2 * MM, 40 * MM), (44 * MM, 40 * MM)], fill=(235, 150, 8, 255), outline=BLACK, width=3 * MM)
            t.rectangle([21 * MM, 14 * MM, 25 * MM, 28 * MM], fill=BLACK)
            t.rectangle([21 * MM, 31 * MM, 25 * MM, 35 * MM], fill=BLACK)
            place(ink, sign.resize((60 * MM, 55 * MM)), *on(.024 if tier == 5 else .010, -.503), flip)
        sides.append((ink, dent))
    above = (Image.new("RGBA", (W, H), (20, 20, 22, 0)), Image.new("L", (W, H), 255))
    for what, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
        sheet = Image.new(mode, (W, H * 3))
        for i, b in enumerate((above, sides[1], sides[0])):                  # images start at the top
            sheet.paste(b[n], (0, H * i))
        sheet.save(os.path.join(ART, "%s_%s.png" % (name, what)))


for tier, name, called in ((3, "leg3", "WL-03"), (4, "leg", "WL-04"), (5, "leg5", "WL-05")):
    draw(tier, name, called)
