#!/usr/bin/env python3
"""Exercise shortcut/art installation in synthetic Steam profiles; never opens real Steam."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from unittest.mock import patch
import json
import os
import plistlib
import shutil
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
    game = root / "Alan's Games & Rides [2] $game"
    game.mkdir()
    (game / "launch.sh").write_text("#!/bin/sh\n")
    artwork = stage(game)
    steam = root / "Steam test [one]"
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

    # Drive the packaged GUI with isolated commands and a separate home. No display or Steam required.
    for file in ("swamp_rabbit_surfers.pck", "libterrain.linux.release.x86_64.so", "swamp_rabbit_surfers.x86_64"):
        (game / file).write_bytes(b"fixture")
    for file in ("launch.sh", "swamp_rabbit_surfers.x86_64"):
        (game / file).chmod(0o755)
    for command in ("bash", "dirname"):
        (fake_bin / command).symlink_to(shutil.which(command))
    home = root / "Desktop Mode"
    home.mkdir()
    data = home / ".local/share"
    user = data / "Steam/userdata/12345"
    process_check.write_text('#!/bin/bash\nexit 2\n')
    dialog = fake_bin / "kdialog"
    dialog.write_text('''#!/bin/bash
echo "$*"
case "$*" in
    *"$CANCEL"*) exit 1 ;;
    *"Try Again"*) /bin/rm -f "$HOME/running" ;;
esac
''')
    dialog.chmod(0o755)

    def install(cancel="never cancel", status=0):
        result = subprocess.run(["/bin/bash", str(artwork / "install.sh")], cwd=root, timeout=10,
                                env=dict(HOME=str(home), PATH=str(fake_bin), XDG_DATA_HOME=str(data), CANCEL=cancel),
                                capture_output=True, text=True)
        assert result.returncode == status, result
        return result.stdout

    assert "Python 3" in install(status=1)
    (fake_bin / "python3").symlink_to(helper.sys.executable)
    assert "sign in once" in install("Try Again")
    config = user / "config"
    config.mkdir(parents=True)
    unrelated = {"appid": 777, "appname": "Other", "exe": '"/Games/SwampRabbitSurfersTools/play.sh"'}
    manual = {"AppID": 888, "AppName": "launch.sh", "Exe": f'"{game}/launch.sh"', "tags": {"0": "Favorites"}}
    shortcuts = {"shortcuts": {"0": unrelated, "1": manual}}
    assert helper.find(shortcuts, "Swamp Rabbit Surfers (test)", str(game / "launch.sh")) == (None, None)
    (config / "shortcuts.vdf").write_bytes(helper.dump(shortcuts))
    before = snapshot(user)
    assert str(game) in install("Add to Steam") and snapshot(user) == before
    assert "verify that Steam has closed" in install("Try Again", status=1) and snapshot(user) == before
    process_check.write_text('#!/bin/bash\ntest -e "$HOME/running"\n')
    (home / "running").touch()
    assert "still running" in install("Try Again") and snapshot(user) == before
    result = install()
    assert "Try Again" in result and "Library → Non-Steam" in result
    entries = helper.load(str(user))[1]["shortcuts"]
    assert len(entries) == 2 and entries["0"] == unrelated
    assert entries["1"]["AppID"] == 888 and entries["1"]["tags"] == manual["tags"]
    assert entries["1"]["AppName"] == helper.NAME and "appname" not in entries["1"]
    assert entries["1"]["icon"] == str(artwork / "icon.png")
    assert all((config / "grid" / pattern.format(a=888)).exists() for pattern in helper.ART.values())
    before = snapshot(user)
    dialog.rename(fake_bin / "zenity")
    assert "--info" in install() and snapshot(user) == before
    (artwork / "hero.png").unlink()
    assert "hero.png" in install(status=1) and snapshot(user) == before

print("STEAM_SHORTCUTS PASS preserved appids/custom fields, unrelated entries/art, backups, idempotent install, running-Steam refusal, new profiles, native/Flatpak roots, Mac/Windows targets")
