"""Paints the river map's bridge kit: unwraps art/bridge.blend and bakes paint, grime, edge wear and shade
-> maps/bridge/<piece>_color.png, _orm.png, _normal.png. Saves the .blend with its new UVs.

    blender -b art/bridge.blend --python tools/bake_bridge.py [-- Span Link Head Column Base End]

tools/bake_hangar.py's paint, outdoors: the same enamel and gunmetal, but nearer the guns' off-white and near-black, as it stands
in daylight. Rain has run down it a little, and the footing is stained where the river's wetted it. How worn it is: WORN and GRIME.
The pieces that are the same turned half round are only painted once: OTHER_<piece> is there to shade them.
"""
import bpy, math, os, sys
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "maps", "bridge")
os.makedirs(OUT, exist_ok=True)
SIZES = {"Span": 4096, "Link": 3072, "Head": 3072, "Column": 3072, "Base": 3072, "End": 4096}
FINER = {"CONCRETE": .35, "TRIM": .6}                                     # how sharp some materials are painted, next to the rest
WORN, GRIME = 1.15, .85
BARE = ("VOID", "LAMP", "WARM", "GLOW", "MESH", "GRIP")                                           # plain materials, not baked
LOOKS = {                                                                 # colour, colour where it's blotchy, roughness, metalness
    "CREAM": ((.60, .585, .54), (.47, .455, .415), .50, 0), "BLUE": ((.33, .355, .365), (.25, .27, .28), .42, 0), "OLIVE": ((.15, .16, .115), (.105, .11, .08), .32, 0),
    "DOOR": ((.205, .208, .212), (.135, .138, .142), .44, .35), "LEAF": ((.085, .090, .076), (.058, .062, .052), .55, .1),
    "FRAME": ((.105, .108, .114), (.070, .072, .077), .47, .45), "STEEL": ((.29, .287, .278), (.19, .188, .18), .38, .7), "TRIM": ((.036, .037, .040), (.024, .025, .027), .55, .25),
    "RUBBER": ((.05, .048, .046), (.035, .034, .033), .7, 0), "ROAD": ((.095, .094, .092), (.07, .069, .068), .82, 0),
    "CONCRETE": ((.30, .295, .275), (.215, .21, .195), .88, 0), "DIRT": ((.20, .175, .14), (.14, .12, .095), .93, 0),
    "RUST": ((.30, .285, .265), (.20, .19, .18), .62, .45), "INK": ((.075, .075, .078), (.10, .10, .10), .6, 0), "HAZARD": ((.72, .40, .025), (.60, .32, .02), .55, 0), "LINE": ((.72, .40, .025), (.60, .32, .02), .55, 0)}
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(SIZES)


