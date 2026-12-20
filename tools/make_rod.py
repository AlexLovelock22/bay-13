"""Builds the aerorods from scratch -> art/rod.blend.

    blender -b --python tools/make_rod.py                         the models (REPLACES art/rod.blend)
    python tools/rod_markings.py                                  their lettering
    blender -b art/rod.blend --python tools/bake_part.py -- rod   their textures -> parts/rod_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt" into parts/parts.glb

To change a model by hand, edit the .blend and run only the last two.

Straight ones 2, 3 and 4 blocks long, and an elbow: a quarter circle through 3 x 3 blocks. The origin is the middle of the cell
at its near end, so its near face is at up = -0.25. Straight ones go up from there; the elbow curves over to point forward.
Every rod is two of the same end plate (RodEnd) and a beam; make_parts.py puts them together.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

part_kit.at = P = lambda p: Vector((p[1], -p[0], p[2]))
RADIUS = 1.25                                                            # of the elbow's middle line, about (1.25 forward, -.25 up)
WIDE, DEEP = .075, .085                                                  # half the beam: sideways, and in the plane it bends in
sq = lambda h, c, u: [(a * x, b * y, u) for a in (1, -1) for b in (1, -1) for x, y in ((h - c, h), (h, h - c))]

# ================================================================ the end plate, a quarter of a block deep
hull(sq(.246, .045, -.212) + sq(.246, .045, -.136) + sq(.236, .045, -.125), "SHELL", .003)
hull(sq(.240, .045, -.2495) + sq(.2485, .048, -.241) + sq(.2485, .048, -.208), "FRAME", .003)      # its coupling, outermost
cut(pieces[-1], lambda: post(0, 0, [(-.30, 0), (-.30, .115), (-.225, .115), (-.225, 0)], 8, "FRAME", 0, math.pi / 8, False))
post(0, 0, [(-.224, .110), (-.244, .104), (-.244, .070), (-.226, .062), (-.226, 0)], 8, "STEEL", 0, math.pi / 8, False)
for a in (1, -1):
    for b in (1, -1):
        stud((a * .182, b * .182, -.126), (0, 0, 1), .017, .008, "STEEL", 5)
    hull([(a * d, s, u) for d in (.240, .2492) for s in (-.125, .125) for u in (-.193, -.150)], "HAZARD", 0)
    for f in (.183, -.183):
        stud((f, a * .246, -.170), (0, a, 0), .011, .003, "STEEL", 5)
hull(sq(.158, .035, -.128) + sq(.158, .035, -.108) + sq(.150, .035, -.100), "FRAME", 0)          # the collar the beam stands in
hull(sq(.128, .025, -.101) + sq(.104, .020, -.046), "FRAME", 0)
finish("RodEnd", (0, 0, 0))


# ================================================================ the beams
def beam(name, long, bend):
    """A rod's beam. Points on it are given as how far along the rod, then towards the inside of the bend, then sideways."""
    def spot(t, a, b):
        if not bend:
            return (a, b, t - .25)
        angle = t / RADIUS
        return (RADIUS - (RADIUS - a) * math.cos(angle), b, -.25 + (RADIUS - a) * math.sin(angle))
    def sweep(outline, t0, t1, mat, capped=True):
        steps = max(1, round((t1 - t0) / .14)) if bend else 1
        bm = bmesh.new()
        rings = [[bm.verts.new(P(spot(t0 + (t1 - t0) * i / steps, a, b))) for a, b in outline] for i in range(steps + 1)]
        n = len(outline)
        for r, q in zip(rings, rings[1:]):
            for i in range(n):
                bm.faces.new((r[i], r[(i + 1) % n], q[(i + 1) % n], q[i]))
        if capped:
            bm.faces.new(rings[0])
            bm.faces.new(rings[-1])
        mesh(bm, mat)
    c = .015
    d, w = DEEP, WIDE
    sweep([(d, w - c), (d - c, w), (c - d, w), (-d, w - c), (-d, c - w), (c - d, -w), (d - c, -w), (d, c - w)], .18, long - .18, "FRAME", False)
    for k in (1, -1):
        # A raised plate along the inside and the outside of the bend, dark with a lighter edge
        sweep([(k * (DEEP - .002), -.052), (k * (DEEP + .004), -.050), (k * (DEEP + .004), .050), (k * (DEEP - .002), .052)], .265, long - .265, "STEEL")
        sweep([(k * DEEP, -.040), (k * (DEEP + .0065), -.038), (k * (DEEP + .0065), .038), (k * DEEP, .040)], .280, long - .280, "FRAME")
        # and a thin light down each side, in a dark slot
        sweep([(-.030, k * (WIDE - .002)), (-.026, k * (WIDE + .005)), (.026, k * (WIDE + .005)), (.030, k * (WIDE - .002))], .290, long - .290, "TRIM")
        sweep([(-.011, k * WIDE), (-.010, k * (WIDE + .0065)), (.010, k * (WIDE + .0065)), (.011, k * WIDE)], .315, long - .315, "GLOW")
        for end in (0, 1):                                               # gussets from the collar up the beam
            t = lambda v: long - v if end else v
            for w in (-.050, .050):
                hull([spot(t(v), k * a, w + d) for v, a in ((.148, .080), (.148, .146), (.165, .146), (.262, DEEP + .004), (.262, .080)) for d in (-.010, .010)], "FRAME", 0)
                hull([spot(t(v), w + d, k * b) for v, b in ((.148, .070), (.148, .146), (.165, .146), (.262, WIDE + .004), (.262, .070)) for d in (-.010, .010)], "FRAME", 0)
    finish(name, (0, 0, 0))


for blocks in (2, 3, 4):
    beam("RodBeam%d" % blocks, blocks * .5, False)
beam("RodBend", RADIUS * math.pi / 2, True)
save("rod.blend")
