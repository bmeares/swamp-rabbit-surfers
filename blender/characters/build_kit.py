# b40 CHAR: build the stylised low-poly character kit onto the Codex rigs (same 18 bones, same clips).
#   blender -b --factory-startup -P blender/characters/build_kit.py -- [--only average_female] [--out DIR]
# For every rig: import its Codex glb (armature + actions), drop the Codex meshes, build the kit parts for LOD0 and LOD1
# (kit_parts.py), add the personality clips (kit_anims.py) and export <name>.glb / <name>_lod1.glb plus a <name>.json
# sidecar under game/assets/characters/. Node names keep the Codex contract (body, face_*, hair_*, outfit_*), so
# content.gd / player.gd select parts the same way; prop_* parts are new and hidden unless asked for.
import bpy, sys, os, json, math
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import importlib
import kit_geo, kit_parts
importlib.reload(kit_geo)
importlib.reload(kit_parts)
from kit_parts import Rig, head, hair, outfit, body, prop, riding_helmet, HAIR_STYLES, OUTFITS, PROPS

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "game", "assets", "v2")
OUT = os.path.join(ROOT, "game", "assets", "characters")

NPC_OUTFITS = ["barista", "biketaxi", "blazer", "blazer_skirt", "business", "cardigan", "casual", "cycling", "furman", "gardener", "hoodie", "runner", "sundress", "trolley", "uniform",
               "henley", "vest_top", "pantsuit"]  # b40 CHAR2: from the reference photos
RIDER_OUTFITS = ["business", "casual", "cycling", "flannel", "furman", "hoodie", "jogger", "rainshell", "skater", "sundress", "volunteer", "wintercoat"]
FACES_F = ["oval", "round", "angular", "freckles", "glasses"]
FACES_M = ["oval", "round", "angular", "glasses", "beard", "stubble"]

RIGS = {
    # name: (source glb, kind, sex, build, outfits, faces, extra parts)
    "average_female": ("npc/average_female.glb", "adult", "female", "average", NPC_OUTFITS, FACES_F + ["beard"], PROPS),
    "average_male": ("npc/average_male.glb", "adult", "male", "average", NPC_OUTFITS, FACES_M + ["freckles"], PROPS),
    "slim_female": ("npc/slim_female.glb", "adult", "female", "slim", NPC_OUTFITS, FACES_F + ["beard"], []),
    "slim_male": ("npc/slim_male.glb", "adult", "male", "slim", NPC_OUTFITS, FACES_M + ["freckles"], []),
    "athletic_female": ("npc/athletic_female.glb", "adult", "female", "athletic", NPC_OUTFITS, FACES_F + ["beard"], []),
    "athletic_male": ("npc/athletic_male.glb", "adult", "male", "athletic", NPC_OUTFITS, FACES_M + ["freckles"], []),
    "child": ("npc/child.glb", "child", "female", "average", NPC_OUTFITS, ["oval", "round", "angular", "freckles", "glasses"], []),
    "elder": ("npc/elder.glb", "elder", "male", "average", NPC_OUTFITS, FACES_M + ["freckles"], PROPS),
    "rider_wardrobe_male": ("rider/rider_wardrobe_male.glb", "rider", "male", "average", RIDER_OUTFITS, ["oval", "round", "glasses", "beard"], []),
    "rider_wardrobe_female": ("rider/rider_wardrobe_female.glb", "rider", "female", "average", RIDER_OUTFITS, ["oval", "round", "glasses", "freckles"], []),
}
RIDER_EXTRA_HAIR = ["tucked", "under_bob", "under_long", "under_ponytail"]


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = a[a.index("--only") + 1].split(",") if "--only" in a else None
    out = a[a.index("--out") + 1] if "--out" in a else OUT
    return only, out


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat():
    m = bpy.data.materials.get("kit") or bpy.data.materials.new("kit")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs[0], bsdf.inputs[0])
    return m


