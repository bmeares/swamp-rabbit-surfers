#!/usr/bin/env python3
"""Rename verified launch-cache headers after a version-only release change.

The runtime still hashes every geometry dependency. This tool never guesses a
legacy version or rebuilds/chunks payloads; stale sources require a real bake.
"""
from __future__ import annotations

import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[1]
QUALITIES = {"Basic": 0.22, "Low": 0.5, "High": 1.0, "Ultra": 1.0}


class CacheRefreshError(ValueError):
    pass


def _require(ok: bool, message: str) -> None:
    if not ok:
        raise CacheRefreshError(message)


def signature_inputs(project: Path) -> tuple[str, str, list[str]]:
    source = (project / "world/world_builder.gd").read_text()
    def constant(name: str) -> str:
        match = re.search(rf'const {name}\s*:=\s*"([^"\n]+)"', source)
        _require(match is not None, f"Cannot read {name}; check runtime cache format")
        return match.group(1)
    data = re.search(r'const CACHE_DATA\s*:=\s*(\[.*?\])', source, re.S)
    extras = re.search(r'var files: Array\s*=\s*CACHE_DATA\s*\+\s*(\[.*?\])', source, re.S)
    _require(data is not None and extras is not None, "Cannot read ordered runtime cache dependencies")
    ordered = ast.literal_eval(data.group(1)) + ast.literal_eval(extras.group(1))
    _require(all(isinstance(path, str) and path.startswith("res://") for path in ordered), "Invalid runtime dependency path")
    # Retain ordering and duplicates: profiles.json currently occurs twice.
    return constant("BC_VER"), constant("CACHE_VER"), ordered


def header_name(version: str, quality: str, density: float, bc_version: str,
                cache_version: str, ordered: list[str], hashes: dict[str, str]) -> str:
    signature = f"{bc_version}|{cache_version}|{version}|{quality}|{density:.2f}"
    signature += "".join("|" + hashes[path] for path in ordered)
    return hashlib.md5(signature.encode()).hexdigest() + ".bin"


def plan_refresh(project: Path, from_version: str | None = None) -> dict:
    project = project.resolve()
    folder = project / "data/bootstrap"
    manifest_path = folder / "manifest.json"
    manifest = json.loads(manifest_path.read_text())
    hashes = manifest.get("files")
    _require(isinstance(hashes, dict) and bool(hashes), "Missing bootstrap source hashes; a real rebake is required")
    for name, expected in hashes.items():
        source = project / name.removeprefix("res://")
        actual = hashlib.md5(source.read_bytes()).hexdigest() if source.is_file() else "-"
        _require(actual == expected, f"Stale bootstrap input {name}; run tools/bake_launch_cache.py --write")
    bc_version, cache_version, ordered = signature_inputs(project)
    _require(set(hashes) == set(ordered),
             "Bootstrap dependency inventory changed; run tools/bake_launch_cache.py --write")
    match = re.search(r'^config/version="([^"\n]+)"', (project / "project.godot").read_text(), re.M)
    _require(match is not None, "Missing project application version")
    current = match.group(1)
    metadata = manifest.get("cache", {})
    _require(isinstance(metadata, dict), "Malformed bootstrap cache metadata")
    previous = metadata.get("version")
    if previous is not None and from_version is not None:
        _require(previous == from_version, "Explicit source version disagrees with recorded cache version")
    previous = previous or from_version
    _require(isinstance(previous, str) and bool(previous),
             "Legacy cache needs an explicit --from-version (initial migration: --from-version 2.47.0)")
    if metadata:
        _require(metadata.get("bc_version") == bc_version and metadata.get("cache_version") == cache_version,
                 "Runtime cache format changed; a real rebake is required")
        _require(metadata.get("signature_files") == ordered, "Runtime signature order changed; a real rebake is required")
        _require(isinstance(metadata.get("qualities"), dict) and set(metadata["qualities"]) == set(QUALITIES),
                 "Incomplete quality metadata; a real rebake is required")
    rows = []
    next_qualities = {}
    for quality, density in QUALITIES.items():
        old = header_name(previous, quality, density, bc_version, cache_version, ordered, hashes)
        new = header_name(current, quality, density, bc_version, cache_version, ordered, hashes)
        old_lm = Path(old).with_suffix(".lm").name
        new_lm = Path(new).with_suffix(".lm").name
        values = {}
        for name in (old, old_lm):
            path = folder / name
            _require(path.is_file() and path.stat().st_size > 0,
                     f"Missing exact {quality}/{density:.2f} cache {name}; verify source version or rebake")
            values[name] = hashlib.sha256(path.read_bytes()).hexdigest()
        if metadata:
            recorded = metadata["qualities"][quality]
            _require(isinstance(recorded, dict) and recorded.get("density") == density and recorded.get("header") == old
                     and recorded.get("landmarks") == old_lm and recorded.get("sha256") == values[old]
                     and recorded.get("landmarks_sha256") == values[old_lm],
                     f"{quality} header metadata/content differs; a real rebake is required")
        rows.append({"quality": quality, "density": density, "old": old, "new": new,
                     "old_landmarks": old_lm, "new_landmarks": new_lm})
        next_qualities[quality] = {"density": density, "header": new, "landmarks": new_lm,
                                  "sha256": values[old], "landmarks_sha256": values[old_lm]}
    expected_bins = {row["old"] for row in rows}
    expected_lms = {row["old_landmarks"] for row in rows}
    _require({path.name for path in folder.glob("*.bin")} == expected_bins
             and {path.name for path in folder.glob("*.lm")} == expected_lms,
             "Expected exactly four matching bin/lm pairs; refusing ambiguous or mixed-version caches")
    manifest["cache"] = {"version": current, "bc_version": bc_version, "cache_version": cache_version,
                         "signature_entries": len(ordered), "signature_files": ordered, "qualities": next_qualities}
    return {"project": project, "folder": folder, "from_version": previous,
            "version": current, "rows": rows, "manifest": manifest}


