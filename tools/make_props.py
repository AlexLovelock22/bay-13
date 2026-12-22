"""Models the yard's small things -> art/props.blend: cargo containers, a fuel tank and oil drums.

    blender -b --python tools/make_props.py          (REPLACES art/props.blend)

Then tools/bake_props.py paints them, and tools/export_props.py takes them into the game, where build/props.gd puts them anywhere.
They're from the shipbreaking yard's concept sheet, but built like the guns and the hangar: thick gunmetal frames with their corners
cut off, calm painted panels, and bolts, lettering and hazard stripes only where things join.

Everything is given as in the game: x along it, y up from the ground, z across it, in metres, with the origin under its middle.
They're modelled at about their real size. tools/export_props.py makes them as big as robots need them to be.
HULL can be painted any colour in the game; CREAM can't.
"""
import bpy, math, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit as kit
from part_kit import hull, tube, stud, sheet, lathe, curve

for name, color in {"CREAM": (.62, .60, .55), "LINING": (.24, .235, .22), "DECK": (.16, .155, .15), "INK": (.03, .03, .03), "LINE": (.65, .38, .03), "VOID": (.01, .01, .01)}.items():
    m = kit.mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)


def g(x, y, z):
    """A point in the game's axes, as the kit wants it."""
    return (z, x, y)


def as_is(x, y, z):
    return (x, y, z)


def box(x0, x1, y0, y1, z0, z1, mat, bevel=.012, on=as_is):
    hull([g(*on(x, y, z)) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], mat, bevel)


def panel(x0, x1, y0, y1, z0, z1, mat, corner=.1, bevel=.012, on=as_is, taper=.03):
    """A plate standing out along z, its corners cut off, a little smaller at the front."""
    pts = []
    for z, t in ((z0, 0), (z1, taper)):
        a0, a1, b0, b1, c = x0 + t, x1 - t, y0 + t, y1 - t, corner
        pts += [g(*on(x, y, z)) for x, y in ((a0 + c, b0), (a1 - c, b0), (a1, b0 + c), (a1, b1 - c), (a1 - c, b1), (a0 + c, b1), (a0, b1 - c), (a0, b0 + c))]
    hull(pts, mat, bevel)


def rod(a, b, r, mat="STEEL", n=10, on=as_is):
    kit.rod(g(*on(*a)), g(*on(*b)), r, n, mat)


def bolt(p, way, r=.022, on=as_is):
    q = on(*(p[i] + way[i] for i in range(3)))
    p = on(*p)
    stud(g(*p), g(*(q[i] - p[i] for i in range(3))), r, .014)


