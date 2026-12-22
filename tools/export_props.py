"""Takes the yard's small things from art/props.blend into the game -> maps/props/props.glb. Run after make_props.py.

    blender -b art/props.blend --python tools/export_props.py

Each has one painted material, named after its textures, and perhaps VOID (plain dark) and GLOW. The drums and the pallet share one
set of textures, and are put together here into the pallet of drums and the spill; each drum's own colour goes on its corners.
Doesn't change the .blend.
"""
import bpy, math, os
import numpy as np
from mathutils import Matrix, Vector
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(os.path.join(ROOT, "maps", "props"), exist_ok=True)
RED, OCHRE, BLUE, PALE = (.27, .062, .038), (.46, .245, .045), (.105, .16, .205), (.60, .585, .54)
base = (.60, .585, .54)                                                   # what HULL's baked as
made = []
BIGGER = {"Container": 3.5, "ContainerOpen": 3.5, "Tank": 2.8}              # and the drums and pallet: 2. As in build/props.gd


def plain(o, skin):
    kinds = {"VOID": 1, "GLOW": 2}
    index = [kinds.get(o.data.materials[p.material_index].name, 0) for p in o.data.polygons]
    o.data.materials.clear()
    for name in (skin, "VOID", "GLOW"):
        o.data.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    o.data.polygons.foreach_set("material_index", index)


def tint(o, color):
    layer = o.data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    c = [color[i] / base[i] * .75 for i in range(3)]                      # .75, so nothing's over 1. The shader undoes it
    layer.data.foreach_set("color", np.tile(np.array([*c, 1], dtype=np.float32), len(o.data.loops)))
    o.data.color_attributes.active_color = layer


for name in ("Container", "ContainerOpen", "Tank"):
    o = bpy.data.objects[name]
    plain(o, name.upper())
    tint(o, base)
    made.append(o)

whole = bpy.data.objects["Drums"]
plain(whole, "DRUMS")
def part(x):
    """One of the things modelled side by side, on its own."""
    o = whole.copy()
    o.data = whole.data.copy()
    bpy.context.scene.collection.objects.link(o)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if abs(v.co.x - x) > .95], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.data.transform(Matrix.Translation((-x, 0, 0)))
    return o


good, beaten, pallet = part(-2), part(0), part(2)
def put(of, x, y, z, turn, color, tip=0.0):
    """x, y, z as in the game. Tipped over, it lies along the ground, pointing where it's turned to."""
    o = of.copy()
    o.data = of.data.copy()
    bpy.context.scene.collection.objects.link(o)
    o.data.transform(Matrix.Translation((x, -z, y)) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Rotation(math.radians(tip), 4, "Y") @ Matrix.Rotation(math.radians(turn * 2.3), 4, "Z"))
    tint(o, color)
    return o


def together(name, things):
    bpy.ops.object.select_all(action="DESELECT")
    for o in things:
        o.select_set(True)
    bpy.context.view_layer.objects.active = things[0]
    if len(things) > 1:
        bpy.ops.object.join()
    things[0].name = things[0].data.name = name
    made.append(things[0])


R, TOP = .326, .155                                                       # a drum's widest, and the pallet's top
together("Drum", [put(good, 0, 0, 0, 0, base)])
together("DrumBeaten", [put(beaten, 0, 0, 0, 0, base)])
together("Pallet", [put(pallet, 0, 0, 0, 0, base)])
together("DrumPallet", [put(pallet, 0, 0, 0, 0, base), put(good, -.37, TOP, .36, 20, RED), put(good, .35, TOP, .38, -35, OCHRE), put(beaten, .37, TOP, -.35, 70, RED),
                        put(good, -.34, TOP, -.37, 160, OCHRE), put(good, .02, TOP + .95, .02, 115, BLUE)])
together("DrumSpill", [put(good, -.62, 0, -.30, 15, RED), put(good, .06, 0, -.52, 80, OCHRE), put(beaten, -.42, 0, .42, -60, OCHRE),
                       put(beaten, .34, R, .52, 24, RED, 90), put(good, .72, R, -.62, -52, PALE, 90)])
bpy.ops.object.select_all(action="DESELECT")
for o in made:
    o.data.transform(Matrix.Scale(BIGGER.get(o.name, 2.0), 4))
    o.location = (0, 0, 0)
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "maps", "props", "props.glb"), use_selection=True, export_image_format="NONE", export_yup=True, export_tangents=True,
                          export_vertex_color="ACTIVE")
for o in made:
    v = np.array([c.co for c in o.data.vertices])
    print("EXPORTED", o.name, "triangles", sum(len(p.vertices) - 2 for p in o.data.polygons), "size x y z", np.round((v.max(0) - v.min(0))[[0, 2, 1]], 2))
