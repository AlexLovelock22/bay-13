"""The boulders the test area's rock piles are made of -> rocks/boulder_*.glb, with rocks/boulder_*_shape.png: which way the stone
faces (as the whole boulder sees it, Godot's axes) and, in alpha, how open it is.

    blender -b --python tools/make_rocks.py -- 0 3        (or nothing, for all of them)
    blender -b --python tools/make_rocks.py -- cliffs 0 3 (the tall rocks for building maps, -> rocks/cliff_*.glb)

Each is a block cut by planes, then broken into facets and cracks in great detail. What the game draws is a much plainer version
with that detail baked on. They're about 2 metres across: RCArena._pile makes them bigger and stacks them."""
import bmesh, bpy, math, os, sys
import numpy as np
from mathutils import Matrix, Vector

SIZES = [(1.25, 1.0, .80), (1.0, .95, .95), (1.4, .9, .75), (1.05, 1.1, .85), (1.2, 1.15, .7), (.95, 1.2, 1.0)] # half of each, about
TRIANGLES = 360
QUICK = "quick" in sys.argv
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "rocks")


def rolls(cell, seed, n):
    """n random numbers for each cell of a grid."""
    h = (cell[:, 0] * 73856093) ^ (cell[:, 1] * 19349663) ^ (cell[:, 2] * 83492791) ^ (seed * 26544357 + 977)
    out = []
    for _ in range(n + 2):
        h = (h * 1664525 + 1013904223) & 0xffffffff
        h ^= h >> 15
        out.append(h / 2 ** 32)
    return np.stack(out[2:], 1)


def smooth_noise(p, seed):
    base = np.floor(p).astype(np.int64)
    f = p - base
    f = f * f * (3 - 2 * f)
    out = np.zeros(len(p))
    for i in range(8):
        o = np.array([i & 1, i >> 1 & 1, i >> 2 & 1])
        out += np.prod(np.where(o, f, 1 - f), 1) * rolls(base + o, seed, 1)[:, 0]
    return out * 2 - 1


