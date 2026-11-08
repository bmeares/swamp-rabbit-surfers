#!/usr/bin/env python3
"""Generate the Web-only race-lease terrain exclusion, without editing native code.

Web ground is ordinary streamed MeshInstance3D geometry. Native Terrain3D is
not, so only the Web variant must exclude World.terrain from scenery clipping.
Stage files may be hard links: every write below replaces the directory entry.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile

ROOT = Path(__file__).resolve().parents[1]
RELATIVE = Path("party/race_track_lease.gd")
FORMAT = "srs-web-race-terrain-exclusion-v1"
MARKER = "# Web-only: streamed terrain meshes are physical ground, not scenery."


def _replace_once(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError("race lease changed; review the Web terrain patch anchors")
    return text.replace(old, new, 1)


def patched_source(source: str) -> str:
    """Return the single expected platform variant of the current native source."""
    if MARKER in source:
        raise ValueError("native source already contains the Web-only patch")
    text = _replace_once(
        source,
        "func _ground_shoulder(node: Node) -> bool:\n",
        MARKER + "\n"
        "func _web_ground(node: Node) -> bool:\n"
        '\tvar terrain: Node=world.get("terrain") if is_instance_valid(world) else null\n'
        "\treturn is_instance_valid(terrain) and (node==terrain or terrain.is_ancestor_of(node))\n\n"
        "func _ground_shoulder(node: Node) -> bool:\n",
    )
    text = _replace_once(
        text,
        "\tif not (node is MeshInstance3D or node is MultiMeshInstance3D):return 0\n",
        "\tif not (node is MeshInstance3D or node is MultiMeshInstance3D):return 0\n"
        "\tif _web_ground(node):\n"
        "\t\t# Rebase an inherited older lease before protecting its original ground.\n"
        "\t\tif node.has_meta(VISUAL_KEY) and not _owned(node,VISUAL_KEY):consider(node)\n"
        "\t\treturn 0\n",
    )
    return _replace_once(
        text,
        "\tif _ground_shoulder(node):return\n",
        "\tif _web_ground(node):return\n\tif _ground_shoulder(node):return\n",
    )


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _atomic_write(path: Path, data: bytes) -> None:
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
    original = source.read_bytes()
    expected = patched_source(original.decode("utf-8")).encode("utf-8")
    current = target.read_bytes()
    if current not in (original, expected):
        raise ValueError("unexpected staged race lease; refresh the stage before applying its Web variant")
    record = {
        "format": FORMAT,
        "file": RELATIVE.as_posix(),
        "source_sha256": sha256(original),
        "web_sha256": sha256(expected),
        "reason": "Exclude World.terrain streamed near/far ground meshes from the race scenery lease.",
    }
    if check:
        if current != expected:
            raise ValueError("staged race lease is missing its generated Web terrain exclusion")
        if json.loads(manifest.read_text()) != record:
            raise ValueError("Web race terrain provenance does not match source and stage")
    else:
        if current != expected:
            _atomic_write(target, expected)
        _atomic_write(manifest, (json.dumps(record, indent=2, sort_keys=True) + "\n").encode())
    if source.read_bytes() != original:
        raise ValueError("native race lease changed during Web staging")
    return record


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, required=True)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--check", action="store_true", help="verify exact variant and provenance without writing")
    args = parser.parse_args()
    manifest = args.manifest or args.stage.parent / "web-race-terrain-patch.json"
    try:
        record = apply_patch(ROOT / "game" / RELATIVE, args.stage, manifest, check=args.check)
    except (OSError, ValueError, UnicodeError) as exc:
        parser.exit(1, f"Web race terrain patch: {exc}\n")
    print(f"Web race terrain patch: {record['web_sha256']} ({manifest})")


if __name__ == "__main__":
    main()
