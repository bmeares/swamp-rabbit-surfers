"""Make fabric and mouth/yoke a swivel child, preserving all world-space triangles."""
from pathlib import Path
import json,struct,copy,hashlib,fcntl
import numpy as np
from validate_assets import read_glb,accessor
R=Path(__file__).resolve().parents[1];E=R/'.claude/mailbox/game-v2-unreal/evidence';p=R/'game/assets/v2/props/airport_windsock.glb';base=E/'airport_windsock-before-split.glb'
if not base.exists():base.write_bytes(p.read_bytes())
d,b=read_glb(base);old=copy.deepcopy(d);buf=bytearray(b);body=next(n for n in d['nodes'] if n.get('name')=='airport_windsock');pr=d['meshes'][body['mesh']]['primitives'][0];pos=np.array(accessor(d,b,pr['attributes']['POSITION']));uv=np.array(accessor(d,b,pr['attributes']['TEXCOORD_0']));ids=np.array(accessor(d,b,pr['indices'])).reshape(-1,3);cell=(uv[:,0]*4).astype(int)+4*(uv[:,1]*4).astype(int);cloth=np.all(np.isin(cell[ids],[7,8]),axis=1);mouth=np.all(pos[ids,2]<-.235,axis=1)&np.all(pos[ids,1]>4.8,axis=1);move=cloth|mouth;fixed=ids[~move];moving=ids[move];assert len(moving)>3200
axis=next(n for n in d['nodes'] if n.get('name')=='wind_axis');oldpivot=axis.get('translation',[0,0,0]);pivot=np.array([0,5.55,-.48]);axis['translation']=pivot.tolist();shifted=pos-pivot

def add(rows,kind='SCALAR',component=5125):
 buf.extend(b'\0'*(-len(buf)%4));offset=len(buf);fmt='<'+('fff' if kind=='VEC3' else 'I')
 for row in rows:buf.extend(struct.pack(fmt,*row))
 vi=len(d['bufferViews']);d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(buf)-offset});a={'bufferView':vi,'componentType':component,'count':len(rows),'type':kind}
 if kind=='VEC3':a.update(min=np.min(rows,axis=0).tolist(),max=np.max(rows,axis=0).tolist())
 d['accessors'].append(a);return len(d['accessors'])-1
pr['indices']=add(fixed.reshape(-1,1));sock=copy.deepcopy(pr);sock['indices']=add(moving.reshape(-1,1));sock['attributes']['POSITION']=add(shifted,'VEC3',5126);mesh=len(d['meshes']);d['meshes'].append({'name':'sock','primitives':[sock]});node=len(d['nodes']);d['nodes'].append({'name':'sock','mesh':mesh});axis['children']=axis.get('children',[])+[node];d['buffers'][0]['byteLength']=len(buf)
enc=json.dumps(d,separators=(',',':')).encode();enc+=b' '*(-len(enc)%4);buf+=b'\0'*(-len(buf)%4);p.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(enc)+len(buf))+struct.pack('<I4s',len(enc),b'JSON')+enc+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
dd,bb=read_glb(p);actual=np.array(accessor(dd,bb,sock['attributes']['POSITION']));error=float(np.max(abs(actual+pivot-pos)));assert error<1e-6
assert buf[:len(b)]==b and len(fixed)+len(moving)==len(ids);assert np.max(abs((shifted+pivot)-pos))<1e-12
for i,n in enumerate(old['nodes']):
 if n.get('name')!='wind_axis':assert d['nodes'][i]==n
for n in d['nodes']:
 if n.get('name','').endswith(('-col','-colonly')):assert d['meshes'][n['mesh']]==old['meshes'][n['mesh']]
assert d['materials']==old['materials'] and d['images']==old['images']
report={'status':'PASS','maximum_world_position_error_m':error,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'fixed_triangles':len(fixed),'swivel_triangles':len(moving),'total_triangles':len(ids),'original_wind_axis':oldpivot,'new_wind_axis':pivot.tolist(),'hierarchy':'wind_axis/sock; rotate wind_axis around local Y. Pole, crossarm, guy wires and beacon remain fixed. Mouth ring and its stays rotate with the cloth.','preservation':'All source triangle positions restored within 1 micrometre in world space; original BIN prefix, UVs, normals, materials/maps, collider mesh, all other marker transforms exact. wind_axis intentionally moved from fabric midpoint to mouth swivel.'};(E/'codex-windsock-split-check.json').write_text(json.dumps(report,indent=2)+'\n')
manifest=R/'assets-src/asset_manifest.json'
with manifest.open('r+') as f:
 fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);v=m['props/airport_windsock'];v['sha256']=report['sha256'];v['bytes']=p.stat().st_size;v['metadata']['wind_direction']=report['hierarchy'];v['metadata']['wind_axis_godot_m']=pivot.tolist();f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
print(json.dumps(report,indent=2))
