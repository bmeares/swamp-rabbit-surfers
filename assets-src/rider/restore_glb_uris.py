"""After a builder re-export, point the glb's image uris back where tools/dedupe_textures.py had them (the shared
rider_casual_orm.png, original uri kept in extras.srs_uri), without running the repo-wide dedupe.

    python3 assets-src/rider/restore_glb_uris.py <glb> [<glb> ...]
Only the JSON chunk changes; the binary chunk is copied as is.
"""
import json, struct, sys

ALIAS = {"rider_wardrobe_orm.png": "rider_casual_orm.png",  # tools/dedupe_textures.py canonical files (byte-identical)
         "npc_atlas_orm.png": "../rider/rider_casual_orm.png"}  # the NPC libraries (game/assets/v2/npc/*.glb)

for path in sys.argv[1:]:
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    rest = b[20 + jl:]
    n = 0
    for im in j.get("images", []):
        u = im.get("uri", "")
        if u in ALIAS:
            im["uri"] = ALIAS[u]
            im.setdefault("extras", {})["srs_uri"] = u
            n += 1
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + len(rest)) + struct.pack("<II", len(js), 0x4E4F534A) + js + rest
    open(path, "wb").write(out)
    print("URIS", path, n)