def to_object(part, arm, material):
    me = bpy.data.meshes.new(part.name)
    part.bm.to_mesh(me)
    part.bm.free()
    ca = me.color_attributes.get("Col")
    if ca:
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = me.color_attributes.find("Col")
    ob = bpy.data.objects.new(part.name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(material)
    if part.groups == ["__root__"]:
        ob.parent = arm  # a static prop beside the character (Mary's bike): follows the root, no bones
        return ob
    for g in part.groups:
        ob.vertex_groups.new(name=g)
    ob.parent = arm
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return ob


def build(name, spec, out_dir, lod):
    src, kind, sex, build_t, outfits, faces, props = spec
    reset()
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, src))
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    for o in [o for o in bpy.data.objects if o.type != "ARMATURE"]:
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    rig = Rig(arm, kind, sex, build_t)
    import kit_anims
    importlib.reload(kit_anims)
    kit_anims.add(arm, rig, kind)  # personality clips first: the held props are authored in their pose
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
    material = mat()
    parts = [body(rig, lod)]
    parts += [head(rig, f, lod) for f in faces]
    styles = HAIR_STYLES + (RIDER_EXTRA_HAIR if kind == "rider" else [])
    parts += [hair(rig, h, lod) for h in styles]
    parts += [outfit(rig, o, lod) for o in outfits]
    parts += [prop(rig, pn, lod) for pn in props]
    if kind == "rider":
        parts.append(riding_helmet(rig, lod))
    tris = {}
    for p in parts:
        tris[p.name] = p.tris()
        to_object(p, arm, material)
    for o in bpy.data.objects:
        o.hide_set(False)
        o.hide_render = False
    fn = os.path.join(out_dir, name + ("_lod1" if lod else "") + ".glb")
    os.makedirs(os.path.dirname(fn), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=fn, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_animations=True, export_animation_mode="ACTIONS", export_skins=True, export_morph=False,
                              export_apply=False, export_yup=True, export_texcoords=True, export_normals=True, export_extras=False,
                              export_force_sampling=True, export_optimize_animation_size=True, export_materials="EXPORT",
                              export_image_format="NONE")
    return rig, tris, faces, styles, outfits, props


def main():
    only, out = args()
    for name, spec in RIGS.items():
        if only and name not in only:
            continue
        sub = "rider" if spec[1] == "rider" else "npc"
        d = os.path.join(out, sub)
        info = {}
        for lod in (0, 1):
            rig, tris, faces, styles, outfits, props = build(name, spec, d, lod)
            info[lod] = tris
        side = {
            "kit": "b40-char",
            "summary": "b40 CHAR stylised low-poly kit on the Codex rig. COLOR_0 = authored albedo (sRGB), UV.x*8 = tint channel "
                       "(0 none, 1 outfit, 2 skin, 3 hair, 4 accent), UV.y = baked shade. Shader: game/assets/characters/kit.gdshader.",
            "face_variants": ["face_" + f for f in faces],
            "hair_variants": ["hair_" + h for h in styles],
            "outfit_variants": ["outfit_" + o for o in outfits],
            "prop_variants": ["prop_" + p for p in props],
            "outfit_defaults": {o: OUTFITS[o]["top"].split(":")[-1] for o in outfits},
            "component_triangles": info[0],
            "component_triangles_lod1": info[1],
            "height_m": round(rig.hc.z + rig.hr * 1.1, 3),
            "head_centre_godot": [0.0, round(rig.hc.z, 4), round(-rig.hc.y, 4)],
            "head_radius": round(rig.hr, 4),
        }
        src_side = os.path.join(SRC, spec[0].replace(".glb", ".json"))
        if os.path.exists(src_side):
            s = json.load(open(src_side))
            for k in ("skin_palette_srgb", "hair_palette_srgb"):
                if k in s:
                    side[k] = s[k]
        json.dump(side, open(os.path.join(d, name + ".json"), "w"), indent=1)
        mx = max(info[0][k] for k in info[0] if k.startswith("outfit_"))
        print("KIT", name, "body", info[0]["body"], "max outfit", mx, "lod1 outfit max",
              max(info[1][k] for k in info[1] if k.startswith("outfit_")), "max hair", max(info[0][k] for k in info[0] if k.startswith("hair_")))


main()
