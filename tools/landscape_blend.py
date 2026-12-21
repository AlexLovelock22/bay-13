"""Makes art/maps/landscape.blend: ground to sculpt whose material places itself. Flat ground is grass, steep ground is
rock, ground by the water is sand, and paths are painted on. It comes with a sample: a river, two cliffs and a path.
    blender -b --factory-startup --python tools/landscape_blend.py -- [picture.png]
It won't write over a landscape.blend that's already there. Textures go by place in the world, so everything wearing the
material lines up: the ground, and the cliff rocks standing in it."""
import math, os, random, sys
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "maps", "landscape.blend")
SIZE, STEP = 256, 1.0      # metres across, and between points
TOP, CLIFF = 14.0, 72.0    # how high the plateaus are, and how far from the river their edges are
if os.path.exists(OUT):
    sys.exit("LANDSCAPE already there, not touched: " + OUT)

bpy.ops.wm.read_factory_settings()
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob)
scene = bpy.context.scene


# ---- the material ----

class Nodes:
    """Short ways to add nodes. Anything passed in is a socket to link or a plain value."""
    def __init__(self, tree):
        self.tree = tree

    def add(self, kind, inputs=(), out=0, **values):
        node = self.tree.nodes.new(kind)
        for k, v in values.items():
            setattr(node, k, v)
        for k, v in dict(inputs).items():
            if isinstance(v, bpy.types.NodeSocket):
                self.tree.links.new(v, node.inputs[k])
            else:
                node.inputs[k].default_value = v
        return node.outputs[out]

    def math(self, op, a, b=0.0, clamp=False):
        return self.add("ShaderNodeMath", {0: a, 1: b}, operation=op, use_clamp=clamp)

    def ramp(self, value, low, high):
        return self.add("ShaderNodeMapRange", {0: value, 1: low, 2: high, 3: 0.0, 4: 1.0}, interpolation_type="SMOOTHSTEP")

    def mix(self, how_much, a, b, blend="MIX"):
        return self.add("ShaderNodeMix", {0: how_much, 6: a, 7: b}, out=2, data_type="RGBA", blend_type=blend)

    def mixf(self, how_much, a, b):
        return self.add("ShaderNodeMix", {0: how_much, 2: a, 3: b}, data_type="FLOAT")

    def scaled(self, vector, by):
        return self.add("ShaderNodeVectorMath", {0: vector, "Scale": by}, operation="SCALE")

    def noise(self, at, scale, detail=3.0):
        return self.add("ShaderNodeTexNoise", {"Vector": at, "Scale": scale, "Detail": detail})

    def picture(self, image, at, scale):
        """The picture from three sides, by the world's axes. Blender's own box projection goes by the object's, which
        smears it on anything that's been turned."""
        if not hasattr(self, "sides"):
            x, y, z = self.split(self.add("ShaderNodeNewGeometry", out="Normal"))
            x, y, z = (self.math("POWER", self.math("ABSOLUTE", v), 5.0) for v in (x, y, z))
            total = self.math("ADD", self.math("ADD", x, y), z)
            self.sides = (self.math("DIVIDE", x, total), self.math("DIVIDE", y, total))
            self.across = self.split(at)
        x, y, z = self.across
        seen = []
        for u, v in ((y, z), (x, z), (x, y)):
            node = self.tree.nodes.new("ShaderNodeTexImage")
            node.image = image
            self.tree.links.new(self.scaled(self.add("ShaderNodeCombineXYZ", {0: u, 1: v}), scale), node.inputs[0])
            seen.append(node.outputs)
        wx, wy = self.sides
        wy_rest = self.math("DIVIDE", wy, self.math("MAXIMUM", self.math("SUBTRACT", 1.0, wx), .0001), clamp=True)
        return (self.mix(wx, self.mix(wy_rest, seen[2]["Color"], seen[1]["Color"]), seen[0]["Color"]),
                self.mixf(wx, self.mixf(wy_rest, seen[2]["Alpha"], seen[1]["Alpha"]), seen[0]["Alpha"]))

    def split(self, vector):
        node = self.tree.nodes.new("ShaderNodeSeparateXYZ")
        self.tree.links.new(vector, node.inputs[0])
        return node.outputs


