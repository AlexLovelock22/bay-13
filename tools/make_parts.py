"""RC26's part models (blocks, wheel, hoverblade, weapons) -> parts/parts.glb. tools/block_textures.py makes the blocks' textures. RC26 isn't changed.

    blender -b --python tools/make_parts.py -- "<RC26>/SourceArt"

Axes: RC26 robot space is x forward, y right, z up (cm); here that's +Z forward, -X right, +Y up (metres), which puts
the hangar window in front, as in Unreal. The FBX files are RC26 space with y flipped.
"""
import bpy, bmesh, math, os, sys
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import leg_rig
import wheel_tiers

ART = sys.argv[sys.argv.index("--") + 1]
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "parts")
FROM_FBX = Matrix.Diagonal((1, -1, 1, 1))                                     # FBX -> RC26 space
TO_BLENDER = Matrix(((0, -1, 0, 0), (-1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))  # RC26 -> what glTF turns into our axes


def lie(start, end):
    """RCWheelSize.lie: a piece lying along -X from its pivot, laid from start towards end. Both (x, up), in metres."""
    (x0, z0), (x1, z1) = start, end
    far = math.dist(start, end)
    x, z = (x0 - x1) / far, (z0 - z1) / far
    return Matrix(((x, 0, -z, x0), (0, 1, 0, 0), (z, 0, x, z0), (0, 0, 0, 1)))


# The wheel's suspension at rest, as RCWheelSize.pose has it
UH, UJ, LH, LJ = (1.2075, .15), (.7125, .2175), (1.2075, -.1725), (.7125, -.2175)
TOP, FOOT = (1.165, .185), tuple(a + (b - a) * .58 for a, b in zip(LH, LJ))
ALONG = tuple((a - b) / math.dist(TOP, FOOT) for a, b in zip(TOP, FOOT))
LOWER_SEAT, UPPER_SEAT = tuple(f + a * .087 for f, a in zip(FOOT, ALONG)), tuple(t - a * .036 for t, a in zip(TOP, ALONG))


def wheel_tier(tier):
    """Another tier's wheel (tools/make_wheels.py), in the same pieces as the one above and laid the same way, by its own sizes."""
    w, path, own = wheel_tiers.SIZES[tier], "wheel%d.blend" % tier, "Wheel%d" % tier
    along = tuple((a - b) / w.shock for a, b in zip(w.shock_top, w.foot))
    seats = tuple(f + a * .087 for f, a in zip(w.foot, along)), tuple(t - a * .036 for t, a in zip(w.shock_top, along))
    laid = {"Plate": I, "Knuckle": I, "ArmUpper": lie(w.upper_hinge, w.upper_joint), "ArmLower": lie(w.lower_hinge, w.lower_joint),
            "ShockBody": lie(w.foot, w.shock_top), "ShockRod": lie(w.shock_top, w.foot), "Spring": lie(*seats), "Shaft": lie((w.shaft[0], 0), (w.shaft[1], 0))}
    if tier == 1:                                                              # it has no upper arm
        del laid["ArmUpper"]
    return {own + "Tyre": [(path, Matrix.Rotation(i * math.tau / 3, 4, "X")) for i in range(3)],
            own + "Suspension": [("%s:%s" % (path, own + n), p) for n, p in laid.items()],
            **{own + n: [(path, None)] for n in laid}}


def about_disc(quarters):
    """Turned round the middle of the hoverblade's disc, which is 6 cm in front of its own middle."""
    middle = Matrix.Translation((0, -.06, 0))
    return middle @ Matrix.Rotation(quarters * math.tau / 4, 4, "Z") @ middle.inverted()


def hoverblade(tier, middle, *sides):
    """Another tier's: a quarter of its ring, whatever's at its front and sides, and what there's one of (tools/make_hovers.py)."""
    def about(quarters):
        m = Matrix.Translation((0, -middle, 0))
        return m @ Matrix.Rotation(quarters * math.tau / 4, 4, "Z") @ m.inverted()
    b = "hover%d.blend:Hover%d" % (tier, tier)
    return [(b + "Ring", about(i)) for i in range(4)] + [(b + s, about(i)) for s in sides for i in (0, 1, 3)] + [(b + "Mount", None)]


def weapon(scale, facing, pivot):
    """RCVisuals' FModelPart: turned so the barrel points forward, scaled, and moved so `pivot` (cm, model space) is the origin."""
    return Matrix.Scale(scale, 4) @ Matrix.Rotation(math.radians(facing), 4, "Z") @ Matrix.Translation(-Vector(pivot) / 100)


# How far up and back each tier's nozzle is, and how far out and back its fins hinge (tools/make_thrusters.py)
THRUSTERS = {1: (-.039, .450, .162, .458), 2: (.046, .385, .226, .396), 3: (.122, .484, .285, .497), 4: (.194, .714, .340, .730), 5: (.287, .699, .411, .718)}


def thruster(tier):
    """In one piece, for building: its nozzle straight and its three fins shut."""
    up, back, out, hinge = THRUSTERS[tier]
    own = "thruster%d.blend:Thruster%d" % (tier, tier)
    return [(own + "Body", None), (own + "Nozzle", Matrix.Translation((0, back, up)))] + [
        (own + "Fin", Matrix.Translation((0, hinge, up)) @ Matrix.Rotation(i * math.tau / 3, 4, "Y") @ Matrix.Translation((0, 0, out)) @ Matrix.Rotation(math.radians(-12), 4, "X")) for i in range(3)]


def leg_name(tier):
    return "Leg" if tier == 4 else "Leg%d" % tier


def walker_leg(tier):
    leg, pieces = leg_rig.TIERS[tier], []
    for n, ((out, up), angle) in leg.pose(*leg.STAND)[0].items():
        name = "leg.blend:LegMount" if n == "Mount" else "%s.blend:%s%s" % (leg_name(tier).lower(), leg_name(tier), n)
        for side in leg.STRUTS if n.startswith("Strut") else (0.0,):
            pieces.append((name, Matrix.Translation((side, -out, up)) @ Matrix.Rotation(math.radians(-angle), 4, "X")))
    return pieces


# The tesla blade points away from the block it's on, which is up as parts go, and has the same arm on both sides (tools/make_tesla.py).
OUTWARD = Matrix.Rotation(-math.pi / 2, 4, "X")
ARM = Matrix.Translation((1.000, -.800, 0)) @ Matrix.Rotation(math.radians(40.5), 4, "Z")
I, HALF = Matrix.Identity(4), Matrix.Scale(0.5, 4)                            # blocks are modelled at twice their size
PARTS = {
    "Cube": [("Blocks/SM_BlockCube", HALF)], "Wedge": [("Blocks/SM_BlockWedge", HALF)],
    "Corner": [("Blocks/SM_BlockCorner", HALF)], "InnerCorner": [("Blocks/SM_BlockInnerCorner", HALF)],
    # The wheel is this project's own too. Its .blend holds a third of the tyre. The suspension is in pieces for driving,
    # each on its own pivot, and in one for building.
    "WheelTyre": [("wheel.blend", Matrix.Rotation(i * math.tau / 3, 4, "X")) for i in range(3)],
    "WheelSuspension": [("wheel.blend:" + n, p) for n, p in (
        ("WheelPlate", I), ("WheelKnuckle", I), ("WheelArmUpper", lie(UH, UJ)), ("WheelArmLower", lie(LH, LJ)), ("WheelShockBody", lie(FOOT, TOP)),
        ("WheelShockRod", lie(TOP, FOOT)), ("WheelSpring", lie(LOWER_SEAT, UPPER_SEAT)), ("WheelShaft", lie((1.178, 0), (.760, 0))))],
    **{"Wheel" + p: [("wheel.blend", None)] for p in ("Plate", "Knuckle", "ArmUpper", "ArmLower", "ShockBody", "ShockRod", "Spring", "Shaft")},
    **{n: p for tier in wheel_tiers.SIZES for n, p in wheel_tier(tier).items()},  # and the other tiers' wheels
    # So is the hoverblade: a quarter of its ring, one lobe, its bracket, and a third of the rotor.
    "HoverFrame": [("hover.blend:HoverRing", about_disc(i)) for i in range(4)] + [("hover.blend:HoverLobe", about_disc(i)) for i in (0, 1, 3)] + [("hover.blend:HoverMount", None)],
    "HoverRotor": [("hover.blend:HoverRotor", Matrix.Rotation(i * math.tau / 3, 4, "Z")) for i in range(3)],
    "Hover1Frame": hoverblade(1, .070), "Hover2Frame": hoverblade(2, .060, "Lobe"), "Hover3Frame": hoverblade(3, .046, "Lobe"), "Hover5Frame": hoverblade(5, .060, "Vent"),
    **{"Hover" + n: [("hover%s.blend:Hover%s" % (n[0], n), Matrix.Rotation(i * math.tau / 3, 4, "Z")) for i in range(3)] for n in ("1Rotor", "2Rotor", "3Rotor", "5Rotor", "5Under")},
    "PilotSeat": [("seat.blend", None)],                                       # and the pilot seat
    # The walker legs, standing, for building. And their pieces for driving, each on its own joint (tools/leg_rig.py). They share tier 4's mount.
    **{leg_name(t): walker_leg(t) for t in leg_rig.TIERS}, "LegMount": [("leg.blend", None)],
    **{leg_name(t) + n: [(leg_name(t).lower() + ".blend", None)] for t in leg_rig.TIERS for n in leg_rig.TIERS[t].pose(0, 0)[0] if n != "Mount"},
    # Thrusters, for building, and their pieces for driving: the nozzle swings about its pivot and each fin about its hinge.
    **{"Thruster%d" % t: thruster(t) for t in THRUSTERS},
    **{"Thruster%d%s" % (t, n): [("thruster%d.blend" % t, None)] for t in THRUSTERS for n in ("Body", "Nozzle", "Fin")},
    # Aerorods: the same end plate at both ends of a beam (tools/make_rod.py).
    **{"Rod%d" % n: [("rod.blend:RodEnd", None), ("rod.blend:RodEnd", Matrix.Translation((0, 0, (n - 1) * .5)) @ Matrix.Rotation(math.pi, 4, "X")), ("rod.blend:RodBeam%d" % n, None)] for n in (2, 3, 4)},
    "RodElbow": [("rod.blend:RodEnd", None), ("rod.blend:RodEnd", Matrix.Translation((0, -1, 1)) @ Matrix.Rotation(-math.pi / 2, 4, "X")), ("rod.blend:RodBend", None)],
    # Weapons: a base that stands on its cell's floor, and a gun that tilts on its hinge (RCModels.WEAPONS has where it goes).
    # The weapons are this project's own models: art/*.blend, already the right way round, with each object's
    # origin where it goes (the gun's on its hinge). tools/make_*.py made them, tools/bake_part.py their textures.
    "PlasmaBase": [("plasma.blend", None)], "PlasmaTurret": [("plasma.blend", None)], "PlasmaMount": [("plasma.blend", None)],
    "SmgTurret": [("smg.blend", None)], "Smg5Turret": [("smg5.blend", None)], "RailTurret": [("rail.blend", None)], "NanoBody": [("nano.blend", None)],  # these stand on the plasma's base and mount
    "Smg1Base": [("smg1.blend", None)], "Smg1Turret": [("smg1.blend", None)], "Smg1Mount": [("smg1.blend", None)],  # but the tier 1 SMG has its own
    "Smg2Base": [("smg2.blend", None)], "Smg2Turret": [("smg2.blend", None)], "Smg2Mount": [("smg2.blend", None)],  # and so do tier 2's
    "Smg3Base": [("smg3.blend", None)], "Smg3Turret": [("smg3.blend", None)], "Smg3Mount": [("smg3.blend", None)],  # and tier 3's
    **{"Plasma%dTurret" % t: [("plasma%d.blend" % t, None)] for t in (1, 2, 3, 5)},   # the other tiers' plasma cannons stand on what their SMGs do
    **{"Rail%dTurret" % t: [("rail%d.blend" % t, None)] for t in (2, 3, 5)},   # and so do their rail guns
    # The nano healers in one, for building, and their bodies and the turbines, which spin (tools/make_nano.py)
    **{"Nano%sTurret" % t: [("nano%s.blend:Nano%sBody" % (t, t), None), ("nano%s.blend:Nano%sFan" % (t, t), Matrix.Translation((0, .385 * size, .185 * size)))] for t, size in (("", 1.0), ("3", .85), ("4", .94))},
    **{"Nano%s%s" % (t, n): [("nano%s.blend" % t, None)] for t in ("3", "4") for n in ("Body", "Fan")}, "NanoFan": [("nano.blend", None)],
    "TeslaBlade": [("tesla.blend:TeslaBody", OUTWARD), ("tesla.blend:TeslaArm", OUTWARD @ ARM), ("tesla.blend:TeslaArm", OUTWARD @ Matrix.Rotation(math.pi, 4, "Y") @ ARM)],
    "BuildGun": [("buildgun.blend", None)], "BuildClaw": [("buildgun.blend", None)],  # not a part: what you hold while building
}
bpy.ops.wm.read_factory_settings(use_empty=True)
for name, pieces in PARTS.items():
    objs = []
    for path, pose in pieces:
        before = set(bpy.data.objects)
        path, _, piece = path.partition(":")
        own = path.endswith(".blend")
        if own:
            with bpy.data.libraries.load(os.path.join(os.path.dirname(OUT), "art", path)) as (_, wanted):
                wanted.objects = [piece or name]
            bpy.context.collection.objects.link(wanted.objects[0])
            bpy.context.view_layer.objects.active = wanted.objects[0]
            wanted.objects[0].select_set(True)
            bpy.ops.object.convert(target="MESH")                              # applies any modifiers
        else:
            bpy.ops.import_scene.fbx(filepath=os.path.join(ART, path + ".fbx"))
        for o in set(bpy.data.objects) - before:
            m = (pose or I) @ Matrix.LocRotScale(None, o.rotation_euler, o.scale) if own else TO_BLENDER @ pose @ FROM_FBX @ o.matrix_world
            o.matrix_world = I
            o.data.transform(m)
            objs.append(o)
            for i, slot in enumerate(o.material_slots):                        # WHEEL_METAL.001 -> WHEEL_METAL
                base = bpy.data.materials.get(slot.material.name.split(".")[0])
                o.data.materials[i] = base or slot.material
            if own:                                                            # all but what glows is in its textures
                skin = {"plasma.blend": "SKIN", "plasma1.blend": "PLASMAONESKIN", "plasma2.blend": "PLASMATWOSKIN", "plasma3.blend": "PLASMATHREESKIN", "plasma5.blend": "PLASMAFIVESKIN", "smg.blend": "SMGSKIN", "smg1.blend": "SMGONESKIN", "smg2.blend": "SMGTWOSKIN", "smg3.blend": "SMGTHREESKIN", "smg5.blend": "SMGFIVESKIN", "rail.blend": "RAILSKIN", "rail2.blend": "RAILTWOSKIN", "rail3.blend": "RAILTHREESKIN", "rail5.blend": "RAILFIVESKIN", "wheel.blend": "WHEELSKIN", "wheel1.blend": "WHEELONESKIN", "wheel2.blend": "WHEELTWOSKIN", "wheel3.blend": "WHEELTHREESKIN", "wheel5.blend": "WHEELFIVESKIN", "hover.blend": "HOVERSKIN", "hover1.blend": "HOVERONESKIN", "hover2.blend": "HOVERTWOSKIN", "hover3.blend": "HOVERTHREESKIN", "hover5.blend": "HOVERFIVESKIN", "buildgun.blend": "GUNSKIN", "seat.blend": "SEATSKIN", "leg.blend": "LEGSKIN", "leg3.blend": "LEGTHREESKIN", "leg5.blend": "LEGFIVESKIN", "thruster1.blend": "THRUSTERONESKIN", "thruster2.blend": "THRUSTERTWOSKIN", "thruster3.blend": "THRUSTERTHREESKIN", "thruster4.blend": "THRUSTERFOURSKIN", "thruster5.blend": "THRUSTERFIVESKIN", "rod.blend": "RODSKIN", "nano.blend": "NANOSKIN", "nano3.blend": "NANOTHREESKIN", "nano4.blend": "NANOFOURSKIN", "tesla.blend": "TESLASKIN"}[path]
                bpy.data.materials.get(skin) or bpy.data.materials.new(skin)
                glows = [s.material.name if s.material.name in ("GLOW", "AMBER", "PLASMA") else skin for s in o.material_slots]
                names = sorted(set(glows))
                slots = [names.index(glows[p.material_index]) for p in o.data.polygons]
                o.data.materials.clear()
                for n in names:
                    o.data.materials.append(bpy.data.materials[n])
                o.data.polygons.foreach_set("material_index", slots)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    if name.startswith("Hover") or name.endswith("Tyre"):                    # sews the shares together
        bm = bmesh.new()
        bm.from_mesh(objs[0].data)
        bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if any(e.is_boundary for e in v.link_edges)], dist=.0001)
        bm.to_mesh(objs[0].data)
        bm.free()
    objs[0].name = objs[0].data.name = name
    v = [x.co for x in objs[0].data.vertices]
    print("PART", name, "size", [round(max(p[i] for p in v) - min(p[i] for p in v), 3) for i in range(3)],
          "from", [round(min(p[i] for p in v), 3) for i in range(3)], "tris", sum(len(p.vertices) - 2 for p in objs[0].data.polygons), [m.name for m in objs[0].data.materials])
os.makedirs(OUT, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "parts.glb"), export_format="GLB", export_tangents=True)
print("PARTS DONE")
