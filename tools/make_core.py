"""Makes build/core.png, the picture of a core. Two steps, as Blender's Python has no Pillow:
    blender -b --factory-startup -P tools/make_core.py -- cell raw.png 512 8 "<Blender>/5.0/datafiles/studiolights/world/interior.exr"
    python tools/make_core.py raw.png build/core.png
"""
import sys
if "--" not in sys.argv: # the second: its light spreads a little past what's lit, then it's cut to size
    from PIL import Image, ImageChops, ImageFilter
    im = Image.open(sys.argv[1]).convert("RGBA"); n = im.width; r, g, b, a = im.split()
    lit = ImageChops.multiply(ImageChops.subtract(b, r).point(lambda v: min(255, int(max(0, v - 90) * 1.9))), a)
    halo = ImageChops.lighter(lit.filter(ImageFilter.GaussianBlur(n * .022)), lit.filter(ImageFilter.GaussianBlur(n * .05)).point(lambda v: int(v * .75)))
    glow = Image.merge("RGBA", (*[Image.new("L", im.size, v) for v in (30, 150, 255)], halo.point(lambda v: int(v * .75))))
    top = glow.copy(); top.putalpha(ImageChops.multiply(halo.point(lambda v: int(v * .30)), a))
    out = Image.alpha_composite(Image.alpha_composite(glow, im), top); x0, y0, x1, y1 = im.getbbox(); m = int(max(x1 - x0, y1 - y0) * 1.05); x, y = (x0 + x1) // 2 - m // 2, (y0 + y1) // 2 - m // 2
    out.crop((x, y, x + m, y + m)).resize((256, 256), Image.LANCZOS).save(sys.argv[2]); sys.exit()
import bpy, bmesh, sys, math
from mathutils import Vector, Matrix
which, out, size, threads, room = sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.read_factory_settings(use_empty=True); S = bpy.context.scene
root = bpy.data.objects.new("root", None); S.collection.objects.link(root)

def metal(name, base, edge, dirt, rough, heat=False):
    m = bpy.data.materials.new(name); m.use_nodes = True; n, l = m.node_tree.nodes, m.node_tree.links; b = n["Principled BSDF"]; b.inputs["Metallic"].default_value = 1
    co = n.new("ShaderNodeTexCoord")
    def noise(scale, detail=8, stretch=(1,1,1), turn=0):
        mp = n.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = stretch; mp.inputs["Rotation"].default_value = (0,0,turn); l.new(co.outputs["Object"], mp.inputs["Vector"])
        t = n.new("ShaderNodeTexNoise"); t.inputs["Scale"].default_value = scale; t.inputs["Detail"].default_value = detail; l.new(mp.outputs["Vector"], t.inputs["Vector"]); return t.outputs["Fac"]
    def span(v, a, z, c=0, d=1):
        r = n.new("ShaderNodeMapRange"); r.inputs["From Min"].default_value = a; r.inputs["From Max"].default_value = z; r.inputs["To Min"].default_value = c; r.inputs["To Max"].default_value = d; l.new(v, r.inputs["Value"]); return r.outputs["Result"]
    def sums(op, a, c):
        q = n.new("ShaderNodeMath"); q.operation = op; q.use_clamp = True
        for i, v in enumerate((a, c)):
            if isinstance(v, (int, float)): q.inputs[i].default_value = v
            else: l.new(v, q.inputs[i])
        return q.outputs[0]
    def mix(f, a, c):
        x = n.new("ShaderNodeMix"); x.data_type = "RGBA"; l.new(f, x.inputs["Factor"])
        for k, v in (("A", a), ("B", c)):
            if isinstance(v, tuple): x.inputs[k].default_value = (*v, 1)
            else: l.new(v, x.inputs[k])
        return x.outputs["Result"]
    bev = n.new("ShaderNodeBevel"); bev.inputs["Radius"].default_value = .018; bev.samples = 8; geo = n.new("ShaderNodeNewGeometry"); dot = n.new("ShaderNodeVectorMath"); dot.operation = "DOT_PRODUCT"
    l.new(bev.outputs["Normal"], dot.inputs[0]); l.new(geo.outputs["Normal"], dot.inputs[1])
    wear = sums("MULTIPLY", span(dot.outputs["Value"], .998, .93), span(noise(15), .34, .54))
    ao = n.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = .16; ao.samples = 8
    grime = sums("MULTIPLY", span(ao.outputs["AO"], .85, .35), span(noise(6), .25, .6, .55, 1))
    scr = sums("MAXIMUM", span(noise(6, 2, (1,60,1), .5), .67, .70), span(noise(5, 2, (70,1,1), -.25), .68, .71))
    patch = span(noise(3.2), .38, .66)
    col = mix(patch, base, tuple(c*.80 for c in base))
    if heat: # steel that's been hot: straw, then purple, then blue
        ra = n.new("ShaderNodeValToRGB"); e = ra.color_ramp.elements; e[0].position = .40; e[0].color = (*base,1); e[1].position = .72; e[1].color = (.10,.20,.38,1)
        for at, c in ((.47,(.34,.42,.53)),(.53,(.27,.34,.50)),(.60,(.17,.23,.44))): k = e.new(at); k.color = (*c,1)
        l.new(noise(1.5, 4), ra.inputs["Fac"]); col = mix(span(noise(2.6), .42, .68, .0, .55), col, ra.outputs["Color"])
    col = mix(sums("MULTIPLY", scr, .45), col, edge); col = mix(wear, col, edge); col = mix(grime, col, dirt); l.new(col, b.inputs["Base Color"])
    r = sums("ADD", span(patch, 0, 1, rough, rough+.16), sums("MULTIPLY", grime, .3)); l.new(sums("SUBTRACT", r, sums("ADD", sums("MULTIPLY", wear, .10), sums("MULTIPLY", scr, .16))), b.inputs["Roughness"])
    bump = n.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = .07; bump.inputs["Distance"].default_value = .02
    l.new(sums("SUBTRACT", sums("MULTIPLY", noise(70), .45), sums("MULTIPLY", scr, .5)), bump.inputs["Height"]); l.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m
