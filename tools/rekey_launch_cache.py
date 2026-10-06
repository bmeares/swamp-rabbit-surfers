#!/usr/bin/env python3
"""Carry verified geometry caches through a packaging-only app version change.
Refuses migration if any cached geometry input changed. Content bytes remain identical.
"""
from pathlib import Path
import argparse,hashlib,json,re
import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/data/bootstrap launch caches")  # b36: real data build only with --write (docs/TESTING.md)
root=Path(__file__).resolve().parents[1];game=root/'game';out=game/'data/bootstrap'
p=argparse.ArgumentParser(description=__doc__);p.add_argument('old_version');p.add_argument('new_version');a=p.parse_args()
s=(game/'world/world_builder.gd').read_text()
files=re.findall(r'"(res://[^\"]+)"',s.split('const CACHE_DATA := [',1)[1].split(']',1)[0])+['res://assets/v2/downtown/downtown_catalog.json','res://assets/v3/falls_core.glb','res://data/content/profiles.json','res://data/railbed.json']
manifest=json.loads((out/'manifest.json').read_text())['files']
for name in files:
 path=game/name[6:];actual=hashlib.md5(path.read_bytes()).hexdigest() if path.exists() else '-'
 assert actual==manifest[name], 'Geometry input changed: '+name
bc=re.search(r'const BC_VER := "([^\"]+)"',s)[1];world=re.search(r'const CACHE_VER := "([^\"]+)"',s)[1]
def key(version,q,density):
 sig=f'{bc}|{world}|{version}|{q}|{density:.2f}'+''.join('|'+manifest[name] for name in files)
 return hashlib.md5(sig.encode()).hexdigest()
changes=[]
for q,density in [('Basic',.22),('Low',.5),('High',1),('Ultra',1)]:
 old=key(a.old_version,q,density);new=key(a.new_version,q,density)
 for suffix in ['.bin','.lm']:
  source=out/(old+suffix);assert source.exists(),str(source)
  changes.append((source,out/(new+suffix),source.read_bytes()))
 print(q,old,'->',new)
for source,target,data in changes:target.write_bytes(data);assert hashlib.sha256(target.read_bytes()).digest()==hashlib.sha256(data).digest()
for source,target,data in changes:
 if source!=target:source.unlink()
print('CACHE_REKEY PASS eight files; geometry inputs match, cache contents unchanged')
