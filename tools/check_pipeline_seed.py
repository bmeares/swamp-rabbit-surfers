#!/usr/bin/env python3
"""Cache installer regression tests; temporary user data and a fake Vulkan ICD.

Run: python3 tools/check_pipeline_seed.py
When available, build/b83-qa/{vulkan_core.h,godot-vulkan.h} supply exact ABI
definitions for a compiled C fixture. No physical GPU is accessed by this suite.
"""
from __future__ import annotations

import copy
import ctypes as C
import gzip
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import struct
import subprocess
import tempfile
import unittest
import warnings
import zipfile
from contextlib import redirect_stdout
from unittest import mock

from compact_release_data import stage_linux_seed

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "tools/steamdeck/seed_pipelines.py"
SPEC = importlib.util.spec_from_file_location("pipeline_seed", HELPER)
SEED = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SEED)
ENGINE = "4.8.beta3.official.c51ff06e8"
GPU = {"vendor": 4098, "device": 5695, "driver": 109056099,
       "uuid": bytes(range(16)).hex(), "abi": 8}
TARGET = "pipelines.forward_plus.amd_custom_gpu_0405_(radv_vangogh).cache"
SHADER1 = "SceneForwardClusteredShaderRD/" + "a" * 64 + "/" + "b" * 40 + ".vulkan.cache"
SHADER2 = "CanvasShaderRD/" + "c" * 64 + "/" + "d" * 40 + ".vulkan.cache"


def cache(payload: bytes = b"compiled driver pipelines" * 8, **changes) -> bytes:
    fields = dict(GPU, magic=869, size=len(payload), hash=0x12345678)
    fields.update(changes)
    return struct.pack("<IIQIII16sB3x", fields["magic"], fields["size"], fields["hash"],
                       fields["vendor"], fields["device"], fields["driver"],
                       bytes.fromhex(fields["uuid"]), fields["abi"]) + payload


def shader(payload: bytes = b"SPIRV bytecode fixture") -> bytes:
    return b"GDSC" + struct.pack("<III", 4, 1, len(payload)) + payload


class SeedTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="srs-pipeline-seed-test-")
        self.base = Path(self.temp.name)
        self.folder = self.base / "package"
        self.folder.mkdir()
        self.user = self.base / "user"
        self.user.mkdir()
        self.personal = []
        for relative in ("slot_1.json", "party_profiles.json", "renderer_override.cfg", "logs/perf.log"):
            path = self.user / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(("personal " + relative).encode())
            self.personal.append((path, path.read_bytes(), path.stat().st_mtime_ns, path.stat().st_ino))
        self.data = cache()
        self.archive = gzip.compress(self.data, mtime=0)
        self.entry = dict(GPU, renderer="forward_plus", file="seed.cache.gz", target=TARGET,
                          bytes=len(self.data), sha256=hashlib.sha256(self.data).hexdigest(),
                          compressed_sha256=hashlib.sha256(self.archive).hexdigest())
        self.manifest = {"schema": 1, "engine": ENGINE, "entries": [self.entry]}
        self.write_assets()

    def tearDown(self):
        for path, data, mtime, inode in self.personal:
            self.assertEqual(path.read_bytes(), data, "personal file contents changed")
            self.assertEqual(path.stat().st_mtime_ns, mtime, "personal file was rewritten")
            self.assertEqual(path.stat().st_ino, inode, "personal file was replaced")
        self.temp.cleanup()

    @property
    def destination(self):
        return self.user / "vulkan" / TARGET

    def write_assets(self):
        (self.folder / "manifest.json").write_text(json.dumps(self.manifest))
        (self.folder / "seed.cache.gz").write_bytes(self.archive)

    def replace_data(self, data):
        self.data = data
        self.archive = gzip.compress(data, mtime=0)
        self.entry.update(bytes=len(data), sha256=hashlib.sha256(data).hexdigest(),
                          compressed_sha256=hashlib.sha256(self.archive).hexdigest())
        self.write_assets()

    def install(self, **kwargs):
        return SEED.seed(self.folder, self.user, kwargs.get("engine", ENGINE),
                         kwargs.get("renderer", "forward_plus"), kwargs.get("hardware", [GPU]))

    def add_shaders(self, payloads=None):
        self.shaders = payloads or {SHADER1: shader(), SHADER2: shader(b"another shader")}
        archive = io.BytesIO()
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as output:
            for name, data in self.shaders.items(): output.writestr(name, data)
        self.shader_archive = archive.getvalue()
        self.manifest["shaders"] = {"file": "shaders.zip", "sha256": hashlib.sha256(self.shader_archive).hexdigest(),
                                    "entries": {name: {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()} for name,data in self.shaders.items()}}
        self.write_shader_archive()

    def write_shader_archive(self):
        self.manifest["shaders"]["sha256"] = hashlib.sha256(self.shader_archive).hexdigest()
        (self.folder / "shaders.zip").write_bytes(self.shader_archive)
        self.write_assets()

    def assert_shader_rejection(self, exception=ValueError):
        with self.assertRaises(exception): self.install()
        self.assertFalse((self.user / "shader_cache").exists(), "rejected shaders created output directories")

    def assert_clean_rejection(self, exception=ValueError):
        with self.assertRaises(exception):
            self.install()
        self.assertFalse(self.destination.exists())
        self.assertFalse((self.user / "vulkan").exists(), "rejected seed created output directories")

    def test_matching_install_is_byte_exact_and_atomic(self):
        actual_replace = Path.replace
        calls = []
        def replace(source, destination):
            calls.append((source, destination))
            self.assertEqual(source.parent, self.destination.parent)
            self.assertEqual(source.read_bytes(), self.data)
            self.assertFalse(self.destination.exists(), "destination was exposed before verification")
            return actual_replace(source, destination)
        with mock.patch.object(Path, "replace", replace), mock.patch.object(SEED.os, "fsync", wraps=os.fsync) as sync:
            self.assertEqual(self.install(), "installed matching graphics cache")
        self.assertEqual(len(calls), 1)
        sync.assert_called_once()
        self.assertEqual(self.destination.read_bytes(), self.data)
        self.assertEqual(list(self.destination.parent.iterdir()), [self.destination])

    def test_hardware_driver_uuid_and_abi_mismatches_are_noops(self):
        for field in SEED.KEYS:
            with self.subTest(field=field):
                gpu = copy.deepcopy(GPU)
                gpu[field] = "f" * 32 if field == "uuid" else gpu[field] + 1
                self.assertEqual(self.install(hardware=[gpu]), "GPU/driver mismatch")
                self.assertFalse((self.user / "vulkan").exists())
        self.assertEqual(self.install(hardware=[]), "GPU/driver mismatch")

    def test_engine_schema_renderer_and_process_abi_gates(self):
        self.assertEqual(self.install(engine="4.8.beta3.official.othercommit"), "engine mismatch")
        for renderer in ("mobile", "gl_compatibility", "vulkan", ""):
            self.assertEqual(self.install(renderer=renderer), "renderer/architecture mismatch")
        with mock.patch.object(SEED.C, "sizeof", return_value=4):
            self.assertEqual(self.install(), "renderer/architecture mismatch")
        self.manifest["schema"] = 2; self.write_assets()
        self.assertEqual(self.install(), "engine mismatch")
        self.assertFalse((self.user / "vulkan").exists())

    def test_unrelated_entry_renderer_is_skipped(self):
        self.entry["renderer"] = "mobile"; self.write_assets()
        self.assertEqual(self.install(), "GPU/driver mismatch")
        self.assertFalse((self.user / "vulkan").exists())

    def test_matching_entry_can_follow_other_hardware(self):
        other = dict(GPU, vendor=0x10DE)
        self.assertEqual(self.install(hardware=[other, GPU]), "installed matching graphics cache")

    def test_provided_compressed_and_raw_sha256_are_enforced(self):
        for key in ("compressed_sha256", "sha256"):
            with self.subTest(checksum=key):
                original = self.entry[key]
                self.entry[key] = "0" * 64; self.write_assets()
                self.assert_clean_rejection()
                self.entry[key] = original

    def test_corrupt_gzip_and_truncated_trailer_are_rejected(self):
        good = self.archive
        for archive in (b"this is not gzip", good[:-5]):
            with self.subTest(archive=archive[:10]):
                self.archive = archive
                self.entry["compressed_sha256"] = hashlib.sha256(archive).hexdigest()
                self.write_assets()
                self.assert_clean_rejection((OSError, EOFError))

    def test_decompression_is_bounded_by_advertised_size(self):
        self.entry["bytes"] -= 1; self.write_assets()
        self.assert_clean_rejection()

    def test_concatenated_gzip_cannot_append_extra_payload(self):
        self.archive += gzip.compress(b"unadvertised data", mtime=0)
        self.entry["compressed_sha256"] = hashlib.sha256(self.archive).hexdigest()
        self.write_assets(); self.assert_clean_rejection()

    def test_size_limits_reject_without_allocating_large_outputs(self):
        for size in (0, 48, -1, SEED.MAX_CACHE_BYTES + 1, 12.5, True, "1024"):
            with self.subTest(size=size):
                self.entry["bytes"] = size; self.write_assets()
                self.assert_clean_rejection()
        self.entry["bytes"] = len(self.data); self.write_assets()
        with mock.patch.object(SEED, "MAX_ARCHIVE_BYTES", len(self.archive) - 1):
            self.assert_clean_rejection()
        with mock.patch.object(SEED, "MAX_MANIFEST_BYTES", 10):
            self.assert_clean_rejection()

    def test_header_magic_length_and_hardware_are_checked_even_with_valid_sha(self):
        mutations = [{"magic": 868}, {"size": 1}, {"vendor": 2}, {"device": 2},
                     {"driver": 2}, {"uuid": "f" * 32}, {"abi": 4}]
        for changes in mutations:
            with self.subTest(changes=changes):
                self.replace_data(cache(**changes)); self.assert_clean_rejection()
        for length in (0, 16, 48):
            self.replace_data(cache()[:length]); self.assert_clean_rejection()

    def test_unsafe_source_and_destination_names_are_rejected(self):
        bad = ("", ".", "..", "../slot_1.json", "/tmp/cache", "sub/cache", "sub\\cache", "x\0y", "x\ny")
        for field in ("file", "target"):
            for value in bad:
                with self.subTest(field=field, value=value):
                    original = self.entry[field]
                    self.entry[field] = value; self.write_assets()
                    self.assert_clean_rejection()
                    self.entry[field] = original
        for target in ("slot_1.json", "pipelines.mobile.test.cache", "pipelines.forward_plus.test.json"):
            self.entry["target"] = target; self.write_assets(); self.assert_clean_rejection()

    def test_symlinked_archive_and_manifest_are_not_followed(self):
        for name in ("manifest.json", "seed.cache.gz"):
            with self.subTest(name=name):
                path = self.folder / name
                data = path.read_bytes(); path.unlink(); path.symlink_to(self.personal[0][0])
                self.assert_clean_rejection()
                path.unlink(); path.write_bytes(data)

    def test_symlinked_destination_or_cache_directory_never_touches_personal_files(self):
        self.destination.parent.mkdir()
        self.destination.symlink_to(self.personal[0][0])
        with self.assertRaisesRegex(ValueError, "unsafe"):
            self.install()
        self.assertTrue(self.destination.is_symlink())
        self.destination.unlink(); self.destination.parent.rmdir()
        (self.user / "vulkan").symlink_to(self.base)
        with self.assertRaisesRegex(ValueError, "unsafe"):
            self.install()
        self.assertFalse((self.base / TARGET).exists())

    def test_matching_larger_existing_cache_is_never_rewritten(self):
        existing = cache(b"user compiled extra PSOs" * 100)
        self.destination.parent.mkdir(); self.destination.write_bytes(existing)
        info = self.destination.stat()
        # Valid headers use a48-byte prefix read, not a full large-cache copy.
        original_open = Path.open
        reads = []
        class Reader:
            def __init__(self, wrapped): self.wrapped = wrapped
            def __enter__(self): self.wrapped.__enter__(); return self
            def __exit__(self, *args): return self.wrapped.__exit__(*args)
            def fileno(self): return self.wrapped.fileno()
            def read(self, count=-1): reads.append(count); return self.wrapped.read(count)
        def open_file(path, *args, **kwargs):
            opened = original_open(path, *args, **kwargs)
            return Reader(opened) if path == self.destination else opened
        (self.folder / "seed.cache.gz").unlink()  # Fast no-op never needs the archive.
        with mock.patch.object(Path, "open", open_file):
            self.assertEqual(self.install(), "existing compatible cache kept")
        self.assertEqual(reads, [48])
        self.assertEqual(self.destination.read_bytes(), existing)
        self.assertEqual(self.destination.stat().st_mtime_ns, info.st_mtime_ns)
        self.assertEqual(self.destination.stat().st_ino, info.st_ino)

    def test_invalid_header_or_mismatched_old_cache_is_replaced(self):
        self.destination.parent.mkdir()
        for old in (b"broken", cache(magic=1), cache(size=1), cache(driver=7), cache(abi=4)):
            with self.subTest(old=old[:20]):
                self.destination.write_bytes(old)
                self.assertEqual(self.install(), "installed matching graphics cache")
                self.assertEqual(self.destination.read_bytes(), self.data)

    def test_payload_integrity_of_existing_compatible_header_remains_godots_job(self):
        # No expensive Python Murmur3 on every launch. The engine validates
        # user-expanded payloads; preserving them is explicitly intentional.
        self.destination.parent.mkdir(); self.destination.write_bytes(cache(hash=0))
        before = self.destination.read_bytes()
        self.assertEqual(self.install(), "existing compatible cache kept")
        self.assertEqual(self.destination.read_bytes(), before)

    def test_replace_failure_preserves_old_cache_and_cleans_temporary(self):
        self.destination.parent.mkdir(); self.destination.write_bytes(b"old invalid cache")
        with mock.patch.object(Path, "replace", side_effect=OSError("interrupted install")):
            with self.assertRaises(OSError): self.install()
        self.assertEqual(self.destination.read_bytes(), b"old invalid cache")
        self.assertEqual(list(self.destination.parent.iterdir()), [self.destination])

    def test_fsync_failure_never_exposes_unverified_or_partial_output(self):
        with mock.patch.object(SEED.os, "fsync", side_effect=OSError("disk full")):
            with self.assertRaises(OSError): self.install()
        self.assertFalse(self.destination.exists())
        self.assertEqual(list(self.destination.parent.iterdir()), [])

    def test_simultaneous_larger_cache_is_preserved_and_temp_cleaned(self):
        larger = cache(b"another launch populated more pipelines" * 100)
        def concurrent_install(_fd): self.destination.write_bytes(larger)
        with mock.patch.object(SEED.os, "fsync", concurrent_install), mock.patch.object(Path, "replace") as replace:
            self.assertEqual(self.install(), "existing compatible cache kept")
        replace.assert_not_called()
        self.assertEqual(self.destination.read_bytes(), larger)
        self.assertEqual(list(self.destination.parent.iterdir()), [self.destination])

    def test_real_shipped_seed_checksums_header_and_install(self):
        shipped = ROOT / "assets-src/cache/steamdeck"
        if not (shipped / "manifest.json").exists(): self.skipTest("optional shipped asset unavailable")
        manifest = json.loads((shipped / "manifest.json").read_text())
        entry = manifest["entries"][0]
        self.assertTrue(SEED.seed(shipped, self.user, manifest["engine"], "forward_plus", [entry]).startswith("installed matching graphics cache"))
        installed = (self.user / "vulkan" / entry["target"]).read_bytes()
        self.assertEqual(len(installed), entry["bytes"])
        self.assertEqual(hashlib.sha256(installed).hexdigest(), entry["sha256"])
        self.assertTrue(SEED.matches(SEED.cache_header(installed), entry))
        for name, spec in manifest.get("shaders", {}).get("entries", {}).items():
            content = (self.user / "shader_cache" / name).read_bytes()
            self.assertEqual(len(content), spec["bytes"])
            self.assertEqual(hashlib.sha256(content).hexdigest(), spec["sha256"])
            SEED._shader_header(content)

    def pack_seed(self):
        self.add_shaders()
        # Minimal standalone PCK with the same relative file offsets as Godot.
        game = self.base / "game"
        folder = game / "Steam/pipeline_cache"
        folder.mkdir(parents=True)
        (folder / "shaders.zip").write_bytes(b"left by previous staging")
        data = bytearray()
        index = bytearray()
        for name, payload in (("manifest.json", (self.folder / "manifest.json").read_bytes()),
                              ("pipelines.bin", self.archive), ("shaders.bin", self.shader_archive)):
            path = ("data/deck_graphics/" + name).encode()
            index.extend(struct.pack("<I", len(path)) + path)
            index.extend(struct.pack("<QQ16sI", len(data), len(payload), hashlib.md5(payload).digest(), 0))
            data.extend(payload)
        header = struct.pack("<4sIIIIIQQ64x", b"GDPC", 3, 4, 8, 0, 0, 104, 104 + len(data))
        pack = game / "swamp_rabbit_surfers.pck"
        pack.write_bytes(header + data + struct.pack("<I", 3) + index)
        stage_linux_seed(game)
        self.assertEqual(list(folder.iterdir()), [folder / "pack.json"])
        self.assertTrue((game / "Steam/seed_pipelines.py").is_file())
        return pack

    def test_full_pack_then_thin_launcher_download_and_warm_start(self):
        pack = self.pack_seed()
        game = pack.parent
        seed = SEED.PackedSeed.find(game, self.user)
        self.assertEqual(SEED._read_asset(seed, "seed.cache.gz", SEED.MAX_ARCHIVE_BYTES), self.archive)
        update = self.user / "updates7" / (hashlib.sha256(pack.read_bytes()).hexdigest() + ".pck")
        update.parent.mkdir()
        pending = pack.rename(self.base / "pending")
        pack.write_bytes(b"small launcher")
        self.assertIsNone(SEED.PackedSeed.find(game, self.user))
        pending.rename(update)
        seed = SEED.PackedSeed.find(game, self.user)
        self.assertEqual(seed.path, update)
        self.assertEqual(SEED.seed(seed, self.user, ENGINE, "forward_plus", [GPU]), "installed matching graphics cache; shaders=2")
        self.assertEqual(self.destination.read_bytes(), self.data)
        for name, data in self.shaders.items():
            self.assertEqual((self.user / "shader_cache" / name).read_bytes(), data)
        # A warm start must not read either large payload.
        seed.files = {"manifest.json": seed.files["manifest.json"]}
        self.assertEqual(SEED.seed(seed, self.user, ENGINE, "forward_plus", [GPU]), "existing compatible cache kept")

    def test_packed_seed_rejects_bad_ranges_and_corruption(self):
        pack = self.pack_seed()
        seed = SEED.PackedSeed.find(pack.parent, self.user)
        offset, size, digest = seed.files["seed.cache.gz"]
        for start, length in ((offset, SEED.MAX_ARCHIVE_BYTES + 1), (-1, size), (offset + 1, size)):
            seed.files["seed.cache.gz"] = [start, length, digest]
            with self.assertRaises(ValueError):
                SEED.seed(seed, self.user, ENGINE, "forward_plus", [GPU])
        self.assertFalse(self.destination.exists())
        self.assertFalse((self.user / "shader_cache").exists())

    def test_cli_optional_failure_uses_successful_normal_fallback(self):
        package = self.base / "game"; asset = package / "Steam/pipeline_cache"
        asset.mkdir(parents=True); (asset / "manifest.json").write_text("{}")
        output = io.StringIO()
        with mock.patch("sys.argv", [str(HELPER), "--game-dir", str(package), "--renderer", "forward_plus"]), mock.patch("subprocess.run", side_effect=subprocess.TimeoutExpired("engine", 3)), redirect_stdout(output):
            runpy.run_path(str(HELPER), run_name="__main__")
        self.assertIn("normal compilation", output.getvalue())
        self.assertFalse((self.user / "vulkan").exists())

    def test_shaders_install_verified_files_atomically(self):
        self.add_shaders()
        original_link = os.link
        published = []
        def link(source, destination):
            self.assertFalse(destination.exists())
            self.assertEqual(source.read_bytes(), self.shaders[str(destination.relative_to(self.user / "shader_cache"))])
            published.append(destination)
            return original_link(source, destination)
        with mock.patch.object(SEED.os, "link", link):
            self.assertEqual(self.install(), "installed matching graphics cache; shaders=2")
        self.assertEqual(len(published), 2)
        for name, data in self.shaders.items(): self.assertEqual((self.user / "shader_cache" / name).read_bytes(), data)
        self.assertEqual(list(self.user.rglob(".greenville-seed-*")), [])

    def test_shader_engine_hardware_and_renderer_gates_precede_install(self):
        self.add_shaders()
        self.assertEqual(self.install(engine="other engine"), "engine mismatch")
        self.assertEqual(self.install(hardware=[dict(GPU, driver=GPU["driver"]+1)]), "GPU/driver mismatch")
        self.assertEqual(self.install(renderer="mobile"), "renderer/architecture mismatch")
        self.assertFalse((self.user / "shader_cache").exists())

    def test_all_existing_shaders_keep_bytes_without_reading_archive(self):
        self.add_shaders()
        self.destination.parent.mkdir(); self.destination.write_bytes(self.data)
        before = {}
        for name in self.shaders:
            path = self.user / "shader_cache" / name; path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"user-generated shader cache, keep even when different")
            before[path] = (path.read_bytes(), path.stat().st_mtime_ns, path.stat().st_ino)
        (self.folder / "seed.cache.gz").unlink(); (self.folder / "shaders.zip").unlink()
        self.assertEqual(self.install(), "existing compatible cache kept")
        for path, (data,mtime,inode) in before.items():
            self.assertEqual((path.read_bytes(),path.stat().st_mtime_ns,path.stat().st_ino), (data,mtime,inode))

    def test_shader_install_fills_only_missing_entries(self):
        self.add_shaders()
        existing = self.user / "shader_cache" / SHADER1; existing.parent.mkdir(parents=True)
        existing.write_bytes(b"already compiled locally")
        self.assertEqual(self.install(), "installed matching graphics cache; shaders=1")
        self.assertEqual(existing.read_bytes(), b"already compiled locally")
        self.assertEqual((self.user / "shader_cache" / SHADER2).read_bytes(), self.shaders[SHADER2])

    def test_shader_archive_and_entry_checksums_reject_before_any_shader_writes(self):
        self.add_shaders()
        self.manifest["shaders"]["sha256"] = "0" * 64; self.write_assets()
        self.assert_shader_rejection()
        self.write_shader_archive()
        self.manifest["shaders"]["entries"][SHADER2]["sha256"] = "0" * 64; self.write_assets()
        self.assert_shader_rejection()

    def test_shader_gdsc_version_and_variant_bounds_are_validated(self):
        bad = [b"BAD!" + shader()[4:], b"GDSC"+struct.pack("<I",5)+shader()[8:],
               b"GDSC"+struct.pack("<II",4,0), b"GDSC"+struct.pack("<II",4,4097),
               b"GDSC"+struct.pack("<II",4,1), b"GDSC"+struct.pack("<III",4,1,1000)+b"short",
               shader()+b"unparsed data"]
        for data in bad:
            with self.subTest(data=data[:20]):
                self.add_shaders({SHADER1:data}); self.assert_shader_rejection()

    def test_shader_archive_paths_and_content_addressed_names_are_strict(self):
        bad = ["../slot_1.json", "/tmp/cache", SHADER1.replace("/", "\\"), "shader_cache/"+SHADER1,
               SHADER1.replace("a"*64,"a"*63), SHADER1.replace("b"*40,"b"*39),
               SHADER1.replace("vulkan.cache","d3d12.cache"), SHADER1.replace("a"*64,"A"*64)]
        for name in bad:
            with self.subTest(name=name):
                self.add_shaders({name:shader()}); self.assert_shader_rejection()
        self.add_shaders(); self.manifest["shaders"]["file"] = "../slot_1.json"; self.write_assets()
        self.assert_shader_rejection()

    def test_shader_sizes_and_zip_payload_must_match_manifest(self):
        for size in (0, 11, -1, SEED.MAX_SHADER_BYTES+1, True, "48"):
            with self.subTest(size=size):
                self.add_shaders(); self.manifest["shaders"]["entries"][SHADER1]["bytes"] = size; self.write_assets()
                self.assert_shader_rejection()
        self.add_shaders(); self.manifest["shaders"]["entries"][SHADER1]["bytes"] += 1; self.write_assets()
        self.assert_shader_rejection()
        self.add_shaders()
        with mock.patch.object(SEED, "MAX_ARCHIVE_BYTES", len(self.shader_archive)-1): self.assert_shader_rejection()
        self.destination.parent.mkdir(exist_ok=True); self.destination.write_bytes(self.data)
        with mock.patch.object(SEED, "MAX_CACHE_BYTES", sum(len(data) for data in self.shaders.values())-1): self.assert_shader_rejection()

    def test_shader_zip_extra_duplicate_and_symlink_records_are_rejected(self):
        for kind in ("extra", "duplicate", "symlink", "directory"):
            with self.subTest(kind=kind):
                self.add_shaders({SHADER1:shader()})
                buf = io.BytesIO()
                with warnings.catch_warnings(), zipfile.ZipFile(buf,"w") as archive:
                    warnings.simplefilter("ignore", UserWarning)
                    info = zipfile.ZipInfo(SHADER1)
                    if kind == "symlink": info.external_attr = 0o120777 << 16
                    if kind == "directory": info.external_attr = 0o040755 << 16
                    archive.writestr(info, self.shaders[SHADER1])
                    if kind in ("extra", "duplicate"): archive.writestr("unlisted.cache" if kind=="extra" else SHADER1,shader())
                self.shader_archive = buf.getvalue(); self.write_shader_archive(); self.assert_shader_rejection()

    def test_shader_zip_crc_and_invalid_zip_are_rejected(self):
        self.add_shaders()
        blob = bytearray(self.shader_archive)
        offset = blob.index(b"PK\x01\x02") + 16
        blob[offset] ^= 1
        self.shader_archive = bytes(blob); self.write_shader_archive()
        self.assert_shader_rejection(zipfile.BadZipFile)
        self.shader_archive = b"invalid ZIP"; self.write_shader_archive()
        self.assert_shader_rejection(zipfile.BadZipFile)

    def test_shader_symlink_parents_and_destination_do_not_touch_other_files(self):
        self.add_shaders({SHADER1:shader()})
        path = self.user / "shader_cache" / SHADER1
        for parent in (self.user/"shader_cache", path.parent.parent, path.parent):
            with self.subTest(parent=parent):
                parent.parent.mkdir(parents=True,exist_ok=True); parent.symlink_to(self.base)
                with self.assertRaisesRegex(ValueError,"unsafe"): self.install()
                parent.unlink()
        path.parent.mkdir(parents=True,exist_ok=True); path.symlink_to(self.personal[0][0])
        with self.assertRaisesRegex(ValueError,"unsafe"): self.install()
        self.assertTrue(path.is_symlink())

    def test_simultaneous_shader_generation_is_not_overwritten(self):
        self.add_shaders({SHADER1:shader()})
        destination = self.user / "shader_cache" / SHADER1
        def simultaneous(_source, target):
            target.write_bytes(b"concurrent engine shader result")
            raise FileExistsError("created while seed was verified")
        with mock.patch.object(SEED.os,"link",simultaneous): self.assertEqual(self.install(),"installed matching graphics cache")
        self.assertEqual(destination.read_bytes(),b"concurrent engine shader result")
        self.assertEqual(list(self.user.rglob(".greenville-seed-*")),[])

    def test_shader_publish_failure_cleans_temporary_files(self):
        self.add_shaders({SHADER1:shader()})
        with mock.patch.object(SEED.os,"link",side_effect=OSError("unsupported filesystem")):
            with self.assertRaises(OSError): self.install()
        self.assertFalse((self.user/"shader_cache"/SHADER1).exists())
        self.assertEqual(list(self.user.rglob(".greenville-seed-*")),[])


