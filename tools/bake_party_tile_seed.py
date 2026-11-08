#!/usr/bin/env python3
"""Package verified, already-generated Party tile arrays without rebuilding geometry."""
import argparse
import ast
import hashlib
import json
from pathlib import Path
import re
import struct
import zipfile

import refresh_launch_cache_version as cache_version


def pack_index(path):
    entries = {}
    with path.open('rb') as stream:
        assert stream.read(4) == b'GDPC', 'Expected standalone PCK'
        version = struct.unpack('<I', stream.read(4))[0]
        stream.read(12)
        flags = struct.unpack('<I', stream.read(4))[0]
        assert not flags & 1, 'Encrypted PCK directory is unsupported'
        file_base = struct.unpack('<Q', stream.read(8))[0]
        if version >= 3:
            stream.seek(struct.unpack('<Q', stream.read(8))[0])
        else:
            stream.read(64)
        for _ in range(struct.unpack('<I', stream.read(4))[0]):
            length = struct.unpack('<I', stream.read(4))[0]
            name = stream.read(length).rstrip(b'\0').decode()
            offset, size = struct.unpack('<QQ', stream.read(16))
            digest = stream.read(16).hex()
            stream.read(4)
            entries[name.removeprefix('res://')] = (file_base + offset, size, digest)
    return entries


