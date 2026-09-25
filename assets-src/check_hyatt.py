"""Read-back checks for the Hyatt pair, including collider and marker parity."""
from pathlib import Path
import hashlib,json
import numpy as np
from PIL import Image
from validate_assets import validate,read_glb,accessor

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'game/assets/v2/landmarks'
E=ROOT/'.claude/mailbox/game-v2-polish/evidence'
reports=[];fixed=[];bounds=[]
for lod in ('','_lod1'):
    path=OUT/f'hyatt_regency{lod}.glb'
    report=validate(path);d,b=read_glb(path)
    assert report['triangles'] <= (150000 if not lod else 22000)
    assert len(d['materials'])==2 and len(d['images'])==4
    assert all('uri' in im and 'bufferView' not in im for im in d['images'])
    nodes={n['name']:n for n in d['nodes']}
    for marker in ('entrance','plaza','light','atrium_light','roof'):
        assert marker in nodes and 'mesh' not in nodes[marker]
    assert np.allclose(nodes['entrance']['translation'],[0,0,-21.1],atol=1e-5)
    sign=[]
    for mesh in d['meshes']:
        for p in mesh['primitives']:
            attrs=p['attributes']
            if 'TEXCOORD_0' not in attrs:continue
            for pos,uv in zip(accessor(d,b,attrs['POSITION']),accessor(d,b,attrs['TEXCOORD_0'])):
                if abs(pos[2]+20.84)<1e-4 and -12.01<pos[0]<-7.99 and .25<uv[0]<.5 and .75<uv[1]<1:
                    sign.append((pos[0],uv[0]))
    assert sign and max(u for x,u in sign if x<-10)>max(u for x,u in sign if x>-10), 'mirrored front lettering'
    snapshot={}
    for name,n in nodes.items():
        if 'mesh' not in n:
            snapshot[name]=n.get('translation',[0,0,0])
        elif name.endswith('-colonly'):
            snapshot[name]=[{'positions':accessor(d,b,p['attributes']['POSITION']),
                             'indices':accessor(d,b,p['indices'])}
                            for p in d['meshes'][n['mesh']]['primitives']]
            if name!='plaza-colonly':
                pts=[p for part in snapshot[name] for p in part['positions']]
                lo=np.min(pts,axis=0);hi=np.max(pts,axis=0)
                assert hi[0]<-.5 or lo[0]>.5 or hi[2]<-30 or lo[2]>-20.95, 'entrance approach blocked'
    fixed.append(snapshot)
    assert len([n for n in snapshot if n.endswith('-colonly')])==13
    reports.append(report)
assert fixed[0]==fixed[1], 'LOD marker/collision mismatch'
assert reports[1]['triangles']<reports[0]['triangles']*.45
em=np.array(Image.open(OUT/'hyatt_regency_emissive.png'))
atrium=em[2048:3072,0:1024]
assert np.mean(np.max(atrium,axis=2)==0)>.75, 'interior should remain mostly dark'
allowed={6,8,9,10,13}
for i in range(16):
    row,col=divmod(i,4);c=em[row*1024:(row+1)*1024,col*1024:(col+1)*1024]
    assert (c.max()>0) == (i in allowed), ('unexpected emission region',i)
manifest=json.loads((ROOT/'assets-src/asset_manifest.json').read_text())
cat=json.loads((OUT/'polish_catalog.json').read_text())
item=next(m for m in cat['modules'] if m['name']=='hyatt_regency')
for r in reports:
    path=ROOT/r['asset'];entry=manifest['landmarks/'+path.stem]
    assert entry['sha256']==hashlib.sha256(path.read_bytes()).hexdigest()
    for t in entry['textures'].values():
        assert t['sha256']==hashlib.sha256((ROOT/t['file']).read_bytes()).hexdigest()
assert item['sha256']==reports[0]['sha256'] and item['lod1']['sha256']==reports[1]['sha256']
result={'status':'PASS','reports':reports,'collision_marker_parity':True,
        'emission_regions':sorted(allowed),'texture_hashes_verified':True}
(E/'hyatt-validation.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result,indent=2))
