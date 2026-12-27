"""Builds the twin SMG (SG-12) from scratch -> art/smg.blend. It stands on the plasma cannon's stand, so this is only the gun.

    blender -b --python tools/make_smg.py                       the model (REPLACES art/smg.blend)
    python tools/smg_markings.py                                its lettering and panel lines
    blender -b art/smg.blend --python tools/bake_part.py -- smg   its textures -> parts/smg_*.png
    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"   into parts/parts.glb

To change the model by hand, edit the .blend and run only the last two.

The tier 5 one (SG-20) is the same gun with wide breathers on its sides: put `-- smg5` after the first command, `smg5` after the
second, and smg5 for smg in the third -> art/smg5.blend, parts/smg5_*.png.
"""
import math, os, sys
WIDE = "smg5" in sys.argv                                                  # the tier 5 one
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

HINGE = (-0.10, 0.375)  # the stand's, as in make_plasma.py
AXIS = 0.185            # the barrels' height above the hinge
APART = 0.128           # each barrel from the middle
part_kit.lift = AXIS


def barrel(profile, n, mat, closed=False):
    lathe(profile, n, mat, closed, place=lambda a, x, y: (a, APART + x, y))
    lathe(profile, n, mat, closed, place=lambda a, x, y: (a, -APART + x, y))


def on_barrel(angle, f0, f1, half, r0, r1, corner, mat, bevel=0.0):
    sn, cs = math.sin(math.radians(angle)), math.cos(math.radians(angle))
    hull([(f, APART + sn * r + cs * w, cs * r - sn * w) for r in (r0, r1) for f, w in ((f0 + corner, -half), (f1 - corner, -half), (f1, -half + corner), (f1, half - corner),
          (f1 - corner, half), (f0 + corner, half), (f0, half - corner), (f0, -half + corner))], mat, bevel, True)


# ---------------------------------------------------------------- receivers: an upper and a lower shell round a lit core
def shell(f0, f1, up, mat="SHELL", shrink=0.0):
    k = 1 if up else -1
    hull([(f, s, k * u) for f in (f0, f1) for s, u in ((.054, .022), (.054, .088 - shrink), (.064, .098 - shrink), (.160, .098 - shrink), (.206, .060 - shrink), (.206, .022))], mat, .004, True)
hull([(f, s, u) for f in (.40, 1.045) for s, u in ((.066, -.085), (.066, .085), (.158, .085), (.186, .058), (.186, -.058), (.158, -.085))], "FRAME", .003, True)
shell(.468, .972, True)
shell(.984, 1.062, True)
shell(.468, .937, False)
shell(.949, 1.022, False)
for s, r in ((.186, 1), (.066, -1)):                                     # the light showing between the shells, outside and in
    for f0, f1, half in ((.620, .955, .0065), (.500, .524, .0155), (.534, .558, .0155), (.568, .592, .0155)):
        hull([(f, s + r * d, u * half) for f in (f0, f1) for d in (-.01, .0035) for u in (-1, 1)], "GLOW", 0, True)
    hull([(f, s + r * d, u * .0195) for f in (.604, .612) for d in (-.01, .010) for u in (-1, 1)], "STEEL", .0015, True)
for f in (.860,):                                                         # straps holding the shells together
    hull([(f + a * .016, s, u) for a in (-1, 1) for s, u in ((.195, -.030), (.195, .030), (.2125, -.026), (.2125, .026))], "FRAME", .003, True)

# ---------------------------------------------------------------- barrels
barrel([(1.017, .03), (1.017, .057), (1.073, .057), (1.081, .050), (1.081, .03)], 24, "FRAME")
barrel([(1.072, .039), (1.137, .039), (1.140, .0435), (1.149, .0435), (1.152, .039), (1.161, .039), (1.166, .046), (1.317, .046), (1.323, .041), (1.323, .028), (1.311, .026), (1.166, .025), (1.166, 0)], 24, "STEEL")
for a in (0, 60, 120, 180, 240, 300):
    for f in (1.181, 1.210, 1.239, 1.268):
        on_barrel(a, f, f + .019, .0115, .040, .0468, .005, "TRIM")
