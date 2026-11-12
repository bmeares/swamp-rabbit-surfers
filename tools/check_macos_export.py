#!/usr/bin/env python3
"""Reject debug engine slices or unsealed root files in a release Mac archive."""
from pathlib import Path
import os
import struct
import sys
import zipfile


def uuid(binary):
    assert binary[:4] == b"\xcf\xfa\xed\xfe", "Expected 64-bit little-endian Mach-O"
    cpu = struct.unpack_from("<I", binary, 4)[0]
    count = struct.unpack_from("<I", binary, 16)[0]
    offset = 32
    for _ in range(count):
        command, size = struct.unpack_from("<II", binary, offset)
        if command == 0x1B:
            return cpu, binary[offset + 8:offset + 24]
        assert size >= 8
        offset += size
    raise AssertionError("Missing Mach-O UUID")


data = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share")))
directory = data / "godot/export_templates/4.8.beta3"
if not directory.exists():
    directory = Path.home() / ".local/share/godot/export_templates/4.8.beta3"
official = directory / "macos.zip"  # beta 3 needs no template workaround
with zipfile.ZipFile(official) as source:
    expected = dict(uuid(source.read("macos_template.app/Contents/MacOS/godot_macos_release." + arch)) for arch in ["arm64", "x86_64"])
with zipfile.ZipFile(sys.argv[1]) as archive:
    files = [item.filename for item in archive.infolist() if not item.is_dir()]
    engines = [name for name in files if ".app/Contents/MacOS/" in name]
    assert len(engines) == 1, engines
    app = engines[0].split(".app/", 1)[0] + ".app/"
    unexpected = [name for name in files if name.startswith(app) and not name.startswith(app + "Contents/")]
    assert not unexpected, "Unsealed app root files: " + str(unexpected)
    binary = archive.read(engines[0])
    assert binary[:4] == b"\xca\xfe\xba\xbe", "Expected a universal engine"
    count = struct.unpack_from(">I", binary, 4)[0]
    actual = {}
    for index in range(count):
        cpu, subtype, offset, size, alignment = struct.unpack_from(">IIIII", binary, 8 + 20 * index)
        actual.update([uuid(binary[offset:offset + size])])
    assert actual == expected, "Mac export contains unexpected engine slices (possibly debug)"
    assert any("Contents/Frameworks/libterrain.macos.release.framework/" in name for name in files)
print("MAC_EXPORT PASS official release UUIDs for arm64 + x86_64, sealed root layout, release Terrain3D")
