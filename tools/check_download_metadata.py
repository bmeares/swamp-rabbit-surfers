#!/usr/bin/env python3
"""Exercise desktop archive metadata and launcher auto-detection without touching Steam or saves."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
import zipfile
from steam_assets import stage, add_to_zip

ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="srs-download-check-") as temporary:
    directory = Path(temporary)
    folder = stage(directory)
    metadata = json.loads((folder / "metadata.json").read_text())
    assert metadata["name"] == "Swamp Rabbit Surfers"
    assert all((folder / name).is_file() for name in metadata["artwork"].values())
    archive = directory / "mac.zip"
    with zipfile.ZipFile(archive, "w") as output:
        output.writestr("Swamp Rabbit Surfers.app/Contents/test", b"native app unchanged")
    add_to_zip(archive)
    add_to_zip(archive)
    with zipfile.ZipFile(archive) as packaged:
        assert packaged.testzip() is None
        assert packaged.read("Swamp Rabbit Surfers.app/Contents/test") == b"native app unchanged"
        assert len(packaged.namelist()) == len(set(packaged.namelist()))
        assert "Steam/metadata.json" in packaged.namelist()
    shutil.copy2(ROOT / "tools/steamdeck/launch.sh", directory / "launch.sh")
    for name in ["swamp_rabbit_surfers.pck", "libterrain.linux.release.x86_64.so"]:
        (directory / name).touch()
    native = directory / "swamp_rabbit_surfers.x86_64"
    native.write_text('#!/bin/sh\nprintf "ARG:%s\\n" "$@"\n')
    native.chmod(0o755)
    for deck in [False, True]:
        environment = dict(os.environ, HOME=str(directory), XDG_DATA_HOME=str(directory / "userdata"), XDG_STATE_HOME=str(directory / "state"), SteamDeck="1" if deck else "0")
        result = subprocess.run(["bash", str(directory / "launch.sh")], env=environment, capture_output=True, text=True, check=True)
        assert ("ARG:--steam-deck" in result.stdout) == deck, result.stdout
        assert ("ARG:1280x800" in result.stdout) == deck, result.stdout
        assert ("ARG:forward_plus" in result.stdout) == deck, result.stdout
print("DOWNLOAD PASS artwork, metadata, repeatable macOS ZIP packaging, desktop and Steam Deck launch defaults")
