"""Four NPC physiques derived from the accepted continuous rider surface and rig."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import segment_pose,solve_joint

def social_clip(rig,name):
    rig.animation_data_create()
    idle=bpy.data.actions['idle'];action=bpy.data.actions.new(name);action.use_fake_user=True
    for frame in range(1,50,2):
        t=(frame-1)/48*math.tau
        rig.animation_data.action=idle;rig.animation_data.action_slot=idle.slots[0];bpy.context.scene.frame_set(frame)
        matrices={b.name:b.matrix.copy() for b in rig.pose.bones}
        rig.animation_data.action=action
        if action.slots:rig.animation_data.action_slot=action.slots[0]
        for b in rig.pose.bones:b.matrix=matrices[b.name]
        bpy.context.view_layer.update()
        for side,sign in [('L',1),('R',-1)]:
            if name=='wave' and side=='L':continue
            shoulder=rig.pose.bones['upper_arm.'+side].head.copy()
            if name=='wave':wrist=shoulder+Vector((sign*(.18+.035*math.sin(t*2)),.09,.28+.035*math.cos(t*2)))
            else:wrist=shoulder+Vector((sign*(.11+.025*math.sin(t)),.22+.035*math.sin(t+(0 if side=='L' else math.pi)),-.25+.035*math.cos(t)))
            upper=rig.data.bones['upper_arm.'+side].length;lower=rig.data.bones['forearm.'+side].length
            assert (wrist-shoulder).length<upper+lower
            elbow=solve_joint(shoulder,wrist,upper,lower,(0,-1,0))
            segment_pose(rig,'upper_arm.'+side,shoulder,elbow);segment_pose(rig,'forearm.'+side,elbow,wrist)
            handend=wrist+(Vector((sign*.035*math.sin(t*2),.015,.09)) if name=='wave' else Vector((sign*.025,.09,.015)))
            segment_pose(rig,'hand.'+side,wrist,handend)
        for b in rig.pose.bones:
            b.keyframe_insert('location',frame=frame,group=b.name);b.keyframe_insert('rotation_quaternion',frame=frame,group=b.name)

def main(name):
    outfit,width,depth={'slim':('casual',.78,.85),'average':('casual',1.,1.),'athletic':('cycling',1.16,1.07),'sturdy':('furman',1.28,1.25)}[name]
    bpy.ops.wm.open_mainfile(filepath=str(P.SOURCE/'rider'/('rider_'+outfit+'.blend')))
    bpy.context.preferences.filepaths.save_version=0
    rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');mesh=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    for o in list(bpy.context.scene.objects):
        if o not in (rig,mesh):bpy.data.objects.remove(o,do_unlink=True)
    rig.animation_data_clear()
    for b in rig.pose.bones:b.matrix_basis.identity()
    for a in list(bpy.data.actions):
        if a.name not in ('idle','walk','sit'):bpy.data.actions.remove(a)
    rig.name='npc_rig';mesh.name='body';mesh.data.name='body'
    # Widen/narrow surface around its weighted rest-bone center, keeping joint pivots unchanged.
    for v in mesh.data.vertices:
        original=v.co.copy();anchor=Vector();total=0
        for weight in v.groups:
            bone=rig.data.bones[mesh.vertex_groups[weight.group].name]
            if bone.name in ('hips','spine','neck','head'):q=Vector((0,0,original.z))
            else:
                h,t=bone.head_local,bone.tail_local;axis=t-h;u=max(0,min(1,(original-h).dot(axis)/axis.length_squared));q=h+axis*u
            anchor+=q*weight.weight;total+=weight.weight
        anchor/=max(total,1e-8)
        # Facial proportions change subtly; body and garment thickness carries the physique.
        f=width if original.z<1.51 else 1+(width-1)*.20;d=depth if original.z<1.51 else 1+(depth-1)*.15
        v.co.x=anchor.x+(original.x-anchor.x)*f;v.co.y=anchor.y+(original.y-anchor.y)*d
    uv=mesh.data.uv_layers.active.data
    sums=[0.0]*len(mesh.data.vertices);counts=[0]*len(sums)
    for loop in mesh.data.loops:
        u,v=uv[loop.index].uv;col=min(3,int(u*4));row=min(3,int((1-v)*4));mask=float(row==2 and col in (0,1));sums[loop.vertex_index]+=mask;counts[loop.vertex_index]+=1
    for layer in list(mesh.data.color_attributes):mesh.data.color_attributes.remove(layer)
    layer=mesh.data.color_attributes.new(name='OutfitTint',type='FLOAT_COLOR',domain='POINT')
    for i,entry in enumerate(layer.data):entry.color=(sums[i]/max(1,counts[i]),0,0,1)
    mesh.data.color_attributes.active_color=layer
    mesh.data.materials.clear();mesh.data.materials.append(P.material('npc_atlas',P.OUT/'npc'))
    social_clip(rig,'talk');social_clip(rig,'wave')
    P.export('npc',name,{'body_type':name,'base_outfit':outfit,'surface':'Accepted continuous rider topology, weighted-rest-center physique morph, preserved blended weights and 18-bone rest rig',
        'animations':['idle','walk','talk','sit','wave'],'tint':'body mesh, npc_atlas material, COLOR_0.R cloth/pants mask; shader albedo *= mix(vec3(1), outfit_tint, COLOR.r); disable vertex-color-as-albedo',
        'width_factor':width,'depth_factor':depth},rig=rig,texture_stem='npc_atlas')
if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:main(name)
