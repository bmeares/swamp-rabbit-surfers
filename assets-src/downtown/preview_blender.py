# blender -b -P preview_blender.py -- <out.png> <x0> <z0> <x1> <z1> [persp]
# Imports the downtown LOD0 glbs in a game-frame XZ box at their catalog positions; Cycles CPU render, vertex colours.
import bpy, json, sys, os, math
a = sys.argv[sys.argv.index("--") + 1:]
out, x0, z0, x1, z1 = a[0], *map(float, a[1:5])
persp = len(a) > 5
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "v2", "downtown")
cat = json.load(open(os.path.join(D, "downtown_catalog.json")))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
mat = bpy.data.materials.new("vc"); mat.use_nodes = True
nt = mat.node_tree; bs = nt.nodes["Principled BSDF"]; ca = nt.nodes.new("ShaderNodeVertexColor")
nt.links.new(ca.outputs["Color"], bs.inputs["Base Color"]); bs.inputs["Roughness"].default_value = 0.9
n = 0
for b in cat["buildings"]:
    x, y, z = b["position"]
    if not (x0 <= x <= x1 and z0 <= z <= z1):
        continue
    bpy.ops.import_scene.gltf(filepath=os.path.join(D, b["slug"] + ".glb"))
    for o in bpy.context.selected_objects:
        if o.name.endswith("-colonly"):
            bpy.data.objects.remove(o); continue
        o.location = (x, -z, y)  # glTF importer: game (x, y, z) -> blender (x, -z, y)
        for s in o.material_slots: s.material = mat
    n += 1
print("imported", n)
bpy.ops.mesh.primitive_plane_add(size=4000, location=((x0 + x1) / 2, -(z0 + z1) / 2, -2))
g = bpy.context.object; gm = bpy.data.materials.new("g"); gm.diffuse_color = (0.25, 0.3, 0.2, 1); gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.28, 0.15, 1); g.data.materials.append(gm)
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 3.5; sun.rotation_euler = (math.radians(50), 0, math.radians(35))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cx, cy = (x0 + x1) / 2, -(z0 + z1) / 2
if persp:
    cam.location = (cx - (x1 - x0) * 0.35, cy - (z1 - z0) * 0.75, 260); cam.rotation_euler = (math.radians(62), 0, math.radians(-25)); cam.data.lens = 28
else:
    cam.data.type = "ORTHO"; cam.data.ortho_scale = max(x1 - x0, z1 - z0); cam.location = (cx, cy, 600)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.65, 0.8, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24; sc.cycles.use_denoising = False
sc.render.resolution_x, sc.render.resolution_y = 1600, 1000 if persp else 1600
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
