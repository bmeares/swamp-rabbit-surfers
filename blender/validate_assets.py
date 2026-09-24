"""Verify the exported GLB contract, not just the Blender source scene."""
from pathlib import Path
import hashlib
import json
import math
import struct

ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / 'game/assets/models'
RIDER_BONES = {'hips','spine','head'} | {f'{b}.{s}' for b in ('upper_arm','forearm','thigh','shin','foot') for s in ('L','R')}
CLIPS = {'idle','walk','run','pedal','coast','skate'}


def read_glb(path):
    data=path.read_bytes()
    assert struct.unpack_from('<4sII',data)==(b'glTF',2,len(data)), 'Bad GLB header'
    n,kind=struct.unpack_from('<I4s',data,12)
    assert kind==b'JSON'
    doc=json.loads(data[20:20+n])
    length,kind=struct.unpack_from('<I4s',data,20+n)
    assert kind==b'BIN\0'
    return doc,data[28+n:28+n+length]


def accessor(doc,buf,index):
    a=doc['accessors'][index]
    view=doc['bufferViews'][a['bufferView']]
    dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
    char={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[a['componentType']]
    fmt='<'+char*dims
    stride=view.get('byteStride',struct.calcsize(fmt))
    start=view.get('byteOffset',0)+a.get('byteOffset',0)
    return [struct.unpack_from(fmt,buf,start+i*stride) for i in range(a['count'])]


def validate(path):
    doc,buf=read_glb(path)
    name=path.stem
    triangles=0
    points=[]
    skin_names={doc['nodes'][j]['name'] for skin in doc.get('skins',[]) for j in skin['joints']}
    for m in doc['meshes']:
        for p in m['primitives']:
            assert p.get('mode',4)==4, (name,'non-triangle mesh')
            indices=accessor(doc,buf,p['indices'])
            triangles+=len(indices)//3
            attr=p['attributes']
            pos=accessor(doc,buf,attr['POSITION'])
            assert len(indices)%3==0 and all(0<=i[0]<len(pos) for i in indices),(name,'invalid indices')
            assert all(math.isfinite(v) for xyz in pos for v in xyz)
            points.extend(pos)
            for u,v in accessor(doc,buf,attr['TEXCOORD_0']):
                assert abs(u*8%1-.5)<1e-5 and abs(v*8%1-.5)<1e-5,(name,'UV outside palette centers')
            if name in ('rider','bike','ebike','skates','trishaw'):
                assert 'JOINTS_0' in attr and 'WEIGHTS_0' in attr,(name,'missing skin')
                for weights in accessor(doc,buf,attr['WEIGHTS_0']):
                    assert abs(sum(weights)-1)<1e-5,(name,'invalid weight sum')
    assert len(doc['materials'])==1,(name,'not a single shared material')
    assert len(doc['images'])==1
    image=doc['images'][0]
    assert image.get('mimeType')=='image/png' and 'uri' not in image
    view=doc['bufferViews'][image['bufferView']]
    embedded=buf[view.get('byteOffset',0):view.get('byteOffset',0)+view['byteLength']]
    assert embedded==(MODELS/'palette.png').read_bytes(),(name,'embedded atlas mismatch')
    clips={a['name'] for a in doc.get('animations',[])}
    durations={}
    if name=='rider':
        assert RIDER_BONES<=skin_names,(name,'missing bones',RIDER_BONES-skin_names)
        assert clips==CLIPS,(name,'missing/extra clips',clips)
        for anim in doc['animations']:
            varying=False
            times=[]
            for sampler in anim['samplers']:
                frames=accessor(doc,buf,sampler['input'])
                values=accessor(doc,buf,sampler['output'])
                assert all(a[0]<b[0] for a,b in zip(frames,frames[1:]))
                assert max(abs(x-y) for x,y in zip(values[0],values[-1]))<2e-4,(anim['name'],'loop seam')
                varying |= any(abs(x-y)>1e-4 for value in values[1:] for x,y in zip(value,values[0]))
                times.extend(v[0] for v in frames)
            # coast is allowed to hold a stable riding posture.
            assert varying or anim['name']=='coast',(anim['name'],'no movement')
            durations[anim['name']]=round(max(times)-min(times),4)
    if name in ('bike','ebike','skates'):
        assert {'wheel_front','wheel_rear','crank','handlebar'}<=skin_names
    if name=='trishaw':
        assert {'wheel_L','wheel_R','wheel_rear','crank','handlebar'}<=skin_names
    category=path.parent.name
    budget={'landmarks':15000,'buildings':1500,'props':500,'nature':500,'rider':4000,'vehicles':3120}[category]
    assert triangles<=budget,(name,'triangle budget exceeded',triangles,budget)
    if name in ('liberty_bridge','unity_park_bridge','unity_park_bridge_west'):
        collider=next(n for n in doc['nodes'] if n.get('name')=='deck-colonly')
        p=doc['meshes'][collider['mesh']]['primitives'][0]
        normals=accessor(doc,buf,p['attributes']['NORMAL'])
        assert all(n[1]>.99 for n in normals),'Deck collision normals must face up'
    if name=='falls_park':
        assert any(n.get('name')=='water' and 'mesh' in n for n in doc['nodes']),'Separate water mesh missing'
    if name=='fluor_field':
        assert any(n.get('name')=='playing_surface' for n in doc['nodes'])
    if name in ('fluor_field','sirrine_stadium'):
        collider=next(n for n in doc['nodes'] if n.get('name')=='field-colonly')
        p=doc['meshes'][collider['mesh']]['primitives'][0]
        assert all(n[1]>.99 for n in accessor(doc,buf,p['attributes']['NORMAL'])),'Field collider must face up'
        assert all(abs(v[1])<1e-6 for v in accessor(doc,buf,p['attributes']['POSITION'])),'Field collider must be flat at ground'
    if name=='unity_park_observation_tower':
        collider=next(n for n in doc['nodes'] if n.get('name')=='observation_deck-colonly')
        p=doc['meshes'][collider['mesh']]['primitives'][0]
        assert all(n[1]>.99 for n in accessor(doc,buf,p['attributes']['NORMAL']))
        assert all(abs(v[1]-30.18)<1e-4 for v in accessor(doc,buf,p['attributes']['POSITION']))
    if name in ('bush','trash_can'):
        assert abs(min(p[1] for p in points))<1e-6,'Base must sit at ground'
    return {'asset':str(path.relative_to(ROOT)),'triangles':triangles,
            'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
            'skin_bones':sorted(skin_names),'animations':durations,
            'mesh_local_bounds':[list(min(p[i] for p in points) for i in range(3)),
                                 list(max(p[i] for p in points) for i in range(3))],
            'checks':'GLB, indices, finite positions, palette UVs, exact embedded atlas, weights, rig names, animation loop seams, budgets; bridge collider normals'}


if __name__=='__main__':
    import sys
    paths=[Path(p) for p in sys.argv[1:]] or sorted(MODELS.rglob('*.glb'))
    reports=[validate(p) for p in paths]
    print(json.dumps(reports,indent=2))
