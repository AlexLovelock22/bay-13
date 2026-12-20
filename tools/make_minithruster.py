"""Builds the mini thruster (PC-08 baby thruster) from scratch -> art/minithruster.blend.

    blender -b --python tools/make_minithruster.py                         the model (REPLACES art/minithruster.blend)
    python tools/minithruster_markings.py                                  its lettering and panel lines
    blender -b art/minithruster.blend --python tools/bake_part.py -- minithruster     its textures -> parts/minithruster_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"          into parts/parts.glb

To change the model by hand, edit the .blend and run only the last two.

It's 3.5 blocks long and 1.8 across and up, on a one-block foot: the origin is the middle of that cell, so its floor is at
-0.25. It reaches 1.5 blocks in front of that and 2 behind, so it takes up 4 whole cells. The small sister of tools/make_thruster.py.
Two pieces: the body, and the nozzle, which swings about PIVOT (build/models.gd and make_parts.py have that too).
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

part_kit.at = lambda p: Vector((p[1], -p[0], p[2]))
PIVOT = (-.66, .33)                                                      # forward, up
MID = PIVOT[1]
LEAN = .33                                                               # how far the intake slants, per metre up


def ring8(f, top, shoulder, low, bottom, lean=0.0):
    """Eight corners round the body at f: each (side, up). Leaning, its top is further forward."""
    return [(f + lean * (u - MID), k * s, u) for s, u in (top, shoulder, low, bottom) for k in (1, -1)]


def octagon(profile, mat, bevel=.003, closed=True, centre=MID):
    """Eight flat sides spun round the thrust line. Profile: (forward, distance to a flat)."""
    k = 1 / math.cos(math.pi / 8)
    return lathe([(f, r * k) for f, r in profile], 8, mat, closed, bevel, math.pi / 8, False, lambda a, x, y: (a, x, centre + y))


# ================================================================ the body
mouth = lambda f, g=0.0: ring8(f, (.135 + g, .440 + g), (.190 + g, .370 + g), (.215 + g, .120 - g), (.150 + g, .040 - g), LEAN)
hull(ring8(.630, (.175, .505), (.262, .415), (.272, .085), (.185, -.020), LEAN) + ring8(.130, (.200, .640), (.300, .520), (.300, .060), (.205, -.050))
     + ring8(-.580, (.200, .640), (.300, .520), (.300, .060), (.205, -.040)), "SHELL", .008)
cut(pieces[-1], lambda: hull(mouth(1.0, .012) + mouth(.40, .012), "SHELL", 0))
hull(ring8(.690, (.168, .492), (.252, .405), (.262, .080), (.176, -.022), LEAN) + ring8(.560, (.186, .530), (.276, .430), (.286, .075), (.198, -.034), LEAN), "FRAME", .007)     # the intake's dark lip
cut(pieces[-1], lambda: hull(mouth(1.0) + mouth(.38), "FRAME", 0))
hull(mouth(.640, .020) + mouth(.42, .020), "TRIM", 0)                    # and its throat
cut(pieces[-1], lambda: hull(mouth(1.0) + mouth(.47), "TRIM", 0))
slat = lambda u: .168 + (.208 - .168) * (.40 - u) / .28                  # how wide the mouth is, about
for u0, u1 in ((.085, .205), (.275, .395)):                              # two bright slots
    hull([(.585 + LEAN * (u - MID) + d, k * (slat(u) - .020), u) for u in (u0, u1) for k in (1, -1) for d in (0, -.02)], "GLOW", .004)
for u in (.045, .240, .430):                                             # and the thick slats round them
    half = slat(u) + .012
    hull([(f + LEAN * (u - MID), k * half, u + b) for k in (1, -1) for f, b in ((.655, -.012), (.655, .010), (.500, .034), (.500, -.034))], "STEEL", .004)
for k in (1, -1):                                                        # clips across the seam behind the lip
    hull([(f, k * .115 + w, u) for w in (-.018, .018) for f, u in ((.500, .568), (.625, .536), (.625, .515), (.500, .540))], "FRAME", .003)
for u in (.150, .340):
    hull([(.565 + LEAN * (u - MID) + a, s, u + b) for a in (-.055, .030) for b in (-.022, .022) for s in (.255, .294)], "FRAME", .004, True)

# The cheeks, cut away diagonally at the front, with a dark edge behind them
plate([(.300, -.015), (.300, .170), (-.140, .555), (-.585, .555), (-.585, -.015)], .285,
      [(.275, .008), (.275, .160), (-.150, .528), (-.565, .528), (-.565, .008)], .330, "SHELL", .007)
hull([(f, s, u) for f, u in ((.325, -.030), (.325, .180), (-.130, .578), (-.592, .578), (-.592, -.030)) for s in (.27, .302)], "FRAME", .004, True)
side = lambda f, u: face_at((f, 2, u), (0, -1, 0))
vent(side(.225, .085), .045, .115, 5, "STEEL", True, .007, True)         # a grille low at the front
hull([(f, s, u) for f, u in ((.165, .280), (.115, .330), (.070, .295), (.120, .242)) for s in (.31, .340)], "FRAME", .004, True)     # a clasp on the slope
for f, u in ((.150, .130), (-.535, .035), (-.535, .495), (-.190, .495)):
    stud((f, .330, u), (0, 1, 0), .011, .005, "STEEL", 6, True)
    stud((f, -.330, u), (0, -1, 0), .011, .005, "STEEL", 6, True)
for i in range(4):                                                       # latches along the cheek's top edge
    f = -.225 - i * .075
    hull([(f + a, s, u) for a in (-.016, .016) for s, u in ((.262, .592), (.300, .592), (.334, .545), (.334, .520), (.290, .52))], "FRAME", .003, True)
# The stabiliser strakes: swept back to a cut-off tip, with a dark leading edge and a light pod on top
hull([(f, s, u) for f, s, u in ((-.085, .320, .215), (-.585, .320, .215), (-.085, .320, .165), (-.585, .320, .165), (-.455, .446, .199), (-.610, .446, .199), (-.455, .446, .181), (-.610, .446, .181))], "SHELL", .004, True)
hull([(f, s, u) for f, s, u in ((-.045, .320, .208), (-.045, .320, .172), (-.120, .320, .224), (-.120, .320, .156), (-.440, .450, .201), (-.440, .450, .179), (-.490, .446, .206), (-.490, .446, .174))], "FRAME", .003, True)
hull([(f, s, u) for f in (-.235, -.425) for s, u in ((.32, .205), (.378, .205), (.378, .238), (.362, .262), (.32, .262))], "FRAME", .006, True)
box(-.330, .374, .236, (.110, .016, .024), "GLOW", .002, True)
hull([(f, s, u) for f, s, u in ((-.150, .352, .214), (-.150, .352, .226), (-.225, .384, .214), (-.225, .384, .226), (-.175, .342, .214), (-.175, .342, .226), (-.250, .374, .214), (-.250, .374, .226))], "GLOW", .001, True)

# The flat top: one long bolted plate, a slot in front of it and a dark hatch behind
hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((.085, .160, .634), (-.380, .160, .634), (.076, .150, .650), (-.372, .150, .650))], "SHELL", .004)
for f in (.045, -.335):
    for s in (.122, -.122):
        stud((f, s, .650), (0, 0, 1), .010, .004, "STEEL", 6, True)
hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((.150, .085, .628), (.112, .100, .636), (.150, .085, .640), (.112, .100, .648))], "FRAME", .003)
hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((-.402, .105, .634), (-.432, .135, .634), (-.590, .135, .634), (-.408, .100, .650), (-.436, .128, .650), (-.590, .128, .650))], "FRAME", .003)
for i in range(3):
    box(-.462 - i * .034, 0, .6505, (.015, .16, .006), "TRIM", .001)

# The collar the nozzle turns in
octagon([(-.570, .310), (-.645, .310), (-.658, .297), (-.658, .262), (-.570, .262)], "FRAME", .004)
octagon([(-.600, .314), (-.620, .314), (-.620, .28), (-.600, .28)], "STEEL", .002)
lathe([(-.575, 0), (-.575, .285), (-.652, .272), (-.652, .20), (-.630, .19), (-.630, 0)], 24, "TRIM", False, 0, 0, True, lambda a, x, y: (a, x, MID + y))

# Underneath: a short pedestal on a one-block foot that looks right whichever way up it's fixed
foot = lambda h, c, u: [(a * x, b * y, u) for a in (1, -1) for b in (1, -1) for x, y in ((h - c, h), (h, h - c))]
hull(foot(.240, .05, -.250) + foot(.240, .05, -.196) + foot(.226, .05, -.178), "FRAME", .005)
hull(foot(.170, .03, -.185) + foot(.170, .03, -.150) + foot(.205, .04, -.060), "FRAME", .005)
for k in (1, -1):
    hull([(f, k * s, u) for f, s, u in ((-.125, .172, -.147), (.125, .172, -.147), (-.145, .199, -.077), (.145, .199, -.077), (-.125, .181, -.147), (.125, .181, -.147), (-.145, .208, -.077), (.145, .208, -.077))], "HAZARD", .0015)
    hull([(k * f, s, u) for f, s, u in ((.172, -.125, -.147), (.172, .125, -.147), (.199, -.145, -.077), (.199, .145, -.077), (.181, -.125, -.147), (.181, .125, -.147), (.208, -.145, -.077), (.208, .145, -.077))], "HAZARD", .0015)
hull(foot(.232, .05, -.066) + foot(.242, .05, -.052) + foot(.242, .05, -.030), "FRAME", .004)        # the collar it meets the body in
for a in (1, -1):
    for b in (1, -1):                                                    # a bolt in each corner of the foot
        post(a * .196, b * .196, [(-.19, 0), (-.19, .032), (-.160, .028), (-.160, .016), (-.170, .014), (-.170, 0)], 6, "STEEL", .002, 0, False)
finish("MiniThrusterBody", (0, 0, 0))

# ================================================================ the nozzle, about its pivot: one stage, eight fixed plates
octagon([(.005, .250), (.005, .282), (-.018, .296), (-.085, .296), (-.105, .284), (-.322, .222), (-.330, .210), (-.330, .188), (-.300, .186), (-.085, .250)], "FRAME", .004, centre=0)
octagon([(-.040, .301), (-.058, .301), (-.058, .28), (-.040, .28)], "STEEL", .002, centre=0)
octagon([(-.296, .2315), (-.331, .2210), (-.334, .205), (-.334, .190), (-.296, .205)], "STEEL", .002, centre=0)     # its heat-worn rim
line = lambda a, x, y: (a, x, y)
for i in range(8):
    t = i * math.tau / 8
    a, b = Vector((math.sin(t), math.cos(t))), Vector((math.cos(t), -math.sin(t)))
    face = lambda f: .284 + (f + .105) * (.062 / .217)                   # the plate's slope
    hull([(f, a.x * r + b.x * k * w, a.y * r + b.y * k * w) for k in (1, -1) for f, w, d in ((-.120, .082, 0), (-.140, .092, 0), (-.255, .074, 0), (-.278, .056, 0), (-.126, .077, .011), (-.144, .086, .011), (-.250, .069, .011), (-.270, .053, .011)) for r in (face(f) + d - .004,)], "FRAME", .003)   # a raised panel
    hull([(f, a.x * r + b.x * w, a.y * r + b.y * w) for w in (-.028, .028) for f, r in ((-.020, .290), (-.026, .312), (-.094, .312), (-.125, .298), (-.125, .270))], "FRAME", .003)               # the clamp holding it
    t += math.tau / 16                                                   # and a rib down each corner inside
    a, b = Vector((math.sin(t), math.cos(t))), Vector((math.cos(t), -math.sin(t)))
    hull([(f, a.x * r + b.x * w, a.y * r + b.y * w) for w in (-.009, .009) for f, r in ((-.305, .205), (-.295, .185), (-.085, .150), (-.065, .150), (-.065, .25))], "STEEL", .002)
lathe([(-.310, .196), (-.300, .188), (-.080, .165), (-.060, .150), (-.060, 0)], 32, "TRIM", False, 0, 0, True, line)     # the bowl
lathe([(-.058, .150), (-.092, .146), (-.092, .116), (-.066, .110)], 32, "STEEL", False, 0, 0, True, line)
lathe([(-.070, .112), (-.078, .100), (-.084, .050), (-.086, 0)], 24, "GLOW", False, 0, 0, True, line)                    # its hot middle
for i in range(6):                                                       # vanes over that
    t = i * math.tau / 6
    a, b = Vector((math.sin(t), math.cos(t))), Vector((math.cos(t), -math.sin(t)))
    hull([(f, a.x * r + b.x * w, a.y * r + b.y * w) for w in (-.005, .005) for f, r in ((-.070, .125), (-.096, .125), (-.098, .050), (-.080, .050))], "FRAME", .001)
lathe([(-.080, .046), (-.104, .042), (-.112, .026), (-.112, 0)], 16, "FRAME", False, 0, 0, True, line)
finish("MiniThrusterNozzle", (0, 0, 0))
save("minithruster.blend")
