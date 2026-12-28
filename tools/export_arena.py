"""Takes Battle Arena's tower and reactor from art/arena.blend into the game -> maps/props/arena.glb. Run after make_arena.py.

    blender -b art/arena.blend --python tools/export_arena.py

Each piece is on its own, as big as it is in the game, with two materials: its paint, named after its textures, and GLOW, which build/cells.gd makes its
team's colour. Doesn't change the .blend.
"""
import bmesh, bpy, os, sys
import numpy as np
from mathutils import Matrix
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SMALLER, APART = 3.0, 60.0                                                # as in make_arena.py
PIECES = {"FusionTower": ["TowerFoot", "TowerArm", "TowerDish"], "Reactor": ["ReactorFoot", "ReactorNeck", "ReactorArm", "ReactorCap", "ReactorDish", "ReactorRing", "ReactorAxle"]}
made = []
for whole, names in PIECES.items():
    o = bpy.data.objects[whole]
    glow = [o.data.materials[p.material_index].name == "GLOW" for p in o.data.polygons]
    o.data.materials.clear()
    for name in (whole.upper(), "GLOW"):
        o.data.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    o.data.polygons.foreach_set("material_index", [int(g) for g in glow])
    o.data.transform(Matrix.Scale(SMALLER, 4))
    layer = o.data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")  # as export_props.py's: .75, which the shader undoes
    layer.data.foreach_set("color", np.tile(np.array([.75, .75, .75, 1], dtype=np.float32), len(o.data.loops)))
    o.data.color_attributes.active_color = layer
    for i, name in enumerate(names):
        part = o.copy()
        part.data = o.data.copy()
        bpy.context.scene.collection.objects.link(part)
        bm = bmesh.new()
        bm.from_mesh(part.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if abs(v.co.x - i * APART) > APART / 2], context="VERTS")
        bm.to_mesh(part.data)
        bm.free()
        part.data.transform(Matrix.Translation((-i * APART, 0, 0)))
        part.name = part.data.name = name
        made.append(part)
bpy.ops.object.select_all(action="DESELECT")
for o in made:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "maps", "props", "arena.glb"), use_selection=True, export_image_format="NONE", export_yup=True, export_tangents=True,
                          export_vertex_color="ACTIVE")
for o in made:
    print("EXPORTED", o.name, "triangles", sum(len(p.vertices) - 2 for p in o.data.polygons))
