"""Paints the wreck kit: bakes art/wreck.blend's paint, rust, wear and shade -> maps/wreck/<piece>_color.png, _orm.png, _normal.png.

    blender -b art/wreck.blend --python tools/bake_wreck.py [-- Inside Mount Peel Fins Torn]
    blender -b art/wreck_parts.blend --python tools/bake_wreck.py [-- Door Holed Frame Parts]
    blender -b art/wreck_engine.blend --python tools/bake_wreck.py [-- Stern Bell]
    blender -b art/wreck_bow.blend --python tools/bake_wreck.py
    blender -b art/wreck_crane.blend --python tools/bake_wreck.py
    blender -b art/wreck_cargo.blend --python tools/bake_wreck.py
    blender -b art/wreck_scrap.blend --python tools/bake_wreck.py

Faded ochre over a pale undercoat and red primer, left out for decades: it's flaking off in layers, with rust along the plates' edges, and
bare burnt metal where it's torn (the "tear" make_wreck.py leaves on the mesh). maps/wreck/hull.gdshader weathers each one a bit
differently on top, so they don't look like copies. _color's alpha is how likely rust is there, for the
shader's own: it starts at the plates' edges and what's bolted on, and runs down. Doesn't change the .blend, so pieces can be painted at the same time.
"""
import bpy, os, sys
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "maps", "wreck")
os.makedirs(OUT, exist_ok=True)
SIZES = {"Inside": 4096, "Holed": 4096, "Frame": 4096, "Door": 4096, "Open": 4096, "Cargo": 4096, "Scrap": 4096, "Bell": 3072}
RUSTY = 1.45                                                              # more is rustier
LOOKS = {                                                                 # colour, colour where it's blotchy, roughness, metalness
    "OCHRE": ((.37, .225, .075), (.28, .165, .062), .68, 0), "PALE": ((.36, .275, .155), (.27, .20, .115), .68, 0), "GREY": ((.23, .24, .24), (.155, .16, .16), .55, .2),
    "PRIMER": ((.205, .078, .044), (.145, .060, .038), .74, 0), "FRESH": ((.45, .27, .055), (.40, .235, .055), .55, 0),
    "LINING": ((.155, .14, .12), (.10, .088, .075), .72, .2), "RIB": ((.095, .083, .072), (.06, .05, .043), .62, .4), "DECK": ((.125, .118, .108), (.085, .078, .07), .74, .3),
    "STEEL": ((.24, .23, .215), (.15, .14, .13), .45, .7), "CABLE": ((.018, .018, .018), (.03, .028, .026), .7, 0),
    "HAZARD": ((.60, .32, .02), (.5, .27, .02), .6, 0), "LINE": ((.52, .30, .03), (.42, .25, .03), .7, 0),
    "HEAT": ((.17, .155, .14), (.105, .092, .082), .50, .5), "SOOT": ((.030, .026, .024), (.016, .014, .013), .85, 0), "GLASS": ((.022, .032, .038), (.040, .046, .046), .20, 0),
    "GIRDER": ((.135, .080, .057), (.092, .061, .047), .72, .1), "CONCRETE": ((.27, .255, .225), (.175, .165, .145), .88, 0), "ROPE": ((.070, .064, .058), (.040, .036, .032), .62, .4),
    "SLATE": ((.105, .150, .190), (.070, .100, .128), .62, .05), "BONE": ((.40, .37, .305), (.30, .27, .215), .64, 0), "IRON": ((.068, .076, .084), (.044, .048, .053), .58, .35),
    "CANVAS": ((.120, .118, .062), (.080, .078, .043), .92, 0), "STRAP": ((.105, .082, .045), (.070, .055, .032), .88, 0)}
SCORCH = [(0, (.165, .15, .135)), (.10, (.20, .150, .085)), (.22, (.165, .080, .045)), (.34, (.095, .055, .085)), (.46, (.070, .088, .125)), (.60, (.125, .118, .115)), (.82, (.085, .072, .062)), (1, (.030, .026, .024))]   # an engine's bell, from its throat to its mouth
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [n for n in ("Inside", "Mount", "Peel", "Fins", "Torn", "Door", "Holed", "Frame", "Parts", "Stern", "Bell", "Bow", "Crane", "Cargo", "Scrap") if n in bpy.data.objects]


