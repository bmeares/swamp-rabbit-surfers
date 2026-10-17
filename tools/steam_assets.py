#!/usr/bin/env python3
"""Stage the existing Steam library artwork and portable shortcut metadata in desktop downloads."""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ART = {
    name: name for name in ("portrait.png", "wide.png", "hero.png", "logo.png", "icon.png")
}
ART_SOURCE = ROOT / "assets-src/steam/ingame"


def stage(destination: Path) -> Path:
    manifest = json.loads((ART_SOURCE / "manifest.json").read_text())
    for source in ART.values():
        actual = hashlib.sha256((ART_SOURCE / source).read_bytes()).hexdigest()
        if actual != manifest["sha256"][source]:
            raise ValueError(f"In-game Steam artwork checksum mismatch: {source}")
    folder = destination / "Steam"
    folder.mkdir(parents=True, exist_ok=True)
    # Retire the old AI cover when updating an already staged download.
    (folder / "cover.png").unlink(missing_ok=True)
    for name, source in ART.items():
        shutil.copy2(ART_SOURCE / source, folder / name)
    shutil.copy2(ART_SOURCE / "manifest.json", folder / "artwork-source.json")
    helper = (ROOT / "tools/deck_steam.py").read_text()
    (folder / "add_to_steam.py").write_text(helper)
    (folder / "add-to-steam.sh").write_text(
        '#!/usr/bin/env bash\nset -euo pipefail\n'
        'art_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"\n'
        'game_dir="$(dirname -- "$art_dir")"\n'
        'python3 -I "$art_dir/add_to_steam.py" ensure --exe "$game_dir/launch.sh" --start-dir "$game_dir" --icon "$art_dir/icon.png"\n'
        'python3 -I "$art_dir/add_to_steam.py" art --src "$art_dir"\n'
    )
    (folder / "add-to-steam.sh").chmod(0o755)
    metadata = {
        "name": "Swamp Rabbit Surfers",
        "description": "Explore Greenville, South Carolina on foot, on wheels, and along the Swamp Rabbit Trail.",
        "type": "Non-Steam game",
        "launch": {"linux": "launch.sh", "windows": "swamp_rabbit_surfers.exe", "macos": "Swamp Rabbit Surfers.app"},
        "start_directory": "Game folder",
        "artwork": {"portrait": "portrait.png", "hero": "hero.png", "cover": "wide.png", "logo": "logo.png", "icon": "icon.png"},
        "controller": "Gamepad with Joystick Trackpad; native controller support",
        "website": "https://bmeares.com/greenville/",
    }
    (folder / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    (folder / "README.txt").write_text(
        "Linux/Steam Deck: exit Steam, then run bash Steam/add-to-steam.sh to install the shortcut, icon and available artwork. Restart Steam afterward. Python 3 is required.\n"
        "Add a Non-Steam Game in Steam, browse to launch.sh (Linux), swamp_rabbit_surfers.exe (Windows), "
        "or the game .app (macOS). Set the name to Swamp Rabbit Surfers and the start directory to the game folder.\n"
        "Linux uses the native executable; leave compatibility/Proton disabled. Steam Deck is detected automatically.\n"
        "In Steam Desktop Mode, right-click the library artwork and choose Set Custom Artwork. "
        "Use portrait.png for the library grid, hero.png for the background, wide.png for the wide cover, "
        "logo.png for the logo, and icon.png for the shortcut icon. "
        "Library artwork uses in-game Falls Park captures; the shortcut icon matches the game icon. artwork-source.json records their provenance and checksums. "
        "metadata.json contains the title and launch metadata. "
        "Steam assigns a local shortcut ID, so artwork is included by name rather than a preassigned app ID.\n"
    )
    return folder


def add_to_zip(archive: Path, prefix: str = "") -> None:
    # Rewrite instead of append so rerunning packaging never leaves duplicate artwork entries.
    with tempfile.TemporaryDirectory(prefix="srs-steam-") as directory:
        folder = stage(Path(directory))
        temporary = archive.with_suffix(archive.suffix + ".tmp")
        try:
            with zipfile.ZipFile(archive) as source, zipfile.ZipFile(temporary, "w", zipfile.ZIP_DEFLATED) as target:
                for entry in source.infolist():
                    if not entry.filename.startswith(prefix + "Steam/"):
                        target.writestr(entry, source.read(entry.filename))
                for path in sorted(folder.iterdir()):
                    target.write(path, prefix + "Steam/" + path.name)
            temporary.replace(archive)
        finally:
            temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--zip", action="store_true")
    args = parser.parse_args()
    if args.zip:
        add_to_zip(args.destination)
    else:
        stage(args.destination)
