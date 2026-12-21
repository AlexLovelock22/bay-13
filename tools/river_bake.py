"""Step 1 of making the river map from the Meshy model: run in Blender, it looks straight down on the model and writes
what it sees, albedo.png (2048 x 2048, flat colours), and how high it is, height512.bin (512 x 512 little-endian floats,
rows from the top of the picture down, -1 where nothing was hit). Step 2 is tools/river_from_meshy.py.

  blender -b --python tools/river_bake.py -- <the model's .glb> <folder to write to>
"""
import bpy, mathutils, os, struct, sys
from mathutils.bvhtree import BVHTree

model, out = sys.argv[sys.argv.index("--") + 1:][:2]
HALF = 0.952  # the model is a square, this far either side of the middle
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=model)
mesh = [o for o in bpy.data.objects if o.type == 'MESH'][0]

scene = bpy.context.scene
scene.render.engine = 'BLENDER_WORKBENCH'
scene.display.shading.light = 'FLAT'
scene.display.shading.color_type = 'TEXTURE'
scene.view_settings.view_transform = 'Standard'
scene.render.resolution_x = scene.render.resolution_y = 2048
camera = bpy.data.cameras.new("look")
camera.type = 'ORTHO'
camera.ortho_scale = HALF * 2
holder = bpy.data.objects.new("look", camera)
scene.collection.objects.link(holder)
scene.camera = holder
holder.location = (0, 0, 5)
scene.render.filepath = os.path.join(out, "albedo.png")
bpy.ops.render.render(write_still=True)

tree = BVHTree.FromObject(mesh, bpy.context.evaluated_depsgraph_get())
N = 512
heights = []
for j in range(N):
    for i in range(N):
        x = -HALF + (i + 0.5) * 2 * HALF / N
        y = HALF - (j + 0.5) * 2 * HALF / N
        hit = tree.ray_cast(mathutils.Vector((x, y, 1.0)), mathutils.Vector((0, 0, -1)))
        heights.append(hit[0].z if hit[0] else -1.0)
with open(os.path.join(out, "height512.bin"), "wb") as f:
    f.write(struct.pack("<%df" % len(heights), *heights))