for a in (45, 135, 225, 315):
    on_barrel(a, 1.091, 1.129, .007, .034, .0398, .004, "TRIM")

# ---------------------------------------------------------------- chassis: two armoured halves with a deep split between them
rows = [(.448, ((.052, .104), (.150, .104), (.214, .056), (.217, -.058), (.168, -.102), (.052, -.102))),
        (.120, ((.052, .140), (.138, .136), (.232, .060), (.235, -.064), (.180, -.120), (.052, -.120))),
        (-.130, ((.052, .132), (.130, .128), (.212, .054), (.214, -.058), (.165, -.114), (.052, -.114))),
        (-.290, ((.052, .108), (.112, .104), (.172, .046), (.174, -.050), (.130, -.094), (.052, -.094)))]
hull([(f, s, u) for f, ring in rows for s, u in ring], "SHELL", .005, True)
hull([(f, s, u) for f in (.425, .462) for s, u in ((.048, -.092), (.048, .094), (.155, .094), (.208, .052), (.208, -.052), (.162, -.092))], "TRIM", .003, True)
hull([(f, s, u) for s in (-.056, .056) for f, u in ((.640, -.066), (.640, -.034), (.440, -.020), (.160, .030), (.100, .100), (-.300, .085), (-.300, -.100), (.440, -.092))], "FRAME", .004)
for f in (.185, .270, .355):                                             # lights in the bottom of the split
    floor = face_at((f, 0, .6), (0, 0, -1))
    on_face(floor, -.034, .034, -.020, .020, -.01, .002, "TRIM", 0, .006, False)
    on_face(floor, -.028, .028, -.012, .012, -.01, .004, "GLOW", 0, .003, False)
for f in (.085, .40):                                                    # bridges across it
    hull([(f + a, s, u) for a in (-.018, .018) for s in (-.062, .062) for u in (.05, .118 if f < .2 else .068)], "FRAME", .004)

# The flared rear: two long blades swept up and out, two short ones below.
hull([(.06, .120, .141), (.06, .232, .062), (.06, .115, .10), (.06, .215, .03), (-.22, .150, .172), (-.22, .252, .098), (-.22, .140, .12), (-.22, .232, .052),
      (-.455, .238, .226), (-.455, .300, .184), (-.455, .230, .198), (-.455, .288, .160)], "HULL", .005, True)
hull([(-.425, .222, .228), (-.425, .304, .174), (-.425, .214, .186), (-.425, .288, .142), (-.478, .246, .236), (-.478, .308, .194), (-.478, .240, .204), (-.478, .296, .166)], "FRAME", .004, True)
hull([(.02, .14, -.070), (.02, .222, -.066), (.02, .14, -.112), (.02, .200, -.104), (-.20, .15, -.085), (-.20, .232, -.088), (-.20, .15, -.118), (-.20, .222, -.116),
      (-.395, .205, -.132), (-.395, .272, -.142), (-.395, .205, -.154), (-.395, .266, -.162)], "HULL", .004, True)
hull([(-.370, .192, -.121), (-.370, .273, -.131), (-.370, .192, -.153), (-.370, .266, -.161), (-.415, .210, -.132), (-.415, .277, -.143), (-.415, .210, -.160), (-.415, .271, -.169)], "FRAME", .003, True)

