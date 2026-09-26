"""4-frame clip strips of a wildlife glb (Cycles CPU, warm sun + sky fill).

OCIO=assets-src/preview.ocio blender -b -P assets-src/wildlife/render_strip.py -- <glb> <out_dir> [--view side|three|front] [--frames 4] [--tile 360]
Writes <out_dir>/<name>__<clip>__<view>_<i>.png tiles; montage.py assembles them into <name>_strip_<view>.png.
Static glbs (no actions) render one 'static' row.
"""
import bpy, sys, os, math, json
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, out = argv[0], argv[1]
opt = {argv[i][2:]: argv[i + 1] for i in range(2, len(argv) - 1) if argv[i].startswith("--")}
view = opt.get("view", "three")
nfr = int(opt.get("frames", 4))
tile = int(opt.get("tile", 360))
name = os.path.splitext(os.path.basename(glb))[0]
os.makedirs(out, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.render.fps = 24
bpy.ops.import_scene.gltf(filepath=glb)
for o in list(bpy.data.objects):
    if o.type == "MESH" and o.parent is None and o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.endswith("-colonly")]
for o in bpy.data.objects:
    if o.name.endswith("-colonly"):
        o.hide_render = True

def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]

scn.render.engine = "CYCLES"
scn.cycles.device = "CPU"
scn.cycles.samples = int(opt.get("samples", 24))
scn.cycles.use_denoising = True
scn.render.resolution_x = tile
scn.render.resolution_y = int(tile * 0.8)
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
so.rotation_euler = (math.radians(48), 0, math.radians(-40))
bpy.ops.mesh.primitive_plane_add(size=80)
g = bpy.context.object
gm = bpy.data.materials.new("ground")
gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = srgb(opt.get("ground", "#9fb27f")) + [1]
gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
g.data.materials.append(gm)
g.location.z = float(opt.get("groundz", -0.12 if name.startswith("butterfly") else 0.0))

clips = []
if arm and bpy.data.actions:
    for a in sorted(bpy.data.actions, key=lambda a: a.name):
        clips.append(a)

def bounds():
    dg = bpy.context.evaluated_depsgraph_get()
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in meshes:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        for v in me.vertices:
            p = o.matrix_world @ v.co
            lo = Vector(map(min, lo, p)); hi = Vector(map(max, hi, p))
        ev.to_mesh_clear()
    return lo, hi

def frames_of(a):
    f0, f1 = a.frame_range
    return [int(round(f0 + (f1 - f0) * (i + 0.35) / nfr)) for i in range(nfr)]

def set_clip(a):
    arm.animation_data_create()
    arm.animation_data.action = a
    if hasattr(arm.animation_data, "action_slot") and a.slots:
        arm.animation_data.action_slot = a.slots[0]

# framing: union of every sampled pose
lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
plan = []
if clips:
    for a in clips:
        set_clip(a)
        for f in frames_of(a):
            scn.frame_set(f)
            l, h = bounds()
            lo = Vector(map(min, lo, l)); hi = Vector(map(max, hi, h))
            plan.append((a, f))
else:
    l, h = bounds(); lo, hi = l, h
    plan = [(None, 1)]
if "fit" in opt:  # fit to the rest body, not the flight path
    pass
c = (lo + hi) / 2
size = max((hi - lo).x, (hi - lo).y, (hi - lo).z * 1.25)
cam_d = bpy.data.cameras.new("cam")
cam_d.lens = 50
cam = bpy.data.objects.new("cam", cam_d)
scn.collection.objects.link(cam)
scn.camera = cam
dirs = {"side": Vector((1, 0, 0.18)), "three": Vector((0.75, 0.75, 0.35)), "front": Vector((0.12, 1, 0.2)), "back": Vector((-0.55, -0.75, 0.75)),
        "top": Vector((0.3, -0.2, 1.0))}
d = dirs[view].normalized()
dist = size * 1.35 * 50 / 36 + 0.05
cam.location = c + d * dist
cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
cam_d.clip_start = 0.005
cam_d.clip_end = 200
info = []
for i, (a, f) in enumerate(plan):
    if a:
        set_clip(a)
    scn.frame_set(f)
    fn = os.path.join(out, "%s__%s__%s_%d.png" % (name, a.name if a else "static", view, f))
    scn.render.filepath = fn
    bpy.ops.render.render(write_still=True)
    info.append({"clip": a.name if a else "static", "frame": f, "file": fn})
json.dump(info, open(os.path.join(out, "%s__%s.json" % (name, view)), "w"), indent=1)
