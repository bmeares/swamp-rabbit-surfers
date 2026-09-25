"""Minimal edge-local skin-weight corrections against sampled delivered LBS poses."""
import bpy,numpy as np

def poses(rig):
 bones=list(rig.data.bones);names=[b.name for b in bones];inv=[b.matrix_local.inverted() for b in bones];result=[]
 for action in bpy.data.actions:
  rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0]
  for frame in np.linspace(*action.frame_range,5):
   bpy.context.scene.frame_set(int(frame));result.append([np.array(rig.pose.bones[n].matrix@m) for n,m in zip(names,inv)])
 rig.animation_data.action=None
 for b in rig.pose.bones:b.matrix_basis.identity()
 return names,np.array(result)

def repair(obj,pose_data):
 names,matrices=pose_data;groups={g.index:names.index(g.name) for g in obj.vertex_groups if g.name in names};verts=np.array([v.co[:] for v in obj.data.vertices]);weights=np.zeros((len(verts),len(names)))
 for v in obj.data.vertices:
  for group in v.groups:
   if group.group in groups:weights[v.index,groups[group.group]]=group.weight
 weights/=weights.sum(axis=1)[:,None];original=weights.copy()
 order=np.argsort(weights,axis=1);np.put_along_axis(weights,order[:,:-4],0,axis=1);weights/=weights.sum(axis=1)[:,None]
 edges=np.array([e.vertices[:] for e in obj.data.edges]);length=np.linalg.norm(verts[edges[:,0]]-verts[edges[:,1]],axis=1);edges=edges[length>.004];length=length[length>.004]
 hp=np.column_stack((verts,np.ones(len(verts))));transformed=np.einsum('pbij,nj->pnbi',matrices[:,:,:3,:],hp,optimize=True)
 for iteration in range(80):
  deformed=np.einsum('pnbi,nb->pni',transformed,weights,optimize=True);ratio=np.max(np.linalg.norm(deformed[:,edges[:,0]]-deformed[:,edges[:,1]],axis=2)/length[None,:],axis=0);bad=edges[ratio>7.5]
  if not len(bad):break
  target=np.zeros_like(weights);count=np.zeros(len(weights));mid=(weights[bad[:,0]]+weights[bad[:,1]])*.5
  for side in [0,1]:np.add.at(target,bad[:,side],mid);np.add.at(count,bad[:,side],1)
  selected=count>0;weights[selected]=.3*weights[selected]+.7*target[selected]/count[selected,None]
  # GLTF keeps four influences; optimize that same constrained representation.
  order=np.argsort(weights,axis=1);np.put_along_axis(weights,order[:,:-4],0,axis=1);weights/=weights.sum(axis=1)[:,None]
 assert ratio.max()<7.8,(obj.name,'LOD weight correction did not converge',float(ratio.max()))
 changed=np.where(np.max(np.abs(weights-original),axis=1)>1e-6)[0]
 for vi in changed:
  for group in obj.vertex_groups:group.remove([int(vi)])
  for bi in np.where(weights[vi]>1e-7)[0]:obj.vertex_groups[names[int(bi)]].add([int(vi)],float(weights[vi,bi]),'REPLACE')
 print('LOD_WEIGHT_REPAIR',obj.name,'vertices',len(changed),'max_stretch',float(ratio.max()),'iterations',iteration,flush=True)
