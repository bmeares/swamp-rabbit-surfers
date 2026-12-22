#!/usr/bin/env python3
"""Check engine slices, deployment targets and embedded code page hashes in Mac exports."""
from pathlib import Path
import argparse
import hashlib
import os
import struct
import zipfile


def load_commands(binary):
    assert binary[:4] == b"\xcf\xfa\xed\xfe", "Expected 64-bit little-endian Mach-O"
    count = struct.unpack_from("<I", binary, 16)[0]
    offset = 32
    for _ in range(count):
        command, size = struct.unpack_from("<II", binary, offset)
        assert size >= 8 and offset + size <= len(binary)
        yield command, binary[offset:offset + size]
        offset += size


def uuid(binary):
    cpu = struct.unpack_from("<I", binary, 4)[0]
    return cpu, next(payload[8:24] for command, payload in load_commands(binary) if command == 0x1B)


def slices(binary):
    assert binary[:4] == b"\xca\xfe\xba\xbe", "Expected a universal binary"
    count = struct.unpack_from(">I", binary, 4)[0]
    result = {}
    for index in range(count):
        cpu, _, offset, size, alignment = struct.unpack_from(">IIIII", binary, 8 + 20 * index)
        assert offset % (1 << alignment) == 0 and offset + size <= len(binary)
        assert cpu not in result and cpu == struct.unpack_from("<I", binary, offset + 4)[0]
        result[cpu] = binary[offset:offset + size]
    return result


def minimum(binary):
    for command, payload in load_commands(binary):
        if command == 0x32:  # LC_BUILD_VERSION
            platform, version = struct.unpack_from("<II", payload, 8)
            assert platform == 1, "Expected macOS"
        elif command == 0x24:  # LC_VERSION_MIN_MACOSX
            version = struct.unpack_from("<I", payload, 8)[0]
        else:
            continue
        return version >> 16, version >> 8 & 255, version & 255
    raise AssertionError("Missing macOS deployment target")


def check_code_pages(binary):
    """Verify the SHA-256 code slots in the embedded ad hoc signature, offline."""
    for command, payload in load_commands(binary):
        if command == 0x1D:  # LC_CODE_SIGNATURE
            start, length = struct.unpack_from("<II", payload, 8)
            break
    else:
        raise AssertionError("Missing embedded Mach-O signature")
    signature = memoryview(binary)[start:start + length]
    magic, size, count = struct.unpack_from(">III", signature)
    assert magic == 0xFADE0CC0 and size <= len(signature), "Invalid signature superblob"
    for index in range(count):
        slot, off = struct.unpack_from(">II", signature, 12 + 8 * index)
        if slot:
            continue
        directory = signature[off:size]
        magic, length, _, _, hashes, _, _, pages, limit = struct.unpack_from(">9I", directory)
        assert magic == 0xFADE0C02 and length <= len(directory), "Invalid code directory"
        width, digest_type, _, shift = struct.unpack_from(">4B", directory, 36)
        assert (width, digest_type) == (32, 2) and 0 < shift <= 20, "Expected SHA-256 code slots"
        stride = 1 << shift
        assert limit == start and pages == (limit + stride - 1) // stride, "Incomplete signature coverage"
        assert hashes + pages * width <= length
        code = memoryview(binary)[:limit]
        for page in range(pages):
            got = hashlib.sha256(code[page * stride:(page + 1) * stride]).digest()
            assert got == directory[hashes + page * width:hashes + (page + 1) * width], f"Code page {page} changed"
        return
    raise AssertionError("Missing primary code directory")


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("archive", type=Path)
parser.add_argument("--macos", help="Reject any slice that requires a later macOS, e.g. 15.7.4")
args = parser.parse_args()
limit = tuple(map(int, args.macos.split("."))) if args.macos else ()
limit += (0,) * (3 - len(limit)) if limit else ()

data = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share")))
directory = data / "godot/export_templates/4.8.stable"
if not directory.exists():
    directory = Path.home() / ".local/share/godot/export_templates/4.8.stable"
official = directory / "macos.zip"
with zipfile.ZipFile(official) as source:
    expected = dict(uuid(source.read("macos_template.app/Contents/MacOS/godot_macos_release." + arch)) for arch in ["arm64", "x86_64"])
with zipfile.ZipFile(args.archive) as archive:
    files = [item.filename for item in archive.infolist() if not item.is_dir()]
    engines = [name for name in files if ".app/Contents/MacOS/" in name]
    assert len(engines) == 1, engines
    app = engines[0].split(".app/", 1)[0] + ".app/"
    unexpected = [name for name in files if name.startswith(app) and not name.startswith(app + "Contents/")]
    assert not unexpected, "Unsealed app root files: " + str(unexpected)
    engine = slices(archive.read(engines[0]))
    actual = dict(uuid(binary) for binary in engine.values())
    assert actual == expected, "Mac export contains unexpected engine slices (possibly debug)"
    terrain = slices(archive.read(app + "Contents/Frameworks/libterrain.macos.release.framework/libterrain.macos.release"))
    assert terrain.keys() == engine.keys(), "Terrain3D and the engine must support the same architectures"
    # Info.plist only reflects the engine. dyld also loads the native terrain library.
    for cpu, arch in [(0x01000007, "Intel"), (0x0100000C, "Apple silicon")]:
        assert b"_terrain_3d_init" in terrain[cpu], f"Missing Terrain3D entry point for {arch}"
        check_code_pages(engine[cpu])
        check_code_pages(terrain[cpu])
        version = max(minimum(engine[cpu]), minimum(terrain[cpu]))
        label = ".".join(map(str, version))
        print(f"MAC_EXPORT {arch} minimum macOS {label}")
        if limit and version > limit:
            raise SystemExit(f"{arch} requires macOS {label}, exceeds requested {args.macos}")
print("MAC_EXPORT PASS official release UUIDs for arm64 + x86_64, signed code pages, sealed root layout, release Terrain3D")
