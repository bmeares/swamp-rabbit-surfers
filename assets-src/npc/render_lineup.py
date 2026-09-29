"""Lineup renders of NPC / rider glbs, emulating game/content/npc_tint.gdshader.

blender -b -P assets-src/npc/render_lineup.py -- spec.json
spec: {"out": "...png", "res": [w, h], "views": ["front", "three_quarter"], "people": [
  {"glb": path, "show": ["body", "face_oval", ...] (omit = all meshes), "tint": {"outfit": "#hex", "skin": "#hex", "hair": "#hex"},
   "clip": "walk", "frame": 7, "label": "..."}]}
Cycles CPU, day sun + sky fill. One image per view: out_<view>.png.
"""
import bpy, sys, json, math, os
from mathutils import Vector

spec = json.load(open(sys.argv[sys.argv.index("--") + 1]))
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.render.engine = "CYCLES"
scn.cycles.device = "CPU"
scn.cycles.samples = spec.get("samples", 48)
scn.cycles.use_denoising = True
scn.render.resolution_x, scn.render.resolution_y = spec.get("res", [2048, 1024])
scn.render.film_transparent = False
scn.render.fps = 24
scn.view_settings.view_transform = "Standard"
scn.view_settings.look = "None"


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


def tint_material(src, tint, ident):
    """albedo *= mix(1,outfit,R)*mix(1,skin,G)*mix(1,hair,B) like npc_tint.gdshader."""
    m = bpy.data.materials.new("prev_%s" % ident)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    img = None
    orm = None
    if src and src.node_tree:
        for n in src.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image:
                if "albedo" in n.image.name:
                    img = n.image
                elif "orm" in n.image.name:
                    orm = n.image
    col = nt.nodes.new("ShaderNodeRGB")
    col.outputs[0].default_value = (0.8, 0.8, 0.8, 1)
    base = col.outputs[0]
    if img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        t.interpolation = "Linear"
        base = t.outputs[0]
    va = nt.nodes.new("ShaderNodeVertexColor")
    va.layer_name = "Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(va.outputs[0], sep.inputs[0])
    has_col = tint is not None
    if has_col:
        for i, key in enumerate(["outfit", "skin", "hair"]):
            c = nt.nodes.new("ShaderNodeRGB")
            c.outputs[0].default_value = srgb(tint.get(key, "#ffffff"))
            mx = nt.nodes.new("ShaderNodeMix")
            mx.data_type = "RGBA"
            mx.inputs["A"].default_value = (1, 1, 1, 1)
            nt.links.new(sep.outputs[i], mx.inputs["Factor"])
            nt.links.new(c.outputs[0], mx.inputs["B"])
            mul = nt.nodes.new("ShaderNodeMix")
            mul.data_type = "RGBA"
            mul.blend_type = "MULTIPLY"
            mul.inputs["Factor"].default_value = 1.0
            nt.links.new(base, mul.inputs["A"])
            nt.links.new(mx.outputs["Result"], mul.inputs["B"])
            base = mul.outputs["Result"]
    nt.links.new(base, bsdf.inputs["Base Color"])
    # Godot's npc_tint shader culls back faces: show them transparent so inverted winding is visible here too
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mixs = nt.nodes.new("ShaderNodeMixShader")
    out = nt.nodes["Material Output"]
    nt.links.new(geo.outputs["Backfacing"], mixs.inputs[0])
    nt.links.new(bsdf.outputs[0], mixs.inputs[1])
    nt.links.new(tr.outputs[0], mixs.inputs[2])
    nt.links.new(mixs.outputs[0], out.inputs["Surface"])
    if orm:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = orm
        t.image.colorspace_settings.name = "Non-Color"
        s2 = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(t.outputs[0], s2.inputs[0])
        nt.links.new(s2.outputs[1], bsdf.inputs["Roughness"])
        nt.links.new(s2.outputs[2], bsdf.inputs["Metallic"])
    else:
        bsdf.inputs["Roughness"].default_value = 0.8
        bsdf.inputs["Metallic"].default_value = 0.0
    return m


