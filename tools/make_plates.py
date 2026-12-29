"""Builds an electroplate from scratch -> art/plate1.blend (EP-01, the squat one), plate2 (EP-02, the curl), plate3 (EP-03, the elbow),
plate4 (EP-04, the taper) or plate5 (EP-05, the spike).

    blender -b --python tools/make_plates.py -- 3                      the model (REPLACES art/plate3.blend). Or 1, 2, 4, 5
    blender -b art/plate3.blend --python tools/bake_part.py -- plate3  its textures -> parts/plate3_*.png
    blender -b --python tools/export_plates.py                         all of them, left and right -> parts/plates.glb

A plate is drawn laid flat, in blocks: along it, and up it from the crease between its flat top and its sloped side. Then it's folded at its
creases, so its rim is the same width everywhere. Its corners, creases and rim are all rounded. SHAPES and ROUND are in build/electroplate.gd too, for the game: they have to agree.
The flat top's underneath is one block above whatever it's fixed to, so blocks fit under it, and wedges under its slope. Its mount fills that
block. The pane is an object of its own, as it isn't baked: its UVs are metres on the flat plate, for build/plate_pane.gdshader.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_kit
from part_kit import *

TIER = int(sys.argv[sys.argv.index("--") + 1])
R2 = math.sqrt(2)                                                        # how long a side is that goes one out and one down
UP = math.sqrt(4.25)                                                     # and two out and half a one up
# The outline, and the creases: how far up the flat plate, how far across that really is, and how far down
SHAPES = {
    1: ([(0, -R2), (2.5, -R2), (2.5, 1.5), (1.5, 1.5), (0, 0)], [(-R2, -1, 1), (0, 0, 0), (1.5, 1.5, 0)]),
    2: ([(0, -R2 - 2), (1, -R2 - 2), (3, -R2), (3, .4), (2.4, 1), (0, 1)], [(-R2 - 2, -1, 3), (-R2, -1, 1), (0, 0, 0), (1, 1, 0)]),
    3: ([(0, .5 - R2), (.5, -R2), (5.4, -R2), (6, .6 - R2), (6, 0), (5, 1), (3, 1), (2, 2), (0, 2)], [(-R2, -1, 1), (0, 0, 0), (2, 2, 0)]),
    4: ([(-1, .4 - R2), (-.6, -R2), (4.4, -R2), (5, .6 - R2), (5, 1), (1, 2), (-1, 2)], [(-R2, -1, 1), (0, 0, 0), (2, 2, 0)]),
    5: ([(0, .4 - R2), (.4, -R2), (9, -R2), (4, 0), (2, UP), (0, UP)], [(-R2, -1, 1), (0, 0, 0), (UP, 2, -.5)]),
}
MOUNT = (1.5, .5)                                                        # the middle of the block it's fixed by
ROUND, MOST = .6, .5                                                     # how round its corners are, and how far along an edge that can start
BEND = .55                                                               # and its creases, underneath
THICK, RIM, STEP, GAP = .25, .17, .05, .012                              # in blocks. GAP keeps two that meet from flickering
outline, folds = SHAPES[TIER]
CELL = .5


def leans():
    """Each stretch's way up the plate, as (across, up)."""
    return [Vector((b[1] - a[1], a[2] - b[2])).normalized() for a, b in zip(folds, folds[1:])]


WAYS = leans()
# Each crease between two stretches: how far up the flat plate it is, how sharply it turns, and how far either side of it the bend goes
CREASES = [(folds[i + 1][0], a.angle(b), BEND * math.tan(a.angle(b) / 2), a) for i, (a, b) in enumerate(zip(WAYS, WAYS[1:]))]
CUTS = [up - half + 2 * half * k / n for up, turn, half, _ in CREASES for n in [math.ceil(math.degrees(turn) / 9.5)] for k in range(n + 1)]


