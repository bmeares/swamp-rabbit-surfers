"""Townhouse mask isolation, six-metre unit spacing and every stoop approach."""
from pathlib import Path
import sys,json
import numpy as np
from PIL import Image
from validate_assets import read_glb,accessor
# Avoid importing a checker with side effects: this barycentric helper is local.
def height(tri,x,z):
 a,b,c=tri;den=(b[2]-c[2])*(a[0]-c[0])+(c[0]-b[0])*(a[2]-c[2])
 if abs(den)<1e-10:return None
 u=((b[2]-c[2])*(x-c[0])+(c[0]-b[0])*(z-c[2]))/den;v=((c[2]-a[2])*(x-c[0])+(a[0]-c[0])*(z-c[2]))/den;w=1-u-v
 return u*a[1]+v*b[1]+w*c[1] if min(u,v,w)>-1e-6 else None
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2/buildings';E=R/'.claude/mailbox/game-v2-unreal/evidence';mask=np.asarray(Image.open(O/'townhouse_door_mask.png'))[:,:,0];reports=[]
for units in [3,5]:
 name=f'townhouse_row_{units}';d,b=read_glb(O/(name+'.glb'));meta=json.loads((E/f'codex-{name}.json').read_text())['metadata'];assert meta['unit_width_m']==6 and meta['footprint_m'][0]==units*6;assert all(abs(b-a-6)<1e-6 for a,b in zip(meta['entrance_x_m'],meta['entrance_x_m'][1:]));assert d['extras']['auxiliary_textures']['door_color_mask']=='townhouse_door_mask.png';assert len([n for n in d['nodes'] if n.get('name','').startswith('door_')])==units
 door_vertices=0
 for n in d['nodes']:
  if not n.get('name','').startswith('door_'):continue
  for p in d['meshes'][n['mesh']]['primitives']:
   for u,v in accessor(d,b,p['attributes']['TEXCOORD_0']):assert mask[min(2047,int(v*2048)),min(2047,int(u*2048))]==255;door_vertices+=1
 for n in d['nodes']:
  if 'mesh' not in n or n.get('name','').startswith('door_') or n.get('name','').endswith('-colonly'):continue
  for p in d['meshes'][n['mesh']]['primitives']:
   for u,v in accessor(d,b,p['attributes']['TEXCOORD_0']):assert mask[min(2047,int(v*2048)),min(2047,int(u*2048))]==0,(name,n['name'],'mask leaks to non-door')
 n=next(n for n in d['nodes'] if n.get('name')=='porch-colonly');tris=[]
 for p in d['meshes'][n['mesh']]['primitives']:
  vs=accessor(d,b,p['attributes']['POSITION']);ix=[i[0] for i in accessor(d,b,p['indices'])];tris += [[vs[j] for j in ix[i:i+3]] for i in range(0,len(ix),3)]
 samples=0
 for ex in meta['entrance_x_m']:
  for dx in [-.65,0,.65]:
   for i in range(36):
    dist=.4+i*.05
    if min(abs(dist-v) for v in [1.4,1.8])<.001:continue
    expected=.45 if dist<1.4 else .3 if dist<1.8 else .15;found=[v for t in tris if (v:=height(t,ex+dx,-6-dist)) is not None];assert found and abs(max(found)-expected)<1e-6,(name,ex,dist,found);samples+=1
 reports.append({'name':name,'unit_width_m':6,'independent_door_meshes':units,'mask_covered_door_vertices':door_vertices,'supported_stoop_samples':samples})
(E/'codex-townhouse-contract-check.json').write_text(json.dumps({'status':'PASS','assets':reports},indent=2)+'\n');print('TOWNHOUSE_CONTRACT_PASS',reports)
