#!/usr/bin/env python3
"""Build 4 size pass: stage a copy of game/ whose assets are sized for phones, ready for `godot --export-release Android`.
Godot has one import size_limit per texture, so the repo (desktop) keeps 512-1024 px and the Android package is exported
from this staged copy with lower caps (a phone already drew landmarks / props from a 512-1024 px mip: world_builder _mob):

  landmark albedo 512 (heroes 1024) | landmark normal / orm 128, emissive 256 | building kit albedo 512, emissive 256, orm 128,
  normal 256 | props / vehicles albedo 512, normal 256 | roads albedo 512, normal / orm 256 | foliage kit albedo 512, normal /
  orm 128 | tree impostor atlases that are drawn 512 | business signs 1024 (emissive 512) | stars 1024, moon maps 512
  canopy step 10, loading art lossy, house-kit mesh flags + compaction
  music: fragments 1-3 only, re-encoded mono (32 kHz, Vorbis quality 0)

Usage: python3 assets-src/shrink/android_variant.py [--stage DIR] [--src PROJECT] [--no-copy]
Then (exclusive lock): godot --headless --path DIR --import ; godot --headless --path DIR --export-release Android out.apk
(assets-src/shrink/export_android_small.sh does all three).  The stage lives on /tmp (tmpfs) by default, about 6 GB."""
import glob, os, re, shutil, struct, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.normpath(os.path.join(HERE, "..", "..", "game"))
STAGE = "/tmp/srs-android-stage"
if "--stage" in sys.argv:
    STAGE = sys.argv[sys.argv.index("--stage") + 1]
if "--src" in sys.argv:
    SRC = sys.argv[sys.argv.index("--src") + 1]
HEROES = {"falls_park", "liberty_bridge", "peace_center", "unity_park_bridge"}
CARDS_OK = True


def cap(png, w, h):
    name = os.path.basename(png)[:-4]
    d = png
    if "/landmarks/" in d:
        if name.endswith("_albedo"):
            return 1024 if name[:-7] in HEROES else 512
        if name.endswith("_emissive"):
            return 256
        if name.endswith(("_normal", "_orm")):
            return 128
        return 512
    if "/buildings/" in d:
        return {"_albedo": 512, "_emissive": 256, "_orm": 128, "_normal": 256}.get(next((s for s in ("_albedo", "_emissive", "_orm", "_normal") if name.endswith(s)), ""), 512)
    if "/props/" in d or "/vehicles/" in d:
        if name.endswith(("_normal",)):
            return 256
        if name.endswith(("_orm",)):
            return 128
        if name.endswith("_emissive"):
            return 256
        return 512
    if "/roads/" in d:
        return 512 if name.endswith("_albedo") else 256
    if "/foliage/" in d:
        if name.endswith("_impostor") or name.endswith("_impostor_normal"):
            return 512
        return 512 if name.endswith("_albedo") else 128
    if "/business_signs/" in d:
        return 512 if name.endswith("_emissive") else 1024
    if "/sky/" in d:
        return 1024 if name == "stars" else 512
    return None


def main():
    if "--no-copy" not in sys.argv:
        if os.path.exists(STAGE):
            shutil.rmtree(STAGE)
        subprocess.check_call(["cp", "-a", SRC, STAGE])
    n = 0
    for imp in glob.glob(STAGE + "/assets/**/*.png.import", recursive=True):
        if any(s in imp for s in ("/external/", "/pipeline/")):
            continue
        t = open(imp).read()
        if 'importer="texture"' not in t:
            continue
        png = imp[:-7]
        if not os.path.exists(png):
            continue
        with open(png, "rb") as f:
            w, h = struct.unpack(">II", f.read(24)[16:24])
        want = cap(png, w, h)
        if want is None:
            continue
        m = re.search(r"process/size_limit=(\d+)", t)
        cur = int(m.group(1)) if m else 0
        eff = min(cur, max(w, h)) if cur else max(w, h)
        if want >= eff:
            continue
        open(imp, "w").write(re.sub(r"process/size_limit=\d+", "process/size_limit=%d" % want, t))
        n += 1
    print("android texture caps applied:", n)
    # data: canopy in steps of 10 (NOT the heightmap: rounding its low bits changed the built city, see the report); loading art / menu vista as lossy WebP
    subprocess.check_call([sys.executable, os.path.join(HERE, "quantize_canopy.py"), "--step", "10"], env=dict(os.environ, SRS_GAME=STAGE))
    for imp in glob.glob(STAGE + "/ui/loading/*.png.import") + glob.glob(STAGE + "/assets/v2/vista/*.png.import"):
        s = open(imp).read()
        s2 = re.sub(r"^compress/mode=0$", "compress/mode=1", s, flags=re.M)
        s2 = re.sub(r"^compress/lossy_quality=.*$", "compress/lossy_quality=0.8", s2, flags=re.M)
        if s2 != s:
            open(imp, "w").write(s2)
    # the house kits (their owners are rebuilding them in the repo): mesh import flags + vertex compaction, staged copy only
    env = dict(os.environ, SRS_GAME=STAGE)
    subprocess.check_call([sys.executable, os.path.join(HERE, "set_mesh_import.py"), "--all"], env=env)
    houses = glob.glob(STAGE + "/assets/v2/buildings/house_*.glb")
    subprocess.check_call([sys.executable, os.path.join(HERE, "compact_glb.py")] + houses, stdout=subprocess.DEVNULL)
    # music: mono for what the preset keeps
    files = glob.glob(STAGE + "/assets/v2/audio/music/*.ogg")
    keep = [f for f in files if not re.search(r"_(4|5|6|7|8|9|10|11|12)(_|\.)", os.path.basename(f))]
    print("music files kept by the preset:", len(keep), "of", len(files))
    procs = []
    for f in keep:
        tmp = f + ".m.ogg"
        procs.append((f, tmp, subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-i", f, "-ac", "1", "-ar", "32000", "-c:a", "libvorbis", "-q:a", "0", "-map_metadata", "-1", tmp])))
        if len(procs) >= 24:
            for a, b, p in procs:
                if p.wait() != 0 or not os.path.isfile(b) or os.path.getsize(b) == 0:
                    raise RuntimeError("Music encode failed: " + a)
                os.replace(b, a)
            procs = []
    for a, b, p in procs:
        if p.wait() != 0 or not os.path.isfile(b) or os.path.getsize(b) == 0:
            raise RuntimeError("Music encode failed: " + a)
        os.replace(b, a)
    # SFX / ambience one notch down (mono quality 0), the project icon (1.0 MB raw in the pack) at 512 px
    for f in glob.glob(STAGE + "/assets/v2/audio/*.ogg"):
        if os.path.getsize(f) > 60000:
            tmp = f + ".q.ogg"
            subprocess.check_call(["ffmpeg", "-v", "error", "-y", "-i", f, "-ac", "1", "-c:a", "libvorbis", "-q:a", "0", "-map_metadata", "-1", tmp])
            if os.path.getsize(tmp) < os.path.getsize(f):
                os.replace(tmp, f)
            else:
                os.remove(tmp)
    try:
        from PIL import Image
        icon = STAGE + "/icon.png"
        im = Image.open(icon)
        if im.size[0] > 512:
            im.resize((512, 512), Image.LANCZOS).save(icon, optimize=True)
    except Exception as e:
        print("icon not resized:", e)
    print("stage ready:", STAGE)


main()
