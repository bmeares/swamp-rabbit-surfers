"""Species lineup (the clips wildlife.gd plays), Cycles CPU, warm sun.

OCIO=assets-src/preview.ocio blender -b -P assets-src/wildlife/render_lineup.py -- <out.png> [--dir game/assets/v2/wildlife] [--dist 0]
--dist 20: camera 20 m away at street height with a 70 deg vertical FOV at 1920x1080 (the game's view); montage.py-free:
the script also writes <out>_crop.png, the animals' region upscaled 4x (nearest) to judge readability.
"""
import bpy, sys, os, math
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
opt = {argv[i][2:]: argv[i + 1] for i in range(1, len(argv) - 1) if argv[i].startswith("--")}
d = opt.get("dir", "game/assets/v2/wildlife")
dist = float(opt.get("dist", 0))
ROW = [("great_blue_heron", "stand", 0), ("dog", "sit", 0), ("grey_squirrel", "sit", 0), ("swamp_rabbit", "sit", 0),
       ("mallard", "float", 0), ("mallard_hen", "float", 0), ("turtle_on_log", None, 0), ("cardinal", "perch", 0), ("blue_jay", "perch", 0),
       ("mockingbird", "perch", 0), ("butterfly_monarch", "flutter", 0.25), ("butterfly_swallowtail", "flutter", 0.25)]
if "only" in opt:
    ROW = [r for r in ROW if r[0] in opt["only"].split(",")]


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]


bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.render.fps = 24
x = 0.0
gap = float(opt.get("gap", 0.25))
spans = []
for name, clip, z in ROW:
    p = os.path.join(d, name + ".glb")
    if not os.path.exists(p):
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=p)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH" and (o.name.startswith("Icosphere") or o.name.endswith("-colonly")):
            o.hide_render = True
    arm = next((o for o in new if o.type == "ARMATURE"), None)
    root = arm or next(o for o in new if o.parent is None and o.type == "MESH")
    meshes = [o for o in new if o.type == "MESH" and not o.hide_render]
    xs = [(o.matrix_world @ v.co).x for o in meshes for v in o.data.vertices]
    w = max(xs) - min(xs) if name != "turtle_on_log" else 0.84
    # profile: turn the animal to face +X (camera looks from -Y towards +Y)
    for o in new:
        if o.parent is None:
            o.rotation_mode = "XYZ"
            o.rotation_euler.z = -math.pi / 2 + (0.35 if name != "turtle_on_log" else -0.25)
    depth = max((o.matrix_world @ v.co).y for o in meshes for v in o.data.vertices) - min((o.matrix_world @ v.co).y for o in meshes for v in o.data.vertices)
    span = max(depth, w) * 0.85
    for o in new:
        if o.parent is None:
            o.location.x = x + span / 2
            o.location.z = z
    x += span + gap
    if arm and clip:
        acts = [a for a in bpy.data.actions if a.name.split(".")[0] == clip and a.name not in [s[3] for s in spans if len(s) > 3]]
        act = acts[-1] if acts else None
        if act:
            arm.animation_data_create()
            arm.animation_data.action = act
            if hasattr(arm.animation_data, "action_slot") and act.slots:
                arm.animation_data.action_slot = act.slots[0]
    spans.append((name, x))
scn.frame_set(int(opt.get("frame", 9)))
W = x - gap
scn.render.engine = "CYCLES"
scn.cycles.device = "CPU"
scn.cycles.samples = int(opt.get("samples", 32))
scn.cycles.use_denoising = True
scn.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
scn.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = srgb("#bcd3e6") + [1]
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sun = bpy.data.lights.new("sun", "SUN")
sun.energy = 3.4
sun.color = srgb("#ffeed6")
sun.angle = math.radians(3)
so = bpy.data.objects.new("sun", sun)
scn.collection.objects.link(so)
so.rotation_euler = (math.radians(50), 0, math.radians(-30))
bpy.ops.mesh.primitive_plane_add(size=400)
g = bpy.context.object
gm = bpy.data.materials.new("ground")
gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = srgb("#9fb27f") + [1]
gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
g.data.materials.append(gm)
cam_d = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_d)
scn.collection.objects.link(cam)
scn.camera = cam
cam_d.clip_start = 0.01
cam_d.clip_end = 500
if dist > 0:
    scn.render.resolution_x, scn.render.resolution_y = 1920, 1080
    cam_d.sensor_fit = "VERTICAL"
    cam_d.angle_y = math.radians(70)
    cam.location = (W / 2, -dist, 1.75)
    look = Vector((W / 2, 0, 0.3)) - cam.location
    cam.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
else:
    scn.render.resolution_x, scn.render.resolution_y = int(opt.get("w", 2400)), int(opt.get("h", 700))
    cam_d.lens = 50
    aspect = scn.render.resolution_x / scn.render.resolution_y
    dd = W / aspect * 50 / 36 * aspect * 0.5 + 1.0
    dd = (W * 1.05) * 50 / 36
    cam.location = (W / 2, -dd, 0.9 + dd * 0.12)
    look = Vector((W / 2, 0, 0.35)) - cam.location
    cam.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
scn.render.filepath = out
bpy.ops.render.render(write_still=True)
print("LINEUP", out, [s[0] for s in spans], "W", round(W, 2))