# ---------------------------------------------------------------- side pods: amber light in front, armour, then lit cells
if not WIDE:
    hull([(.200, .288, .030), (.200, .288, -.062), (-.030, .288, .030), (-.030, .288, -.062), (.245, .205, .056), (.245, .205, -.088), (-.085, .205, .054), (-.085, .205, -.086)], "SHELL", .005, True)
    hull([(.186, .294, .036), (.186, .294, -.068), (.276, .262, .034), (.276, .262, -.066), (.312, .200, .050), (.312, .200, -.082), (.176, .200, .062), (.176, .200, -.094)], "FRAME", .005, True)
    vent(face_at((.234, .6, -.016), (0, -1, 0)), .084, .080, 5, "AMBER", rim=.004)
    hull([(-.050, .262, .028), (-.050, .262, -.060), (-.215, .232, .024), (-.215, .232, -.056), (-.040, .18, .044), (-.040, .18, -.076), (-.235, .16, .040), (-.235, .16, -.072)], "FRAME", .004, True)
    for f, length, bars, mat in ((-.102, .062, 4, "AMBER"), (-.176, .056, 2, "GLOW")):
        vent(face_at((f, .6, -.016), (0, -1, 0)), length, .062, bars, mat, rim=.004)
    cap = face_at((.085, .6, -.016), (0, -1, 0))                             # nothing on the pod itself: that's where the lettering goes
    for x in (-.098, .085):
        for y in (-.036, .036):
            on_face(cap, x - .0055, x + .0055, y - .0055, y + .0055, -.002, .004, "STEEL", 0, .003)
else:                                                                    # breathers: wide wedges bolted on, with an amber grille in the slope at each end
    def pod(front, back, grow, mat, bevel):                              # its front and back edges, each (forward at the body, forward at its outside)
        hull([(f, s, u) for near, far in (front, back) for f, s, u in ((near, .200, .082 + grow), (near, .200, -.092 - grow), (far + (near - far) * .09, .428 + grow, .074 + grow),
              (far + (near - far) * .09, .428 + grow, -.082 - grow), (far, .452 + grow, .048 + grow), (far, .452 + grow, -.056 - grow))], mat, bevel, True)
    pod((.292, .196), (-.112, -.016), 0, "SHELL", .005)
    pod((.336, .240), (.290, .194), .007, "FRAME", .006)
    pod((-.156, -.060), (-.110, -.014), .007, "FRAME", .006)
    for f, way, frames in ((.7, -1, part_kit.pieces[-4:-2]), (-.7, 1, part_kit.pieces[-2:])): # each grille's sunk in its frame
        slope = face_at((f, .334, -.004), (way, 0, 0))
        for one in frames:
            cut(one, lambda: on_face(slope, -.094, .094, -.058, .058, -.026, .05, "FRAME", 0, .016))
        vent(face_at((f, .334, -.004), (way, 0, 0)), .182, .110, 6, "AMBER", rim=.002)
    lid = face_at((.090, .345, .6), (0, 0, -1))
    on_face(lid, -.050, .050, -.030, .030, -.01, .005, "FRAME", .002, .008)
    on_face(lid, -.040, .040, -.021, .021, 0, .008, "STEEL", .002, .006)
    for f, s in ((.205, .268), (-.025, .268), (.168, .412), (.012, .412)):
        stud(face_at((f, s, .6), (0, 0, -1))[0].yxz * Vector((-1, 1, 1)) - Vector((0, 0, AXIS)), (0, 0, 1), .0065, .004)
        stud(face_at((f, -s, .6), (0, 0, -1))[0].yxz * Vector((-1, 1, 1)) - Vector((0, 0, AXIS)), (0, 0, 1), .0065, .004)
    hull([(-.120, .238, .028), (-.120, .238, -.060), (-.275, .206, .024), (-.275, .206, -.056), (-.110, .16, .044), (-.110, .16, -.076), (-.288, .13, .040), (-.288, .13, -.072)], "FRAME", .004, True)
    for f, length, bars, mat in ((-.182, .040, 2, "GLOW"), (-.236, .056, 4, "AMBER")):
        vent(face_at((f, .6, -.016), (0, -1, 0)), length, .062, bars, mat, rim=.004)
