#!/usr/bin/env python3
"""Check the real terrain bake's write gate and source invalidation in isolation."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
BAKER = ROOT / "tools/bake_terrain_startup.gd"
ASSETS = [GAME / "data/performance" / ("terrain_startup" + ext) for ext in [".bin", ".json"]]


class TerrainBakerTests(unittest.TestCase):
    def invoke(self, game, write=False):
        with tempfile.TemporaryDirectory(prefix="srs-terrain-baker-user-") as user:
            env = dict(os.environ, XDG_DATA_HOME=user + "/data", XDG_CACHE_HOME=user + "/cache", XDG_CONFIG_HOME=user + "/config")
            result = subprocess.run([shutil.which("godot"), "--headless", "--audio-driver", "Dummy", "--path", str(game), "--script", str(BAKER), "--", "--write" if write else "--check"], env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
        self.assertNotIn("SCRIPT ERROR", result.stdout)
        self.assertNotIn("ERROR:", result.stdout)
        return result

    def isolated_game(self, folder, omit_assets=False):
        target = Path(folder) / "game"
        target.mkdir()
        for path in GAME.iterdir():
            if path.name not in ["world", "data"]:
                (target / path.name).symlink_to(path)
        for name in ["world", "data"]:
            (target / name).mkdir()
            for path in (GAME / name).iterdir():
                if path.name == "performance" and name == "data":
                    destination = target / name / path.name
                    destination.mkdir()
                    for asset in path.iterdir():
                        if omit_assets and asset.name.startswith("terrain_startup."):
                            continue
                        (destination / asset.name).symlink_to(asset)
                elif path.name in ["terrain.gd", "path_grade.json"]:
                    shutil.copy2(path, target / name / path.name)
                else:
                    (target / name / path.name).symlink_to(path)
        return target

    def test_genuine_source_and_payload_provenance(self):
        metadata = json.loads(ASSETS[1].read_text())
        for path, digest in metadata["source_files"].items():
            self.assertEqual(hashlib.md5((GAME / path.removeprefix("res://")).read_bytes()).hexdigest(), digest)
        self.assertEqual(hashlib.sha256(ASSETS[0].read_bytes()).hexdigest(), metadata["sha256"])
        self.assertEqual(hashlib.sha256(bytes.fromhex(metadata["state"])).hexdigest(), metadata["state_sha256"])
        self.assertEqual(ASSETS[0].stat().st_size, metadata["compressed_bytes"])

    def test_check_and_repeated_write_preserve_existing_asset_bytes_and_mtimes(self):
        before = [(path.stat().st_mtime_ns, hashlib.sha256(path.read_bytes()).hexdigest()) for path in ASSETS]
        for write in [False, True]:
            result = self.invoke(GAME, write=write)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("TERRAIN_STARTUP_BAKE PASS", result.stdout)
        self.assertEqual(before, [(path.stat().st_mtime_ns, hashlib.sha256(path.read_bytes()).hexdigest()) for path in ASSETS])

    def test_missing_outputs_require_explicit_write(self):
        with tempfile.TemporaryDirectory(prefix="srs-terrain-baker-empty-") as folder:
            game = self.isolated_game(folder, omit_assets=True)
            result = self.invoke(game)
            self.assertEqual(result.returncode, 1, result.stdout)
            self.assertIn("TERRAIN_STARTUP_BAKE STALE write=false", result.stdout)
            self.assertFalse((game / "data/performance/terrain_startup.bin").exists())
            self.assertFalse((game / "data/performance/terrain_startup.json").exists())

    def test_changed_recipe_or_grading_input_requires_real_rebake(self):
        for relative in ["world/terrain.gd", "data/path_grade.json"]:
            with self.subTest(source=relative), tempfile.TemporaryDirectory(prefix="srs-terrain-baker-stale-") as folder:
                game = self.isolated_game(folder)
                path = game / relative
                if relative.endswith(".gd"):
                    path.write_text(path.read_text() + "\n# Isolated recipe-change invalidation proof.\n")
                else:
                    data = json.loads(path.read_text())
                    data["isolated_cache_invalidation_proof"] = True
                    path.write_text(json.dumps(data))
                before = [path.stat().st_mtime_ns for path in ASSETS]
                result = self.invoke(game)
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn("TERRAIN_STARTUP_BAKE STALE write=false", result.stdout)
                self.assertEqual(before, [path.stat().st_mtime_ns for path in ASSETS])


if __name__ == "__main__":
    unittest.main(verbosity=2)
