#!/usr/bin/env python3
"""Exercise shortcut/art installation in synthetic Steam profiles; never opens real Steam."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from unittest.mock import patch
import json
import os
import plistlib
import subprocess
import tempfile

import deck_steam as helper
from steam_assets import stage


def snapshot(directory):
    return {str(p.relative_to(directory)): ("link", os.readlink(p)) if p.is_symlink()
            else ("file", p.read_bytes(), p.stat().st_mtime_ns)
            for p in directory.rglob("*") if p.is_file() or p.is_symlink()}


with tempfile.TemporaryDirectory(prefix="srs-steam-check-") as temporary:
    root = Path(temporary)
    game = root / "Game folder with spaces"
    game.mkdir()
    (game / "launch.sh").write_text("#!/bin/sh\n")
    artwork = stage(game)
    steam = root / "Steam test"
    config = steam / "userdata/12345/config"
    config.mkdir(parents=True)
    path = config / "shortcuts.vdf"
    original = {"shortcuts": {
        "0": {"appid": 2744157543, "appname": helper.NAME, "exe": '"/old/launch.sh"',
              "StartDir": "/old", "icon": "/old/icon.png", "LaunchOptions": "--custom-option",
              "tags": {"0": "Favorites"}, "custom_field": 13},
        "7": {"appid": 2983451001, "appname": "Other Game", "exe": '"/other/game"',
              "LaunchOptions": "leave this alone", "tags": {"0": "Other"}},
    }}
    path.write_bytes(helper.dump(original))
    grid = config / "grid"
    grid.mkdir()
    appid = original["shortcuts"]["0"]["appid"]
    (grid / f"{appid}p.jpg").write_bytes(b"old portrait")
    (grid / f"{appid}_hero.webp").write_bytes(b"old hero")
    external = root / "external logo.png"
    external.write_bytes(b"external file must survive")
    (grid / f"{appid}_logo.png").symlink_to(external)
    (grid / "2983451001p.jpg").write_bytes(b"other game's art")
    old_position = {"nVersion": 1, "logoPosition": {"pinnedPosition": "BottomLeft", "nWidthPct": 40, "nHeightPct": 40}, "otherSetting": "preserve me"}
    position_path = grid / f"{appid}.json"
    position_path.write_text(json.dumps(old_position))
    args = ["install", "--game-dir", str(game), "--src", str(artwork), "--steam-dir", str(steam)]
    with patch.object(helper, "steam_running", return_value=False), patch.object(helper.sys, "platform", "linux"), redirect_stdout(StringIO()):
        helper.main(args)
        installed = helper.load(str(config.parent))[1]
        entry = installed["shortcuts"]["0"]
        assert entry["appid"] == appid
        assert entry["exe"] == '"%s"' % (game / "launch.sh")
        assert entry["StartDir"] == str(game)
        for key in ("LaunchOptions", "tags", "custom_field"):
            assert entry[key] == original["shortcuts"]["0"][key]
        assert installed["shortcuts"]["7"] == original["shortcuts"]["7"]
        assert helper.load(str(config.parent))[1] == installed
        backups = list(config.glob("shortcuts.vdf.bak.deck-*"))
        assert len(backups) == 1 and backups[0].read_bytes() == helper.dump(original)
        art_backups = list(grid.glob(".srs-art-bak-*"))
        assert len(art_backups) == 1
        assert (art_backups[0] / f"{appid}p.jpg").read_bytes() == b"old portrait"
        assert (art_backups[0] / f"{appid}_logo.png").is_symlink()
        assert external.read_bytes() == b"external file must survive"
        positioned = json.loads(position_path.read_text())
        assert positioned["logoPosition"]["pinnedPosition"] == "CenterCenter"
        assert positioned["otherSetting"] == "preserve me"
        assert json.loads((art_backups[0] / position_path.name).read_text()) == old_position
        for name, pattern in helper.ART.items():
            assert (grid / pattern.format(a=appid)).read_bytes() == (artwork / name).read_bytes()
        before = snapshot(steam)
        helper.main(args)
        assert snapshot(steam) == before, "repeat install should not rewrite or back up unchanged files"

    for command in (args, ["art", "--src", str(artwork), "--steam-dir", str(steam)],
                    ["ensure", "--exe", str(game / "launch.sh"), "--start-dir", str(game), "--steam-dir", str(steam)]):
        before = snapshot(steam)
        with patch.object(helper, "steam_running", return_value=True):
            try:
                helper.main(command)
            except SystemExit as error:
                assert "Steam is running" in str(error)
            else:
                raise AssertionError("writing with Steam running was accepted")
        assert snapshot(steam) == before

    # A signed-in profile may have no shortcuts file or even no config folder yet.
    fresh = steam / "userdata/67890"
    fresh.mkdir()
    with patch.object(helper, "steam_running", return_value=False), patch.object(helper.sys, "platform", "linux"), redirect_stdout(StringIO()):
        helper.main(args)
    added = helper.load(str(fresh))[1]["shortcuts"]["0"]
    assert added["appid"] == helper.classic_appid(added["exe"], helper.NAME)
    assert all((fresh / "config/grid" / p.format(a=added["appid"])).exists() for p in helper.ART.values())

    # Discover Linux aliases once while retaining a separate Flatpak installation.
    home = root / "fake home"
    native = home / ".local/share/Steam"
    flatpak = home / ".var/app/com.valvesoftware.Steam/.local/share/Steam"
    (native / "userdata/11").mkdir(parents=True)
    (flatpak / "userdata/22").mkdir(parents=True)
    (home / ".steam").mkdir()
    (home / ".steam/steam").symlink_to(native, target_is_directory=True)
    with patch.object(helper, "STEAM", str(native)), patch.object(helper.Path, "home", return_value=home), \
            patch.object(helper.sys, "platform", "linux"), patch.dict(os.environ, {"XDG_DATA_HOME": str(home / ".local/share")}):
        assert helper.users() == sorted([str(native / "userdata/11"), str(flatpak / "userdata/22")])

    # Platform detection targets the real executable inside a Mac app, and native Windows exe.
    binary = game / "Swamp Rabbit Surfers.app/Contents/MacOS/Surfers"
    binary.parent.mkdir(parents=True)
    binary.touch()
    (binary.parent.parent / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": "Surfers"}))
    with patch.object(helper.sys, "platform", "darwin"):
        assert helper.launch_target(game)[0] == str(binary)
    windows = game / "swamp_rabbit_surfers.exe"
    windows.touch()
    with patch.object(helper.sys, "platform", "win32"):
        assert helper.launch_target(game)[0] == str(windows)

    # Exercise the actual staged shell/Python entrypoints and their relative paths.
    fake_bin = root / "test commands"
    fake_bin.mkdir()
    process_check = fake_bin / "pgrep"
    process_check.write_text("#!/bin/sh\nexit 1\n")
    process_check.chmod(0o755)
    before = snapshot(steam)
    environment = dict(os.environ, PATH=str(fake_bin) + os.pathsep + os.environ["PATH"])
    subprocess.run(["bash", str(artwork / "add-to-steam.sh"), "--steam-dir", str(steam)],
                   env=environment, check=True, capture_output=True, text=True)
    assert snapshot(steam) == before

print("STEAM_SHORTCUTS PASS preserved appids/custom fields, unrelated entries/art, backups, idempotent install, running-Steam refusal, new profiles, native/Flatpak roots, Mac/Windows targets")
