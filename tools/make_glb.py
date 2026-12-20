"""h4_full.blend -> art/hangar_h4.glb, which place_hangar.py takes the build pad from. Reuses RC26's export_hangar.py; nothing in RC26 is changed.

    blender -b "<RC26>/SourceArt/Hangar/Preview/h4_full.blend" --python tools/make_glb.py

After editing h4.blend, first run RC26's make_h4_full.py to rebuild h4_full.blend.
"""
import bpy, bmesh, os, tempfile

PROJECT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXPORTER = os.path.join(os.path.dirname(os.path.dirname(bpy.data.filepath)), "export_hangar.py")
FBX = os.path.join(tempfile.gettempdir(), "hangar_h4.fbx")
MIDDLE_X = 9.56      # the room's mirror plane


def match_halves(bm):
    """The exporter thickens open shells by 10 cm along their normals, and Blender guesses which way those point. It can
    guess differently for the two mirrored halves (it buried the light slots of one window pillar), so make each
    shell right of the middle match its twin on the left."""
    from mathutils import Vector
    seen, shells = set(), []
    for start in bm.faces:
        if start in seen:
            continue
        shell, todo = [], [start]
        seen.add(start)
        while todo:
            f = todo.pop()
            shell.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        todo.append(g)
        if any(e.is_boundary for f in shell for e in f.edges):
            area = sum(f.calc_area() for f in shell)
            centre = sum((f.calc_center_median() * f.calc_area() for f in shell), Vector()) / max(area, 1e-9)
            facing = sum((f.normal * f.calc_area() for f in shell), Vector())
            shells.append((centre, facing, shell))
    mirror = lambda v, about: Vector((2 * about - v.x, v.y, v.z))
    for centre, facing, shell in shells:
        if centre.x < MIDDLE_X + 0.01:
            continue
        twins = [t for t in shells if (mirror(t[0], MIDDLE_X) - centre).length < 0.01 and len(t[2]) == len(shell)]
        if twins and mirror(twins[0][1], 0).dot(facing) < 0:
            bmesh.ops.reverse_faces(bm, faces=shell)
            print("GLB turned round a mirrored shell of", len(shell), "faces")


src = open(EXPORTER, encoding="utf-8").read()
for old, new in (("    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)\n", "    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)\n    match_halves(bm)\n"),
                 ("\nTILE = 2.0", "\nOUT = %r\nTILE = 2.0" % FBX)):
    assert src.count(old) == 1, "export_hangar.py has changed: can't find " + repr(old)
    src = src.replace(old, new)
exec(compile(src, EXPORTER, "exec"), {"__file__": EXPORTER, "__name__": "export", "match_halves": match_halves})

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=FBX)
bpy.ops.export_scene.gltf(filepath=os.path.join(PROJECT, "art", "hangar_h4.glb"), export_format="GLB", export_apply=True)
os.remove(FBX)
print("GLB DONE", len(bpy.data.objects), "objects")