def paint(m, BASE=False):
    """Returns a function that points the material at one thing to bake, and one that makes it look right in Blender."""
    nt = m.node_tree
    nt.nodes.clear()
    def put(socket, v):
        if isinstance(v, bpy.types.NodeSocket):
            nt.links.new(v, socket)
        else:
            socket.default_value = v
    def new(kind, **inputs):
        n = nt.nodes.new(kind)
        for k, v in inputs.items():
            put(n.inputs[k.replace("_", " ")], v)
        return n
    def m_(op, a, b=0.0):
        n = nt.nodes.new("ShaderNodeMath")
        n.operation = op
        put(n.inputs[0], a)
        put(n.inputs[1], b)
        return n.outputs[0]
    def ramp(v, lo, hi):
        n = new("ShaderNodeMapRange", Value=v, From_Min=lo, From_Max=hi)
        n.interpolation_type = "SMOOTHSTEP"
        return n.outputs[0]
    def mix(t, a, b):
        n = nt.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        put(n.inputs[0], t)
        put(n.inputs[6], (*a, 1) if isinstance(a, tuple) else a)
        put(n.inputs[7], (*b, 1) if isinstance(b, tuple) else b)
        return n.outputs[2]
    where = new("ShaderNodeTexCoord").outputs["Object"]
    def noise(scale, detail=5.0, stretch=(1, 1, 1), shift=0.0):
        at = new("ShaderNodeMapping", Vector=where, Scale=stretch, Location=(shift, shift, shift)).outputs[0]
        return new("ShaderNodeTexNoise", Vector=at, Scale=scale, Detail=detail, Roughness=.62).outputs[0]
    geo, bevel = new("ShaderNodeNewGeometry"), new("ShaderNodeBevel", Radius=.018)
    bevel.samples = 8
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    put(dot.inputs[0], bevel.outputs[0])
    put(dot.inputs[1], geo.outputs["Normal"])
    edge = ramp(m_("SUBTRACT", 1.0, dot.outputs["Value"]), .0, .12)
    ao, wide = new("ShaderNodeAmbientOcclusion", Distance=.22), new("ShaderNodeAmbientOcclusion", Distance=1.1)
    ao.samples = wide.samples = 12
    blotch, fine = noise(1.1), noise(16, 6, shift=3)
    streak = noise(3.2, 6, (2.4, 2.4, .10), 7)                            # long drips down the wall
    chip = ramp(m_("ADD", m_("MULTIPLY", edge, .60), m_("ADD", m_("MULTIPLY", fine, .55), m_("MULTIPLY", noise(2.2, shift=5), .55))), .95 - .08 * WORN, 1.0 - .08 * WORN)
    chip = m_("MULTIPLY", chip, ramp(edge, .05, .25))                     # only ever on edges
    low = ramp(new("ShaderNodeSeparateXYZ", Vector=where).outputs[2], 1.6, 0.0)   # dirtier by the floor
    grime = m_("MULTIPLY", m_("SUBTRACT", 1.0, ao.outputs["AO"]), 1.15)
    grime = m_("ADD", grime, m_("MULTIPLY", ramp(streak, .52, .80), .50))
    low = m_("MULTIPLY", ramp(new("ShaderNodeSeparateXYZ", Vector=where).outputs[2], 1.6, -.6), 1.6 if BASE else 0.0)   # the footing's, at the water
    grime = m_("ADD", grime, m_("MULTIPLY", low, m_("MULTIPLY", ramp(noise(1.7, 7, shift=9), .38, .7), .55)))
    grime = m_("MINIMUM", m_("MULTIPLY", m_("MULTIPLY", grime, m_("ADD", .45, blotch)), GRIME), 1.0)
    base, dull, rough, metal = LOOKS[m.name]
    painted = m.name in ("CREAM", "BLUE")
    if m.name in ("ROAD", "CONCRETE", "DIRT"):                            # rough stuff: no paint to chip, its own grain
        painted = False
    color = mix(ramp(blotch, .3, .7), base, dull)
    if m.name in ("CREAM", "BLUE"):                                       # each panel a touch lighter or darker than the next
        tint = m_("ADD", .955, m_("MULTIPLY", geo.outputs["Random Per Island"], .09))
        color = mix(1.0, color, color)
        hsv = new("ShaderNodeHueSaturation", Color=color, Value=tint)
        color = hsv.outputs[0]
    if m.name in ("HAZARD", "LINE"):                       # yellow paint, ragged, flaking off what's under it
        under = mix(ramp(blotch, .3, .7), (.030, .030, .032), (.045, .044, .043))
        xyz = new("ShaderNodeSeparateXYZ", Vector=where).outputs
        rag = m_("MULTIPLY", m_("SUBTRACT", noise(26, 6, shift=21), .5), .25)
        stripe = 1.0 if m.name == "LINE" else \
            ramp(m_("FRACT", m_("ADD", m_("MULTIPLY", m_("ADD", m_("ADD", xyz[0], xyz[1]), xyz[2]), 1.9), m_("MULTIPLY", rag, .35))), .47, .53)
        gone = ramp(m_("ADD", m_("MULTIPLY", noise(7, 8, shift=23), .6), m_("MULTIPLY", noise(1.3, 4, shift=25), .55)), .72, .75)
        color = mix(m_("MULTIPLY", stripe, m_("SUBTRACT", 1.0, gone)), under, color)
    color = mix(m_("MULTIPLY", grime, .85 if painted else .5), color, (.155, .135, .105) if painted else (.075, .066, .056))
    if m.name == "INK":                                                   # worn stencilling
        color = mix(m_("MULTIPLY", ramp(fine, .58, .72), .6), color, (.50, .485, .43))
    elif painted:
        color = mix(chip, color, mix(fine, (.07, .068, .065), (.18, .165, .15)))
        metal = m_("MULTIPLY", chip, .6)
    elif m.name in ("ROAD", "CONCRETE", "DIRT"):
        color = mix(m_("MULTIPLY", ramp(noise(40, 8, shift=11), .45, .75), .35), color, {"ROAD": (.20, .195, .18), "DIRT": (.25, .225, .18)}.get(m.name, (.36, .35, .33)))
        if m.name == "DIRT":                                              # patches where the concrete shows through, and tyre ruts
            color = mix(m_("MULTIPLY", ramp(noise(.7, 4, shift=17), .6, .7), .6), color, (.25, .24, .22))
            color = mix(m_("MULTIPLY", ramp(noise(1.5, 3, (4, .3, 4), 19), .6, .7), .4), color, (.15, .13, .10))
    elif m.name == "RUST":                                                # galvanised steel gone to rust in patches and runs
        color = mix(ramp(m_("ADD", noise(2.6, 6, shift=13), m_("MULTIPLY", streak, .25)), .58, .72), color, (.22, .14, .085))
        color = mix(m_("MULTIPLY", edge, .4), color, (.36, .35, .34))
    else:
        color = mix(m_("MULTIPLY", edge, m_("MULTIPLY", 1.1 if m.name == "DOOR" else .55, fine)), color, (.34, .34, .335))
    rough = m_("ADD", m_("ADD", rough - .06, m_("MULTIPLY", fine, .14)), m_("MULTIPLY", grime, .30))
    height = m_("SUBTRACT", m_("ADD", m_("MULTIPLY", fine, .22), m_("MULTIPLY", noise(.9, 2, shift=2), 2.2 if painted else .6)), m_("MULTIPLY", chip, .7))   # big panels are never quite flat
    bump = new("ShaderNodeBump", Height=height, Distance=.006, Strength=.8, Normal=bevel.outputs[0])
    shade = new("ShaderNodeCombineColor", Red=m_("MULTIPLY", ao.outputs["AO"], m_("ADD", .4, m_("MULTIPLY", wide.outputs["AO"], .6))), Green=rough, Blue=metal).outputs[0]
    surface = new("ShaderNodeBsdfPrincipled", Base_Color=color, Roughness=rough, Metallic=metal, Normal=bump.outputs[0])
    emit, out, target = new("ShaderNodeEmission"), new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = target
    def aim(which, img):
        target.image = img
        if which == "normal":
            nt.links.new(surface.outputs[0], out.inputs[0])
        else:
            put(emit.inputs["Color"], color if which == "color" else shade)
            nt.links.new(emit.outputs[0], out.inputs[0])
    return aim, lambda: (nt.nodes.remove(target), nt.links.new(surface.outputs[0], out.inputs[0]))