BRONZE = metal("lip", (.26,.33,.42), (.75,.82,.90), (.015,.019,.027), .27)
GUN = metal("gun", (.045,.053,.066), (.36,.42,.50), (.006,.008,.011), .38)
COPPER = metal("coil", (.46,.52,.60), (.88,.92,.97), (.020,.025,.034), .22)
STEEL = metal("steel", (.36,.43,.52), (.80,.86,.93), (.022,.027,.036), .25, True)
BAND = metal("band", (.10,.17,.28), (.55,.68,.84), (.010,.014,.022), .28)
GLOW = bpy.data.materials.new("glow"); GLOW.use_nodes = True; g = GLOW.node_tree.nodes["Principled BSDF"]
g.inputs["Base Color"].default_value = (.01,.003,.0,1); g.inputs["Emission Color"].default_value = (1,.27,.004,1); g.inputs["Emission Strength"].default_value = 1.25

def solid(pts, z0, z1, m, bevel=.03, hole=None, cut=None, at=(0,0), turn=0):
    c, s = math.cos(turn), math.sin(turn); go = lambda ps: [(x*c-y*s+at[0], x*s+y*c+at[1]) for x, y in ps]
    pts = go(pts); n = len(pts); v = [(x,y,z0) for x,y in pts]+[(x,y,z1) for x,y in pts]; f = []
    if hole:
        h = go(hole); v += [(x,y,z0) for x,y in h]+[(x,y,z1) for x,y in h]
        for i in range(n): j = (i+1)%n; f += [(i,j,n+j,n+i),(2*n+j,2*n+i,3*n+i,3*n+j),(n+i,n+j,3*n+j,3*n+i),(j,i,2*n+i,2*n+j)]
    else: f = [tuple(range(n-1,-1,-1)), tuple(range(n,2*n))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]
    me = bpy.data.meshes.new("p"); me.from_pydata(v,[],f); bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("p", me); S.collection.objects.link(o); o.parent = root
    if m is None: o.hide_render = True; return o
    me.materials.append(m)
    for k in cut or []: q = o.modifiers.new("c","BOOLEAN"); q.operation = "DIFFERENCE"; q.object = k; q.solver = "EXACT"
    if bevel:
        q = o.modifiers.new("b","BEVEL"); q.width = bevel; q.segments = 2; q.limit_method = "ANGLE"; q.angle_limit = math.radians(30)
    for p in me.polygons: p.use_smooth = True
    q = o.modifiers.new("w","WEIGHTED_NORMAL"); q.keep_sharp = True
    return o