def texture(name):
    image = bpy.data.images.load(os.path.join(ROOT, "maps", "textures", name))
    image.alpha_mode = "CHANNEL_PACKED" # its alpha is how high the surface is
    return image


def landscape():
    """The blend itself, as a node group, so the ground and every rock share one copy."""
    g = bpy.data.node_groups.new("Landscape", "ShaderNodeTree")
    g.interface.new_socket("Normal", in_out="INPUT", socket_type="NodeSocketVector")
    g.interface.new_socket("Open", in_out="INPUT", socket_type="NodeSocketFloat").default_value = 1.0
    g.interface.new_socket("Shader", in_out="OUTPUT", socket_type="NodeSocketShader")
    n = Nodes(g)
    into = g.nodes.new("NodeGroupInput")
    normal, opened = into.outputs[0], into.outputs[1]
    at = n.add("ShaderNodeNewGeometry", out="Position")
    height = n.split(at)[2]
    up = n.split(normal)[2]
    paint = n.split(n.add("ShaderNodeVertexColor", layer_name="Paint"))

    stone = texture("rock023_alb_ht.png")
    grass_rgb, grass_h = n.picture(texture("ground037_alb_ht.png"), at, .22)
    rock_rgb, rock_h = n.picture(stone, at, .13)
    rock_far, _ = n.picture(stone, at, .031)
    patches = n.ramp(n.noise(at, .035), .35, .65)
    grain = n.noise(at, 5.0, 6.0)
    ragged = n.math("SUBTRACT", n.noise(at, .45, 5.0), .5)
    grey = n.add("ShaderNodeRGBToBW", {0: grass_rgb})

    # What each is like.
    light = n.math("MULTIPLY", grey, 5.0)
    grass = n.mix(1.0, n.mix(patches, (.052, .105, .020, 1), (.105, .135, .034, 1)), n.add("ShaderNodeCombineColor", {0: light, 1: light, 2: light}), "MULTIPLY")
    grass = n.mix(.25, grass, grass_rgb)
    rock = n.mix(.55, rock_rgb, rock_far, "OVERLAY")
    dirt = n.mix(grain, (.085, .058, .035, 1), (.25, .175, .11, 1))
    sand = n.mix(grain, (.36, .27, .155, 1), (.56, .45, .29, 1))

    # Where each goes. Edges are broken up by the noise and by the grass's own height, so they're never a clean line.
    broken = n.math("ADD", n.math("MULTIPLY", ragged, .5), n.math("MULTIPLY", n.math("SUBTRACT", grass_h, .5), .35))
    def painted(amount):
        return n.ramp(n.math("ADD", amount, n.math("MULTIPLY", broken, n.math("MULTIPLY", n.ramp(amount, 0.0, .3), 2.4))), .25, .70)
    is_dirt = painted(paint[0])
    by_water = n.math("SUBTRACT", 1.0, n.ramp(n.math("ADD", height, n.math("MULTIPLY", ragged, 2.2)), .9, 1.9))
    is_sand = n.math("MAXIMUM", painted(paint[1]), by_water)
    steep = n.math("SUBTRACT", 1.0, n.ramp(n.math("ADD", up, n.math("MULTIPLY", broken, .30)), .70, .82))
    is_rock = n.math("MAXIMUM", steep, painted(paint[2]))

    color = n.mix(is_rock, n.mix(is_sand, n.mix(is_dirt, grass, dirt), sand), rock)
    wet = n.math("SUBTRACT", 1.0, n.ramp(height, -.1, .35))
    color = n.mix(n.math("MULTIPLY", wet, .5), color, (0.03, .03, .025, 1))
    shade = n.mixf(n.ramp(opened, .15, .85), .35, 1.0)
    color = n.mix(1.0, color, n.add("ShaderNodeCombineColor", {0: shade, 1: shade, 2: shade}), "MULTIPLY")

    fine = n.mixf(is_sand, n.mixf(is_dirt, grass_h, n.math("MULTIPLY", grain, .7)), n.math("MULTIPLY", grain, .3))
    bumps = n.add("ShaderNodeBump", {"Strength": .55, "Distance": .25, "Height": n.mixf(is_rock, fine, n.math("MULTIPLY", rock_h, 1.6)), "Normal": normal})
    shader = n.add("ShaderNodeBsdfPrincipled", {"Base Color": color, "Roughness": n.mixf(wet, .92, .45), "Normal": bumps, "Specular IOR Level": .25})
    g.links.new(shader, g.nodes.new("NodeGroupOutput").inputs[0])
    return g


