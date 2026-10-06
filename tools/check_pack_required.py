"""Check that ignored/generated game data and assets made it into an export.

Usage: python3 tools/check_pack_required.py <game-dir> <pack-or-apk>

Godot stores imported GLBs, textures and audio under .godot/imported rather than
their source names, so those imported paths count as their corresponding source.
The export preset's exclude_filter is the explicit platform exclusion list.
The per-file texture_alias.json maps skipped duplicate textures to packed
canonical textures; each canonical target is verified too.
"""
import configparser
import fnmatch
import json
from pathlib import Path
import re
import subprocess
import sys

from pack_report import apk_entries, pck_entries


# Godot's editor-generated sidecars, not runtime data. All other ignored files
# under game/data and game/assets must be packaged or explicitly excluded.
EDITOR_ONLY_SUFFIXES = (".import", ".uid")


def ignored_files(game: Path) -> list[str]:
    root = game.parent
    if not ((root / ".git" / "HEAD").is_file() or (root / ".git").is_file()):
        root = Path(__file__).resolve().parents[1]  # staged builds retain only their platform scope
    output = subprocess.check_output(
        ["git", "-C", str(root), "ls-files", "-oi", "--exclude-standard", "-z", "--", "game/data", "game/assets"]
    )
    result = []
    for raw in output.decode().split("\0"):
        if not raw:
            continue
        path = raw.removeprefix("game/")
        if path.endswith(EDITOR_ONLY_SUFFIXES):
            continue
        if (game / path).is_file():
            result.append(path)
    return result


def preset_excludes(game: Path, platform: str) -> list[str]:
    config = configparser.ConfigParser(interpolation=None)
    config.read(game / "export_presets.cfg")
    for section in config.sections():
        if not re.fullmatch(r"preset\.\d+", section):
            continue
        if config[section].get("name", "").strip('"') == platform:
            raw = config[section].get("exclude_filter", "").strip('"')
            return [part.removeprefix("res://") for part in raw.split(",") if part]
    raise ValueError(f"export preset not found: {platform}")


def imported_sources(game: Path) -> dict[str, str]:
    mapping = {}
    for sidecar in game.rglob("*.import"):
        source = sidecar.relative_to(game).as_posix().removesuffix(".import")
        for imported in re.findall(r'res://(\.godot/imported/[^\"]+)', sidecar.read_text(errors="ignore")):
            mapping[imported] = source
    return mapping


def main() -> int:
    game = Path(sys.argv[1]).resolve()
    package = Path(sys.argv[2]).resolve()
    platform = sys.argv[3] if len(sys.argv) > 3 else ("Android" if package.suffix == ".apk" else ("Web" if "web" in str(package) else "Linux"))
    entries = apk_entries(str(package)) if package.suffix == ".apk" else pck_entries(str(package))
    mapping = imported_sources(game)
    present = {mapping.get(path, path) for path, _size in entries}
    excludes = preset_excludes(game, platform)
    generated = ignored_files(game)
    alias_file = game / "data/texture_alias.json"
    aliases = {key.removeprefix("res://"): value.removeprefix("res://")
               for key, value in json.loads(alias_file.read_text()).items()} if alias_file.is_file() else {}
    required = []
    aliased = []
    explicitly_excluded = []
    for path in generated:
        if any(fnmatch.fnmatchcase(path, pattern) for pattern in excludes):
            explicitly_excluded.append(path)
        elif path in aliases:
            aliased.append(path)
        else:
            required.append(path)
    missing = [path for path in required if path not in present]
    missing += [f"{path} -> {aliases[path]}" for path in aliased if aliases[path] not in present]
    if missing:
        print(f"PACK_REQUIRED FAIL {package}: {len(missing)} of {len(required)} generated files absent")
        for path in missing[:30]:
            print(f"  {path}")
        if len(missing) > 30:
            print(f"  ... and {len(missing) - 30} more")
        return 1
    print(f"PACK_REQUIRED PASS {package}: {len(required)} generated files present; "
          f"{len(aliased)} explicit texture aliases resolve to packed targets; "
          f"{len(explicitly_excluded)} preset exclusions")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
