"""Refresh sidecars, catalogs, atlas layouts and asset_manifest.json after build_npc_stylised.py.

python3 assets-src/npc/write_catalogs.py
Reads assets-src/npc/build_report.json and the delivered glb/png files (hashes, bounds, triangles).
"""
import json, os, struct, hashlib, sys

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.dirname(__file__))
REV = "stylised-2026-09-25"
SKIN = ["#F7D9C4", "#EDC3A2", "#D9A377", "#BC7F55", "#94603D", "#6E4128", "#4C2B1A"]
HAIR = ["#1F1712", "#3F2A1D", "#6E4527", "#9C4E2B", "#D9B66E", "#BAB6B0"]
TINT = "ALBEDO *= mix(vec3(1), outfit_tint, COLOR.r) * mix(vec3(1), skin_tint, COLOR.g) * mix(vec3(1), hair_tint, COLOR.b);"
SURFACE = ("Stylised (A Short Hike / Sable): ~1:6.5 head, rounded simple forms, two dark oval eyes with a highlight, brows, "
           "smile, blush, no nose/teeth/eye whites; flat palette atlas with one soft shade step; clean colour-block clothes "
           "with crisp trim; analytic bone-chain weights shared by skin and cloth; Codex rig, rests and clips unchanged")


def rel(p):
    return os.path.relpath(p, REPO)


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def glb_info(p):
    b = open(p, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    lo, hi = [1e9] * 3, [-1e9] * 3
    for m in j["meshes"]:
        for pr in m["primitives"]:
            a = j["accessors"][pr["attributes"]["POSITION"]]
            lo = [min(x, y) for x, y in zip(lo, a["min"])]
            hi = [max(x, y) for x, y in zip(hi, a["max"])]
    anims = sorted(a["name"] for a in j.get("animations", []))
    return {"bounds": [lo, hi], "animations": anims}


def tex(files):
    out = {}
    for k, p in files.items():
        from_png = open(p, "rb").read(32)
        w, h = struct.unpack(">II", from_png[16:24])
        out[k] = {"file": rel(p), "sha256": sha(p), "size": [w, h]}
    return out


def wardrobe_contract():
    import importlib.util
    B = "build_npc_stylised"
    src = open(os.path.join(os.path.dirname(__file__), B + ".py")).read()
    ns = {}
    # the tables are plain literals near the top of the wardrobe section: evaluate just those assignments
    for name in ("WARDROBE_BUILDS", "WARDROBE_OUTFITS", "WARDROBE_HAIR", "WARDROBE_FACES", "SKIN_NAMES", "HAIR_NAMES"):
        i = src.index("\n" + name + " = ") + 1
        j = src.index("\n\n", i) if name != "WARDROBE_FACES" else src.index("\n", src.index("female", i))
        exec(src[i:j], {}, ns)
    helmets = [o for o, (_, hw) in ns["WARDROBE_OUTFITS"].items() if hw]
    return {
        "schema": 1,
        "summary": "Player look = build + outfit + hair + face + skin tone + hair colour. One glb per build holds every part as a "
                   "named MeshInstance3D; show exactly one of each group, hide the rest. Colours are shader parameters, no new meshes.",
        "builds": [{"id": b, "display": {"male": "Masculine build", "female": "Feminine build"}[b],
                    "glb": "res://assets/v2/rider/rider_wardrobe_%s.glb" % b,
                    "lod1": "res://assets/v2/rider/rider_wardrobe_%s_lod1.glb" % b} for b in ns["WARDROBE_BUILDS"]],
        "always_visible": ["body"],
        "outfits": [{"id": o, "node": "outfit_" + o, "display": dn, "helmet": hw} for o, (dn, hw) in ns["WARDROBE_OUTFITS"].items()],
        "hair": [{"id": h, "node": "hair_" + h, "display": dn} for h, dn in ns["WARDROBE_HAIR"].items()],
        "hair_under_helmet": {"node": "hair_tucked", "rule": "when the outfit has helmet=true, show hair_tucked instead of the chosen hair_* "
                              "(the helmet is part of that outfit mesh); restore the chosen hair when the outfit changes"},
        "faces": {b: [{"id": f, "node": "face_" + f, "display": dn} for f, dn in fs.items()] for b, fs in ns["WARDROBE_FACES"].items()},
        "skin_tones": [{"index": i, "display": n, "srgb": h} for i, (n, h) in enumerate(zip(ns["SKIN_NAMES"], SKIN))],
        "hair_colours": [{"index": i, "display": n, "srgb": h} for i, (n, h) in enumerate(zip(ns["HAIR_NAMES"], HAIR))],
        "material": {"shader": "res://content/npc_tint.gdshader",
                     "apply": "for every MeshInstance3D: ShaderMaterial(npc_tint.gdshader) with albedo_tex/orm_tex from the imported "
                              "material (albedo_texture, roughness_texture), outfit_tint = Color.WHITE, skin_tint = skin_tones[i].srgb, "
                              "hair_tint = hair_colours[j].srgb (same as content.gd _dress does for NPCs)",
                     "masks": "COLOR_0.G = skin (tinted by skin_tint), COLOR_0.B = hair and brows (hair_tint), COLOR_0.R = 0 (clothes authored)",
                     "without_shader": "the imported StandardMaterial3D shows white skin/hair: always apply the shader for wardrobe riders"},
        "lod": "instantiate the _lod1 glb beside LOD0 with the same selections, visibility ranges 0-40 m / 40 m+ as player.gd does",
        "animations": "same 16 clips as rider_<outfit>.glb on the same rider_rig; loop every clip except jump (player.gd rule)",
        "defaults": {"build": "male", "outfit": "casual", "hair": "crop", "face": "oval", "skin_tone": 3, "hair_colour": 1},
        "legacy": "rider_<outfit>.glb (casual, cycling, furman, jogger, skater) stay as fixed looks for the current player.gd and crowd.gd",
        "helmet_outfits": helmets,
    }


def main():
    d = os.path.join(REPO, "assets-src/npc/build_report")
    rep = {f[:-5]: json.load(open(os.path.join(d, f))) for f in sorted(os.listdir(d)) if f.endswith(".json")}
    man_p = os.path.join(REPO, "assets-src/asset_manifest.json")
    man = json.load(open(man_p))
    npc_dir = os.path.join(REPO, "game/assets/v2/npc")
    rider_dir = os.path.join(REPO, "game/assets/v2/rider")
    npc_tex = tex({"albedo": os.path.join(npc_dir, "npc_atlas_albedo.png"), "orm": os.path.join(npc_dir, "npc_atlas_orm.png")})
    for t, info in sorted(rep.items()):
        if t.startswith("rider_helmet_"):
            continue  # the riding helmet glbs are described by life_catalog wardrobe.riding_helmet (see build_npc_stylised.build_helmet)
        rider = t.startswith("rider_")
        d = rider_dir if rider else npc_dir
        glb = os.path.join(d, t + ".glb")
        gi = glb_info(glb)
        comp = info["components"]
        stored = sum(comp.values())
        lod = t.endswith("_lod1")
        base = t[:-5] if lod else t
        ward = base.startswith("rider_wardrobe_")
        if ward:
            tx = tex({"albedo": os.path.join(d, "rider_wardrobe_albedo.png"), "orm": os.path.join(d, "rider_wardrobe_orm.png")})
        elif rider:
            o = base[len("rider_"):]
            tx = tex({"albedo": os.path.join(d, "rider_%s_albedo.png" % o), "orm": os.path.join(d, "rider_%s_orm.png" % o)})
        else:
            tx = npc_tex
        library = "face_oval" in comp
        g = lambda pre: max([v for k, v in comp.items() if k.startswith(pre)] or [0])
        max_vis = comp.get("body", 0) + g("face_") + g("hair_") + g("outfit_") if library else stored
        key = ("rider/" if rider else "npc/") + t
        ent = man.get(key, {})
        md = dict(ent.get("metadata", {}))
        md.pop("geometry_preserved_from_sha256", None)
        md["revision"] = REV
        md["surface"] = SURFACE
        md["animations"] = gi["animations"]
        md["normal_map"] = "none (flat style); ORM flat: AO 1, roughness 0.86, metallic 0"
        if library:
            sex = "male" if t.startswith(tuple(b + "_male" for b in ["slim", "average", "athletic", "sturdy"])) else None
            faces = sorted(k for k in comp if k.startswith("face_"))
            hairs = sorted(k for k in comp if k.startswith("hair_"))
            outfits = sorted(k for k in comp if k.startswith("outfit_"))
            defaults = {"face": "face_round" if base == "child" else ("face_glasses" if base == "elder" else "face_oval"),
                        "hair": "hair_bald" if base == "elder" else ("hair_crop" if base.endswith("_male") or base == "child" else "hair_bob"),
                        "outfit": "outfit_casual"}
            dvis = comp["body"] + comp[defaults["face"]] + comp[defaults["hair"]] + comp[defaults["outfit"]]
            side = {"defaults": defaults, "face_variants": faces, "hair_variants": hairs, "outfit_variants": outfits,
                    "stored_triangles": stored, "height_m": round(gi["bounds"][1][1], 4),
                    "skin_palette_srgb": SKIN, "hair_palette_srgb": HAIR, "tint_shader": TINT,
                    "component_triangles": dict(sorted(comp.items())), "max_visible_triangles": max_vis,
                    "default_visible_triangles": dvis, "revision": REV,
                    **({"wardrobe": "player rider build %s: see life_catalog.json 'wardrobe' for the selection contract" % base.split("_")[2]} if ward else {}),
                    "role_outfits": {"outfit_furman": "Furman student: purple hoodie, white band, backpack",
                                     "outfit_barista": "Swamp Rabbit Cafe barista: cream tee, green apron",
                                     "outfit_gardener": "Falls Park gardener: green tee, canvas overalls, gloves, boots",
                                     "outfit_trolley": "Greenville trolley driver: white shirt, trolley-red vest, navy tie/trousers",
                                     "outfit_biketaxi": "Greenville Bike Taxi driver: lime jersey, black panels, gloves",
                                     "outfit_uniform": "park / transit uniform: sage polo, khakis",
                                     "outfit_runner": "runner: tinted tank, short shorts, bright shoes",
                                     "outfit_cycling": "cyclist: tinted jersey, bib shorts, gloves"}}
            if lod:
                side.update({"lod": 1, "source_asset": base})
            json.dump(side, open(os.path.join(d, t + ".json"), "w"), indent=2)
            md["defaults"] = defaults
            md["visible_components"] = "body plus exactly one face_*, hair_*, outfit_*; hide all alternatives before display"
            md["palette_masks"] = "COLOR_0.R clothing, G skin, B hair; multiply three masked palette tints"
        ent.update({"asset": rel(glb), "bytes": os.path.getsize(glb), "collision_triangles": 0, "metadata": md,
                    "sha256": sha(glb), "source": rel(os.path.join(REPO, "assets-src", "rider" if rider else "npc", t + ".blend")),
                    "textures": tx, "triangles": stored})
        ent["max_visible_triangles"] = max_vis
        man[key] = ent
        if ward:
            md["palette_masks"] = "COLOR_0.G skin, B hair; clothing authored (R 0); use game/content/npc_tint.gdshader with outfit_tint white"
            md["wardrobe_build"] = base.split("_")[2]
            ent["metadata"] = md
            man[key] = ent
        if rider and not lod and not ward and "palette_keys" in info:
            o = base[len("rider_"):]
            lay = {"size": 1024, "grid": 16, "cell_px": 64, "origin": "top-left",
                   "halves": "left = base colour, right = soft shade step (skin / hair loops facing down)",
                   "swatches": [{"index": i, "cell": [i % 16, i // 16], "hex": k[0], "kind": k[1]} for i, k in enumerate(info["palette_keys"])]}
            json.dump(lay, open(os.path.join(d, "rider_%s_layout.json" % o), "w"), indent=1)
        # life catalogs (legacy npc bodies, rider bases)
        cat_p = os.path.join(d, "life_catalog.json")
        cat = json.load(open(cat_p))
        if ward and not any(m["name"] == t for m in cat["modules"]):
            cat["modules"].append({"name": t, "path": rel(glb), "sha256": "", "triangles": 0, "visual_bounds_godot_m": [], "markers_godot_m": {},
                                   "colliders": 0, "textures": {}, "metadata": {"animation_fps": 24, "animations": gi["animations"],
                                   "rig": "rider_rig, 18 bones, identical to rider_<outfit>.glb", "wardrobe_build": base.split("_")[2],
                                   **({"lod": 1, "intended_switch_m": 40} if lod else {})}})
        if ward:
            cat["wardrobe"] = wardrobe_contract()
        for m in cat["modules"]:
            if m["name"] == t:
                m["sha256"] = ent["sha256"]
                m["triangles"] = stored
                m["visual_bounds_godot_m"] = gi["bounds"]
                m["textures"] = tx
                mm = m.setdefault("metadata", {})
                mm.pop("geometry_preserved_from_sha256", None)
                mm["surface"] = SURFACE
                mm["revision"] = REV
                if rider:
                    mm["height_m"] = round(gi["bounds"][1][1], 3)
                else:
                    mm["tint"] = ("body mesh, npc_atlas material, COLOR_0.R main-garment mask (skin/hair authored in the atlas); "
                                  "shader albedo *= mix(vec3(1), outfit_tint, COLOR.r); disable vertex-color-as-albedo")
        open(cat_p, "w").write(json.dumps(cat, indent=2) + "\n")
    # re-read right before writing: other agents also touch the manifest; only our npc/ and rider/ keys change
    cur = json.load(open(man_p))
    for k, v in man.items():
        if k.startswith(("npc/", "rider/")):
            cur[k] = v
    open(man_p, "w").write(json.dumps(cur, indent=2, sort_keys=True) + "\n")
    print("catalogs + manifest refreshed for", len(rep), "targets")


if __name__ == "__main__":
    main()