def material(name, group, shape=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    n = Nodes(m.node_tree)
    opened = 1.0
    if shape: # which way the stone faces, from the picture baked for Godot: its y is up and its z is our -y
        node = m.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(shape)
        node.image.colorspace_settings.name = "Non-Color"
        node.image.alpha_mode = "CHANNEL_PACKED"
        opened = node.outputs["Alpha"]
        baked = n.add("ShaderNodeVectorMath", {0: node.outputs["Color"], 1: (2, 2, 2), 2: (-1, -1, -1)}, operation="MULTIPLY_ADD")
        x, y, z = n.split(baked)
        turned = n.add("ShaderNodeCombineXYZ", {0: x, 1: n.math("MULTIPLY", z, -1.0), 2: y})
        turned = n.add("ShaderNodeVectorTransform", {0: turned}, vector_type="NORMAL", convert_from="OBJECT", convert_to="WORLD")
        normal = n.add("ShaderNodeVectorMath", {0: turned}, operation="NORMALIZE")
    else:
        normal = n.add("ShaderNodeNewGeometry", out="Normal")
    node = m.node_tree.nodes.new("ShaderNodeGroup")
    node.node_tree = group
    m.node_tree.links.new(normal, node.inputs[0])
    if shape:
        m.node_tree.links.new(opened, node.inputs[1])
    m.node_tree.links.new(node.outputs[0], m.node_tree.nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return m


group = landscape()

# ---- the ground ----

def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)


def lumps(x, y, size, seed=0):
    return noise.fractal(Vector((x / size, y / size, seed)), 1.0, 2.0, 3)


def shape(x, y):
    """How high the ground is, and how much dirt is painted there. Left and right are the same."""
    x = abs(x)
    bank = 22 + 5 * lumps(0, y, 60, 3)
    low = -1.5 + 1.5 * smooth(bank - 9, bank, x) + 3.0 * smooth(bank, bank + 20, x)
    low += .9 * lumps(x, y, 26) * smooth(bank, bank + 14, x)
    edge = CLIFF + 3 * lumps(0, y, 45, 7)
    high = TOP + 1.2 * lumps(x, y, 34, 5) * smooth(edge + 8, edge + 26, x)
    ground = low + (high - low) * smooth(edge - 2, edge + 2, x)
    middle = 5 * lumps(x, 0, 40, 11) # the path wanders
    ramp = low + (high - low) * smooth(44, 98, x)
    ground = ramp + (ground - ramp) * smooth(9, 14, abs(y - middle))
    dirt = (1 - smooth(1.5, 6.5, abs(y - middle))) * smooth(bank + 3, bank + 9, x)
    return ground, dirt


count = int(SIZE / STEP) + 1
places = [((i - (count - 1) / 2) * STEP, (j - (count - 1) / 2) * STEP) for j in range(count) for i in range(count)]
made = [shape(x, y) for x, y in places]
faces = [(j * count + i, j * count + i + 1, (j + 1) * count + i + 1, (j + 1) * count + i) for j in range(count - 1) for i in range(count - 1)]
mesh = bpy.data.meshes.new("Ground")
mesh.from_pydata([(x, y, h) for (x, y), (h, _) in zip(places, made)], [], faces)
mesh.shade_smooth()
colors = mesh.color_attributes.new("Paint", "FLOAT_COLOR", "POINT")
colors.data.foreach_set("color", np.array([(d, 0, 0, 1) for _, d in made], np.float32).ravel())
mesh.color_attributes.active_color = colors
mesh.materials.append(material("Ground", group))
mesh.use_mirror_x = True # sculpting one side does the other
ground = bpy.data.objects.new("Ground", mesh)
scene.collection.objects.link(ground)

# ---- the cliffs: rocks sunk into the plateau's edge, with grass on their tops ----

cliffs = bpy.data.collections.new("Cliffs")
scene.collection.children.link(cliffs)
rocks = {}
for number in (2, 5, 7, 8):
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "rocks", "cliff_%d.glb" % number))
    ob = next(o for o in bpy.context.selected_objects if o.type == "MESH")
    me = ob.data
    me.transform(ob.matrix_world)
    me.name = "Cliff %d" % number
    me.materials.clear()
    me.materials.append(material("Cliff %d" % number, group, os.path.join(ROOT, "rocks", "cliff_%d_shape.png" % number)))
    rocks[number] = (me, max(v.co.z for v in me.vertices))
    for o in list(bpy.context.selected_objects):
        bpy.data.objects.remove(o)

