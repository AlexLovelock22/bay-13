"""Builds the Forge's two machines from scratch -> art/machines.blend and parts/machines.glb.

    blender -b --python tools/make_machines.py

The printer that makes parts: Printer stands still, PrinterBeam climbs as it goes, and PrinterHead runs along the beam. And the
press that scraps them: Press stands still and PressRam comes down. They stand on the same base, with the origin in the middle on
top of the bed. The moving pieces' origins are at their lowest point: the head's (and the beam's) is the nozzle's tip.
build/machine.gd moves them and gives them their colours, by the names used here. Everything is (forward, side, up) in metres.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import part_kit
from part_kit import *

part_kit.at = lambda p: Vector((p[1], -p[0], p[2]))
for name in ("CREAM", "HOT", "CHROME"):
    if name not in part_kit.mats:
        part_kit.mats[name] = bpy.data.materials.new(name)


def slab(f, s, c, u0, u1, mat, bevel=.02, grow=0.0, at_f=0.0):
    """An upright block with its four corners cut off. `grow` makes its foot bigger."""
    ring = lambda g, u: [(at_f + a * (f + g - (c if k else 0)), b * (s + g - (0 if k else c)), u) for a in (-1, 1) for b in (-1, 1) for k in (0, 1)]
    hull(ring(grow, u0) + ring(0, u1), mat, bevel)


def stripes(f, s0, s1, u0, u1, wide=.09):
    """Hazard tape across the front."""
    box(f, (s0 + s1) / 2, (u0 + u1) / 2, (.02, s1 - s0, u1 - u0), "FRAME", .003)
    x, lean = s0 + .02, (u1 - u0) * .8
    while x + wide + lean < s1:
        hull([(f + d, a + b, u) for d in (.0, .016) for a, u in ((x, u0 + .012), (x + lean, u1 - .012)) for b in (0, wide)], "HAZARD", 0)
        x += wide * 2


def base():
    """The foot, and the bed everything's made or scrapped on."""
    slab(1.05, 1.95, .35, -.95, -.72, "FRAME", .025, .06)                    # the foot
    slab(.98, 1.80, .32, -.74, -.24, "CREAM", .03, .05)
    slab(1.00, 1.84, .34, -.26, -.14, "FRAME", .015)
    slab(.92, 1.10, .30, -.16, -.05, "CREAM", .015)
    post(0, 0, [(-.10, .0), (-.10, .86), (-.03, .86), (-.02, .84), (-.02, .0)], 48, "FRAME", .004)       # the bed
    post(0, 0, [(-.03, .79), (-.005, .79), (-.005, .73), (-.03, .73)], 48, "HOT")
    post(0, 0, [(-.03, .0), (-.03, .70), (-.006, .70), (.0, .69), (.0, .0)], 48, "STEEL")
    for i in range(8):
        a = math.radians(22.5 + i * 45)
        stud((.825 * math.cos(a), .825 * math.sin(a), -.02), (0, 0, 1), .022, .014)
    stripes(.985, -.80, .80, -.225, -.165)
    for s in (-.98, .98):                                                    # hatches either side of a vent
        box(1.02, s, -.48, (.05, .62, .30), "FRAME", .012)
        box(1.045, s, -.48, (.03, .54, .22), "CREAM", .012)
        for a in (-1, 1):
            for b in (-1, 1):
                stud((1.06, s + a * .23, -.48 + b * .075), (1, 0, 0), .016, .010)
    box(1.03, 0, -.48, (.06, 1.10, .34), "FRAME", .015)
    for i in range(9):
        hull([(1.055 + d, -.44 + i * .11 + b + (.05 if u > -.48 else 0), u) for d in (0, .015) for b in (-.02, .02) for u in (-.60, -.36)], "HOT", .003)


