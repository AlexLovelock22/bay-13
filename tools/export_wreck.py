"""Takes the wreck kit from art/wreck.blend into the game -> maps/wreck/wreck.glb, or wreck_parts from its own. Run after make_wreck.py
or make_wreck_parts.py.

    blender -b art/wreck.blend --python tools/export_wreck.py
    blender -b art/wreck_parts.blend --python tools/export_wreck.py
    blender -b art/wreck_engine.blend --python tools/export_wreck.py
    blender -b art/wreck_bow.blend --python tools/export_wreck.py
    blender -b art/wreck_crane.blend --python tools/export_wreck.py
    blender -b art/wreck_cargo.blend --python tools/export_wreck.py
    blender -b art/wreck_scrap.blend --python tools/export_wreck.py

Each piece keeps one painted material, named after it (INSIDE, MOUNT...: its baked textures), and VOID, the plain dark
between its plates, and some RED or LIT: lamps.
All but Torn are one side of the ship only: the game turns them round for the other. Doesn't change the .blend.
"""
import bpy, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(os.path.join(ROOT, "maps", "wreck"), exist_ok=True)
made = []
for o in [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("OTHER_") and o.name not in ("Parts", "Crane", "Cargo", "Scrap")]:       # those are made one by one from it
    plain = ["VOID", "RED", "LIT"]
    which = [plain.index(m.name) + 1 if m.name in plain else 0 for m in o.data.materials]
    index = [which[p.material_index] for p in o.data.polygons]
    o.data.materials.clear()
    o.data.materials.append(bpy.data.materials.new(o.name.upper()))
    for name in plain:
        o.data.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    o.data.polygons.foreach_set("material_index", index)
    made.append(o)
bpy.ops.object.select_all(action="DESELECT")
for o in made:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "maps", "wreck", os.path.basename(bpy.data.filepath).replace(".blend", ".glb")), use_selection=True, export_image_format="NONE", export_yup=True, export_tangents=True)
print("EXPORTED", [o.name for o in made])
