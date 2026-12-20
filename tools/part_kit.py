"""The modelling kit the weapons are built with (make_plasma.py, make_smg.py). Runs inside Blender.

Everything is given as (forward, side, up) in metres, `lift` above the object's origin; `side` parts are mirrored.
Material names decide the look: bake_part.py paints them.
"""
import bpy, bmesh, math, os
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bpy.ops.wm.read_factory_settings(use_empty=True)
# HULL and SHELL take the robot's colour.
LOOK = {"HULL": (.62, .60, .55), "SHELL": (.62, .60, .55), "FRAME": (.09, .095, .10), "STEEL": (.20, .20, .20), "TRIM": (.02, .021, .023),
        "RUBBER": (.025, .025, .025), "LEATHER": (.065, .047, .036), "HAZARD": (.6, .35, .03), "BRONZE": (.17, .095, .05), "GLOW": (0, .55, .75), "AMBER": (1, .4, .05), "PLASMA": (0, .25, .5)}
mats = {}
for name, color in LOOK.items():
    m = mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    if name in ("GLOW", "AMBER", "PLASMA"):
        b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = (*color, 1), 1.5
pieces = []
lift = 0.0


def at(p):
    return Vector((p[1], -p[0], p[2] + lift))


def add(bm, mat, bevel=0.0, segments=1, smooth=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel:
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(12)]
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=segments, profile=.5, affect="EDGES", clamp_overlap=True)
    me = bpy.data.meshes.new(mat)
    for f in bm.faces:
        f.smooth = smooth
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mats[mat])
    o = bpy.data.objects.new(mat, me)
    bpy.context.collection.objects.link(o)
    pieces.append(o)
    return o


def flip(points):
    return [(f, -s, u) for f, s, u in points]


def hull(points, mat, bevel=.006, side=False):
    """The solid wrapped round some points."""
    for ps in ([points, flip(points)] if side else [points]):
        bm = bmesh.new()
        for p in ps:
            bm.verts.new(at(p))
        bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(2), verts=bm.verts, edges=bm.edges)
        add(bm, mat, bevel)


def plate(outer, s_out, inner, s_in, mat, bevel=.007):
    """A side armour plate: an outline (forward, up) near the body, and a smaller one further out."""
    hull([(f, s_out, u) for f, u in outer] + [(f, s_in, u) for f, u in inner], mat, bevel, True)


def box(f, s, u, size, mat, bevel=.004, side=False):
    hull([(f + a * size[0] / 2, s + b * size[1] / 2, u + c * size[2] / 2) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)], mat, bevel, side)


def lathe(profile, n, mat, closed=False, bevel=0.0, turn=0.0, smooth=True, place=None, sides=(1,)):
    """A profile of (along, radius) spun round the barrel's axis, or round wherever `place(along, x, y)` puts it."""
    place = place or (lambda a, x, y: (a, x, y))
    for k in sides:
        bm = bmesh.new()
        rings = []
        for f, r in profile:
            spots = [(r * math.sin(turn + i * math.tau / n), r * math.cos(turn + i * math.tau / n)) for i in range(n if r > 1e-5 else 1)]
            rings.append([bm.verts.new(at(place(f * k, x, y))) for x, y in spots])
        for a, b in list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else []):
            for i in range(n):
                j = (i + 1) % n
                if len(a) == 1:
                    bm.faces.new((a[0], b[i], b[j]))
                elif len(b) == 1:
                    bm.faces.new((a[i], a[j], b[0]))
                else:
                    bm.faces.new((a[i], a[j], b[j], b[i]))
        o = add(bm, mat, bevel)
        if smooth:
            soften(o)
    return o


def soften(o, angle=33):
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.set_sharp_from_angle(angle=math.radians(angle))


def across(f, u, profile, n, mat, bevel=0.0):
    """Spun round a sideways axis at (f, u), on both sides: the pivots. Profile: (side, radius)."""
    lathe(profile, n, mat, False, bevel, 0, True, lambda a, x, y: (f + x, a, u + y), (1, -1))


def post(f, s, profile, n, mat, bevel=0.0, turn=0.0, smooth=True):
    """Spun round an upright axis. Profile: (up, radius)."""
    return lathe(profile, n, mat, False, bevel, turn, smooth, lambda a, x, y: (f + x, s + y, a))


