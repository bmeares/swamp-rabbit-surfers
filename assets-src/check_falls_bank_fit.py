"""Check delivered bank/collider perimeter and preserved water coordinates."""
from pathlib import Path
import json,hashlib,math
from validate_assets import read_glb,accessor
import falls_bank_fit as B
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
path=ROOT/'game/assets/v2/landmarks/falls_park.glb';doc,buf=read_glb(path)
def positions(name):
    node=next(n for n in doc['nodes'] if n.get('name')==name)
    return [accessor(doc,buf,p['attributes']['POSITION']) for p in doc['meshes'][node['mesh']]['primitives']]
points=positions('terrain-colonly')[0];visual=positions('falls_park_terrain')[0]
# Blender Y=-Godot Z. At channel mouths the accepted river/gorge is deliberately retained.
checks=[]
for x,y,z in points:
    if abs(abs(x)-62)>.001 and abs(abs(z)-40)>.001:continue
    river_width=10+8*max(0,min(1,(-z+24)/30))
    if abs(x)<river_width+10:continue
    expected=B.sample(x,-z);error=abs(y-expected);assert error<1e-5,(x,z,y,expected)
    checks.append({'x':x,'z':z,'actual_y':y,'expected_y':expected,'error_m':error})
assert len(checks)>100
# Both render surface and physics contain exactly the same sampled ground positions.
rounded=lambda p:tuple(round(v,4) for v in p)
visual_points=set(map(rounded,visual));missing=[p for p in points if rounded(p) not in visual_points];assert not missing,len(missing)
water=positions('water');whash=hashlib.sha256(json.dumps(water).encode()).hexdigest();baseline=json.loads((E/'codex-falls-2c-water-baseline.json').read_text());assert whash==baseline['positions_sha256'],'accepted water positions changed'
corners={}
for name,(x,z) in {'NW':(-62,-40),'NE':(62,-40),'SW':(-62,40),'SE':(62,40)}.items():
    p=next(p for p in points if p[0]==x and p[2]==z);assert abs(p[1]-B.DATA['corners'][name])<1e-5;corners[name]=p[1]
r={'status':'PASS','grid_sha256':B.SHA256,'glb_sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'perimeter_samples':len(checks),'max_perimeter_error_m':max(c['error_m'] for c in checks),'corners_godot_y_m':corners,'collider_vertices_on_visual_surface':len(points),'water_position_sha256':whash,'water_positions_unchanged':True,'channel_mouth_exception':'Accepted river profile retained; full grid conformity begins ten meters outside channel width.','samples':checks}
(E/'codex-falls-2d-bank-validation.json').write_text(json.dumps(r,indent=2)+'\n');print('BANK_FIT_PASS',len(checks),r['max_perimeter_error_m'],corners)
