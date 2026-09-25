"""Read-back deformation check catches weight-field discontinuities that rig tests cannot."""
from pathlib import Path
import sys,json
import bpy,numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
results=[]
paths=[Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:]] if '--' in sys.argv else [P.OUT/'rider'/('rider_'+outfit+'.glb') for outfit in ['casual','cycling','furman']]
for path in paths:
    outfit=path.stem
    P.reset();bpy.ops.import_scene.gltf(filepath=str(path))
    rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');mesh=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    # Imported rest geometry already has applied exporter transforms.
    verts=np.array([v.co[:] for v in mesh.data.vertices]);edges=np.array([e.vertices[:] for e in mesh.data.edges]);length=np.linalg.norm(verts[edges[:,0]]-verts[edges[:,1]],axis=1);valid=length>.004
    for action in bpy.data.actions:
        rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0]
        high=0
        for frame in np.linspace(*action.frame_range,5):
            bpy.context.scene.frame_set(int(frame));deps=bpy.context.evaluated_depsgraph_get();ev=mesh.evaluated_get(deps);v=np.array([p.co[:] for p in ev.data.vertices]);current=np.linalg.norm(v[edges[:,0]]-v[edges[:,1]],axis=1)
            ratio=current/np.maximum(length,.004)
            if np.max(ratio)>8:
                ix=int(np.argmax(ratio));print('BAD_EDGE',action.name,frame,ratio[ix],[(verts[int(vi)].tolist(),[(mesh.vertex_groups[g.group].name,g.weight) for g in mesh.data.vertices[int(vi)].groups]) for vi in edges[ix]],flush=True)
            high=max(high,float(np.max(current[valid]/length[valid])))
        results.append({'outfit':outfit,'clip':action.name,'max_edge_stretch':high});assert high<8,(outfit,action.name,'weight discontinuity',high)
(P.EVIDENCE/('codex-'+('npc' if paths[0].parent.name=='npc' else 'rider')+('-lod1' if all(p.stem.endswith('_lod1') for p in paths) else '')+'-deformation.json')).write_text(json.dumps(results,indent=2));print('DEFORMATION_PASS',len(results))
