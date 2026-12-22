"""Models the river map's bridge kit -> art/bridge.blend, from the PC-08 "Canyon class" concept sheet.

    blender -b --python tools/make_bridge.py          (REPLACES art/bridge.blend)

Then tools/bake_bridge.py paints it and tools/export_bridge.py takes it into the game, where build/bridges.gd lines it up.

    Span    24 m of road: armoured side beams between coupling collars, on a dark steel chassis
    Link    12 m of plain road, to go between the spans
    Head    under the middle of a span: the saddle, the flared neck and the shock struts. It follows the road's slope
    Column  the pier's telescopic leg: cream corner posts round a steel lattice, with the cyan conduits. Always upright
    Base    the armoured footing the column slides into. It goes wherever the ground or the water is, so nothing is stretched
    End     the road coming off the land onto the first span

Everything is given as in the game: x along the bridge, y up from the road's surface, z across it, in metres. A Span runs from
x 0 to SPAN; the Head's and Column's x 0 is the span's middle; the Base's y 0 is the ground.
All but the End are the same turned half round, so only their z > 0 half is kept and painted: twice as sharp for the same memory.
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit as kit
from part_kit import hull, rod, tube, stud, finish, cut

SPAN, LINK, BACK = 24.0, 12.0, 14.0                                                   # as in build/bridges.gd
ROAD, BEAM, OUT = 8.0, 10.2, 10.8                                         # from the middle out to: the side beams, their face, the collars'
TOP, LOW = 1.0, -1.7                                                      # the side beams' top and bottom
CLR = 2.4                                                                 # a collar's length
KEEL = -3.75                                                              # the underside of the keel, where the Head takes over
HX, HZ, HC = 2.4, 2.7, .55                                                # half the column's size along and across, and its corners
for name, color in {"CREAM": (.62, .60, .55), "GRIP": (.16, .165, .17), "LINE": (.6, .35, .03), "VOID": (.012, .013, .015), "CONCRETE": (.40, .39, .36), "INK": (.09, .09, .09), "WARM": (1, .55, .2)}.items():
    m = kit.mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)
rng = random.Random(8)
SIDES = (1, -1)
BENDS = {"Span": 3.0, "Link": 3.0, "End": 3.02}


def g(x, y, z):
    """A point in the game's axes, as the kit wants it."""
    return (z, x, y)


def box(x0, x1, y0, y1, z0, z1, mat, bevel=.03):
    hull([g(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], mat, bevel)


def along(x0, x1, outline, mat, bevel=.03, inset=0.0):
    """One cross-section, (y, z) points, from x0 to x1. `inset`: its ends are smaller all round by this, over the same length."""
    if not inset:
        hull([g(x, y, z) for x in (x0, x1) for y, z in outline], mat, bevel)
        return
    cy, cz = (sum(p[i] for p in outline) / len(outline) for i in (0, 1))
    small = [(y - math.copysign(min(inset, abs(y - cy)), y - cy), z - math.copysign(min(inset, abs(z - cz)), z - cz)) for y, z in outline]
    hull([g(x, y, z) for x in (x0 + inset, x1 - inset) for y, z in outline] + [g(x, y, z) for x in (x0, x1) for y, z in small], mat, bevel)


def side(points, z0, z1, s, mat, bevel=.03, small=0.0):
    """A shape on a side face: (x, y) points, from z0 out to z1 on side s, its outer face smaller all round by `small`."""
    cx, cy = (sum(p[i] for p in points) / len(points) for i in (0, 1))
    hull([g(x, y, z0 * s) for x, y in points] + [g(x - math.copysign(min(small, abs(x - cx)), x - cx), y - math.copysign(min(small, abs(y - cy)), y - cy), z1 * s) for x, y in points], mat, bevel)


def eight(x0, x1, y0, y1, c):
    """A rectangle with its corners cut off."""
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]


def plan(y, hx, hz, c):
    """Level points round the pier's middle: a rectangle with its corners cut off."""
    return [g(x, y, z) for x, z in eight(-hx, hx, -hz, hz, c)]


def bolt(x, y, z, way, r=.07):
    stud(g(x, y, z), g(*way), r, r * .6)


def cap(x, y, z, way, r):
    """A heavy pin's end: a dark disc, a steel ring, a hexagonal head."""
    w = Vector(way).normalized()
    p = Vector((x, y, z))
    for a, b, q, n, mat in ((0, .10, r, 16, "FRAME"), (.10, .13, r * .78, 16, "STEEL"), (.13, .24, r * .48, 6, "STEEL")):
        rod(g(*(p + w * (a - .02))), g(*(p + w * b)), q, n, mat)


def plate(x0, x1, y0, y1, z, s, mat="CREAM", out=.07, corner=.10, bolts=.07):
    """A raised cover plate on a side face, bolted at the corners."""
    side(eight(x0, x1, y0, y1, corner), z - .03, z + out, s, mat, .015, .03)
    if bolts:
        for x in (x0 + .2, x1 - .2):
            for y in (y0 + .2, y1 - .2):
                bolt(x, y, (z + out) * s, (0, 0, s), bolts)


def slats(x0, x1, y0, y1, z, s, bars):
    """A framed vent on a side face."""
    side(eight(x0, x1, y0, y1, .06), z - .03, z + .05, s, "FRAME", .012)
    side(eight(x0 + .07, x1 - .07, y0 + .07, y1 - .07, .03), z, z + .056, s, "VOID", 0)
    step = (y1 - y0 - .14) / bars
    for i in range(bars):
        a = y0 + .07 + step * (i + .22)
        side([(x0 + .08, a), (x1 - .08, a), (x1 - .08, a + step * .5), (x0 + .08, a + step * .5)], z, z + .075, s, "STEEL", 0)


