"""Re-import all clips and measure continuity at elbows, wrists, knees, ankles."""
from pathlib import Path
import bpy,json,sys
ROOT=Path(__file__).resolve().parents[1]
paths=[Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:]] if '--' in sys.argv else sorted((ROOT/'game/assets/v2/rider').glob('*.glb'))
reports=[]
for path in paths:
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path))
    rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
    for action in bpy.data.actions:
        if action.name=='Animation':continue
        rig.animation_data_create();rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0]
        max_gap=0
        for frame in range(int(action.frame_range[0]),int(action.frame_range[1])+1):
            bpy.context.scene.frame_set(frame)
            for side in ['L','R']:
                for parent,child in [('upper_arm','forearm'),('forearm','hand'),('thigh','shin'),('shin','foot')]:
                    gap=(rig.pose.bones[parent+'.'+side].tail-rig.pose.bones[child+'.'+side].head).length
                    max_gap=max(max_gap,gap)
                    assert gap<.004,(path.name,action.name,frame,parent,side,gap)
        reports.append({'file':path.name,'clip':action.name,'max_joint_gap_m':round(max_gap,6)})
(ROOT/'.claude/mailbox/game-v2-unreal/evidence'/('codex-'+('npc' if paths[0].parent.name=='npc' else 'rider')+('-lod1' if all(p.stem.endswith('_lod1') for p in paths) else '')+'-pose-check.json')).write_text(json.dumps(reports,indent=2)+'\n');print('POSE_CHECK_PASS',len(reports))
