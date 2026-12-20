"""Builds the thruster (PC-08 wedge thruster) from scratch -> art/thruster.blend.

    blender -b --python tools/make_thruster.py                         the model (REPLACES art/thruster.blend)
    python tools/thruster_markings.py                                  its lettering and panel lines
    blender -b art/thruster.blend --python tools/bake_part.py -- thruster     its textures -> parts/thruster_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"      into parts/parts.glb

To change the model by hand, edit the .blend and run only the last two.

It takes 5 blocks forward, 3 across and 3 up, but is only 2.6 wide and tall, standing on the middle of its underside on a one-block foot: the origin is the middle of that
cell, so its floor is at -0.25. forward is the way it pushes, so the exhaust is at the back.
Three pieces: the body; the nozzle, which swings about PIVOT; and one of its eight petals, hinged on HINGE out from that.
The numbers below are for 3 blocks across and up; SLIM takes them in to 2.6.
RCModels (build/models.gd) and make_parts.py have PIVOT and HINGE too, slimmed.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

SLIM = 2.6 / 3
part_kit.at = lambda p: Vector((p[1] * SLIM, -p[0], (p[2] + .25) * SLIM - .25))          # towards its foot
PIVOT = (-.86, .62)                                                      # forward, up
HINGE = (-.115, .500)                                                    # forward of that, and out from the nozzle's line
MID = PIVOT[1]


def ring8(f, top, shoulder, low, bottom, lean=0.0):
    """Eight corners round the body at f: each (side, up). Leaning, its top is further forward."""
    return [(f + lean * (u - MID), k * s, u) for s, u in (top, shoulder, low, bottom) for k in (1, -1)]


def octagon(profile, mat, bevel=.004, closed=True, centre=MID, f0=0.0):
    """Eight flat sides spun round the thrust line. Profile: (forward, distance to a flat)."""
    k = 1 / math.cos(math.pi / 8)
    return lathe([(f, r * k) for f, r in profile], 8, mat, closed, bevel, math.pi / 8, False, lambda a, x, y: (f0 + a, x, centre + y))


# ================================================================ the body
LEAN = .24                                                               # how far the intake slants, per metre up
mouth = lambda f, g=0.0: ring8(f, (.245 + g, .845 + g), (.385 + g, .700 + g), (.385 + g, .270 - g), (.225 + g, .125 - g), LEAN)
hull(ring8(.985, (.330, .955), (.495, .775), (.495, .250), (.300, .045), LEAN) + ring8(.46, (.385, 1.215), (.585, .985), (.585, .260), (.385, .005))
     + ring8(-.70, (.385, 1.215), (.585, .985), (.585, .260), (.385, .030)), "SHELL", .012)
cut(pieces[-1], lambda: hull(mouth(1.4, .02) + mouth(.62, .02), "SHELL", 0))
hull(ring8(1.145, (.320, .945), (.490, .775), (.490, .235), (.295, .025), LEAN) + ring8(.955, (.345, .985), (.515, .800), (.515, .230), (.315, .015), LEAN), "FRAME", .010)   # the intake's dark lip
cut(pieces[-1], lambda: hull(mouth(1.4) + mouth(.6), "FRAME", 0))
hull(mouth(1.02, .03) + mouth(.66, .03), "TRIM", 0)                      # and its throat
cut(pieces[-1], lambda: hull(mouth(1.4) + mouth(.70), "TRIM", 0))
for i in range(5):                                                       # vanes, with a faint light deep behind each
    u = .215 + i * .128
    half = min(.385, .385 - max(u - .70, 0) * .95, .385 - max(.27 - u, 0) * 1.1) + .01
    f = 1.035 + LEAN * (u - MID)
    hull([(f + a, k * half, u + b) for k in (1, -1) for a, b in ((.030, -.010), (.022, .004), (-.125, .062), (-.135, .048))], "STEEL", .003)
    box(f - .200, 0, u + .112, (.02, half * 1.86, .016), "GLOW", 0)
for k in (1, -1):                                                        # an upright splitter each side of the middle
    hull([(1.00 + LEAN * (u - MID) + a, k * .145 + b, u) for u in (.13, .84) for a in (-.12, .012) for b in (-.010, .010)], "FRAME", .003)
for u, s in ((.955, .170),):                                             # clips across the seam behind the lip
    for k in (1, -1):
        hull([(f, k * s + w, up) for w in (-.032, .032) for f, up in ((.90, 1.035), (1.10, .975), (1.10, .950), (.90, .98))], "FRAME", .004)
for u in (.40, .64):
    hull([(1.0 + LEAN * (u - MID) + a, s, u + b) for a in (-.09, .06) for b in (-.036, .036) for s in (.48, .528)], "FRAME", .005, True)

# The cheeks: angular armour standing off each side, cut away diagonally at the front
CHEEK = [(.600, .050), (.600, .300), (.000, .985), (-.690, .985), (-.690, .050)]
plate(CHEEK, .560, [(.560, .095), (.560, .285), (-.020, .935), (-.655, .935), (-.655, .095)], .672, "SHELL", .010)
hull([(f, s, u) for f, u in ((.640, .030), (.640, .315), (-.010, 1.030), (-.700, 1.030), (-.700, .030)) for s in (.55, .592)], "FRAME", .006, True)   # a dark edge behind them
side = lambda f, u: face_at((f, 2, u), (0, -1, 0))
vent(side(.500, .190), .075, .150, 6, "STEEL", True, .010, True)         # a grille low at the front
hull([(f, s, u) for f, u in ((.372, .470), (.300, .555), (.235, .500), (.307, .415)) for s in (.60, .690)], "FRAME", .006, True)   # a clasp on the slope
for f, u in ((.40, .120), (-.600, .140), (-.600, .880), (-.080, .880)):
    stud((f, .672, u), (0, 1, 0), .017, .007, "STEEL", 6, True)
    stud((f, -.672, u), (0, -1, 0), .017, .007, "STEEL", 6, True)
for i in range(4):                                                       # latches along the cheek's top edge
    f = -.14 - i * .115
    hull([(f + a, s, u) for a in (-.026, .026) for s, u in ((.520, 1.045), (.575, 1.045), (.640, .965), (.640, .925), (.560, .93))], "FRAME", .005, True)
# A short swept fin and a light pod on each, inside the 3-block width
hull([(f, s, u) for f, s, u in ((.130, .66, .400), (-.590, .66, .400), (-.250, .738, .412), (-.640, .738, .412), (.130, .66, .330), (-.590, .66, .330), (-.250, .738, .362), (-.640, .738, .362))], "SHELL", .006, True)
hull([(f, s, u) for f, s, u in ((.165, .66, .392), (.165, .66, .338), (.060, .690, .405), (.060, .690, .325), (-.265, .745, .404), (-.265, .745, .370), (-.330, .738, .412), (-.330, .738, .362), (-.02, .66, .42), (-.02, .66, .31))], "FRAME", .004, True)
hull([(f, s, u) for f in (-.120, -.420) for s, u in ((.66, .405), (.728, .405), (.728, .455), (.705, .490), (.66, .490))], "FRAME", .008, True)
box(-.270, .722, .4475, (.170, .020, .034), "GLOW", .003, True)

# The flat top: two bolted plates and a dark hatch
for f0, f1 in ((.430, .035), (.015, -.380)):
    hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((f0, .300, 1.205), (f1, .300, 1.205), (f0 - .012, .286, 1.236), (f1 + .012, .286, 1.236))], "SHELL", .005)
    for f in (f0 - .05, f1 + .05):
        for s in (.235, -.235):
            stud((f, s, 1.236), (0, 0, 1), .015, .006, "STEEL", 6, True)
hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((-.410, .215, 1.205), (-.455, .262, 1.205), (-.700, .262, 1.205), (-.418, .205, 1.240), (-.460, .250, 1.240), (-.700, .250, 1.240))], "FRAME", .005)
for i in range(4):
    box(-.500 - i * .048, 0, 1.2405, (.022, .30, .008), "TRIM", .001)

# The collar the nozzle turns in
octagon([(-.685, .612), (-.825, .612), (-.845, .590), (-.845, .520), (-.685, .520)], "FRAME", .006)
octagon([(-.740, .618), (-.772, .618), (-.772, .560), (-.740, .560)], "STEEL", .002)
lathe([(-.69, 0), (-.69, .56), (-.835, .545), (-.835, .44), (-.80, .42), (-.80, 0)], 32, "TRIM", False, 0, 0, True, lambda a, x, y: (a, x, MID + y))
for i in range(8):                                                       # blocks on its corners
    t = math.radians(22.5 + i * 45)
    a, b = Vector((math.sin(t), math.cos(t))), Vector((math.cos(t), -math.sin(t)))
    hull([(f, a.x * r + b.x * w, MID + a.y * r + b.y * w) for f, r in ((-.70, .655), (-.70, .60), (-.805, .652), (-.825, .635), (-.825, .59)) for w in (-.042, .042)], "FRAME", .005)

# Underneath: a pedestal on a one-block foot that looks right whichever way up it's fixed
W = 1 / SLIM                                                             # sideways, so the foot ends up square
foot = lambda h, c, u: [(a * x, b * y * W, u) for a in (1, -1) for b in (1, -1) for x, y in ((h - c, h), (h, h - c))]
hull(foot(.240, .05, -.250) + foot(.240, .05, -.196) + foot(.226, .05, -.178), "FRAME", .005)
hull(foot(.165, .03, -.185) + foot(.165, .03, -.140) + foot(.275, .05, .030), "FRAME", .006)
for k in (1, -1):
    hull([(f, k * s * W, u) for f, s, u in ((-.115, .160, -.130), (.115, .160, -.130), (-.185, .262, .005), (.185, .262, .005), (-.115, .172, -.130), (.115, .172, -.130), (-.185, .274, .005), (.185, .274, .005))], "HAZARD", .002)
    hull([(k * f, s * W, u) for f, s, u in ((.160, -.115, -.130), (.160, .115, -.130), (.262, -.185, .005), (.262, .185, .005), (.172, -.115, -.130), (.172, .115, -.130), (.274, -.185, .005), (.274, .185, .005))], "HAZARD", .002)
hull(foot(.330, .06, .000) + foot(.345, .06, .020) + foot(.345, .06, .050), "FRAME", .006)          # the collar it meets the body in
for a in (1, -1):
    for b in (1, -1):                                                    # a bolt in each corner of the foot, and a rib over it
        post(a * .196, b * .196 * W, [(-.19, 0), (-.19, .034), (-.160, .030), (-.160, .018), (-.170, .016), (-.170, 0)], 6, "STEEL", .002, 0, False)
        c = lambda r, w, u: (a * (r + w), b * (r - w) * W, u)
        hull([c(r, w, u) for r, u in ((.130, -.185), (.165, -.185), (.290, .020), (.200, .020)) for w in (-.016, .016)], "STEEL", .003)
for k in (1, -1):                                                        # hoses from the pedestal up into the cheeks
    for f, r in ((.10, .018), (-.02, .014), (-.12, .018)):
        tube(curve([(f, k * .20, -.06), (f - .02, k * .33, -.085), (f - .035, k * .45, -.03), (f - .04, k * .50, .07)], 4), r, 8, "RUBBER")
finish("ThrusterBody", (0, 0, 0))
body = bpy.context.view_layer.objects.active

# ================================================================ the nozzle, about its pivot
MID = 0
part_kit.at = lambda p: Vector((p[1] * SLIM, -p[0], p[2] * SLIM))       # the rest is made about its own middle
octagon([(.015, .505), (-.035, .520), (-.105, .520), (-.122, .505), (-.122, .440), (.015, .440)], "FRAME", .005, centre=0)
octagon([(-.056, .526), (-.080, .526), (-.080, .48), (-.056, .48)], "STEEL", .002, centre=0)
line = lambda a, x, y: (a, x, y)
lathe([(.015, .475), (-.100, .455), (-.100, .430), (.010, .250), (.030, 0)], 40, "TRIM", False, 0, 0, True, line)     # the bowl
for i in range(16):                                                      # ribs down it
    t = i * math.tau / 16
    a, b = Vector((math.sin(t), math.cos(t))), Vector((math.cos(t), -math.sin(t)))
    hull([(f, a.x * r + b.x * w, a.y * r + b.y * w) for f, r in ((-.108, .450), (-.104, .425), (-.006, .262), (.02, .255), (.02, .45)) for w in (-.011, .011)], "STEEL", .002)
lathe([(-.020, .268), (-.034, .262), (-.034, .236), (-.015, .230)], 40, "STEEL", False, 0, 0, True, line)
lathe([(-.010, .232), (-.016, .228), (-.016, .172), (-.010, .168)], 40, "GLOW", False, 0, 0, True, line)              # a hot ring round a dark middle
lathe([(.0, .170), (-.030, .166), (-.052, .120), (-.092, .050), (-.100, 0)], 32, "FRAME", False, 0, 0, True, line)     # the centre cone
lathe([(-.0585, .1115), (-.0655, .1000)], 32, "GLOW", False, 0, 0, True, line)
for i in range(8):                                                       # petal hinges and their rams
    t = i * math.tau / 8
    a, b = Vector((math.sin(t), math.cos(t))), Vector((math.cos(t), -math.sin(t)))
    for w in (-.115, .115):
        hull([(f, a.x * r + b.x * (w + d), a.y * r + b.y * (w + d)) for f, r in ((-.070, .515), (-.070, .548), (-.118, .548), (-.135, .530), (-.135, .495)) for d in (-.026, .026)], "FRAME", .004)
finish("ThrusterNozzle", (0, 0, 0))
nozzle = bpy.context.view_layer.objects.active

# ================================================================ one petal, about its hinge: it lies back from there, closing in
FAR, IN = -.262, -.105
hull([(f, s * k, u) for k in (1, -1) for f, s, u in ((.004, .190, .012), (.004, .196, -.026), (FAR, .146, IN + .010), (FAR, .150, IN - .016), (-.13, .176, -.030), (-.13, .176, -.062))], "FRAME", .005)
hull([(f, s * k, u) for k in (1, -1) for f, s, u in ((-.034, .135, .002), (-.055, .150, -.006), (-.185, .118, -.058), (-.215, .085, -.070), (-.040, .128, .022), (-.060, .140, .014), (-.180, .108, -.034), (-.205, .080, -.044))], "FRAME", .004)   # a raised panel
hull([(f, s * k, u) for k in (1, -1) for f, s, u in ((FAR + .030, .151, IN + .024), (FAR - .002, .145, IN + .012), (FAR - .002, .149, IN - .020), (FAR + .030, .155, IN - .010))], "STEEL", .003)                                                   # its heat-worn tip
hull([(f, s * k, u) for k in (1, -1) for f, s, u in ((-.03, .150, -.030), (FAR + .02, .120, IN - .010), (-.03, .140, -.044), (FAR + .02, .112, IN - .026))], "TRIM", .002)                                                                           # its lining
for k in (1, -1):
    stud((-.075, k * .105, .0105), (.36, 0, 1), .011, .005, "STEEL", 6, True)
finish("ThrusterPetal", (0, 0, 0))
petal = bpy.context.view_layer.objects.active
save("thruster.blend")
