"""JSON-only marker additions; preserve original GLB binary and existing records."""
from pathlib import Path
import json,math,struct,hashlib,copy,fcntl
from validate_assets import read_glb,validate
R=Path(__file__).resolve().parents[1];E=R/'.claude/mailbox/game-v2-unreal/evidence'
half=106/180;radius=91.85
specs={'vehicles/trishaw':{'seat':[0,.64,-.79]},'landmarks/liberty_bridge':{key:[sign*radius*math.sin(half),1.13,90-radius*math.cos(half)] for key,sign in [('deck_line_a',-1),('deck_line_b',1)]}}
reports=[]
for spec,markers in specs.items():
 path=R/'game/assets/v2'/(spec+'.glb');d,b=read_glb(path);old=copy.deepcopy(d);oldhash=hashlib.sha256(path.read_bytes()).hexdigest();names={n.get('name') for n in d['nodes']};assert not (names & markers.keys()),'Already patched; do not duplicate markers'
 for name,position in markers.items():
  i=len(d['nodes']);d['nodes'].append({'name':name,'translation':position});d['scenes'][d.get('scene',0)]['nodes'].append(i)
 contract={'positions_godot_m':markers,'revision':'event markers a','meaning':'Passenger pelvis centered over cushion' if 'trishaw' in spec else 'Endpoints of convex rail; use arc metadata, not straight chord'}
 if 'liberty_bridge' in spec:contract['rail_arc_godot']={'center_xz_m':[0,90],'radius_m':radius,'half_angle_radians':half,'height_y_m':1.13,'parameterization':'x=radius*sin(t), z=90-radius*cos(t), t=-half_angle..+half_angle'}
 d.setdefault('extras',{})['event_markers']=contract
 encoded=json.dumps(d,separators=(',',':')).encode();encoded+=b' '*(-len(encoded)%4);path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(encoded)+len(b))+struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(b),b'BIN\0')+b)
 nd,nb=read_glb(path);assert b==nb and old['nodes']==nd['nodes'][:len(old['nodes'])]
 for key in old:
  if key not in ['nodes','scenes','extras']:assert old[key]==nd[key],key
 result=validate(path);result.update(before_sha256=oldhash,binary_preserved=True,all_existing_nodes_preserved=True,markers=contract);reports.append(result)
 with (R/'assets-src/asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);report=m[spec];report.update(sha256=result['sha256'],bytes=path.stat().st_size);report['metadata']['event_markers']=contract;f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
 (E/('codex-'+path.stem+'.json')).write_text(json.dumps(report,indent=2)+'\n')
(E/'codex-event-markers.json').write_text(json.dumps({'status':'PASS','reports':reports},indent=2)+'\n');print('EVENT_MARKERS_PASS',len(reports))