rng = random.Random(4)
def stand(number, x, y, top, turn, size=1.0):
    me, tall = rocks[number]
    for side in (1, -1):
        ob = bpy.data.objects.new("Cliff", me)
        ob.matrix_world = Matrix.Diagonal((side, 1, 1, 1)) @ Matrix.Translation((x, y, top - tall * size)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(size, 4)
        cliffs.objects.link(ob)

y = -SIZE / 2 + 6
while y < SIZE / 2 - 4:
    if abs(y - 5 * lumps(CLIFF, 0, 40, 11)) > 19:
        x = CLIFF + 3 * lumps(0, y, 45, 7)
        stand(rng.choice((7, 7, 8)), x + rng.uniform(-1, 1), y, TOP + rng.uniform(.05, .35), math.pi / 2 + rng.uniform(-.2, .2))
        if rng.random() < .5: # a lower one in front, to break up the wall
            stand(rng.choice((2, 5)), x - 7, y + rng.uniform(-4, 4), rng.uniform(5, 9), rng.uniform(0, 6), .8)
    y += 11.5

# ---- water, light, and how it opens ----

me = bpy.data.meshes.new("Water")
half = SIZE / 2
me.from_pydata([(-half, -half, 0), (half, -half, 0), (half, half, 0), (-half, half, 0)], [], [(0, 1, 2, 3)])
water = bpy.data.materials.new("Water")
water.use_nodes = True
water.surface_render_method = "BLENDED"
b = water.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (.03, .16, .17, 1)
b.inputs["Roughness"].default_value = .08
b.inputs["Alpha"].default_value = .72
me.materials.append(water)
ob = bpy.data.objects.new("Water", me)
ob.hide_select = True # so it's never sculpted by mistake
scene.collection.objects.link(ob)

sun = bpy.data.lights.new("Sun", "SUN")
sun.energy, sun.angle, sun.color = 4.0, .02, (1, .94, .84)
ob = bpy.data.objects.new("Sun", sun)
ob.rotation_euler = (math.radians(48), 0, math.radians(35))
scene.collection.objects.link(ob)
world = bpy.data.worlds.new("Sky")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (.42, .60, .85, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = .75
scene.world = world
cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
cam.location = (-30, -112, 40)
cam.rotation_euler = (Vector((38, 0, 4)) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.lens, cam.data.clip_end = 28, 2000
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "AgX"

palette = bpy.data.palettes.new("Landscape") # black takes paint off again
for c in ((1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, 0)):
    palette.colors.new().color = c

for screen in bpy.data.screens:
    for area in screen.areas:
        for space in area.spaces:
            if space.type == "VIEW_3D":
                space.shading.type = "MATERIAL"
                space.shading.use_scene_lights = space.shading.use_scene_world = True
                space.clip_end = 3000
                space.overlay.show_floor = space.overlay.show_axis_x = space.overlay.show_axis_y = False
                space.region_3d.view_perspective = "CAMERA"
bpy.context.view_layer.objects.active = ground
ground.select_set(True)

bpy.ops.wm.save_as_mainfile(filepath=OUT)
bpy.ops.file.make_paths_relative()
bpy.ops.wm.save_mainfile()
print("LANDSCAPE saved", OUT, len(mesh.vertices), "points", len(cliffs.objects), "rocks")

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if args:
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.eevee.taa_render_samples = 16
    scene.render.filepath = args[0]
    bpy.ops.render.render(write_still=True)
