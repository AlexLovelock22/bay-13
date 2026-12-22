"""Takes the bridge kit from art/bridge.blend into the game -> maps/bridge/bridge.glb. Run after make_bridge.py and bake_bridge.py.

    blender -b art/bridge.blend --python tools/export_bridge.py

Each piece keeps one painted material, named after it (SPAN, LINK, HEAD, COLUMN, BASE, END: its baked textures), and the plain glowing
ones. Those kept as halves are made whole again here: the other half is the same one turned round, sharing its textures.
build/bridges.gd lines the pieces up. Doesn't change the .blend.
"""
import bpy, math, os
from mathutils import Matrix
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BARE = ("VOID", "LAMP", "WARM", "GLOW", "MESH", "GRIP")
MIDDLE = {"Span": 12.0, "Link": 6.0}                                                 # metres along: the rest turn round their own origin
made = []
for o in [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("OTHER_")]:
    skin = bpy.data.materials.new(o.name.upper())
    slots = [m.name for m in o.data.materials]
    names = [skin.name] + [n for n in slots if n in BARE]
    index = [names.index(slots[p.material_index]) if slots[p.material_index] in names else 0 for p in o.data.polygons]
    keep = [skin] + [bpy.data.materials[n] for n in names[1:]]
    o.data.materials.clear()
    for m in keep:
        o.data.materials.append(m)
    o.data.polygons.foreach_set("material_index", index)
    other = bpy.data.objects.get("OTHER_" + o.name)
    if other:
        half = o.copy()                                                   # turned round the piece's own middle
        half.data = o.data.copy()
        half.data.transform(Matrix.Translation((2 * MIDDLE.get(o.name, 0), 0, 0)) @ Matrix.Rotation(math.pi, 4, "Z"))
        bpy.context.scene.collection.objects.link(half)
        bpy.ops.object.select_all(action="DESELECT")
        half.select_set(True)
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.join()
    made.append(o)
bpy.ops.object.select_all(action="DESELECT")
for o in made:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "maps", "bridge", "bridge.glb"), use_selection=True, export_image_format="NONE", export_yup=True,
                          export_tangents=True)
print("EXPORTED", [o.name for o in made])