def writing(text, x, y, z, size, middle=True):
    """Painted lettering on the z > 0 side."""
    c = bpy.data.curves.new("text", "FONT")
    c.body, c.size, c.resolution_u = text, size, 3
    narrow = os.path.join(os.environ["WINDIR"], "Fonts", "ARIALNB.TTF")
    c.font = bpy.data.fonts.load(narrow if os.path.exists(narrow) else os.path.join(os.environ["WINDIR"], "Fonts", "arialbd.ttf"), check_existing=True)
    c.align_x = "CENTER" if middle else "LEFT"
    c.space_line = .85
    o = bpy.data.objects.new("text", c)
    bpy.context.collection.objects.link(o)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(o)
    for v in me.vertices:
        v.co = kit.at(g(x + v.co.x, y + v.co.y, z + .008))
    me.materials.clear()
    me.materials.append(kit.mats["INK"])
    o = bpy.data.objects.new("INK", me)
    bpy.context.collection.objects.link(o)
    kit.pieces.append(o)


def damper(a, b, pin, r=.34):
    """A shock strut from its foot a up to its head b, turning on pins that lie along `pin`: as the robot legs' gas struts."""
    a, b, w = Vector(a), Vector(b), Vector(pin).normalized()
    d = (b - a).normalized()
    n = (b - a).length
    def bit(t0, t1, q, sides, mat, q2=None):
        rod(g(*(a + d * t0)), g(*(a + d * t1)), q, sides, mat, r2=q2)
    for p, q in ((a, r * 1.15), (b, r * 1.0)):                            # the eyes, on their pins
        rod(g(*(p - w * r * .85)), g(*(p + w * r * .85)), q, 16, "FRAME")
        for k in SIDES:
            cap(*(p + w * k * r * .85), w * k, q * .8)
    bit(r * .6, n * .14, r * .72, 14, "FRAME")
    bit(n * .12, n * .17, r * 1.12, 16, "FRAME")                          # the cylinder: a collar at each end, cream between
    bit(n * .17, n * .50, r, 16, "CREAM")
    bit(n * .31, n * .335, r * 1.06, 16, "STEEL")
    bit(n * .50, n * .57, r * 1.14, 16, "FRAME")
    bit(n * .57, n * .60, r * .85, 16, "STEEL")
    bit(n * .60, n * .92, r * .56, 14, "STEEL")
    bit(n * .88, n - r * .6, r * .74, 14, "FRAME")