class VulkanABITests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        headers = ROOT / "build/b83-qa"
        if not shutil.which("c++") or not (headers / "vulkan_core.h").exists() or not (headers / "godot-vulkan.h").exists():
            raise unittest.SkipTest("exact downloaded engine/Vulkan headers or C++ compiler unavailable")
        vk = (headers / "vulkan_core.h").read_text()
        godot = (headers / "godot-vulkan.h").read_text()
        names = ["VkApplicationInfo", "VkInstanceCreateInfo", "VkPhysicalDeviceLimits", "VkPhysicalDeviceSparseProperties", "VkPhysicalDeviceProperties"]
        definitions = "\n".join(re.search(r"typedef struct " + name + r"\s*\{.*?\}\s*" + name + ";", vk, re.S).group() for name in names)
        godot_header = re.search(r"struct PipelineCacheHeader\s*\{.*?^\s*\};", godot, re.S | re.M).group()
        code = r'''
#include <cstdint>
#include <cstddef>
#include <cstring>
typedef uint32_t VkInstanceCreateFlags, VkSampleCountFlags, VkBool32;
typedef int32_t VkStructureType, VkPhysicalDeviceType;
typedef uint64_t VkDeviceSize;
#define VK_MAX_PHYSICAL_DEVICE_NAME_SIZE 256
#define VK_UUID_SIZE 16
''' + definitions + "\n" + godot_header + r'''
static int mode = 0, destroyed = 0, properties_calls = 0;
extern "C" {
void set_mode(int value) { mode=value; destroyed=0; properties_calls=0; }
int destroy_count() { return destroyed; }
int property_count() { return properties_calls; }
size_t abi_value(int field) {
 switch(field) {
  case 0: return sizeof(VkApplicationInfo);
  case 1: return offsetof(VkApplicationInfo,pApplicationName);
  case 2: return offsetof(VkApplicationInfo,apiVersion);
  case 3: return sizeof(VkInstanceCreateInfo);
  case 4: return offsetof(VkInstanceCreateInfo,pApplicationInfo);
  case 5: return offsetof(VkInstanceCreateInfo,ppEnabledExtensionNames);
  case 6: return sizeof(VkPhysicalDeviceProperties);
  case 7: return offsetof(VkPhysicalDeviceProperties,driverVersion);
  case 8: return offsetof(VkPhysicalDeviceProperties,deviceName);
  case 9: return offsetof(VkPhysicalDeviceProperties,pipelineCacheUUID);
  case 10: return sizeof(PipelineCacheHeader);
  case 11: return offsetof(PipelineCacheHeader,uuid);
  case 12: return offsetof(PipelineCacheHeader,driver_abi);
 }
 return 0;
}
int32_t vkCreateInstance(const VkInstanceCreateInfo* info, void*, void** out) {
 if(mode==1) return -3;
 if(info->sType!=1 || info->pNext || info->flags || info->enabledLayerCount || info->enabledExtensionCount) return -8;
 const auto* app=info->pApplicationInfo;
 if(!app || app->sType!=0 || app->pNext || app->apiVersion!=(1<<22) || strcmp(app->pEngineName,"Godot")) return -9;
 *out=reinterpret_cast<void*>(0x1111); return 0;
}
int32_t vkEnumeratePhysicalDevices(void*, uint32_t* count, void** out) {
 if(mode==2) return -3;
 if(!out) { *count=mode==3?33:2; return 0; }
 if(mode==4) return 1;
 if(mode==6) { *count=0; return 0; }
 out[0]=reinterpret_cast<void*>(0x2222); *count=mode==5?1:2;
 if(*count>1) out[1]=reinterpret_cast<void*>(0x3333);
 return 0;
}
void vkGetPhysicalDeviceProperties(void* device, VkPhysicalDeviceProperties* out) {
 ++properties_calls;
 memset(out,0,sizeof(*out));
 out->apiVersion=1<<22; out->driverVersion=109056099; out->vendorID=4098;
 out->deviceID=device==reinterpret_cast<void*>(0x2222)?5695:1234;
 strcpy(out->deviceName,"C ABI fixture GPU");
 for(int i=0;i<16;++i) out->pipelineCacheUUID[i]=i;
 out->limits.nonCoherentAtomSize=4096;
 out->sparseProperties.residencyNonResidentStrict=1;
}
void vkDestroyInstance(void*, void*) { ++destroyed; }
}
'''
        cls.temp = tempfile.TemporaryDirectory(prefix="srs-vulkan-abi-test-")
        source = Path(cls.temp.name) / "fixture.cpp"; source.write_text(code)
        shared = source.with_suffix(".so")
        subprocess.run(["c++", "-std=c++17", "-O2", "-shared", "-fPIC", str(source), "-o", str(shared)], check=True, capture_output=True, timeout=15)
        cls.lib = C.CDLL(str(shared))
        cls.lib.abi_value.argtypes = [C.c_int]; cls.lib.abi_value.restype = C.c_size_t

    @classmethod
    def tearDownClass(cls): cls.temp.cleanup()

    def test_ctypes_layout_matches_exact_vulkan_headers(self):
        expected = [C.sizeof(SEED.ApplicationInfo), SEED.ApplicationInfo.name.offset, SEED.ApplicationInfo.apiVersion.offset,
                    C.sizeof(SEED.InstanceInfo), SEED.InstanceInfo.application.offset, SEED.InstanceInfo.extensions.offset]
        self.assertEqual([self.lib.abi_value(i) for i in range(6)], expected)
        self.assertLessEqual(self.lib.abi_value(6), C.sizeof(C.c_uint64 * 512))
        self.assertEqual([self.lib.abi_value(i) for i in range(7, 13)], [4,20,276,48,28,44])

    def test_real_ctypes_calls_decode_full_c_struct_and_destroy_instance(self):
        self.lib.set_mode(0)
        with mock.patch.object(SEED.C, "CDLL", return_value=self.lib): result = SEED.devices()
        self.assertEqual(len(result), 2)
        self.assertTrue(SEED.matches(result[0], GPU))
        self.assertEqual(result[0]["name"], "C ABI fixture GPU")
        self.assertEqual(result[1]["device"], 1234)
        self.assertEqual(self.lib.destroy_count(), 1)
        self.assertEqual(self.lib.property_count(), 2)

    def test_enumeration_shrink_uses_returned_count_not_null_tail(self):
        self.lib.set_mode(5)
        with mock.patch.object(SEED.C, "CDLL", return_value=self.lib): result = SEED.devices()
        self.assertEqual(len(result), 1)
        self.assertEqual(self.lib.property_count(), 1)
        self.assertEqual(self.lib.destroy_count(), 1)

    def test_query_failures_reject_and_release_created_instance(self):
        for mode in (1,2,3,4,6):
            with self.subTest(mode=mode):
                self.lib.set_mode(mode)
                with mock.patch.object(SEED.C, "CDLL", return_value=self.lib): self.assertEqual(SEED.devices(), [])
                self.assertEqual(self.lib.destroy_count(), 0 if mode==1 else 1)
                self.assertEqual(self.lib.property_count(), 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