rect = lambda w, h: [(-w,-h),(w,-h),(w,h),(-w,h)]
ONE = [(-.25,.09),(-.13,.21),(-.07,.21),(-.07,-.21),(-.16,-.21),(-.16,.085),(-.20,.045)]
THREE = [(-.025,.21),(.10,.21),(.19,.12),(.19,.05),(.14,0),(.19,-.05),(.19,-.12),(.10,-.21),(-.025,-.21),(-.025,-.12),(.07,-.12),(.10,-.09),(.10,-.07),(.07,-.045),(.01,-.045),(.01,.045),(.07,.045),(.10,.07),(.10,.09),(.07,.12),(-.025,.12)]
def face(shape, k, z, x=0): # the field the sign's cut into, lit from under
    big = lambda ps: [(px*k+x+.03*k, py*k) for px, py in ps]
    solid(shape, z-.12, z, GUN, .010, cut=[solid(big(ONE), z-.055, z+.2, None), solid(big(THREE), z-.055, z+.2, None)])
    for ps in (ONE, THREE): solid(big(ps), z-.056, z-.050, GLOW, 0)
def screw(x, y, z, r=.055):
    solid([(r*math.cos(i*math.pi/3), r*math.sin(i*math.pi/3)) for i in range(6)], z-.03, z+.03, GUN, .012, at=(x,y))


SILVER = metal("silver", (.40,.46,.54), (.85,.90,.96), (.030,.036,.046), .27)
CARBON = metal("carbon", (.030,.034,.042), (.20,.23,.28), (.006,.007,.010), .36)
def light(name, color, power):
    m = bpy.data.materials.new(name); m.use_nodes = True; p = m.node_tree.nodes["Principled BSDF"]; p.inputs["Base Color"].default_value = (0,.02,.04,1); p.inputs["Emission Color"].default_value = (*color,1); p.inputs["Emission Strength"].default_value = power; return m
CYAN = light("cyan", (.04,.62,1), 1.5); HOT = light("hot", (.86,.99,1), 1.7)
def tube(prof, m, bevel=.018, n=72): # something round about the cell's length, from (radius, along)
    v = []; k = len(prof)
    for q in range(n): a = 2*math.pi*q/n; v += [(r*math.cos(a), r*math.sin(a), z) for r, z in prof]
    f = [(q*k+j, q*k+(j+1)%k, ((q+1)%n)*k+(j+1)%k, ((q+1)%n)*k+j) for q in range(n) for j in range(k)]
    me = bpy.data.meshes.new("t"); me.from_pydata(v,[],f); bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); me.materials.append(m)
    o = bpy.data.objects.new("t", me); S.collection.objects.link(o); o.parent = root
    if bevel: q = o.modifiers.new("b","BEVEL"); q.width = bevel; q.segments = 3; q.limit_method = "ANGLE"; q.angle_limit = math.radians(25)
    for p in me.polygons: p.use_smooth = True
    q = o.modifiers.new("w","WEIGHTED_NORMAL"); q.keep_sharp = True; return o
def panel(pts, r0, r1, m, ang, s, bevel=.016): # a plate standing off the side of it: pts are (across, along)
    o = solid([(x, y*s) for x, y in pts], r0, r1, m, bevel); a = math.radians(ang)
    o.matrix_local = Matrix(((-math.sin(a),0,math.cos(a),0),(math.cos(a),0,math.sin(a),0),(0,1,0,0),(0,0,0,1))); return o
box_ = lambda w, a, c: [(-w,a),(w,a),(w,c),(-w,c)]

# what's in the glass: blue and purple light, with lightning through it
core = bpy.data.materials.new("core"); core.use_nodes = True; n, l = core.node_tree.nodes, core.node_tree.links; p = n["Principled BSDF"]; p.inputs["Base Color"].default_value = (0,.01,.03,1); p.inputs["Roughness"].default_value = .5
co = n.new("ShaderNodeTexCoord"); no = n.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value = 1.9; no.inputs["Detail"].default_value = 3; l.new(co.outputs["Object"], no.inputs["Vector"])
ra = n.new("ShaderNodeValToRGB"); e = ra.color_ramp.elements; e[0].position = .36; e[0].color = (.16,.05,.62,1); e[1].position = .62; e[1].color = (.03,.62,1,1); k = e.new(.47); k.color = (.02,.20,.85,1); l.new(no.outputs["Fac"], ra.inputs["Fac"])
nb = n.new("ShaderNodeTexNoise"); nb.inputs["Scale"].default_value = 1.75; nb.inputs["Detail"].default_value = 4; nb.inputs["Roughness"].default_value = .62; nb.inputs["Distortion"].default_value = .5; l.new(co.outputs["Object"], nb.inputs["Vector"])
def m_(op, a, c):
    q = n.new("ShaderNodeMath"); q.operation = op
    for ix, v in enumerate((a, c)):
        if v is None: continue
        if isinstance(v, (int, float)): q.inputs[ix].default_value = v
        else: l.new(v, q.inputs[ix])
    return q.outputs[0]
