"""Refresh game/assets/v2/wildlife/wildlife_catalog.json and the wildlife rows of assets-src/asset_manifest.json
from the rebuilt glbs (hashes, bytes, triangles, textures, clips). python3 assets-src/wildlife/write_catalog.py"""
import json, os, hashlib, struct, copy
R = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
W = os.path.join(R, "game/assets/v2/wildlife")
CAT = os.path.join(W, "wildlife_catalog.json")
MAN = os.path.join(R, "assets-src/asset_manifest.json")
BASES = ["blue_jay", "butterfly_monarch", "butterfly_swallowtail", "cardinal", "dog", "great_blue_heron", "grey_squirrel", "mallard",
         "mockingbird", "turtle_on_log", "mallard_hen", "swamp_rabbit"]
ATLAS = {"mallard_hen": "mallard"}
AUTH = "Stylised rebuild (A Short Hike / Sable direction) on Codex's rig and clips; docs/CHECKPOINT-wildlife.md"


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def png_size(p):
    b = open(p, "rb").read(24)
    return list(struct.unpack(">II", b[16:24]))


def glb_info(p):
    b = open(p, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    tris = 0
    for m in j["meshes"]:
        if m.get("name", "").endswith("-colonly"):
            continue
        for pr in m["primitives"]:
            tris += j["accessors"][pr["indices"]]["count"] // 3
    col = sum(j["accessors"][pr["indices"]]["count"] // 3 for m in j["meshes"] if m.get("name", "").endswith("-colonly") for pr in m["primitives"])
    anims = {}
    for a in j.get("animations", []):
        mx = max(j["accessors"][s["input"]]["max"][0] for s in a["samplers"])
        anims[a["name"]] = round(mx, 4)
    return tris, col, anims


def tex(name):
    at = ATLAS.get(name, name)
    out = {}
    for k in ("albedo", "orm"):
        f = os.path.join(W, "%s_%s.png" % (at, k))
        out[k] = {"file": os.path.relpath(f, R), "sha256": sha(f), "size": png_size(f)}
    return out


cat = json.load(open(CAT))
man = json.load(open(MAN))
for n in BASES:
    g = os.path.join(W, n + ".glb")
    tris, col, anims = glb_info(g)
    e = cat["assets"].get(n) or copy.deepcopy(cat["assets"]["mallard" if n == "mallard_hen" else "grey_squirrel"])
    md = e.setdefault("metadata", {})
    md["authorship"] = AUTH
    md["animations"] = list(anims)
    md["clip_lengths_s"] = anims
    md["looping"] = {c: c not in ("takeoff", "slide") for c in anims}
    md["double_sided"] = n.startswith("butterfly_")
    if n.startswith(("cardinal", "blue_jay", "mockingbird", "great_blue_heron", "mallard")):
        md["rest_pose"] = "Wings spread; the resting clips fold them along the flanks (re-keyed values, same key times)."
    if n == "mallard_hen":
        md["kind"] = "bird (mallard hen)"
    if n == "swamp_rabbit":
        md.update({"kind": "mammal (swamp rabbit)", "root_motion": "in place (hop 0.375 s, run 0.54 s cycles; the engine moves it)",
                   "leash_marker": None})
    if n == "turtle_on_log":
        md.update({"kind": "two sliders on a log (skinned turtles, static log)", "collision": "log only"})
    e.update({"asset": os.path.relpath(g, R), "bytes": os.path.getsize(g), "sha256": sha(g), "triangles": tris, "collision_triangles": col,
              "source": "assets-src/wildlife/%s.blend" % n, "textures": tex(n)})
    l1 = os.path.join(W, n + "_lod1.glb")
    if os.path.exists(l1):
        t1, _, _ = glb_info(l1)
        e["lod1"] = {"asset": os.path.relpath(l1, R), "triangles": t1, "sha256": sha(l1)}
    cat["assets"][n] = e
    # manifest rows: same schema as the catalog entry (lod1 as its own row)
    row = {k: v for k, v in e.items() if k != "lod1"}
    man["wildlife/" + n] = row
    if os.path.exists(l1):
        r1 = copy.deepcopy(row)
        t1, c1, _ = glb_info(l1)
        r1.update({"asset": os.path.relpath(l1, R), "bytes": os.path.getsize(l1), "sha256": sha(l1), "triangles": t1,
                   "source": "assets-src/wildlife/%s_lod1.blend" % n})
        man["wildlife/%s_lod1" % n] = r1
json.dump(cat, open(CAT, "w"), indent=2, sort_keys=True)
json.dump(man, open(MAN, "w"), indent=2, sort_keys=True)
print("catalog + manifest:", len(BASES), "species")