def place(along, up, deep):
    """A spot on the flat plate, `deep` out from its underneath, once it's folded: (forward, side, up) in metres."""
    for (crease, turn, half, way), (_, across, down) in zip(CREASES, folds[1:]):
        if abs(up - crease) < half:                                      # on the bend
            a = turn * (up - crease + half) / (2 * half)
            out = Vector((-way.y, way.x))
            middle = Vector((across, -down)) - way * half - out * BEND
            p = middle + (out * math.cos(a) + way * math.sin(a)) * (BEND + deep)
            break
    else:
        k = 0
        while k < len(folds) - 2 and up > folds[k + 1][0]:
            k += 1
        w = WAYS[k]
        p = Vector((folds[k][1], -folds[k][2])) + w * (up - folds[k][0]) + Vector((-w.y, w.x)) * deep
    return (along - MOUNT[0]) * CELL, -(p.x - MOUNT[1]) * CELL, (p.y + .5) * CELL


def inset(points, by):
    """The outline drawn in by the same amount on every side."""
    lines = []
    for i in range(len(points)):
        a, b = Vector(points[i]), Vector(points[(i + 1) % len(points)])
        d = (b - a).normalized()
        lines.append((a + Vector((-d.y, d.x)) * by, d))
    out = []
    for i in range(len(points)):
        (p, d), (q, e) = lines[i - 1], lines[i]
        t = ((q - p).x * e.y - (q - p).y * e.x) / (d.x * e.y - d.y * e.x)
        out.append(tuple(p + d * t))
    return out


def rounded(by):
    """The outline drawn in by that much, with its corners rounded. It always has as many points, so two of them can be joined up."""
    sharp, points, n = inset(outline, by), [], len(outline)
    for i in range(n):
        def turning(ps):
            a, b, c = Vector(ps[i - 1]), Vector(ps[i]), Vector(ps[(i + 1) % n])
            d, e = (b - a).normalized(), (c - b).normalized()
            return d, e, math.atan2(d.x * e.y - d.y * e.x, d.dot(e)), min((b - a).length, (c - b).length)
        _, _, turn, short = turning(outline)
        side, half = math.copysign(1, turn), math.tan(abs(turn) / 2)
        r = min(ROUND, MOST / half, .42 * short / half)
        d, e, _, short = turning(sharp)
        r = min(max(r - by * side, .03), .48 * short / half)
        start = Vector(sharp[i]) - d * r * half
        middle = start + Vector((-d.y, d.x)) * r * side
        steps = max(2, math.ceil(math.degrees(abs(turn)) / 14))
        for k in range(steps + 1):
            a = turn * k / steps
            v = (start - middle)
            points.append((middle.x + v.x * math.cos(a) - v.y * math.sin(a), middle.y + v.x * math.sin(a) + v.y * math.cos(a)))
    return points


def bend(bm):
    """Cuts something flat where the creases go, and folds it."""
    for up in CUTS:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=(0, up, 0), plane_no=(0, 1, 0))


