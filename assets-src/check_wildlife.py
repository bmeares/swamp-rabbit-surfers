"""Delivered skin/clip audit, including actual evaluated deformation and loop seams."""
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.join(_os.path.dirname(_os.path.abspath(__file__)), '..', 'tools'))
import srs_write_gate; srs_write_gate.require('game/assets/v2/wildlife catalog + docs evidence')  # b36: writes only with --write
from pathlib import Path
import sys,json,math,hashlib,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import validate,read_glb,accessor
results=[];manifest=json.loads((P.SOURCE/'asset_manifest.json').read_text());catalog={}
for path in sorted((P.OUT/'wildlife').glob('*.glb')):
 name=path.stem;r=validate(path);d,b=read_glb(path);record=manifest['wildlife/'+name];assert record['sha256']==hashlib.sha256(path.read_bytes()).hexdigest();assert record['triangles']<6000
 if name.endswith('_lod1'):
  base,bb=read_glb(path.with_name(name[:-5]+'.glb'));assert d.get('skins')==base.get('skins');assert [a['name'] for a in d['animations']]==[a['name'] for a in base['animations']]
 clips=record['metadata']['animations'];assert set(clips)=={a['name'] for a in d.get('animations',[])};motion=[]
 if clips:
  assert len(d['skins'])==1
  for mesh in d['meshes']:
   for pr in mesh['primitives']:
    assert 'WEIGHTS_0' in pr['attributes'];weights=accessor(d,b,pr['attributes']['WEIGHTS_0']);assert all(abs(sum(w)-1)<1e-4 for w in weights)
  P.reset();bpy.ops.import_scene.gltf(filepath=str(path));rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');rig.animation_data_clear();meshes=[o for o in bpy.context.scene.objects if o.type=='MESH' and any(m.type=='ARMATURE' for m in o.modifiers)]
  def positions(frame):
   bpy.context.scene.frame_set(int(frame),subframe=frame-int(frame));bpy.context.view_layer.update();dep=bpy.context.evaluated_depsgraph_get();return [o.matrix_world@v.co for o in meshes for v in o.evaluated_get(dep).data.vertices]
  for clip in clips:
   action=bpy.data.actions[clip];rig.animation_data_create();rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0];start,end=action.frame_range
   first=positions(start);last=positions(end);seam=max((a-b).length for a,b in zip(first,last));mx=0;lo=999;hi=-999
   for j in range(13):
    p=positions(start+(end-start)*j/12);assert all(math.isfinite(c) for v in p for c in v);mx=max(mx,max((a-b).length for a,b in zip(first,p)));lo=min(lo,min(v.z for v in p));hi=max(hi,max(v.z for v in p))
   assert mx>1e-5,(name,clip,'no evaluated motion')
   if not name.startswith('butterfly_'):assert lo>-.01,(name,clip,'ground penetration',lo)
   if record['metadata'].get('looping',{}).get(clip):assert seam<1e-4,(name,clip,'loop seam',seam)
   motion.append({'clip':clip,'duration_s':(end-start)/bpy.context.scene.render.fps,'max_motion_m':mx,'loop_seam_m':seam,'min_height_m':lo,'max_height_m':hi})
  if name=='dog':
   mark=bpy.data.objects['leash_attach'];assert mark.parent==rig and mark.parent_type=='BONE';positions(start);assert all(math.isfinite(c) for c in mark.matrix_world.translation)
 results.append({'asset':name,'triangles':record['triangles'],'sha256':record['sha256'],'clips':motion,'status':'PASS'})
 if not name.endswith('_lod1'):
  item=dict(record);lod=manifest.get('wildlife/'+name+'_lod1');
  if lod:item['lod1']={'asset':lod['asset'],'triangles':lod['triangles'],'sha256':lod['sha256']}
  catalog[name]=item
(P.OUT/'wildlife/wildlife_catalog.json').write_text(json.dumps({'schema_version':1,'coordinate_system':'metres; Godot +Y up, -Z front','assets':catalog},indent=2)+'\n');(P.EVIDENCE/'codex-wildlife-validation.json').write_text(json.dumps({'status':'PASS','assets':results},indent=2)+'\n');print('WILDLIFE_PASS',len(results),sum(len(r['clips']) for r in results))