def cut(o, cutters):
    """Takes the pieces made by cutters() out of o."""
    global pieces
    keep, pieces = pieces, []
    cutters()
    for c in pieces:
        m = o.modifiers.new("cut", "BOOLEAN")
        m.object, m.solver = c, "EXACT"
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.data.objects.remove(c)
    pieces = keep


def rod(a, b, r, n, mat, side=False, r2=None):
    for p, q in ([(a, b), flip([a, b])] if side else [(a, b)]):
        tube([p, q], r, n, mat, r2)


def tube(path, r, n, mat, r2=None):
    bm = bmesh.new()
    ps = [at(p) for p in path]
    rings = []
    x = None
    for i, p in enumerate(ps):
        along = (ps[min(i + 1, len(ps) - 1)] - ps[max(i - 1, 0)]).normalized()
        x = (along.cross(Vector((0, 0, 1)) if abs(along.z) < .9 else Vector((1, 0, 0))) if x is None else x - along * x.dot(along)).normalized()
        y = along.cross(x)
        rr = r if r2 is None else r + (r2 - r) * i / (len(ps) - 1)
        rings.append([bm.verts.new(p + (x * math.cos(k * math.tau / n) + y * math.sin(k * math.tau / n)) * rr) for k in range(n)])
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    o = add(bm, mat)
    for p in o.data.polygons:
        p.use_smooth = len(p.vertices) == 4
    o.data.set_sharp_from_angle(angle=math.radians(40))