def facets(p, size, seed):
    """Broken stone: every cell is a flat face of its own tilt and depth. Returns depth (in cells) and how near a crack it is."""
    q = p / size
    q = q + .28 * np.stack([smooth_noise(q * 1.3 + 7 * i, seed + i) for i in range(3)], 1)
    base = np.floor(q).astype(np.int64)
    near, second, depth = np.full(len(p), 9.), np.full(len(p), 9.), np.zeros(len(p))
    for i in range(27):
        cell = base + np.array([i % 3 - 1, i // 3 % 3 - 1, i // 9 - 1])
        r = rolls(cell, seed + 50, 7)
        off = q - cell - r[:, :3]
        d = np.sqrt((off ** 2).sum(1))
        value = (r[:, 6] - .5) + ((r[:, 3:6] - .5) * 1.5 * off).sum(1)
        closer = d < near
        second = np.where(closer, near, np.minimum(second, d))
        depth = np.where(closer, value, depth)
        near = np.where(closer, d, near)
    return depth, np.exp(-((second - near) / .07) ** 2)


def block(planes, reach):
    """What's left of a big cube behind all the planes (a point on each, and which way is out)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=reach * 2)
    for at, out in planes:
        cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=out, clear_outer=True)
        edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.edgeloop_fill(bm, edges=edges)
    return bm


def boulder_planes(rng, middle, size, taper=(-.22, .42), lean=.12, chips=(.35, 1.1), box=False):
    """An angular lump: a nearly flat top, sheer sides, and corners knocked off. Taper is how far the sides lean in, lean
    how far the top tips, chips how steeply up the corners knocked off face: low, and the top stays level. A box has
    four square sides, so it shows a flat face instead of a point."""
    middle, size = Vector(middle), Vector(size)
    planes = [(middle + Vector((0, 0, size.z)), Vector((rng.normal(0, lean), rng.normal(0, lean), 1)))]
    planes.append((middle - Vector((0, 0, size.z)), Vector((0, 0, -1))))
    sides = 4 if box else rng.integers(5, 8)
    start = 0 if box else rng.uniform(0, math.tau)
    for i in range(sides):
        a = start + (i + rng.uniform(-.28, .28) * (.12 if box else 1)) * math.tau / sides
        out = Vector((math.cos(a), math.sin(a), rng.uniform(*taper)))
        planes.append((middle + Vector((math.cos(a) * size.x, math.sin(a) * size.y, 0)) * rng.uniform(.94 if box else .78, 1), out))
    for i in range(9):
        a, up = rng.uniform(0, math.tau), rng.uniform(*chips)
        out = Vector((math.cos(a), math.sin(a), up)).normalized()
        far = sum((abs(out[k]) * size[k]) ** 1.6 for k in range(3)) ** (1 / 1.6)
        planes.append((middle + out * far * rng.uniform(.80, .97), out))
    return planes


def object_of(bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def use(ob):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def modify(ob, kind, **values):
    use(ob)
    m = ob.modifiers.new("m", kind)
    for key, value in values.items():
        setattr(m, key, value)
    bpy.ops.object.modifier_apply(modifier=m.name)


def carve(ob, seed, sizes, calm):
    """Pushes the stone in and out. calm(points, normals) is how much, 0 to 1."""
    me = ob.data
    n = len(me.vertices)
    p, out = np.empty(n * 3), np.empty(n * 3)
    me.vertices.foreach_get("co", p)
    me.vertices.foreach_get("normal", out)
    p, out = p.reshape(-1, 3), out.reshape(-1, 3)
    turn = np.array(Matrix.Rotation(.35 + seed, 3, "Z") @ Matrix.Rotation(.3, 3, "X"))
    laid = (p @ turn) * np.array([1, 1, 1.5])                               # wider than they're thick, in beds at a slight tilt
    push = np.zeros(n)
    for i, (size, deep, crack) in enumerate(sizes):
        depth, cracks = facets(laid, size, seed * 10 + i * 3)
        push += depth * deep - cracks * crack
    push += smooth_noise(p / sizes[-1][0] * 3, seed) * sizes[-1][1] * .12
    p = p + out * (push * calm(p, out))[:, None]
    me.vertices.foreach_set("co", p.ravel())
    me.update()


def finish(fine, name, triangles, pixels, reach, shade, grow=1.0):
    """The plainer version, with the fine one's shape baked on."""
    plain = fine.copy()
    plain.data = fine.data.copy()
    plain.name = plain.data.name = name
    bpy.context.collection.objects.link(plain)
    modify(plain, "TRIANGULATE")
    modify(plain, "DECIMATE", ratio=triangles * 1.05 / len(plain.data.polygons), use_collapse_triangulate=True)
    plain.data.shade_smooth()
    fine.data.shade_smooth()
    use(plain)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.004)
    bpy.ops.object.mode_set(mode="OBJECT")

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.world = scene.world or bpy.data.worlds.new("w")
    scene.world.light_settings.distance = shade
    bake = scene.render.bake
    bake.use_selected_to_active, bake.cage_extrusion, bake.max_ray_distance, bake.margin = True, reach, reach * 2.5, 12
    look = bpy.data.materials.new(name)
    look.use_nodes = True
    plain.data.materials.clear()
    plain.data.materials.append(look)
    node = look.node_tree.nodes.new("ShaderNodeTexImage")
    look.node_tree.nodes.active = node
    baked = {}
    for kind, samples in (("NORMAL", 4), ("AO", 8 if QUICK else 40)):
        node.image = bpy.data.images.new(name + kind, pixels, pixels, float_buffer=True, is_data=True)
        scene.cycles.samples = samples
        fine.select_set(True)
        if kind == "NORMAL":
            bpy.ops.object.bake(type=kind, normal_space="OBJECT", normal_r="POS_X", normal_g="POS_Z", normal_b="NEG_Y")
        else:
            bpy.ops.object.bake(type=kind)
        baked[kind] = np.array(node.image.pixels[:], np.float32).reshape(-1, 4)
    baked["NORMAL"][:, 3] = np.where(baked["AO"][:, 0] < .02, .5, baked["AO"][:, 0]) # nothing is quite black: that's a ray that missed
    image = bpy.data.images.new(name + "_shape", pixels, pixels, alpha=True, is_data=True)
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(baked["NORMAL"].ravel())
    image.filepath_raw, image.file_format = os.path.join(OUT, name + "_shape.png"), "PNG"
    image.save()
    plain.data.materials.clear()
    use(plain)
    if grow != 1.0: # baked small, so the cracks are the same size as a boulder's, then grown
        plain.data.transform(Matrix.Scale(grow, 4))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_materials="NONE")
    print("ROCK %s: %d fine -> %d triangles" % (name, len(fine.data.polygons) * 2, len(plain.data.polygons)), flush=True)