def apply_refresh(plan: dict) -> bool:
    # Revalidate all source hashes and exact old files immediately before mutation.
    checked = plan_refresh(plan["project"], plan["from_version"])
    _require(checked["manifest"] == plan["manifest"], "Inputs changed while preparing cache refresh")
    folder = plan["folder"]
    path = folder / "manifest.json"
    content = json.dumps(plan["manifest"], indent=2) + "\n"
    moves = [(old, new) for row in plan["rows"]
             for old, new in ((row["old"], row["new"]), (row["old_landmarks"], row["new_landmarks"])) if old != new]
    if not moves and path.read_text() == content:
        return False
    # Reserve/write the new metadata before changing any names. Roll names back
    # if a filesystem operation fails, leaving the old manifest usable.
    temporary = path.with_suffix(".json.tmp")
    completed = []
    try:
        temporary.write_text(content)
        for old, new in moves:
            os.replace(folder / old, folder / new)
            completed.append((old, new))
        os.replace(temporary, path)
    except BaseException:
        for old, new in reversed(completed):
            os.replace(folder / new, folder / old)
        raise
    finally:
        temporary.unlink(missing_ok=True)
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=ROOT / "game")
    parser.add_argument("--from-version", help="Explicit version for a legacy/fresh bake without metadata")
    parser.add_argument("--write", action="store_true", help="Apply verified header renames and metadata")
    args = parser.parse_args()
    if args.write:
        import srs_write_gate
        srs_write_gate.require("game/data/bootstrap versioned header names and metadata")
    try:
        plan = plan_refresh(args.project, args.from_version)
        changed = apply_refresh(plan) if args.write else False
    except (CacheRefreshError, OSError, ValueError) as error:
        print("LAUNCH_CACHE_VERSION FAIL:", error, file=sys.stderr)
        return 1
    print("LAUNCH_CACHE_VERSION", json.dumps({"from": plan["from_version"], "version": plan["version"],
          "signature_entries": plan["manifest"]["cache"]["signature_entries"], "headers": plan["rows"],
          "write": args.write, "changed": changed, "payloads_rebuilt": 0}, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
