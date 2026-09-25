"""Lower only submerged rubber-cell riverbed faces clear of the waterfall sheets."""
from pathlib import Path
import sys,json,struct,math,hashlib,copy,fcntl
import numpy as np
from validate_assets import read_glb,accessor,validate
R=Path(__file__).resolve().parents[1];E=R/'.claude/mailbox/game-v2-unreal/evidence';p=R/'game/assets/v2/landmarks/falls_park.glb';backup=E/'falls_park-before-bed-fix.glb'
if not backup.exists():backup.write_bytes(p.read_bytes())
d,b=read_glb(backup);original=copy.deepcopy(d);out=bytearray(b);node=next(n for n in d['nodes'] if n.get('name')=='falls_park_terrain');pr=d['meshes'][node['mesh']]['primitives'][0];a=pr['attributes']['POSITION'];pos=np.array(accessor(d,b,a));uv=np.array(accessor(d,b,pr['attributes']['TEXCOORD_0']));indices=np.array(accessor(d,b,pr['indices'])).reshape(-1,3);cells=np.floor(uv[:,0]*4).astype(int)+4*np.floor(uv[:,1]*4).astype(int);grid=np.all(np.abs(pos[:,[0,2]]/2-np.round(pos[:,[0,2]]/2))<1e-6,axis=1);bed=indices[np.all(cells[indices]==2,axis=1)&np.all(grid[indices],axis=1)];selected=set(int(j) for t in bed for j in t);old=pos.copy()
drops=[(-32,.60,1.2),(-27,2.70,1.6),(-21,.80,1.3),(-16,2.90,1.8),(-10,1.,1.2)]
def river(y,x):
 z=-.5
 for i,(start,drop,width) in enumerate(drops):
  lip=start+.90*math.sin(x*.31+i*1.9)+.48*math.sin(x*.83-i*.7)+.25*math.sin(x*1.63+i);t=max(0,min(1,(y-lip)/width));z-=drop*t*t*(3-2*t)
 return z+.06
changed=[]
for j in selected:
 x,h,z=pos[j]
 if 6<z<37:
  safe=river(-z+3,x)-.70
  if h>safe:pos[j,1]=safe;changed.append(j)
def clearance(points):
 minimum=1e6;bad=0;samples=0
 for ids in bed:
  tri=points[ids]
  for ia in range(7):
   for ib in range(7-ia):
    aa=ia/6;bb=ib/6;x,h,z=tri[0]*aa+tri[1]*bb+tri[2]*(1-aa-bb)
    if not 7<z<36:continue
    gap=river(-z,x)-h;minimum=min(minimum,gap);bad+=int(gap<0);samples+=1
 return {'samples':samples,'intersections':bad,'minimum_water_clearance_m':minimum}
before=clearance(old);after=clearance(pos);assert before['intersections']>0,(before,'hypothesis not confirmed');assert after['intersections']==0,after
ac=d['accessors'][a];view=d['bufferViews'][ac['bufferView']];start=view.get('byteOffset',0)+ac.get('byteOffset',0);stride=view.get('byteStride',12)
for j in changed:struct.pack_into('<f',out,start+j*stride+4,float(pos[j,1]))
ac['min']=pos.min(axis=0).tolist();ac['max']=pos.max(axis=0).tolist()
# Every other byte and all attributes remain exact; only the selected Y floats differ.
allowed={start+j*stride+k for j in changed for k in range(4,8)};assert all(x==y or i in allowed for i,(x,y) in enumerate(zip(b,out)))
for i,(prev,now) in enumerate(zip(original['accessors'],d['accessors'])):
 if i!=a:assert prev==now
for key in ['nodes','meshes','materials','images','textures','bufferViews']:assert original[key]==d[key]
enc=json.dumps(d,separators=(',',':')).encode();enc+=b' '*(-len(enc)%4);p.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(enc)+len(out))+struct.pack('<I4s',len(enc),b'JSON')+enc+struct.pack('<I4s',len(out),b'BIN\0')+out)
report={'status':'PASS','changed_submerged_y_components':len(changed),'before':before,'after':after,'preserved':'All other BIN bytes, nodes, topology, UVs, normals, maps, water, rocks, banks, perimeter, colliders and markers exact. Only rubber-cell bed vertex Y changed inside Godot Z6..37.','baseline_sha256':hashlib.sha256(backup.read_bytes()).hexdigest(),'validation':validate(p)};(E/'codex-falls-bed-check.json').write_text(json.dumps(report,indent=2)+'\n')
manifest=R/'assets-src/asset_manifest.json'
with manifest.open('r+') as f:
 fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);v=m['landmarks/falls_park'];v['sha256']=hashlib.sha256(p.read_bytes()).hexdigest();v['bytes']=p.stat().st_size;v['metadata']['revision']='2e';v['metadata']['submerged_bed_fix']='Only submerged visual bed Y lowered ahead of waterfall lips; every other geometry component and collision preserved.';f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
print(json.dumps(report,indent=2))
