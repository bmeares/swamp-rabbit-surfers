"""Texture import settings for the 3D asset folders (memory, docs/CHECKPOINT-memory.md).
Codex's pngs arrive with Godot's lossless default (compress/mode=0, no mipmaps): a 4K map then costs 64 MB of RAM
(and of unified VRAM on phones) instead of 11-22 MB. This does what the editor's detect_3d would do on first use:
VRAM compressed (S3TC/BPTC desktop, ETC2/ASTC mobile) + mipmaps, normal maps as normal maps (RGTC), and imports
flat maps (constant, or within 2/255 of their 256 px version: flat normals) at 256 px and maps made of uniform
4x4 pixel blocks (Codex's per-cell ORM atlases) at a quarter size: the same texels, only edge filtering differs.
Size caps (DESIGN "Art direction": 1080p target, no 4K anywhere): hero landmark maps 2048, every other 3D class
1024 (CAP); flat maps 256, uniform-block atlases a quarter (2K -> 512). A uniform-block atlas keeps its lossless quarter size under its class
cap (a 4K landmark ORM atlas -> 1024: going to 512 would average neighbouring cells). The sky pngs keep their
compression (the env shader samples them) and only get a cap: stars.png 2048 (equirect panorama), moon maps 1024.
Idempotent; prints how many .import files changed (then `godot --headless --path game --import`).
Run: python3 tools/texture_imports.py [--check | --write] [--tree-cards]
--tree-cards limits the pass to the canopy and PS2 tree cards. --check exits 1 if any would change."""
import glob, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(HERE, "..", "game")
TREE_DIRS = ("foliage/canopy", "foliage/ps2")
DIRS = ["buildings", "foliage", *TREE_DIRS, "landmarks", "props", "roads", "vehicles", "npc", "rider", "wildlife"]  # not sky / vista / pipeline
CAP = {"landmarks": 1024}  # build 4 (size pass): was 2048; the phones already drew landmarks from a 1024 mip
# Build 4 size pass (assets-src/shrink/): per-role caps under the class cap, all platforms (Godot has one size_limit;
# the Android package lowers them further: assets-src/shrink/android_variant.py).  PS2 direction: 128-512 px atlases.
# Landmark albedo 512 (heroes 1024), landmark normal / orm 256, emissive 512; foliage kit albedo 512, normal / orm 256;
# road normal / orm 512; kit normals 512; props albedo 512. Visible tree cards keep their 1024 silhouettes.
# Normal maps have a separate array, so they can start one mip down (64 x 128 per view).
ROLE_CARDS = {"loblolly_pine_medium", "willow_oak_medium", "red_maple_medium", "southern_magnolia_medium"}
ROLE_VISTA = {"willow_oak_mature", "loblolly_pine_mature"}
ROLE_HEROES = {"falls_park", "falls_park_granite", "falls_park_whitewater", "liberty_bridge", "peace_center", "unity_park_bridge",
	"unity_park_playground", "unity_park_splash_pad", "swamp_rabbit_cafe", "fluor_field"}


def role_cap(png, d):
	base = os.path.basename(png)[:-4]
	if base.endswith("_impostor") or base.endswith("_impostor_normal"):
		b = base[:base.rindex("_impostor")]
		if d == "foliage/canopy" or (d == "foliage/ps2" and b in ROLE_CARDS):
			return 512 if base.endswith("_normal") else 1024
		return 1024 if b in ROLE_VISTA and d == "foliage" else 256
	if d == "landmarks":
		if base.endswith("_albedo"):
			return 1024 if base[:-len("_albedo")] in ROLE_HEROES else 512
		if base.endswith(("_orm", "_normal")):
			return 256
		if base.endswith("_emissive"):
			return 512
	if d in ("roads",) and base.endswith(("_normal", "_orm")):
		return 512
	if d == "foliage":
		if base.endswith("_albedo"):
			return 512
		if base.endswith(("_normal", "_orm")):
			return 256
	if d in ("buildings", "props", "vehicles") and base.endswith("_normal") and not base.endswith("impostor_normal"):
		return 512
	if d == "props" and base.endswith("_albedo"):
		return 512
	return 1 << 30
CAP_3D = 1024
# Normal maps that shipped (2.13.0 / 2.14.0) imported as plain colour textures; flipping them would put their ctex in a
# patch for no visible gain, so they are left as shipped.
SHIPPED_PLAIN_NORMALS = {"playground_atlas_normal"}
SKY = {"stars": 2048}  # sky pngs: size cap only; others CAP_3D


CACHE = os.path.join(GAME, ".godot", "texture_flat_cache.json")  # png -> [mtime, size, size limit or 0]
_cache = {}


