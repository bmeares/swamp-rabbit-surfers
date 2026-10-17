#!/usr/bin/env python3
"""Package native Linux/Deck, Android, and macOS artifacts from a release export."""
from pathlib import Path
import hashlib
import shutil
import sys
import tarfile

from steam_assets import stage as stage_steam, add_to_zip as zip_steam
ROOT = Path(__file__).resolve().parents[1]
BUILD = sys.argv[1] if len(sys.argv) > 1 else "b14"
OUT = ROOT / "build" / f"{BUILD}-release"
LINUX, ANDROID, MAC, DECK = (OUT / p for p in ("linux", "android", "macos", "steamdeck"))
NATIVE = ["swamp_rabbit_surfers.x86_64", "swamp_rabbit_surfers.pck", "libterrain.linux.release.x86_64.so"]

apk_src = ANDROID / "swamp_rabbit_surfers_release.apk"
apk = ANDROID / f"swamp_rabbit_surfers_{BUILD}.apk"
if apk_src.exists():
    shutil.move(apk_src, apk)
    shutil.move(ANDROID / "swamp_rabbit_surfers_release.apk.idsig", ANDROID / f"swamp_rabbit_surfers_{BUILD}.apk.idsig")
mac_src = MAC / "swamp_rabbit_surfers.zip"
maczip = MAC / f"swamp_rabbit_surfers_{BUILD}-macos.zip"
if mac_src.exists():
    shutil.move(mac_src, maczip)

for launcher in ("launch.sh", "launch-safe.sh"):
    shutil.copy2(ROOT / "tools/steamdeck" / launcher, LINUX / launcher)
stage_steam(LINUX)
zip_steam(maczip)
linux_tar = LINUX / f"swamp_rabbit_surfers_{BUILD}-linux-x86_64.tar.gz"
with tarfile.open(linux_tar, "w:gz") as archive:
    for name in NATIVE + ["launch.sh", "launch-safe.sh", "Steam"]:
        archive.add(LINUX / name, arcname=name)

stage = DECK / f"SwampRabbitSurfers-{BUILD}"
stage.mkdir(parents=True, exist_ok=True)
for name in NATIVE:
    shutil.copy2(LINUX / name, stage / name)
for name in ("launch.sh", "launch-safe.sh"):
    shutil.copy2(ROOT / "tools/steamdeck" / name, stage / name)
shutil.copy2(ROOT / "game/icon.png", stage / "icon.png")
stage_steam(stage)
(stage / "README.txt").write_text(f"""Swamp Rabbit Surfers {BUILD} (Godot 4.7), native Linux x86-64

Add launch.sh to Steam once. Future builds replace the files in ~/Games/SwampRabbitSurfers, the stable path used by the installed Steam shortcut. Native Linux; no Proton required.

Gamepad: left stick move, right stick look; L2 or R2 sprint on foot and while riding; A jump; X use; LB map; R1 postcard camera. Start pauses; A selects; B backs out. D-pad up opens quests, down calls a taxi. L3 click uses the hammock.
Postcard camera: R1 opens it, R2 saves, A hides the player, B exits.

Crowds render and simulate within 100 m; Deck and mobile use half crowd budgets. Basic/Low on Deck use mobile foliage tiers and shorter fade ranges. House interiors suspend outdoor crowds and wildlife and mute outdoor ambience. Fast travel waits for the immediate landing area while outer scenery continues streaming.

Normal launch uses the saved/default quality and renderer. launch-safe.sh uses Mobile/Low for diagnosis and preserves saves. Logs: ~/.local/state/swamp-rabbit-surfers/deck-*.log.
""")

def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()

(stage / "SHA256SUMS").write_text("".join(
    f"{digest(p)}  {p.name}\n" for p in sorted(stage.iterdir()) if p.is_file() and p.name != "SHA256SUMS"
))
deck_tar = DECK / f"swamp_rabbit_surfers_{BUILD}-steamdeck-x86_64.tar.gz"
with tarfile.open(deck_tar, "w:gz") as archive:
    archive.add(stage, arcname=stage.name)
files = [apk, ANDROID / f"swamp_rabbit_surfers_{BUILD}.apk.idsig", maczip, linux_tar, deck_tar]
(OUT / "SHA256SUMS").write_text("".join(f"{digest(p)}  {p.relative_to(OUT)}\n" for p in files))
print(f"{BUILD.upper()} packages written:")
for path in files:
    print(f"{path.relative_to(ROOT)} ({path.stat().st_size:,} bytes)")
