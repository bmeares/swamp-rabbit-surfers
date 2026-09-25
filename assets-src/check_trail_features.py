"""Audit emitted trail dimensions, walkable planes, markers and optional mural."""
from pathlib import Path
import json,hashlib,numpy as np
from PIL import Image
from validate_assets import validate,read_glb,accessor
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2';E=R/'.claude/mailbox/game-v2-unreal/evidence';reports=[]
specs=['landmarks/srt_truss_bridge_30m','landmarks/srt_truss_bridge_60m','landmarks/springer_street_tunnel','landmarks/adaptive_sports_pavilion','props/trailhead_kiosk','props/trail_gate_bollards']
for spec in specs:
 path=O/(spec+'.glb');d,b=read_glb(path);r=validate(path);nodes={n.get('name'):n for n in d['nodes']}
 if 'srt_truss_bridge' in spec:
  span=int(spec.split('_')[-1][:-1]);assert abs(nodes['end']['translation'][0]-nodes['start']['translation'][0]-span)<1e-5
  colliders=[n for n in nodes if n.endswith('-colonly')];assert colliders==['deck-colonly']
  for pr in d['meshes'][nodes['deck-colonly']['mesh']]['primitives']:
   pts=np.array(accessor(d,b,pr['attributes']['POSITION']));ids=np.array(accessor(d,b,pr['indices'])).reshape(-1,3);assert np.allclose(pts[:,1],.2);assert abs(np.ptp(pts[:,0])-span)<1e-5;assert abs(np.ptp(pts[:,2])-4.2)<1e-5
   assert all(np.cross(pts[t[1]]-pts[t[0]],pts[t[2]]-pts[t[0]])[1]>0 for t in ids)
 if spec.endswith('springer_street_tunnel'):
  assert abs(nodes['entrance_north']['translation'][2]-nodes['entrance_south']['translation'][2]+40)<1e-4
  assert len([n for n in nodes if n.startswith('light_')])==10
  for pr in d['meshes'][nodes['mural']['mesh']]['primitives']:
   mat=d['materials'][pr['material']];assert mat['alphaMode']=='BLEND' and mat['pbrMetallicRoughness']['baseColorFactor'][3]==0
  assert d['extras']['neighborhood_selectable']['mural']['default_hidden']
 if spec.endswith('adaptive_sports_pavilion'):assert len([n for n in nodes if n.startswith('trishaw_bay_')])==3 and 'accessible_entry' in nodes
 if spec.endswith('trailhead_kiosk'):assert 'map_board' in nodes and 'read_point' in nodes
 if spec.endswith('trail_gate_bollards'):assert 'clear_passage' in nodes
 reports.append(r)
 if r['triangles']>3000:
  lod=path.with_stem(path.stem+'_lod1');reports.append(validate(lod))
for category in ['landmarks','props']:
 im=np.array(Image.open(O/category/'trail_atlas_emissive.png'));assert im[1100,1100].sum()>0
 mask=im.copy();mask[1024:1536,1024:1536]=0;assert not mask.any(),'Only lamp material can emit'
result={'status':'PASS','files':len(reports),'reports':reports};(E/'codex-trail-validation.json').write_text(json.dumps(result,indent=2)+'\n');print('TRAIL_FEATURES_PASS',len(reports))