def done(name, half=True):
    """Joins the piece, drops faces buried inside something else, and keeps only the z > 0 half."""
    finish(name, (0, 0, 0))
    o = bpy.data.objects[name]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    ways = [Vector(w).normalized() for w in ((.013, -1, .017), (.021, .9, -.44), (1, .11, .23))]
    def buried(p):
        n = 0
        for w in ways:
            hit = tree.ray_cast(p, w)
            n += hit[0] is not None and hit[1].dot(w) > 0
        return n == 3
    inside = []
    for f in bm.faces:
        c, vs = f.calc_center_median(), [v.co for v in f.verts]
        if all(buried(p + f.normal * .003) for p in [c] + [c.lerp(v, t) for v in vs for t in (.5, .97)]):
            n = min(int(f.calc_area() * 60) + 4, 1500)
            if all(buried(c + (a - c) * u + (b - a) * u * w + f.normal * .003) for a, b in zip(vs, vs[1:] + vs[:1]) for _ in range(n) for u, w in [(rng.random() ** .5, rng.random())]):
                inside.append(f)
    bmesh.ops.delete(bm, geom=inside, context="FACES")
    # Nor is the bottom of what's sunk in the ground.
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if o.data.materials[f.material_index].name == "CONCRETE" and f.normal.z < -.9], context="FACES")
    if name in BENDS:                                                     # corners every few metres, for it to bend at in the game
        x = min(v.co.x for v in bm.verts) + BENDS[name]
        while x < max(v.co.x for v in bm.verts) - .5:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))
            x += BENDS[name]
    if half:                                                              # the game's z is Blender's -y
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0), plane_no=(0, 1, 0), clear_outer=True)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(abs(v.co.y) < 1e-4 for v in f.verts)], context="FACES")
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(o.data)
    bm.free()
    if half:                                                              # its other half, for the shading and to look at
        other = bpy.data.objects.new("OTHER_" + name, o.data)
        other.rotation_euler.z = math.pi
        other.location.x = {"Span": SPAN, "Link": LINK}.get(name, 0)
        bpy.context.collection.objects.link(other)
    skins = [p for p in o.data.polygons if o.data.materials[p.material_index].name not in ("VOID", "WARM", "GLOW", "GRIP")]
    print("   KEPT", name, sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles,", round(sum(p.area for p in skins)), "m2 to paint", flush=True)


# ---------------------------------------------------------------- what the Span and the End share
def collar(x0, x1, joint):
    """The coupling collars, one each side: heavy chamfered blocks. `joint` is 1 if the next module is at x1, -1 if at x0."""
    m = (x0 + x1) / 2
    near = lambda a, b: sorted((x1 - a, x1 - b) if joint > 0 else (x0 + a, x0 + b))   # measured in from the joint
    for s in SIDES:
        c = .55
        along(x0, x1, [(y, z * s) for y, z in eight(-3.4, 1.5, ROAD - .2, OUT, c)], "CREAM", .045, .16)
        along(x0 + .35, x1 - .35, [(1.45, (ROAD + .45) * s), (1.45, (OUT - .65) * s), (1.6, (OUT - .75) * s), (1.6, (ROAD + .55) * s)], "FRAME", .02)
        for x in (x0 + .6, x1 - .6):
            for z in (ROAD + .8, OUT - 1.0):
                bolt(x, 1.6, z * s, (0, 1, 0), .085)
        # The socket block: two dark bores, as on the concept's collars.
        a, b = near(.35, 1.45)
        side(eight(a, b, -2.35, .45, .22), OUT - .05, OUT + .42, s, "FRAME", .035, .08)
        for y in (-1.6, -.30):
            for q, z1, mat in ((.40, .50, "STEEL"), (.30, .515, "VOID")):
                rod(g((a + b) / 2, y, (OUT + .3) * s), g((a + b) / 2, y, (OUT + z1) * s), q, 18, mat)
            rod(g((a + b) / 2, y, (OUT + .3) * s), g((a + b) / 2, y, (OUT + .56) * s), .13, 6, "STEEL")
        a, b = near(1.72, 2.02)                                           # hazard paint beside it
        side([(a, -2.5), (b, -2.5), (b, .6), (a, .6)], OUT - .02, OUT + .012, s, "HAZARD", 0)
        for x in (x0 + .42, x1 - .42):
            for y in (-2.72, .82):
                bolt(x, y, OUT * s, (0, 0, s), .08)
        # The road's side of it: a bolted plate with hazard paint, so the joints can be seen coming.
        w = (ROAD - .2) * s
        hull([g(x, y, z) for x, y in eight(x0 + .35, x1 - .35, .16, .92, .1) for z in (w + .02 * s, w - .05 * s)], "HAZARD", .012)
    box(x0 + .03, x1 - .03, -.55, 0, -ROAD + .15, ROAD - .15, "FRAME", .02)   # the plate over the joint
    a, b = near(.12, .52)
    box(a, b, -.01, .012, -ROAD + .5, ROAD - .5, "LINE", 0)
    for z in range(-7, 8, 2):
        bolt(m - .35 * joint, 0, z, (0, 1, 0), .075)
    along(x0 + .12, x1 - .12, [(y, z) for y, z in eight(-2.9, -.5, -ROAD + .1, ROAD - .1, .3)], "FRAME", .04)   # the bulkhead under it


def deck(x0, x1, panels):
    box(x0, x1, -.5, -.08, -ROAD - .05, ROAD + .05, "FRAME", .02)
    for i in range(panels):
        a, b = x0 + (x1 - x0) * i / panels + .05, x0 + (x1 - x0) * (i + 1) / panels - .05
        for s in SIDES:
            hull([g(x, y, z * s) for x, z in eight(a, b, .42, ROAD - .5, .28) for y in (-.1, 0)], "GRIP", .012)
            for x in (a + .16, b - .16):
                for z in (.56, ROAD - .64):
                    bolt(x, -.08, z * s, (0, 1, 0), .06)
    along(x0, x1, [(-.1, -.34), (.03, -.28), (.03, .28), (-.1, .34)], "FRAME", .015)   # the spine down the middle
    for s in SIDES:                                                       # and a kerb along each beam
        along(x0, x1, [(-.1, (ROAD - .42) * s), (.0, (ROAD - .42) * s), (.16, (ROAD - .2) * s), (.16, (ROAD + .05) * s), (-.1, (ROAD + .05) * s)], "FRAME", .02)


def beam_section(s, z_in=ROAD, z_out=BEAM, top=TOP, low=LOW):
    return [(low, z_in * s), (top - .12, z_in * s), (top, (z_in + .12) * s), (top, (z_out - .5) * s), (top - .5, z_out * s), (low + .2, z_out * s), (low, (z_out - .2) * s)]


def inner_face(x0, x1, s, lamp):
    """The side beam as seen from the road: a raised panel, and a small amber lamp set in the middle of some."""
    z, m = ROAD, (x0 + x1) / 2
    def on(a, b, c, d, z0, z1, mat, k=.06, bevel=.01):
        hull([g(x, y, q * s) for x, y in eight(a, b, c, d, k) for q in (z0, z1)], mat, bevel)
    on(x0 + .22, x1 - .22, .30, .80, z + .02, z - .045, "CREAM")
    for x in (x0 + .42, x1 - .42):
        bolt(x, .55, (z - .045) * s, (0, 0, -s), .055)
    if lamp:
        on(m - .42, m + .42, .38, .72, z, z - .09, "FRAME", .06)
        for i in range(3):
            on(m - .31 + i * .22, m - .13 + i * .22, .47, .63, z, z - .10, "WARM", .02, 0)


# ================================================================ the span
def span():
    M = SPAN / 2
    X0, X1 = CLR, SPAN - CLR
    collar(0, CLR, -1)
    collar(X1, SPAN, 1)
    deck(X0, X1, 4)
    for s in SIDES:
        box(X0 - .1, X1 + .1, LOW + .25, TOP - .28, *sorted(((ROAD + .1) * s, (BEAM - .62) * s)), "TRIM", 0)   # what shows in the gaps between panels
        # Three lengths of armour. The middle one has the conduit's slot, the others a cut-back recess with pipes in it.
        cuts = [M - 4.0, M + 4.0]
        for a, b, d in ((X0, cuts[0], -1), (cuts[0], cuts[1], 0), (cuts[1], X1, 1)):
            along(a + .025, b - .025, beam_section(s), "CREAM", .04)
            o = kit.pieces[-1]
            if d == 0:
                hole = eight(M - 3.1, M + 3.1, -.98, .02, .26)
            else:
                e = lambda q: M + d * q
                hole = [(e(4.55), -1.18), (e(7.1), -1.18), (e(8.35), -.02), (e(4.55), -.02)]
            cut(o, lambda: side(hole, BEAM - .52, BEAM + .3, s, "TRIM", 0))
            inside = BEAM - .52
            side(hole, inside - .06, inside + .03, s, "TRIM", 0)          # its dark back
            if d == 0:
                z = BEAM - .24
                y = -.48
                rod(g(M - 2.3, y, z * s), g(M + 2.3, y, z * s), .20, 16, "GLOW")
                for e_ in SIDES:                                          # a stepped steel cap at each end, rings, and cage bars
                    for t0, t1, q, mat in ((2.2, 2.42, .27, "STEEL"), (2.42, 2.78, .31, "FRAME"), (2.78, 2.95, .20, "STEEL")):
                        rod(g(M + e_ * t0, y, z * s), g(M + e_ * t1, y, z * s), q, 16, mat)
                    rod(g(M + e_ * .75 - .05, y, z * s), g(M + e_ * .75 + .05, y, z * s), .24, 16, "FRAME")
                for y1 in (-.80, -.16):
                    rod(g(M - 2.9, y1, (BEAM - .3) * s), g(M + 2.9, y1, (BEAM - .3) * s), .055, 8, "STEEL")
                for x in (M - 3.55, M + 3.55):
                    for y1 in (-1.32, .24):
                        bolt(x, y1, BEAM * s, (0, 0, s))
            else:
                z = (BEAM - .28) * s
                for k, q, mat in ((0, .11, "STEEL"), (.27, .075, "FRAME")):   # pipes that follow the recess up and out
                    tube([g(e(4.62), -.86 + k, z), g(e(6.45 + k * .4), -.86 + k, z), g(e(7.55 + k * .4), -.16 + k * .2, z)], q, 10, mat)
                side([(e(5.95) - .16, -1.1), (e(5.95) + .16, -1.1), (e(5.95) + .16, -.42), (e(5.95) - .16, -.42)], inside, BEAM - .12, s, "FRAME", .02)
                for k in range(3):
                    side([(e(4.85 + k * .22) - .055, -.36), (e(4.85 + k * .22) + .055, -.36), (e(4.85 + k * .22) + .055, -.12), (e(4.85 + k * .22) - .055, -.12)], inside, inside + .1, s, "STEEL", 0)
                for x in (e(4.3), e(9.2)):
                    bolt(x, -1.34, BEAM * s, (0, 0, s))
                    bolt(x, .26, BEAM * s, (0, 0, s))
        for a, b, lamp in ((X0, (X0 + cuts[0]) / 2, False), ((X0 + cuts[0]) / 2, cuts[0], True), (cuts[0], M, False), (M, cuts[1], False), (cuts[1], (cuts[1] + X1) / 2, True), ((cuts[1] + X1) / 2, X1, False)):
            inner_face(a, b, s, lamp)
        # Haunches down from the collars, and the open steel under the armour between them.
        for e_ in SIDES:
            e = lambda q: M + e_ * q
            side([(e(M - CLR + .05), LOW + .1), (e(M - CLR + .05), -2.85), (e(8.2), -2.85), (e(6.7), LOW + .1)], ROAD + .35, BEAM - .12, s, "CREAM", .04)
            plate(*sorted((e(9.35), e(8.05))), -2.55, -1.95, BEAM - .12, s, "CREAM", .06, .08, .055)
            damper((e(9.0), -2.95, (BEAM - .9) * s), (e(5.4), KEEL + .32, (BEAM - 1.0) * s), (0, 0, 1), .25)
        lo = -2.75
        side([(M - 8.0, lo - .16), (M + 8.0, lo - .16), (M + 8.0, lo + .16), (M - 8.0, lo + .16)], ROAD + .9, BEAM - .35, s, "FRAME", .025)
        for i in range(8):                                                # the truss
            x = M - 6.4 + i * 1.6
            y0, y1 = (lo, LOW + .1) if i % 2 else (LOW + .1, lo)
            hull([g(x + a + t, y, z * s) for a, y in ((0, y0), (1.6, y1)) for t in (-.13, .13) for z in (ROAD + 1.0, BEAM - .5)], "FRAME", .02)
        for x in (M - 4.8, M - 1.6, M + 1.6, M + 4.8):                    # gussets where it meets the chord
            side([(x - .5, lo + .1), (x + .5, lo + .1), (x + .22, lo + .62), (x - .22, lo + .62)], BEAM - .52, BEAM - .42, s, "STEEL", .015)
            bolt(x, lo + .3, (BEAM - .42) * s, (0, 0, s), .06)
        # The keel under each beam, with its hazard paint.
        z0, z1 = ROAD + .5, BEAM - .22
        side([(M - 6.0, -2.95), (M - 5.0, KEEL), (M + 5.0, KEEL), (M + 6.0, -2.95)], z0, z1, s, "FRAME", .035)
        for x in (M - 3.6, M + 1.6):
            side([(x, KEEL + .16), (x + 2.0, KEEL + .16), (x + 2.0, -3.1), (x, -3.1)], z1 - .02, z1 + .014, s, "HAZARD", 0)
        for x in (M - 4.4, M - .9, M + .9, M + 4.4):
            bolt(x, -3.35, z1 * s, (0, 0, s), .08)
        # The rail: bent down into the beam at its ends, as in the concept.
        z = (ROAD + BEAM) / 2 * s
        a, b = X0 + .35, X1 - .35
        tube([g(a, TOP - .1, z), g(a + .75, 1.78, z), g(a + 1.0, 1.85, z), g(b - 1.0, 1.85, z), g(b - .75, 1.78, z), g(b, TOP - .1, z)], .085, 10, "FRAME")
        rod(g(a + .5, 1.42, z), g(b - .5, 1.42, z), .05, 8, "STEEL")
        for i in range(6):
            x = a + 1.3 + (b - a - 2.6) * i / 5
            rod(g(x, TOP - .02, z), g(x, 1.85, z), .07, 8, "FRAME")
            box(x - .22, x + .22, TOP - .02, TOP + .07, z - .22, z + .22, "FRAME", .015)
            for k in SIDES:
                bolt(x + .14 * k, TOP + .07, z, (0, 1, 0), .035)
    # Under the road: two girders, ribs across, and the middle keel the pier's struts brace.
    for z in (-4.6, 4.6):
        for y0, y1, w in ((-.72, -.5, .42), (-2.45, -2.2, .42), (-2.3, -.6, .12)):
            box(X0 - .1, X1 + .1, y0, y1, z - w, z + w, "FRAME", .02 if w > .2 else 0)
    for i in range(9):
        x = X0 + (i + .5) * (X1 - X0) / 9
        box(x - .15, x + .15, -1.75, -.5, -ROAD - .3, ROAD + .3, "FRAME", .02)
    along(M - 6.4, M + 6.4, [(-1.6, -2.3), (-1.6, 2.3), (-3.1, 2.6), (KEEL, 2.2), (KEEL, -2.2), (-3.1, -2.6)], "FRAME", .04)
    for x in (M - 5.4, M - 1.9, M + 1.9, M + 5.4):                        # cross frames tie the three keels together
        box(x - .28, x + .28, -3.45, -2.9, -ROAD - .8, ROAD + .8, "FRAME", .03)
    for k in range(4):                                                    # pipes and a cable tray along the underside
        rod(g(X0 - .1, -1.95, 6.1 + k * .26), g(X1 + .1, -1.95, 6.1 + k * .26), .09, 8, "STEEL" if k % 2 else "FRAME")
        rod(g(X0 - .1, -1.95, -6.1 - k * .26), g(X1 + .1, -1.95, -6.1 - k * .26), .09, 8, "STEEL" if k % 2 else "FRAME")
    for x, t in ((M - 6.15, "PC-08"),):
        writing(t, x, .10, BEAM, .52)
    writing("CANYON CLASS", M + 6.3, .16, BEAM, .30)
    done("Span")


# ================================================================ the link: plain road between the spans
def link():
    M = LINK / 2
    deck(0, LINK, 2)
    for s in SIDES:
        box(0, LINK, -1.1, TOP - .28, *sorted(((ROAD + .1) * s, (BEAM - .62) * s)), "TRIM", 0)
        for a, b in ((0, M), (M, LINK)):                                  # calm on purpose: a seam, bolts, one cover plate
            along(a + .02, b - .02, beam_section(s, low=-1.3), "CREAM", .04)
            inner_face(a, b, s, False)
            for x in (a + .35, b - .35):
                for y in (-.95, .26):
                    bolt(x, y, BEAM * s, (0, 0, s))
        plate(M / 2 - .75, M / 2 + .75, -.72, -.12, BEAM, s) if s > 0 else plate(LINK - M / 2 - .75, LINK - M / 2 + .75, -.72, -.12, BEAM, s)
        box(0, LINK, -1.62, -1.25, *sorted(((ROAD + .5) * s, (BEAM - .28) * s)), "FRAME", .03)
        z = (ROAD + BEAM) / 2 * s
        a, b = .35, LINK - .35
        tube([g(a, TOP - .1, z), g(a + .75, 1.78, z), g(a + 1.0, 1.85, z), g(b - 1.0, 1.85, z), g(b - .75, 1.78, z), g(b, TOP - .1, z)], .085, 10, "FRAME")
        rod(g(a + .5, 1.42, z), g(b - .5, 1.42, z), .05, 8, "STEEL")
        for i in range(3):
            x = a + 1.3 + (b - a - 2.6) * i / 2
            rod(g(x, TOP - .02, z), g(x, 1.85, z), .07, 8, "FRAME")
            box(x - .22, x + .22, TOP - .02, TOP + .07, z - .22, z + .22, "FRAME", .015)
    for z in (-4.6, 4.6):                                                 # the spans' girders run on through
        for y0, y1, w in ((-.72, -.5, .42), (-2.45, -2.2, .42), (-2.3, -.6, .12)):
            box(0, LINK, y0, y1, z - w, z + w, "FRAME", .02 if w > .2 else 0)
    for i in range(4):
        x = (i + .5) * LINK / 4
        box(x - .15, x + .15, -1.5, -.5, -ROAD - .6, ROAD + .6, "FRAME", .02)
    for k in range(4):
        for s in SIDES:
            rod(g(0, -1.95, (6.1 + k * .26) * s), g(LINK, -1.95, (6.1 + k * .26) * s), .09, 8, "STEEL" if k % 2 else "FRAME")
    done("Link")


# ================================================================ the pier's head
def head():
    top = KEEL + .12
    # The saddle across under all three keels.
    hull([g(x * a, y, z * b) for a in SIDES for b in SIDES for y, x, z in ((top, 2.3, 9.4), (top - .85, 2.3, 9.4), (top - 1.5, 1.7, 8.2), (top, 1.9, 9.8), (top - .7, 1.9, 9.8))], "CREAM", .05)
    for a in SIDES:
        for b in SIDES:
            hull([g(x * a, y, z * b) for x in (2.26, 2.33) for y, z in ((top - .22, 5.0), (top - .22, 8.6), (top - .74, 8.6), (top - .74, 5.0))], "HAZARD", 0)
            for z in (4.4, 9.05):
                bolt(2.3 * a, top - .48, z * b, (a, 0, 0), .09)
            hull([g(x * a, y, z * b) for x in (4.3, 6.1) for y in (KEEL - .22, KEEL + .1) for z in (.55, 2.35)], "FRAME", .03)   # pads the struts push on
            hull([g(x * a, y, z * b) for x in (4.75, 5.65) for y, z in ((KEEL - .2, 1.2), (KEEL - .2, 1.36), (-4.55, 1.2), (-4.55, 1.36))], "FRAME", .02)
            hull([g(x * a, y, z * b) for x in (4.75, 5.65) for y, z in ((KEEL - .2, 2.04), (KEEL - .2, 2.2), (-4.55, 2.04), (-4.55, 2.2))], "FRAME", .02)
        side(eight(-1.35, 1.35, top - .74, top - .14, .12), 9.76, 9.9, a, "FRAME", .02, .03)
        slats(-1.0, 1.0, top - .66, top - .22, 9.88, a, 4)
    # The neck, flaring from the column up into the saddle.
    hull(plan(-5.0, 2.95, 4.9, .8) + plan(-5.35, 2.95, 4.7, .8) + plan(-7.1, HX + .16, HZ + .16, HC + .05), "CREAM", .05)
    hull(plan(-7.05, HX + .22, HZ + .22, HC + .05) + plan(-7.45, HX + .22, HZ + .22, HC + .05), "FRAME", .04)   # its clamp ring
    for a in SIDES:
        t = lambda y: 4.7 + (y + 5.35) * (4.7 - HZ - .16) / 1.75                # how far out the neck's face is at that height
        hull([g(x, y, (t(y) + o) * a) for o, k in ((-.05, 0), (.09, .04)) for x, y in eight(-1.35 + k, 1.35 - k, -6.75 + k, -5.55 - k, .28)], "CREAM", .015)
        n = Vector((0, -(4.7 - HZ - .16) / 1.75, 1)).normalized()
        for x in (-1.05, 1.05):
            for y in (-6.5, -5.8):
                bolt(x, y, (t(y) + .08) * a, (0, n.y, n.z * a), .075)
        for x in (-1.9, -.65, .65, 1.9):
            bolt(x, -7.25, (HZ + .22) * a, (0, 0, a), .07)
        for z in (-1.9, -.65, .65, 1.9):
            bolt((HX + .22) * a, -7.25, z, (a, 0, 0), .07)
    # Its shock struts: pairs along the bridge from the lattice faces, and pairs out across it to the saddle's ends.
    for a in SIDES:
        for b in SIDES:
            foot = -8.35
            for o in (-.42, .30):                                         # lugs either side of each foot
                hull([g(x * a, y, (1.7 + o + w) * b) for w in (0, .12) for x, y in ((HX - .2, foot + .75), (HX + .30, foot + .55), (HX + .78, foot + .2), (HX + .78, foot - .3), (HX + .4, foot - .45), (HX - .2, foot - .7))], "FRAME", .025)
                hull([g((1.55 + o + w) * a, y, z * b) for w in (0, .12) for z, y in ((HZ - .2, foot + .75), (HZ + .30, foot + .55), (HZ + .78, foot + .2), (HZ + .78, foot - .3), (HZ + .4, foot - .45), (HZ - .2, foot - .7))], "FRAME", .025)
                hull([g((1.55 + o + w) * a, y, z * b) for w in (0, .12) for z, y in ((6.6, -4.9), (8.0, -4.9), (7.75, -5.75), (7.0, -5.75))], "FRAME", .025)
            damper(((HX + .42) * a, foot, 1.7 * b), (5.2 * a, -4.35, 1.7 * b), (0, 0, 1), .36)
            damper((1.55 * a, foot, (HZ + .42) * b), (1.55 * a, -5.45, 7.35 * b), (1, 0, 0), .36)
    writing("08", 0, -6.42, 4.7, .8)
    o = kit.pieces[-1]                                                    # laid onto the neck's slope
    for v in o.data.vertices:
        v.co.y = -(t(v.co.z) + .098)
    done("Head")


# ================================================================ the column
def column():
    H0, STEP, N = -6.4, 4.4, 4
    end = H0 - STEP * N
    hull(plan(H0 + .6, HX - .45, HZ - .5, HC) + plan(end, HX - .45, HZ - .5, HC), "TRIM", 0)   # the dark core
    PX, PZ = .85, 1.25                                                    # half the slots in its faces: the conduits', the lattice's
    for k in range(N):
        y1, y0 = H0 - STEP * k - .03, H0 - STEP * (k + 1) + .03
        for a in SIDES:
            for b in SIDES:                                               # the four posts
                hull([g(x * a, y, z * b) for y in (y0, y1) for x, z in ((PX, HZ), (HX - HC, HZ), (HX, HZ - HC), (HX, PZ), (HX - .5, PZ), (PX, HZ - .55))], "CREAM", .04)
                for y in (y0 + .3, y1 - .3):
                    bolt(1.35 * a, y, HZ * b, (0, 0, b), .075)
                    bolt(HX * a, y, 1.7 * b, (a, 0, 0), .075)
        for b in SIDES:                                                   # the conduits' faces: a glowing tube between dark clamps
            m, z = (y0 + y1) / 2, (HZ - .27) * b
            side(eight(-PX - .02, PX + .02, y1 - .36, y1 + .06, .05), HZ - .6, HZ - .06, b, "FRAME", .025)
            for x in (-.55, .55):
                bolt(x, y1 - .15, (HZ - .06) * b, (0, 0, b), .06)
            rod(g(0, y0 + .42, z), g(0, y1 - .75, z), .17, 14, "GLOW")
            for e in SIDES:
                y = m - .16 + e * (STEP / 2 - .62)
                rod(g(0, y - .16, z), g(0, y + .16, z), .25, 14, "STEEL")
                box(-.42, .42, y - .10, y + .10, *sorted(((HZ - .55) * b, (HZ - .22) * b)), "FRAME", .02)
            box(-.36, .36, m - .24, m - .04, *sorted(((HZ - .55) * b, (HZ - .06) * b)), "FRAME", .025)   # a strap half way
            for x, q, mat in ((-.55, .075, "STEEL"), (.52, .06, "RUBBER"), (.66, .05, "RUBBER")):
                rod(g(x, y0 - .1, (HZ - .4) * b), g(x, y1 + .1, (HZ - .4) * b), q, 8, mat)
        for a in SIDES:                                                   # the lattice faces
            for i in range(2):
                ya, yb = y1 - STEP / 2 * i, y1 - STEP / 2 * (i + 1)
                for flip in SIDES:
                    p, q = (HX - (.16 if flip > 0 else .30)) * a, .10
                    hull([g(p + dx, y + dy, z * flip) for dx in (-.06, .06) for dy in (-q, q) for y, z in ((ya, -PZ - .05), (yb, PZ + .05))], "FRAME", .015)
                box(*sorted(((HX - .34) * a, (HX - .08) * a)), ya - .15, ya + .09, -PZ - .02, PZ + .02, "FRAME", .02)
                box(*sorted(((HX - .10) * a, (HX - .045) * a)), (ya + yb) / 2 - .24, (ya + yb) / 2 + .24, -.24, .24, "STEEL", .015)
                bolt((HX - .045) * a, (ya + yb) / 2, 0, (a, 0, 0), .09)
    done("Column")


# ================================================================ the footing
def base():
    hull(plan(-.45, 6.4, 6.7, 1.9) + plan(.22, 6.4, 6.7, 1.9) + plan(.34, 6.28, 6.58, 1.86), "FRAME", .04)
    B, T = (.3, 5.75, 6.05, 1.7), (2.5, 3.75, 4.05, 1.05)                 # the armour's foot and top: height, half sizes, corner
    hull(plan(*B) + plan(*T), "CREAM", .06)
    hull(plan(2.46, 3.80, 4.10, 1.07) + plan(2.86, 3.80, 4.10, 1.07), "HAZARD", .02)
    hull(plan(2.8, 3.72, 4.02, 1.05) + plan(2.98, 3.62, 3.92, 1.0), "FRAME", .03)
    hull(plan(-9, 5.5, 5.8, 1.7) + plan(-.4, 5.5, 5.8, 1.7), "CONCRETE", .05)   # down into the bedrock
    slope = 2.0 / 2.2                                                     # how far in the armour goes for each metre up
    n = Vector((1, slope)).normalized()                                   # its faces' way out: (out, up)
    def on(face, sgn, u, y, lift):
        """A point on a sloping face, u along it, y up, lifted off it."""
        out = (B[1] if face == "x" else B[2]) - (y - B[0]) * slope + n.x * lift
        return g(out * sgn, y + n.y * lift, u) if face == "x" else g(u, y + n.y * lift, out * sgn)
    for face, wide in (("x", 6.05), ("z", 5.75)):
        for a in SIDES:
            way = (n.x * a, n.y, 0) if face == "x" else (0, n.y, n.x * a)
            hull([on(face, a, u, y, o) for o, k in ((-.05, 0), (.10, .05)) for u, y in eight(-1.25 + k, 1.25 - k, .78 + k, 2.06 - k, .25)], "CREAM", .02)
            for u in (-.98, .98):
                for y in (1.02, 1.82):
                    p = on(face, a, u, y, .09)
                    bolt(p[1], p[2], p[0], way, .08)
            for b in SIDES:                                               # the ribs that brace it, bolted down at their feet
                u = 2.35 * b
                def rib(points, w, mat, bevel=.04):
                    hull([(g(o * a, y, u + k * w) if face == "x" else g(u + k * w, y, o * a)) for o, y in points for k in SIDES], mat, bevel)
                foot = B[1] if face == "x" else B[2]
                rib([(foot - .5, .3), (foot + .62, .3), (foot + .62, .72), (foot - 1.35, 2.42), (foot - 1.75, 2.42)], .30, "FRAME")
                rib([(foot + .25, .84), (foot + .40, .96), (foot - .95, 2.12), (foot - 1.1, 2.0)], .12, "TRIM", .01)
                p = (foot + .46, .72)
                bolt(*((p[0] * a, p[1], u) if face == "x" else (u, p[1], p[0] * a)), (0, 1, 0), .13)
    for a in SIDES:                                                       # rock anchors at the corners: big threaded studs with nuts
        for b in SIDES:
            x, z = 5.15 * a, 5.45 * b
            for y0, y1, r, k, mat in ((.3, .52, .58, 18, "FRAME"), (.52, .82, .44, 6, "STEEL"), (.82, 1.05, .34, 6, "STEEL"), (1.05, 1.42, .19, 12, "STEEL")):
                rod(g(x, y0, z), g(x, y1, z), r, k, mat)
            for y in (1.14, 1.24, 1.34):
                rod(g(x, y, z), g(x, y + .04, z), .215, 12, "STEEL")
    # The sleeve the column slides into: a shoulder at each corner, a clamp round the top.
    o, i = .75, .05
    for a in SIDES:
        for b in SIDES:
            hull([g(x * a, y, z * b) for y, w in ((2.9, o), (3.7, o), (4.75, .30)) for x, z in ((1.05, HZ + w), (HX - HC + w * .5, HZ + w), (HX + w, HZ - HC + w * .5), (HX + w, 1.4), (HX + i, 1.4), (1.05, HZ + i))], "CREAM", .045)
            bolt(1.6 * a, 3.3, (HZ + o) * b, (0, 0, b), .09)
            bolt((HX + o) * a, 3.3, 1.95 * b, (a, 0, 0), .09)
    for a in SIDES:
        box(-1.1, 1.1, 2.9, 3.35, *sorted(((HZ + .02) * a, (HZ + .55) * a)), "FRAME", .04)   # what the conduits run down into
        side(eight(-.62, .62, 2.95, 4.35, .14), HZ - .3, HZ + .34, a, "FRAME", .04, .05)
        side([(-.36, 3.5), (.36, 3.5), (.36, 3.95), (-.36, 3.95)], HZ + .3, HZ + .352, a, "HAZARD", 0)
        rod(g(0, 4.3, (HZ - .02) * a), g(0, 4.62, (HZ - .27) * a), .24, 12, "STEEL")
        hull([g(x * a, y, z) for x in (HX + .02, HX + .45) for y, z in ((2.9, -1.45), (2.9, 1.45), (3.5, 1.45), (3.5, -1.45))], "FRAME", .04)
        for z in (-.8, 0, .8):
            bolt((HX + .45) * a, 3.22, z, (a, 0, 0), .08)
    done("Base")


# ================================================================ the end, on the bank
def end():
    collar(-CLR, 0, 1)
    deck(-BACK, -CLR, 3)
    for s in SIDES:
        box(-BACK + 1.0, -CLR + .1, LOW + .2, .2, *sorted(((ROAD + .1) * s, (BEAM - .3) * s)), "TRIM", 0)
        xs = [-BACK + 1.6, -8.2, -5.2, -CLR]
        for i, (a, b) in enumerate(zip(xs, xs[1:])):
            along(a + .025, b - .025, beam_section(s), "CREAM", .04)
            inner_face(a, b, s, i == 1)
            for x in (a + .35, b - .35):
                bolt(x, .26, BEAM * s, (0, 0, s))
        slats(-7.7, -5.7, -.9, 0, BEAM, s, 5)
        # A squat post where the road meets the land, sloping down to it, with a hazard plate.
        hull([g(x, y, z * s) for z in (ROAD - .15, BEAM + .25) for x, y in ((-BACK, LOW - .3), (-BACK, .35), (-BACK + .7, 1.45), (-BACK + 1.75, 1.45), (-BACK + 1.75, LOW - .3))], "CREAM", .06)
        hull([g(x, y, z * s) for z in (ROAD + .15, BEAM - .05) for x, y in ((-BACK + .85, 1.4), (-BACK + 1.6, 1.4), (-BACK + 1.6, 1.52), (-BACK + .85, 1.52))], "FRAME", .02)
        hull([g(x, y, z * s) for z in (ROAD - .10, ROAD - .19) for x, y in eight(-BACK + .55, -BACK + 1.6, .2, .95, .08)], "HAZARD", .01)
        z = (ROAD + BEAM) / 2 * s
        a, b = -BACK + 2.1, -CLR - .35
        tube([g(a, TOP - .1, z), g(a + .75, 1.78, z), g(a + 1.0, 1.85, z), g(b - 1.0, 1.85, z), g(b - .75, 1.78, z), g(b, TOP - .1, z)], .085, 10, "FRAME")
        rod(g(a + .5, 1.42, z), g(b - .5, 1.42, z), .05, 8, "STEEL")
        for i in range(3):
            x = a + 1.3 + (b - a - 2.6) * i / 2
            rod(g(x, TOP - .02, z), g(x, 1.85, z), .07, 8, "FRAME")
            box(x - .22, x + .22, TOP - .02, TOP + .07, z - .22, z + .22, "FRAME", .015)
    # The abutment: concrete in the bank, with an armoured face, ribs and a shelf for the span's collars.
    box(-BACK, -.5, -26, LOW, -OUT + .3, OUT - .3, "CONCRETE", .08)
    hull([g(x, y, z) for z in (-OUT, OUT) for x, y in ((-.6, -3.35), (1.1, -3.35), (1.1, -3.85), (.1, -4.7), (-.6, -4.7))], "FRAME", .05)
    for z in (-8.9, -3.0, 3.0, 8.9):
        hull([g(x, y, z + w) for w in (-.35, .35) for x, y in ((-.6, -4.5), (.95, -4.0), (.7, -5.2), (-.05, -7.6), (-.05, -12.5), (-.6, -12.5))], "FRAME", .04)
    for a, b in ((-8.5, -3.4), (-2.6, 2.6), (3.4, 8.5)):
        hull([g(x, y, z) for x, k in ((-.6, 0), (-.18, .12)) for z, y in eight(a + k, b - k, -11.6 + k, -4.9 - k, .5)], "CREAM", .05)
        for z in (a + .55, b - .55):
            for y in (-11.0, -5.5):
                bolt(-.18, y, z, (1, 0, 0), .11)
        hull([g(x, y, z) for x in (-.2, -.166) for z, y in ((a + .8, -6.1), (b - .8, -6.1), (b - .8, -6.5), (a + .8, -6.5))], "HAZARD", 0)
    done("End", False)


for make in (span, link, head, column, base, end):
    make()
kit.save("bridge.blend")
