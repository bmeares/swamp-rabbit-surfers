#!/usr/bin/env python3
"""swap_in_pack.py IN.pck OUT.pck res-path=file ...: the same Godot pack with some files replaced (the new bytes go to the end)."""
import hashlib, struct, sys
from pathlib import Path
raw = bytearray(Path(sys.argv[1]).read_bytes()); new = dict(a.split('=', 1) for a in sys.argv[3:])
assert raw[:4] == b'GDPC'
fmt, *_ , flags = struct.unpack_from('<5I', raw, 4); base = struct.unpack_from('<Q', raw, 24)[0]
assert fmt in (2, 3, 4) and not flags & 1, (fmt, flags)
at = struct.unpack_from('<Q', raw, 32)[0] if fmt >= 3 else 96
count = struct.unpack_from('<I', raw, at)[0]; at += 4; done = set()
for _ in range(count):
    n = struct.unpack_from('<I', raw, at)[0]; path = raw[at + 4:at + 4 + n].rstrip(b'\0').decode().removeprefix('res://'); at += 4 + n
    offset, size = struct.unpack_from('<2Q', raw, at)
    where = offset + (base if flags & 2 else 0)
    assert hashlib.md5(raw[where:where + size]).digest() == bytes(raw[at + 16:at + 32]), path
    if path in new:
        data = Path(new[path]).read_bytes(); raw += b'\0' * (-len(raw) % 32); end = len(raw); raw += data
        struct.pack_into('<2Q16s', raw, at, end - (base if flags & 2 else 0), len(data), hashlib.md5(data).digest()); done.add(path); print('replaced', path, size, '->', len(data))
    elif 'falls_park' in path or '-l' in sys.argv: print('kept', path, size)
    at += 36
assert done == set(new), set(new) - done
Path(sys.argv[2]).write_bytes(raw)
