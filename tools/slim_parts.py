"""parts/parts.glb -> parts/slim.glb: the same models with far fewer triangles, using the same textures. parts.glb isn't changed, and
any model that isn't in slim.glb is simply used as it is, so deleting slim.glb goes back to how things were.

    blender -b --python tools/slim_parts.py

First whatever can never be seen goes: faces buried inside the rest of the same model. Then edges are collapsed down to the
number of triangles in TARGETS, but not round the lights, where a missing corner would show.
"""
import bmesh, bpy, math, os, random, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

PARTS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "parts")
## Model -> triangles to aim for. Aerorods aren't here: they have under 2,500, and losing any tears their stripes.
TARGETS = {
    "WheelTyre": 10000, "WheelPlate": 1200, "WheelKnuckle": 1400, "WheelArmUpper": 640, "WheelArmLower": 640, "WheelShockBody": 720,
    "WheelShockRod": 240, "WheelSpring": 800, "WheelShaft": 400, "WheelSuspension": 6000,
    "Wheel1Tyre": 8000, "Wheel1Plate": 1000, "Wheel1Knuckle": 1200, "Wheel1ArmLower": 560, "Wheel1ShockBody": 720, "Wheel1ShockRod": 240, "Wheel1Spring": 640, "Wheel1Shaft": 400, "Wheel1Suspension": 4600,
    "Wheel2Tyre": 9000, "Wheel2Plate": 1100, "Wheel2Knuckle": 1300, "Wheel2ArmUpper": 440, "Wheel2ArmLower": 560, "Wheel2ShockBody": 720, "Wheel2ShockRod": 240, "Wheel2Spring": 700, "Wheel2Shaft": 400, "Wheel2Suspension": 5200,
    "Wheel3Tyre": 10000, "Wheel3Plate": 1200, "Wheel3Knuckle": 1400, "Wheel3ArmUpper": 640, "Wheel3ArmLower": 640, "Wheel3ShockBody": 720, "Wheel3ShockRod": 240, "Wheel3Spring": 760, "Wheel3Shaft": 400, "Wheel3Suspension": 5900,
    "Wheel5Tyre": 13500, "Wheel5Plate": 1300, "Wheel5Knuckle": 1400, "Wheel5ArmUpper": 660, "Wheel5ArmLower": 700, "Wheel5ShockBody": 1440, "Wheel5ShockRod": 480, "Wheel5Spring": 1600, "Wheel5Shaft": 400, "Wheel5Suspension": 7800,
    "HoverFrame": 11020, "HoverRotor": 3600, "Hover1Frame": 4200, "Hover1Rotor": 2400, "Hover2Frame": 6800, "Hover2Rotor": 3000, "Hover3Frame": 8800, "Hover3Rotor": 3600, "Hover5Frame": 14000, "Hover5Rotor": 4400, "Hover5Under": 2400, "Leg": 10160, "LegMount": 800, "LegShoulder": 1880, "LegThigh": 2800,
    "LegShin": 2220, "LegAnkle": 440, "LegFoot": 1120, "LegStrutBody": 720, "LegStrutRod": 200,
    "Leg3": 9740, "Leg3Shoulder": 1880, "Leg3Thigh": 2800, "Leg3Shin": 2120, "Leg3Ankle": 440, "Leg3Foot": 780, "Leg3StrutBody": 720, "Leg3StrutRod": 200,
    "Leg5": 12450, "Leg5Shoulder": 1820, "Leg5Thigh": 3300, "Leg5Shin": 3060, "Leg5Ankle": 440, "Leg5Foot": 1280, "Leg5StrutBody": 720, "Leg5StrutRod": 200,
    "PlasmaBase": 3460, "PlasmaMount": 1240, "SmgTurret": 6000, "Smg5Turret": 6900, "Smg1Base": 2400, "Smg1Turret": 6000, "Smg1Mount": 1240, "Smg2Base": 2500, "Smg2Turret": 6000, "Smg2Mount": 1240, "Smg3Base": 2600, "Smg3Turret": 6000, "Smg3Mount": 1240, "PlasmaTurret": 11500, "Plasma1Turret": 6000, "Plasma2Turret": 7200, "Plasma3Turret": 8800, "Plasma5Turret": 14000, "RailTurret": 18000, "Rail2Turret": 9400, "Rail3Turret": 13200, "Rail5Turret": 20200,
    "NanoTurret": 18000, "NanoBody": 17600, "NanoFan": 748, "Nano3Turret": 15400, "Nano3Body": 14800, "Nano3Fan": 748, "Nano4Turret": 17000, "Nano4Body": 16600, "Nano4Fan": 748, "TeslaBlade": 18000,
    "Thruster1": 4860, "Thruster1Body": 2100, "Thruster1Nozzle": 1500, "Thruster1Fin": 420,
    "Thruster2": 5640, "Thruster2Body": 2700, "Thruster2Nozzle": 1500, "Thruster2Fin": 480,
    "Thruster3": 7100, "Thruster3Body": 3800, "Thruster3Nozzle": 1500, "Thruster3Fin": 600,
    "Thruster4": 7720, "Thruster4Body": 4300, "Thruster4Nozzle": 1500, "Thruster4Fin": 640,
    "Thruster5": 7920, "Thruster5Body": 4500, "Thruster5Nozzle": 1500, "Thruster5Fin": 640,
}
LIT = ("GLOW", "AMBER", "PLASMA")
BARRED = ("SmgTurret", "Smg5Turret", "Smg1Turret", "Smg2Turret", "Smg3Turret", "PlasmaTurret", "Plasma1Turret", "Plasma2Turret", "Plasma3Turret", "Plasma5Turret", "RailTurret", "Rail2Turret", "Rail3Turret", "Rail5Turret", "NanoTurret", "NanoBody", "Nano3Turret", "Nano3Body", "Nano4Turret", "Nano4Body", "TeslaBlade") # thin bars cross their amber lights: they stay too
RAYS = 48
random.seed(13)


