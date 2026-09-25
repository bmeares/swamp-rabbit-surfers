"""Actual GLB collision clearance for the delivered trainer taxiing into the hangar."""
from pathlib import Path
import json,hashlib,sys
from validate_assets import read_glb,accessor,validate
name=sys.argv[1] if len(sys.argv)>1 else 'kgmu_hangar';approach=23 if name=='kgmu_hangar_large' else 14
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2';plane=validate(OUT/'vehicles/airplane.glb');lo,hi=plane['bounds_m'];flight_low=[lo[0],lo[1]+.15,lo[2]-approach];flight_high=[hi[0],hi[1]+.15,hi[2]]
p=OUT/('landmarks/'+name+'.glb');d,b=read_glb(p);checked=[]
for node in d['nodes']:
 if not node.get('name','').endswith('-colonly'):continue
 points=[v for pr in d['meshes'][node['mesh']]['primitives'] for v in accessor(d,b,pr['attributes']['POSITION'])];a=[min(v[i] for v in points) for i in range(3)];z=[max(v[i] for v in points) for i in range(3)]
 if node['name']=='apron-colonly':assert max(abs(v[1]-.15) for v in points)<1e-5;continue
 overlaps=all(flight_high[i]>a[i]+1e-5 and flight_low[i]<z[i]-1e-5 for i in range(3));assert not overlaps,('aircraft corridor blocked',node['name'],a,z);checked.append(node['name'])
assert len(checked)==4
report={'status':'PASS','hangar_sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'airplane_sha256':plane['sha256'],'trainer_span_m':hi[0]-lo[0],'trainer_height_m':hi[1]-lo[1],'taxi_corridor_aabb_m':[flight_low,flight_high],'nonintersecting_colliders':checked,'floor_y_m':.15}
(ROOT/('.claude/mailbox/game-v2-unreal/evidence/codex-airport-clearance'+('-large' if name.endswith('_large') else '')+'.json')).write_text(json.dumps(report,indent=2)+'\n');print('AIRPORT_CLEARANCE_PASS',report)
