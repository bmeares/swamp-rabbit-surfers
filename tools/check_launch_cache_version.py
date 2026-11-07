#!/usr/bin/env python3
"""Exercise cache version refreshes on scratch headers; shipped files stay read-only."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import refresh_launch_cache_version as refresh


class VersionRefreshTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="srs-cache-version-test-")
        self.addCleanup(self.temp.cleanup)
        self.project = Path(self.temp.name) / "game"
        self.folder = self.project / "data/bootstrap"
        self.folder.mkdir(parents=True)
        source = refresh.ROOT / "game"
        original = json.loads((source / "data/bootstrap/manifest.json").read_text())
        self.hashes = original["files"]
        for name in self.hashes:
            path = source / name.removeprefix("res://")
            if path.is_file():
                target = self.project / name.removeprefix("res://")
                target.parent.mkdir(parents=True, exist_ok=True)
                target.symlink_to(path)
        self.bc, self.cache, self.ordered = refresh.signature_inputs(source)
        self.source_version = original.get("cache", {}).get("version", "2.47.0")
        for quality, density in refresh.QUALITIES.items():
            current = self.header(self.source_version, quality, density)
            legacy = self.header("2.47.0", quality, density)
            for old, new in ((current, legacy), (Path(current).with_suffix(".lm").name, Path(legacy).with_suffix(".lm").name)):
                shutil.copyfile(source / "data/bootstrap" / old, self.folder / new)
        self.manifest_path = self.folder / "manifest.json"
        self.manifest_path.write_text(json.dumps({"files": self.hashes}))
        config = re.sub(r'^config/version="[^"\n]+"', 'config/version="2.50.0"', (source / "project.godot").read_text(), flags=re.M)
        (self.project / "project.godot").write_text(config)
        # The refresh must not touch shared payloads, including unknown future chunks.
        (self.folder / "unchanged-payload.bsc").write_bytes(b"payload stays byte-identical")

    def header(self, version, quality, density):
        return refresh.header_name(version, quality, density, self.bc, self.cache, self.ordered, self.hashes)

    def snapshot(self):
        return {path.name: (path.read_bytes(), path.stat().st_mtime_ns) for path in self.folder.iterdir()}

    def test_legacy_requires_explicit_version(self):
        before = self.snapshot()
        with self.assertRaisesRegex(refresh.CacheRefreshError, "explicit --from-version"):
            refresh.plan_refresh(self.project)
        self.assertEqual(self.snapshot(), before)

    def test_wrong_legacy_version_rejected_before_mutation(self):
        before = self.snapshot()
        with self.assertRaisesRegex(refresh.CacheRefreshError, "Missing exact"):
            refresh.plan_refresh(self.project, "2.46.0")
        self.assertEqual(self.snapshot(), before)

    def test_aliases_preserve_bytes_four_pairs_and_order(self):
        before = self.snapshot()
        plan = refresh.plan_refresh(self.project, "2.47.0")
        runtime_bc, runtime_cache, runtime_ordered = refresh.signature_inputs(refresh.ROOT / "game")
        self.assertEqual((self.bc, self.cache), (runtime_bc, runtime_cache))
        self.assertEqual(self.ordered, runtime_ordered)
        self.assertEqual(set(self.hashes), set(runtime_ordered))
        # The runtime appends profiles.json after it already occurs in
        # CACHE_DATA. Keep both signature positions as the inventory grows.
        self.assertEqual(runtime_ordered.count("res://data/content/profiles.json"), 2)
        self.assertGreater(len(runtime_ordered), len(self.hashes))
        self.assertTrue(refresh.apply_refresh(plan))
        self.assertEqual(len(list(self.folder.glob("*.bin"))), 4)
        self.assertEqual(len(list(self.folder.glob("*.lm"))), 4)
        for row in plan["rows"]:
            self.assertEqual((self.folder / row["new"]).read_bytes(), before[row["old"]][0])
            self.assertEqual((self.folder / row["new_landmarks"]).read_bytes(), before[row["old_landmarks"]][0])
            self.assertFalse((self.folder / row["old"]).exists())
        self.assertEqual((self.folder / "unchanged-payload.bsc").read_bytes(), before["unchanged-payload.bsc"][0])
        metadata = json.loads(self.manifest_path.read_text())["cache"]
        self.assertEqual(metadata["signature_files"], self.ordered)
        self.assertEqual(metadata["signature_entries"], len(runtime_ordered))
        self.assertEqual(metadata["version"], "2.50.0")

    def test_idempotent_refresh_changes_no_bytes_or_mtimes(self):
        refresh.apply_refresh(refresh.plan_refresh(self.project, "2.47.0"))
        before = self.snapshot()
        self.assertFalse(refresh.apply_refresh(refresh.plan_refresh(self.project)))
        self.assertEqual(self.snapshot(), before)

    def test_next_release_uses_recorded_version_without_guess(self):
        refresh.apply_refresh(refresh.plan_refresh(self.project, "2.47.0"))
        path = self.project / "project.godot"
        path.write_text(path.read_text().replace('config/version="2.50.0"', 'config/version="2.51.0"'))
        plan = refresh.plan_refresh(self.project)
        self.assertEqual((plan["from_version"], plan["version"]), ("2.50.0", "2.51.0"))
        self.assertTrue(refresh.apply_refresh(plan))
        self.assertEqual(len(list(self.folder.glob("*.bin"))), 4)
        self.assertEqual(json.loads(self.manifest_path.read_text())["cache"]["version"], "2.51.0")

    def test_every_stale_source_hash_is_rejected(self):
        for name, digest in self.hashes.items():
            with self.subTest(source=name):
                path = self.project / name.removeprefix("res://")
                existed = path.is_symlink()
                target = path.readlink() if existed else None
                if existed:
                    path.unlink()
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"intentionally stale input")
                before = self.snapshot()
                with self.assertRaisesRegex(refresh.CacheRefreshError, "Stale bootstrap input"):
                    refresh.plan_refresh(self.project, "2.47.0")
                self.assertEqual(self.snapshot(), before)
                path.unlink()
                if existed:
                    path.symlink_to(target)

    def test_inventory_omission_rejected(self):
        manifest = json.loads(self.manifest_path.read_text())
        manifest["files"].pop(next(iter(manifest["files"])))
        self.manifest_path.write_text(json.dumps(manifest))
        with self.assertRaisesRegex(refresh.CacheRefreshError, "inventory changed"):
            refresh.plan_refresh(self.project, "2.47.0")

    def test_extra_header_rejected(self):
        (self.folder / ("f" * 32 + ".bin")).write_bytes(b"unmatched")
        with self.assertRaisesRegex(refresh.CacheRefreshError, "exactly four"):
            refresh.plan_refresh(self.project, "2.47.0")

    def test_changed_recorded_payload_rejected(self):
        plan = refresh.plan_refresh(self.project, "2.47.0")
        refresh.apply_refresh(plan)
        path = self.folder / plan["rows"][0]["new"]
        path.write_bytes(path.read_bytes() + b"corruption")
        with self.assertRaisesRegex(refresh.CacheRefreshError, "content differs"):
            refresh.plan_refresh(self.project)

    def test_cli_without_write_is_read_only(self):
        before = self.snapshot()
        result = subprocess.run([sys.executable, str(refresh.ROOT / "tools/refresh_launch_cache_version.py"),
                                 "--project", str(self.project), "--from-version", "2.47.0"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('"write": false', result.stdout)
        self.assertEqual(self.snapshot(), before)

    def test_failed_rename_rolls_back_header_bytes_and_metadata(self):
        before = self.snapshot()
        plan = refresh.plan_refresh(self.project, "2.47.0")
        replace = refresh.os.replace
        attempts = 0
        def fail_once(source, target):
            nonlocal attempts
            attempts += 1
            if attempts == 2:
                raise OSError("simulated rename failure")
            return replace(source, target)
        with mock.patch.object(refresh.os, "replace", side_effect=fail_once):
            with self.assertRaisesRegex(OSError, "simulated rename failure"):
                refresh.apply_refresh(plan)
        self.assertEqual(self.snapshot(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
