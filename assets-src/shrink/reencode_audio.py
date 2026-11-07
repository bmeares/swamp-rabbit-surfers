#!/usr/bin/env python3
"""Build 4 size pass: re-encode game/assets/v2/audio/**/*.ogg (Godot ships the ogg bytes as they are).
  music (audio/music/): stereo Vorbis, 32 kHz, ABR 48 kbps (was 48 kHz ~112 kbps): about 1/3 of the bytes, and a better SNR
                        against the original than libvorbis -q 0 at 48 kHz (sampled acoustic instruments, nothing above 12 kHz)
  everything else (ambience beds, SFX, voices): mono, quality 1 for files over 200 KB, else 3; sample rate kept.
Length is unchanged (loops stay seamless).  The sources of game/assets/v2 are gitignored: pass --from DIR (a pristine copy
of game/assets/v2/audio) to re-encode from the originals instead of the files in place; tagged files (SRS_SHRINK=2) are skipped.
Usage: python3 assets-src/shrink/reencode_audio.py [--from DIR]      (SRS_GAME=... for another project copy)"""
import glob, os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
game = os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(__file__), "..", "..", "game")
root = os.path.join(game, "assets", "v2", "audio")
orig = sys.argv[sys.argv.index("--from") + 1] if "--from" in sys.argv else None
TAG = "2"


def one(f):
    rel = os.path.relpath(f, root)
    src = os.path.join(orig, rel) if orig else f
    size0 = os.path.getsize(src)
    # b78's common runtime profile supersedes this historical size pass.
    profile = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream_tags=SRS_AUDIO_PROFILE", "-of", "csv=p=0", f], capture_output=True, text=True, check=True).stdout.strip()
    if profile == "b78":
        return size0, os.path.getsize(f)
    have = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format_tags=SRS_SHRINK", "-of", "csv=p=0", f], capture_output=True, text=True).stdout.strip()
    if have == TAG:
        return size0, os.path.getsize(f)
    if "/music/" in f:
        args = ["-ar", "32000", "-c:a", "libvorbis", "-b:a", "48k"]
    else:
        args = ["-ac", "1", "-c:a", "libvorbis", "-q:a", "1" if size0 > 200000 else "3"]
    tmp = tempfile.mktemp(suffix=".ogg", dir=os.path.dirname(f))
    r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-map_metadata", "-1", "-metadata", "SRS_SHRINK=" + TAG] + args + [tmp])
    if r.returncode != 0 or not os.path.exists(tmp):
        raise SystemExit("FAILED " + f)
    n = os.path.getsize(tmp)
    if n < size0:
        os.replace(tmp, f)
        return size0, n
    os.remove(tmp)
    if src != f:
        import shutil; shutil.copy2(src, f)
    return size0, size0


files = sorted(glob.glob(root + "/**/*.ogg", recursive=True))
with ThreadPoolExecutor(16) as ex:
    res = list(ex.map(one, files))
print("audio %.1f MB -> %.1f MB" % (sum(a for a, b in res) / 1e6, sum(b for a, b in res) / 1e6))
