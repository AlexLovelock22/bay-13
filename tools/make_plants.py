"""Makes the breaker's yard's plants: scrub, grass, wind-bent pines and broad trees -> art/plants.blend, maps/plants/plants.glb and plants.png.

    blender -b --python tools/make_plants.py          (REPLACES all three)

Sprigs are modelled, and photographed from above on to one picture, eight of them; every plant is put together from flat cards with
those on. They face outwards from the plant's middle, whichever way the card does, so it's lit as one soft thing. Which goes where is
up to tools/build_canyon.gd, and maps/plants.gdshader draws them.

    Scrub0-2    about 1 m across for each 1 of size, and nearly as high
    Grass0-1    tufts, 1 m high
    Pine0-1     1 m high too, bent over towards x
    Broad0-1    the same, with a round crown of leaves
"""
import bpy, bmesh, math, os, random
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "maps", "plants")
os.makedirs(OUT, exist_ok=True)
TILE = 512
ACROSS, DOWN = 4, 2                                                       # leaves, leaves, dead twigs, bark; pine, pine, grass, weeds
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def paint(name, color):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
    return m


def shades(name, color, n, vary, seed):
    r = random.Random(seed)
    return [paint(name + str(i), [min(1, max(.004, c * r.uniform(1 - vary, 1 + vary) * k)) for c in color]) for i in range(n) for k in (r.uniform(.8, 1.25),)]


LEAF = shades("LEAF", (.082, .150, .032), 7, .16, 1)
OLD = shades("OLD", (.23, .165, .055), 4, .15, 2)
NEEDLE = shades("NEEDLE", (.042, .088, .030), 6, .14, 3)
STRAW = shades("STRAW", (.33, .275, .115), 5, .15, 4)
BLADE = shades("BLADE", (.110, .185, .040), 5, .15, 5)
TWIG = shades("TWIG", (.105, .075, .052), 3, .15, 6)
HEAD = shades("HEAD", (.20, .105, .065), 3, .18, 7)


