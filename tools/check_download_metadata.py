#!/usr/bin/env python3
"""Exercise desktop archive metadata and launcher auto-detection without touching Steam or saves."""
from pathlib import Path
import json
import hashlib
import os
import shutil
import subprocess
import tempfile
import zipfile
from steam_assets import ART_SOURCE, stage, add_to_zip

ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="srs-download-check-") as temporary:
    directory = Path(temporary)
    folder = stage(directory)
    assert (folder / "icon.png").read_bytes() == (ROOT / "game/icon.png").read_bytes()
    metadata = json.loads((folder / "metadata.json").read_text())
    assert metadata["name"] == "Swamp Rabbit Surfers"
    assert all((folder / name).is_file() for name in metadata["artwork"].values())
    provenance = json.loads((folder / "artwork-source.json").read_text())
    shipped = set(metadata["artwork"].values()) | {metadata["logo_position"]}
    assert shipped == {name for name in provenance["sha256"] if not name.startswith("raw/")}
    for name, digest in provenance["sha256"].items():
        source = folder if name in shipped else ART_SOURCE
        assert hashlib.sha256((source / name).read_bytes()).hexdigest() == digest
    (folder / "cover.png").write_bytes(b"retired AI artwork")
    stage(directory)
    assert not (folder / "cover.png").exists()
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
    windows = directory / "windows.zip"
    with zipfile.ZipFile(windows, "w") as output:
        output.writestr("SwampRabbitSurfers/game.exe", b"native game unchanged")
        output.writestr("SwampRabbitSurfers/Steam/cover.png", b"retired AI artwork")
    add_to_zip(windows, prefix="SwampRabbitSurfers/")
    add_to_zip(windows, prefix="SwampRabbitSurfers/")
    with zipfile.ZipFile(windows) as packaged:
        assert packaged.testzip() is None
        assert packaged.read("SwampRabbitSurfers/game.exe") == b"native game unchanged"
        assert "SwampRabbitSurfers/Steam/cover.png" not in packaged.namelist()
        assert "SwampRabbitSurfers/Steam/logo.png" in packaged.namelist()
        assert len(packaged.namelist()) == len(set(packaged.namelist()))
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
print("DOWNLOAD PASS render provenance, retired AI art removal, repeatable macOS/Windows ZIP packaging, desktop and Steam Deck launch defaults")
