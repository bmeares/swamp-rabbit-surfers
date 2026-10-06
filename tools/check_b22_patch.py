#!/usr/bin/env python3
"""Actual PCK reconstruction through the Godot patch worker, plus rejected recipes."""
from build_content_patch import build as build_patch
import json,hashlib,subprocess,zipfile,copy
from pathlib import Path
root=Path(__file__).resolve().parents[1]
base=root/'build/b20-release/content/linux-content.pck';target=root/'build/b21-release/content/linux-content.pck'
if not base.exists():base=Path('/mnt/data_pool/greenville/update/releases/2.4.0/linux-content.pck')
if not target.exists():target=Path('/mnt/data_pool/greenville/update/releases/2.5.0/linux-content.pck')
patch=Path('/tmp/srs-b22-patch-probe.zip')
if not patch.exists():build_patch(base,target,patch)
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def artifact(p):return dict(bytes=p.stat().st_size,sha256=digest(p))
d=artifact(patch);d.update(base_bytes=base.stat().st_size,base_sha256=digest(base))
cases=[dict(label='valid actual PCK',ok=True,patch=str(patch),base=str(base),meta=d,target=artifact(target))]
with zipfile.ZipFile(patch) as z:recipe=json.loads(z.read('recipe.json'));data=z.read('data.bin')
for label,mutate in [('out-of-bounds copy',lambda r:r['ops'].__setitem__(0,[0,r['base_bytes']+1,10])),('wrong target identity',lambda r:r.update(target_sha256='0'*64)),('fractional operation',lambda r:r['ops'].__setitem__(0,[0,.5,10])),('truncated recipe',lambda r:r.update(ops=r['ops'][:-1]))]:
 r=copy.deepcopy(recipe);mutate(r);bad=Path('/tmp/srs-b22-patch-'+label.replace(' ','-')+'.zip')
 with zipfile.ZipFile(bad,'w',zipfile.ZIP_DEFLATED)as z:z.writestr('recipe.json',json.dumps(r));z.writestr('data.bin',data)
 meta=dict(d,**artifact(bad));cases.append(dict(label=label,ok=False,patch=str(bad),base=str(base),meta=meta,target=artifact(target)))
cases.append(dict(cases[0],label='bad patch hash',ok=False,meta=dict(d,sha256='0'*64)))
cases.append(dict(cases[0],label='wrong installed base',ok=False,base=str(target)))
Path('/tmp/srs-b22-patch-cases.json').write_text(json.dumps(cases))
result=subprocess.run(['godot','--headless','--path',str(root/'game'),'--script','../tools/check_b22_patch.gd'],capture_output=True,text=True)
print(result.stdout);print(result.stderr);raise SystemExit(result.returncode)
