"""art/tesla4.blend -> parts/tesla4.glb: tier 4's tesla blade whole, with an arm on both sides.

    blender -b --python tools/export_tesla4.py

It's in a file of its own, so changing it doesn't mean making all of parts.glb again. Tier 5's is in there.
"""
import bpy, math, os
from mathutils import Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIN = "TESLAFOURSKIN"                                                   # as in RCModels
OUTWARD = Matrix.Rotation(-math.pi / 2, 4, "X")                          # these are as in tools/make_parts.py
ARM = Matrix.Translation((1.000, -.800, 0)) @ Matrix.Rotation(math.radians(40.5), 4, "Z")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.data.materials.new(SKIN)
objs = []
for piece, pose in (("TeslaBody", OUTWARD), ("TeslaArm", OUTWARD @ ARM), ("TeslaArm", OUTWARD @ Matrix.Rotation(math.pi, 4, "Y") @ ARM)):
    with bpy.data.libraries.load(os.path.join(ROOT, "art", "tesla4.blend")) as (_, wanted):
        wanted.objects = [piece]
    o = wanted.objects[0]
    bpy.context.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target="MESH")                                # applies any modifiers
    o.data.transform(pose @ Matrix.LocRotScale(None, o.rotation_euler, o.scale))
    o.matrix_world = Matrix.Identity(4)
    names = [s.material.name.split(".")[0] for s in o.material_slots]
    names = [n if n in ("GLOW", "AMBER", "PLASMA") else SKIN for n in names]
    kinds = sorted(set(names))
    slots = [kinds.index(names[p.material_index]) for p in o.data.polygons]
    o.data.materials.clear()
    for n in kinds:
        m = bpy.data.materials.get(n) or bpy.data.materials.new(n)
        o.data.materials.append(m)
    o.data.polygons.foreach_set("material_index", slots)
    objs.append(o)
for o in objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = whole = objs[0]
bpy.ops.object.join()
whole.name = whole.data.name = "Tesla4Blade"
v = [x.co for x in whole.data.vertices]
print("PART", whole.name, "from", [round(min(p[i] for p in v), 3) for i in range(3)], "to", [round(max(p[i] for p in v), 3) for i in range(3)],
      "tris", sum(len(p.vertices) - 2 for p in whole.data.polygons), [m.name for m in whole.data.materials])
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "parts", "tesla4.glb"), export_format="GLB", export_tangents=True)
print("TESLA DONE")
