#!/usr/bin/env python3
"""Install shipped Vulkan PSOs only for their exact engine, GPU and driver.

Runs before Godot starts. Existing compatible caches are left untouched. A
missing/mismatched seed is optional: normal Godot compilation remains available.
Only derived graphics caches are written; settings and saves are never opened.
"""
from __future__ import annotations

import argparse
import ctypes as C
import gzip
import hashlib
import io
import json
import os
from pathlib import Path
import re
import stat
import struct
import subprocess
import tempfile
import zipfile

MAX_CACHE_BYTES = 64 * 1024 * 1024
MAX_ARCHIVE_BYTES = 64 * 1024 * 1024
MAX_MANIFEST_BYTES = 256 * 1024
MAX_SHADER_BYTES = 16 * 1024 * 1024


class ApplicationInfo(C.Structure):
    _fields_ = [("sType", C.c_uint32), ("pNext", C.c_void_p),
                ("name", C.c_char_p), ("version", C.c_uint32),
                ("engine", C.c_char_p), ("engineVersion", C.c_uint32),
                ("apiVersion", C.c_uint32)]


class InstanceInfo(C.Structure):
    _fields_ = [("sType", C.c_uint32), ("pNext", C.c_void_p),
                ("flags", C.c_uint32), ("application", C.POINTER(ApplicationInfo)),
                ("layerCount", C.c_uint32), ("layers", C.c_void_p),
                ("extensionCount", C.c_uint32), ("extensions", C.c_void_p)]


def devices() -> list[dict]:
    """Query properties without creating a GPU device, surface or window."""
    vk = C.CDLL("libvulkan.so.1")
    vk.vkCreateInstance.argtypes = [C.POINTER(InstanceInfo), C.c_void_p, C.POINTER(C.c_void_p)]
    vk.vkCreateInstance.restype = C.c_int32
    vk.vkEnumeratePhysicalDevices.argtypes = [C.c_void_p, C.POINTER(C.c_uint32), C.POINTER(C.c_void_p)]
    vk.vkEnumeratePhysicalDevices.restype = C.c_int32
    vk.vkGetPhysicalDeviceProperties.argtypes = [C.c_void_p, C.c_void_p]
    vk.vkGetPhysicalDeviceProperties.restype = None
    vk.vkDestroyInstance.argtypes = [C.c_void_p, C.c_void_p]
    vk.vkDestroyInstance.restype = None
    app = ApplicationInfo(0, None, b"Greenville graphics cache", 0, b"Godot", 0, 1 << 22)
    info = InstanceInfo(1, None, 0, C.pointer(app), 0, None, 0, None)
    instance = C.c_void_p()
    if vk.vkCreateInstance(C.byref(info), None, C.byref(instance)) != 0:
        return []
    try:
        count = C.c_uint32()
        if vk.vkEnumeratePhysicalDevices(instance, C.byref(count), None) != 0 or not 0 < count.value <= 32:
            return []
        physical = (C.c_void_p * count.value)()
        if vk.vkEnumeratePhysicalDevices(instance, C.byref(count), physical) != 0 or not 0 < count.value <= len(physical):
            return []
        result = []
        for device in physical[:count.value]:
            # The stable Vulkan 1.0 properties prefix ends at byte292; reserve
            # ample aligned storage for the complete limits/properties struct.
            storage = (C.c_uint64 * 512)()
            vk.vkGetPhysicalDeviceProperties(device, storage)
            raw = bytes(storage)
            _, driver, vendor, device_id, _ = struct.unpack_from("<5I", raw)
            result.append({"vendor": vendor, "device": device_id, "driver": driver,
                           "uuid": raw[276:292].hex(), "abi": C.sizeof(C.c_void_p),
                           "name": raw[20:276].split(b"\0", 1)[0].decode("utf-8", "replace")})
        return result
    finally:
        vk.vkDestroyInstance(instance, None)


