"""Models the Bay 13 hangar's kit -> art/hangar.blend. One copy of each piece: tools/place_hangar.py builds the room from them.

    blender -b --python tools/make_hangar.py          (REPLACES art/hangar.blend)
    blender -b --python tools/make_hangar.py -- DoorBay          (replaces only that piece in it)

Every piece is made the same way up: x along the wall, h up from the floor, d out of the wall into the room. The ceiling is made
like that too and turned over afterwards. Then run tools/bake_hangar.py and tools/place_hangar.py.
"""
import math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit as kit
from part_kit import *

DOOR, PANEL, HIGH, HALF = 7.2, 11.1, 14.2, 10.6                           # bay widths, room height, half its width
LEDGE = 7.3
for name, color in {"CREAM": (.62, .60, .55), "BLUE": (.42, .47, .50), "OLIVE": (.25, .27, .19), "DOOR": (.28, .285, .29), "LEAF": (.10, .105, .09), "INK": (.09, .09, .09), "VOID": (.012, .013, .015),
                    "LAMP": (.45, .9, 1), "WARM": (1, .55, .2)}.items():
    m = kit.mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)
rng = random.Random(13)


def block(x0, x1, h0, h1, d0, d1, mat="CREAM", bevel=.012, corner=0.0, front=0.0):
    """A slab on the wall, its corners cut off by `corner`, and its front smaller all round by `front`."""
    def ring(d, i):
        a, b, c, e, k = x0 + i, x1 - i, h0 + i, h1 - i, corner
        flat = [(a, c), (b, c), (b, e), (a, e)] if not k else [(a + k, c), (b - k, c), (b, c + k), (b, e - k), (b - k, e), (a + k, e), (a, e - k), (a, c + k)]
        return [(d, x, h) for x, h in flat]
    hull(ring(d0, 0) + ring(d1, front), mat, bevel)


def bolts(x0, x1, h0, h1, d, inset=.11, r=.026):
    for x in (x0 + inset, x1 - inset):
        for h in (h0 + inset, h1 - inset):
            stud((d, x, h), (1, 0, 0), r, .014)


def panel(x0, x1, h0, h1, d, mat="CREAM", bolted=True, d0=0.0, corner=0.0):
    g = .014                                                              # half the gap between panels
    block(x0 + g, x1 - g, h0 + g, h1 - g, d0, d, mat, .014, corner)
    if bolted:
        bolts(x0, x1, h0, h1, d, .11 + corner * .4)


def row(xs, h0, h1, d, mat="CREAM", bolted=True, step=0.0):
    for i, (a, b) in enumerate(zip(xs, xs[1:])):
        panel(a, b, h0, h1, d + (step if i % 2 else 0), mat, bolted)


def band(x0, x1, profile, mat="CREAM", bevel=.014):
    """A length of one cross-section: (h, d) points, which must bulge outwards."""
    g = .012
    hull([(d, x, h) for x in (x0 + g, x1 - g) for h, d in list(profile) + [(profile[0][0], 0), (profile[-1][0], 0)]], mat, bevel)


def beam(x0, x1, h0, h1, d, mat="FRAME"):
    """A rolled steel girder: two flanges and the web between them."""
    t = min(.07, (h1 - h0) * .22)
    block(x0, x1, h0, h0 + t, 0, d, mat, .008)
    block(x0, x1, h1 - t, h1, 0, d, mat, .008)
    block(x0, x1, h0 + t * .5, h1 - t * .5, 0, d - .09, mat, 0)


def grille(x0, x1, h0, h1, d, bars, rim="FRAME", mat="STEEL"):
    """A framed vent with slanted slats."""
    ring([(x0, h0), (x1, h0), (x1, h1), (x0, h1)], .05, d - .05, d + .03, rim)
    block(x0 + .04, x1 - .04, h0 + .04, h1 - .04, d - .04, d + .002, "VOID", 0)
    step = (h1 - h0 - .10) / bars
    for i in range(bars):
        a = h0 + .05 + step * i
        hull([(dd, x, h) for x in (x0 + .045, x1 - .045) for dd, h in ((d, a + step * .55), (d, a + step * .9), (d + .026, a + step * .15), (d + .026, a + step * .42))], mat, 0)


def ring(outline, wide, d0, d1, mat, inner=0.0, bevel=.010):
    """A frame round an outline (anticlockwise (x, h) points). `inner`: how much lower its inside edge is."""
    n = len(outline)
    def inset(i, w):
        (ax, ah), (bx, bh), (cx, ch) = outline[i - 1], outline[i], outline[(i + 1) % n]
        u, v = Vector((bx - ax, bh - ah)).normalized(), Vector((cx - bx, ch - bh)).normalized()
        nu, nv = Vector((-u.y, u.x)), Vector((-v.y, v.x))
        m = (nu + nv) / (1 + nu.dot(nv))
        return bx + m.x * w, bh + m.y * w
    for i in range(n):
        j = (i + 1) % n
        out, in_ = (outline[i], outline[j]), (inset(i, wide), inset(j, wide))
        hull([(d, x, h) for x, h in out for d in (d0, d1)] + [(d, x, h) for x, h in in_ for d in (d0, d1 - inner)], mat, bevel)


def octagon(x0, x1, h0, h1, c, low=None):
    e = c if low is None else low
    return [(x0 + e, h0), (x1 - e, h0), (x1, h0 + e), (x1, h1 - c), (x1 - c, h1), (x0 + c, h1), (x0, h1 - c), (x0, h0 + e)]


