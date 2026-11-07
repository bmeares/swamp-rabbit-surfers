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
base=Path(os.environ.get('SRS_BOOTSTRAP_DATA', '/tmp/srs-b5-bootstrap'))
user=base/'godot/app_userdata/Swamp Rabbit Surfers';user.mkdir(parents=True,exist_ok=True)
env=dict(os.environ,XDG_DATA_HOME=str(base))
# The launch cache fingerprints prepared_city.json, which itself fingerprints
# WorldBuilder. Fail before rebuilding four tiers if that dependency is stale.
prepared_log=base/'prepared-city-check.log'
with prepared_log.open('w') as output:
 result=subprocess.run(['godot','--headless','--path',str(SOURCE),'--script','res://../tools/bake_prepared_city.gd','--','--check'],env=env,stdout=output,stderr=subprocess.STDOUT)
prepared_text=prepared_log.read_text()
if result.returncode or 'SCRIPT ERROR' in prepared_text or 'PREPARED_CITY_CHECK PASS' not in prepared_text:
 raise RuntimeError('Prepared city is stale; run bake_prepared_city.gd -- --write before baking launch caches. See '+str(prepared_log))
(OUT/'manifest.json').write_text(json.dumps(manifest))
active=set()
for quality in ['Basic','Low','High','Ultra']:
 for name, expected in manifest['files'].items():
  actual=hashlib.md5((SOURCE/name[6:]).read_bytes()).hexdigest() if (SOURCE/name[6:]).exists() else '-'
  if actual!=expected: raise RuntimeError('Source changed during cache bake: '+name)
 env['SRS_PROFILE_QUALITY']=quality
 (user/'settings.json').write_text(json.dumps({'quality':quality,'display_version':3,'show_fps':False}))
 log=Path(f'/tmp/srs-b5-bootstrap-{quality}.log')
 with log.open('w') as out:
  subprocess.run(['godot','--headless','--path',str(SOURCE),'--script','res://../tools/profile_v3_launch.gd','--','--build-cache'],env=env,stdout=out,stderr=subprocess.STDOUT,check=True)
 lines=log.read_text().splitlines()
 if any('SCRIPT ERROR' in line for line in lines):
  raise RuntimeError(f'{quality}: script error in {log}')
 profiles=[json.loads(line.split(' ',1)[1]) for line in lines if line.startswith('V3_LAUNCH_PROFILE ')]
 if len(profiles)!=1 or profiles[0].get('complete') is not True:
  raise RuntimeError(f'{quality}: expected one complete launch profile in {log}')
 profile=profiles[0]
 path=Path(profile.get('build_cache_path','')).name
 if not re.fullmatch(r'[0-9a-f]{32}\.bin',path):
  raise RuntimeError(f'{quality}: invalid active cache path {path!r}')
 if path in active:
  raise RuntimeError(f'{quality}: duplicate quality cache {path}')
 cache=user/'cache/build';n=0;copied=0
 for name in [path,Path(path).stem+'.lm']:
  source=cache/name
  target=OUT/name
  if source.is_file() and source.stat().st_size>0:
   shutil.copy2(source,target);copied+=1
  elif not target.is_file() or target.stat().st_size==0:
   raise RuntimeError(f'{quality}: active cache file missing or empty: {name}')
  n+=target.stat().st_size
  active.add(name)
 reused=not bool(profile.get('build_cache',{}).get('saved'))
 print(quality,'bootstrap MiB',round(n/1048576,2),'reused' if reused else 'built',f'copied={copied}/2',flush=True)
if len(active)!=8:
 raise RuntimeError(f'Expected four complete bin/lm pairs, found {len(active)} active files')
for path in OUT.iterdir():
 if path.suffix in ['.bin','.lm'] and path.name not in active:path.unlink()

# A quality may reuse a compact shipped header without writing a fresh user cache.
# Keep its content-addressed chunks until the compactor verifies ALL active headers,
# then let the compactor remove only parts no active quality references.
subprocess.run(["godot","--headless","--path",str(SOURCE),"--script","res://../tools/compact_launch_cache.gd","--","--expected=4"],env=env,check=True)
# Fresh bakes already use this exact application version. Record its validated
# header mapping so later version-only exports can refresh names without a rebake.
version=re.search(r'^config/version="([^"\n]+)"',(SOURCE/'project.godot').read_text(),re.M).group(1)
subprocess.run(["python3",str(ROOT/'tools/refresh_launch_cache_version.py'),"--write","--from-version",version],env=env,check=True)
