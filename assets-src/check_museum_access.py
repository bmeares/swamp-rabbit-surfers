"""Verify exported museum entrance markers and continuous ramp floor support."""
from pathlib import Path
import json,sys,hashlib,numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
names=['childrens_museum_upstate','upcountry_history_museum','greenville_county_museum_of_art','sigal_music_museum'];reports=[]
def floor_hits(tri,x,z):
 a=tri[:,0];b=tri[:,1]-a;c=tri[:,2]-a;det=b[:,0]*c[:,2]-b[:,2]*c[:,0];valid=abs(det)>1e-9
 u=np.divide((x-a[:,0])*c[:,2]-(z-a[:,2])*c[:,0],det,out=np.zeros_like(det),where=valid);v=np.divide(b[:,0]*(z-a[:,2])-b[:,2]*(x-a[:,0]),det,out=np.zeros_like(det),where=valid)
 keep=valid&(u>=-1e-5)&(v>=-1e-5)&(u+v<=1+1e-5);return (a[:,1]+u*b[:,1]+v*c[:,1])[keep]
for name in names:
 path=ROOT/'game/assets/v2/landmarks'/f'{name}.glb';d,b=read_glb(path);tri=[]
 for node in d['nodes']:
  if node.get('name') not in ['plaza-colonly','entry-colonly']:continue
  assert not node.get('translation') and not node.get('matrix')
  p=d['meshes'][node['mesh']]['primitives'][0];v=np.array(accessor(d,b,p['attributes']['POSITION']));idx=np.array(accessor(d,b,p['indices'])).reshape(-1,3);tri.extend(v[idx])
 tri=np.array(tri);entrance=next(n for n in d['nodes'] if n.get('name')=='entrance')['translation'];samples=[entrance]
 if name=='childrens_museum_upstate':samples.extend([(23.2,1.5*(1-t),-(16+6*t)) for t in np.linspace(0,1,61)])
 elif name=='sigal_music_museum':samples.extend([(2.2+4.8*t,.45*(1-t),-7.1) for t in np.linspace(0,1,61)])
 elif name=='greenville_county_museum_of_art':samples.extend([(-19+18.5*t,2*t,-15.2) for t in np.linspace(0,1,61)])
 errors=[]
 for x,y,z in samples:
  for dx,dz in [(0,0),(.3,0),(-.3,0),(0,.3),(0,-.3)]:
   # Main line heights are exact; offsets on sloping ramp use only support presence.
   hits=floor_hits(tri,x+dx,z+dz);assert len(hits),(name,'missing floor',x+dx,y,z+dz)
   if dx==dz==0:
    error=float(min(abs(hits-y)));assert error<1e-4,(name,'floor mismatch',x,y,z,hits);errors.append(error)
 assert any(n.get('name')=='light' for n in d['nodes'])
 reports.append({'asset':name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'entrance_godot_m':entrance,'floor_samples':len(samples)*5,'max_height_error_m':max(errors),'checks':'PASS entrance and ramp floor support; actual GLB'})
(E/'codex-museum-access.json').write_text(json.dumps(reports,indent=2)+'\n');print(json.dumps(reports,indent=2))
