"""Paints the yard's small things: bakes art/props.blend's paint, chips, rust and shade -> maps/props/<piece>_color.png, _orm.png, _normal.png.

    blender -b art/props.blend --python tools/bake_props.py [-- Container ContainerOpen Tank Drums]

The hangar's and the bridges' enamel over gunmetal, left outdoors: chipped along its edges, run down by the rain, and rusting where
water sits, but not as far gone as the ship. HULL is painted off-white, and how much of that is still there goes in the colour's
alpha, so build/props.gd can make it any colour and leave the rust, frames and lettering alone. It's all done on the processor.
Doesn't change the .blend.
"""
import bpy, os, sys
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "maps", "props")
os.makedirs(OUT, exist_ok=True)
SIZES = {"Container": 3072, "ContainerOpen": 3072, "Tank": 3072, "Drums": 2048,
         "FusionTower": 3072, "Reactor": 3072}                              # these are in art/arena.blend, by make_arena.py
WORN, GRIME, RUSTY = 1.25, 1.0, 1.0                                       # more is more
LOOKS = {                                                                 # colour, colour where it's blotchy, roughness, metalness
    "HULL": ((.60, .585, .54), (.47, .455, .415), .52, 0), "CREAM": ((.60, .585, .54), (.47, .455, .415), .52, 0),
    "LINING": ((.20, .195, .18), (.135, .13, .12), .66, .1), "DECK": ((.125, .12, .112), (.085, .08, .074), .72, .3),
    "FRAME": ((.105, .108, .114), (.070, .072, .077), .47, .45), "STEEL": ((.29, .287, .278), (.19, .188, .18), .40, .7),
    "TRIM": ((.036, .037, .040), (.024, .025, .027), .55, .25), "INK": ((.055, .055, .058), (.08, .08, .08), .6, 0),
    "HAZARD": ((.72, .40, .025), (.60, .32, .02), .55, 0), "LINE": ((.72, .40, .025), (.60, .32, .02), .55, 0)}
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [n for n in SIZES if n in bpy.data.objects]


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
    add, mul, less = lambda a, b: m_("ADD", a, b), lambda a, b: m_("MULTIPLY", a, b), lambda a, b: m_("SUBTRACT", a, b)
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
    geo, bevel = new("ShaderNodeNewGeometry"), new("ShaderNodeBevel", Radius=.014)
    bevel.samples = 8
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    put(dot.inputs[0], bevel.outputs[0])
    put(dot.inputs[1], geo.outputs["Normal"])
    edge = ramp(less(1.0, dot.outputs["Value"]), .0, .12)
    ao, wide = new("ShaderNodeAmbientOcclusion", Distance=.16), new("ShaderNodeAmbientOcclusion", Distance=1.1)
    ao.samples = wide.samples = 10
    corner = less(1.0, ao.outputs["AO"])
    blotch, fine, mid = noise(1.1), noise(17, 6, shift=3), noise(4.2, 6, shift=5)
    streak, thin = noise(3.4, 6, (2.2, 2.2, .10), 7), noise(9, 5, (2.0, 2.0, .07), 11)    # long drips down the walls
    up = new("ShaderNodeSeparateXYZ", Vector=where).outputs[2]
    chip = ramp(add(mul(edge, .60), add(mul(fine, .55), mul(noise(2.6, shift=5), .55))), .95 - .08 * WORN, 1.0 - .08 * WORN)
    chip = mul(chip, ramp(edge, .05, .25))                                # only ever on edges
    grime = add(mul(corner, 1.0), mul(ramp(streak, .50, .78), .50))
    grime = add(grime, mul(ramp(add(up, mul(mid, .5)), .75, .1), .40))    # splashed from the ground
    grime = m_("MINIMUM", mul(mul(grime, add(.45, blotch)), GRIME), 1.0)
    base, dull, rough, metal = LOOKS[m.name]
    painted = m.name in ("HULL", "CREAM")
    color = mix(ramp(blotch, .3, .7), base, dull)
    if painted:                                                           # each panel a touch lighter or darker than the next
        color = new("ShaderNodeHueSaturation", Color=color, Value=add(.93, mul(geo.outputs["Random Per Island"], .12))).outputs[0]
    if m.name in ("HAZARD", "LINE"):                                      # yellow paint, flaking off what's under it
        xyz = new("ShaderNodeSeparateXYZ", Vector=where).outputs
        rag = mul(less(noise(26, 6, shift=21), .5), .09)
        stripe = 1.0 if m.name == "LINE" else ramp(m_("PINGPONG", mul(add(add(add(xyz[0], xyz[1]), xyz[2]), rag), 5.2), .5), .23, .27)
        gone = ramp(add(mul(noise(9, 8, shift=23), .6), mul(noise(1.9, 4, shift=25), .55)), .68, .72)
        color = mix(mul(stripe, less(1.0, gone)), (.034, .034, .036), color)
    color = mix(mul(grime, .80 if painted else .5), color, (.155, .125, .09) if painted else (.080, .064, .050))
    if m.name == "INK":                                                   # worn stencilling
        color = mix(mul(ramp(fine, .56, .70), .65), color, (.50, .485, .43))
    # Rust: where water sits, round the edges, and in runs down from there.
    much = add(add(mul(noise(1.5, 8, shift=23), .72), mul(mid, .24)), add(mul(edge, .10), add(mul(corner, .12), mul(ramp(streak, .45, .75), .12))))
    lean = {"HULL": 0, "CREAM": .02, "INK": .02, "STEEL": .005, "FRAME": .03, "LINING": -.03, "DECK": .0}.get(m.name, .03)
    rim = ramp(much, .635 + lean - .03 * RUSTY, .675 + lean - .03 * RUSTY)
    rust = ramp(add(much, mul(less(fine, .5), .14)), .665 + lean - .03 * RUSTY, .695 + lean - .03 * RUSTY)
    weep = mul(ramp(thin, .57, .72), ramp(much, .52, .66))                # brown water running from it
    color = mix(mul(add(mul(rim, .45), mul(weep, .5)), .9 if painted else .5), color, (.24, .115, .045))
    deep = mix(ramp(mid, .35, .65), (.165, .062, .022), (.075, .032, .018))
    deep = mix(mul(ramp(fine, .5, .75), .6), deep, (.26, .105, .035))
    color = mix(rust, color, deep)
    if painted:
        color = mix(chip, color, mix(fine, (.07, .068, .065), (.18, .165, .15)))
        metal = mul(chip, .6)
    else:
        color = mix(mul(mul(edge, less(1.0, rust)), mul(fine, .60)), color, (.34, .34, .335))
        metal = mul(metal, less(1.0, rust))
    if m.name == "DECK":                                                  # scuffed
        color = mix(mul(ramp(noise(5, 7, (.2, 1, 1), 31), .52, .7), .45), color, (.23, .22, .20))
    still = 0.0
    if m.name == "HULL":                                                  # how much of the paint's still there to be coloured
        still = mul(mul(less(1.0, rust), less(1.0, chip)), less(1.0, mul(add(mul(rim, .45), mul(weep, .5)), .8)))
        still = mul(still, less(1.0, mul(grime, .55)))
    rough = add(add(rough - .06, mul(fine, .14)), add(mul(grime, .22), mul(rust, .30)))
    height = less(add(mul(fine, .22), mul(noise(1.6, 2, shift=2), 1.6 if painted else .5)), add(mul(chip, .7), mul(rust, less(.75, mul(fine, 1.2)))))
    bump = new("ShaderNodeBump", Height=height, Distance=.006, Strength=.8, Normal=bevel.outputs[0])
    shade = new("ShaderNodeCombineColor", Red=mul(add(.25, mul(ao.outputs["AO"], .75)), add(.35, mul(wide.outputs["AO"], .65))), Green=m_("MINIMUM", rough, .95), Blue=metal).outputs[0]
    kept = new("ShaderNodeCombineColor", Red=still, Green=still, Blue=still).outputs[0]
    surface = new("ShaderNodeBsdfPrincipled", Base_Color=color, Roughness=rough, Metallic=metal, Normal=bump.outputs[0])
    emit, out, target = new("ShaderNodeEmission"), new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = target
    def aim(which, img):
        target.image = img
        if which == "normal":
            nt.links.new(surface.outputs[0], out.inputs[0])
        else:
            put(emit.inputs["Color"], {"color": color, "orm": shade, "kept": kept}[which])
            nt.links.new(emit.outputs[0], out.inputs[0])
    return aim


sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.render.threads_mode, sc.render.threads = "FIXED", 12                  # leaves some for whatever else is running
sc.render.bake.margin = 6
sc.cycles.use_denoising = False
sc.cycles.samples = 6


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
        px[..., 3] = np.clip(alpha, 0, 1)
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
    o, size, got = bpy.data.objects[name], SIZES[name], {}
    for other in bpy.data.objects:
        other.hide_render = other != o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    for which in ("color", "kept", "orm", "normal"):
        img = bpy.data.images.new("bake", size, size, alpha=False, float_buffer=True, is_data=True)
        for aim in skins.values():
            aim(which, img)
        bpy.ops.object.bake(type="NORMAL" if which == "normal" else "EMIT", use_clear=True)
        px = np.empty(size * size * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        got[which] = np.clip(px.reshape(size, size, 4)[..., :3], 0, 1)
        bpy.data.images.remove(img)
    c = got["color"]
    c = np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
    save(name.lower() + "_color.png", c, got["kept"][..., 0])
    save(name.lower() + "_orm.png", got["orm"])
    save(name.lower() + "_normal.png", got["normal"])
    print("BAKED", name, flush=True)
