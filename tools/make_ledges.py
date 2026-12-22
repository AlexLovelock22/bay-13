"""Makes the breaker's yard's ledges of rock: rocks/ledge_0-2.glb and art/ledges.blend.

    blender -b --python tools/make_ledges.py          (REPLACES them)

Beds of stone, one on another, each cracked across into blocks and set back from the one under it. About 15 m long and 8 deep, 2 to
3 m high, and 2 m more go down into the ground. The front's towards y here, -z in the game. Red in their vertex colours is how open it
is there; the stone itself is maps/canyon_rock.gdshader's, with `hewn`.
"""
import bpy, bmesh, math, os, random
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bpy.ops.wm.read_factory_settings(use_empty=True)
stone = bpy.data.materials.new("STONE")


def block(all_, r, lo, hi, tilt):
    """One block, between two corners: its edges broken off here and there, its faces a bit rough."""
    size, middle = Vector(hi) - Vector(lo), (Vector(hi) + Vector(lo)) / 2
    bm = bmesh.new()
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                c = Vector((sx * size.x, sy * size.y, sz * size.z)) / 2 + Vector((r.uniform(-.12, .12), r.uniform(-.12, .12), r.uniform(-.04, .04)))
                for i in range(3):                                        # three points round each corner, so it's cut off, some more than others
                    q = c.copy()
                    q[i] -= (sx, sy, sz)[i] * r.choice((.06, .1, .16, .45)) * min(1, size[i])
                    bm.verts.new(q)
    hull = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=.03, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.045, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for long in (2.2, 1.2):
        bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > long], cuts=1)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
    turn = Matrix.Rotation(r.uniform(-.04, .04), 3, "Z") @ Matrix.Rotation(tilt, 3, "X")
    bm.normal_update()
    off = Vector((r.uniform(0, 90), r.uniform(0, 90), 0))
    moved = []
    for v in bm.verts:
        q = v.co * .8 + off
        moved.append(v.co + v.normal * (noise.noise(q) * .12 + noise.noise(q * 3.1) * .05))
    for v, co in zip(bm.verts, moved):
        v.co = turn @ co + middle
    me = bpy.data.meshes.new("b")
    bm.to_mesh(me)
    bm.free()
    all_.from_mesh(me)


def ledge(i):
    r = random.Random(50 + i)
    bm = bmesh.new()
    z, front, back = -2.0, 4.0, -4.6
    left, right = -7.4, 7.4
    for bed, tall in enumerate((2.0,) + ((1.25, .8, 1.1), (1.5, 1.35), (.9, 1.3))[i]):
        x = left
        block(bm, r, (left + 1, back + .5, z), (right - 1, front - 1.6, z + tall - .1), 0)  # behind the cracks
        while x < right - .6:
            wide = min(r.uniform(2.2, 6.0), right - x)
            if right - x - wide < 1.6:
                wide = right - x
            f = front + r.uniform(-.7, .4)
            y = f - r.uniform(2.6, 4.2)
            top = z + tall + r.uniform(-.14, .08)
            block(bm, r, (x + .02, y, z - .05), (x + wide - .02, f, top), r.uniform(-.025, .025))
            block(bm, r, (x + .02, back + r.uniform(-.5, .5), z - .05), (x + wide - .02, y - .03, top + r.uniform(-.1, .05)), 0)
            x += wide
        z += tall
        front -= r.uniform(.5, 1.7)
        if r.random() < .5:                                               # the next stops short at one end or the other
            left += r.uniform(1.5, 4.5)
        else:
            right -= r.uniform(1.5, 4.5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    tree = BVHTree.FromBMesh(bm)
    layer = bm.verts.layers.float_color.new("Col")
    ways = [Vector((math.cos(k * 2.4) * math.sqrt(1 - t * t), math.sin(k * 2.4) * math.sqrt(1 - t * t), t)) for k in range(24) for t in [(k + .5) / 24]]
    bm.normal_update()
    for v in bm.verts:
        turn = Vector((0, 0, 1)).rotation_difference(v.normal)
        shut = sum(1 for w in ways if tree.ray_cast(v.co + v.normal * .03, turn @ w, 1.8)[0])
        open_ = 1 - shut / len(ways)
        v[layer] = (open_, open_, open_, 1)
    me = bpy.data.meshes.new("ledge_%d" % i)
    bm.to_mesh(me)
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(24))
    me.color_attributes.active_color_index = 0
    me.color_attributes.render_color_index = 0
    me.materials.append(stone)
    o = bpy.data.objects.new(me.name, me)
    bpy.context.collection.objects.link(o)
    print("LEDGE", i, len(me.polygons), "triangles, high", round(max(v.co.z for v in me.vertices), 2), flush=True)
    return o


for i in range(3):
    o = ledge(i)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "rocks", o.name + ".glb"), use_selection=True, export_yup=True, export_vertex_color="ACTIVE", export_materials="PLACEHOLDER")
    o.location.x = i * 20
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "art", "ledges.blend"), compress=True)