latch = face_at((.372, .6, .0), (0, -1, 0))                              # the latch in front of the pod
on_face(latch, -.040, .040, -.024, .024, -.01, .012, "FRAME", .004, .008)
on_face(latch, -.024, .018, -.010, .010, 0, .016, "STEEL", .002, .003)

# ---------------------------------------------------------------- on top
blade = face_at((-.060, .188, .6), (0, 0, -1))                           # a grille in the front of each upper blade
vent(blade, .170, .068, 8)
panel = face_at((-.270, .212, .6), (0, 0, -1))
on_face(panel, -.050, .050, -.022, .022, -.01, .004, "HULL", .002, .008)
hull([(f, s, u) for s in (-.086, .086) for f, u in ((.170, .128), (.150, .158), (-.030, .164), (-.045, .120))], "FRAME", .005)    # ribbed cover over the split
for i in range(6):
    f = .128 - i * .026
    hull([(f + a, s, u) for a in (0, -.013) for s in (-.060, .060) for u in (.15, .1655 + i * .0009)], "STEEL", .002)
hull([(f, s, u) for s in (-.078, .078) for f, u in ((-.058, .120), (-.066, .158), (-.205, .152), (-.222, .105))], "FRAME", .005)
vent(face_at((-.135, 0, .6), (0, 0, -1)), .112, .094, 5, "AMBER", False, rim=.004)
hull([(f, s, u) for s in (-.040, .040) for f, u in ((-.222, .100), (-.230, .128), (-.272, .122), (-.285, .090))], "STEEL", .004)

# ---------------------------------------------------------------- exhaust
hull([(f, a * s, u) for a in (-1, 1) for f, s, u in ((-.270, .150, .072), (-.270, .150, -.070), (-.270, .100, .100), (-.270, .100, -.092), (-.335, .128, .058), (-.335, .128, -.056), (-.335, .084, .084), (-.335, .084, -.078))], "FRAME", .005)
lathe([(-.325, .05), (-.325, .078), (-.335, .084), (-.368, .084), (-.376, .078), (-.376, .062), (-.356, .058)], 32, "STEEL")
lathe([(-.352, .060), (-.362, .042), (-.366, 0)], 32, "GLOW")
for i in range(4):
    claw(i * 90 + 45, [(-.345, .016, .062, .004, .004), (-.372, .016, .066, .003, .003)], "FRAME", 0)

# ---------------------------------------------------------------- the hinge's lugs, and hoses
hull([(f, k * s, u) for k in (-1, 1) for f, s, u in ((.085, .112, -.100), (-.110, .112, -.100), (.050, .138, -.112), (-.070, .138, -.112), (.046, .138, -AXIS - .020), (-.046, .138, -AXIS - .020), (.026, .138, -AXIS - .046), (-.026, .138, -AXIS - .046))], "FRAME", .005)
rod((0, -.205, -AXIS), (0, .205, -AXIS), .022, 16, "STEEL")
for k in (1, -1):
    for i in range(3):
        f = .255 - i * .034
        rod((f, k * .118, -.108), (f, k * .118, -.126), .0135, 10, "STEEL")
        tube(curve([(f, k * .118, -.118), (f - .003, k * .118, -.160), (f - .032, k * .114, -.198 + i * .006), (.088 - i * .012, k * .108, -.205 + i * .012), (.035 - i * .01, k * .100, -.170)], 4), .0085, 8, "RUBBER")
    tube(curve([(-.200, k * .120, -.095), (-.212, k * .130, -.155), (-.165, k * .138, -.205), (-.095, k * .132, -.215), (-.040, k * .120, -.190)], 4), .0105, 8, "RUBBER")
finish("Smg5Turret" if WIDE else "SmgTurret", at((HINGE[0], 0, HINGE[1])) - Vector((0, 0, AXIS)))
save("smg5.blend" if WIDE else "smg.blend")