def cache_header(data: bytes, file_size: int | None = None) -> dict:
    # Godot4.8 PipelineCacheHeader (x86_64): uint32 magic,size; uint64 hash;
    # uint32 vendor,device,driver; uint8 uuid[16],abi; trailing padding.
    total = len(data) if file_size is None else file_size
    if len(data) < 48 or total <= 48:
        raise ValueError("short pipeline cache")
    magic, size, _hash, vendor, device, driver = struct.unpack_from("<IIQIII", data)
    if magic != 869 or size != total - 48:
        raise ValueError("invalid pipeline cache header")
    return {"vendor": vendor, "device": device, "driver": driver,
            "uuid": data[28:44].hex(), "abi": data[44]}


KEYS = ("vendor", "device", "driver", "uuid", "abi")


def matches(a: dict, b: dict) -> bool:
    return all(a.get(k) == b.get(k) for k in KEYS)


def _read_bounded(path: Path, maximum: int) -> bytes:
    if path.is_symlink() or not path.is_file():
        raise ValueError("invalid cache source")
    with path.open("rb") as source:
        data = source.read(maximum + 1)
    if len(data) > maximum:
        raise ValueError("cache source exceeds size limit")
    return data


class PackedSeed:
    """Read only the three pinned byte ranges from this launcher's content PCK."""

    def __init__(self, path: Path, files: dict):
        self.path = path
        self.files = files

    @classmethod
    def find(cls, game_dir: Path, user: Path):
        folder = game_dir / "Steam/pipeline_cache"
        index = folder / "pack.json"
        if not index.exists():
            return folder if (folder / "manifest.json").is_file() else None
        book = json.loads(_read_bounded(index, MAX_MANIFEST_BYTES))
        digest = book["sha256"]
        if not re.fullmatch(r"[0-9a-f]{64}", digest):
            raise ValueError("invalid content pack name")
        # Before the first download only the small installer is here. On
        # reopen ABI 7 has stored the verified pack under its SHA-256 name.
        # Later releases bring their own in-game installer (deck_graphics.gd).
        for path in (user / "updates7" / (digest + ".pck"), game_dir / "swamp_rabbit_surfers.pck"):
            if not path.is_symlink() and path.is_file() and path.stat().st_size == book["bytes"]:
                return cls(path, book["files"])
        return None


def _read_asset(folder: Path | PackedSeed, name: str, maximum: int) -> bytes:
    if isinstance(folder, Path):
        return _read_bounded(folder / name, maximum)
    offset, size, digest = folder.files[name]
    if type(offset) is not int or offset < 0 or type(size) is not int or not 0 < size <= maximum:
        raise ValueError("invalid packed cache range")
    with folder.path.open("rb") as source:
        source.seek(offset)
        data = source.read(size)
    if len(data) != size or hashlib.sha256(data).hexdigest() != digest:
        raise ValueError("packed cache checksum mismatch")
    return data


def _leaf(name: str) -> bool:
    return (isinstance(name, str) and bool(name) and name not in (".", "..")
            and Path(name).name == name and not any(c in name for c in "/\\")
            and all(ord(c) >= 32 and ord(c) != 127 for c in name))


def _existing_compatible(destination: Path, entry: dict) -> bool:
    if destination.parent.is_symlink() or destination.is_symlink():
        raise ValueError("unsafe cache destination")
    if not destination.exists():
        return False
    if not destination.is_file():
        raise ValueError("invalid cache destination")
    # Growing user caches need not match the shipped seed's SHA256. Read only
    # their fixed header; Godot validates their full Murmur3 payload integrity
    # itself. A corrupt payload with a valid header falls back to compilation.
    with destination.open("rb") as source:
        total = os.fstat(source.fileno()).st_size
        prefix = source.read(48)
    try:
        return matches(cache_header(prefix, total), entry)
    except ValueError:
        return False


