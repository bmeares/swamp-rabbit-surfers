#!/usr/bin/env python3
"""Remove one unavailable native type annotation from the generated Web stage.

Web omits Terrain3D. Godot still parses the unused _terrain3d branch, so its
typed texture array must become an ordinary array in that platform variant.
Native source remains unchanged; atomic replacement breaks staged hard links.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile

ROOT = Path(__file__).resolve().parents[1]
RELATIVE = Path("world/terrain.gd")
FORMAT = "srs-web-native-types-v1"
NATIVE_LINE = "\tvar texture_assets: Array[Terrain3DTextureAsset] = []\n"
WEB_LINE = "\tvar texture_assets = []\n"
FUNCTION = "func _terrain3d():\n"
GUARD = 'var use_terrain3d := ClassDB.class_exists("Terrain3D") and not "--no-terrain3d" in OS.get_cmdline_user_args()\n'
FOLLOWING = '\tfor i in MATS.size():\n\t\tvar ta = ClassDB.instantiate("Terrain3DTextureAsset")\n'


def patched_source(source: str) -> str:
    """Accept the known guarded branch and change exactly one declaration."""
    if WEB_LINE in source:
        raise ValueError("native source already contains the Web-only type patch")
    anchor = NATIVE_LINE + FOLLOWING
    if source.count(anchor) != 1 or source.count(NATIVE_LINE) != 1 or source.count(FUNCTION) != 1 or source.count(GUARD) != 1:
        raise ValueError("terrain changed; review the Web native-type patch anchors")
    start = source.index(FUNCTION) + len(FUNCTION)
    end = source.find("\nfunc ", start)
    if anchor not in source[start:end if end >= 0 else len(source)]:
        raise ValueError("terrain changed; native-type patch anchors left _terrain3d")
    return source.replace(NATIVE_LINE, WEB_LINE, 1)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _atomic_write(path: Path, data: bytes) -> None:
    # Same replacement pattern as patch_web_race_terrain.py: never truncate a
    # staged hard link, including an existing provenance file.
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as out:
            out.write(data)
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def apply_patch(source: Path, stage: Path, manifest: Path, *, check: bool = False) -> dict:
    target = stage / RELATIVE
    if target.resolve() == source.resolve():
        raise ValueError("Web stage must not resolve to the native source file")
    if any(path.is_symlink() for path in (stage, target.parent, target)):
        raise ValueError("Web stage terrain path must not contain symlinks")
    if manifest.resolve() in (source.resolve(), target.resolve()):
        raise ValueError("Web provenance must not resolve to a source or stage file")
    original = source.read_bytes()
    expected = patched_source(original.decode("utf-8")).encode("utf-8")
    current = target.read_bytes()
    if current not in (original, expected):
        raise ValueError("unexpected staged terrain; refresh the stage before applying its Web variant")
    record = {
        "format": FORMAT,
        "file": RELATIVE.as_posix(),
        "source_sha256": sha256(original),
        "web_sha256": sha256(expected),
        "reason": "Web omits Terrain3D; parse its unused guarded branch without the native texture-asset array type.",
        "replacement": {"native": NATIVE_LINE.rstrip("\n"), "web": WEB_LINE.rstrip("\n")},
    }
    if check:
        if current != expected:
            raise ValueError("staged terrain is missing its generated Web native-type patch")
        if json.loads(manifest.read_text()) != record:
            raise ValueError("Web native-type provenance does not match source and stage")
    else:
        if current != expected:
            _atomic_write(target, expected)
        serialized = (json.dumps(record, indent=2, sort_keys=True) + "\n").encode()
        if not manifest.is_file() or manifest.is_symlink() or manifest.read_bytes() != serialized:
            _atomic_write(manifest, serialized)
    if source.read_bytes() != original:
        raise ValueError("native terrain changed during Web staging")
    return record


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, required=True)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--check", action="store_true", help="verify exact variant and provenance without writing")
    args = parser.parse_args()
    manifest = args.manifest or args.stage.parent / "web-native-types-patch.json"
    try:
        record = apply_patch(ROOT / "game" / RELATIVE, args.stage, manifest, check=args.check)
    except (OSError, ValueError, UnicodeError) as exc:
        parser.exit(1, f"Web native-type patch: {exc}\n")
    print(f"Web native-type patch: {record['web_sha256']} ({manifest})")


if __name__ == "__main__":
    main()
