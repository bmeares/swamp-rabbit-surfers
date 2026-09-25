"""Serialized stadium geometry, three-arch access, lighting and LOD contracts."""
from pathlib import Path
import hashlib,json
import numpy as np
from PIL import Image
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/landmarks';E=ROOT/'.claude/mailbox/game-v2-polish/evidence'
reports=[];snapshots=[]
for suffix in ['', '_lod1']:
    p=OUT/f'sirrine_stadium{suffix}.glb';r=validate(p);d,b=read_glb(p)
    assert r['triangles']<(150000 if not suffix else 45000)
    assert len(d['materials'])==1 and len(d['images'])==4
    assert d['materials'][0]['alphaMode']=='MASK'
    fixed={};emitting=[]
    for node in d['nodes']:
        name=node.get('name','')
        if 'mesh' not in node:
            fixed[name]=node.get('translation',[0,0,0]);continue
        mesh=d['meshes'][node['mesh']]
        if name.endswith('-colonly'):
            fixed[name]=[{'positions':accessor(d,b,p['attributes']['POSITION']),'indices':accessor(d,b,p['indices'])} for p in mesh['primitives']]
            if name=='gate_arch-colonly':
                assert min(x[1] for part in fixed[name] for x in part['positions'])>=3.19
            if name!='field-colonly':
                points=np.array([x for part in fixed[name] for x in part['positions']]);lo=points.min(axis=0);hi=points.max(axis=0)
                for cx in [-5.4,0,5.4]:
                    assert hi[0]<cx-.6 or lo[0]>cx+.6 or hi[2]<-86 or lo[2]>-79 or lo[1]>2.2, (name,'blocked gateway',cx)
        else:
            for pr in mesh['primitives']:
                for pos,uv in zip(accessor(d,b,pr['attributes']['POSITION']),accessor(d,b,pr['attributes']['TEXCOORD_0'])):
                    if .5<uv[0]<.75 and .5<uv[1]<.75:emitting.append(pos)
    assert emitting and min(p[1] for p in emitting)>23,'emission leaked onto field/goalposts'
    for marker in ['entrance','field_center','home_goal','away_goal','scoreboard','seat_home','seat_away']:
        assert marker in fixed
    assert np.allclose(fixed['entrance'],[0,0,-84],atol=1e-5)
    assert len([n for n in fixed if n.startswith('stand_entry_')])==6
    assert abs(abs(fixed['home_goal'][2]-fixed['away_goal'][2])-91.44)<1e-3
    snapshots.append(fixed);reports.append(r)
assert snapshots[0]==snapshots[1], 'marker/collider LOD mismatch'
assert reports[1]['triangles']<reports[0]['triangles']*.6
em=np.array(Image.open(OUT/'sirrine_stadium_emissive.png'))
layout=json.loads((OUT/'sirrine_stadium_layout.json').read_text())
assert layout['terrain_flat_pad_godot_m']=={'min':[-26,0,-57],'max':[26,0,57]}
alpha=np.array(Image.open(OUT/'sirrine_stadium_albedo.png'))[:,:,3]
assert alpha[1024:2048,2048:3072].min()==0
for i in set(range(16))-{6}:
    yy,xx=divmod(i,4);assert alpha[yy*1024:(yy+1)*1024,xx*1024:(xx+1)*1024].min()==255
for i in range(16):
    y,x=divmod(i,4);assert (em[y*1024:(y+1)*1024,x*1024:(x+1)*1024].max()>0)==(i==10)
manifest=json.loads((ROOT/'assets-src/asset_manifest.json').read_text())
catalog=json.loads((OUT/'polish_catalog.json').read_text());item=next(m for m in catalog['modules'] if m['name']=='sirrine_stadium')
for r in reports:
    entry=manifest['landmarks/'+Path(r['asset']).stem]
    assert entry['sha256']==r['sha256']
    for t in entry['textures'].values():assert t['sha256']==hashlib.sha256((ROOT/t['file']).read_bytes()).hexdigest()
assert item['sha256']==reports[0]['sha256'] and item['lod1']['sha256']==reports[1]['sha256']
result={'status':'PASS','reports':reports,'identical_colliders_and_markers':True,'three_arch_clearance_m':[1.2,2.2],
        'goal_line_separation_m':91.44,'emission':'Floodlight lenses only, above 23m'}
(E/'sirrine-validation.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result,indent=2))