def _shader_destination(user: Path, name: str) -> Path:
    # These content-addressed paths mirror ShaderRD::_get_cache_file_relative_path.
    if not isinstance(name, str) or re.fullmatch(r"[A-Za-z0-9_]+/[0-9a-f]{64}/[0-9a-f]{40}\.vulkan\.cache", name) is None:
        raise ValueError("invalid shader cache path")
    root = user / "shader_cache"
    destination = root / name
    for parent in (root, destination.parent.parent, destination.parent):
        if parent.is_symlink() or (parent.exists() and not parent.is_dir()):
            raise ValueError("unsafe shader cache directory")
    if destination.is_symlink() or (destination.exists() and not destination.is_file()):
        raise ValueError("unsafe shader cache destination")
    return destination


def _shader_header(data: bytes) -> None:
    if len(data) < 12 or data[:4] != b"GDSC" or struct.unpack_from("<I", data, 4)[0] != 4:
        raise ValueError("invalid shader cache header")
    count = struct.unpack_from("<I", data, 8)[0]
    if not 0 < count <= 4096:
        raise ValueError("invalid shader variant count")
    offset = 12
    for _ in range(count):
        if offset + 4 > len(data):
            raise ValueError("truncated shader variant")
        size = struct.unpack_from("<I", data, offset)[0]
        offset += 4 + size
        if offset > len(data):
            raise ValueError("truncated shader variant")
    if offset != len(data):
        raise ValueError("unexpected shader cache data")


def _seed_shaders(folder: Path | PackedSeed, user: Path, specification: dict | None) -> int:
    if specification is None:
        return 0
    if not isinstance(specification, dict) or not _leaf(specification.get("file")):
        raise ValueError("invalid shader cache archive")
    entries = specification.get("entries")
    if not isinstance(entries, dict) or not 0 < len(entries) <= 1024:
        raise ValueError("invalid shader cache entries")
    total = 0
    missing = {}
    for name, entry in entries.items():
        destination = _shader_destination(user, name)
        size = entry.get("bytes")
        if type(size) is not int or not 12 <= size <= MAX_SHADER_BYTES:
            raise ValueError("invalid shader cache size")
        total += size
        if not destination.exists():
            missing[name] = destination
    if total > MAX_CACHE_BYTES:
        raise ValueError("shader cache exceeds size limit")
    if not missing:
        return 0  # Do not read or hash existing user-expanded shader caches.
    compressed = _read_asset(folder, specification["file"], MAX_ARCHIVE_BYTES)
    if hashlib.sha256(compressed).hexdigest() != specification.get("sha256"):
        raise ValueError("shader archive checksum mismatch")
    verified = {}
    with zipfile.ZipFile(io.BytesIO(compressed)) as archive:
        records = archive.infolist()
        if len(records) != len(entries) or {record.filename for record in records} != set(entries):
            raise ValueError("shader archive entries mismatch")
        for record in records:
            entry = entries[record.filename]
            mode = stat.S_IFMT(record.external_attr >> 16)
            if record.is_dir() or mode not in (0, stat.S_IFREG) or record.file_size != entry["bytes"]:
                raise ValueError("invalid shader archive entry")
            with archive.open(record) as source:
                data = source.read(entry["bytes"] + 1)
            if len(data) != entry["bytes"] or hashlib.sha256(data).hexdigest() != entry.get("sha256"):
                raise ValueError("shader cache checksum mismatch")
            _shader_header(data)
            if record.filename in missing:
                verified[record.filename] = data
    # Verify every archive entry before installing any shader. An exclusive
    # link publishes a complete file atomically and cannot replace a cache
    # generated by another launch in the meantime.
    installed = 0
    for name, data in verified.items():
        destination = _shader_destination(user, name)
        if destination.exists():
            continue
        destination.parent.mkdir(parents=True, exist_ok=True)
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(prefix=".greenville-seed-", dir=destination.parent, delete=False) as output:
                temporary = Path(output.name)
                output.write(data)
                output.flush()
                os.fsync(output.fileno())
            try:
                os.link(temporary, destination)
                installed += 1
            except FileExistsError:
                pass
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)
    return installed