def paint(m):
    """Returns a function that points the material at one thing to bake."""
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
    add, mul = lambda a, b: m_("ADD", a, b), lambda a, b: m_("MULTIPLY", a, b)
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
    geo, bevel = new("ShaderNodeNewGeometry"), new("ShaderNodeBevel", Radius=.05)
    bevel.samples = 8
    near = new("ShaderNodeBevel", Radius=.32)                             # how near a plate's edge it is, more or less
    near.samples = 12
    def off(b):
        dot = nt.nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        put(dot.inputs[0], b.outputs[0])
        put(dot.inputs[1], geo.outputs["Normal"])
        return m_("SUBTRACT", 1.0, dot.outputs["Value"])
    edge, seam = ramp(off(bevel), 0, .12), ramp(off(near), 0, .10)
    ao, wide = new("ShaderNodeAmbientOcclusion", Distance=.7), new("ShaderNodeAmbientOcclusion", Distance=9.0)
    ao.samples = wide.samples = 12
    corner = m_("SUBTRACT", 1.0, ao.outputs["AO"])
    tear = new("ShaderNodeAttribute")
    tear.attribute_name = "tear"
    tear = tear.outputs["Fac"]

    def spot(name):
        n = new("ShaderNodeAttribute")
        n.attribute_name = name
        return new("ShaderNodeSeparateXYZ", Vector=n.outputs["Vector"]).outputs
    near_, far_ = spot("near"), spot("far")                               # how far it is to the plate's edges: make_wreck.py's mark()

    blotch, fine, mid = noise(.42), noise(9, 7, shift=3), noise(1.7, 6, shift=5)
    streak, thin = noise(1.25, 6, (1.5, 1.5, .075), 7), noise(5.0, 5, (1.3, 1.3, .05), 11)   # rain down the walls
    down, up = near_[1], far_[1]
    ends = m_("MINIMUM", near_[0], far_[0])
    wander = mul(m_("SUBTRACT", noise(.9, 5, shift=61), .5), 1.3)
    nearest = m_("SUBTRACT", 1.0, ramp(add(m_("MINIMUM", ends, m_("MINIMUM", down, up)), wander), 0, .9))
    runs = mul(m_("SUBTRACT", 1.0, ramp(add(down, wander), .3, 4.2)), ramp(streak, .47, .62))   # from the seam above,
    pooled = mul(m_("SUBTRACT", 1.0, ramp(add(up, wander), 0, 1.7)), .85)                       # and where the water sits
    source = m_("MAXIMUM", m_("MAXIMUM", nearest, mul(runs, .9)), m_("MAXIMUM", pooled, m_("MAXIMUM", mul(corner, 1.2), tear)))
    prone = add(mul(far_[2], m_("MINIMUM", source, 1.0)), mul(m_("SUBTRACT", 1.0, far_[2]), .5))
    if m.name == "GLASS":                                                 # it doesn't rust
        prone = mul(prone, 0.0)
    if m.name in ("CANVAS", "STRAP"):                                     # nor does cloth, but it does get dusty
        prone = mul(prone, .1)
    base, dull, rough, metal = LOOKS[m.name]
    painted = m.name in ("OCHRE", "PALE", "HAZARD", "LINE", "GREY", "PRIMER", "FRESH", "GIRDER", "SLATE", "BONE")
    color = mix(ramp(blotch, .3, .7), base, dull)
    if painted:                                                           # each plate its own shade, and bleached in patches
        hsv = new("ShaderNodeHueSaturation", Color=color, Value=add(.90, mul(geo.outputs["Random Per Island"], .14)),
                  Saturation=add(.88, mul(m_("FRACT", mul(geo.outputs["Random Per Island"], 7.3)), .16)))
        color = mix(mul(ramp(noise(.23, 5, shift=17), .45, .72), .45), hsv.outputs[0], (.38, .28, .15) if m.name in ("OCHRE", "PALE", "FRESH") else (.27, .14, .09) if m.name == "PRIMER" else (.165, .125, .100) if m.name == "GIRDER" else (.17, .20, .215) if m.name == "SLATE" else (.46, .42, .34) if m.name == "BONE" else (.33, .33, .31))
    color = mix(mul(ramp(streak, .46, .70), .16 if painted else .25), color, (.13, .085, .05))
    color = mix(mul(ramp(thin, .55, .72), .10), color, (.10, .06, .035))
    if m.name in ("HEAT", "SOOT"):                                        # make_engine.py's "scorch": how far down the bell it is
        heat = new("ShaderNodeAttribute")
        heat.attribute_name = "scorch"                                     # not "heat": Blender has its own of that name
        heat = heat.outputs["Fac"]
        far = add(heat, add(mul(m_("SUBTRACT", noise(.45, 4, shift=71), .5), .30), mul(m_("SUBTRACT", noise(2.6, 5, (.25, 1, 1), 73), .5), .16)))
        if m.name == "HEAT":
            for (a, _), (b, tint) in zip(SCORCH, SCORCH[1:]):
                color = mix(mul(ramp(far, a, b), .80), color, tint)
        else:                                                             # burnt pale towards its mouth, with soot licking up it
            color = mix(mul(ramp(far, .55, 1.05), .75), color, (.105, .088, .075))
            color = mix(mul(ramp(noise(1.3, 6, (.12, 1, 1), 75), .5, .68), .6), color, (.014, .012, .011))
    if painted:                                                           # it flakes off in layers: the top coat to the undercoat, and that to the primer
        flaky = add(add(mul(noise(.8, 9, shift=41), .75), mul(noise(6.5, 4, shift=43), .16)), add(mul(seam, .11), add(mul(edge, .05), mul(m_("SUBTRACT", prone, .55), .13))))
        less = .035 if m.name == "FRESH" else 0.0
        soft = ramp(flaky, .50 + less, .58 + less)
        first, second = ramp(flaky, .578 + less, .588 + less), ramp(flaky, .622 + less, .632 + less)
        color = mix(mul(soft, .30), color, (.12, .06, .04) if m.name == "PRIMER" else (.15, .125, .11) if m.name == "GIRDER" else (.12, .145, .16) if m.name == "SLATE" else (.30, .235, .15))
        if m.name != "PRIMER":
            color = mix(mul(first, .8), color, (.25, .235, .21) if m.name in ("PALE", "BONE") else (.185, .19, .185) if m.name == "GIRDER" else (.36, .32, .25))   # the crane was grey once
        color = mix(mul(second, .9), color, (.17, .075, .046))
        # Scuffs and scrapes, every way, where things have knocked against it.
        scrape = mul(ramp(noise(3.0, 6, (.22, 1, 1.0), 51), .60, .67), ramp(noise(.5, 3, shift=53), .5, .62))
        color = mix(mul(scrape, .55), color, (.20, .165, .12))
    # Rust: from the edges in, in blotches, and more of it towards a tear.
    much = add(add(mul(noise(.55, 8, shift=23), .56), mul(mid, .30)), add(add(mul(seam, .15), mul(m_("SUBTRACT", prone, .5), .22)), add(mul(corner, .13), mul(tear, .30))))
    much = add(much, mul(ramp(streak, .45, .75), .03))
    rim = ramp(much, .655 - .06 * RUSTY, .70 - .06 * RUSTY)               # first the paint goes dull and brown,
    rust = ramp(add(much, mul(m_("SUBTRACT", fine, .5), .16)), .70 - .06 * RUSTY, .735 - .06 * RUSTY)   # then it's gone, with a ragged edge
    deep = mix(ramp(mid, .35, .65), (.175, .062, .020), (.085, .034, .017))
    deep = mix(mul(ramp(fine, .5, .75), .7), deep, (.29, .115, .035))
    share = 1.0 if painted else .30 if m.name == "HEAT" else .10 if m.name == "SOOT" else .12 if m.name in ("GLASS", "CONCRETE") else 0.0 if m.name in ("CANVAS", "STRAP") else .75
    color = mix(mul(rim, .55 * share), color, (.27, .125, .042))
    color = mix(mul(rust, share), color, deep)
    chip = mul(ramp(add(mul(edge, .55), mul(fine, .75)), .72, .80), ramp(edge, .1, .4))
    color = mix(mul(chip, .8), color, mix(fine, (.06, .04, .03), (.20, .165, .13)))
    burnt = ramp(add(tear, mul(m_("SUBTRACT", mid, .5), .5)), .62, .92)   # and right at the tear, scorched bare metal
    color = mix(mul(burnt, .85), color, mix(ramp(fine, .4, .65), (.028, .022, .02), (.13, .095, .075)))
    color = mix(mul(corner, .65), color, (.045, .032, .024))
    if m.name == "DECK":                                                  # scuffed by whatever drives over it
        color = mix(mul(ramp(noise(2.2, 7, (.25, 1, 1), 31), .52, .7), .45), color, (.23, .215, .195))
    rough = add(add(rough - .06, mul(fine, .14)), mul(rust, .22))
    rough = m_("MINIMUM", rough, .95)
    metal = m_("MAXIMUM", mul(m_("SUBTRACT", 1.0, rust), metal), add(mul(chip, .5), mul(burnt, .45)))
    height = add(mul(noise(.33, 2, shift=2), 5.0 if painted else 1.5), add(mul(fine, .35), mul(rust, mul(fine, 1.1))))   # big plates are never flat, and rust is rough
    height = m_("SUBTRACT", height, mul(rust, .9))
    if painted:
        height = m_("SUBTRACT", height, mul(add(first, second), .45))   # each layer has an edge
    bump = new("ShaderNodeBump", Height=height, Distance=.02, Strength=.8, Normal=bevel.outputs[0])
    shade = new("ShaderNodeCombineColor", Red=mul(add(.25, mul(ao.outputs["AO"], .75)), add(.22, mul(wide.outputs["AO"], .78))), Green=rough, Blue=metal).outputs[0]
    surface = new("ShaderNodeBsdfPrincipled", Base_Color=color, Roughness=rough, Metallic=metal, Normal=bump.outputs[0])
    emit, out, target = new("ShaderNodeEmission"), new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = target
    def aim(which, img):
        target.image = img
        if which == "normal":
            nt.links.new(surface.outputs[0], out.inputs[0])
        else:
            put(emit.inputs["Color"], color if which == "color" else prone if which == "prone" else shade)
            nt.links.new(emit.outputs[0], out.inputs[0])
    return aim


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
sc.render.bake.margin = 5
sc.cycles.use_denoising = False
sc.cycles.samples = 10