def words(says, high, x, y, z, on=as_is, mat="INK", bend=None):
    """Stencilled lettering, with its middle at x and its feet at y, seen from +z."""
    c = bpy.data.curves.new("words", "FONT")
    c.font = bpy.data.fonts.load(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", "arialbd.ttf"), check_existing=True)
    c.body, c.size, c.align_x, c.resolution_u = says, high * 1.38, "CENTER", 2
    o = bpy.data.objects.new("words", c)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(o)
    for v in me.vertices:
        q = bend(v.co.x + x, v.co.y + y) if bend else on(v.co.x + x, v.co.y + y, z)
        v.co = kit.at(g(*q))
    me.materials.clear()
    me.materials.append(kit.mats[mat])
    o = bpy.data.objects.new("words", me)
    bpy.context.collection.objects.link(o)
    kit.pieces.append(o)


def turned(y_axis_turn):
    """The same thing on another side: turned about the upright axis, a quarter or a half."""
    c, s = round(math.cos(y_axis_turn)), round(math.sin(y_axis_turn))
    return lambda x, y, z: (x * c + z * s, y, -x * s + z * c)


# ================================================================ containers
L, W, H = 3.0, 1.4, 2.9                                                   # half its length, half its width, and its height


def corrugated(x0, x1, y0, y1, deep, face, rows=1, on=as_is, push=None, mat="HULL", back=.03, step=.30):
    """Folded sheet: out to `face`, and in by `deep`, over and over along x."""
    n = max(1, round((x1 - x0) / step))
    w = (x1 - x0) / n
    line = [(x0, 0)]
    for i in range(n):
        a = x0 + w * i
        line += [(a + w * .28, 0), (a + w * .42, 1), (a + w * .86, 1), (a + w, 0)]
    def grid(z_add):
        out = []
        for r in range(rows + 1):
            y = y0 + (y1 - y0) * r / rows
            out.append([g(*on(x, y, face - deep * d + z_add + (push(x, y) if push else 0))) for x, d in line])
        return out
    sheet(grid(0), grid(-back), mat, 0)


def dent(x, y):
    """Something's been driven into this side: a deep crease, and a shallower knock."""
    along = (x - .75) * .92 + (y - 1.35) * .4
    across = (y - 1.35) * .92 - (x - .75) * .4
    d = -.30 * math.exp(-(across / .20) ** 2 * .5 - abs(across) * .9) * math.exp(-(along / .72) ** 2)
    d -= .13 * math.exp(-((x + 1.5) / .5) ** 2 - ((y - .95) / .45) ** 2)
    edge = min(1, (y - .28) / .3, (2.70 - y) / .3, (2.75 - abs(x)) / .3)  # it's still held at the frame
    return d * max(0, edge)


def door(side, angle, sag=0.0):
    """One of the two at the +x end, hung at that side and swung open. In its own axes x runs from the hinge and z out of its face."""
    a, c, s = math.radians(angle), math.cos(math.radians(angle)), math.sin(math.radians(angle))
    t = math.radians(sag)
    def on(x, y, z):
        x, y = x * math.cos(t) + (y - 1.5) * math.sin(t), 1.5 + (y - 1.5) * math.cos(t) - x * math.sin(t)
        return (2.86 + x * s + z * c, y, side * (1.22 - x * c + z * s))
    face = on if side > 0 else (lambda x, y, z: on(1.19 - x, y, z))       # so lettering reads the right way round
    box(.02, 1.19, .31, 2.67, 0, .05, "HULL", .010, on)
    if angle:
        panel(.10, 1.11, .42, 2.56, 0, -.02, "LINING", .08, .008, on)
    panel(.09, 1.12, .92, 2.05, .045, .085, "HULL", .10, .012, on)
    panel(.09, 1.12, 2.13, 2.60, .045, .075, "HULL", .07, .010, on)
    panel(.09, 1.12, .56, .84, .045, .075, "HULL", .07, .010, on)
    box(.05, 1.16, .33, .49, .045, .066, "HAZARD", .006, on)
    for x in (.33, .90):                                                  # what locks it: bars from top to bottom
        rod((x, .30, .125), (x, 2.70, .125), .024, "STEEL", 8, on)
        for y in (.40, .88, 2.09, 2.62):
            box(x - .055, x + .055, y - .04, y + .04, .05, .155, "FRAME", .010, on)
        rod((x, 1.18, .13), (x - (.24 if x > .5 else -.24), 1.18, .16), .017, "STEEL", 8, on)
        box(x - (.27 if x > .5 else -.19), x + (-.19 if x > .5 else .27), 1.13, 1.23, .08, .18, "FRAME", .010, on)
    for y in (.52, 1.18, 1.84, 2.48):
        box(-.045, .10, y - .085, y + .085, -.005, .085, "FRAME", .012, on)
        bolt((.055, y - .04, .085), (0, 0, 1), .016, on)
        bolt((.055, y + .04, .085), (0, 0, 1), .016, on)
    if side < 0:
        words("13", .42, .615, 1.42, .0885, face)
    else:
        words("PC-08", .13, .575, 1.72, .0885, face)
        words("MAX 24 000 KG", .055, .575, 1.60, .0885, face)


def container(name, is_open):
    for x in (-1, 1):
        for z in (-1, 1):
            out = [(x * a, z * b) for a, b in ((L, W - .09), (L - .09, W), (L - .24, W), (L - .24, W - .20), (L, W - .20))]
            hull([g(a, y, b) for a, b in out for y in (.02, H - .02)], "FRAME", .012)
            for y in (0, H - .20):                                        # the corner blocks it's lifted by
                hull([g(x * a, b, z * c) for b in (y, y + .20) for a, c in ((L + .012, W - .07), (L - .06, W + .012), (L - .30, W + .012), (L - .30, W - .24), (L + .012, W - .24))], "STEEL", .014)
                box(*sorted((x * (L - .23), x * (L - .11))), y + .055, y + .145, *sorted((z * W, z * (W + .016))), "TRIM", 0)
                box(*sorted((x * L, x * (L + .016))), y + .055, y + .145, *sorted((z * (W - .19), z * (W - .12))), "TRIM", 0)
            for y, k in ((.30, 1), (H - .24, -1)):                        # gussets, where the posts meet the rails
                hull([g(x * a, y + b * k, z * c) for a, b in ((L - .22, 0), (L - .60, 0), (L - .22, .38)) for c in (W - .12, W - .03)], "FRAME", .010)
                bolt((x * (L - .31), y + .09 * k, z * (W - .03)), (0, 0, z), .020)
    for z in (-1, 1):
        on = as_is if z > 0 else turned(math.pi)
        box(-2.78, 2.78, .05, .31, W - .20, W - .02, "FRAME", .016, on)
        box(-2.78, 2.78, H - .25, H - .03, W - .20, W - .02, "FRAME", .016, on)
        for x in (-.95, .95):                                             # for a forklift
            panel(x - .24, x + .24, .075, .275, W - .03, W + .004, "STEEL", .03, .006, on, .004)
            box(x - .19, x + .19, .105, .245, W - .02, W + .007, "VOID", 0, on)
        dented = is_open and z < 0
        corrugated(-2.78, 2.78, .29, H - .23, .065, W - .06, 14 if dented else 1, on, dent if dented else None)
        if is_open:
            corrugated(-2.78, 2.78, .24, H - .20, .055, -(W - .21), 14 if dented else 1, turned(math.pi) if z > 0 else as_is, (lambda x, y: -dent(-x, y)) if dented else None, "LINING")
        if not dented:                                                    # one calm plate, to read from far off
            panel(-1.12, 1.12, .62, 2.34, W - .13, W - .012, "CREAM", .20, .016, on)
            for x in (-1, 1):
                for y, k in ((.62, 1), (2.34, -1)):
                    bolt((x * .98, y + .30 * k, W - .012), (0, 0, 1), .020, on)
                    bolt((x * .82, y + .13 * k, W - .012), (0, 0, 1), .020, on)
            words("13", .74, -.42, 1.20, W - .0085, on)
            words("PC-08", .20, .52, 1.72, W - .0085, on)
            words("FREIGHT", .115, .52, 1.52, W - .0085, on)
            box(.08, .96, 1.36, 1.41, W - .02, W - .0085, "LINE", 0, on)
            words("BAY 13  YARD", .065, .52, 1.22, W - .0085, on)
        else:
            panel(-2.52, -1.98, 1.86, 2.40, W - .11, W - .03, "CREAM", .10, .012, on)
            words("13", .26, -2.25, 2.02, W - .0265, on)
    end = turned(-math.pi / 2)                                            # its closed end, at -x
    box(-1.2, 1.2, .05, .31, L - .20, L - .02, "FRAME", .016, end)
    box(-1.2, 1.2, H - .25, H - .03, L - .20, L - .02, "FRAME", .016, end)
    corrugated(-1.18, 1.18, .29, H - .23, .065, L - .06, 1, end)
    if is_open:
        corrugated(-1.24, 1.24, .24, H - .20, .055, -(L - .21), 1, turned(math.pi / 2), None, "LINING")
    box(-1.18, 1.18, 1.36, 1.54, L - .14, L - .025, "FRAME", .014, end)
    panel(-.42, .42, 1.76, 2.36, L - .13, L - .02, "FRAME", .08, .012, end)
    for i in range(5):
        hull([g(*end(x, 1.86 + i * .095 + b, z)) for x in (-.32, .32) for b, z in ((0, L - .03), (.055, L - .03), (0, L + .012))], "STEEL", .004)
    # The doors' end: a frame round them.
    box(L - .20, L - .02, .05, .29, -1.2, 1.2, "FRAME", .016)
    box(L - .20, L - .02, H - .22, H - .03, -1.2, 1.2, "FRAME", .016)
    for side in (-1, 1):
        door(side, 0 if not is_open else 112 if side > 0 else 97, 0 if side > 0 or not is_open else 4.5)
    # The roof: three flat panels, so it's easy to drive on, between gunmetal straps.
    for i in (-1, 0, 1):
        x = i * 1.86
        corrugated(-1.22, 1.22, x - .86, x + .86, .028, H - .035, 1, lambda a, b, c: (b, c, -a), None, "HULL", .03, .49)
    for x in (-.93, .93):
        box(x - .10, x + .10, H - .10, H - .018, -1.24, 1.24, "FRAME", .012)
        for z in (-1.1, 1.1):
            bolt((x, H - .018, z), (0, 1, 0), .020)
    if is_open:
        box(-2.86, 2.90, .16, .27, -1.27, 1.27, "DECK", .010)
        slope = lambda x: .268 - .243 * (x - 2.92) / 1.16                 # a ramp up to it
        hull([g(x, y, z) for z in (-1.02, 1.02) for x, y in ((2.92, .268), (4.08, .025), (4.08, 0), (2.92, .16))], "STEEL", .008)
        for z in (-1, 1):
            hull([g(x, y, z * w) for w in (1.0, 1.09) for x, y in ((2.92, .30), (4.10, .052), (4.10, 0), (2.92, .10))], "HAZARD", .008)
        for i in range(6):
            x = 3.06 + i * .18
            hull([g(a, slope(a) + up, z) for z in (-.94, .94) for a, up in ((x - .022, -.01), (x - .014, .012), (x + .014, .012), (x + .022, -.01))], "FRAME", .003)
        for i in range(1, 7):                                             # its floor's in planks, held by the walls
            box(-2.84 + i * .82, -2.82 + i * .82, .262, .274, -1.24, 1.24, "TRIM", 0)
        box(-2.86, 2.86, H - .12, H - .09, -1.27, 1.27, "LINING", 0)
        for x in (-1.86, 0, 1.86):
            box(x - .05, x + .05, H - .19, H - .10, -1.25, 1.25, "FRAME", .008)
    else:
        box(-2.8, 2.8, .10, .14, -1.25, 1.25, "VOID", 0)
        box(-2.86, 2.86, H - .13, H - .10, -1.27, 1.27, "VOID", 0)


# ================================================================ the fuel tank
def tank():
    R, Y = 1.14, 1.82
    round_ = lambda a, x, y: g(a, Y + y, x)
    lathe([(-2.86, 0), (-2.85, .28), (-2.78, .60), (-2.62, .88), (-2.42, 1.05), (-2.20, 1.125), (-2.08, R), (-.02, R), (0, R + .012), (.02, R), (2.08, R), (2.20, 1.125), (2.42, 1.05), (2.62, .88), (2.78, .60), (2.85, .28), (2.86, 0)], 44, "HULL", place=round_)
    for x in (-2.10, 2.10):                                               # its ends are welded on
        lathe([(x - .035, R - .02), (x - .02, R + .018), (x + .02, R + .018), (x + .035, R - .02)], 44, "STEEL", True, place=round_)
    for x in (-1.42, 1.42):
        lathe([(x - .19, R - .02), (x - .19, R + .045), (x - .15, R + .075), (x + .15, R + .075), (x + .19, R + .045), (x + .19, R - .02)], 44, "FRAME", True, .006, place=round_)
        box(x - .16, x + .16, .24, .62, -1.02, 1.02, "FRAME", .02)
        for z in (-1, 1):
            hull([g(x + a, y, z * b) for a in (-.26, .26) for y, b in ((.25, .62), (.25, 1.24), (.72, 1.33), (1.34, 1.30), (1.56, 1.20), (1.50, 1.08), (.70, .60))], "HULL", .022)
            hull([g(x + a, y, z * b) for a in (-.17, .17) for y, b in ((.42, 1.25), (.74, 1.32), (1.22, 1.30), (1.22, 1.345), (.74, 1.365), (.42, 1.305))], "FRAME", .010)
            for y, b in ((.80, 1.363), (1.14, 1.350)):
                for a in (-.09, .09):
                    bolt((x + a, y, z * b), (0, 0, z), .024)
            box(x - .10, x + .10, 1.58, 1.80, *sorted((z * 1.17, z * 1.30)), "STEEL", .016)   # the strap's buckle
            rod((x, 1.40, z * 1.26), (x, 1.98, z * 1.24), .026)
    for z in (-1, 1):                                                     # skids, turned up at the ends
        hull([g(x, y, z * w) for w in (.74, 1.12) for x, y in ((-2.72, 0), (2.72, 0), (3.02, .17), (3.02, .30), (-3.02, .30), (-3.02, .17))], "FRAME", .02)
        for x in (-1, 1):
            hull([g(x * a, y, z * w) for w in (.75, 1.11) for a, y in ((3.0, .18), (3.0, .29), (3.028, .19), (3.028, .29))], "HAZARD", 0)
        box(-.55, .55, .04, .26, *sorted((z * 1.11, z * 1.135)), "STEEL", .008)
        box(-.46, .46, .075, .225, *sorted((z * 1.12, z * 1.139)), "VOID", 0)
    for x in (-2.55, 2.55):
        box(x - .11, x + .11, .05, .27, -.80, .80, "FRAME", .016)
    for z in (1, -1):                                                     # the plate it's named on
        on = as_is if z > 0 else turned(math.pi)
        panel(-.86, .86, 1.40, 2.20, 1.02, 1.205, "CREAM", .14, .014, on, .05)
        for x in (-.70, .70):
            for y in (1.56, 2.04):
                bolt((x, y, 1.205), (0, 0, 1), .018, on)
        words("FUEL", .27, -.10, 1.80, 1.2085, on)
        words("PC-08 / 13", .115, -.10, 1.60, 1.2085, on)
        hull([g(*on(.50 + a, 1.82 + b, c)) for c in (1.19, 1.2085) for a, b in ((-.14, 0), (.14, 0), (0, .25))], "LINE", 0)
        words("!", .13, .50, 1.845, 1.2115, on)
    # On top: somewhere to stand, and the way in.
    panel(-.98, .98, -.46, .46, 0, .075, "HULL", .14, .014, lambda x, y, z: (x, Y + R - .055 + z, -y))
    for x in (-.80, .80):
        for z in (-.30, .30):
            bolt((x, Y + R + .02, z), (0, 1, 0), .020)
    kit.post(0, 0, [(2.94, .0), (2.94, .40), (3.10, .40), (3.115, .47), (3.17, .47), (3.18, .455), (3.18, 0)], 28, "FRAME", .006)
    kit.post(0, 0, [(3.16, 0), (3.16, .385), (3.235, .385), (3.275, .30), (3.29, 0)], 28, "HULL", .006)
    for i in range(10):
        a = i * math.tau / 10 + .1
        bolt((.425 * math.cos(a), 3.175, .425 * math.sin(a)), (0, 1, 0), .020)
    tube([g(-.17, 3.25, 0), g(-.17, 3.37, 0), g(.17, 3.37, 0), g(.17, 3.25, 0)], .022, 8, "STEEL")
    kit.post(0, -.72, [(2.95, 0), (2.95, .11), (3.02, .11), (3.02, .06), (3.20, .06), (3.20, .12), (3.27, .10), (3.29, 0)], 16, "STEEL")
    # A ladder up one side and over.
    for x in (1.76, 2.06):
        tube([g(x, *p) for p in ladder()], .024, 8, "STEEL")
    for y, z in ((.55, 1.225), (.88, 1.25), (1.21, 1.27), (1.54, 1.285), (1.87, 1.285), (2.20, 1.215), (2.50, 1.06), (2.76, .84)):
        rod((1.76, y, z), (2.06, y, z), .018, "STEEL", 8)
    for y, z in ((1.0, .80), (2.45, .94)):
        for x in (1.76, 2.06):
            rod((x, y, z), (x, y + (.03 if y > 2 else 0), 1.26 if y < 2 else 1.10), .016, "STEEL", 6)
    # The pump: a small armoured cabinet at one end, with how full it is.
    hull([g(x, y, z) for z in (-.56, .56) for x, y in ((-2.40, .28), (-3.02, .30), (-3.10, .42), (-3.10, 1.12), (-2.98, 1.28), (-2.40, 1.36))], "HULL", .024)
    out = turned(-math.pi / 2)
    panel(-.45, .45, .46, 1.12, 3.09, 3.125, "FRAME", .07, .010, out, .012)
    box(-.36, -.02, .90, 1.00, 3.11, 3.129, "TRIM", 0, out)
    for i in range(5):
        box(-.345 + i * .064, -.297 + i * .064, .918, .982, 3.11, 3.133, "GLOW" if i < 3 else "TRIM", 0, out)
    box(-.36, -.02, .54, .82, 3.11, 3.137, "HULL", .008, out)
    words("E       F", .05, -.19, 1.025, 3.1275, out, "CREAM")
    lathe([(0, 0), (0, .13), (.05, .13), (.06, .09), (.12, .06), (.12, 0)], 18, "STEEL", place=lambda a, x, y: g(-3.12 - a, .77 + y, .22 + x))
    ring = [g(-3.25, .77 + .155 * math.cos(i * math.tau / 20), .22 + .155 * math.sin(i * math.tau / 20)) for i in range(21)]
    tube(ring, .020, 8, "LINE")
    for i in range(3):
        a = i * math.tau / 3
        rod((-3.24, .77, .22), (-3.25, .77 + .155 * math.cos(a), .22 + .155 * math.sin(a)), .014, "LINE", 6)
    tube([g(*p) for p in curve([(-2.70, 1.20, .36), (-2.94, 1.44, .36), (-2.96, 1.72, .30), (-2.72, 1.92, .22)], 5)], .075, 14, "STEEL")
    # And at the other, the pipe it's filled by.
    tube([g(*p) for p in curve([(2.55, 2.42, 0), (2.98, 2.36, 0), (3.10, 2.02, 0), (3.10, 1.2, 0), (3.10, .80, 0)], 6)], .085, 16, "STEEL")
    for y in (.72, .86):
        kit.post(0, 3.10, [(y, 0), (y, .16), (y + .055, .16), (y + .055, 0)], 18, "FRAME", .006)
    for i in range(6):
        a = i * math.tau / 6
        bolt((3.10 + .125 * math.cos(a), .915, .125 * math.sin(a)), (0, 1, 0), .016)
    kit.post(0, 3.10, [(.58, 0), (.58, .10), (.72, .10), (.72, 0)], 18, "LINE", .008)
    box(2.70, 3.14, 1.36, 1.48, -.11, .11, "FRAME", .012)


def ladder():
    return [(p[1], p[2]) for p in curve([(0, .30, 1.20), (0, 1.0, 1.255), (0, 1.80, 1.29), (0, 2.42, 1.11), (0, 2.86, .72), (0, 3.00, .42), (0, 2.90, .30)], 4)]


# ================================================================ oil drums
def drum(at_x, beaten):
    r, first = .305, len(kit.pieces)
    here = {"n": 26, "smooth": True}
    kit.post(0, at_x, [(0, .0), (0, .315), (.028, .322), (.040, .306), (.30, r), (.315, .326), (.345, .326), (.36, r), (.361, 0)], mat="HULL", **here)
    kit.post(0, at_x, [(.36, 0), (.36, r), (.60, r), (.60, 0)], mat="CREAM", **here)
    kit.post(0, at_x, [(.599, 0), (.60, r), (.615, .326), (.645, .326), (.66, r), (.905, .306), (.917, .322), (.945, .322), (.950, .308), (.925, .296), (.922, 0)], mat="HULL", **here)
    for z, q in ((.17, .055), (-.19, .034)):
        kit.post(z, at_x, [(.92, 0), (.92, q), (.940, q), (.946, q * .8), (.946, 0)], 6 if q > .05 else 10, "STEEL", smooth=False)
    bend = lambda x, y: (at_x + (r + .003) * math.sin((x - at_x) / r), y, (r + .003) * math.cos((x - at_x) / r))
    words("PC-08", .075, at_x, .475, 0, bend=bend)
    words("OIL 13", .05, at_x, .40, 0, bend=bend)
    if beaten:
        for o in kit.pieces[first:]:
            for v in o.data.vertices:                                     # stove in on one side, and its rim bent
                x, y, up = v.co.x - at_x, v.co.y, v.co.z
                a = math.atan2(-y, x)
                away = math.hypot(x, y) / r
                d = .115 * math.exp(-((a + 2.2) / .42) ** 2 - ((up - .52) / .17) ** 2) + .07 * math.exp(-((a + .9) / .35) ** 2 - ((up - .86) / .13) ** 2)
                v.co.x -= math.cos(a) * d * min(1, away) + .0
                v.co.y += math.sin(a) * d * min(1, away)


def pallet(at_x):
    on = lambda x, y, z: (x + at_x, y, z)
    for z in (-.62, 0, .62):
        box(-.76, .76, 0, .115, z - .075, z + .075, "FRAME", .012, on)
    for i in range(6):
        x = -.655 + i * .262
        box(x - .108, x + .108, .11, .155, -.76, .76, "HAZARD" if i in (0, 5) else "DECK", .008, on)
        for z in (-.62, .62):
            bolt((x, .155, z), (0, 1, 0), .016, on)


# ================================================================ and unwrapped
FINER = {"LINING": .6, "DECK": .6, "FRAME": .8, "INK": .8, "TRIM": .5}   # how sharp some are painted, next to the rest


def done(name):
    kit.finish(name, (0, 0, 0))
    o = bpy.data.objects[name]
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    o.data.uv_layers.new(name="UVMap") if not o.data.uv_layers else None
    o.data.uv_layers[0].uv.foreach_set("vector", np.zeros(len(o.data.loops) * 2, dtype=np.float32))
    skin = [m.name not in ("VOID", "GLOW") for m in o.data.materials]
    o.data.polygons.foreach_set("select", [skin[p.material_index] for p in o.data.polygons])
    bpy.context.scene.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=.0008, area_weight=.2)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = o.data.uv_layers[0].uv
    for p in o.data.polygons:
        k = FINER.get(o.data.materials[p.material_index].name, 1.0) * (.35 if p.normal.z < -.9 else 1)
        for i in p.loop_indices if k != 1.0 else ():
            layer[i].vector *= k
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=.0015, margin_method="FRACTION")
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(o.data.loops) * 2, dtype=np.float32)
    o.data.uv_layers[0].uv.foreach_get("vector", uv)
    uv, flat, real = uv.reshape(-1, 2), 0.0, 0.0
    for p in o.data.polygons:
        if o.data.materials[p.material_index].name == "HULL" and p.normal.z > -.9:
            q = uv[list(p.loop_indices)]
            flat += abs(sum(q[i][0] * q[i - 1][1] - q[i - 1][0] * q[i][1] for i in range(len(q)))) / 2
            real += p.area
    print("   UV %s: paint at %.1f mm per pixel, at 2048" % (name, 1000 * math.sqrt(real / flat) / 2048), flush=True)


container("Container", False)
done("Container")
container("ContainerOpen", True)
done("ContainerOpen")
tank()
done("Tank")
drum(-2, False)                                                           # painted together: tools/export_props.py takes them apart
drum(0, True)
pallet(2)
done("Drums")
kit.save("props.blend")
