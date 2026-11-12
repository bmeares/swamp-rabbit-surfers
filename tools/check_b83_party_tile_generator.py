#!/usr/bin/env python3
# SRS-CHECK: input - verifies a finished tile bake: needs --report (bake report) and --provenance from a fresh
#   packed tile derivation; run it right after such a bake, not from a check list.
"""Read-only generator checks against a completed fresh packed tile derivation."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--provenance", type=Path, required=True)
    args = parser.parse_args()
    report = json.loads(args.report.read_text())
    assert report["complete"] and not report["namespace_mismatches"] and not report["errors"]
    assert report["world_context"]["cleaned_shared_parse"] and report["world_context"]["paperclip_ready"]
    assets = [ROOT / "game/data/performance" / name for name in ["party_tiles.bin", "party_tiles.json", "party_tiles_high.bin", "party_tiles_high.json"]]
    def snapshot():
        return [(hashlib.sha256(path.read_bytes()).hexdigest(), path.stat().st_mtime_ns) if path.exists() else None for path in assets]
    before = snapshot()
    command = ["python3", str(ROOT / "tools/bake_party_tile_seed.py"), "--cache", report["cache_dir"], "--pack", report["pack"], "--provenance", str(args.provenance), "--source-version", report["version"], "--quality", report["quality"], "--bake-report", str(args.report)]
    result = subprocess.run(command, text=True, capture_output=True, timeout=60)
    assert result.returncode == 0 and '"write": false' in result.stdout, result.stdout + result.stderr
    print("GENERATOR PASS verified new native-PCK namespace, source map, complete inventory and exact tier stamp")
    wrong = command.copy()
    wrong[wrong.index("--source-version") + 1] = "0.0.0"
    result = subprocess.run(wrong, text=True, capture_output=True, timeout=60)
    assert result.returncode != 0 and "Source cache tier/version/PCK signature mismatch" in result.stderr, result.stdout + result.stderr
    print("GENERATOR PASS wrong source version rejected")
    wrong = command.copy()
    wrong[wrong.index("--quality") + 1] = "High" if report["quality"] == "Ultra" else "Ultra"
    result = subprocess.run(wrong, text=True, capture_output=True, timeout=60)
    assert result.returncode != 0 and "Source cache tier/version/PCK signature mismatch" in result.stderr, result.stdout + result.stderr
    print("GENERATOR PASS other-quality recipe rejected")
    with tempfile.TemporaryDirectory(prefix="srs-tile-provenance-test-") as folder:
        data = json.loads(args.provenance.read_text())
        data["game/world/terrain.gd"] = "0" * 64
        altered = Path(folder) / "provenance.json"
        altered.write_text(json.dumps(data))
        wrong = command.copy()
        wrong[wrong.index("--provenance") + 1] = str(altered)
        result = subprocess.run(wrong, text=True, capture_output=True, timeout=60)
        assert result.returncode != 0 and "Source snapshot differs" in result.stderr, result.stdout + result.stderr
    print("GENERATOR PASS changed frozen geometry provenance rejected")
    assert snapshot() == before
    print("GENERATOR PASS all checks preserve shipped bytes and timestamps")
    print("GENERATOR_RESULT checks=5 failures=0")


if __name__ == "__main__":
    main()