def save(name, rgb, alpha=None):
    if name.endswith("_orm.png"):                                         # it only holds soft things: half the size is plenty
        n = len(rgb) // 2
        rgb = rgb.reshape(n, 2, n, 2, 3).mean((1, 3))
    size = len(rgb)
    img = bpy.data.images.new(name, size, size, alpha=alpha is not None, is_data=True)
    img.alpha_mode = "CHANNEL_PACKED"
    px = np.ones((size, size, 4), dtype=np.float32)
    px[..., :3] = np.clip(rgb, 0, 1)
    if alpha is not None:
        px[..., 3] = .1 + .9 * alpha
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = os.path.join(OUT, name), "PNG"
    img.save()
    bpy.data.images.remove(img)


skins = {m.name: paint(m) for m in bpy.data.materials if m.name in LOOKS}
for m in bpy.data.materials:                                              # everything on a piece needs somewhere to bake to
    if m.name not in LOOKS and m.node_tree:
        m.node_tree.nodes.active = m.node_tree.nodes.new("ShaderNodeTexImage")
        m.node_tree.nodes.active.image = bpy.data.images.new("dump", 8, 8)
for name in names:
    SIZE = int(os.environ.get("WRECK_SIZE", 0)) or SIZES.get(name, 6144)      # a small one, to try things out
    o = bpy.data.objects[name]
    for other in bpy.data.objects:
        other.hide_render = other != o and other.name != "OTHER_" + name
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    rusts = None
    for which in ("prone", "color", "orm", "normal"):
        img = bpy.data.images.new("bake", SIZE, SIZE, alpha=False, float_buffer=True, is_data=True)
        for aim in skins.values():
            aim(which, img)
        bpy.ops.object.bake(type="NORMAL" if which == "normal" else "EMIT", use_clear=True)
        px = np.empty(SIZE * SIZE * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        c = np.clip(px.reshape(SIZE, SIZE, 4)[..., :3], 0, 1)
        if which == "prone":
            rusts = c[..., 0].copy()
            bpy.data.images.remove(img)
            continue
        if which == "color":
            c = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
        save("%s_%s.png" % (name.lower(), which), c, rusts if which == "color" else None)
        bpy.data.images.remove(img)
    print("BAKED", name, flush=True)