off = m_("ABSOLUTE", m_("SUBTRACT", nb.outputs["Fac"], .5), None)
def fall(a, z): r = n.new("ShaderNodeMapRange"); r.inputs["From Min"].default_value = a; r.inputs["From Max"].default_value = z; l.new(off, r.inputs["Value"]); return r.outputs["Result"]
line, haze = fall(.0085, .0015), fall(.06, .0)
mx = n.new("ShaderNodeMix"); mx.data_type = "RGBA"; l.new(line, mx.inputs["Factor"]); m2 = n.new("ShaderNodeMix"); m2.data_type = "RGBA"; m2.inputs["B"].default_value = (.10,.80,1,1); l.new(ra.outputs["Color"], m2.inputs["A"]); l.new(m2.outputs["Result"], mx.inputs["A"]); mx.inputs["B"].default_value = (.70,.96,1,1); l.new(mx.outputs["Result"], p.inputs["Emission Color"])
lw = n.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = .35
gr = n.new("ShaderNodeVectorMath"); gr.operation = "LENGTH"; ms = n.new("ShaderNodeVectorMath"); ms.operation = "SUBTRACT"; ms.inputs[1].default_value = (0,-.45,0); l.new(co.outputs["Object"], ms.inputs[0]); l.new(ms.outputs[0], gr.inputs[0])
mid = n.new("ShaderNodeMapRange"); mid.interpolation_type = "SMOOTHSTEP"; mid.inputs["From Min"].default_value = .62; mid.inputs["From Max"].default_value = .0; l.new(gr.outputs["Value"], mid.inputs["Value"])
face_ = m_("SUBTRACT", 1.0, lw.outputs["Facing"]); l.new(m_("MULTIPLY", mid.outputs["Result"], .8), m2.inputs["Factor"]); l.new(m_("ADD", m_("ADD", m_("MULTIPLY", face_, .55), m_("ADD", .12, m_("MULTIPLY", mid.outputs["Result"], .55))), m_("ADD", m_("MULTIPLY", haze, .22), m_("MULTIPLY", line, .85))), p.inputs["Emission Strength"])
tube([(0.01,-.75),(.45,-.75),(.45,.75),(.01,.75)], core, 0)
glass = bpy.data.materials.new("glass"); glass.use_nodes = True; g2 = glass.node_tree.nodes["Principled BSDF"]; g2.inputs["Base Color"].default_value = (.86,.95,1,1); g2.inputs["Roughness"].default_value = .02; g2.inputs["Transmission Weight"].default_value = 1; g2.inputs["IOR"].default_value = 1.22
tube([(.01,-.76),(.54,-.76),(.54,.76),(.01,.76)], glass, 0)
# the sign in the middle, upright on the screen though the cell isn't
axis = Vector((.64,.30,.70)).normalized(); lean = math.atan2(axis.x, axis.z)
def sign(pts): c, q = math.cos(lean), math.sin(lean); o = solid([(1.22*(x*c-y*q), 1.22*(x*q+y*c)) for x, y in pts], .462, .480, HOT, 0); o.rotation_euler = (math.pi/2,0,0)
sign([(.06,.21),(-.115,-.03),(-.015,-.03),(-.06,-.21),(.115,.035),(.015,.035)])
for t0 in (118, 298): # and two arms curling round it
    N = 14; out_ = [(.265*math.cos(math.radians(t0+q*118/N)), .265*math.sin(math.radians(t0+q*118/N))) for q in range(N+1)]
    in_ = [((.262-.055*math.sin(math.pi*min(q/N*1.25,1)))*math.cos(math.radians(t0+q*118/N)), (.262-.055*math.sin(math.pi*min(q/N*1.25,1)))*math.sin(math.radians(t0+q*118/N))) for q in range(N,-1,-1)]
    sign(out_[1:-1]+in_[1:-1])

