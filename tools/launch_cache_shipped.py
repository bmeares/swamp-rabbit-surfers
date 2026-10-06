#!/usr/bin/env python3
"""b36: list the launch-cache parts (res://data/bootstrap/*.bsc) every published release already ships.

tools/compact_launch_cache.gd keeps a big value as ONE whole part when that exact part (same sha256 name) is in this
list, so a rebake does not re-ship data the players already have; any value that changed is written as small
content-defined chunks instead (and stays chunked from then on). Writes tools/launch_cache_shipped.json.
Run after a release is published (and before a rebake):
  python3 tools/launch_cache_shipped.py [--releases /mnt/data_pool/greenville/update/releases] [pck ...]
"""
import argparse, json, struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'tools/launch_cache_shipped.json'


def pck_paths(path):
    """File paths inside a Godot pack (format 2 / 3, unencrypted directory)."""
    with Path(path).open('rb') as f:
        assert f.read(4) == b'GDPC', path
        version = struct.unpack('<I', f.read(4))[0]
        f.read(12)                       # engine major / minor / patch
        flags = struct.unpack('<I', f.read(4))[0]
        f.read(8)                        # file base
        if version >= 3:
            f.seek(struct.unpack('<Q', f.read(8))[0])
        else:
            f.read(64)
        assert not flags & 1, 'encrypted pack directory'
        out = []
        for _ in range(struct.unpack('<I', f.read(4))[0]):
            n = struct.unpack('<I', f.read(4))[0]
            out.append(f.read(n).rstrip(b'\0').decode())
            f.read(16 + 16 + 4)          # offset, size, md5, flags
        return out


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--releases', type=Path, default=Path('/mnt/data_pool/greenville/update/releases'))
    ap.add_argument('pcks', nargs='*', type=Path)
    a = ap.parse_args()
    pcks = list(a.pcks) or sorted(a.releases.glob('*/linux-content.pck'))
    names = set(json.loads(OUT.read_text()).get('parts', [])) if OUT.exists() else set()
    for p in pcks:
        got = {Path(x).name for x in pck_paths(p) if x.startswith(('data/bootstrap/', 'res://data/bootstrap/')) and x.endswith('.bsc')}
        print(p, len(got), 'parts')
        names |= got
    OUT.write_text(json.dumps({'about': 'launch-cache parts already shipped (tools/launch_cache_shipped.py)', 'parts': sorted(names)}, indent=0))
    print('LAUNCH_CACHE_SHIPPED', len(names), 'parts ->', OUT)


if __name__ == '__main__':
    main()
