"""Makes build/tech_1.png to tech_5.png, the pictures of tech points. Each is rendered, with its number and colour:
    blender -b --factory-startup -P tools/make_tech_points.py -- cell raw.png 384 4 "<Blender>/5.0/datafiles/studiolights/world/interior.exr" 2 ".03,.60,1"
then all of them are cut to the same square and made 256 across. The colours: 1 ".72,.80,.90", 2 ".03,.60,1", 3 "1,.12,.45", 4 "1,.045,.03",
5 ".26,.35,.52". tech_any.png has no number, and a smaller middle.
"""
import bpy, bmesh, sys, math
from mathutils import Vector, Matrix
which, out, size, threads, room = sys.argv[sys.argv.index("--")+1:][:5]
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
GUN = metal("gun", (.060,.070,.085), (.36,.42,.50), (.006,.008,.011), .38)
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


SILVER = metal("silver", (.17,.20,.245), (.66,.72,.80), (.018,.022,.029), .30)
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

tint = [float(v) for v in sys.argv[-1].split(",")]; pale = [v+(1-v)*.55 for v in tint]
LIT = light("lit", tint, 1.35); MID = light("mid", pale, 1.7); DIM = light("dim", tint, .16)
BLACK = metal("black", (.012,.014,.018), (.10,.12,.15), (.003,.004,.005), .32)
INK = bpy.data.materials.new("ink"); INK.use_nodes = True; INK.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.004,.005,.008,1); INK.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .6
def digit(tall, z, y=0):
    bpy.ops.object.text_add(location=(0,y,z)); t = bpy.context.object; t.data.body = sys.argv[-2]; t.data.align_x = "CENTER"; t.data.align_y = "CENTER"; t.data.font = bpy.data.fonts.load("C:/Windows/Fonts/segoeuib.ttf")
    t.data.size = tall; t.data.extrude = .03; bpy.ops.object.convert(target="MESH"); o = bpy.context.object
    xs = [v.co.x for v in o.data.vertices]; ys = [v.co.y for v in o.data.vertices]; mx, my = (min(xs)+max(xs))/2, (min(ys)+max(ys))/2
    k = tall/(max(ys)-min(ys))
    for v in o.data.vertices: v.co.x = (v.co.x-mx)*k; v.co.y = (v.co.y-my)*k
    o.data.materials.clear(); o.data.materials.append(INK); o.parent = root
tube([(.70,-.20),(.92,-.20),(.97,-.14),(.97,.06),(.90,.16),(.80,.18),(.74,.12),(.70,.12)], GUN, .02, 96) # the housing
tube([(.725,.06),(.79,.06),(.79,.205),(.765,.215),(.725,.17)], SILVER, .010, 96) # its bright lip
tube([(.01,-.18),(.73,-.18),(.73,-.06),(.01,-.06)], BLACK, 0, 96)
tube([(.01,-.062),(.72,-.062),(.72,-.050),(.01,-.050)], DIM, 0, 96) # a little light at the back
n_ = 20; tube([(.600+.070*math.cos(2*math.pi*q/n_), .055+.070*math.sin(2*math.pi*q/n_)) for q in range(n_)], LIT, 0, 96) # the ring of light
tube([(.43,-.08),(.50,-.08),(.50,.05),(.47,.08),(.43,.05)], SILVER, .010, 96); tube([(.01,-.08),(.43,-.08),(.43,.05),(.40,.09),(.01,.09)], BLACK, .012, 72)
tube([(.01,.0),(.375,.0),(.375,.115),(.35,.135),(.01,.135)], MID, .01, 72) # and its middle
digit(.50, .140)
for q in range(3): # the lugs that lock it in, each with an arm over the light
    g = math.pi/2+q*2*math.pi/3
    solid([(-.27,.76),(.27,.76),(.31,.90),(.24,1.16),(-.24,1.16),(-.31,.90)], -.24, .20, GUN, .035, turn=g-math.pi/2)
    solid([(-.21,.72),(-.10,.60),(.10,.60),(.21,.72),(.24,.90),(.18,1.11),(-.18,1.11),(-.24,.90)], .15, .285, SILVER, .030, turn=g-math.pi/2)
    c_ = (.93*math.cos(g), .93*math.sin(g)); solid([(.075*math.cos(k*math.pi/3), .075*math.sin(k*math.pi/3)) for k in range(6)], .27, .305, BLACK, .012, at=c_)
    solid([(-.045,.46),(.045,.46),(.045,.70),(-.045,.70)], .06, .165, BLACK, .015, turn=g-math.pi/2)
    for w in (-1,1): # vents in the housing between them
        h = g+math.pi/3+w*.17; solid(rect(.045,.028), .155, .185, LIT, .004, at=(.855*math.cos(h), .855*math.sin(h)), turn=h)
root.rotation_euler = (math.radians(66), 0, math.radians(20))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); S.collection.objects.link(co); S.camera = co; co.location = (0,-10,0); co.rotation_euler = (math.pi/2,0,0); cam.lens = 36*10/2.62
def area(at, power, w, h, color):
    L = bpy.data.lights.new("a","AREA"); L.shape = "RECTANGLE"; L.energy = power; L.size = w; L.size_y = h; L.color = color; o = bpy.data.objects.new("a", L); S.collection.objects.link(o); o.location = at; o.rotation_euler = (-Vector(at)).to_track_quat("-Z","Y").to_euler()
area((-3.5,-4,4.5), 420, 1.2, 2.4, (.97,.98,1)); area((4,1.5,-2), 260, 1, 3, (.25,.65,1)); area((1,3,5), 260, 3, 1, (.6,.8,1))
W = bpy.data.worlds.new("w"); S.world = W; W.use_nodes = True; wn, wl = W.node_tree.nodes, W.node_tree.links
en = wn.new("ShaderNodeTexEnvironment"); en.image = bpy.data.images.load(room); mp = wn.new("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0,0,math.radians(70)); wc = wn.new("ShaderNodeTexCoord")
hs = wn.new("ShaderNodeHueSaturation"); hs.inputs["Saturation"].default_value = .15
wl.new(wc.outputs["Generated"], mp.inputs[0]); wl.new(mp.outputs[0], en.inputs[0]); wl.new(en.outputs[0], hs.inputs["Color"]); wl.new(hs.outputs[0], wn["Background"].inputs[0]); wn["Background"].inputs[1].default_value = .75
S.render.engine = "CYCLES"; S.cycles.device = "CPU"; S.cycles.samples = 40; S.cycles.use_denoising = True; S.render.threads_mode = "FIXED"; S.render.threads = int(threads); S.render.film_transparent = True
S.render.resolution_x = S.render.resolution_y = int(size); S.render.image_settings.color_mode = "RGBA"; S.view_settings.view_transform = "Khronos PBR Neutral"; S.view_settings.exposure = -.15
S.render.filepath = out; bpy.ops.render.render(write_still=True)