def pack_file(path, entries, name):
    offset, size, expected = entries[name]
    with path.open('rb') as stream:
        stream.seek(offset)
        data = stream.read(size)
    assert hashlib.md5(data).hexdigest() == expected, 'PCK entry digest mismatch: ' + name
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache', type=Path, required=True)
    parser.add_argument('--pack', type=Path, required=True)
    parser.add_argument('--provenance', type=Path, required=True)
    parser.add_argument('--source-version', required=True)
    parser.add_argument('--quality', choices=['Ultra', 'High'], default='Ultra')
    parser.add_argument('--bake-report', type=Path)
    parser.add_argument('--project', type=Path, default=cache_version.ROOT / 'game')
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    if args.write:
        import srs_write_gate
        srs_write_gate.require('quality-specific game/data/performance/party_tiles arrays and provenance manifest')
    manifest = json.loads((args.project / 'data/bootstrap/manifest.json').read_text())
    provenance = json.loads(args.provenance.read_text())
    inputs = manifest['files']
    _, cache_format, full_ordered = cache_version.signature_inputs(args.project)
    assert inputs and set(inputs) == set(full_ordered), 'Bootstrap must cover every current geometry dependency'
    provenance_checked = 0
    for name, digest in inputs.items():
        path = args.project / name.removeprefix('res://')
        assert (hashlib.md5(path.read_bytes()).hexdigest() if path.is_file() else '-') == digest, 'Stale source: ' + name
        if path.is_file() and 'game/' + name[6:] in provenance:
            assert provenance['game/' + name[6:]] == hashlib.sha256(path.read_bytes()).hexdigest(), 'Source snapshot differs: ' + name
            provenance_checked += 1
    assert all('game/' + name in provenance for name in ['world/world_builder.gd', 'world/terrain.gd']), 'Snapshot must cover both geometry scripts'
    entries = pack_index(args.pack)
    packed_manifest = json.loads(pack_file(args.pack, entries, 'data/bootstrap/manifest.json'))
    assert packed_manifest['files'] == inputs, 'Source PCK geometry differs from current source'
    for name, digest in inputs.items():
        if name[6:] in entries:
            assert entries[name[6:]][2] == digest, 'Raw PCK source differs: ' + name
    source_text = (args.project / 'world/world_builder.gd').read_text()
    block = re.search(r'const CACHE_DATA\s*:=\s*(\[.*?\])', source_text, re.S)
    assert block, 'Cannot read the current ordered tile dependencies'
    ordered = ast.literal_eval(block.group(1))
    assert ordered and full_ordered[:len(ordered)] == ordered, 'Tile/global dependency ordering differs'
    tail = ''.join('|' + entries.get(name[6:], (0, 0, '-'))[2] for name in ordered)
    stamp = hashlib.md5((cache_format + '|' + args.source_version + tail).encode()).hexdigest()
    key = hashlib.md5((f'{cache_format}|{args.source_version}|{args.quality}|1.00' + tail).encode()).hexdigest()
    assert (args.cache / 'tier.cfg').read_text() == args.quality + '\n' + stamp, 'Source cache tier/version/PCK signature mismatch'
    # A new High archive must come from an actual isolated packed derivation.
    # Its own terrain/scenery tier is never inferred from an Ultra filename.
    assert args.quality == 'Ultra' or args.bake_report, 'High requires a completed native --bake-report'
    if args.bake_report:
        bake = json.loads(args.bake_report.read_text())
        assert bake.get('complete') and not bake.get('errors') and not bake.get('namespace_mismatches'), 'Incomplete native bake'
        assert bake['quality'] == args.quality and bake['density'] == 1.0 and all(bake['checks'].values()), 'Native bake quality validation failed'
        assert bake['version'] == args.source_version and bake['pack_sha256'] == hashlib.sha256(args.pack.read_bytes()).hexdigest(), 'Native bake pack/version mismatch'
        assert Path(bake['cache_dir']).resolve() == args.cache.resolve() and bake['cache_key'] == key, 'Native bake destination mismatch'
        assert bake['source_files'] == inputs and bake['tile_signature_files'] == ordered, 'Native bake geometry mismatch'
    payloads = {}
    for path in args.cache.iterdir():
        if re.fullmatch(r'-?\d+_-?\d+(?:_[a-z][a-z0-9_]*(?:\+-?\d+\+-?\d+)?)?\.(?:arr|txt)', path.name):
            payloads[path.name] = path.read_bytes()
    assert payloads and any(name.endswith('.txt') for name in payloads), 'No complete source tiles'
    if args.bake_report:
        derived = bake['inventory']['entries']
        assert set(payloads) == set(derived), 'Native bake inventory changed'
        for name, value in payloads.items():
            assert len(value) == derived[name]['bytes'] and hashlib.sha256(value).hexdigest() == derived[name]['sha256'], 'Native bake payload changed: ' + name
    for name, data in payloads.items():
        if not name.endswith('.txt'):
            continue
        for line in data.decode().splitlines():
            fields = line.split('|')
            assert len(fields) == 3 and re.fullmatch(r'[a-z][a-z0-9_]*(?:\+-?\d+\+-?\d+)?', fields[0]), 'Malformed tile manifest'
            assert name[:-4] + '_' + fields[0] + '.arr' in payloads, 'Missing referenced tile array'
    import io
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, 'w', compression=zipfile.ZIP_STORED) as archive:
        for name in sorted(payloads):
            info = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            archive.writestr(info, payloads[name])
    data = buffer.getvalue()
    metadata = {'schema': 1, 'cache_format': cache_format, 'quality': args.quality, 'density': 1.0,
                'source_version': args.source_version, 'source_cache_key': key,
                'source_pack_sha256': hashlib.sha256(args.pack.read_bytes()).hexdigest(),
                'source_snapshot_sha256': hashlib.sha256(args.provenance.read_bytes()).hexdigest(),
                'source_snapshot_hashes_checked': provenance_checked,
                'source_files': inputs, 'tile_signature_files': ordered,
                'archive_sha256': hashlib.sha256(data).hexdigest(),
                'entries': {name: {'bytes': len(value), 'sha256': hashlib.sha256(value).hexdigest()} for name, value in sorted(payloads.items())}}
    if args.bake_report:
        metadata['source_bake_report_sha256'] = hashlib.sha256(args.bake_report.read_bytes()).hexdigest()
    if args.write:
        output = args.project / 'data/performance'
        output.mkdir(parents=True, exist_ok=True)
        stem = 'party_tiles_high' if args.quality == 'High' else 'party_tiles'
        for name, value in [(stem + '.bin', data), (stem + '.json', (json.dumps(metadata, indent=2) + '\n').encode())]:
            temporary = output / (name + '.tmp')
            temporary.write_bytes(value)
            temporary.replace(output / name)
    print('PARTY_TILE_BAKE', json.dumps({'write': args.write, 'quality': args.quality, 'source_key': key, 'entries': len(payloads),
          'tiles': sum(name.endswith('.txt') for name in payloads), 'bytes': len(data), 'source_hashes': len(inputs), 'rebuilt_geometry': 0}))


if __name__ == '__main__':
    main()
