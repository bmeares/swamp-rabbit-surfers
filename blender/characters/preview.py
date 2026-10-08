# b40 CHAR: quick Cycles preview of kit looks on this box (no GPU needed). Final stills come from Godot on the Mac.
#   blender -b --factory-startup -P blender/characters/preview.py -- OUT.png LOOKS.json [cam_dist] [cam_h] [res]
# LOOKS.json: [{"glb": path, "face": "oval", "hair": "bun", "outfit": "business", "props": [], "outfit_colour": "#hex",
#               "skin": "#hex", "hair_colour": "#hex", "accent": "#hex", "action": "idle", "frame": 10, "label": ""}]
import bpy, sys, json, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
out, looks = a[0], json.load(open(a[1]))
dist = float(a[2]) if len(a) > 2 else 4.0
cam_h = float(a[3]) if len(a) > 3 else 1.2
res = a[4] if len(a) > 4 else "1600x700"
yaw = float(a[5]) if len(a) > 5 else 0.0

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def srgb2lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hx(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


mat = bpy.data.materials.new("pv")
mat.use_nodes = True
nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
vc = nt.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Color"
nt.links.new(vc.outputs[0], bsdf.inputs[0])
bsdf.inputs["Roughness"].default_value = 0.85

spacing = 1.25
n = len(looks)
for i, L in enumerate(looks):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=L["glb"])
    new = [o for o in bpy.data.objects if o not in before]
    arm = [o for o in new if o.type == "ARMATURE"][0]
    arm.location.x = -(i - (n - 1) / 2) * spacing
    arm.rotation_mode = "XYZ"
    arm.rotation_euler.z += math.radians(L.get("yaw", 0))
    if L.get("scale"):
        arm.scale = L["scale"]
    want = {"body", "face_" + L.get("face", "oval"), "hair_" + L.get("hair", "crop"), "outfit_" + L.get("outfit", "casual")}
    want |= {"prop_" + p for p in L.get("props", [])}
    tints = {1: L.get("outfit_colour"), 2: L.get("skin", "#F3D5BD"), 3: L.get("hair_colour", "#4B3223"), 4: L.get("accent")}
    lift = 0.0
    if tints[3]:
        c = hx(tints[3])
        lum = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        lift = max(0.0, min(0.7, (lum - 0.55) / 0.35))
    for o in new:
        if o.type != "MESH":
            continue
        if o.name.split(".")[0] not in want:
            o.hide_render = True
            o.hide_set(True)
            continue
        me = o.data
        me.materials.clear()
        me.materials.append(mat)
        col = me.color_attributes.get("Col") or me.color_attributes.get("Color") or me.color_attributes[0]
        uv = me.uv_layers[0].data
        for li, d in enumerate(col.data):
            ch = int(round((uv[li].uv[0] - 0.01) * 8))
            sh = uv[li].uv[1]
            # glTF import gives the UV with V flipped: shade = 1 - v
            sh = 1.0 - sh
            base = list(d.color_srgb[:3]) if hasattr(d, "color_srgb") else list(d.color[:3])
            t = tints.get(ch)
            if ch == 3:
                base = [b + (1 - b) * lift for b in base]
            if t:
                tc = hx(t)
                if ch == 1 and L.get("replace", True):
                    base = tc
                else:
                    base = [base[k] * tc[k] for k in range(3)]
            base = [max(0, min(1, b * sh)) for b in base]
            if hasattr(d, "color_srgb"):
                d.color_srgb = base + [1]
            else:
                d.color = [srgb2lin(b) for b in base] + [1]
    act = bpy.data.actions.get(L.get("action", "idle"))
    if act:
        arm.animation_data_create()
        arm.animation_data.action = act
        try:
            arm.animation_data.action_slot = act.slots[0]
        except Exception:
            pass
    sc.frame_set(L.get("frame", 10))
    for o in new:
        if o.type == "ARMATURE" and o.animation_data and o.animation_data.action:
            o.animation_data.action_extrapolation = "HOLD"

w, h = (int(x) for x in res.split("x"))
sc.render.resolution_x, sc.render.resolution_y = w, h
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.use_denoising = False
sc.render.film_transparent = False
world = bpy.data.worlds.new("w")
sc.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.62, 0.72, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.2
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 50
cam.location = (math.sin(math.radians(yaw)) * dist, math.cos(math.radians(yaw)) * dist, cam_h)
d = Vector((0, 0, cam_h)) - cam.location
cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