# ================================================================ the press
base()
for k in (1, -1):                                                        # the columns
    hull([(f, k * s, u) for f in (-.40, .40) for s in (1.22, 1.74) for u in (-.16, 2.75)], "FRAME", .03)
    hull([(f, k * s, u) for f, s, u in ((.52, 1.26, -.14), (.52, 1.80, -.14), (-.52, 1.80, -.14), (-.52, 1.26, -.14), (.46, 1.30, .55), (.46, 1.80, .55), (-.46, 1.80, .55), (-.46, 1.30, .55))], "CREAM", .025)
    hull([(f, k * s, u) for f, s, u in ((.46, 1.30, 1.75), (.46, 1.82, 1.75), (-.46, 1.82, 1.75), (-.46, 1.30, 1.75), (.54, 1.24, 2.55), (.54, 1.84, 2.55), (-.54, 1.84, 2.55), (-.54, 1.24, 2.55))], "CREAM", .025)
    box(.405, k * 1.50, 1.15, (.03, .30, 1.06), "TRIM", .006)            # what shows between the armour
    box(.42, k * 1.50, 1.15, (.02, .07, .92), "GLOW", .004)
    for u in (.70, 1.60):
        box(.43, k * 1.50, u, (.06, .40, .07), "STEEL", .010)
    rod((0, k * 1.19, -.1), (0, k * 1.19, 2.6), .065, 20, "CHROME")      # what the ram slides on
    for u in (.02, .42):
        for s in (1.36, 1.72):
            stud((.50 if u < .2 else .465, k * s, u), (1, 0, 0), .020, .014)
    tube(curve([(-.1, k * 1.80, .30), (.0, k * 1.98, .55), (.0, k * 2.00, 1.4), (.0, k * 1.98, 2.2), (-.1, k * 1.80, 2.5)], 6), .045, 10, "RUBBER" if "RUBBER" in part_kit.mats else "TRIM")
    tube(curve([(.12, k * 1.80, .38), (.16, k * 1.93, .60), (.16, k * 1.95, 1.4), (.16, k * 1.93, 2.1), (.12, k * 1.80, 2.4)], 6), .030, 10, "STEEL")

slab(.62, 1.90, .22, 2.56, 2.72, "FRAME", .02)                           # the crown
hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((.74, 1.74, 2.72), (.60, 1.94, 2.72), (-.60, 1.94, 2.72), (.74, 1.62, 3.12), (.60, 1.86, 3.12), (-.60, 1.86, 3.12), (.50, 1.30, 3.36), (-.55, 1.30, 3.36))], "CREAM", .035)
hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((.80, .70, 2.66), (.80, .86, 2.80), (.79, .72, 3.16), (.60, .60, 3.42), (-.5, .60, 3.42), (-.5, .80, 2.70))], "FRAME", .03)
for u in (2.82, 2.92, 3.02):
    box(.80, 0, u, (.03, .92, .045), "GLOW", .004)
for k in (1, -1):
    box(.715, k * 1.26, 2.90, (.08, .50, .20), "TRIM", .01)
    for i in range(5):
        hull([(.745 + d, k * (1.06 + i * .10) + b, u) for d in (0, .025) for b in (-.03, .03) for u in (2.82, 2.98)], "STEEL", .004)
    for s in (.98, 1.60):
        stud((.725, k * s, 2.78), (1, 0, 0), .020, .014)
    post(0, k * .55, [(3.38, 0), (3.38, .30), (3.50, .30), (3.52, .26), (3.86, .26), (3.90, .22), (3.90, 0)], 32, "STEEL", .008)      # the cylinders
    post(0, k * .55, [(3.60, .275), (3.68, .275)], 32, "HAZARD")
stripes(.605, -1.70, -.90, 2.60, 2.68)
stripes(.605, .90, 1.70, 2.60, 2.68)
finish("Press", (0, 0, 0))