class Picture:
    """One tile: x from -1 to 1, y from 0, where it's rooted, to 2."""
    def __init__(self, i):
        self.at = Vector((i % ACROSS * 2.0 + 1.0, -(i // ACROSS) * 2.0 - 2.0, 0))
        self.bm = bmesh.new()
        self.mats = []

    def mat(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def strip(self, points, widths, m, z=0.0, fold=0.0):
        """A flat ribbon along some points, folded up along its middle a bit."""
        k = self.mat(m)
        rows = []
        for i, p in enumerate(points):
            a, b = points[max(0, i - 1)], points[min(len(points) - 1, i + 1)]
            d = Vector((b[0] - a[0], b[1] - a[1], 0)).normalized()
            n = Vector((-d.y, d.x, 0)) * widths[i]
            p = Vector((p[0], p[1], z)) + self.at
            rows.append([self.bm.verts.new(q) for q in (p - n + Vector((0, 0, fold * widths[i])), p, p + n + Vector((0, 0, fold * widths[i])))])
        for a, b in zip(rows, rows[1:]):
            for j in range(2):
                self.bm.faces.new((a[j], a[j + 1], b[j + 1], b[j])).material_index = k

    def leaf(self, x, y, way, long, wide, m, z):
        c, s = math.cos(way), math.sin(way)
        ts = (0, .25, .5, .75, 1)
        self.strip([(x + c * long * t, y + s * long * t) for t in ts], [wide * w for w in (.12, .8, 1, .65, .04)], m, z, .5)

    def done(self):
        me = bpy.data.meshes.new("sprig")
        self.bm.to_mesh(me)
        for m in self.mats:
            me.materials.append(m)
        bpy.context.collection.objects.link(bpy.data.objects.new("SPRIG", me))


def inside(x, y):
    return -.93 < x < .93 and .02 < y < 1.93


def leafy(i, seed, dead=False):
    r, p = random.Random(seed), Picture(i)
    waves = [r.uniform(0, 6) for _ in range(3)]
    def inside(x, y):                                                     # a ragged round, narrow at its foot
        a = math.atan2(y - 1.12, x)
        return .02 < y and math.hypot(x, y - 1.12) < (.74 if math.sin(a) > -.3 else 1.15 - 2.2 * abs(math.cos(a)) * (y < .5)) + .07 * math.sin(a * 3 + waves[0]) + .06 * math.sin(a * 7 + waves[1]) and abs(x) < .93
    def branch(x, y, way, long, level):
        points = [(x, y)]
        for k in range(6):
            way += r.uniform(-.20, .20)
            x, y = x + math.cos(way) * long / 6, y + math.sin(way) * long / 6
            if not inside(x, y):
                break
            points.append((x, y))
            if level < 2 and k > 0 - level:
                for side in (-1, 1):
                    if r.random() < .85:
                        branch(x, y, way + side * r.uniform(.45, .95), long * r.uniform(.38, .58), level + 1)
            if level > 0 and (not dead or r.random() < .10):
                for side in (-1, 1):
                    for _ in range(1 if dead and r.random() < .45 else 2 if dead else r.randint(3, 5)):
                        a = way + side * r.uniform(.2, 1.5)
                        long_ = r.uniform(.075, .135) if dead else r.uniform(.040, .078)
                        if inside(x + math.cos(a) * long_, y + math.sin(a) * long_):
                            p.leaf(x, y, a, long_, long_ * r.uniform(.28, .40), r.choice(OLD if dead or r.random() < .04 else LEAF), r.uniform(.02, .35))
        if len(points) > 1:
            w = (.022, .012, .007)[level] * (1.5 if dead else 1)
            p.strip(points, [w * (1 - .6 * k / len(points)) for k in range(len(points))], r.choice(TWIG), .01 + level * .005, .6)
    for a, long in ((math.pi / 2, 1.75), (math.pi / 2 + .5, 1.35), (math.pi / 2 - .5, 1.35)):
        branch(0, .02, a + r.uniform(-.08, .08), long, 0)
    p.done()


def bough(i, seed):
    r, p = random.Random(seed), Picture(i)
    def needles(points, long, much):
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            way = math.atan2(y1 - y0, x1 - x0)
            n = int(math.dist((x0, y0), (x1, y1)) * much)
            for k in range(n):
                t = k / n
                x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                for side in (-1, 1):
                    a = way + side * r.uniform(.25, 1.0)
                    q = long * r.uniform(.7, 1.1)
                    if inside(x + math.cos(a) * q, y + math.sin(a) * q):
                        p.strip([(x, y), (x + math.cos(a) * q * .5, y + math.sin(a) * q * .5), (x + math.cos(a + side * .1) * q, y + math.sin(a + side * .1) * q)], [.008, .008, .002], r.choice(NEEDLE), r.uniform(.03, .2), .3)
    spine = [(0, .02)]
    way = math.pi / 2
    for k in range(9):
        way += r.uniform(-.09, .09)
        spine.append((spine[-1][0] + math.cos(way) * .195, spine[-1][1] + math.sin(way) * .195))
    p.strip(spine, [.022 * (1 - .8 * k / 9) for k in range(10)], TWIG[0], .02, .5)
    needles(spine[2:], .16, 85)
    for k in range(1, 9):
        for side in (-1, 1):
            a = math.pi / 2 + side * r.uniform(.65, .95)
            long = (.95 - .085 * k) * r.uniform(.75, 1.1)
            points = [spine[k]]
            for _ in range(4):
                a -= side * r.uniform(.02, .16)
                points.append((points[-1][0] + math.cos(a) * long / 4, points[-1][1] + math.sin(a) * long / 4))
            points = [q for q in points if inside(*q)]
            if len(points) > 1:
                p.strip(points, [.010] * len(points), TWIG[1], .015, .5)
                needles(points, .15, 85)
    p.done()


def tuft(i, seed, weeds=False):
    r, p = random.Random(seed), Picture(i)
    for k in range(38 if weeds else 105):
        x = r.gauss(0, .13)
        lean = r.gauss(0, .30) + x * .9
        tall = r.uniform(.6, 1.85) * (1 - min(.5, abs(lean) * .5))
        pts = [(x, .02)]
        for j in range(1, 7):
            t = j / 6
            pts.append((x + lean * tall * t ** 1.9, tall * (t - .13 * abs(lean) * t * t)))
        pts = [q for q in pts if abs(q[0]) < .93 and q[1] < 1.93]
        if len(pts) < 3:
            continue
        w = .008 if weeds else r.uniform(.012, .021)
        p.strip(pts, [w * (1 - .9 * (j / len(pts)) ** 2) for j in range(len(pts))], r.choice(TWIG + STRAW if weeds else STRAW + BLADE + BLADE), r.uniform(.01, .3), .5)
        if weeds:
            for q in pts[2:]:
                for _ in range(5):
                    a = r.uniform(.2, math.pi - .2)
                    if inside(q[0] + math.cos(a) * .1, q[1] + math.sin(a) * .1):
                        p.leaf(q[0], q[1], a, r.uniform(.05, .10), .016, r.choice(HEAD + OLD + LEAF[:2]), r.uniform(.05, .35))
    p.done()


def bark(i):
    r, p = random.Random(9), Picture(i)
    p.strip([(0, 0), (0, 2)], [1, 1], TWIG[0], 0)
    for k in range(260):
        x, y = r.uniform(-.98, .98), r.uniform(0, 1.8)
        long = r.uniform(.12, .4)
        p.strip([(x, y), (x + r.uniform(-.03, .03), y + long * .5), (x + r.uniform(-.04, .04), min(2, y + long))], [.01, r.uniform(.03, .06), .01], r.choice(TWIG), r.uniform(.02, .2), -.5)
    p.done()


def photograph():
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising = 24, False
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("OPTIX", "CUDA", "HIP"):
            try:
                prefs.compute_device_type = kind
                prefs.get_devices()
            except TypeError:
                continue
            if any(d.type == kind for d in prefs.devices):
                sc.cycles.device = "GPU"
                break
    except KeyError:
        pass
    world = sc.world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = TILE * ACROSS, TILE * DOWN
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    bpy.context.collection.objects.link(cam)
    cam.data.type, cam.data.ortho_scale = "ORTHO", ACROSS * 2.0
    cam.location = (ACROSS, -DOWN + 0.0, 5)
    sc.camera = cam
    path = os.path.join(OUT, "plants.png")
    sc.render.filepath, sc.render.image_settings.color_mode = path, "RGBA"
    bpy.ops.render.render(write_still=True)
    # Their colours run on into what's see-through, so no edge has a dark rim.
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    color, known = px[..., :3] * (px[..., 3:] > .5), (px[..., 3] > .5).astype(np.float32)
    level, whole = [(color, known)], []
    while min(level[-1][1].shape) > 2:
        c, k = level[-1]
        a, b = k.shape[0] // 2, k.shape[1] // 2
        level.append((c.reshape(a, 2, b, 2, 3).sum((1, 3)), k.reshape(a, 2, b, 2).sum((1, 3))))
    fill = level[-1][0] / np.maximum(level[-1][1], 1e-6)[..., None]
    for c, k in level[-2::-1]:
        fill = fill.repeat(2, 0).repeat(2, 1)
        fill = np.where(k[..., None] > 0, c / np.maximum(k, 1e-6)[..., None], fill)
    px[..., :3] = fill
    img.pixels.foreach_set(px.ravel())
    img.alpha_mode = "CHANNEL_PACKED"
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    for i in range(ACROSS * DOWN):
        t = px[h - (i // ACROSS + 1) * TILE:h - (i // ACROSS) * TILE, i % ACROSS * TILE:(i % ACROSS + 1) * TILE, 3]
        print("   TILE", i, "covered", round(float((t > .5).mean()), 2), flush=True)


# ---------------------------------------------------------------- the plants. In the game's axes: y up
class Plant:
    def __init__(self, name):
        self.name, self.vs, self.fs, self.uv, self.ns = name, [], [], [], []

    def card(self, tile, foot, up, out, wide, tall, middle, bend=.12, crop=1.0):
        """A sprig from `foot`, growing `up`, its face towards `out`, curving over outwards."""
        up = Vector(up).normalized()
        across = up.cross(Vector(out)).normalized()
        n = across.cross(up)
        u0, v0 = tile % ACROSS / ACROSS, 1 - (tile // ACROSS + 1) / DOWN
        k = len(self.vs)
        for i in range(3):
            t = i / 2
            for s in (-1, 1):
                p = Vector(foot) + up * (tall * t) - n * (bend * tall * t * t) + across * (s * wide / 2)
                self.vs.append(p)
                self.uv.append((u0 + (.5 + s * .5 * crop) / ACROSS, v0 + t / DOWN))
                self.ns.append((p - Vector(middle)).normalized())
        for i in range(2):
            a = k + i * 2
            self.fs.append((a, a + 1, a + 3, a + 2))

    def trunk(self, points, radii, tile=3, sides=6):
        k = len(self.vs)
        u0, v0 = tile % ACROSS / ACROSS, 1 - (tile // ACROSS + 1) / DOWN
        for i, (p, q) in enumerate(zip(points, radii)):
            for j in range(sides + 1):
                a = math.tau * j / sides
                n = Vector((math.cos(a), 0, math.sin(a)))
                self.vs.append(Vector(p) + n * q)
                self.ns.append(n)
                self.uv.append((u0 + (.05 + .9 * j / sides) / ACROSS, v0 + (.02 + .96 * i / (len(points) - 1)) / DOWN))
        for i in range(len(points) - 1):
            for j in range(sides):
                a = k + i * (sides + 1) + j
                self.fs.append((a, a + 1, a + sides + 2, a + sides + 1))

    def done(self, mat):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([(p.x, -p.z, p.y) for p in self.vs], [], self.fs)
        layer = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            p.use_smooth = True
            for i in p.loop_indices:
                layer.uv[i].vector = self.uv[me.loops[i].vertex_index]
        me.normals_split_custom_set_from_vertices([(n.x, -n.z, n.y) for n in self.ns])
        me.materials.append(mat)
        o = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(o)
        print("   PLANT", self.name, sum(len(p.vertices) - 2 for p in me.polygons), "triangles, high", round(max(v.y for v in self.vs), 2), flush=True)
        return o


def scrub(i):
    r, p = random.Random(20 + i), Plant("Scrub%d" % i)
    lots = (18, 14, 16)[i]
    for k in range(lots):
        a = k * 2.39996 + r.uniform(-.3, .3)
        t = (k + .5) / lots
        steep = 1.35 - 1.05 * t + r.uniform(-.1, .1)                      # the first go up, the last lie out
        d = Vector((math.cos(a) * math.cos(steep), math.sin(steep), math.sin(a) * math.cos(steep)))
        foot = Vector((math.cos(a), 0, math.sin(a))) * .10 * t * r.random() + Vector((0, -.06, 0))
        tall = r.uniform(.72, .95) * (1.0 if i != 1 else .85)
        face = Vector((-math.cos(a) * math.sin(steep), math.cos(steep), -math.sin(a) * math.sin(steep)))
        spin = Matrix.Rotation(r.uniform(-.8, .8), 3, d)
        p.card(2 if i == 1 and k % 4 == 0 else r.choice((0, 1)), foot, d, spin @ face, tall * .95, tall, (0, -.35, 0), .16)
    for k in range(5):
        a = k * 1.257 + r.uniform(-.3, .3)
        c, s = math.cos(a), math.sin(a)
        p.card(6 if k % 2 else 7, (c * .32, -.05, s * .32), (c * .35, 1, s * .35), (-c, .2, -s), .55, r.uniform(.38, .55), (0, -.5, 0), .1)
    return p


def grass(i):
    r, p = random.Random(40 + i), Plant("Grass%d" % i)
    for k in range(5):
        a = k * math.pi / 5 * 2 + r.uniform(-.2, .2)
        c, s = math.cos(a), math.sin(a)
        p.card(7 if i and k % 2 else 6, (c * .12, -.05, s * .12), (c * .22, 1, s * .22), (-c, .1, -s), .95, r.uniform(.75, 1.0), (0, -1.2, 0), .12)
    for k in range(4):                                                    # and its middle, or it's bald from above
        a = k * math.pi / 2 + .5 + r.uniform(-.3, .3)
        c, s = math.cos(a), math.sin(a)
        p.card(6, (-c * .10, -.05, -s * .10), (c * .42, 1, s * .42), (-c, .3, -s), .80, r.uniform(.55, .8), (0, -1.2, 0), .22)
    return p


def pine(i):
    r, p = random.Random(60 + i), Plant("Pine%d" % i)
    spine = lambda t: Vector((.20 * t ** 2.2 + .015 * math.sin(t * 9 + i), t * .93, .02 * math.sin(t * 7 + i * 2)))
    p.trunk([spine(t / 7) - Vector((0, .04 if t == 0 else 0, 0)) for t in range(8)], [.026 * (1 - .82 * t / 7) + (.010 if t == 0 else 0) for t in range(8)])
    lots = 46
    for k in range(lots):
        t = .24 + .74 * (k / lots) ** .85
        if i == 1 and .42 < t < .52:                                      # a gap, where some died
            continue
        a = k * 2.39996 + r.uniform(-.35, .35)
        lee = math.cos(a)                                                 # the wind's kept them short on one side
        long = (.33 * (1 - t) ** .75 + .09) * (1 + .38 * lee) * r.uniform(.85, 1.15)
        droop = r.uniform(-.05, .22) + .45 * t * t
        d = Vector((math.cos(a) + .28, droop, math.sin(a))).normalized()
        o = spine(t)
        side = Vector((0, 1, 0)).cross(d).normalized()
        up = Matrix.Rotation(r.uniform(-.55, .55), 3, d) @ d.cross(side)
        p.card(r.choice((4, 5)), o, d, up, long * .95, long, o - Vector((0, .25, 0)), .10)
        if k % 2:
            p.card(r.choice((4, 5)), o, d + Vector((0, .1, 0)), Matrix.Rotation(1.3, 3, d) @ up, long * .7, long * .9, o - Vector((0, .25, 0)), .08)
    p.card(4, spine(.93), (.3, 1, 0), (0, 0, 1), .10, .13, spine(.7), .05)
    p.card(5, spine(.93), (.3, 1, 0), (1, 0, 0), .10, .13, spine(.7), .05)
    return p



def broad(i):
    r, p = random.Random(80 + i), Plant("Broad%d" % i)
    spine = lambda t: Vector((.10 * t ** 1.6 + .012 * math.sin(t * 8 + i), t * .72, .025 * math.sin(t * 6 + i * 2)))
    p.trunk([spine(t / 5) - Vector((0, .04 if t == 0 else 0, 0)) for t in range(6)], [.034 * (1 - .75 * t / 5) + (.014 if t == 0 else 0) for t in range(6)])
    lumps = [(Vector((.09, .72, 0)), .26)]                                # the crown's a few rounds of leaves, and none under them
    for k in range(5):
        a = k * 1.257 + r.uniform(-.3, .3)
        lumps.append((Vector((.09 + .20 * math.cos(a), r.uniform(.36, .60), .20 * math.sin(a))), r.uniform(.17, .23)))
    for m, (c, big) in enumerate(lumps):
        if m:
            o = spine(r.uniform(.45, .7))
            p.trunk([o.lerp(c, t / 2) + Vector((0, -.03 * math.sin(math.pi * t / 2), 0)) for t in range(3)], [.013, .009, .004], sides=4)
        lots = 30 if m == 0 else 17
        for k in range(lots):
            y = 1 - 1.45 * (k + .5) / lots
            a = k * 2.39996 + r.uniform(-.3, .3)
            q = math.sqrt(max(0, 1 - y * y))
            d = Vector((q * math.cos(a), y, q * math.sin(a)))
            side = d.cross(Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1)))).normalized()
            up = (side + d * .55).normalized()                            # they lie on it like tiles, lifting off a bit
            long = big * r.uniform(1.0, 1.3)
            p.card(r.choice((0, 1)), c + d * big * .62 - up * long * .45, up, d, long, long, c - Vector((0, big * .5, 0)), .14)
    return p


leafy(0, 1)
leafy(1, 2)
leafy(2, 3, True)
bark(3)
bough(4, 5)
bough(5, 6)
tuft(6, 7)
tuft(7, 8, True)
photograph()
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
look = bpy.data.materials.new("PLANT")
look.use_nodes = True
tex = look.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = bpy.data.images.load(os.path.join(OUT, "plants.png"), check_existing=True)
look.node_tree.links.new(tex.outputs[0], look.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
look.node_tree.links.new(tex.outputs[1], look.node_tree.nodes["Principled BSDF"].inputs["Alpha"])
made = [scrub(i).done(look) for i in range(3)] + [grass(i).done(look) for i in range(2)] + [pine(i).done(look) for i in range(2)] + [broad(i).done(look) for i in range(2)]
for o in made:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "plants.glb"), use_selection=True, export_image_format="NONE", export_yup=True, export_apply=False)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "art", "plants.blend"), compress=True)
print("MADE the plants")
