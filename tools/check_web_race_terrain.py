#!/usr/bin/env python3
"""Regression checks for the reproducible Web-only race terrain variant."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).with_name("patch_web_race_terrain.py")
spec = importlib.util.spec_from_file_location("web_race_patch", TOOL)
patch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patch)
SOURCE = patch.ROOT / "game" / patch.RELATIVE


class WebRaceTerrainPatch(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="srs-web-race-patch-")
        self.base = Path(self.temporary.name)
        self.source = self.base / "native.gd"
        self.source.write_bytes(SOURCE.read_bytes())
        self.stage = self.base / "stage"
        self.target = self.stage / patch.RELATIVE
        self.target.parent.mkdir(parents=True)
        self.manifest = self.base / "web-race-terrain-patch.json"

    def tearDown(self):
        self.temporary.cleanup()

    def test_hardlink_replaced_native_preserved_and_idempotent(self):
        os.link(self.source, self.target)
        original = self.source.read_bytes()
        record = patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertEqual(self.source.read_bytes(), original)
        self.assertNotEqual(self.source.stat().st_ino, self.target.stat().st_ino)
        self.assertEqual(self.target.read_text(), patch.patched_source(original.decode()))
        self.assertEqual(record, json.loads(self.manifest.read_text()))
        before = self.target.stat().st_mtime_ns
        self.assertEqual(patch.apply_patch(self.source, self.stage, self.manifest), record)
        self.assertEqual(self.target.stat().st_mtime_ns, before)
        self.assertEqual(patch.apply_patch(self.source, self.stage, self.manifest, check=True), record)

    def test_native_symlink_rejected(self):
        self.target.symlink_to(self.source)
        with self.assertRaisesRegex(ValueError, "native source"):
            patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertEqual(self.source.read_bytes(), SOURCE.read_bytes())

    def test_unknown_stage_change_rejected_without_writes(self):
        self.target.write_text(self.source.read_text() + "\n# unrelated platform edit\n")
        original = self.target.read_bytes()
        with self.assertRaisesRegex(ValueError, "unexpected staged"):
            patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertEqual(self.target.read_bytes(), original)
        self.assertFalse(self.manifest.exists())

    def test_check_rejects_unpatched_stage_and_corrupt_provenance(self):
        shutil.copyfile(self.source, self.target)
        with self.assertRaisesRegex(ValueError, "missing"):
            patch.apply_patch(self.source, self.stage, self.manifest, check=True)
        patch.apply_patch(self.source, self.stage, self.manifest)
        self.manifest.write_text('{}')
        with self.assertRaisesRegex(ValueError, "provenance"):
            patch.apply_patch(self.source, self.stage, self.manifest, check=True)

    def test_changed_native_anchors_fail_closed(self):
        source = self.source.read_text()
        with self.assertRaisesRegex(ValueError, "anchors"):
            patch.patched_source(source.replace("func _ground_shoulder", "func _renamed"))
        with self.assertRaisesRegex(ValueError, "anchors"):
            patch.patched_source(source + "\nfunc _ground_shoulder(node: Node) -> bool:\n")
        with self.assertRaisesRegex(ValueError, "already"):
            patch.patched_source(patch.patched_source(source))

    def test_export_applies_before_engine_normal_and_skip_stage(self):
        # Exercise the real shell pipeline with only expensive build/engine work
        # substituted. Every engine invocation must see the generated variant.
        bins = self.base / "bin"
        bins.mkdir()
        python = bins / "python3"
        python.write_text('''#!/bin/bash
case "$1" in
  */build_stage.py)
    mkdir -p "$SRS_WEB_OUT/_stage/party" "$SRS_WEB_OUT/_stage/world"
    cp "$SRS_TEST_NATIVE" "$SRS_WEB_OUT/_stage/party/race_track_lease.gd"
    cp "$SRS_TEST_TERRAIN" "$SRS_WEB_OUT/_stage/world/terrain.gd"
    exit 0;;
  */precompress.py) exit 0;;
esac
exec "$SRS_TEST_PYTHON" "$@"
''')
        engine = bins / "fake-godot"
        engine.write_text('''#!/bin/bash
set -euo pipefail
python3 "$SRS_TEST_PATCH" --stage "$SRS_WEB_OUT/_stage" --check
printf '%s\\n' "$*" >> "$SRS_TEST_ENGINE_LOG"
''')
        python.chmod(0o755)
        engine.chmod(0o755)
        for skip in (False, True):
            with self.subTest(skip_stage=skip):
                out = self.base / ("reuse" if skip else "normal")
                target = out / "_stage" / patch.RELATIVE
                if skip:
                    target.parent.mkdir(parents=True)
                    os.link(self.source, target)
                    terrain_target = out / "_stage/world/terrain.gd"
                    terrain_target.parent.mkdir(parents=True)
                    shutil.copyfile(patch.ROOT / "game/world/terrain.gd", terrain_target)
                env = dict(os.environ, PATH=str(bins) + os.pathsep + os.environ['PATH'],
                           GD=str(engine), SRS_WEB_OUT=str(out), SRS_TEST_NATIVE=str(self.source),
                           SRS_TEST_TERRAIN=str(patch.ROOT / "game/world/terrain.gd"),
                           SRS_TEST_PYTHON=sys.executable, SRS_TEST_PATCH=str(TOOL),
                           SRS_TEST_ENGINE_LOG=str(out / "engine.log"))
                args = ["bash", str(patch.ROOT / "game/web/export_web.sh")]
                if skip:
                    args.append("--skip-stage")
                result = subprocess.run(args, env=env, text=True, capture_output=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                lines = (out / "engine.log").read_text().splitlines()
                self.assertEqual(len(lines), 1 if skip else 2)
                self.assertIn("--export-release", lines[-1])
                if not skip:
                    self.assertIn("--import", lines[0])
                self.assertEqual(self.source.read_bytes(), SOURCE.read_bytes())


if __name__ == "__main__":
    unittest.main(verbosity=2)