# and its ram
slab(.62, .80, .20, .0, .10, "STEEL", .012)                              # the die
slab(.56, .74, .18, .08, .16, "FRAME", .01)
slab(.66, 1.06, .20, .15, .52, "FRAME", .03)
hull([(f, s * k, u) for k in (1, -1) for f, s, u in ((.70, .92, .20), (.70, .92, .40), (.64, .80, .50), (.64, .80, .16))], "CREAM", .02)
stripes(.705, -.80, .80, .25, .35)
for k in (1, -1):
    post(0, k * 1.19, [(.10, .075), (.10, .17), (.14, .19), (.50, .19), (.54, .17), (.54, .075)], 28, "STEEL", .006)
    hull([(f, k * s, u) for f in (-.24, .24) for s in (.95, 1.19) for u in (.20, .46)], "FRAME", .015)
    post(0, k * .55, [(.50, .0), (.50, .20), (.60, .20), (.62, .16), (.62, .0)], 28, "STEEL", .006)
    rod((0, k * .55, .5), (0, k * .55, 3.3), .115, 28, "CHROME")
    for s in (.40, .86):
        stud((.70, k * s, .44 if s < .8 else .22), (1, 0, 0), .018, .012)
finish("PressRam", (0, 0, 0))

# ================================================================ the printer
base()
for k in (1, -1):                                                        # a mast each side, with a rail the beam climbs
    hull([(f, k * s, u) for f, s, u in ((.52, 1.30, -.14), (.52, 1.80, -.14), (-.52, 1.80, -.14), (-.52, 1.30, -.14), (.40, 1.36, .34), (.40, 1.78, .34), (-.40, 1.78, .34), (-.40, 1.36, .34))], "CREAM", .025)
    hull([(f, k * s, u) for f in (-.26, .22) for s in (1.44, 1.72) for u in (.30, 2.95)], "FRAME", .025)
    hull([(f, k * s, u) for f, s, u in ((.32, 1.52, .42), (.32, 1.80, .42), (-.32, 1.80, .42), (-.32, 1.52, .42), (.32, 1.52, 2.75), (.32, 1.80, 2.75), (-.32, 1.80, 2.75), (-.32, 1.52, 2.75))], "CREAM", .03)
    box(.33, k * 1.66, 1.55, (.03, .07, 1.95), "TRIM", .005)
    box(.335, k * 1.66, 1.55, (.03, .035, 1.85), "GLOW", .003)
    for f in (-.12, .12):
        rod((f, k * 1.36, .10), (f, k * 1.36, 2.95), .035, 16, "CHROME")
    rod((0, k * 1.36, .10), (0, k * 1.36, 2.95), .050, 12, "STEEL")      # the screw that lifts it
    for i in range(38):
        post(0, k * 1.36, [(.16 + i * .072, .050), (.17 + i * .072, .062), (.19 + i * .072, .062), (.20 + i * .072, .050)], 12, "STEEL", smooth=False)
    for u in (.02, .22):
        for s in (1.42, 1.72):
            stud((.50 if u < .1 else .455, k * s, u), (1, 0, 0), .018, .012)
    for u in (.62, 2.48):
        stud((.325, k * 1.73, u), (1, 0, 0), .016, .010)
    post(-.02, k * 1.36, [(2.93, 0), (2.93, .15), (3.12, .15), (3.15, .11), (3.15, 0)], 24, "STEEL", .006)       # its motor
slab(.36, 1.86, .16, 2.94, 3.12, "FRAME", .02)                           # across the top
hull([(f, k * s, u) for k in (1, -1) for f, s, u in ((.40, 1.20, 2.99), (.40, 1.20, 3.09), (.34, 1.05, 3.20), (-.34, 1.05, 3.20), (-.36, 1.24, 2.99))], "CREAM", .025)
for u in (3.03, 3.09):
    box(.40, 0, u, (.03, .80, .030), "GLOW", .003)
for k in (1, -1):
    stripes(.365, *sorted((k * 1.30, k * 1.78)), 2.99, 3.07)
