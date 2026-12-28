#!/usr/bin/env python3
"""Check the December model inventory, including on a source-only checkout.

Run python3 tools/check_december_manifest.py. The full art check is
python3 assets-src/december_manifest.py and requires the generated files.
"""
import json
import sys
import tempfile
import unittest
from collections import Counter
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "assets-src"))
import december_manifest as manifest


def load(relative):
    return json.loads((ROOT / relative).read_text(encoding="utf-8"))


class DecemberManifestTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.models = manifest.models()
        cls.rows = load(manifest.MANIFEST)

    def test_reviewed_rows(self):
        self.assertEqual(Counter(key.split("/")[0] for key in self.models),
                         {"games": 25, "content": 6, "v3": 71, "landmarks": 51})
        self.assertNotIn("landmarks/falls_park", self.models)
        for key, (asset, source, _) in self.models.items():
            with self.subTest(key=key):
                row = self.rows[key]
                self.assertEqual((row["asset"], row["source"]), (asset, source))
                self.assertRegex(source, r"^assets-src/[a-z0-9_/]+\.py$")
                self.assertTrue((ROOT / source).is_file())
                self.assertRegex(row["sha256"], r"^[0-9a-f]{64}$")
                self.assertGreater(row["bytes"], 0)
                self.assertGreater(row["triangles"], 0)
                self.assertGreaterEqual(row["collision_triangles"], 0)
                for texture in row["textures"].values():
                    self.assertEqual(Path(texture["file"]).parent, Path(asset).parent)
                    self.assertRegex(texture["sha256"], r"^[0-9a-f]{64}$")
                    self.assertEqual(len(texture["size"]), 2)
                    self.assertGreater(min(texture["size"]), 0)

    def test_native_catalogs_and_imports(self):
        imports = {f.with_suffix("").relative_to(ROOT).as_posix()
                   for folder in ("game/games/art", "game/content")
                   for f in (ROOT / folder).rglob("*.glb.import")}
        assets = {self.rows[key]["asset"] for key in self.models}
        self.assertEqual(imports, {p for p in assets if p.startswith(("game/games/", "game/content/"))})
        buildings = load("game/data/december_buildings.json")["buildings"].values()
        named = {row[lod].replace("res://", "game/") for row in buildings
                 if not row["id"].startswith("dt_") for lod in ("near", "far")}
        self.assertEqual(named, {p for p in assets if Path(p).parent.as_posix() == "game/assets/v3/december"})
        shops = load("game/assets/v3/north/north_shops.json")["shops"]
        self.assertEqual({s["model"] for s in shops}, {Path(p).stem for p in assets if "/north/shop_" in p})
        for hero in load("game/data/v3_hero_facades.json")["entries"]:
            if hero.get("court_square"):
                row = self.rows["v3/heroes/" + hero["id"]]
                self.assertEqual((row["asset"], row["bytes"], row["triangles"]),
                                 (hero["model"].replace("res://", "game/"), hero["bytes"], hero["triangles"]))

    def test_installed_outputs(self):
        available = {key: spec for key, spec in self.models.items() if (ROOT / spec[0]).is_file()}
        self.assertIn("v3/falls_core", available)  # This GLB is tracked even in the source-only tree.
        self.assertEqual(manifest.audit(ROOT, available), [])

    def test_refresh_preserves_notes_and_unrelated_rows(self):
        key = "v3/falls_core"
        asset, source, _ = self.models[key]
        selected = {key: self.models[key]}
        before = {key: {"asset": asset, "metadata": {"notes": "keep"}, "textures": {"old": {}}},
                  "other": {"notes": "untouched"}}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "manifest.json"
            original = json.dumps(before)
            path.write_text(original)
            with mock.patch.object(manifest, "MANIFEST", path):
                self.assertEqual(manifest.audit(ROOT, selected), [key])
                self.assertEqual(path.read_text(), original)
                with self.assertRaisesRegex(ValueError, "generator"):
                    manifest.audit(ROOT, {**selected, "next": (asset, source, "wrong writer")}, write=True)
                self.assertEqual(path.read_text(), original)
                self.assertEqual(manifest.audit(ROOT, selected, write=True), [key])
                expected = dict(self.rows[key], metadata=before[key]["metadata"])
                self.assertEqual(json.loads(path.read_text()), {**before, key: expected})
                updated = path.read_bytes()
                self.assertEqual(manifest.audit(ROOT, selected, write=True), [])
                self.assertEqual(path.read_bytes(), updated)

    def test_malformed_glb_cannot_supply_counts(self):
        asset, _, writer = self.models["v3/falls_core"]
        data = (ROOT / asset).read_bytes()
        with self.assertRaisesRegex(ValueError, "GLB header"):
            manifest.glb_document(data[:-4], writer)
        doc = manifest.glb_document(data, writer)
        index = doc["meshes"][0]["primitives"][0]["indices"]
        doc["accessors"][index]["count"] = 3 * len(data)
        with self.assertRaisesRegex(ValueError, "index buffer"):
            manifest.triangles(doc)

    def test_collision_suffix_is_on_the_node(self):
        doc = {"nodes": [{"mesh": 0}, {"mesh": 0, "name": "wall-colonly"},
                         {"mesh": 0, "name": "post-convcolonly"}, {"name": "marker"}],
               "meshes": [{"name": "geometry", "primitives": [{"attributes": {"POSITION": 0}}]}],
               "accessors": [{"count": 6}]}
        self.assertEqual(manifest.triangles(doc), (2, 4))
        doc["accessors"][0]["count"] = 7
        with self.assertRaisesRegex(ValueError, "triangle list"):
            manifest.triangles(doc)

    def test_only_local_maps(self):
        for uri in ("../other_coat.png", "/other_coat.png", "https://example.org/other_coat.png", ""):
            with self.subTest(uri=uri), self.assertRaisesRegex(ValueError, "local PNG"):
                manifest.textures(ROOT, "game/model.glb", {"images": [{"uri": uri}]}, {})


if __name__ == "__main__":
    unittest.main()
