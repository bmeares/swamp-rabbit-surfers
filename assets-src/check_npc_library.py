"""Every skinned component in every library clip must pass the deformation gate."""
from pathlib import Path
import sys,json,bpy,numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
reports=[];coverage=[];prefix='codex-npc-lod1' if any(x.endswith('_lod1') for x in sys.argv) else 'codex-npc-c'
for name in sys.argv[sys.argv.index('--')+1:]:
 P.reset();bpy.ops.import_scene.gltf(filepath=str(P.OUT/'npc'/(name+'.glb')));rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');meshes=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.parent==rig];cache={}
 for o in meshes:
  v=np.array([v.co[:] for v in o.data.vertices]);e=np.array([e.vertices[:] for e in o.data.edges]);l=np.linalg.norm(v[e[:,0]]-v[e[:,1]],axis=1);cache[o.name]=(e,l,l>.004)
 # A per-mesh stretch gate cannot detect missing geometry between selectable pieces.
 # Check axial coverage using vertices owned by each forearm/hand across body+outfit.
 candidates={}
 for o in meshes:
  if o.name!='body' and not o.name.startswith('outfit_'):continue
  for side in ['L','R']:
   groups={g.index for g in o.vertex_groups if g.name in ('forearm.'+side,'hand.'+side)}
   candidates[o.name,side]=np.array([(o.matrix_world@v.co)[:] for v in o.data.vertices if sum(w.weight for w in v.groups if w.group in groups)>.15])
 for outfit in [o.name for o in meshes if o.name.startswith('outfit_')]:
  for side in ['L','R']:
   bone=rig.data.bones['forearm.'+side];head=rig.matrix_world@bone.head_local;tail=rig.matrix_world@bone.tail_local;axis=np.array((tail-head)[:]);length=np.linalg.norm(axis);axis/=length
   vertices=np.concatenate([candidates['body',side],candidates[outfit,side]])
   axial=(vertices-np.array(head[:]))@axis;axial=np.sort(axial[(axial>.05*length)&(axial<.98*length)])
   gap=float(np.max(np.diff(axial))) if len(axial)>1 else length
   coverage.append({'library':name,'outfit':outfit,'side':side,'max_forearm_axial_gap_m':gap,'forearm_length_m':float(length)})
   assert gap<length*.25,(name,outfit,side,'missing forearm surface',gap,length)
 for action in bpy.data.actions:
  rig.animation_data_create();rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0];high={o.name:0 for o in meshes}
  for frame in np.linspace(*action.frame_range,5):
   bpy.context.scene.frame_set(int(frame));deps=bpy.context.evaluated_depsgraph_get()
   for o in meshes:
    e,l,valid=cache[o.name]
    if not np.any(valid):continue
    v=np.array([v.co[:] for v in o.evaluated_get(deps).data.vertices]);length=np.linalg.norm(v[e[:,0]]-v[e[:,1]],axis=1);stretch=float(np.max(length[valid]/l[valid]));high[o.name]=max(high[o.name],stretch)
  for mesh,value in high.items():
   reports.append({'library':name,'component':mesh,'clip':action.name,'max_edge_stretch':value})
   if value>=8:print('DEFORMATION_FAIL',name,mesh,action.name,value,flush=True)
(P.EVIDENCE/(prefix+'-component-coverage.json')).write_text(json.dumps(coverage,indent=2));print('MAX',max(r['max_edge_stretch'] for r in reports));(P.EVIDENCE/(prefix+'-deformation.json')).write_text(json.dumps(reports,indent=2));assert all(r['max_edge_stretch']<8 for r in reports);print('LIBRARY_DEFORMATION_PASS',len(reports))
