#!/usr/bin/env python3
"""Flatten the source review inheritance for an external exported-PCK driver.

The source tools directory is intentionally absent from release PCKs. Preserve
the exact inherited methods while replacing only the child's overridden hooks.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / 'tools/render_b87_racing.gd'
CHILD = ROOT / 'tools/render_b88_competition.gd'


def prepare(output: Path) -> None:
    base = BASE.read_text()
    child = CHILD.read_text()
    overrides = set(re.findall(r'^func (\w+)\(', child, flags=re.M))
    blocks = list(re.finditer(r'^func (\w+)\([^\n]*\n.*?(?=^func |\Z)', base,
                              flags=re.M | re.S))
    for match in reversed(blocks):
        if match[1] in overrides:
            base = base[:match.start()] + base[match.end():]
    child = child.split('\n', 1)[1]
    combined = base.rstrip() + '\n\n# Child review hooks; exact source follows.\n' + child
    methods = re.findall(r'^func (\w+)\(', combined, flags=re.M)
    assert len(methods) == len(set(methods)), 'Duplicate methods in generated driver'
    assert combined.startswith('extends SceneTree\n')
    assert not re.search(r'^extends "res://../tools/', combined, flags=re.M)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(combined)
    provenance = {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
                  for path in (BASE, CHILD)}
    provenance['driver_sha256'] = hashlib.sha256(output.read_bytes()).hexdigest()
    output.with_suffix('.sources.json').write_text(json.dumps(provenance, indent=2) + '\n')
    print(output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--output', type=Path,
                        default=ROOT / 'build/b88/competition/render_native.gd')
    prepare(parser.parse_args().output)
