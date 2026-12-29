"""Paints a weapon: unwraps art/<name>.blend and bakes worn paint, grime, edge wear, panel lines and markings
-> parts/<name>_color.png (alpha: how much the robot's paint colour shows), <name>_orm.png, <name>_normal.png.

    blender -b art/smg.blend --python tools/bake_part.py -- smg          (or smg1, smg2, smg3, smg5, plasma, plasma1, plasma2, plasma3, plasma5, rail, rail2, rail3, rail5, wheel, wheel1, wheel2, wheel3, wheel5, hover, hover1, hover2, hover3, hover5, buildgun, seat, leg, leg3, leg5, thruster1, thruster2, thruster3, thruster4, thruster5, rod, nano, nano3, nano4, tesla, tesla4, plate1, plate2, plate3, plate4, plate5)

The look of each material is in paint(), the same for every weapon. The markings come from tools/<name>_markings.py.
Saves the .blend with its new UVs.
"""
import bpy, math, os, sys
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT, ART = os.path.join(ROOT, "parts"), os.path.join(ROOT, "art")
NAME = sys.argv[sys.argv.index("--") + 1]
SIZE = {"plasma": 4096, "plasma1": 1536, "plasma2": 2048, "plasma3": 2560, "plasma5": 3072, "smg": 2048, "smg1": 2048, "smg2": 2048, "smg3": 2048, "smg5": 2560, "rail": 3072, "rail2": 2048, "rail3": 2560, "rail5": 3072, "wheel": 3072, "wheel1": 2048, "wheel2": 2048, "wheel3": 3072, "wheel5": 3584, "hover": 2048, "hover1": 1024, "hover2": 1536, "hover3": 1536, "hover5": 2560, "buildgun": 2048, "seat": 3072, "leg": 4096, "leg3": 3072, "leg5": 4096, "thruster1": 1536, "thruster2": 2048, "thruster3": 2560, "thruster4": 3072, "thruster5": 3584, "rod": 2048, "nano": 3072, "nano3": 2560, "nano4": 3072, "tesla": 4096, "tesla4": 3584, "plate1": 1024, "plate2": 1536, "plate3": 1536, "plate4": 1536, "plate5": 1536}[NAME]
LIT = ("GLOW", "AMBER", "PLASMA", "PANE")                                  # these aren't baked
objs = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("OTHER")]   # those are only there to shade the rest
# Where the markings go on SHELL: rolled round the plasma's drum (axis height, from, to), or laid on the others from
# the sides and above (axis height, from, to, height of each band).
IS_PLASMA = NAME.startswith("plasma")
DRUM = {"plasma1": (0.141, -0.084, 0.216), "plasma2": (0.166, -0.1008, 0.2592), "plasma3": (0.191, -0.119, 0.306)}.get(NAME, (0.205, -0.14, 0.36))
IS_WHEEL = NAME.startswith("wheel")
IS_HOVER = NAME.startswith("hover")
CLEAN = IS_WHEEL or IS_HOVER
WORN = 0.0 if CLEAN or NAME in ("buildgun", "seat", "leg", "leg3", "leg5", "rod") or NAME.startswith(("thruster", "plate")) else 1.0                                    # how much paint is chipped off
FINE = {"smg1": 0.75, "smg2": 0.81, "smg3": 0.87, "plasma1": 0.75, "plasma2": 0.81, "plasma3": 0.87, "rail2": 0.81, "rail3": 0.90, "nano3": 0.87, "leg3": 0.87, "thruster1": 0.8, "thruster2": 0.85, "thruster3": 0.9, "wheel1": 0.81, "wheel2": 0.81, "hover1": 0.75, "hover2": 0.8, "hover3": 0.85}.get(NAME, 1.0)                                        # how big its wear is: small parts get finer chips and grime
WHEEL = 1.50                                                              # seen along its axle: the width of its markings
FLAT = {"smg": (0.185, -0.50, 1.10, 0.50), "smg1": (0.132, -0.225, 0.375, 0.375), "smg2": (0.145, -0.35, 0.80, 0.40), "smg3": (0.158, -0.40, 1.00, 0.45), "smg5": (0.185, -0.50, 1.10, 1.00), "rail": (0.205, -0.55, 2.14, 0.60), "rail2": (0.166, -0.42, 1.75, 0.456), "rail3": (0.191, -0.48, 1.93, 0.522), "rail5": (0.205, -0.55, 2.14, 0.60), "buildgun": (0.0, -0.45, 0.45, 0.50), "seat": (0.5, -0.25, 0.75, 1.50), "leg": (-0.665, -0.38, 1.52, 2.47), "leg3": (-0.525, -0.30, 1.20, 1.95), "leg5": (-0.77, -0.44, 1.76, 2.86), "thruster1": (0.0, -0.475, 0.275, 0.50), "thruster2": (0.10, -0.42, 0.63, 0.70), "thruster3": (0.19, -0.528, 0.792, 0.88), "thruster4": (0.275, -0.7665, 0.8085, 1.05), "thruster5": (0.385, -0.762, 1.143, 1.27), "rod": (-0.170, -0.25, 0.25, 0.60), "nano": (0.30, -0.50, 1.30, 1.00), "nano3": (0.255, -0.425, 1.105, 0.85), "nano4": (0.282, -0.47, 1.222, 0.94), "tesla": (0.0, 0.0, 2.0, 0.50), "tesla4": (0.0, 0.0, 2.0, 0.50)}