people = spec["people"]
gap = spec.get("gap", 0.85)
xs = [(i - (len(people) - 1) / 2) * gap for i in range(len(people))]
tops = []
for i, p in enumerate(people):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=p["glb"])
    new = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in new if o.type == "ARMATURE"), None)
    show = p.get("show")
    for o in new:
        if o.type == "MESH":
            if o.parent is None and not o.vertex_groups:
                bpy.data.objects.remove(o)  # importer bone-shape icosphere
                continue
            base_name = o.name.split(".")[0]
            vis = show is None or base_name in show
            o.hide_render = not vis
            if vis:
                src = o.active_material
                o.data.materials.clear()
                o.data.materials.append(tint_material(src, p.get("tint"), "%d_%s" % (i, base_name)))
    root = arm or new[0]
    root.location.x += xs[i]
    root.location.z += p.get("z", 0.0)
    for at in p.get("attach", []):  # extra glbs at the person's origin (e.g. vehicles/skates.glb as crowd.gd adds it)
        b2 = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=at["glb"])
        for o in [o for o in bpy.data.objects if o not in b2]:
            if o.type == "MESH" and o.parent is None and not o.vertex_groups:
                bpy.data.objects.remove(o)
                continue
            if o.parent is None:
                o.location.x += xs[i]
                o.location.z += at.get("z", 0.0)
    rot = p.get("rot", 0.0)
    root.rotation_euler.z += math.radians(rot)
    if arm and p.get("clip"):
        act = bpy.data.actions.get(p["clip"]) or next((a for a in bpy.data.actions if a.name.split(".")[0] == p["clip"] and a.name not in [x.name for x in []]), None)
        # actions imported per file get suffixes; pick the one made by this import
        cands = [a for a in bpy.data.actions if a.name.split(".")[0] == p["clip"]]
        act = cands[-1] if cands else None
        if act and p.get("frame") is not None:  # per-person frame through an offset NLA strip
            arm.animation_data_create()
            arm.animation_data.action = None
            for tr in list(arm.animation_data.nla_tracks):
                arm.animation_data.nla_tracks.remove(tr)
            tr = arm.animation_data.nla_tracks.new()
            st = tr.strips.new(act.name, int(act.frame_range[0]), act)
            st.frame_start_ui = spec.get("frame", 1) - (p["frame"] - act.frame_range[0])
            if hasattr(st, "action_slot") and act.slots:
                st.action_slot = act.slots[0]
        elif act:
            arm.animation_data_create()
            arm.animation_data.action = act
            if hasattr(arm.animation_data, "action_slot") and act.slots:
                arm.animation_data.action_slot = act.slots[0]
    p["_arm"] = arm

frame = spec.get("frame", 1)
scn.frame_set(frame)
for i, p in enumerate(people):
    arm = p["_arm"]
    if arm and p.get("frame") is not None and p.get("clip"):
        pass
# per-person frames: set frame offset through NLA is complex; use global frame, but allow per-person override via action frame shift
for p in people:
    if p["_arm"] and p.get("frame") is not None and p["_arm"].animation_data and p["_arm"].animation_data.action:
        pass
bpy.context.view_layer.update()

# world + lights
world = bpy.data.worlds.new("w")
scn.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
sky = world.node_tree.nodes.new("ShaderNodeTexGradient")
bg.inputs[0].default_value = srgb("#b9d4ea")
bg.inputs[1].default_value = 0.9
sun = bpy.data.lights.new("sun", "SUN")
sun.energy = 3.2
sun.color = srgb("#fff1dc")[:3]
sun.angle = math.radians(4)
so = bpy.data.objects.new("sun", sun)
scn.collection.objects.link(so)
so.rotation_euler = (math.radians(50), 0, math.radians(35))
bpy.ops.mesh.primitive_plane_add(size=60)
ground = bpy.context.object
gm = bpy.data.materials.new("ground")
gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = srgb(spec.get("ground", "#a9b98a"))
gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
ground.data.materials.append(gm)

cam_d = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_d)
scn.collection.objects.link(cam)
scn.camera = cam
width = (len(people) - 1) * gap + 1.0
h = spec.get("height", 1.9)
views = spec.get("views", ["front", "three_quarter"])
out = spec["out"]
for v in views:
    cam_d.type = "ORTHO"
    aspect = scn.render.resolution_x / scn.render.resolution_y
    cam_d.ortho_scale = max(width, h * 1.12 * aspect) if aspect >= 1 else max(width / aspect, h * 1.12)
    cam_d.ortho_scale = max(width * 1.02, h * 1.12 * aspect)
    target = Vector((0, 0, h * 0.5))
    if v == "front":
        d = Vector((0, 1, 0.08))
    elif v == "three_quarter":
        d = Vector((0.55, 1, 0.22))
    elif v == "back":
        d = Vector((0, -1, 0.1))
    elif v == "side":
        d = Vector((1, 0, 0.08))
    elif v == "close":
        d = Vector(spec.get("close_dir", [0.35, 1, 0.1]))
    d.normalize()
    cam.location = target + d * 20
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    if v == "close":
        cam_d.ortho_scale = spec.get("close_scale", 0.9)
        cam.location = Vector((spec.get("close_x", 0), 0, spec.get("close_z", 1.55))) + d * 20
    scn.render.filepath = out.replace(".png", "_%s.png" % v)
    bpy.ops.render.render(write_still=True)
    print("WROTE", scn.render.filepath)