PLATE = [(-.22,1.13),(.22,1.13),(.33,1.02),(.33,.80),(.25,.68),(.19,.53),(.12,.47),(-.12,.47),(-.19,.53),(-.25,.68),(-.33,.80),(-.33,1.02)]
INSET = [(-.16,1.07),(.16,1.07),(.23,.99),(.23,.80),(.15,.70),(-.15,.70),(-.23,.80),(-.23,.99)]
for s_ in (-1, 1):
    z = lambda ps: [(r, y*s_) for r, y in ps]
    tube(z([(.30,.70),(.565,.70),(.565,1.14),(.30,1.14)]), CARBON, .012)
    tube(z([(.50,.66),(.585,.66),(.605,.69),(.605,.75),(.50,.75)]), SILVER); tube(z([(.50,1.05),(.625,1.05),(.625,1.13),(.58,1.18),(.50,1.18)]), SILVER)
    tube(z([(.30,1.14),(.50,1.14),(.50,1.24),(.45,1.31),(.36,1.31),(.36,1.20),(.30,1.20)]), GUN); tube(z([(.355,1.20),(.385,1.20),(.385,1.318),(.355,1.318)]), SILVER, .006)
    tube(z([(.01,1.20),(.352,1.20),(.352,1.275),(.01,1.275)]), CYAN, .0); tube(z([(.13,1.27),(.16,1.27),(.16,1.295),(.13,1.295)]), GUN, .004)
    for a in (-90, 0, 90, 180):
        panel(PLATE, .46, .625, GUN, a, s_, .022); panel([(x*.93, .72+(y-.72)*.96) for x, y in PLATE], .615, .672, SILVER, a, s_, .016)
        panel(INSET, .662, .698, GUN, a, s_, .012); panel(box_(.070,.525,.585), .665, .688, GUN, a, s_, .008)
        for q in range(4): panel(box_(.125,.765+q*.069,.802+q*.069), .690, .712, CYAN, a, s_, .004)
        panel(box_(.040,.80,.98), .555, .605, SILVER, a+45, s_, .010); panel(box_(.018,.83,.95), .600, .614, CYAN, a+45, s_, 0)
front = Vector((0,-1,0)); front = (front-axis*front.dot(axis)).normalized(); Y = -front; X = Y.cross(axis)
root.matrix_world = Matrix((X, Y, axis)).transposed().to_4x4()
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); S.collection.objects.link(co); S.camera = co; co.location = (0,-10,0); co.rotation_euler = (math.pi/2,0,0); cam.lens = 36*10/3.0
def area(at, power, w, h, color):
    L = bpy.data.lights.new("a","AREA"); L.shape = "RECTANGLE"; L.energy = power; L.size = w; L.size_y = h; L.color = color; o = bpy.data.objects.new("a", L); S.collection.objects.link(o); o.location = at; o.rotation_euler = (-Vector(at)).to_track_quat("-Z","Y").to_euler()
area((-3.5,-4,4.5), 420, 1.2, 2.4, (.97,.98,1)); area((4,1.5,-2), 260, 1, 3, (.25,.65,1)); area((1,3,5), 260, 3, 1, (.6,.8,1))
for q in (-.5,.5):
    L = bpy.data.lights.new("spill","POINT"); L.energy = 7; L.color = (.08,.6,1); L.shadow_soft_size = .15; o = bpy.data.objects.new("spill", L); S.collection.objects.link(o); o.parent = root; o.location = (q,-.80,0)
W = bpy.data.worlds.new("w"); S.world = W; W.use_nodes = True; wn, wl = W.node_tree.nodes, W.node_tree.links
en = wn.new("ShaderNodeTexEnvironment"); en.image = bpy.data.images.load(sys.argv[-1]); mp = wn.new("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0,0,math.radians(70)); wc = wn.new("ShaderNodeTexCoord")
hs = wn.new("ShaderNodeHueSaturation"); hs.inputs["Saturation"].default_value = .15
wl.new(wc.outputs["Generated"], mp.inputs[0]); wl.new(mp.outputs[0], en.inputs[0]); wl.new(en.outputs[0], hs.inputs["Color"]); wl.new(hs.outputs[0], wn["Background"].inputs[0]); wn["Background"].inputs[1].default_value = .75
S.render.engine = "CYCLES"; S.cycles.device = "CPU"; S.cycles.samples = 64; S.cycles.use_denoising = True; S.render.threads_mode = "FIXED"; S.render.threads = int(threads); S.render.film_transparent = True
S.render.resolution_x = S.render.resolution_y = int(size); S.render.image_settings.color_mode = "RGBA"; S.view_settings.view_transform = "Khronos PBR Neutral"; S.view_settings.exposure = -.15
S.render.filepath = out; bpy.ops.render.render(write_still=True)
