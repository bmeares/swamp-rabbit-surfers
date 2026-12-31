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
ART_SOURCE = ROOT / "assets-src/steam/sunday"
DECK = ROOT / "tools/steamdeck"
INSTALLER = "Install Swamp Rabbit Surfers.desktop"


def stage(destination: Path, *, linux_version=None) -> Path:
    manifest = json.loads((ART_SOURCE / "manifest.json").read_text())
    for source in [*ART.values(), "logo-position.json"]:
        actual = hashlib.sha256((ART_SOURCE / source).read_bytes()).hexdigest()
        if actual != manifest["sha256"][source]:
            raise ValueError(f"In-game Steam artwork checksum mismatch: {source}")
    folder = destination / "Steam"
    folder.mkdir(parents=True, exist_ok=True)
    # Retire the old AI cover when updating an already staged download.
    (folder / "cover.png").unlink(missing_ok=True)
    for name, source in ART.items():
        shutil.copy2(ART_SOURCE / source, folder / name)
    shutil.copy2(ART_SOURCE / "logo-position.json", folder / "logo-position.json")
    shutil.copy2(ART_SOURCE / "manifest.json", folder / "artwork-source.json")
    helper = (ROOT / "tools/deck_steam.py").read_text()
    (folder / "add_to_steam.py").write_text(helper)
    shell_helper = (
        '#!/usr/bin/env bash\nset -euo pipefail\n'
        'art_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"\n'
        'exec python3 -I "$art_dir/add_to_steam.py" install "$@"\n'
    )
    for name in ("add-to-steam.sh", "add-to-steam.command"):
        (folder / name).write_text(shell_helper)
        (folder / name).chmod(0o755)
    if (destination / "launch.sh").is_file():
        # Both the full export and the thin launcher stage this folder.
        for source, target in [(DECK / INSTALLER, destination / INSTALLER),
                               (DECK / "install.sh", folder / "install.sh")]:
            shutil.copyfile(source, target)
            target.chmod(0o755)
        if linux_version:
            readme = (DECK / "README.txt").read_text(encoding="utf-8").format(version=linux_version)
            (destination / "README.txt").write_text(readme, encoding="utf-8")
    (folder / "add-to-steam.bat").write_text(
        '@echo off\r\npy -3 -I "%~dp0add_to_steam.py" install %*\r\n'
        'if errorlevel 1 pause\r\n'
    )
    metadata = {
        "name": "Swamp Rabbit Surfers",
        "description": "Explore Greenville, South Carolina on foot, on wheels, and along the Swamp Rabbit Trail.",
        "type": "Non-Steam game",
        "launch": {"linux": "launch.sh", "windows": "swamp_rabbit_surfers.exe", "macos": "Swamp Rabbit Surfers.app"},
        "start_directory": "Game folder",
        "artwork": {"portrait": "portrait.png", "hero": "hero.png", "cover": "wide.png", "logo": "logo.png", "icon": "icon.png"},
        "logo_position": "logo-position.json",
        "controller": "Gamepad with Joystick Trackpad; native controller support",
        "website": "https://swamprabbitsurfers.com/",
    }
    (folder / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    (folder / "README.txt").write_text(
        f"On Linux or Steam Deck, open {INSTALLER} in the game folder if available. "
        "See the README there for Desktop Mode instructions.\n\n"
        "Other ways to add the shortcut and artwork:\n"
        "1. Sign in to Steam once, then exit Steam completely. On Steam Deck, use Desktop Mode.\n"
        "2. Linux/Steam Deck: run bash Steam/add-to-steam.sh from the game folder. "
        "macOS: open Steam/add-to-steam.command. Windows: open Steam/add-to-steam.bat. Python 3 is required.\n"
        "3. Reopen Steam. The game shortcut, icon, portrait, wide cover, background and logo are installed together.\n"
        "The helper finds native and Flatpak Steam installs, preserves existing shortcut IDs and custom launch options, "
        "and backs up changed Steam files. It refuses to write while Steam runs. "
        "For a custom Steam location, pass --steam-dir /path/to/Steam.\n\n"
        "Artwork-only download: put this Steam folder beside your installed game launcher before running the helper. "
        "To update only the artwork of an existing shortcut, run python3 Steam/add_to_steam.py art --src Steam.\n\n"
        "Manual alternative: Add a Non-Steam Game in Steam, browse to launch.sh (Linux), swamp_rabbit_surfers.exe (Windows), "
        "or the game .app (macOS). Set the name to Swamp Rabbit Surfers and the start directory to the game folder.\n"
        "Linux uses the native executable; leave compatibility/Proton disabled. Steam Deck is detected automatically.\n"
        "In Steam Desktop Mode, right-click the library artwork and choose Set Custom Artwork. "
        "Use portrait.png for the library grid, hero.png for the background, wide.png for the wide cover, "
        "logo.png for the logo, and icon.png for the shortcut icon. For the banner, choose Adjust Logo Position and center the logo. "
        "artwork-source.json records the artwork provenance and checksums. "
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