sc = bpy.context.scene
sc.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
for kind in ("OPTIX", "CUDA", "HIP", "METAL"):
    try:
        prefs.compute_device_type = kind
        prefs.get_devices()
        cards = [d for d in prefs.devices if d.type == kind]
    except TypeError:
        continue
    if cards:
        best = max(cards, key=lambda d: "RX" in d.name or "RTX" in d.name)
        for d in prefs.devices:
            d.use = d == best
        sc.cycles.device = "GPU"
        break
sc.render.bake.margin = 6
sc.cycles.use_denoising = False


def save(name, rgb):
    if name.endswith("_orm.png"):                                         # it only holds soft things: half the size is plenty
        n = len(rgb) // 2
        rgb = rgb.reshape(n, 2, n, 2, 3).mean((1, 3))
    size = len(rgb)
    img = bpy.data.images.new(name, size, size, alpha=False, is_data=True)
    px = np.ones((size, size, 4), dtype=np.float32)
    px[..., :3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = os.path.join(OUT, name), "PNG"
    img.save()
    bpy.data.images.remove(img)


for name in names:
    size, o = SIZES[name], bpy.data.objects[name]
    for other in bpy.data.objects:
        other.hide_render = other != o and other.name != "OTHER_" + name
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.new(name="UVMap")
    o.data.uv_layers[0].uv.foreach_set("vector", np.zeros(len(o.data.loops) * 2, dtype=np.float32))
    bare = [s.material.name in BARE for s in o.material_slots]
    o.data.polygons.foreach_set("select", [not bare[p.material_index] for p in o.data.polygons])
    sc.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=.0005, area_weight=.2)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = o.data.uv_layers[0].uv
    for p in o.data.polygons:                                             # less room for the dullest parts, and what only fish see
        k = FINER.get(o.data.materials[p.material_index].name, .65 if p.normal.z < -.7 else 1.0)
        for i in p.loop_indices if k != 1.0 else ():
            layer[i].vector *= k
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=.0008, margin_method="FRACTION")
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(o.data.loops) * 2, dtype=np.float32)
    o.data.uv_layers[0].uv.foreach_get("vector", uv)
    uv = uv.reshape(-1, 2)
    flat = real = 0.0
    for p in o.data.polygons:
        if not bare[p.material_index]:
            q = uv[list(p.loop_indices)]
            flat += abs(sum(q[i][0] * q[i - 1][1] - q[i - 1][0] * q[i][1] for i in range(len(q)))) / 2
            real += p.area
    print("UV %s: %.0f m2, fill %.2f, %.1f mm per pixel" % (name, real, flat, 1000 * math.sqrt(real / flat) / size), flush=True)
    dump = bpy.data.images.new("dump", 8, 8)
    skins, spare = [], []
    for s in o.material_slots:
        if s.material.name in BARE:
            t = s.material.node_tree.nodes.new("ShaderNodeTexImage")
            t.image = dump
            s.material.node_tree.nodes.active = t
            spare.append((s.material.node_tree, t))
        else:
            skins.append(paint(s.material, name == "Base"))
    for which, samples in (("color", 10), ("orm", 10), ("normal", 10)):
        img = bpy.data.images.new("bake", size, size, alpha=False, float_buffer=True, is_data=True)
        for aim, _ in skins:
            aim(which, img)
        sc.cycles.samples = samples
        bpy.ops.object.bake(type="NORMAL" if which == "normal" else "EMIT", use_clear=True)
        px = np.empty(size * size * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        c = np.clip(px.reshape(size, size, 4)[..., :3], 0, 1)
        if which == "color":
            c = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
        save("%s_%s.png" % (name.lower(), which), c)
        bpy.data.images.remove(img)
    for _, finished in skins:
        finished()
    for nt, t in spare:
        nt.nodes.remove(t)
    bpy.data.images.remove(dump)
    print("BAKED", name, flush=True)
for o in bpy.data.objects:
    o.hide_render = False
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "art", "bridge.blend"), compress=True)
print("BAKE DONE")
