#!/usr/bin/env python3
"""Focused Web export regressions. Uses temporary fixtures, never a native Godot import."""

import configparser
import gzip
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import patch_web_native_types as variants

WEB = variants.ROOT / "game/web"
sys.path.insert(0, str(WEB))
import build_stage


def parse_godot_cfg(text: str, prefix_root: bool = False) -> configparser.RawConfigParser:
    cfg = configparser.RawConfigParser(strict=True)
    cfg.optionxform = str
    cfg.read_string(("[__root__]\n" + text) if prefix_root else text)
    return cfg


class WebStage(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="srs-web-stage-")
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name)
        self.stage = self.base / "out/_stage"
        (self.stage / "world").mkdir(parents=True)
        self.project = self.stage / "project.godot"
        self.project.write_text("config_version=5\n[application]\n[autoload]\n[display]\nwindow/size/mode=3\n"
                                "[rendering]\ntextures/streaming/enabled=true\n")
        self.native = self.base / "world_builder.gd"
        self.native.write_bytes((variants.ROOT / "game" / variants.LAWN.relative).read_bytes())
        self.builder = self.stage / variants.LAWN.relative
        self.builder.hardlink_to(self.native)
        self.manifest = self.base / "patch.json"

    def test_guarded_lawn_and_browser_frame_breaks(self):
        before = self.native.read_bytes()
        apply = lambda **kw: variants.apply_patch(self.native, self.stage, self.manifest,
                                                  variant=variants.LAWN, **kw)
        record = apply()
        staged = self.builder.read_text()
        self.assertEqual(staged.count(variants.YIELD_FRAME), sum(map(len, variants.BUILD_LOOPS.values())))
        restored = staged.replace("\n\t\t" + variants.YIELD_FRAME, "")
        for method in variants.BUILD_LOOPS:
            self.assertEqual(staged.count("\tawait " + method + "("), 1)
            restored = restored.replace("\tawait " + method + "(", "\t" + method + "(")
        self.assertEqual(restored.encode(), before.replace(b"var turf: Terrain3DTextureAsset =", b"var turf ="))
        self.assertEqual(self.native.read_bytes(), before)
        self.assertFalse(self.native.samefile(self.builder))
        self.assertEqual(json.loads(self.manifest.read_text()), record)
        self.assertEqual(record["file"], "world/world_builder.gd")
        inode = self.builder.stat().st_ino
        self.assertEqual(apply(), record)
        self.assertEqual(apply(check=True), record)
        self.assertEqual(inode, self.builder.stat().st_ino)

    def test_lawn_patch_rejects_changed_guard_or_foreign_edits(self):
        source = self.native.read_text()
        spec = variants.LAWN
        for changed in (source.replace(spec.guard, ""), source + spec.native,
                        spec.guard + source.replace(spec.guard, "")):
            with self.assertRaisesRegex(ValueError, "anchors"):
                variants.patched_source(changed, spec)
        self.builder.unlink()
        self.builder.write_text(source + "# edited elsewhere\n")
        with self.assertRaisesRegex(ValueError, "unexpected staged"):
            variants.apply_patch(self.native, self.stage, self.manifest, variant=spec)
        self.assertFalse(self.manifest.exists())
        self.assertTrue(self.builder.read_text().endswith("# edited elsewhere\n"))

    def test_webgl_has_no_static_rendering_device_calls(self):
        for spec in (variants.DECK, variants.SNAPSHOT):
            with self.subTest(path=spec.relative):
                original = (variants.ROOT / "game" / spec.relative).read_text()
                browser = variants.patched_source(original, spec)
                self.assertNotIn("RenderingServer.get_rendering_device(", browser)
                self.assertNotIn("RenderingServer.texture_get_rd_texture(", browser)
                self.assertIn('RenderingServer.has_method("get_rendering_device")', browser)
                if spec is variants.SNAPSHOT:
                    self.assertIn("_image = _view.get_texture().get_image()", browser)
                for anchor in (spec.native, spec.guard, *(pair[0] for pair in spec.related)):
                    with self.assertRaisesRegex(ValueError, "anchors"):
                        variants.patched_source(original.replace(anchor, ""), spec)

    def test_reuse_detaches_old_scripts_and_refreshes_shell_and_preset(self):
        shell = self.stage / "web/shell.html"
        shell.parent.mkdir()
        shell.hardlink_to(self.native)
        template = self.base / "custom template.zip"
        template.touch()
        original = self.native.read_bytes()
        with patch.dict(os.environ, SRS_WEB_TEMPLATE=str(template)), \
                patch.object(sys, "argv", ["build_stage.py", "--skip-stage", "--out", str(self.stage)]):
            build_stage.main()
            build_stage.refresh_web_launch(self.stage)
        self.assertEqual(self.native.read_bytes(), original)
        self.assertEqual(shell.read_bytes(), (WEB / "shell.html").read_bytes())
        self.assertFalse(self.builder.samefile(self.native))
        self.assertFalse(shell.samefile(self.native))
        self.assertEqual(self.builder.read_bytes(), original)
        project = parse_godot_cfg(self.project.read_text(), prefix_root=True)
        self.assertEqual(project["autoload"]["WebLaunch"], '"*res://web/browser_launch.gd"')
        self.assertEqual(project["application"]["boot_splash/image"], '"res://ui/loading/falls_park.png"')
        self.assertEqual(project["display"]["window/size/mode"], "0")
        self.assertEqual(project["rendering"]["textures/streaming/enabled"], "false")
        self.assertEqual(project["editor"]["import/use_multiple_threads"], "false")
        self.assertEqual((self.stage / "web/browser_launch.gd").read_bytes(), (WEB / "browser_launch.gd").read_bytes())
        self.assertEqual((self.stage / "web/web_effect_pool.gd").read_bytes(), (WEB / "web_effect_pool.gd").read_bytes())
        preset = parse_godot_cfg((self.stage / "export_presets.cfg").read_text())
        self.assertEqual(preset.sections(), ["preset.0", "preset.0.options"])
        self.assertEqual(preset["preset.0"]["name"], '"Web"')
        self.assertEqual(preset["preset.0"]["platform"], '"Web"')
        self.assertEqual(preset["preset.0"]["export_path"], '"../index.html"')
        self.assertEqual(preset["preset.0"]["include_filter"].count("res://ui/fonts/*/OFL.txt"), 1)
        self.assertIn("res://world/compact_chunks/*", preset["preset.0"]["exclude_filter"])
        self.assertEqual(preset["preset.0.options"]["custom_template/release"], json.dumps(str(template)))
        self.assertEqual(preset["preset.0.options"]["variant/thread_support"], "true")
        self.assertEqual(preset["preset.0.options"]["html/focus_canvas_on_start"], "false")

    def test_reuse_rejects_symlinks(self):
        (self.stage / "unsafe").symlink_to(self.native)
        with self.assertRaisesRegex(ValueError, "symlink"):
            build_stage.detach_legacy_links(self.stage)

    def test_web_title_updates_and_party_variants(self):
        staged = {}
        for rel, pairs in build_stage.WEB_REPLACEMENTS.items():
            original = (variants.ROOT / "game" / rel).read_text()
            with self.subTest(rel=rel):
                out = build_stage.web_script(rel, original)
                staged[rel] = out
                for native, browser in pairs:
                    self.assertEqual(original.count(native), 1)
                    self.assertNotIn(native, out)
                    self.assertIn(browser, out)
                    with self.assertRaisesRegex(ValueError, "expected 1"):
                        build_stage.web_script(rel, original.replace(native, "", 1))
                    with self.assertRaisesRegex(ValueError, "expected 1"):
                        build_stage.web_script(rel, original + "\n" + native)

        # Semantic invariants across WebGL-staged scripts.
        lawn = variants.patched_source((variants.ROOT / "game" / variants.LAWN.relative).read_text(), variants.LAWN)
        self.assertNotIn(": Terrain3DTextureAsset", lawn)
        for spec in (variants.DECK, variants.SNAPSHOT):
            patched = variants.patched_source((variants.ROOT / "game" / spec.relative).read_text(), spec)
            self.assertNotIn("RenderingServer.get_rendering_device(", patched)
        self.assertNotIn("\n\t_boot_preload()\n", staged["main.gd"])
        budget = re.search(r"const COVERED_STREAM_BUDGET_MS\s*:=\s*([0-9.]+)", staged["main.gd"])
        self.assertIsNotNone(budget)
        self.assertGreater(float(budget.group(1)), 24.0)
        for rel in ("games/show.gd", "games/cup/race.gd"):
            self.assertNotIn("SCREEN_SPACE_AA_FXAA", staged[rel])
        lobby = (variants.ROOT / "game/games/lobby.gd").read_text()
        self.assertNotIn("func(): if is_instance_valid(a): a.cheer(false)", lobby)
        self.assertGreaterEqual(lobby.count("a.cheer.bind(false)"), 2)
        self.assertIn('preload("res://web/web_effect_pool.gd")', staged["games/fx.gd"])
        fx_orig = (variants.ROOT / "game/games/fx.gd").read_text()
        self.assertEqual(staged["games/fx.gd"][staged["games/fx.gd"].index("func _add("):],
                         fx_orig[fx_orig.index("func _add("):])
        self.assertIn("Reload this page", staged["update/updater.gd"])

    def test_active_canopy_is_distinct_from_legacy_foliage(self):
        root = "assets/v2/foliage"
        for name in ("red_maple_medium_lod1.glb", "red_maple_medium_lod1.glb.import",
                     "red_maple_medium_impostor.png", "loblolly_pine_medium_impostor.json",
                     "willow_oak_medium_winter_impostor.json", "willow_oak_limbed_young_winter_impostor.png",
                     "southern_magnolia_medium_impostor_normal.png.import"):
            with self.subTest(name=name):
                self.assertTrue(build_stage.skip_tree_variant(root, name))
                self.assertFalse(build_stage.skip_tree_variant(root + "/canopy", name))
        self.assertTrue(build_stage.skip_tree_variant(root + "/canopy", "red_maple_young_impostor.png"))
        self.assertFalse(build_stage.skip_tree_variant(root + "/ps2", "red_maple_young_impostor.png"))
        self.assertFalse(build_stage.skip_tree_variant(root, "willow_oak_mature_impostor.json"))

    def test_model_import_cache_preserves_only_matching_settings(self):
        path = self.stage / "model.glb.import"
        requested = "[params]\nnodes/root_scale=1.0\n"
        generated = "[params]\nmesh_library/create_categories_from_hierarchy=false\nnodes/root_scale=1.0\n"
        path.write_text(generated)
        os.utime(path, times=(12345, 12345))
        cached = build_stage.previous_scene_imports(self.stage)[path.name]
        path.unlink()
        build_stage.write_import(path, requested, cached)
        self.assertEqual(path.stat().st_mtime, 12345)
        self.assertEqual(path.read_text(), generated)
        build_stage.write_import(path, requested.replace("1.0", "2.0"), cached)
        self.assertNotEqual(path.stat().st_mtime, 12345)
        self.assertEqual(path.read_text(), requested.replace("1.0", "2.0"))

    @unittest.skipUnless(os.environ.get("GODOT") or shutil.which("godot"), "needs Godot")
    def test_browser_effect_pool_and_terrain_meshes(self):
        # A tiny project with no game autoloads, imported scenes or player data.
        project = self.base / "fixture"
        (project / "web").mkdir(parents=True)
        (project / "project.godot").write_text("config_version=5\n")
        for name in ("web_terrain.gd", "browser_launch.gd", "web_effect_pool.gd"):
            shutil.copyfile(WEB / name, project / "web" / name)
        env = dict(os.environ)
        for key in ("TMUX", "TMUX_PANE", "SRS_ALLOW_DATA_WRITE"):
            env.pop(key, None)
        for area in ("DATA", "CACHE", "CONFIG", "STATE"):
            env["XDG_" + area + "_HOME"] = str(self.base / area.lower())
        result = subprocess.run([env.get("GODOT", "godot"), "--headless", "--audio-driver", "Dummy",
                                 "--path", str(project), "--script", str(Path(__file__).with_name("check_web_runtime.gd"))],
                                env=env, text=True, capture_output=True, timeout=20)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("WEB EFFECT POOL PASS", result.stdout)
        self.assertIn("WEB TERRAIN EDGES PASS", result.stdout)
        self.assertNotIn("ERROR:", result.stdout + result.stderr)

    def test_streaming_compression_round_trip_and_old_hardlinks(self):
        import brotli
        import precompress

        source = self.base / "index.pck"
        original = bytes(range(256)) * 9000
        source.write_bytes(original)
        retained = self.native.read_bytes()
        br, gz = self.base / "index.pck.br", self.base / "index.pck.gz"
        br.hardlink_to(self.native)
        gz.hardlink_to(self.native)
        sizes = precompress.compress(source)
        self.assertEqual(sizes, (len(original), gz.stat().st_size, br.stat().st_size))
        self.assertEqual(self.native.read_bytes(), retained)
        self.assertEqual(gzip.decompress(gz.read_bytes()), original)
        self.assertEqual(brotli.decompress(br.read_bytes()), original)

    def test_zero_exit_script_error_stops_export(self):
        for spec in variants.VARIANTS.values():
            if spec == variants.LAWN:
                continue  # fixture already hard-linked this copy
            target = self.stage / spec.relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((variants.ROOT / "game" / spec.relative).read_bytes())
        fake = self.base / "fake-godot"
        fake.write_text('#!/bin/sh\n[ "$3" = "$PWD/out/_stage" ] || exit 3\n'
                        '[ "$6" = "$PWD/out/index.html" ] || exit 3\n'
                        'echo "SCRIPT ERROR: Parse Error: missing type" >&2\nexit 0\n')
        fake.chmod(0o755)
        env = dict(os.environ, GD=str(fake), SRS_WEB_OUT="out")
        for key in ("TMUX", "TMUX_PANE", "SRS_WEB_TEMPLATE"):
            env.pop(key, None)
        result = subprocess.run(["bash", str(WEB / "export_web.sh"), "--skip-stage"],
                                cwd=self.base, env=env, text=True, capture_output=True, timeout=20)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("stopped due to script errors", result.stderr)
        self.assertFalse((self.stage.parent / "serve.py").exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
