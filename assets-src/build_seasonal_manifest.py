"""Refresh final source and texture hashes after optional foliage revisions."""
from pathlib import Path
import json,hashlib,fcntl
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';mods=json.loads((OUT/'seasonal_catalog.json').read_text())['modules'];cache={}
with (ROOT/'assets-src/asset_manifest.json').open('r+') as f:
 fcntl.flock(f,fcntl.LOCK_EX);items=json.load(f)
 for m in mods:
  name=m['name'];source=ROOT/'assets-src/foliage'/(name+'.blend');assert source.exists();maps={}
  for suffix in ['albedo','normal','orm']:
   p=OUT/(m['atlas']+'_'+suffix+'.png')
   if p not in cache:cache[p]=hashlib.sha256(p.read_bytes()).hexdigest()
   maps[suffix]={'file':str(p.relative_to(ROOT)),'size':[4096,4096],'sha256':cache[p]}
  p=OUT/(name+'.glb');assert hashlib.sha256(p.read_bytes()).hexdigest()==m['sha256'];items['foliage/'+name]={'asset':str(p.relative_to(ROOT)),'source':str(source.relative_to(ROOT)),'triangles':m['triangles'],'sha256':m['sha256'],'bytes':p.stat().st_size,'textures':maps,'metadata':m}
 f.seek(0);f.write(json.dumps(items,indent=2,sort_keys=True)+'\n');f.truncate()
print('SEASONAL_MANIFEST',len(mods))