for i, s in enumerate((-.66, -.22, .22, .66)):                           # what it prints with, in cartridges
    post(0, s, [(3.18, 0), (3.18, .17), (3.24, .17), (3.25, .15), (3.60, .15), (3.61, .17), (3.68, .17), (3.71, .12), (3.71, 0)], 28, "CREAM" if i % 3 else "STEEL", .006)
    post(0, s, [(3.31, .155), (3.54, .155)], 28, "HOT" if i % 3 else "GLOW")
    box(.16, s, 3.425, (.03, .07, .30), "FRAME", .005)
    tube(curve([(-.05, s, 3.66), (-.20, s, 3.86), (-.40, s * .8, 3.70), (-.44, s * .6, 3.1)], 5), .024, 8, "RUBBER")
finish("Printer", (0, 0, 0))

for f in (-.13, .13):                                                    # the beam the head runs along
    rod((f, -1.36, .60), (f, 1.36, .60), .038, 16, "CHROME")
hull([(f, s, u) for s in (-1.24, 1.24) for f, u in ((-.10, .66), (.10, .66), (.13, .70), (.13, .78), (.08, .83), (-.08, .83), (-.13, .78), (-.13, .70))], "FRAME", .012)
stripes(.135, -1.0, 1.0, .705, .775)
for k in (1, -1):
    hull([(f, k * s, u) for f in (-.24, .24) for s, u in ((1.20, .50), (1.48, .50), (1.48, .88), (1.26, .88), (1.20, .80))], "CREAM", .02)
    box(.25, k * 1.35, .69, (.03, .14, .20), "TRIM", .006)
    box(.265, k * 1.35, .69, (.02, .07, .13), "GLOW", .003)
finish("PrinterBeam", (0, 0, 0))

hull([(f, s, u) for f, s, u in [(a * .24, b * .22, u) for a in (1, -1) for b in (1, -1) for u in (.46, .84)] + [(a * .20, b * .18, .90) for a in (1, -1) for b in (1, -1)]], "CREAM", .025)
hull([(a * f, b * s, u) for a in (1, -1) for b in (1, -1) for f, s, u in ((.20, .19, .48), (.13, .12, .34))], "FRAME", .012)
box(.245, 0, .72, (.03, .28, .13), "TRIM", .008)
for s in (-.08, 0, .08):
    box(.26, s, .72, (.02, .045, .08), "HOT", .003)
post(0, 0, [(.36, .0), (.36, .085), (.22, .085), (.20, .070), (.10, .040), (.0, .018), (.0, .0)], 24, "BRONZE")
for u in (.24, .28, .32):
    post(0, 0, [(u, .085), (u, .115), (u + .014, .115), (u + .014, .085)], 24, "STEEL")
for k in (1, -1):                                                        # lamps that set each layer
    hull([(f, k * s, u) for f in (-.045, .045) for s, u in ((.13, .40), (.22, .44), (.19, .20), (.13, .20))], "STEEL", .008)
    box(0, k * .158, .196, (.07, .045, .012), "GLOW", .002)
    stud((.252, k * .16, .54), (1, 0, 0), .014, .009)
tube(curve([(-.12, .08, .88), (-.18, .10, 1.10), (-.30, .16, 1.18), (-.40, .30, 1.05)], 6), .035, 10, "RUBBER")
finish("PrinterHead", (0, 0, 0))

save("machines.blend")
bpy.ops.object.select_all(action="DESELECT")
for name in ("Press", "PressRam", "Printer", "PrinterBeam", "PrinterHead"):
    bpy.data.objects[name].select_set(True)
    print("MADE", name, len(bpy.data.objects[name].data.polygons), bpy.data.objects[name].matrix_world.translation[:], [m.name for m in bpy.data.objects[name].data.materials])
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "parts", "machines.glb"), use_selection=True, export_yup=True, export_image_format="NONE", export_apply=True)
