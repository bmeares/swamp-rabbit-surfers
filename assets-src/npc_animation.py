"""Proportion-aware looping social and locomotion clips for adult, child and elder rigs."""
import math,bpy
from mathutils import Vector
from geometry import segment_pose,solve_joint

def animate(rig,age='adult'):
    data=rig.data.bones;hip0=data['hips'].head_local.copy();spine_len=data['spine'].length;hips_len=data['hips'].length;neck_len=data['neck'].length;head_len=data['head'].length
    lengths={side:(data['thigh.'+side].length,data['shin.'+side].length,data['upper_arm.'+side].length,data['forearm.'+side].length) for side in ['L','R']}
    scale=hip0.z/.98
    durations={'idle':72 if age=='elder' else 40 if age=='child' else 48,'walk':32 if age=='elder' else 22 if age=='child' else 24,'talk':48,'sit':48,'wave':48}
    for clip,duration in durations.items():
        action=bpy.data.actions.new(clip);action.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=action
        for frame in sorted(set(range(1,duration+2,2))|{duration+1}):
            t=(frame-1)/duration*math.tau;hips=hip0.copy();lean=.13 if age=='elder' else 0
            if clip=='walk':hips.z-=.04*scale;hips.z+=.010*scale*math.cos(2*t);lean+=.02
            elif clip=='sit':hips.z=.58*scale
            else:hips.z-=.008*scale-.005*scale*math.sin(t)
            base=hips+Vector((0,0,hips_len));top=base+Vector((0,math.sin(lean)*spine_len,math.cos(lean)*spine_len))
            segment_pose(rig,'hips',hips,base);segment_pose(rig,'spine',base,top)
            neckend=top+Vector((0,math.sin(lean)*neck_len,math.cos(lean)*neck_len));headend=neckend+Vector((0,math.sin(lean*.6)*head_len,math.cos(lean*.6)*head_len));segment_pose(rig,'neck',top,neckend);segment_pose(rig,'head',neckend,headend)
            for side,sign in [('L',1),('R',-1)]:
                phase=t+(0 if sign==1 else math.pi);thigh,shin,upper,fore=lengths[side]
                hip=hips+(data['thigh.'+side].head_local-hip0);foot_rest=data['foot.'+side].head_local
                ankle=foot_rest.copy()
                if clip=='walk':ankle.y+=.24*scale*(.7 if age=='elder' else 1.1 if age=='child' else 1)*math.sin(phase);ankle.z+=.09*scale*max(0,math.cos(phase))
                if clip=='sit':ankle.y+=.42*scale
                if (ankle-hip).length>thigh+shin-.0001:ankle=hip+(ankle-hip).normalized()*(thigh+shin-.0001)
                knee=solve_joint(hip,ankle,thigh,shin,(0,1,0));segment_pose(rig,'thigh.'+side,hip,knee);segment_pose(rig,'shin.'+side,knee,ankle)
                footend=ankle+(data['foot.'+side].tail_local-data['foot.'+side].head_local);segment_pose(rig,'foot.'+side,ankle,footend);segment_pose(rig,'toe.'+side,footend,footend+(data['toe.'+side].tail_local-data['toe.'+side].head_local))
                offset=data['upper_arm.'+side].head_local-data['spine'].tail_local;shoulder=top+offset
                arm_scale=(upper+fore)/.5165
                wrist=shoulder+Vector((sign*.065*arm_scale,(-.20*math.sin(phase) if clip=='walk' else .018*math.sin(phase))*arm_scale,-(.43 if clip=='walk' else .47)*arm_scale))
                if clip=='sit':wrist=hips+Vector((sign*.19*arm_scale,.34*scale,.10*scale))
                if clip=='talk':wrist=shoulder+Vector((sign*(.11+.025*math.sin(t)),.22+.035*math.sin(phase),-.25+.035*math.cos(t)))*arm_scale
                if clip=='wave' and side=='R':wrist=shoulder+Vector((sign*(.18+.035*math.sin(t*2)),.09,.28+.035*math.cos(t*2)))*arm_scale
                if (wrist-shoulder).length>upper+fore-.0001:wrist=shoulder+(wrist-shoulder).normalized()*(upper+fore-.0001)
                elbow=solve_joint(shoulder,wrist,upper,fore,(0,-1,0));segment_pose(rig,'upper_arm.'+side,shoulder,elbow);segment_pose(rig,'forearm.'+side,elbow,wrist)
                hand_len=data['hand.'+side].length
                direction=(Vector((sign*.35*math.sin(t*2),.15,.9)) if clip=='wave' and side=='R' else Vector((sign*.25,.9,.15)) if clip=='talk' else (wrist-elbow)).normalized()
                segment_pose(rig,'hand.'+side,wrist,wrist+direction*hand_len)
            for b in rig.pose.bones:
                b.keyframe_insert('location',frame=frame,group=b.name);b.keyframe_insert('rotation_quaternion',frame=frame,group=b.name)
