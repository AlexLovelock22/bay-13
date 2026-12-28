"""Draws the lettering and panel lines of the rail guns of tiers 2 and 3 -> art/rail2_marks.png, rail2_dents.png and rail3's.

    python tools/rails_markings.py      (needs Pillow; then run tools/bake_part.py -- rail2, and rail3)

Three bands, bottom to top: what's seen from the +side, from the other side, and from above. thrusters_markings.py uses make() too.
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageOps

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
BLACK, CLEAR = (20, 20, 22, 235), (20, 20, 22, 0)


def make(name, start, end, wide, side, above=(), mm=2.5):
    """From start to end along the part, and how high each band is, in metres (FLAT in bake_part.py). side and above are what goes on each:
    a word (or "!" for a warning sign), its size in mm and where its middle goes, or the points of a panel line. mm is how many pixels to one."""
    w, h = int((end - start) * 1000 * mm), int(wide * 1000 * mm)
    across, up = (lambda f: (f - start) * 1000 * mm), (lambda v: h / 2 - v * 1000 * mm)

    def tile(text, size):
        if text == "!":
            n = lambda v: int(v * mm * size / 46)
            sign = Image.new("RGBA", (n(50), n(46)), CLEAR)
            d = ImageDraw.Draw(sign)
            d.polygon([(n(25), n(2)), (n(2), n(43)), (n(48), n(43))], fill=(235, 150, 8, 255), outline=BLACK, width=max(1, n(3.5)))
            d.rectangle([n(23), n(15), n(27), n(30)], fill=BLACK)
            d.rectangle([n(23), n(33), n(27), n(37)], fill=BLACK)
            return sign
        font = ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), int(size * mm))
        box = font.getbbox(text)
        word = Image.new("RGBA", (box[2] - box[0] + 4, box[3] - box[1] + 4), CLEAR)
        ImageDraw.Draw(word).text((2 - box[0], 2 - box[1]), text, font=font, fill=BLACK)
        return word

    def band(what, flip):                                                # from the +side it points left, so it's drawn the other way round there
        ink, dent = Image.new("RGBA", (w, h), CLEAR), Image.new("L", (w, h), 255)
        lines = ImageDraw.Draw(dent)
        for one in what:
            if isinstance(one[0], str):
                t = tile(one[0], one[1])
                ink.alpha_composite(ImageOps.mirror(t) if flip else t, (max(0, int(across(one[2]) - t.width / 2)), max(0, int(up(one[3]) - t.height / 2))))
            else:
                lines.line([(across(f), up(v)) for f, v in one], fill=0, width=int(2.4 * mm), joint="curve")
        return ink, dent

    bands = band(above, False), band(side, False), band(side, True)      # images start at the top
    for what, n, mode in (("marks", 0, "RGBA"), ("dents", 1, "L")):
        sheet = Image.new(mode, (w, h * 3))
        for i, one in enumerate(bands):
            sheet.paste(one[n], (0, h * i))
        sheet.save(os.path.join(ART, "%s_%s.png" % (name, what)))


if __name__ == "__main__":
    for tier, size, wide, start, end, muzzle in ((2, .76, .456, -.42, 1.75, 1.643), (3, .87, .522, -.48, 1.93, 1.760)):
        at = lambda f, v: (f * size, v * size)                           # in the RG-16's sizes, as make_rails.py is
        side = [("HIGH VOLTAGE", 17 * size, *at(.375, .081)), ("!", 26 * size, *at(.250, .081)), [at(.47, .046), at(.20, .046)], [at(.57, .3), at(.57, .018)],
                [at(muzzle, .3), at(muzzle, .04)], [at(muzzle, -.3), at(muzzle, -.04)]]
        if tier == 2:
            side += [("RG-02", 29 * size, *at(-.085, .100)), [at(.030, -.3), at(.030, .3)]]
        else:
            side += [("RG-03", 27 * size, *at(.077, .084)), ("DANGER", 13 * size, *at(-.080, -.014)), [at(.012, -.3), at(.012, -.07)], [at(-.215, -.06), at(-.215, .3)]]
        make("rail%d" % tier, start, end, wide, side)
