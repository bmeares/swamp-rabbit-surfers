#!/usr/bin/env python3
"""Bake the existing Godot desktop launch cache so first launches can reuse it."""
import hashlib,json,os,re,shutil,subprocess
from pathlib import Path
import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/data/bootstrap launch caches")  # b36: real data build only with --write (docs/TESTING.md)
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/'game';OUT=SOURCE/'data/bootstrap';OUT.mkdir(parents=True,exist_ok=True)
script=(SOURCE/'world/world_builder.gd').read_text()
block=script.split('const CACHE_DATA := [',1)[1].split(']',1)[0]
files=re.findall(r'"(res://[^\"]+)"',block)+['res://assets/v2/downtown/downtown_catalog.json','res://assets/v3/falls_core.glb','res://data/content/profiles.json','res://data/railbed.json']
manifest={'files':{name:hashlib.md5((SOURCE/name[6:]).read_bytes()).hexdigest() if (SOURCE/name[6:]).exists() else '-' for name in files}}
(OUT/'manifest.json').write_text(json.dumps(manifest))
base=Path('/tmp/srs-b5-bootstrap')
user=base/'godot/app_userdata/Swamp Rabbit Surfers';user.mkdir(parents=True,exist_ok=True)
env=dict(os.environ,XDG_DATA_HOME=str(base))
active=set()
for quality in ['Basic','Low','High','Ultra']:
 env['SRS_PROFILE_QUALITY']=quality
 (user/'settings.json').write_text(json.dumps({'quality':quality,'display_version':3,'show_fps':False}))
 log=Path(f'/tmp/srs-b5-bootstrap-{quality}.log')
 with log.open('w') as out:
  subprocess.run(['godot','--headless','--path',str(SOURCE),'--script','res://../tools/profile_v3_launch.gd','--','--build-cache'],env=env,stdout=out,stderr=subprocess.STDOUT,check=True)
 cache=user/'cache/build';n=0
 for p in cache.iterdir():
  if p.suffix not in ['.bin','.lm']:continue
  shutil.copy2(p,OUT/p.name);n+=p.stat().st_size
 for line in log.read_text().splitlines():
  if line.startswith('V3_LAUNCH_PROFILE '):
   path=Path(json.loads(line.split(' ',1)[1])['build_cache_path']).name
   active.update([path,Path(path).stem+'.lm'])
 print(quality,'bootstrap MiB',round(n/1048576,2),flush=True)
for path in OUT.iterdir():
 if path.suffix in ['.bin','.lm'] and path.name not in active:path.unlink()

for old in OUT.glob("*.bsc"): old.unlink()
subprocess.run(["godot","--headless","--path",str(SOURCE),"--script","res://../tools/compact_launch_cache.gd"],env=env,check=True)