def ways(n):
    """Directions spread evenly over a sphere."""
    out = []
    for i in range(n):
        z = 1 - 2 * (i + .5) / n
        r, a = math.sqrt(1 - z * z), i * 2.399963
        out.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    return out


WAYS = ways(RAYS * 2)


def buried(bm):
    """Faces nothing outside the model can see."""
    tree = BVHTree.FromBMesh(bm)
    out = []
    for f in bm.faces:
        n, middle = f.normal, f.calc_center_median()
        spots = [middle] + [middle.lerp(v.co, .9) for v in f.verts] + [middle.lerp((a.co + b.co) / 2, .9) for a, b in zip(f.verts, f.verts[1:] + f.verts[:1])]
        if len(f.verts) == 3 and f.calc_area() > 2e-4:                      # a big one may only show at one end
            a, b, c = (v.co for v in f.verts)
            spots += [(a * (i + .3) + b * (j + .3) + c * (9.1 - i - j)) / 9.7 for i in range(10) for j in range(10 - i)]
        seen = False
        for spot in spots:
            start = spot + n * .0004
            for way in WAYS:
                if way.dot(n) > .03 and tree.ray_cast(start, way)[0] is None:
                    seen = True
                    break
            if seen:
                break
        if not seen:
            out.append(f)
    return out


def square(ob):
    """Shades flat faces flat again: collapsing edges leaves the light smoothed right across the corners."""
    me = ob.data
    if "custom_normal" in me.attributes:
        me.attributes.remove(me.attributes["custom_normal"])
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(20 if "Nano" in ob.name else 35)) # the healer has shallow facets
    m = ob.modifiers.new("square", "WEIGHTED_NORMAL")                        # the big faces decide, so bevels bend and faces don't
    m.keep_sharp = True
    m.weight = 100
    bpy.ops.object.modifier_apply(modifier=m.name)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(PARTS, "parts.glb"))
kept = []
for name, target in TARGETS.items():
    ob = bpy.data.objects[name]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    was = len(bm.faces)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    bmesh.ops.delete(bm, geom=buried(bm), context="FACES")
    left = len(bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    if left > target:
        m = ob.modifiers.new("slim", "DECIMATE")
        m.ratio = target / left
        m.use_collapse_triangulate = True
        free = ob.vertex_groups.new(name="free")
        free.add(range(len(ob.data.vertices)), 1.0, "REPLACE")
        lit = {v for p in ob.data.polygons if ob.material_slots[p.material_index].material.name.split("_")[-1] in LIT for v in p.vertices}
        if name in BARRED:
            spots = KDTree(len(ob.data.vertices))
            for p in ob.data.polygons:
                if ob.material_slots[p.material_index].material.name.endswith("AMBER"):
                    for v in p.vertices:
                        spots.insert(ob.data.vertices[v].co, v)
            spots.balance()
            lit |= {v.index for v in ob.data.vertices if (spots.find(v.co)[2] or 0) < .015}
        free.add(list(lit), 0.0, "REPLACE")
        m.vertex_group = "free"
        m.vertex_group_factor = 10
        bpy.ops.object.modifier_apply(modifier=m.name)
    square(ob)
    print("SLIM %-16s %6d -> %6d unburied -> %6d" % (name, was, left, len(ob.data.polygons)))
    kept.append(ob)
for o in bpy.data.objects:
    o.select_set(o in kept)
out = os.path.join(PARTS, "slim.glb") if "--to" not in sys.argv else sys.argv[sys.argv.index("--to") + 1]
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_tangents=True, use_selection=True)
