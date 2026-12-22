"""Pack the two release builds of the Terrain3D extension for the Mac export."""
from pathlib import Path
import argparse
import struct


FRAMEWORK = Path("addons/terrain_3d/bin/libterrain.macos.release.framework/libterrain.macos.release")
ALIGNMENT = 14  # The arm64 slice needs a 16 KiB page boundary.


def checked_slice(src, expected_cpu, maximum):
    binary = (src / "project" / FRAMEWORK).read_bytes()
    magic, cpu, subtype, kind, commands = struct.unpack_from("<5I", binary)
    assert (magic, cpu, kind) == (0xFEEDFACF, expected_cpu, 6), "Expected a 64-bit Mach-O dylib"
    for symbol in (b"_terrain_3d_init", b"duplicate_region", b"get_asset_name", b"set_asset_name"):
        if symbol not in binary:
            raise ValueError(f"Missing {symbol!r}. Check the Godot 4.8 binding patch in {src}")
    version = None
    libraries = []
    offset = 32
    for _ in range(commands):
        command, length = struct.unpack_from("<II", binary, offset)
        assert length >= 8 and offset + length <= len(binary)
        if command in (0x32, 0x24):
            version = struct.unpack_from("<I", binary, offset + (12 if command == 0x32 else 8))[0]
        elif command in (0xC, 0x80000018, 0x8000001F):
            start = struct.unpack_from("<I", binary, offset + 8)[0]
            libraries.append(binary[offset + start:offset + length].split(b"\0")[0].decode())
        offset += length
    print(src.name, hex(cpu), hex(version or 0), libraries)
    if not version or version > maximum:
        raise ValueError("Choose an explicit deployment target when building the extension")
    if not libraries or any(not lib.startswith(("/usr/lib/", "/System/Library/")) for lib in libraries):
        raise ValueError("The extension depends on non-system libraries")
    return cpu, subtype, binary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("intel", type=Path)
    parser.add_argument("apple", type=Path)
    parser.add_argument("staged_game", type=Path)
    args = parser.parse_args()
    slices = [checked_slice(args.intel, 0x01000007, 11 << 16),
              checked_slice(args.apple, 0x0100000C, 13 << 16)]
    fat = bytearray(8 + 20 * len(slices))
    struct.pack_into(">II", fat, 0, 0xCAFEBABE, len(slices))
    for i, (cpu, subtype, binary) in enumerate(slices):
        fat += bytes((-len(fat)) % (1 << ALIGNMENT))
        struct.pack_into(">IIIII", fat, 8 + 20 * i, cpu, subtype, len(fat), len(binary), ALIGNMENT)
        fat += binary
    destination = args.staged_game / FRAMEWORK
    if not destination.is_file():
        raise FileNotFoundError(destination)
    temporary = destination.with_suffix(".tmp")
    temporary.write_bytes(fat)
    temporary.chmod(0o755)
    temporary.replace(destination)
    print("Staged both CPU slices for signing during export")


if __name__ == "__main__":
    main()
