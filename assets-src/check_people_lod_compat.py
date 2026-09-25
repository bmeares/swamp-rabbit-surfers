"""Verify exact action continuity and accepted source hashes across LOD switches."""
from pathlib import Path
import json,hashlib
from validate_assets import read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2';manifest=json.loads((ROOT/'assets-src/asset_manifest.json').read_text());results=[]
def actions(d,b):
 return {a['name']:{(d['nodes'][c['target']['node']]['name'],c['target']['path']):(accessor(d,b,a['samplers'][c['sampler']]['input']),accessor(d,b,a['samplers'][c['sampler']]['output'])) for c in a['channels']} for a in d['animations']}
for folder in ['npc','rider']:
 for p in sorted((OUT/folder).glob('*_lod1.glb')):
  base=p.stem.removesuffix('_lod1');full=p.with_name(base+'.glb');expected=manifest[folder+'/'+p.stem]['metadata']['source_sha256'];assert hashlib.sha256(full.read_bytes()).hexdigest()==expected,'accepted full-resolution source changed'
  d,b=read_glb(full);ld,lb=read_glb(p);a,la=actions(d,b),actions(ld,lb);assert a.keys()==la.keys();high=0
  for clip,channels in a.items():
   assert channels.keys()==la[clip].keys()
   for channel,(times,values) in channels.items():
    lt,lv=la[clip][channel];assert len(times)==len(lt) and len(values)==len(lv)
    high=max(high,max(abs(x-y) for aa,bb in zip(times+values,lt+lv) for x,y in zip(aa,bb)))
  assert high<1e-6,(p.name,high)
  results.append({'file':p.name,'max_animation_difference':high,'full_resolution_source_sha256':expected,'status':'PASS'})
(ROOT/'.claude/mailbox/game-v2-unreal/evidence/codex-people-lod-compatibility.json').write_text(json.dumps(results,indent=2)+'\n');print('LOD_COMPATIBILITY_PASS',len(results))
