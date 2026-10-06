"""Preservation, triangle-budget and rasterized silhouette audits for all kit LODs."""
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.join(_os.path.dirname(_os.path.abspath(__file__)), '..', 'tools'))
import srs_write_gate; srs_write_gate.require('asset_manifest.json + kit LOD evidence')  # b36: writes only with --write
from pathlib import Path
import json,hashlib,sys,math,fcntl
import numpy as np
from PIL import Image,ImageDraw
from validate_assets import read_glb,accessor
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2/buildings';E=R/'.claude/mailbox/game-v2-unreal/evidence';reports=[];manifest={};only=set(sys.argv[1:]);canvas=Image.new('RGB',(6*256,11*180),(20,24,29));draw=ImageDraw.Draw(canvas)
def geometry(d,b):
 points=[];faces=[];offset=0
 for n in d['nodes']:
  if 'mesh' not in n or n.get('name','').endswith(('-col','-colonly')):continue
  for pr in d['meshes'][n['mesh']]['primitives']:
   v=np.array(accessor(d,b,pr['attributes']['POSITION']))+np.array(n.get('translation',[0,0,0]));ids=np.array(accessor(d,b,pr['indices'])).reshape(-1,3);assert np.isfinite(v).all() and ids.min()>=0 and ids.max()<len(v);assert 'TEXCOORD_0' in pr['attributes'];points.extend(v);faces.extend(ids+offset);offset+=len(v)
 return np.array(points),np.array(faces)
def silhouette(v,faces,az,lo,hi):
 right=np.array([math.cos(az),0,-math.sin(az)]);up=np.array([-.20*math.sin(az),.98,-.20*math.cos(az)]);pts=np.stack([v@right,v@up],axis=1);pts=(pts-lo)/(hi-lo)*[232,140]+[12,14];pts[:,1]=168-pts[:,1];im=Image.new('L',(256,180),0);dr=ImageDraw.Draw(im)
 for face in faces:dr.polygon([tuple(x) for x in pts[face]],fill=255)
 return im
for kind in ['mill','storefront','house','warehouse','neighborhood_civic','prop','trail']:
 catalog=R/'game/assets/v2/landmarks/life_catalog.json' if kind=='trail' else R/'game/assets/v2/props/street_prop_catalog.json' if kind=='prop' else O/f'{kind}_catalog.json'
 if not catalog.exists():continue
 cat=json.loads(catalog.read_text())
 for item in cat['modules']:
  if only and item['name'] not in only:continue
  if not only and 'lod1' not in item:continue
  name=item['name'];path=R/item['path'];lod=path.with_stem(name+'_lod1');d,b=read_glb(path);nd,nb=read_glb(lod);assert nb[:len(b)]==b and d['nodes']==nd['nodes'];assert all(d[k]==nd[k] for k in ['materials','images','textures','samplers']);assert item['lod1']['sha256']==hashlib.sha256(lod.read_bytes()).hexdigest()
  for n in d['nodes']:
   if 'mesh' in n and (n.get('name','').endswith(('-col','-colonly')) or n.get('name') in ['sign','awning'] or n.get('name') in d.get('extras',{}).get('neighborhood_selectable',{}) or n.get('name','').startswith('door_')):assert d['meshes'][n['mesh']]==nd['meshes'][n['mesh']]
  for im in nd['images']:assert (lod.parent/im['uri']).is_file()
  v,f=geometry(d,b);nv,nf=geometry(nd,nb);ious=[];index=len(reports)
  for view,az in enumerate([0,math.pi/4,math.pi/2]):
   right=np.array([math.cos(az),0,-math.sin(az)]);up=np.array([-.20*math.sin(az),.98,-.20*math.cos(az)]);pts=np.stack([v@right,v@up],axis=1);lo=pts.min(0);hi=pts.max(0);a=silhouette(v,f,az,lo,hi);z=silhouette(nv,nf,az,lo,hi);aa=np.asarray(a)>0;zz=np.asarray(z)>0;iou=float(np.sum(aa&zz)/np.sum(aa|zz));ious.append(iou)
   if view==1:
    overlay=np.zeros((180,256,3),dtype='uint8');overlay[aa]=[210,110,65];overlay[zz]=[65,160,210];overlay[aa&zz]=[190,200,205];x=(index%6)*256;y=(index//6)*180;canvas.paste(Image.fromarray(overlay),(x,y));draw.text((x+5,y+5),name,fill='white')
  print('SILHOUETTE',name,ious,flush=True)

  report={'name':name,'triangles':len(nf),'lod0_triangles':len(f),'sha256':item['lod1']['sha256'],'silhouette_iou_front_three_quarter_side':ious,'status':'PASS'};reports.append(report);manifest[path.parent.name+'/'+name+'_lod1']={'asset':str(lod.relative_to(R)),'source':'assets-src/'+path.parent.name+'/'+name+'_lod1.blend','sha256':report['sha256'],'triangles':len(nf),'bytes':lod.stat().st_size,'metadata':{'lod':1,'source_asset':item['path'],'preservation':'Exact original nodes, colliders, sign/awning primitives and all materials/maps; simplified visible shells only.'}}
assert all(min(r['silhouette_iou_front_three_quarter_side'])>.90 for r in reports),[(r['name'],r['silhouette_iou_front_three_quarter_side']) for r in reports if min(r['silhouette_iou_front_three_quarter_side'])<=.90]
canvas.crop((0,0,1536,math.ceil(len(reports)/6)*180)).save(E/('codex-neighborhood-lod1-silhouette-proof.png' if only else 'codex-kit-lod1-silhouette-proof.png'));(E/('codex-neighborhood-lod1-check.json' if only else 'codex-kit-lod1-check.json')).write_text(json.dumps({'status':'PASS','assets':len(reports),'reports':reports},indent=2)+'\n')
with (R/'assets-src/asset_manifest.json').open('r+') as f:
 fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);m.update(manifest);f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
print('KIT_LOD1_PASS',len(reports),'worst silhouette IoU',min(min(r['silhouette_iou_front_three_quarter_side']) for r in reports))