def limit(png):
    """Import size limit that loses nothing for this png (0 = keep its size)."""
    if os.path.getsize(png) > 400_000:
        return 0
    st = os.stat(png)
    c = _cache.get(png)
    if c and c[0] == st.st_mtime and c[1] == st.st_size and len(c) == 3 and type(c[2]) is int:
        return c[2]
    _cache[png] = [st.st_mtime, st.st_size, _limit(png)]
    return _cache[png][2]


def cap(png, class_cap):
    """Size limit for a png in a class: the lossless limit when it has one (flat: 256, uniform blocks: quarter),
    capped by the class; else the class cap (never 0 = full size, so no 4K survives)."""
    lim = limit(png)
    return min(lim, class_cap) if lim else class_cap


def _limit(png):
    try:
        from PIL import Image
        import numpy as np
    except ImportError:
        return 0
    im = Image.open(png).convert("RGBA")
    if im.size[0] <= 256 or im.size[1] <= 256:
        return 0
    a = np.asarray(im, dtype=np.int16)
    b = np.asarray(im.resize((256, 256), Image.BOX).resize(im.size, Image.BILINEAR), dtype=np.int16)
    if int(np.abs(a - b).max()) <= 2:
        return 256
    h, w = a.shape[0] // 4, a.shape[1] // 4
    blk = a[:h * 4, :w * 4].reshape(h, 4, w, 4, 4)
    if (blk.max(axis=(1, 3)) - blk.min(axis=(1, 3))).max() <= 2:
        return max(256, max(im.size) // 4)
    return 0


def main():
    import json
    tree_only = "--tree-cards" in sys.argv
    if not tree_only and os.path.exists(CACHE):
        _cache.update(json.load(open(CACHE)))
    changed = []
    for d in TREE_DIRS if tree_only else DIRS:
        for imp in sorted(glob.glob(os.path.join(GAME, "assets", "v2", d, "*.png.import"))):
            s = open(imp).read()
            png = imp[:-len(".import")]
            want = {"compress/mode": "2", "mipmaps/generate": "true"}
            base = os.path.basename(png)[:-4]
            card = d in TREE_DIRS and base.endswith(("_impostor", "_impostor_normal"))
            if tree_only and not card:
                continue
            if base.endswith("_normal") and not base.endswith("impostor_normal") and base not in SHIPPED_PLAIN_NORMALS:  # impostor normals are tree-local XYZ
                want["compress/normal_map"] = "1"
            m = re.search(r"^process/size_limit=(\d+)$", s, flags=re.M)
            if card:
                # far_field.gd builds one array per channel. All layers, including seasonal
                # replacements, must agree in dimensions, format and mip count.
                want["process/size_limit"] = str(role_cap(png, d))
                if d == "foliage/canopy" and base.endswith("_winter_impostor"):
                    want["mipmaps/preserve_alpha_test_coverage"] = "true"
                    want["mipmaps/alpha_test_threshold"] = "0.5"
            elif os.path.exists(png) and not (m and int(m.group(1)) > 0):
                # b36: only a fresh import (size_limit 0 = full size) gets a cap here. A limit already set (the build 4
                # shrink pass's 256 / 512 role caps, a hand-picked 2048 hero albedo) is kept as shipped: this tool
                # used to reset all of them to the class cap whenever check_all ran (b35's 258-file clobber).
                want["process/size_limit"] = str(min(cap(png, CAP.get(d, CAP_3D)), role_cap(png, d)))
            s2 = s
            for k, v in want.items():
                s2 = re.sub(r"^%s=.*$" % re.escape(k), "%s=%s" % (k, v), s2, flags=re.M)
            if s2 != s:
                changed.append(imp)
                if "--check" not in sys.argv:
                    open(imp, "w").write(s2)
    sky = [] if tree_only else glob.glob(os.path.join(GAME, "assets", "v2", "sky", "*.png.import"))
    for imp in sorted(sky):
        s = open(imp).read()
        base = os.path.basename(imp)[:-len(".png.import")]
        m = re.search(r"^process/size_limit=(\d+)$", s, flags=re.M)
        s2 = s if (m and int(m.group(1)) > 0) else re.sub(r"^process/size_limit=.*$", "process/size_limit=%d" % SKY.get(base, CAP_3D), s, flags=re.M)
        if s2 != s:
            changed.append(imp)
            if "--check" not in sys.argv:
                open(imp, "w").write(s2)
    if not tree_only and os.path.isdir(os.path.dirname(CACHE)):
        json.dump(_cache, open(CACHE, "w"))
    print("texture imports changed: %d" % len(changed))
    if "--check" in sys.argv and changed:
        for c in changed[:20]:
            print("  import settings stale:", os.path.relpath(c, GAME))
        sys.exit(1)


if __name__ == "__main__":
    if "--check" not in __import__('sys').argv: import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require(".import settings (texture compression / size limits)")  # b36: real data build only with --write (docs/TESTING.md)
    main()
