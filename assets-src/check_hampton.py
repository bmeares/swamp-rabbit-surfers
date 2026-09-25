"""Hampton read-back: shared atlas, continuous dock ramp and LOD preservation."""
from pathlib import Path
import hashlib,json
import numpy as np
from PIL import Image
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/landmarks';E=ROOT/'.claude/mailbox/game-v2-polish/evidence'
reports=[];fixed=[]
for suffix in ['', '_lod1']:
    path=OUT/f'hampton_station{suffix}.glb';r=validate(path);d,b=read_glb(path)
    assert r['triangles']<(150000 if not suffix else 35000)
    assert len(d['materials'])==1 and len(d['images'])==4
    nodes={node['name']:node for node in d['nodes']}
    tower=nodes['water_tower'];assert 'mesh' in tower
    children={d['nodes'][i]['name'] for i in tower['children']}
    assert children=={'tower_base'}|{f'tower_foot_{x}_{y}-colonly' for x in [-1,1] for y in [-1,1]}
    assert all(f'tree_{i}' in nodes for i in range(4))
    assert np.allclose(nodes['tower_base']['translation'],[92.64,0,88.76],atol=1e-4)
    snapshot={};emitting=[]
    for node in d['nodes']:
        name=node.get('name','')
        if 'mesh' not in node:snapshot[name]=node.get('translation',[0,0,0]);continue
        mesh=d['meshes'][node['mesh']]
        if name.endswith('-colonly'):
            snapshot[name]=[{'positions':accessor(d,b,p['attributes']['POSITION']),'indices':accessor(d,b,p['indices'])} for p in mesh['primitives']]
        else:
            for p in mesh['primitives']:
                for pos,uv in zip(accessor(d,b,p['attributes']['POSITION']),accessor(d,b,p['attributes']['TEXCOORD_0'])):
                    if .5<uv[0]<.75 and .5<uv[1]<.75:emitting.append(pos)
    assert emitting and min(v[1] for v in emitting)>3.2
    assert np.allclose(snapshot['entrance'],[-7.6,.85,-68],atol=1e-5)
    assert np.allclose(snapshot['ramp_entry'],[-7.6,0,-80],atol=1e-5)
    pts=np.array([v for part in snapshot['plaza-colonly'] for v in part['positions']])
    for corner in [[-9,.85,-70],[-6.2,.85,-70],[-9,0,-80],[-6.2,0,-80]]:
        assert np.min(np.linalg.norm(pts-np.array(corner),axis=1))<1e-5, 'ramp corner missing'
    dock=np.array([v for part in snapshot['dock-colonly'] for v in part['positions']])
    assert abs(dock[:,1].max()-.85)<1e-5
    fixed.append(snapshot);reports.append(r)
assert fixed[0]==fixed[1]
assert reports[1]['triangles']<reports[0]['triangles']*.6
em=np.array(Image.open(OUT/'hampton_station_emissive.png'))
for i in range(16):
    y,x=divmod(i,4);assert (em[y*1024:(y+1)*1024,x*1024:(x+1)*1024].max()>0)==(i==10)
manifest=json.loads((ROOT/'assets-src/asset_manifest.json').read_text());cat=json.loads((OUT/'polish_catalog.json').read_text())
item=next(m for m in cat['modules'] if m['name']=='hampton_station')
for r in reports:
    entry=manifest['landmarks/'+Path(r['asset']).stem];assert entry['sha256']==r['sha256']
    for t in entry['textures'].values():assert t['sha256']==hashlib.sha256((ROOT/t['file']).read_bytes()).hexdigest()
assert item['sha256']==reports[0]['sha256'] and item['lod1']['sha256']==reports[1]['sha256']
result={'status':'PASS','reports':reports,'exact_lod_collision_and_markers':True,'dock_ramp':{'width_m':2.8,'rise_m':.85,'run_m':10},'emission':'Bulbs and dock fixtures only'}
(E/'hampton-validation.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result,indent=2))
