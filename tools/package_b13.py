#!/usr/bin/env python3
"""Package the current Deck-tested native export and mobile/macOS builds."""
from pathlib import Path
import hashlib
import shutil
import tarfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/b13-release"
LINUX, ANDROID, MAC, DECK = (OUT / p for p in ("linux", "android", "macos", "steamdeck"))
NATIVE = ["swamp_rabbit_surfers.x86_64", "swamp_rabbit_surfers.pck", "libterrain.linux.release.x86_64.so"]

apk = ANDROID / "swamp_rabbit_surfers_b13.apk"
if (ANDROID / "swamp_rabbit_surfers_release.apk").exists():
    shutil.move(ANDROID / "swamp_rabbit_surfers_release.apk", apk)
    shutil.move(ANDROID / "swamp_rabbit_surfers_release.apk.idsig", ANDROID / "swamp_rabbit_surfers_b13.apk.idsig")
maczip = MAC / "swamp_rabbit_surfers_b13-macos.zip"
if (MAC / "swamp_rabbit_surfers.zip").exists():
    shutil.move(MAC / "swamp_rabbit_surfers.zip", maczip)

linux_tar = LINUX / "swamp_rabbit_surfers_b13-linux-x86_64.tar.gz"
with tarfile.open(linux_tar, "w:gz") as archive:
    for name in NATIVE:
        archive.add(LINUX / name, arcname=name)

stage = DECK / "SwampRabbitSurfers-b13"
stage.mkdir(parents=True, exist_ok=True)
for name in NATIVE:
    shutil.copy2(LINUX / name, stage / name)
for name in ("launch.sh", "launch-safe.sh"):
    shutil.copy2(ROOT / "tools/steamdeck" / name, stage / name)
shutil.copy2(ROOT / "game/icon.png", stage / "icon.png")
(stage / "README.txt").write_text("""Swamp Rabbit Surfers build 13 (Godot 4.7), native Linux x86-64

Add launch.sh to Steam once. Future builds replace the files in ~/Games/SwampRabbitSurfers, the stable path used by the installed Steam shortcut. Native Linux; no Proton required.

Gamepad: left stick move, right stick look; L2 or R2 sprint on foot and while riding; A jump; X use; LB map; R1 postcard camera. Start pauses; A selects; B backs out. D-pad up opens quests, down calls a taxi, left starts Three Parks Loop. L3 click uses the hammock.
Postcard camera: R1 opens it, R2 saves, A hides the player, B exits. Touch and keyboard controls are supported.

Crowds render and simulate within 100 m on desktop, Steam Deck and mobile. House interiors suspend outdoor crowds and wildlife and mute outdoor ambience. Fast travel waits for the immediate landing area while outer scenery continues streaming.

Normal launch uses the saved/default quality and renderer. launch-safe.sh uses Mobile/Low for diagnosis and preserves saves. Logs: ~/.local/state/swamp-rabbit-surfers/deck-*.log.
""")

def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()

(stage / "SHA256SUMS").write_text("".join(
    f"{digest(p)}  {p.name}\n" for p in sorted(stage.iterdir()) if p.is_file() and p.name != "SHA256SUMS"
))
deck_tar = DECK / "swamp_rabbit_surfers_b13-steamdeck-x86_64.tar.gz"
with tarfile.open(deck_tar, "w:gz") as archive:
    archive.add(stage, arcname=stage.name)
files = [apk, ANDROID / "swamp_rabbit_surfers_b13.apk.idsig", maczip, linux_tar, deck_tar]
(OUT / "SHA256SUMS").write_text("".join(f"{digest(p)}  {p.relative_to(OUT)}\n" for p in files))
print("B13 packages written:")
for path in files:
    print(f"{path.relative_to(ROOT)} ({path.stat().st_size:,} bytes)")