def loft(sections, mat="CREAM", bevel=.022, corner=.12):
    """An upright column. Sections: (h, how far it sticks out, half its width). Open at the back."""
    bm = bmesh.new()
    rings = []
    for h, d, w in sections:
        rings.append([bm.verts.new(at(p)) for p in ((0, -w, h), (d - corner, -w, h), (d, -w + corner, h), (d, w - corner, h), (d - corner, w, h), (0, w, h))])
    for a, b in zip(rings, rings[1:]):
        for i in range(5):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    soften(mesh(bm, mat, bevel, 10), 4)                                   # flat faces: the baked edges round them off


def writing(text, x, h, d, size, mat="INK", middle=False, slope=0.0):
    """Painted lettering, its bottom left corner at x, h. `slope`: how far it leans back, in radians."""
    c = bpy.data.curves.new("text", "FONT")
    c.body, c.size, c.resolution_u = text, size, 3
    c.font = bpy.data.fonts.load(os.path.join(os.environ["WINDIR"], "Fonts", "ARIALNB.TTF" if os.path.exists(os.path.join(os.environ["WINDIR"], "Fonts", "ARIALNB.TTF")) else "arialbd.ttf"), check_existing=True)
    c.align_x = "CENTER" if middle else "LEFT"
    c.space_line = .85
    o = bpy.data.objects.new("text", c)
    bpy.context.collection.objects.link(o)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(o)
    for v in me.vertices:
        a, b = v.co.x, v.co.y
        v.co = at((d + .003 - b * math.sin(slope), x + a, h + b * math.cos(slope)))
    me.materials.clear()
    me.materials.append(kit.mats[mat])
    o = bpy.data.objects.new(mat, me)
    bpy.context.collection.objects.link(o)
    kit.pieces.append(o)


def handle(x, h, d, w=.85, t=.36):
    """The raised box plates dotted about the panels."""
    block(x - w / 2, x + w / 2, h - t / 2, h + t / 2, d - .02, d + .055, "CREAM", .010, .05, .03)
    block(x - w * .36, x + w * .36, h - t * .30, h - t * .12, d, d + .060, "TRIM", 0)


def swag(x0, x1, h, d, drop, r=.022, mat="RUBBER", n=7):
    path = [(d + .10 * math.sin(math.pi * i / n), x0 + (x1 - x0) * i / n, h - drop * math.sin(math.pi * i / n) ** .8) for i in range(n + 1)]
    tube(curve(path, 2), r, 6, mat)


