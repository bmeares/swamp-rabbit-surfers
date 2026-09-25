"""Measure delivered sit hip heights for engine stool placement."""
from pathlib import Path
import bpy,json
ROOT=Path(__file__).resolve().parents[1]
reports=[]
for path in sorted((ROOT/'game/assets/v2/npc').glob('*.glb')):
    if '_' not in path.stem and path.stem not in ['child','elder']:continue
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path))
    rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');action=bpy.data.actions.get('sit')
    rig.animation_data_create();rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0]
    bpy.context.scene.frame_set(1)
    height=(rig.matrix_world@rig.pose.bones['hips'].head).z
    reports.append({'file':path.name,'sit_hip_above_root_m':height,'root_offset_for_hip_at_058_m':.58-height})
(ROOT/'.claude/mailbox/game-v2-unreal/evidence/codex-npc-b-seat-heights.json').write_text(json.dumps(reports,indent=2)+'\n');print('SEAT_HEIGHTS',reports)
