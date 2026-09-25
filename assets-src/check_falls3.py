"""Audit revised hero cascade against the accepted 2e binary and texture baseline."""
from pathlib import Path
import json,hashlib,copy
import numpy as np
from PIL import Image
from validate_assets import read_glb,accessor,validate
R=Path(__file__).resolve().parents[1];E=R/'.claude/mailbox/game-v2-unreal/evidence';O=R/'game/assets/v2/landmarks';d,b=read_glb(E/'falls_park-before-falls3.glb');n,nb=read_glb(O/'falls_park.glb');assert nb[:len(b)]==b and n['nodes'][:len(d['nodes'])]==d['nodes'];assert n['materials'][0]==d['materials'][0];assert n['images'][:len(d['images'])]==d['images']
terrain=next(x for x in d['nodes'] if x.get('name')=='falls_park_terrain');op=d['meshes'][terrain['mesh']]['primitives'][0];np_=n['meshes'][terrain['mesh']]['primitives'][0];uv=np.array(accessor(d,b,op['attributes']['TEXCOORD_0']));ids=np.array(accessor(d,b,op['indices'])).reshape(-1,3);cell=(uv[:,0]*4).astype(int)+4*(uv[:,1]*4).astype(int);keep=~np.all(cell[ids]==15,axis=1);assert np.array_equal(np.array(accessor(n,nb,np_['indices'])).reshape(-1,3),ids[keep]);assert op['attributes']==np_['attributes']
for x in d['nodes']:
 if x.get('name')=='water' or x.get('name','').endswith(('-col','-colonly')):assert d['meshes'][x['mesh']]==n['meshes'][x['mesh']]
water=next(x for x in n['nodes'] if x.get('name')=='whitewater');p=n['meshes'][water['mesh']]['primitives'][0];mat=n['materials'][p['material']];assert mat['alphaMode']=='MASK' and mat['alphaCutoff']==.12 and mat['doubleSided'];assert 'TANGENT' in p['attributes'];v=np.array(accessor(n,nb,p['attributes']['POSITION']));uvs=np.array(accessor(n,nb,p['attributes']['TEXCOORD_0']));assert np.isfinite(v).all() and np.isfinite(uvs).all();assert np.any(uvs[:,0]<.5) and np.any(uvs[:,0]>.5)
# Equal-U edges follow the waterfall stream direction; pool atlas half is excluded.
tri=np.array(accessor(n,nb,p['indices'])).reshape(-1,3);flow_edges=0
for t in tri:
 if np.max(uvs[t,0])>=.5:continue
 for ia,ib in [(0,1),(1,2),(2,0)]:
  a0=t[ia];b0=t[ib];du=uvs[b0,0]-uvs[a0,0];dv=uvs[b0,1]-uvs[a0,1]
  if abs(du)<1e-6 and abs(dv)>.001:
   assert (v[b0,2]-v[a0,2])*dv<0;flow_edges+=1
assert flow_edges>1000
rock=next(x for x in n['nodes'] if x.get('name')=='granite_ledges');assert 'TANGENT' in n['meshes'][rock['mesh']]['primitives'][0]['attributes']
mists=[x for x in n['nodes'] if x.get('name','').startswith('mist_')];assert len(mists)==15 and {x['extras']['drop_index'] for x in mists}==set(range(5));assert all('mesh' not in x for x in mists)
a=np.array(Image.open(O/'falls_park_albedo.png'));old=np.array(Image.open(E/'falls_park-albedo-before-falls3.png'));mask=np.ones(a.shape[:2],bool);mask[2048:3072,3072:4096]=False;assert np.array_equal(a[mask],old[mask]);mean=a[~mask,:3].mean(axis=0);assert abs(mean[0]-mean[1])<5 and mean[2]<mean[1]
ww=np.array(Image.open(O/'falls_park_whitewater_albedo.png'));assert ww.shape==(2048,2048,4);assert np.mean(ww[:,:1024,3]>.22*255)>.25;assert np.any(ww[:,:,3]==0) and np.any(ww[:,:,3]>200)
report={'status':'PASS','validation':validate(O/'falls_park.glb'),'preserved_nonrock_terrain_triangles':int(keep.sum()),'removed_rounded_rock_triangles':int((~keep).sum()),'whitewater_triangles':len(accessor(n,nb,p['indices']))//3,'verified_downstream_uv_edges':flow_edges,'mist_markers':len(mists),'water_albedo_cell_mean_srgb':mean.tolist(),'checks':['Original BIN prefix exact','All original nodes, water and collider primitive records exact','Every non-rock terrain triangle index and all its attributes exact','Only water cell changed in original albedo atlas','Three PBR materials, dedicated masked whitewater, tangents and finite UVs','Fifteen mist markers distributed over five drops','Opaque/dry granite and whitewater masks validated']};(E/'codex-falls3-check.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