def curve(points, steps=5):
    """A smooth line through some points."""
    ps = [Vector(p) for p in points]
    ps = [ps[0] * 2 - ps[1]] + ps + [ps[-1] * 2 - ps[-2]]
    out = []
    for i in range(1, len(ps) - 2):
        a, b, c, d = ps[i - 1:i + 3]
        for k in range(steps):
            t = k / steps
            out.append(tuple(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out + [tuple(ps[-2])]


def claw(angle, sections, mat="HULL", bevel=.008):
    """Armour lying along the barrel at an angle round it. Sections: forward, inner and outer radius, half width inside and out."""
    sn, cs = math.sin(math.radians(angle)), math.cos(math.radians(angle))
    points = []
    for f, r0, r1, w0, w1 in sections:
        for r, w in ((r0, w0), (r1, w1)):
            for k in (-1, 1):
                points.append((f, sn * r + cs * k * w, cs * r - sn * k * w))
    hull(points, mat, bevel)


def finish(name, place):
    global pieces
    bpy.ops.object.select_all(action="DESELECT")
    for o in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    o.location = place
    v = [x.co for x in o.data.vertices]
    print("MADE", name, "from", [round(min(p[i] for p in v), 3) for i in range(3)], "to", [round(max(p[i] for p in v), 3) for i in range(3)],
          "tris", sum(len(p.vertices) - 2 for p in o.data.polygons))
    pieces = []


def window(angle, f0, f1, half, r0, r1, corner, mat="TRIM"):
    """A block through the barrel's wall with its corners cut off."""
    sn, cs = math.sin(math.radians(angle)), math.cos(math.radians(angle))
    hull([(f, sn * r + cs * w, cs * r - sn * w) for r in (r0, r1)
          for f, w in ((f0 + corner, -half), (f1 - corner, -half), (f1, -half + corner), (f1, half - corner), (f1 - corner, half), (f0 + corner, half), (f0, half - corner), (f0, -half + corner))], mat, 0)


def top(sections, f):
    """How far out a claw's face is at f. It's wrapped round its sections, so the face spans any dips between them."""
    return max(a[2] + (b[2] - a[2]) * (f - a[0]) / (b[0] - a[0]) for a in sections for b in sections if a[0] >= f >= b[0] and a[0] > b[0])


def bolt(f, s, u, r=.007, h=.005, side=True):
    for k in ((1, -1) if side else (1,)):
        lathe([(0, r), (h * .7, r), (h, r * .7), (h, 0)], 6, "STEEL", place=lambda a, x, y: (f + x, s * k + a * k, u + y), smooth=False)


# ---------------------------------------------------------------- things fixed onto a surface
def face_at(start, way):
    """Where a line from `start` going `way` first meets what's been built: a spot on_face() can put things on."""
    a, b = at(start), at(Vector(start) + Vector(way))
    hits = [BVHTree.FromPolygons([v.co for v in o.data.vertices], [p.vertices for p in o.data.polygons]).ray_cast(a, (b - a).normalized()) for o in pieces]
    spot, n, _, _ = min((h for h in hits if h[0]), key=lambda h: h[3])
    along = Vector((0, -1, 0))
    along = (along - n * along.dot(n)).normalized()
    return spot, along, n.cross(along), n


def on_face(face, x0, x1, y0, y1, z0, z1, mat, bevel=0.0, corner=0.0, side=True):
    """A block on a face: x forward along it, y across it, z out of it, with its corners cut off."""
    spot, along, across, n = face
    c = corner
    flat = [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]
    for k in ((1, -1) if side else (1,)):
        bm = bmesh.new()
        for z in (z0, z1):
            for x, y in flat:
                p = spot + along * x + across * y + n * z
                bm.verts.new((p.x * k, p.y, p.z))
        bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(2), verts=bm.verts, edges=bm.edges)
        add(bm, mat, bevel)


def vent(face, length, width, bars, mat="STEEL", side=True, rim=.012, across=False):
    """A framed opening with bars in it: a grille, or lights if the bars are AMBER."""
    l, w = length / 2, width / 2
    on_face(face, -l, l, -w, w, -.02, rim, "FRAME", .003, .012, side)
    l, w = l - .012, w - .011
    on_face(face, -l, l, -w, w, -.01, rim + .0012, "TRIM", 0, .006, side)
    size = (w if across else l) * 2
    step = size / bars
    for i in range(bars):
        a = -size / 2 + step * (i + .22)
        b = a + step * .56
        if across:
            on_face(face, -l + .006, l - .006, a, b, 0, rim + .004, mat, 0, 0, side)
        else:
            on_face(face, a, b, -w + .005, w - .005, 0, rim + .004, mat, 0, 0, side)


def mesh(bm, mat, bevel=0.0, sharp=22, drop=()):
    """Like the kit's add(), but only softens real corners, and leaves out the faces in `drop` (never seen)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in drop:
        f.material_index = 1
    if bevel:
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and not any(f.material_index for f in e.link_faces) and e.calc_face_angle(0) > math.radians(sharp)]
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, profile=.5, affect="EDGES", clamp_overlap=True)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index], context="FACES")
    me = bpy.data.meshes.new(mat)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mats[mat])
    o = bpy.data.objects.new(mat, me)
    bpy.context.collection.objects.link(o)
    pieces.append(o)
    soften(o, 30)
    return o


def sheet(top, bottom, mat, bevel=.004, open_bottom=True):
    """A solid between two grids of points."""
    bm = bmesh.new()
    a, b = ([[bm.verts.new(at(p)) for p in row] for row in g] for g in (top, bottom))
    drop, n, m = [], len(a) - 1, len(a[0]) - 1
    for i in range(n):
        for j in range(m):
            bm.faces.new((a[i][j], a[i + 1][j], a[i + 1][j + 1], a[i][j + 1]))
            f = bm.faces.new((b[i][j], b[i][j + 1], b[i + 1][j + 1], b[i + 1][j]))
            if open_bottom:
                drop.append(f)
        for j in (0, m):
            bm.faces.new((a[i][j], b[i][j], b[i + 1][j], a[i + 1][j]))
    for i in (0, n):
        for j in range(m):
            bm.faces.new((a[i][j], a[i][j + 1], b[i][j + 1], b[i][j]))
    return mesh(bm, mat, bevel, 22, drop)


def stud(p, n, r=.011, h=.006, mat="STEEL", sides=6, socket=False):
    """A bolt's head standing on p, pointing along n."""
    p, n = Vector(p), Vector(n).normalized()
    x = n.orthogonal().normalized()
    y = n.cross(x)
    rings = [(0 - .004, r), (h, r * .85), (h, r * .45), (h * .3, r * .45)] if socket else [(0 - .004, r), (h * .65, r), (h, r * .78)]
    bm = bmesh.new()
    loops = [[bm.verts.new(at(p + n * a + (x * math.cos(k * math.tau / sides) + y * math.sin(k * math.tau / sides)) * q)) for k in range(sides)] for a, q in rings]
    for a, b in zip(loops, loops[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    bm.faces.new(loops[-1])
    bottom = bm.faces.new(loops[0][::-1])
    mesh(bm, mat, 0, 22, [bottom])


def save(name):
    os.makedirs(os.path.join(ROOT, "art"), exist_ok=True)
    open(os.path.join(ROOT, "art", ".gdignore"), "w").close()            # so Godot doesn't import the .blend itself
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "art", name), compress=True)
    print("SAVED", name)
