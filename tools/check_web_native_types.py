#!/usr/bin/env python3
"""Check linked-file safety and export ordering; optionally compile a real Web stage.

    python3 tools/check_web_native_types.py --stage build/b89-web-godot/_stage

The optional Godot probe uses headless/Dummy audio and temporary XDG directories.
It does not stage assets, launch gameplay, or modify the native terrain source.
"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).with_name("patch_web_native_types.py")
spec = importlib.util.spec_from_file_location("web_native_types_patch", TOOL)
patch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patch)
SOURCE = patch.ROOT / "game" / patch.RELATIVE
RACE_SOURCE = patch.ROOT / "game/party/race_track_lease.gd"


class WebNativeTypesPatch(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="srs-web-native-types-")
        self.base = Path(self.temporary.name)
        self.source = self.base / "native.gd"
        self.source.write_bytes(SOURCE.read_bytes())
        self.stage = self.base / "stage"
        self.target = self.stage / patch.RELATIVE
        self.target.parent.mkdir(parents=True)
        self.manifest = self.base / "web-native-types-patch.json"

    def tearDown(self):
        self.temporary.cleanup()

    def test_hardlink_replaced_native_preserved_and_idempotent(self):
        os.link(self.source, self.target)
        original = self.source.read_bytes()
        native_stat = self.source.stat()
        record = patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertEqual(self.source.read_bytes(), original)
        self.assertEqual(self.source.stat().st_mtime_ns, native_stat.st_mtime_ns)
        self.assertNotEqual(self.source.stat().st_ino, self.target.stat().st_ino)
        # Independently assert that the one declaration is the entire diff.
        expected = original.replace(b": Array[Terrain3DTextureAsset]", b"", 1)
        self.assertEqual(self.target.read_bytes(), expected)
        self.assertEqual(record["source_sha256"], patch.sha256(original))
        self.assertEqual(record["web_sha256"], patch.sha256(expected))
        self.assertEqual(record, json.loads(self.manifest.read_text()))
        before = [(p.stat().st_ino, p.stat().st_mtime_ns) for p in (self.target, self.manifest)]
        self.assertEqual(patch.apply_patch(self.source, self.stage, self.manifest), record)
        self.assertEqual(before, [(p.stat().st_ino, p.stat().st_mtime_ns) for p in (self.target, self.manifest)])
        self.assertEqual(patch.apply_patch(self.source, self.stage, self.manifest, check=True), record)

    def test_native_symlink_rejected_without_writes(self):
        self.target.symlink_to(self.source)
        with self.assertRaisesRegex(ValueError, "native source"):
            patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(self.source.read_bytes(), SOURCE.read_bytes())
        self.assertFalse(self.manifest.exists())

    def test_foreign_file_symlink_rejected_without_writes(self):
        foreign = self.base / "foreign.gd"
        foreign.write_bytes(self.source.read_bytes())
        self.target.symlink_to(foreign)
        with self.assertRaisesRegex(ValueError, "symlinks"):
            patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(foreign.read_bytes(), SOURCE.read_bytes())
        self.assertFalse(self.manifest.exists())

    def test_symlinked_stage_directory_rejected_without_writes(self):
        foreign = self.base / "foreign"
        foreign.mkdir()
        foreign_target = foreign / "terrain.gd"
        foreign_target.write_bytes(self.source.read_bytes())
        self.target.parent.rmdir()
        self.target.parent.symlink_to(foreign, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "symlinks"):
            patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertEqual(foreign_target.read_bytes(), SOURCE.read_bytes())
        self.assertFalse(self.manifest.exists())

    def test_unknown_stage_edit_rejected_without_writes(self):
        self.target.write_text(self.source.read_text() + "\n# unrelated platform edit\n")
        before = self.target.read_bytes()
        self.manifest.write_text('{"preserve": true}\n')
        with self.assertRaisesRegex(ValueError, "unexpected staged"):
            patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertEqual(self.target.read_bytes(), before)
        self.assertEqual(self.manifest.read_text(), '{"preserve": true}\n')

    def test_check_rejects_unpatched_and_corrupt_provenance(self):
        shutil.copyfile(self.source, self.target)
        with self.assertRaisesRegex(ValueError, "missing"):
            patch.apply_patch(self.source, self.stage, self.manifest, check=True)
        patch.apply_patch(self.source, self.stage, self.manifest)
        self.manifest.write_text("{}")
        with self.assertRaisesRegex(ValueError, "provenance"):
            patch.apply_patch(self.source, self.stage, self.manifest, check=True)
        self.assertEqual(self.manifest.read_text(), "{}")

    def test_changed_native_anchors_fail_closed(self):
        source = self.source.read_text()
        variants = [
            source.replace(patch.FUNCTION, "func _renamed():\n"),
            source + "\n" + patch.NATIVE_LINE,
            source.replace(patch.GUARD, "var use_terrain3d := true\n"),
            source.replace(patch.NATIVE_LINE, "").replace(patch.FUNCTION, patch.NATIVE_LINE + patch.FUNCTION),
        ]
        for changed in variants:
            with self.subTest(changed=patch.sha256(changed.encode())):
                with self.assertRaisesRegex(ValueError, "anchors"):
                    patch.patched_source(changed)
        with self.assertRaisesRegex(ValueError, "already"):
            patch.patched_source(patch.patched_source(source))

    def test_manifest_hardlink_replaced_without_changing_link_target(self):
        shutil.copyfile(self.source, self.target)
        foreign = self.base / "retained.json"
        foreign.write_text('{"keep": true}\n')
        os.link(foreign, self.manifest)
        patch.apply_patch(self.source, self.stage, self.manifest)
        self.assertEqual(foreign.read_text(), '{"keep": true}\n')
        self.assertNotEqual(foreign.stat().st_ino, self.manifest.stat().st_ino)

    def test_manifest_cannot_replace_source_or_stage(self):
        shutil.copyfile(self.source, self.target)
        for manifest in (self.source, self.target):
            with self.subTest(manifest=manifest):
                with self.assertRaisesRegex(ValueError, "provenance"):
                    patch.apply_patch(self.source, self.stage, manifest)
                self.assertEqual(self.target.read_bytes(), SOURCE.read_bytes())
                self.assertEqual(self.source.read_bytes(), SOURCE.read_bytes())

    def test_export_applies_before_engine_normal_and_skip_stage(self):
        # Run the real export shell. Substitute only expensive staging, engine
        # and compression work; both patch helpers and their checks stay real.
        bins = self.base / "bin"
        bins.mkdir()
        python = bins / "python3"
        python.write_text('''#!/bin/bash
case "$1" in
  */build_stage.py)
    mkdir -p "$SRS_WEB_OUT/_stage/world" "$SRS_WEB_OUT/_stage/party"
    cp "$SRS_TEST_NATIVE" "$SRS_WEB_OUT/_stage/world/terrain.gd"
    cp "$SRS_TEST_RACE" "$SRS_WEB_OUT/_stage/party/race_track_lease.gd"
    exit 0;;
  */precompress.py) exit 0;;
esac
exec "$SRS_TEST_PYTHON" "$@"
''')
        engine = bins / "fake-godot"
        engine.write_text('''#!/bin/bash
set -euo pipefail
python3 "$SRS_TEST_PATCH" --stage "$SRS_WEB_OUT/_stage" --check
python3 "$SRS_TEST_RACE_PATCH" --stage "$SRS_WEB_OUT/_stage" --check
printf '%s\\n' "$*" >> "$SRS_TEST_ENGINE_LOG"
''')
        python.chmod(0o755)
        engine.chmod(0o755)
        for skip in (False, True):
            with self.subTest(skip_stage=skip):
                out = self.base / ("reuse" if skip else "normal")
                if skip:
                    for source, relative in ((self.source, patch.RELATIVE), (RACE_SOURCE, Path("party/race_track_lease.gd"))):
                        target = out / "_stage" / relative
                        target.parent.mkdir(parents=True)
                        if source == self.source:
                            os.link(source, target)
                        else:
                            shutil.copyfile(source, target)
                env = dict(os.environ, PATH=str(bins) + os.pathsep + os.environ["PATH"],
                           GD=str(engine), SRS_WEB_OUT=str(out), SRS_TEST_NATIVE=str(self.source),
                           SRS_TEST_RACE=str(RACE_SOURCE), SRS_TEST_PYTHON=sys.executable,
                           SRS_TEST_PATCH=str(TOOL), SRS_TEST_RACE_PATCH=str(TOOL.with_name("patch_web_race_terrain.py")),
                           SRS_TEST_ENGINE_LOG=str(out / "engine.log"))
                for key in ("TMUX", "TMUX_PANE"):
                    env.pop(key, None)
                args = ["bash", str(patch.ROOT / "game/web/export_web.sh")]
                if skip:
                    args.append("--skip-stage")
                result = subprocess.run(args, env=env, text=True, capture_output=True, timeout=20)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                lines = (out / "engine.log").read_text().splitlines()
                self.assertEqual(len(lines), 1 if skip else 2)
                self.assertIn("--export-release", lines[-1])
                if not skip:
                    self.assertIn("--import", lines[0])
                self.assertEqual(self.source.read_bytes(), SOURCE.read_bytes())


def compile_stage(stage: Path, godot: str, evidence: Path | None) -> bool:
    """Load the exact staged script while proving Terrain3D classes are absent."""
    stage = stage.resolve()
    manifest = stage.parent / "web-native-types-patch.json"
    record = patch.apply_patch(SOURCE, stage, manifest, check=True)
    native_before = SOURCE.read_bytes()
    staged_before = (stage / patch.RELATIVE).read_bytes()
    with tempfile.TemporaryDirectory(prefix="srs-web-native-compile-") as temporary:
        base = Path(temporary)
        probe = base / "compile.gd"
        probe.write_text('''extends SceneTree
func _initialize():
\tif ClassDB.class_exists("Terrain3D") or ClassDB.class_exists("Terrain3DTextureAsset"):
\t\tpush_error("WEB_NATIVE_TYPES unexpected native addon")
\t\tquit(1)
\t\treturn
\tvar terrain = load("res://world/terrain.gd")
\tif terrain == null or not terrain.can_instantiate():
\t\tpush_error("WEB_NATIVE_TYPES staged terrain did not compile")
\t\tquit(1)
\t\treturn
\tprint("WEB_NATIVE_TYPES_COMPILE PASS no Terrain3D addon; staged terrain compiled")
\tquit(0)
''')
        env = dict(os.environ)
        for area in ("DATA", "CACHE", "CONFIG", "STATE"):
            env["XDG_" + area + "_HOME"] = str(base / area.lower())
        for key in ("TMUX", "TMUX_PANE", "SRS_ALLOW_DATA_WRITE"):
            env.pop(key, None)
        result = subprocess.run([godot, "--headless", "--audio-driver", "Dummy", "--path", str(stage),
                                 "--script", str(probe)], env=env, text=True, capture_output=True, timeout=60)
    output = result.stdout + result.stderr
    unchanged = SOURCE.read_bytes() == native_before and (stage / patch.RELATIVE).read_bytes() == staged_before
    passed = result.returncode == 0 and "WEB_NATIVE_TYPES_COMPILE PASS" in output and "ERROR:" not in output and unchanged
    print(output, end="")
    report = dict(passed=passed, stage=str(stage), exit_code=result.returncode, isolated_xdg=True,
                  native_and_staged_source_unchanged=unchanged, provenance=record,
                  limits="Headless script compilation; browser rendering and export are separate release checks.")
    if evidence:
        evidence.mkdir(parents=True, exist_ok=True)
        (evidence / "compile.log").write_text(output)
        (evidence / "compile.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    print("WEB_NATIVE_TYPES_STAGE", "PASS" if passed else "FAIL")
    return passed


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, help="also compile this already patched Web stage without Terrain3D")
    parser.add_argument("--godot", default=os.environ.get("GODOT", shutil.which("godot") or "godot"))
    parser.add_argument("--evidence", type=Path, help="retain optional stage compilation log and provenance")
    args = parser.parse_args()
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(WebNativeTypesPatch))
    passed = result.wasSuccessful()
    if passed and args.stage:
        passed = compile_stage(args.stage, args.godot, args.evidence)
    raise SystemExit(0 if passed else 1)
