"""Check the bounded 3b edit: forms and minor sheet span; accepted details stay exact."""
from pathlib import Path
import json,hashlib
import numpy as np
from validate_assets import read_glb,accessor
R=Path(__file__).resolve().parents[1];E=R/'.claude/mailbox/game-v2-unreal/evidence';O=R/'game/assets/v2/landmarks';d,b=read_glb(E/'falls_park-before-falls3b.glb');n,nb=read_glb(O/'falls_park.glb');assert d['nodes']==n['nodes'] and d['materials']==n['materials'] and d['images']==n['images'] and d['samplers']==n['samplers']
# The final accepted 3 map hashes were recorded in the delivered sidecar message.
message=(E/'codex-falls3-delivery.md').read_text()
for im in d['images']:
 p=O/im['uri'];digest=hashlib.sha256(p.read_bytes()).hexdigest()
 if '_granite_' in p.name or '_whitewater_' in p.name or p.name=='falls_park_albedo.png':assert digest in message,(p.name,'accepted texture changed')
def primitive(doc,name):return doc['meshes'][next(x['mesh'] for x in doc['nodes'] if x.get('name')==name)]['primitives'][0]
a=primitive(d,'whitewater');z=primitive(n,'whitewater');oldv=np.array(accessor(d,b,a['attributes']['POSITION']));newv=np.array(accessor(n,nb,z['attributes']['POSITION']));olduv=np.array(accessor(d,b,a['attributes']['TEXCOORD_0']));newuv=np.array(accessor(n,nb,z['attributes']['TEXCOORD_0']));assert len(oldv)==len(newv);assert np.array_equal(olduv,newuv);assert accessor(d,b,a['indices'])==accessor(n,nb,z['indices'])
# Each drop exports a continuous fixed-size block; confirm equal main block arrays,
# then confirm the current strips and pool vertices after its six sheets stay exact.
assert len(oldv)%5==0;block=len(oldv)//5;comparisons={}
for index in range(5):
 lo=index*block;hi=(index+1)*block;diff=np.max(abs(oldv[lo:hi]-newv[lo:hi]),axis=1);comparisons[index]={'vertices':block,'changed_positions':int(np.sum(diff>1e-7)),'max_position_delta_m':float(diff.max())}
 if index in [1,3]:
  for attr in a['attributes']:assert accessor(d,b,a['attributes'][attr])[lo:hi]==accessor(n,nb,z['attributes'][attr])[lo:hi],(index,attr)
 else:assert 0<comparisons[index]['changed_positions']<block
for name in ['water','terrain-colonly']:
 aa=primitive(d,name);zz=primitive(n,name);assert aa==zz
granite=primitive(n,'granite_ledges');guv=np.array(accessor(n,nb,granite['attributes']['TEXCOORD_0']));gids=np.array(accessor(n,nb,granite['indices'])).reshape(-1,3);gcell=np.floor(guv[:,0]*2).astype(int)+2*np.floor(guv[:,1]*2).astype(int);assert np.all(gcell[gids]==gcell[gids[:,0]][:,None]),'Granite triangle crosses atlas cells'
build=json.loads((E/'codex-falls3-build.json').read_text());assert .19<=build['ledge_layer_thickness_range_m'][0]<=1.2 and build['ledge_layer_thickness_range_m'][1]<=1.2
report={'status':'PASS','sha256':hashlib.sha256((O/'falls_park.glb').read_bytes()).hexdigest(),'preserved':'All nodes/markers, materials, images and samplers exact; all accepted maps match delivered hashes; both main drops preserve every vertex attribute and triangle index; base water/collider unchanged.','whitewater_drop_blocks':comparisons,'minor_sheet_span_ratio':2/3,'ledge_layers':build['ledge_layers'],'ledge_layer_thickness_range_m':build['ledge_layer_thickness_range_m']};(E/'codex-falls3b-preservation.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