def outwards(o):
    """Blender sometimes takes these for inside out, with their inside corners."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    if bm.calc_volume(signed=True) < 0:
        o.data.flip_normals()
    bm.free()
    soften(o, 32)


def folded(face, low, high, mat, bevel):
    """A solid from a flat face, a list of (along, up)."""
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new((*p, low)) for p in face])
    for v in bmesh.ops.extrude_face_region(bm, geom=[f])["geom"]:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z = high
    bend(bm)
    for v in bm.verts:
        v.co = at(place(*v.co))
    outwards(add(bm, mat, bevel))


def round_it(profile, mat):
    """A border all the way round: its cross-section is a loop of (how far in from the outline, how far out from underneath)."""
    bm = bmesh.new()
    rings = [[bm.verts.new((*p, deep)) for p in rounded(by)] for by, deep in profile]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:] + rings[:1]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bend(bm)
    for v in bm.verts:
        v.co = at(place(*v.co))
    outwards(add(bm, mat))


def arc(by, deep, r, start, steps):
    """A quarter circle of a cross-section."""
    return [(by + r * math.cos(math.radians(start - 90 * k / steps)), deep + r * math.sin(math.radians(start - 90 * k / steps))) for k in range(steps + 1)]


edge = inset(outline, GAP)
IN = GAP + RIM
round_it(arc(GAP + .075, .095, .075, 270, 3) + arc(GAP + .095, THICK - .095, .095, 180, 4) + arc(IN - .035, THICK - .035, .035, 90, 2) + [(IN, .02)], "HULL")   # the rim, the same width all the way round
round_it([(IN - .02, .05), (IN - .02, THICK - .055), (IN + STEP, THICK - .055), (IN + STEP, .05)], "FRAME")   # a dark step down to the pane
folded(rounded(GAP + .06), .055, .11, "FRAME", 0)                        # its back
round_it([(GAP + .08, .01), (GAP + .08, .07), (GAP + .22, .07), (GAP + .22, .01)], "TRIM")   # and ribs on that: round the edge, and out from the mount

# Ribs along the plate and across it, through the mount, as far as it goes
def reach(fixed, along):
    """From where to where the plate is, on a line through it."""
    ins, hits = inset(edge, .12), []
    for i in range(len(ins)):
        a, b = ins[i], ins[(i + 1) % len(ins)]
        p, q = (a[1], b[1]) if along else (a[0], b[0])
        if (p - fixed) * (q - fixed) < 0:
            t = (fixed - p) / (q - p)
            hits.append((a[0] + (b[0] - a[0]) * t) if along else (a[1] + (b[1] - a[1]) * t))
    return min(hits), max(hits)


for side in (-.24, .24):
    a, b = reach(MOUNT[1] + side, True)
    folded([(a, MOUNT[1] + side - .06), (b, MOUNT[1] + side - .06), (b, MOUNT[1] + side + .06), (a, MOUNT[1] + side + .06)], 0, .07, "FRAME", .004)
a, b = reach(MOUNT[0], False)
folded([(MOUNT[0] - .09, a), (MOUNT[0] + .09, a), (MOUNT[0] + .09, b), (MOUNT[0] - .09, b)], .005, .072, "FRAME", .004)

# The mount, in the block between: a bolted foot, a post, and four branches holding up a head
def block(half0, half1, u0, u1, mat, bevel=.005):
    hull([(a * h, b * h, u) for h, u in ((half0, u0), (half1, u1)) for a in (-1, 1) for b in (-1, 1)], mat, bevel)


block(.215, .200, -.250, -.215, "STEEL")
block(.165, .115, -.215, -.165, "FRAME")
block(.092, .092, -.170, .200, "FRAME", .012)
block(.118, .118, -.060, .035, "HULL", .010)                             # a painted collar
block(.120, .205, .165, .215, "FRAME")
lean = (folds[-2][2] - folds[-1][2]) / (folds[-1][1] - folds[-2][1])                                        # its head is a wedge where the top leans up
hull([(a * .215, s, u) for a in (-1, 1) for s in (-.215, .215) for u in (.215, .252 + lean * (MOUNT[1] * CELL - s))], "STEEL", .005)
for a in (-1, 1):
    for b in (-1, 1):
        rod((a * .080, b * .080, -.110), (a * .178, b * .178, .200), .024, 8, "STEEL")
        stud((a * .165, b * .165, -.213), (0, 0, 1), .021, .012, "STEEL", 6, True)
for f, s in ((1, 0), (-1, 0), (0, 1), (0, -1)):                          # a small light on each side, set into the post
    for size, out, mat in ((.034, .095, "TRIM"), (.020, .0965, "GLOW")):
        hull([(f * r + s * w, s * r + f * w, u) for r in (.080, out) for w in (-size, size) for u in (.085 - size * .45, .085 + size * .45)], mat, 0)
finish("Plate%d" % TIER, (0, 0, 0))

# The pane: one sheet, folded
bm = bmesh.new()
bm.faces.new([bm.verts.new((*p, 0)) for p in rounded(IN + STEP - .01)])
bend(bm)
bmesh.ops.triangulate(bm, faces=bm.faces)
uv = bm.loops.layers.uv.new("UVMap")
for f in bm.faces:
    for l in f.loops:
        l[uv].uv = (l.vert.co.x * CELL, l.vert.co.y * CELL)
for v in bm.verts:
    v.co = at(place(v.co.x, v.co.y, THICK - .095))
bm.normal_update()
if sum(f.normal.z * f.calc_area() for f in bm.faces) < 0:
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
for f in bm.faces:
    f.smooth = True
me = bpy.data.meshes.new("PANE")
bm.to_mesh(me)
bm.free()
mats["PANE"] = bpy.data.materials.new("PANE")
mats["PANE"].use_nodes = True
mats["PANE"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.01, .11, .26, 1)
me.materials.append(mats["PANE"])
bpy.context.collection.objects.link(bpy.data.objects.new("OTHERPane%d" % TIER, me))
save("plate%d.blend" % TIER)