def image(name, size=SIZE):
    return bpy.data.images.new(name, size, size, alpha=True, float_buffer=size == SIZE, is_data=True)


# ---------------------------------------------------------------- what each material looks like
def paint(m, marks, dents):
    """Returns the sockets to bake: colour, roughness, metalness, how much is painted, and shade; and the bumps."""
    nt = m.node_tree
    nt.nodes.clear()
    def new(kind, **inputs):
        n = nt.nodes.new(kind)
        for k, v in inputs.items():
            put(n.inputs[k.replace("_", " ")], v)
        return n
    def put(socket, v):
        if isinstance(v, bpy.types.NodeSocket):
            nt.links.new(v, socket)
        else:
            socket.default_value = v
    def math_(op, a, b=0.0, c=None):
        n = nt.nodes.new("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b) if c is None else (a, b, c)):
            put(n.inputs[i], v)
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
        return new("ShaderNodeTexNoise", Vector=at, Scale=scale / FINE, Detail=detail, Roughness=.62).outputs[0]
    geo = new("ShaderNodeNewGeometry")
    bevel = nt.nodes.new("ShaderNodeBevel")
    bevel.samples = 8
    bevel.inputs["Radius"].default_value = .005 * FINE
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    put(dot.inputs[0], bevel.outputs[0])
    put(dot.inputs[1], geo.outputs["Normal"])
    edge = ramp(math_("SUBTRACT", 1.0, dot.outputs["Value"]), .0, .12)
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = .07 * FINE
    open_ = ao.outputs["AO"]
    blotch, fine, streak = noise(9), noise(70, shift=3), noise(16, 6, (2.2, 2.2, .35), 7)
    # Paint chips along edges, and a few scattered ones; grime where it's closed in and in streaks.
    chip = ramp(math_("ADD", math_("MULTIPLY", edge, .62), math_("ADD", math_("MULTIPLY", fine, .55), math_("MULTIPLY", blotch, .55))), .90, .95)
    chip = math_("MAXIMUM", chip, ramp(math_("ADD", math_("MULTIPLY", noise(34, 8, shift=11), .7), math_("MULTIPLY", blotch, .5)), .74, .765))
    chip = math_("MULTIPLY", chip, WORN)
    grime = math_("MULTIPLY", math_("SUBTRACT", 1.0, open_), 1.1)
    grime = math_("ADD", grime, math_("MULTIPLY", ramp(streak, .50, .78), .45 if WORN else .12))
    grime = math_("MINIMUM", math_("MULTIPLY", grime, math_("ADD", .45, blotch)), 1.0)
    name = m.name
    height, painted = math_("MULTIPLY", fine, .10), 0.0
    if name in ("HULL", "SHELL"):
        color = mix(math_("MULTIPLY", grime, .85), mix(blotch, (.80, .785, .74), (.62, .605, .565)), (.16, .135, .105))
        painted = math_("SUBTRACT", 1.0, chip)
        if name == "SHELL":
            worn_ink = .75 if WORN else 0.0
            xyz = new("ShaderNodeSeparateXYZ", Vector=where).outputs
            forward = math_("MULTIPLY", xyz[1], -1.0)
            if CLEAN:
                pass
            elif IS_PLASMA:
                axis, start, end = DRUM
                v = math_("ADD", math_("DIVIDE", math_("ARCTAN2", xyz[0], math_("SUBTRACT", xyz[2], axis)), math.tau), .5)
            else:
                axis, start, end, wide = FLAT[NAME]
                facing = new("ShaderNodeSeparateXYZ", Vector=geo.outputs["True Normal"]).outputs[0]
                above = math_("LESS_THAN", math_("ABSOLUTE", facing), .35)
                left = math_("LESS_THAN", facing, 0.0)
                from_side = math_("ADD", math_("ADD", math_("DIVIDE", math_("SUBTRACT", xyz[2], axis), wide), .5), left)
                from_above = math_("ADD", math_("DIVIDE", xyz[0], wide), 2.5)
                if NAME.startswith("tesla"):                                      # its top, its underneath, and nothing on its sides
                    up = new("ShaderNodeSeparateXYZ", Vector=geo.outputs["True Normal"]).outputs[2]
                    from_above = math_("ADD", math_("DIVIDE", xyz[0], wide), math_("SUBTRACT", math_("ADD", 1.5, math_("GREATER_THAN", up, .7)), math_("LESS_THAN", up, -.7)))
                    above = 1.0
                v = math_("DIVIDE", math_("ADD", math_("MULTIPLY", from_above, above), math_("MULTIPLY", from_side, math_("SUBTRACT", 1.0, above))), 3.0)
            if CLEAN:                                                    # the hoverblade is seen from above, with the block it's on at the top
                u, v = (math_("ADD", math_("DIVIDE", a, WHEEL), .5) for a in ((forward, xyz[2]) if IS_WHEEL else (xyz[0], xyz[1])))
            else:
                u = math_("DIVIDE", math_("SUBTRACT", forward, start), end - start)
            uv = new("ShaderNodeCombineXYZ", X=u, Y=v).outputs[0]
            ink, dent = (new("ShaderNodeTexImage", Vector=uv) for _ in range(2))
            ink.image, dent.image = marks, dents
            worn = math_("MULTIPLY", ink.outputs["Alpha"], math_("SUBTRACT", 1.0, math_("MULTIPLY", ramp(fine, .55, .66), worn_ink)))
            if IS_HOVER:                                          # not underneath, where it would be back to front
                worn = math_("MULTIPLY", worn, math_("GREATER_THAN", new("ShaderNodeSeparateXYZ", Vector=geo.outputs["True Normal"]).outputs[2], .3))
            color = mix(worn, color, ink.outputs["Color"])
            groove = math_("SUBTRACT", 1.0, dent.outputs["Color"])
            color = mix(math_("MULTIPLY", groove, .85), color, (.045, .042, .04))
            painted = math_("MULTIPLY", painted, math_("SUBTRACT", 1.0, worn))
            height = math_("SUBTRACT", height, math_("MULTIPLY", groove, 1.2))
        color = mix(chip, color, mix(fine, (.07, .068, .065), (.20, .19, .18)))
        rough = math_("ADD", .46, math_("MULTIPLY", grime, .35))
        metal = math_("MULTIPLY", chip, .75)
        height = math_("SUBTRACT", height, math_("MULTIPLY", chip, .5))
    elif name == "HAZARD":
        xyz = new("ShaderNodeSeparateXYZ", Vector=where).outputs
        stripe = math_("GREATER_THAN", math_("FRACT", math_("MULTIPLY", math_("ADD", math_("ADD", xyz[0], xyz[1]), xyz[2] if CLEAN else 0.0), 38.0 / FINE)), .5)
        color = mix(math_("MULTIPLY", grime, .8), mix(stripe, (.78, .42, .02), (.02, .02, .02)), (.10, .085, .07))
        color = mix(chip, color, (.10, .10, .10))
        rough, metal = .6, math_("MULTIPLY", chip, .6)
    else:
        base, worn_, rough_, metal_ = {"FRAME": ((.085, .089, .096), (.36, .36, .36), .46, .55), "STEEL": ((.24, .235, .225), (.50, .49, .47), .36, .85),
                                       "TRIM": ((.022, .023, .026), (.10, .10, .10), .55, .3), "RUBBER": ((.022, .022, .022), (.05, .05, .05), .75, 0.0),
                                       "LEATHER": ((.062, .044, .033), (.14, .105, .08), .50, 0.0), "BRONZE": ((.150, .082, .043), (.40, .25, .15), .40, .85)}[name]
        if NAME.startswith("tesla") and name == "BRONZE":                         # its windings are copper
            base, worn_, rough_ = (.34, .135, .055), (.62, .33, .19), .34
        if CLEAN and name == "RUBBER":
            base, worn_, rough_ = (.056, .056, .058), (.095, .095, .097), .78
        elif CLEAN and name == "STEEL":                        # lighter, so the spring shows up in its shade
            base, worn_, metal_ = (.40, .40, .395), (.62, .62, .61), .60
        color = mix(math_("MULTIPLY", grime, .6), mix(blotch, base, tuple(c * (.62 if WORN else .80) for c in base)), (.060, .050, .040) if WORN else (.036, .036, .038))
        color = mix(math_("MULTIPLY", math_("MAXIMUM", math_("MULTIPLY", chip, .75), math_("MULTIPLY", edge, .35)), .9), color, worn_)
        rough = math_("ADD", rough_ - .06, math_("MULTIPLY", fine, .16))
        metal = metal_
        if IS_WHEEL and name == "RUBBER":                         # a fine grain, and the raised lettering on the side that shows
            xyz = new("ShaderNodeSeparateXYZ", Vector=where).outputs
            u, v = (math_("ADD", math_("DIVIDE", a, WHEEL), .5) for a in (math_("MULTIPLY", xyz[1], -1.0), xyz[2]))
            raised = new("ShaderNodeTexImage", Vector=new("ShaderNodeCombineXYZ", X=u, Y=v).outputs[0])
            raised.image = dents
            out_ = math_("LESS_THAN", new("ShaderNodeSeparateXYZ", Vector=geo.outputs["True Normal"]).outputs[0], -.4)
            word = math_("MULTIPLY", math_("SUBTRACT", 1.0, raised.outputs["Color"]), math_("MULTIPLY", out_, math_("LESS_THAN", xyz[0], {"wheel1": -.2, "wheel2": -.2, "wheel3": -.3}.get(NAME, -.4))))
            height = math_("ADD", math_("MULTIPLY", noise(260, 2, shift=5), .35), math_("MULTIPLY", word, 1.6))
            color = mix(math_("MULTIPLY", word, .6), color, (.15, .15, .153))
    bump = new("ShaderNodeBump", Height=height, Distance=.0012 * FINE, Strength=.8, Normal=bevel.outputs[0])
    shade = new("ShaderNodeCombineColor", Red=open_, Green=rough, Blue=metal).outputs[0]
    surface = new("ShaderNodeBsdfPrincipled", Normal=bump.outputs[0])
    put(surface.inputs["Base Color"], color)
    emit, out, target = new("ShaderNodeEmission"), new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = target
    def aim(which, img):
        target.image = img
        if which == "normal":
            nt.links.new(surface.outputs[0], out.inputs[0])
        else:
            put(emit.inputs["Color"], {"color": color, "orm": shade, "paint": new("ShaderNodeCombineColor", Red=painted, Green=painted, Blue=painted).outputs[0]}[which])
            nt.links.new(emit.outputs[0], out.inputs[0])
    return aim, lambda: (put(surface.inputs["Roughness"], rough), put(surface.inputs["Metallic"], metal), nt.links.new(surface.outputs[0], out.inputs[0]))


# ---------------------------------------------------------------- unwrap, all three onto one sheet
bpy.ops.object.select_all(action="DESELECT")
home = [o.location.copy() for o in objs]
for i, o in enumerate(objs):
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.new(name="UVMap")
    o.data.uv_layers[0].uv.foreach_set("vector", np.zeros(len(o.data.loops) * 2, dtype=np.float32))
    glow = [s.material.name in LIT for s in o.material_slots]
    o.data.polygons.foreach_set("select", [not glow[p.material_index] for p in o.data.polygons])
    if not IS_HOVER or o.name.endswith(("Rotor", "Under")):
        o.location = (i * 3, 0, 0)                                       # apart, so they don't shade each other
    o.select_set(True)
bpy.context.view_layer.objects.active = objs[0]
bpy.context.scene.tool_settings.mesh_select_mode = (False, False, True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=.0008, area_weight=.2)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.average_islands_scale()
bpy.ops.uv.pack_islands(rotate=True, margin=.0012, margin_method="FRACTION")
bpy.ops.object.mode_set(mode="OBJECT")
flat = real = 0.0
for o in objs:
    uv = np.empty(len(o.data.loops) * 2, dtype=np.float32)
    o.data.uv_layers[0].uv.foreach_get("vector", uv)
    uv = uv.reshape(-1, 2)
    print("UV", o.name, uv.min(0), uv.max(0))
    for p in o.data.polygons:
        q = uv[list(p.loop_indices)]
        flat += abs(sum(q[i][0] * q[i - 1][1] - q[i - 1][0] * q[i][1] for i in range(len(q)))) / 2
        real += p.area if q.any() else 0
print("UV fill %.2f, %.2f mm per pixel" % (flat, 1000 * math.sqrt(real / flat) / SIZE))

# ---------------------------------------------------------------- bake
sc = bpy.context.scene
sc.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
for kind in ("OPTIX", "CUDA", "HIP", "METAL") if os.environ.get("BAKE_ON") != "CPU" else ():   # BAKE_ON=CPU leaves the graphics card to a game that's open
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
        print("BAKING on", best.name)
        break
marks, dents = (bpy.data.images.load(os.path.join(ART, NAME + "_%s.png" % n), check_existing=True) if not NAME.startswith("plate") else image("bake_" + n, 8) for n in ("marks", "dents"))   # electroplates have none
dents.colorspace_settings.name = "Non-Color"
skins = [paint(m, marks, dents) for m in bpy.data.materials if m.name not in LIT and m.users]
dump = image("dump", 8)                                             # glowing parts aren't baked
for n in (g for g in LIT if g in bpy.data.materials):
    nt = bpy.data.materials[n].node_tree
    t = nt.nodes.get("bake") or nt.nodes.new("ShaderNodeTexImage")
    t.name, t.image = "bake", dump
    nt.nodes.active = t
sc.render.bake.margin = 6 if SIZE > 2048 else 4
result = {}
for which, samples in (("color", 12), ("orm", 12), ("paint", 12), ("normal", 12)):
    img = image("bake_" + which)
    for aim, _ in skins:
        aim(which, img)
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    bpy.ops.object.bake(type="NORMAL" if which == "normal" else "EMIT", use_clear=True)
    px = np.empty(SIZE * SIZE * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    result[which] = px.reshape(SIZE, SIZE, 4)
    print("BAKED", which, result[which][..., :3].mean((0, 1)).round(3), flush=True)


def save(name, rgb, alpha=1.0):
    img = bpy.data.images.new(name, SIZE, SIZE, alpha=True, is_data=True)  # is_data: written as it is
    img.alpha_mode = "CHANNEL_PACKED"
    px = np.ones((SIZE, SIZE, 4), dtype=np.float32)
    px[..., :3], px[..., 3] = np.clip(rgb, 0, 1), np.clip(alpha, 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = os.path.join(OUT, name), "PNG"
    img.save()
    bpy.data.images.remove(img)


c = np.clip(result["color"][..., :3], 0, 1)
save(NAME + "_color.png", np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055), result["paint"][..., 0])
save(NAME + "_orm.png", result["orm"][..., :3])
save(NAME + "_normal.png", result["normal"][..., :3])
for _, done in skins:
    done()
for n in (g for g in LIT if g in bpy.data.materials):
    nt = bpy.data.materials[n].node_tree
    nt.nodes.remove(nt.nodes["bake"])
for i in list(bpy.data.images):
    if i.name.startswith("bake_") or i.name == "dump":
        bpy.data.images.remove(i)
for o, at in zip(objs, home):
    o.location = at
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, NAME + ".blend"), compress=True)
print("BAKE DONE")