def boulder(i):
    rng = np.random.default_rng(300 + i)
    fine = object_of(block(boulder_planes(rng, (0, 0, 0), SIZES[i]), 5), "fine")
    modify(fine, "REMESH", mode="VOXEL", voxel_size=.022 if QUICK else .013)
    carve(fine, 70 + i, [(1.0, .20, .012), (.36, .055, .004), (.12, .013, 0)], lambda p, out: 1 - .5 * np.clip((out[:, 2] - .85) / .1, 0, 1))
    finish(fine, "boulder_%d" % i, TRIANGLES, 512 if QUICK else 1024, .2, .8)


# The tall rocks maps are built from: placed, turned, scaled and overlapped into cliffs. Half of each (across, deep, tall)
# while it's made, how far its sides lean in, and how far its top tips. They're made boulder-sized and grown by CLIFF_GROW.
CLIFFS = [((1.5, .55, 2.2), (-.05, .25), .12),   # 0: a slab, wide and thin
          ((.6, .6, 2.6), (.15, .45), .10),      # 1: a spire
          ((1.3, 1.1, 1.5), (-.1, .35), .10),    # 2: a chunky block
          ((2.2, .9, .8), (-.15, .3), .06),      # 3: a long low ledge
          ((1.0, .9, 2.4), (0, .3), .10),        # 4: a tower
          ((2.0, .7, 1.9), (-.05, .3), .15),     # 5: a wide face
          ((.9, .7, 2.2), (.05, .4), .45),       # 6: a fang, its top tipped over
          ((2.0, 1.0, 3.6), (-.03, .06), .02, (-.35, .02), True),  # 7: a wall, wide and tall with a level top, for cliff faces
          ((1.6, 1.4, 3.0), (-.03, .08), .02, (-.35, .02), True)]  # 8: a mesa, chunky with a level top
CLIFF_GROW = 4.0


def cliff(i):
    size, taper, lean = CLIFFS[i][:3]
    chips = CLIFFS[i][3] if len(CLIFFS[i]) > 3 else (.35, 1.1)
    box = len(CLIFFS[i]) > 4 and CLIFFS[i][4]
    rng = np.random.default_rng(900 + i)
    fine = object_of(block(boulder_planes(rng, (0, 0, size[2]), size, taper, lean, chips, box), 6), "fine") # its foot at 0
    modify(fine, "REMESH", mode="VOXEL", voxel_size=.024 if QUICK else .015)
    carve(fine, 90 + i, [(1.0, .20, .012), (.36, .055, .004), (.12, .013, 0)], lambda p, out: 1 - .5 * np.clip((out[:, 2] - .85) / .1, 0, 1))
    finish(fine, "cliff_%d" % i, 1600, 512 if QUICK else 1024, .2, .8, CLIFF_GROW)


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
wanted = [int(a) for a in args if a.isdigit()]
making = cliff if "cliffs" in args else boulder
for i in wanted or range(len(CLIFFS if "cliffs" in args else SIZES)):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    making(i)