def _with_shaders(result: str, folder: Path | PackedSeed, user: Path, manifest: dict) -> str:
    count = _seed_shaders(folder, user, manifest.get("shaders"))
    return result + ("; shaders=" + str(count) if count else "")


def seed(folder: Path | PackedSeed, user: Path, engine: str, renderer: str, hardware: list[dict]) -> str:
    manifest = json.loads(_read_asset(folder, "manifest.json", MAX_MANIFEST_BYTES))
    if manifest.get("schema") != 1 or manifest.get("engine") != engine:
        return "engine mismatch"
    if renderer != "forward_plus" or C.sizeof(C.c_void_p) != 8:
        return "renderer/architecture mismatch"
    entries = manifest.get("entries", [])
    if not isinstance(entries, list) or len(entries) > 32:
        raise ValueError("invalid cache entries")
    for entry in entries:
        if entry.get("renderer") != renderer or not any(matches(entry, gpu) for gpu in hardware):
            continue
        source, name = entry["file"], entry["target"]
        if not _leaf(source) or not _leaf(name) or not name.startswith("pipelines.forward_plus.") or not name.endswith(".cache"):
            raise ValueError("invalid cache filename")
        destination = user / "vulkan" / name
        if _existing_compatible(destination, entry):
            return _with_shaders("existing compatible cache kept", folder, user, manifest)
        compressed = _read_asset(folder, source, MAX_ARCHIVE_BYTES)
        if hashlib.sha256(compressed).hexdigest() != entry["compressed_sha256"]:
            raise ValueError("cache archive checksum mismatch")
        # Bound both compressed input and decompressed output, including when
        # the optional installer assets are damaged or replaced.
        if type(entry["bytes"]) is not int or not 48 < entry["bytes"] <= MAX_CACHE_BYTES:
            raise ValueError("invalid cache size")
        with gzip.GzipFile(fileobj=io.BytesIO(compressed)) as stream:
            data = stream.read(entry["bytes"] + 1)
        if len(data) != entry["bytes"] or hashlib.sha256(data).hexdigest() != entry["sha256"]:
            raise ValueError("cache checksum mismatch")
        if not matches(cache_header(data), entry):
            raise ValueError("cache hardware header mismatch")
        destination.parent.mkdir(parents=True, exist_ok=True)
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(prefix=".greenville-seed-", dir=destination.parent, delete=False) as output:
                temporary = Path(output.name)
                output.write(data)
                output.flush()
                os.fsync(output.fileno())
            # A simultaneous launch may have populated a larger compatible
            # cache while this seed was being verified. Keep that cache too.
            if _existing_compatible(destination, entry):
                return _with_shaders("existing compatible cache kept", folder, user, manifest)
            temporary.replace(destination)
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)
        return _with_shaders("installed matching graphics cache", folder, user, manifest)
    return "GPU/driver mismatch"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-dir", type=Path, required=True)
    parser.add_argument("--renderer", required=True)
    args = parser.parse_args()
    user = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))) / "godot/app_userdata/Swamp Rabbit Surfers"
    folder = PackedSeed.find(args.game_dir, user)
    if folder is None or args.renderer != "forward_plus":
        return
    executable = args.game_dir / "swamp_rabbit_surfers.x86_64"
    version = subprocess.run([str(executable), "--version"], capture_output=True, text=True, timeout=3, check=True).stdout.strip()
    print("GRAPHICS_CACHE " + seed(folder, user, version, args.renderer, devices()), flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # This accelerator is optional. Godot independently validates cache
        # headers and always supports building pipelines normally.
        print("GRAPHICS_CACHE normal compilation (" + str(error) + ")", flush=True)