def done(name, backs=True):
    """Joins the piece and drops whatever faces the wall, which nobody sees."""
    finish(name, (0, 0, 0))
    o = bpy.data.objects[name]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    if backs:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.y > .99], context="FACES")
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)                                          # and whatever is buried inside something else
    out = Vector((.013, -1, .017)).normalized()
    def buried(p):
        hit = tree.ray_cast(p, out)
        return hit[0] is not None and hit[1].dot(out) > 0
    inside = []
    for f in bm.faces:
        c, vs = f.calc_center_median(), [v.co for v in f.verts]
        spots = [c] + [c.lerp(v, t) for v in vs for t in (.5, .97)]
        if all(buried(p + f.normal * .002) for p in spots):               # looks hidden: make sure, with spots all over it
            n = min(int(f.calc_area() * 150) + 4, 2500)
            spots = [c + (a - c) * u + (b - a) * u * w for a, b in zip(vs, vs[1:] + vs[:1]) for _ in range(n) for u, w in [(rng.random() ** .5, rng.random())]]
        if all(buried(p + f.normal * .002) for p in spots):
            inside.append(f)
    bmesh.ops.delete(bm, geom=inside, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    print("   kept", sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles", round(sum(p.area for p in o.data.polygons if o.data.materials[p.material_index].name not in ("VOID", "LAMP", "WARM"))), "m2")


def ledge(w):
    """The dark shelf between the two floors, with lamps' cable tray under it."""
    a = w / 2
    band(-a, a, [(LEDGE, .55), (LEDGE + .10, .92), (LEDGE + .30, .92), (LEDGE + .36, .86)], "FRAME", .012)
    block(-a, a, LEDGE + .13, LEDGE + .25, .8, .945, "STEEL", .006)
    block(-a, a, LEDGE - .20, LEDGE + .01, 0, .42, "TRIM", .01)
    n = round(w / 1.4)
    for i in range(n):
        x = -a + w * (i + .5) / n
        hull([(0, x + s, LEDGE) for s in (-.05, .05)] + [(.75, x + s, LEDGE + .03) for s in (-.05, .05)] + [(0, x + s, LEDGE - .45) for s in (-.05, .05)], "FRAME", .006)


def top(w):
    a = w / 2
    beam(-a, a, 11.30, 11.78, .50)
    for x in ([-a + 1.6, a - 1.6] if w > 8 else [-a + 1.5]):
        block(x - .22, x + .22, 11.46, 11.62, .3, .435, "TRIM", .006)
        for i in range(3):
            block(x - .17 + i * .12, x - .08 + i * .12, 11.505, 11.575, .3, .441, "WARM", 0)
    band(-a, a, [(13.45, .30), (13.75, .62), (HIGH, .62)], "FRAME", .014)
    block(-a, a, 0, HIGH, -.02, .05, "VOID", 0)


# ---------------------------------------------------------------- the wide bay
a = PANEL / 2
for h, r in ((.10, .05), (.23, .04)):                                     # pipes in the dark gap at the bottom
    rod((.28, -a, h), (.28, a, h), r, 8, "STEEL")
for x in (-3.4, -1.1, 1.1, 3.4):
    block(x - .06, x + .06, 0, .36, 0, .36, "FRAME", .008)
for x0, x1 in ((-a, 0), (0, a)):                                          # the heavy skirting
    band(x0, x1, [(.36, .58), (.48, .66), (1.45, .66), (1.80, .36)])
    s = 1 if x0 == 0 else -1
    for x in (1.15, 3.55):
        block(x * s - .58, x * s + .58, .68, 1.22, .6, .70, "CREAM", .012, .05, .025)
        bolts(x * s - .58, x * s + .58, .68, 1.22, .70, .08, .018)
row([-a, -3.5, -1.75, 0, 1.75, 3.5, a], 1.82, 3.35, .30)
handle(-2.6, 2.45, .30, 1.3, .62)
handle(2.6, 2.45, .30, 1.3, .62)
tray = [(-a, 3.40), (a, 3.40), (a, 4.22), (-a, 4.22)]
block(-a, a, 3.38, 3.52, 0, .34, "CREAM", .012)
for k, h in enumerate((3.62, 3.75, 3.88)):                                # three pipes that step up and over at both ends
    up = .26
    rod_path = [(.16, -a, h), (.16, -4.35 + k * .05, h), (.16, -4.05 + k * .05, h + up), (.16, 4.05 - k * .05, h + up), (.16, 4.35 - k * .05, h), (.16, a, h)]
    tube(rod_path, .042, 8, "STEEL" if k != 1 else "FRAME")
for x in (-3, -1, 1, 3):
    block(x - .04, x + .04, 3.80, 4.24, 0, .23, "FRAME", .006)
block(2.5, 2.95, 3.82, 4.16, .1, .27, "FRAME", .01, .03)
beam(-a, a, 4.24, 4.62, .46)
row([-a, 0, a], 4.64, 5.82, .26)
writing("BAY 13", 2.35, 4.98, .26, .62)
beam(-a, a, 5.84, 6.20, .46)
row([-a, -2.6, 2.6, a], 6.22, 7.20, .12)
swag(-4.6, -.8, 7.05, .35, .55)
swag(-4.2, 1.6, 7.08, .38, .34, .016)
swag(.4, 4.4, 7.05, .33, .48, .026)
swag(1.8, 4.6, 7.05, .40, .26, .014)
ledge(PANEL)
for x0, x1 in ((-a, 0), (0, a)):                                          # upstairs
    band(x0, x1, [(7.7, .46), (8.78, .46), (9.02, .26)])
for x in (-3.0, 3.0):
    grille(x - .62, x + .62, 7.98, 8.56, .46, 5)
block(-.9, .9, 8.0, 8.55, .4, .49, "CREAM", .012, .05, .025)
bolts(-.9, .9, 8.0, 8.55, .49, .08, .018)
row([-a, -3.7, -1.85, 0, 1.85, 3.7, a], 9.04, 11.28, .20)
for x in (-1.9, 1.9):
    block(x - .55, x + .55, 9.65, 10.0, .18, .27, "FRAME", .012, .06, .03)
    block(x - .30, x + .30, 9.74, 9.90, .2, .29, "STEEL", .008)
row([-a, -2.8, 2.8, a], 11.80, 13.43, .22)
top(PANEL)
done("PanelBay")

# ---------------------------------------------------------------- the bay with a door
a = DOOR / 2
W, H = 1.72, 4.45                                                         # half the door frame's width, and its height
first = len(kit.pieces)
ring(octagon(-W, W, .02, H, .62, .42), .34, 0, .62, "DOOR", .10, .02)
CHANNELS = [(x0, x1, h0, h1) for s in (-1, 1) for x0, x1 in [sorted((s * (W - .215), s * (W - .125)))] for h0, h1 in ((.62, 2.02), (2.20, 3.68))] + \
           [(-.95, .95, H - .215, H - .125), (-1.15, 1.15, .145, .235)]
for o in kit.pieces[first:]:                                              # slots down the middle of the frame
    if o.name.split(".")[0] == "DOOR":
        cut(o, lambda: [block(x0, x1, h0, h1, .50, .70, "TRIM", 0, .03) for x0, x1, h0, h1 in CHANNELS])
for x0, x1, h0, h1 in CHANNELS:
    block(x0 - .01, x1 + .01, h0 - .01, h1 + .01, .46, .515, "TRIM", 0)
    if x1 - x0 < h1 - h0:
        block(x0 + .03, x1 - .03, h0 + .08, h1 - .08, .48, .545, "DOOR", .008)
for s in (-1, 1):                                                         # joint plates half way up it
    block(*sorted((s * (W - .30), s * (W - .04))), 2.05, 2.17, .5, .632, "DOOR", .010, .02)
    for h in (2.11, .53, 3.77):
        stud((.632 if h == 2.11 else .588, s * (W - .17), h), (1, 0, 0), .022, .012)
ring(octagon(-W + .30, W - .30, .30, H - .30, .52, .30), .10, 0, .44, "DOOR", .05)
ring(octagon(-W + .38, W - .38, .36, H - .36, .50, .28), .07, 0, .33, "TRIM", .02)

# Each leaf is a steel lattice over olive panels. Points are (from the seam outwards, up); the lower half mirrors the upper.
MID = 2.225
PANE = [(.22, 2.67), (.43, 2.46), (1.02, 2.46), (1.02, 3.13), (.56, 3.70), (.22, 3.70)]
GAP = [(.70, 3.78), (1.14, 3.25), (1.14, 3.70), (1.06, 3.78)]
HAND = [(.11, 2.03), (.20, 2.03), (.30, 2.13), (.30, 2.32), (.20, 2.42), (.11, 2.42)]
mirrored = lambda ps: [(x, 2 * MID - h) for x, h in ps]
for s in (-1, 1):
    def slab(points, d0, d1, mat, bevel=0.0, front=0.0):
        cx, ch = (sum(p[i] for p in points) / len(points) for i in (0, 1))
        hull([(d0, s * x, h) for x, h in points] + [(d1, s * (x + (front if x < cx else -front)), h + (front if h < ch else -front)) for x, h in points], mat, bevel)
    def rim(points, wide, d0, d1, mat):
        ps = [(s * x, h) for x, h in points]
        if sum(ps[i - 1][0] * ps[i][1] - ps[i][0] * ps[i - 1][1] for i in range(len(ps))) < 0:
            ps = ps[::-1]
        ring(ps, wide, d0, d1, mat, .012, .005)
    slab([(.012, .38), (1.36, .38), (1.36, H - .38), (.012, H - .38)], 0, .13, "LEAF", .012)
    slab([(.07, .60), (.19, .47), (1.10, .47), (1.24, .61), (1.24, 1.55), (1.17, 1.63), (1.17, 2 * MID - 1.63), (1.24, 2 * MID - 1.55), (1.24, 2 * MID - .61), (1.10, 2 * MID - .47), (.19, 2 * MID - .47), (.07, 2 * MID - .60)], .12, .235, "DOOR", .016)
    lattice = kit.pieces[-1]
    cut(lattice, lambda: [slab(ps, .05, .40, "TRIM") for ps in (PANE, mirrored(PANE), GAP, mirrored(GAP), HAND)])
    for ps in (PANE, mirrored(PANE)):
        slab([(x + (.03 if x > .6 else -.03), h + (.03 if h > sum(q[1] for q in ps) / 6 else -.03)) for x, h in ps], .10, .155, "OLIVE")
        rim(ps, .035, .12, .205, "STEEL")
    for ps in (GAP, mirrored(GAP)):
        rim(ps, .028, .12, .20, "DOOR")
    rim(HAND, .025, .12, .25, "STEEL")
    slab([(.15, 2.08), (.19, 2.08), (.19, 2.37), (.15, 2.37)], .12, .20, "STEEL", .006)                # the grip
    slab([(.36, 2.10), (1.02, 2.10), (1.02, 2.35), (.36, 2.35)], .2, .262, "DOOR", .010, .015)         # the cross bar
    slab([(1.04, 2.06), (1.37, 2.06), (1.37, 2.39), (1.04, 2.39)], .1, .31, "DOOR", .014, .010)        # and its hinge
    slab([(1.11, 2.195), (1.37, 2.195), (1.37, 2.255), (1.11, 2.255)], .2, .316, "TRIM")
    slab([(1.19, 2.10), (1.25, 2.10), (1.25, 2.35), (1.19, 2.35)], .2, .325, "STEEL", .006)
    for x, h in ((.145, .62), (1.16, .62), (.145, 2 * MID - .62), (1.16, 2 * MID - .62), (1.10, 1.82), (1.10, 2 * MID - 1.82)):
        stud((.235, s * x, h), (1, 0, 0), .017, .010)
    slab([(1.27, .9), (1.33, .9), (1.33, 1.9), (1.27, 1.9)], .1, .17, "FRAME", .008)
    slab([(1.27, 2.55), (1.33, 2.55), (1.33, 3.55), (1.27, 3.55)], .1, .17, "FRAME", .008)
    slab([(.012, .40), (.045, .40), (.045, H - .40), (.012, H - .40)], .1, .20, "RUBBER", .006)        # the seal
E1 = W + .02
for s in (-1, 1):                                                         # the wall either side
    def side(x0, x1): return min(x0 * s, x1 * s), max(x0 * s, x1 * s)
    x0, x1 = side(E1, a)
    panel(x0, x1, 2.0, 5.9, .22, bolted=False)
    b0, b1 = side(E1 + .04, 2.64)
    band(b0, b1, [(.04, .62), (1.55, .62), (1.95, .30)])
    grille(b0 + .13, b1 - .13, .35, 1.4, .62, 9)
    if s < 0:
        grille(b0 + .2, b1 - .2, 2.5, 3.1, .22, 5)
    else:
        c = (b0 + b1) / 2                                                 # a PIN pad, its middle at chest height
        block(c - .27, c + .27, 2.12, 3.06, .2, .27, "DOOR", .012, .05, .01)             # back plate
        for x in (c - .225, c + .225):
            for h in (2.18, 3.00):
                stud((.27, x, h), (1, 0, 0), .013, .008)
        block(c - .20, c + .20, 2.17, 3.01, .25, .37, "FRAME", .014, .04, .02)
        hull([(d, x, h) for x in (c - .205, c + .205) for d, h in ((.25, 3.02), (.25, 3.06), (.43, 2.985), (.43, 3.005), (.36, 2.985))], "DOOR", .006)   # a hood over the screen
        ring([(c - .165, 2.74), (c + .165, 2.74), (c + .165, 2.955), (c - .165, 2.955)], .016, .36, .385, "DOOR", .006, .003)
        block(c - .152, c + .152, 2.753, 2.942, .36, .373, "RUBBER", 0)
        writing("ENTER PIN", c - .125, 2.885, .373, .046, "LAMP")
        block(c - .125, c + .125, 2.872, 2.875, .37, .376, "LAMP", 0)
        for i in range(4):                                                # two numbers in, two to go
            x = c - .0975 + i * .065
            if i < 2:
                block(x - .012, x + .012, 2.803, 2.827, .37, .376, "LAMP", 0, .007)
            block(x - .022, x + .022, 2.778, 2.783, .37, .376, "LAMP" if i < 3 else "STEEL", 0)
        for i, key in enumerate("123456789C0E"):
            x, h = c - .105 + (i % 3) * .105, 2.665 - (i // 3) * .105
            block(x - .042, x + .042, h - .040, h + .040, .36, .394, "BLUE" if key.isdigit() else "STEEL", .006, .010, .006)
            writing(key, x, h - .024, .394, .068, middle=True)
        block(c - .13, c + .05, 2.215, 2.238, .36, .373, "TRIM", 0)          # a card slot and its light
        block(c + .10, c + .135, 2.212, 2.240, .36, .376, "WARM", 0)
        rod((.28, c, 3.04), (.28, c, 5.9), .03, 8, "RUBBER")
        for h in (3.7, 5.0):
            block(c - .07, c + .07, h - .03, h + .03, .2, .325, "FRAME", .006)
E2 = octagon(-W, W, 0, H, .62)
hull([(d, x, h) for d in (0, .22) for x, h in ((-W, H - .60), (-W, H + .05), (-W + .60, H + .05), (-W + .6, H))], "CREAM", .01)
hull([(d, x, h) for d in (0, .22) for x, h in ((W, H - .60), (W, H + .05), (W - .60, H + .05), (W - .6, H))], "CREAM", .01)
panel(-W, W, H + .03, 5.9, .22)
writing("ACCESS", 0, 4.93, .22, .42, middle=True)
beam(-a, a, 5.92, 6.26, .46)
row([-a, .9, a], 6.28, 7.20, .12)
swag(-2.7, .6, 7.05, .36, .62, .026)
swag(-2.4, 2.4, 7.08, .40, .38, .016)
swag(-.6, 2.6, 7.05, .33, .50)
ledge(DOOR)
ring([(-2.75, 7.75), (2.75, 7.75), (2.75, 11.2), (-2.75, 11.2)], .30, 0, .42, "CREAM", .14, .014)   # one big plain panel
block(-2.44, 2.44, 8.06, 10.9, 0, .10, "BLUE", .014)
for x in (-1.5, 1.5):
    block(x - .05, x + .05, 8.06, 10.9, 0, .17, "FRAME", .010)
    for h in (8.3, 9.48, 10.66):
        stud((.17, x, h), (1, 0, 0), .024, .014)
row([-a, 0, a], 11.80, 13.43, .22)
top(DOOR)
done("DoorBay")

# ---------------------------------------------------------------- the struts between the bays
# Like h4's pillars: a spine that kicks out at 45 degrees top and bottom, and shoulders that follow it round in a curve.
FOOT, KNEE, SHOULDER, BROW = (.32, 2.06), (1.23, 1.15), (5.90, 1.15), (6.50, 1.75)
W, N = .95, .50                                                           # half the width of the body, and of the spine


def spine(h):
    ps = [(0, FOOT[1]), FOOT, KNEE, SHOULDER, BROW, (9, BROW[1])]
    for (h0, d0), (h1, d1) in zip(ps, ps[1:]):
        if h <= h1:
            return d0 + (d1 - d0) * (h - h0) / (h1 - h0)


def curved(h):                                                            # the spine's line with its corners rounded off
    r = [(i / 10 - 1) * .50 for i in range(21)]
    return sum(spine(max(h + x, 0)) * (1 - abs(x) / .55) for x in r) / sum(1 - abs(x) / .55 for x in r)


levels = sorted({0, 7.25, FOOT[0], KNEE[0], SHOULDER[0], BROW[0]} | {round(.1 * i, 2) for i in range(1, 19)} | {round(5.3 + .1 * i, 2) for i in range(18)})
levels = [h for i, h in enumerate(levels) if i == 0 or h - levels[i - 1] > .035 or h in (FOOT[0], KNEE[0], SHOULDER[0], BROW[0])]
bm = bmesh.new()
rings = []
for h in levels:
    d, c = spine(h), curved(h)
    back, front = c - .60, min(c - .17, d - .05)
    rings.append([bm.verts.new(at(p)) for p in ((0, -W, h), (back, -W, h), (front, -N, h), (d, -N, h), (d, N, h), (front, N, h), (back, W, h), (0, W, h))])
for a, b in zip(rings, rings[1:]):
    for i in range(7):
        bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    bm.faces.new((a[7], a[0], b[0], b[7]))
bm.faces.new(rings[0][::-1])
bm.faces.new(rings[-1])
column = add(bm, "CREAM")


def shoulder(s, u0, u1, h0, h1, z0, z1, mat, bevel=0.0):
    """A block on one of the angled faces beside the spine: u from 0 at the back to 1 by the spine, z out of it."""
    back, front = Vector((1.15 - .60, W)), Vector((1.15 - .17, N))
    n = Vector((W - N, front.x - back.x)).normalized()
    hull([(q.x, q.y * s, h) for u in (u0, u1) for z in (z0, z1) for q in [back.lerp(front, u) + n * z] for h in (h0, h1)], mat, bevel)


def lean(x0, x1, h0, h1, z0, z1, mat, bevel=0.0, inset=0.0, up=True):
    """A block on the spine's slope at the foot, or under the brow."""
    k = math.sqrt(.5)
    hull([(spine(h) + z * k, x, h + (z * k if up else -z * k)) for z, i in ((z0, 0), (z1, inset)) for x in (x0 + i, x1 - i) for h in (h0 + i, h1 - i)], mat, bevel)


def cuts():
    for s in (-1, 1):
        shoulder(s, .22, .70, 1.95, 5.15, -.09, .05, "TRIM")
    block(-.15, .15, 2.75, 4.55, 1.05, 1.25, "TRIM", 0, .06)
    lean(-.33, .33, .52, 1.02, -.12, .1, "TRIM")
    lean(-.17, .17, 6.02, 6.38, -.06, .1, "TRIM", up=False)


cut(column, cuts)
soften(column, 20)
for s in (-1, 1):                                                         # what's down in the insets
    shoulder(s, .23, .69, 1.96, 5.14, -.12, -.075, "FRAME")
    shoulder(s, .38, .54, 2.10, 5.0, -.09, -.045, "STEEL", .008)
    for h in (1.75, 5.35):
        q = Vector((.55, W)).lerp(Vector((.98, N)), .46)
        stud((q.x, q.y * s, h), (W - N, s * .43, 0), .024, .014)
block(-.16, .16, 2.74, 4.56, 1.0, 1.06, "TRIM", 0)
block(-.065, .065, 2.86, 4.44, 1.0, 1.115, "STEEL", .010, .03)
for h in (2.98, 4.32):
    block(-.11, .11, h - .05, h + .05, 1.0, 1.135, "FRAME", .008)
def outline(points, d0, d1, mat="CREAM", bevel=.010, inset=.012):
    hull([(d0, x, h) for x, h in points] + [(d1, x * (1 - inset / .44), h + (inset if h == min(q[1] for q in points) else -inset if h == max(q[1] for q in points) else 0)) for x, h in points], mat, bevel)
outline([(-.42, 1.30), (.42, 1.30), (.42, 2.20), (.22, 2.55), (-.22, 2.55), (-.42, 2.20)], 1.1, 1.178)
outline([(-.42, 5.82), (.42, 5.82), (.42, 5.10), (.22, 4.75), (-.22, 4.75), (-.42, 5.10)], 1.1, 1.178)
for x in (-.35, .35):
    for h in (1.40, 2.14, 5.16, 5.72):
        stud((1.178, x, h), (1, 0, 0), .020, .012)
writing("STRUT 04\nBAY 13", 0, 5.47, 1.178, .155, middle=True)
lean(-.34, .34, .51, 1.03, -.16, -.10, "VOID")                            # the vent in its foot
for i in range(5):
    h = .575 + i * .092
    lean(-.33, .33, h, h + .045, -.11, -.015, "STEEL", .004)
for x in (-.42, .42):
    for h in (.48, 1.08):
        stud((spine(h), x, h), (1, 0, 1), .020, .012)
block(-.44, .44, .05, .25, 2.0, 2.085, "FRAME", .012, .04, .015)
lean(-.18, .18, 6.01, 6.39, -.10, -.05, "TRIM", up=False)                 # the lamp under its brow
lean(-.10, .10, 6.07, 6.33, -.06, -.01, "WARM", up=False)
for x0, x1, h0, h1 in ((-.24, .24, 5.95, 6.02), (-.24, .24, 6.38, 6.45), (-.24, -.17, 5.95, 6.45), (.17, .24, 5.95, 6.45)):
    lean(x0, x1, h0, h1, -.02, .022, "FRAME", .006, up=False)
block(-.43, .43, 6.62, 7.10, 1.7, 1.785, "CREAM", .012, .06, .015)
bolts(-.43, .43, 6.62, 7.10, 1.785, .09, .020)
hull([(d, x, h) for h in (LEDGE - .06, LEDGE + .42) for d, x in ((0, -1.55), (.95, -1.55), (1.86, -1.08), (1.86, 1.08), (.95, 1.55), (0, 1.55))], "FRAME", .02)   # the ledge steps out round it
hull([(d, x, h) for h in (LEDGE + .10, LEDGE + .26) for d, x in ((0, -1.57), (.96, -1.57), (1.89, -1.09), (1.89, 1.09), (.96, 1.57), (0, 1.57))], "STEEL", .008)
loft([(LEDGE + .40, 1.02, .74), (8.6, 1.02, .74), (9.0, .86, .66), (12.7, .86, .66), (13.3, 1.18, .78), (HIGH, 1.18, .78)])
block(-.40, .40, 9.3, 12.4, .8, .895, "CREAM", .014, .08, .015)
bolts(-.40, .40, 9.3, 12.4, .895, .09, .020)
block(-.46, .46, 7.95, 8.42, .98, 1.06, "FRAME", .012, .05, .02)
done("Strut")

# ---------------------------------------------------------------- the window end
def wide(xs, f):
    for s in (-1, 1):
        f(s)
OX, OH0, OH1 = 7.3, 1.5, 12.7                                             # the opening
ring(octagon(-OX - .55, OX + .55, OH0 - .55, OH1 + .55, 1.3), .55, -.3, .55, "CREAM", .0, .02)
ring(octagon(-OX, OX, OH0, OH1, 1.07), .24, -.3, .38, "FRAME", .06, .012)
for x in (-2.7, 2.7):                                                     # posts and bars
    block(x - .17, x + .17, OH0, OH1, -.2, .30, "FRAME", .014)
    block(x - .07, x + .07, OH0 + .1, OH1 - .1, .2, .36, "STEEL", .010)
for x in (-4.9, 0, 4.9):
    block(x - .05, x + .05, OH0, OH1, -.12, .10, "STEEL", .008)
for i in range(1, 4):
    h = OH0 + (OH1 - OH0) * i / 4
    block(-OX, OX, h - .08, h + .08, -.14, .16, "FRAME", .010)
    for x in (-2.7, 2.7):
        block(x - .32, x + .32, h - .26, h + .26, .1, .33, "FRAME", .014, .12)
        bolts(x - .32, x + .32, h - .26, h + .26, .33, .09, .024)
for s in (-1, 1):                                                         # braces across the side lights
    for h0, h1 in ((OH0 + .2, OH0 + 5.6), (OH1 - .2, OH1 - 5.6)):
        rod((.12, s * (OX - .2), h0), (.12, s * 2.8, h1), .085, 6, "FRAME")
    x0, x1 = sorted((s * (OX + .57), s * (HALF + .2)))
    for h0, h1, d in ((.0, 2.2, .42), (2.2, 7.2, .28), (7.7, 11.3, .28), (11.75, HIGH, .34)):
        panel(x0, x1, h0, h1, d)
    block(x0, x1, 7.22, 7.68, 0, .55, "FRAME", .014)
    beam(x0, x1, 11.32, 11.73, .5)
    for h0 in (.95, 12.7 + .56):                                          # behind the opening's cut corners
        pass
    for c, e in ((OH0 - .55, 1), (OH1 + .55, -1)):
        hull([(d, x * s, h) for d in (0, .28) for x, h in ((OX + .57, c), (OX - .8, c), (OX + .57, c + 1.35 * e))], "CREAM", .01)
row([-OX - .57, -3.6, 0, 3.6, OX + .57], 0, OH0 - .56, .42)
row([-OX - .57, -2.6, 2.6, OX + .57], OH1 + .56, HIGH, .34)
for s in (-1, 1):
    x0, x1 = sorted((s * (OX + .5), s * (HALF + .2)))
    block(x0, x1, 0, HIGH, -.02, .05, "VOID", 0)
block(-OX - .5, OX + .5, 0, OH0 - .3, -.02, .05, "VOID", 0)
block(-OX - .5, OX + .5, OH1 + .3, HIGH, -.02, .05, "VOID", 0)
done("WindowEnd", False)

# ---------------------------------------------------------------- the blast door end
BX, BH = 6.6, 9.6
ring(octagon(-BX - .9, BX + .9, -.6, BH + .9, 2.1, .3), .62, 0, .95, "CREAM", .0, .03)
ring(octagon(-BX - .3, BX + .3, -.3, BH + .3, 1.86, .2), .42, 0, .72, "FRAME", .14, .02)
ribs = [(.12, 1.65), (1.75, 3.75), (3.85, 5.85), (5.95, 7.75), (7.85, 9.5)]
for s in (-1, 1):
    for i, (h0, h1) in enumerate(ribs):                                   # each leaf is stacked plates with a toothed inner edge
        z0, z1 = (.34, -.34) if i % 2 else (-.34, .34)                    # the seam zigzags, so the leaves lock together
        e0, e1 = .02 + s * z0, .02 + s * z1
        cut_ = 1.55 if i == 4 else 0
        outline = [(e0, h0), (BX, h0), (BX, h1 - cut_), (BX - cut_, h1), (e1, h1)]
        hull([(d, s * x, h) for x, h in outline for d in (0, .26)] + [(.34, s * (x + (.1 if x < 1 else -.1)), h + (.1 if h == h0 else -.1)) for x, h in outline], "CREAM" if i != 2 else "BLUE", .016)
        bolts(*sorted((s * .95, s * (BX - .4 - cut_))), h0 + .1, h1 - .1, .34, .16, .034)
        hull([(d, s * (x + k), h) for k in (0, .16) for d in (.2, .42) for x, h in ((e0 + .03, h0 + .06), (e1 + .03, h1 - .06))], "FRAME", .012)
    for h0, h1 in ((1.1, 1.45), (5.0, 5.4)):
        pass
    for h in (2.75, 6.85):                                                # locking bars
        block(*sorted((s * 2.2, s * 5.9)), h - .22, h + .22, .3, .48, "FRAME", .016, .08, .02)
        block(*sorted((s * 2.6, s * 5.5)), h - .09, h + .09, .4, .56, "STEEL", .012)
    block(*sorted((s * .9, s * (BX - .5))), .30, .78, .3, .37, "HAZARD", .008)
    # lamps and panels beside it
    x0, x1 = sorted((s * (BX + .92), s * (HALF + .2)))
    for h0, h1, d in ((0, 1.9, .5), (1.9, 7.2, .28), (7.7, 11.3, .28), (11.75, HIGH, .34)):
        panel(x0, x1, h0, h1, d)
    block(x0, x1, 7.22, 7.68, 0, .55, "FRAME", .014)
    beam(x0, x1, 11.32, 11.73, .5)
    c = s * (BX + 1.9)
    ring(octagon(c - .22, c + .22, 2.6, 6.4, .08), .07, .2, .40, "FRAME")
    block(c - .16, c + .16, 2.66, 6.34, .2, .33, "LAMP", 0)
    hull([(d, x * s, h) for d in (0, .28) for x, h in ((BX + .93, BH + .92), (BX - 1.3, BH + .92), (BX + .93, BH - 1.3))], "CREAM", .01)
writing("BAY", -3.6, 4.15, .34, 1.75, middle=True)
writing("13", 3.6, 4.15, .34, 1.75, middle=True)
row([-BX - .92, -3.6, 0, 3.6, BX + .92], BH + .92, 11.3, .28)
beam(-BX - .92, BX + .92, 11.32, 11.73, .5)
row([-BX - .92, -3.6, 0, 3.6, BX + .92], 11.75, HIGH, .34)
for x in (-2.2, 2.2):                                                     # warning lights over it
    block(x - .45, x + .45, 10.75, 11.05, .25, .40, "FRAME", .014, .06, .02)
    block(x - .30, x + .30, 10.83, 10.97, .3, .41, "WARM", 0)
block(-HALF - .2, HALF + .2, 0, HIGH, -.02, .05, "VOID", 0)
done("DoorEnd")

# ---------------------------------------------------------------- half the ceiling: h is along the room, from a strut at 0 to one at 18.3
L = DOOR + PANEL
for h0, h1 in ((0, DOOR), (DOOR, L)):
    n = 2 if h0 == 0 else 3
    for j in range(n):
        b0, b1 = (h0 + .42 + (h1 - h0 - .84) * k / n for k in (j, j + 1))
        for i, (x0, x1) in enumerate(((-HALF, -6.6), (-5.9, -2.1), (-1.4, 1.4), (2.1, 5.9), (6.6, HALF))):
            panel(x0, x1, b0, b1, .10, "FRAME", False)
            h = (b0 + b1) / 2
            if i == 2 and j == n - 2:                                     # one vent a bay, and plain hatches by the walls
                block(-1.0, 1.0, h - .7, h + .7, .05, .17, "TRIM", .014, .12, .03)
                for k in range(5):
                    block(-.8, .8, h - .52 + k * .23, h - .40 + k * .23, .1, .20, "FRAME", 0)
            elif i in (0, 4) and n == 3 and j == 1:
                x = 7.45 if i else -7.45
                block(x - .55, x + .55, h - .8, h + .8, .05, .135, "FRAME", .012, .07, .02)
                bolts(x - .55, x + .55, h - .8, h + .8, .135, .12, .024)
for x in (-6.25, -1.75, 1.75, 6.25):                                      # girders along it, with the tubes under the middle two
    block(x - .28, x + .28, 0, L, 0, .42, "FRAME", .016)
    block(x - .36, x + .36, 0, L, .34, .46, "TRIM", .010)
for h, wide_ in ((0, .34), (DOOR, .42), (L, .34)):                         # and across it, strut to strut
    block(-HALF, HALF, h - wide_, h + wide_, 0, .72, "FRAME", .02)
    block(-HALF, HALF, h - wide_ - .1, h + wide_ + .1, .64, .80, "TRIM", .012)
for x in (-4.0, 4.0):
    for h0, h1 in ((1.2, 3.4), (3.9, 6.1), (8.6, 10.9), (11.5, 13.9), (14.5, 16.9)):
        block(x - .30, x + .30, h0 - .15, h1 + .15, .05, .30, "FRAME", .02, .08, .04)
        block(x - .17, x + .17, h0, h1, .2, .315, "LAMP", 0)
for x, r in ((-8.6, .10), (-8.3, .07), (8.5, .12)):
    rod((.62, x, 0), (.62, x, L), r, 8, "STEEL")
    for h in (.9, 3.6, 6.2, 9, 12, 15, 17.3):
        block(x - r - .05, x + r + .05, h - .06, h + .06, .05, .62 + r + .02, "FRAME", .008)
block(-HALF - .2, HALF + .2, 0, L, -.02, .04, "VOID", 0)
done("Ceiling")
# Only some pieces asked for: keep the rest as they are in the .blend, paint and all.
if "--" in sys.argv:
    wanted = sys.argv[sys.argv.index("--") + 1:]
    old = [n for n in ("PanelBay", "DoorBay", "Strut", "WindowEnd", "DoorEnd", "Ceiling") if n not in wanted]
    for n in old:
        bpy.data.objects.remove(bpy.data.objects[n])
    with bpy.data.libraries.load(os.path.join(kit.ROOT, "art", "hangar.blend")) as (there, here):
        here.objects = old
    for o in here.objects:
        bpy.context.collection.objects.link(o)
        o.data.name = o.name
        for slot in o.material_slots:
            slot.material = kit.mats[slot.material.name.split(".")[0]]
    for lib in list(bpy.data.libraries):                                  # or Blender won't save over the file they came from
        bpy.data.libraries.remove(lib)
save("hangar.blend")
