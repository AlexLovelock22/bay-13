"""art/plate1.blend to plate5 -> parts/plates.glb: each electroplate whole, and its mirror image ("Plate3Left").

    blender -b --python tools/export_plates.py

They're in a file of their own, so adding to them doesn't mean making all of parts.glb again.
"""
import bpy, os
from mathutils import Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKINS = {1: "PLATEONESKIN", 2: "PLATETWOSKIN", 3: "PLATETHREESKIN", 4: "PLATEFOURSKIN", 5: "PLATEFIVESKIN"}    # as in RCModels
bpy.ops.wm.read_factory_settings(use_empty=True)
for tier, skin in SKINS.items():
    with bpy.data.libraries.load(os.path.join(ROOT, "art", "plate%d.blend" % tier)) as (_, wanted):
        wanted.objects = ["Plate%d" % tier, "OTHERPane%d" % tier]
    bpy.data.materials.new(skin)
    for o in wanted.objects:
        bpy.context.collection.objects.link(o)
        names = [s.material.name.split(".")[0] for s in o.material_slots]
        names = [n if n in ("GLOW", "PANE") else skin for n in names]
        kinds = sorted(set(names))
        slots = [kinds.index(names[p.material_index]) for p in o.data.polygons]
        o.data.materials.clear()
        for n in kinds:
            o.data.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
        o.data.polygons.foreach_set("material_index", slots)
    bpy.ops.object.select_all(action="DESELECT")
    for o in wanted.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = whole = wanted.objects[0]
    bpy.ops.object.join()
    whole.name = whole.data.name = "Plate%d" % tier
    left = bpy.data.objects.new("Plate%dLeft" % tier, whole.data.copy())
    left.data.name = left.name
    left.data.transform(Matrix.Diagonal((-1, 1, 1, 1)))
    left.data.flip_normals()
    bpy.context.collection.objects.link(left)
    for o in (whole, left):
        v = [x.co for x in o.data.vertices]
        print("PART", o.name, "from", [round(min(p[i] for p in v), 3) for i in range(3)], "to", [round(max(p[i] for p in v), 3) for i in range(3)],
              "tris", sum(len(p.vertices) - 2 for p in o.data.polygons), [m.name for m in o.data.materials])
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "parts", "plates.glb"), export_format="GLB", export_tangents=True)
print("PLATES DONE")
