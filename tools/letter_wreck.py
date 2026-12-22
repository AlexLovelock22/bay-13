"""Draws the wreck's name, to be painted along its sides -> maps/wreck/name.png. The ship was cut in two: a line for each half.

    blender -b --python tools/letter_wreck.py

Each line is 44 m along the ship by 8.25 m up, as in maps/wreck/hull.gdshader, which puts it on and wears it off.
"""
import bpy, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
white = bpy.data.materials.new("white")
white.diffuse_color = (1, 1, 1, 1)
fonts = os.path.join(os.environ["WINDIR"], "Fonts")


def text(words, x, y, tall, wide=None):
    c = bpy.data.curves.new("t", "FONT")
    c.body, c.font = words, bpy.data.fonts.load(os.path.join(fonts, "arialbd.ttf"), check_existing=True)
    c.align_x, c.size = "CENTER", tall / .716
    c.materials.append(white)
    o = bpy.data.objects.new("t", c)
    sc.collection.objects.link(o)
    bpy.context.view_layer.update()
    if wide:
        o.scale.x = wide / o.dimensions.x
    o.location = (x, y, 0)


def bar(x0, x1, y0, y1):
    me = bpy.data.meshes.new("b")
    me.from_pydata([(x0, y0, 0), (x1, y0, 0), (x1, y1, 0), (x0, y1, 0)], [], [(0, 1, 2, 3)])
    me.materials.append(white)
    sc.collection.objects.link(bpy.data.objects.new("b", me))


for words, y in (("THE LONG", 8.25), ("PATIENCE", 0)):
    text(words, 22, y + 2.0, 5.7, 32.5)
    bar(5.8, 25.5, y + .72, y + 1.12)
    text("BULK HAULER   REG LP-1147", 32.2, y + .58, .66)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.location = (22, 8.25, 10)
cam.data.type, cam.data.ortho_scale = "ORTHO", 44
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light, sc.display.shading.color_type = "FLAT", "MATERIAL"
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0, 0, 0)
sc.display.shading.background_type = "WORLD"
sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = 4096, 1536
sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "BW"
sc.render.filepath = os.path.join(ROOT, "maps", "wreck", "name.png")
bpy.ops.render.render(write_still=True)
