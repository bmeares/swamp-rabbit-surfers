"""Check exported Fluor-b field preservation, flush ground and connected concourse."""
from pathlib import Path
import sys,json,math,hashlib
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
path=ROOT/'game/assets/v2/landmarks/fluor_field.glb';doc,buf=read_glb(path)
def primitive(name):
 n=next(n for n in doc['nodes'] if n.get('name')==name);assert not n.get('translation') and not n.get('matrix'),(name,'unexpected transform')
 return doc['meshes'][n['mesh']]['primitives'][0]
def tris(name):
 p=primitive(name);v=np.array(accessor(doc,buf,p['attributes']['POSITION']));idx=np.array(accessor(doc,buf,p['indices'])).reshape(-1,3);return v[idx]
def hits(tri,x,z):
 a=tri[:,0];b=tri[:,1]-a;c=tri[:,2]-a;det=b[:,0]*c[:,2]-b[:,2]*c[:,0];ok=np.abs(det)>1e-9
 u=np.divide((x-a[:,0])*c[:,2]-(z-a[:,2])*c[:,0],det,out=np.zeros_like(det),where=ok)
 v=np.divide(b[:,0]*(z-a[:,2])-b[:,2]*(x-a[:,0]),det,out=np.zeros_like(det),where=ok)
 keep=ok&(u>=-1e-5)&(v>=-1e-5)&(u+v<=1+1e-5)
 return (a[:,1]+u*b[:,1]+v*c[:,1])[keep]
baseline=json.loads((E/'codex-fluor-b-surface-baseline.json').read_text());p=primitive('playing_surface')
current={k:accessor(doc,buf,v) for k,v in p['attributes'].items()};current['indices']=accessor(doc,buf,p['indices'])
assert json.loads(json.dumps(current))==baseline,'Accepted field changed'
field=tris('field-colonly');ground=tris('flush_perimeter_ground');walk=tris('stands-colonly');barriers=tris('field_barrier-colonly')
assert np.max(np.abs(ground[:,:,1]))<1e-6 and np.max(np.abs(field[:,:,1]))<1e-6
# Every exact field-edge point is also on the flush perimeter mesh.
flat_ground=ground.reshape(-1,3)
for v in np.unique(field.reshape(-1,3),axis=0):assert np.min(np.linalg.norm(flat_ground-v,axis=1))<1e-5
samples=[]
# Midpoints of chords, matching the polygonal concourse surface rather than a smooth circle.
def radial(r,a):return np.array([r*math.sin(a),-43+r*math.cos(a)])
for i in range(40):
 a0=math.radians(68+i*224/40);a1=math.radians(68+(i+1)*224/40)
 for t in [.01,.25,.5,.75,.99]:
  p=radial(42,a0)*(1-t)+radial(42,a1)*t;samples.append((p[0],5,-p[1]))
for sign,angle in [(1,68),(-1,292)]:
 a=radial(24,math.radians(angle));end=np.array([sign*94/math.sqrt(2),-43+94/math.sqrt(2)]);t=(end-a)/np.linalg.norm(end-a);n=np.array([sign*abs(t[1]),-abs(t[0])]);p0=radial(42,math.radians(angle));p1=end+n*10
 for f in np.linspace(0,1,101):
  p=p0*(1-f)+p1*f;samples.append((p[0],5*(1-f),-p[1]))
for x in np.linspace(-85,-74.5,43):samples.append((x,0,-23))
max_error=0
for x,y,z in samples:
 h=hits(walk,x,z);assert len(h),(x,y,z,'missing walk surface')
 err=float(np.min(np.abs(h-y)));assert err<.01,(x,y,z,'floor differs from intended ramp by >1cm',h);max_error=max(max_error,err)
 # Player centre + cardinal offsets must not touch solid boundary above the floor.
 for dx,dz in [(0,0),(.35,0),(-.35,0),(0,.35),(0,-.35)]:
  h=hits(barriers,x+dx,z+dz);assert not (len(h) and np.min(h)<y+1.9 and np.max(h)>y+.1),(x,y,z,'barrier in walk route',h)
result={'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'checks':'PASS','accepted_field_arrays_exactly_unchanged':True,'flush_ground_max_height_m':float(np.max(np.abs(ground[:,:,1]))),'route_samples':len(samples),'route_player_radius_m':.35,'route_height_error_m':max_error,'colliders':['field-colonly','stands-colonly','field_barrier-colonly'],'limit':'Geometric GLB checks and Blender previews; Godot movement/import review remains with Fable.'}
(E/'codex-fluor-b-enclosure-check.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result,indent=2))
