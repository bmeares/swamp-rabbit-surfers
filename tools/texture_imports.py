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
Run: python3 tools/texture_imports.py [--check]   (--check: exit 1 if any would change)"""
import glob, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(HERE, "..", "game")
DIRS = ["buildings", "foliage", "landmarks", "props", "roads", "vehicles", "npc", "rider", "wildlife"]  # not sky / vista / pipeline
CAP = {"landmarks": 2048}  # hero landmarks; every other dir in DIRS: CAP_3D
CAP_3D = 1024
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
    if os.path.exists(CACHE):
        _cache.update(json.load(open(CACHE)))
    changed = []
    for d in DIRS:
        for imp in sorted(glob.glob(os.path.join(GAME, "assets", "v2", d, "*.png.import"))):
            s = open(imp).read()
            png = imp[:-len(".import")]
            want = {"compress/mode": "2", "mipmaps/generate": "true"}
            base = os.path.basename(png)[:-4]
            if base.endswith("_normal") and not base.endswith("impostor_normal"):  # impostor normals are tree-local XYZ
                want["compress/normal_map"] = "1"
            if os.path.exists(png):
                want["process/size_limit"] = str(cap(png, CAP.get(d, CAP_3D)))
            s2 = s
            for k, v in want.items():
                s2 = re.sub(r"^%s=.*$" % re.escape(k), "%s=%s" % (k, v), s2, flags=re.M)
            if s2 != s:
                changed.append(imp)
                if "--check" not in sys.argv:
                    open(imp, "w").write(s2)
    for imp in sorted(glob.glob(os.path.join(GAME, "assets", "v2", "sky", "*.png.import"))):
        s = open(imp).read()
        base = os.path.basename(imp)[:-len(".png.import")]
        s2 = re.sub(r"^process/size_limit=.*$", "process/size_limit=%d" % SKY.get(base, CAP_3D), s, flags=re.M)
        if s2 != s:
            changed.append(imp)
            if "--check" not in sys.argv:
                open(imp, "w").write(s2)
    if os.path.isdir(os.path.dirname(CACHE)):
        json.dump(_cache, open(CACHE, "w"))
    print("texture imports changed: %d" % len(changed))
    if "--check" in sys.argv and changed:
        for c in changed[:20]:
            print("  import settings stale:", os.path.relpath(c, GAME))
        sys.exit(1)


if __name__ == "__main__":
    main()
