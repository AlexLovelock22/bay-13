"""Builds the Bay 13 room out of art/hangar.blend's pieces -> hangar/bay13.glb. Run after make_hangar.py and bake_hangar.py.

    blender -b art/hangar.blend --python tools/place_hangar.py

Also brings the build pad over from art/hangar_h4.glb. Doesn't change the .blend.
"""
import bpy, math, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FLOOR, HIGH, HALF, START = -.27, 14.2, 10.6, -17.5                        # in the game: floor and wall heights, and where the room starts
DOOR, PANEL = 7.2, 11.1
kinds = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
made = []
for kind, o in kinds.items():                                             # one painted material each, and the lamps' plain ones
    skin = bpy.data.materials.new(kind.upper())
    slots = [m.name for m in o.data.materials]
    names = [kind.upper()] + [n for n in slots if n in ("VOID", "LAMP", "WARM")]
    index = [names.index(slots[p.material_index]) if slots[p.material_index] in names else 0 for p in o.data.polygons]
    old = {n: bpy.data.materials[n] for n in names[1:]}
    o.data.materials.clear()
    for m in [skin] + list(old.values()):
        o.data.materials.append(m)
    o.data.polygons.foreach_set("material_index", index)


def place(kind, name, x, up, z, turn=0.0, tip=0.0):
    """x, up, z as in the game."""
    o = bpy.data.objects.new(name, kinds[kind].data)
    bpy.context.collection.objects.link(o)
    o.location = (x, -z, up)
    o.rotation_euler = (math.radians(tip), 0, math.radians(turn))
    made.append(o)


along = [(DOOR * .5, "DoorBay"), (DOOR + PANEL * .5, "PanelBay"), (DOOR * 1.5 + PANEL, "DoorBay"), (DOOR * 2 + PANEL * 1.5, "PanelBay")]
struts = [0, DOOR, DOOR + PANEL, DOOR * 2 + PANEL, (DOOR + PANEL) * 2]
END = START + struts[-1]
for side, x, turn in (("L", -HALF, 90), ("R", HALF, -90)):
    for i, (at, kind) in enumerate(along):
        place(kind, "%s_%s%d" % (kind, side, i), x, FLOOR, START + at, turn)
    for i, at in enumerate(struts):
        place("Strut", "Strut_%s%d" % (side, i), x, FLOOR, START + at, turn)
place("WindowEnd", "Window", 0, FLOOR, END + .04, 180)                    # a little back, clear of the ceiling's end beams
place("DoorEnd", "BlastDoor", 0, FLOOR, START - .04)
for i in range(2):
    place("Ceiling", "Ceiling_%d" % i, 0, FLOOR + HIGH, START + i * (DOOR + PANEL), 0, 90)


def flat(name, mat, rects, up, tile=4.5):
    """Rectangles on the floor (x0, x1, z0, z1), textured by the metre."""
    v, f, uv = [], [], []
    for x0, x1, z0, z1 in rects:
        f.append(range(len(v), len(v) + 4))
        v += [(x0, -z1, up), (x1, -z1, up), (x1, -z0, up), (x0, -z0, up)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    layer = me.uv_layers.new(name="UVMap")
    for loop in me.loops:
        p = v[loop.vertex_index]
        layer.data[loop.index].uv = (p[0] / tile, p[1] / tile)
    me.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    made.append(o)


E, P, Q = HALF + .1, 6.3, 6.3                                            # the room's edge, and the hole for the pad's frame
flat("Floor", "FLOOR", [(-E, E, START - .1, -Q), (-E, E, Q, END + .1), (-E, -P, -Q, Q), (P, E, -Q, Q)], FLOOR)

before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "art", "hangar_h4.glb"))
for o in set(bpy.data.objects) - before:
    if "BuildArea" in o.name:
        o.matrix_world.translation.x += -9.56
        o.matrix_world.translation.y += 7.06
        o.matrix_world.translation.z += -1.93
        made.append(o)
bpy.ops.object.select_all(action="DESELECT")
for o in made:
    o.select_set(True)
if not os.environ.get("LOOK"):
    os.makedirs(os.path.join(ROOT, "hangar"), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "hangar", "bay13.glb"), use_selection=True, export_image_format="NONE", export_yup=True, export_tangents=False)
    print("PLACED", len(made))
