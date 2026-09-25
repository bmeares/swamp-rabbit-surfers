"""Smooth v2 rider, three outfits, extended compatible rig and eleven clips."""
from pathlib import Path
import sys,math
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry,armature,segment_pose,solve_joint

def skeleton():
    bones={'hips':((0,0,.98),(0,0,1.10),None),'spine':((0,0,1.10),(0,0,1.48),'hips'),
        'neck':((0,0,1.48),(0,0,1.55),'spine'),'head':((0,0,1.55),(0,0,1.78),'neck')}
    for side,x in [('L',.145),('R',-.145)]:
        bones.update({'upper_arm.'+side:((x*1.65,0,1.44),(x*2,0,1.17),'spine'),
          'forearm.'+side:((x*2,0,1.17),(x*2.05,.025,.93),'upper_arm.'+side),
          'hand.'+side:((x*2.05,.025,.93),(x*2.05,.045,.83),'forearm.'+side),
          'thigh.'+side:((x,0,.98),(x,0,.55),'hips'),'shin.'+side:((x,0,.55),(x,0,.12),'thigh.'+side),
          'foot.'+side:((x,0,.12),(x,.14,.075),'shin.'+side),'toe.'+side:((x,.14,.075),(x,.23,.065),'foot.'+side)})
    return bones

def body(outfit):
    from continuous_body import anatomy,unified
    P.reset();bpy.context.scene.render.fps=24;bones=skeleton();rig=armature('rider_rig',bones)
    name='rider_'+outfit;mat=P.material(name,P.OUT/'rider');o=unified(anatomy(outfit,bones),mat,rig,name,target=24000 if outfit=='furman' else 27000)
    g=Geometry();hood=outfit=='furman';cycle=outfit=='cycling'
    # Recessed eyes, lips and ear relief sit on the continuous facial sculpture.
    for sign in [-1,1]:
        x=sign*.038
        g.ellipsoid((x,.080,1.702),(.016,.005,.0065),'white','head',20,10)
        g.ellipsoid((x,.085,1.702),(.005,.0015,.005),'dark_paint','head',12,8)
        g.ellipsoid((x,.086,1.702),(.0024,.001,.003),'black','head',10,6)
        for upper in [True,False]:
            pts=[(x+.017*math.cos(j*math.pi/12),.084-.002*math.sin(j*math.pi/12),1.702+(.007 if upper else -.005)*math.sin(j*math.pi/12)) for j in range(13)]
            g.tube(pts,[.0022 if upper else .0016]*13,'skin','head',6)
        pts=[(x+.017*math.cos(j*math.pi/12),.081,1.706+.008*math.sin(j*math.pi/12)) for j in range(13)]
        g.tube(pts,[.00065]*13,'leather','head',4)
        g.rod((x-sign*.017,.088,1.723),(x+sign*.016,.084,1.722),.0025,'hair','head',12)
        g.ellipsoid((sign*.096,.010,1.680),(.004,.012,.019),'leather','head',20,12)
    # Cupid's bow, a narrow lip seam and fuller lower lip; two philtrum ridges.
    g.tube([(-.026,.085,1.622),(-.013,.089,1.625),(-.005,.090,1.627),(0,.091,1.625),(.005,.090,1.627),(.013,.089,1.625),(.026,.085,1.622)],[.002,.003,.003,.0025,.003,.003,.002],'skin','head',8)
    g.ellipsoid((0,.089,1.617),(.024,.006,.005),'skin','head',24,8)
    g.rod((-.023,.090,1.621),(.023,.090,1.621),.00085,'leather','head',8)
    for sign in [-1,1]:g.rod((sign*.004,.089,1.629),(sign*.006,.089,1.643),.0018,'skin','head',8)
    # Distinct sculpted hair: crop, tied-back style, or dense curls.
    g.ellipsoid((0,-.006,1.757),(.086,.081,.051),'hair','head',40,16)
    if cycle:
        g.ellipsoid((0,-.080,1.744),(.032,.034,.028),'hair','head',24,12)
        g.tube([(0,-.096,1.741),(0,-.129,1.690),(.006,-.139,1.632)],[(.027,.023),(.024,.021),(.010,.008)],'hair','head',24)
    elif hood:
        import random
        rng=random.Random(317)
        for i in range(55):
            a=rng.uniform(0,math.tau);phi=rng.uniform(0,1.35)
            g.ellipsoid((.086*math.sin(phi)*math.cos(a),-.006+.084*math.sin(phi)*math.sin(a),1.750+.050*math.cos(phi)),(.015,.015,.014),'hair','head',10,6)
    else:
        for i in range(15):
            x=-.075+i*.01;g.rod((x,-.045,1.786-abs(x)*.10),(x+.005,.048,1.787-abs(x)*.20),.003,'hair','head',10)
    # Garment details follow the joined body, avoiding hard limb seams.
    if hood:
        g.torus((0,-.036,1.502),.074,.032,'cloth','spine',48,16,axis='Z')
        g.box((0,.119,1.12),(.24,.018,.11),'cloth','spine',.023)
        for x in [-.025,.025]:g.rod((x,.07,1.46),(x,.128,1.28),.0025,'white','spine',10)
        bpy.ops.object.text_add(location=(0,.127,1.32),rotation=(math.pi/2,0,math.pi));text=bpy.context.object;text.data.body='FURMAN';text.data.align_x='CENTER';text.data.size=.050;text.data.extrude=.0005;text.data.resolution_u=4
        bpy.ops.object.convert(target='MESH');start=len(g.v)
        for v in text.data.vertices:g.vert(text.matrix_world@v.co,'spine')
        for face in text.data.polygons:g.face([start+i for i in face.vertices],[g.uv_at('white',.5,.5)]*len(face.vertices))
        bpy.data.objects.remove(text,do_unlink=True)
    else:
        g.torus((0,-.004,1.502),.057,.006,'white' if cycle else 'cloth','spine',48,12,axis='Z')
        g.rod((0,.119,1.11),(0,.094,1.43),.002,'white' if cycle else 'steel','spine',10)
        if cycle:
            for x in [-.10,0,.10]:g.box((x,-.117,1.17),(.084,.008,.10),'dark_paint','spine',.013)
            g.box((0,.115,1.35),(.30,.008,.032),'gold','spine',.009)
    for side,sign in [('L',1),('R',-1)]:
        x=sign*.145
        g.box((x,.075,.018),(.132,.285,.036),'rubber','foot.'+side,.014)
        for j in range(5):g.rod((x-.030,.03+j*.016,.118-j*.003),(x+.030,.033+j*.016,.118-j*.003),.0018,'white','foot.'+side,8)
        if cycle:
            g.torus((x,0,.229),.040,.0025,'white','shin.'+side,40,10,axis='Z')
            g.torus((x,0,.560),.059,.0025,'pants','thigh.'+side,40,10,axis='Z')
    # Join details into the same material/skin without destroying sculpt topology.
    detail=g.object(name+'_details',mat,rig)
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);detail.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.join()
    animate(rig)
    return P.export('rider',name,{'outfit':outfit,'height_m':1.812,'animations':['idle','walk','run','sprint','jump','pedal','coast','skate','fly','sit','lie'],
        'rig':'18 bones; compatible existing names and clips','surface':'Continuous voxel-unioned anatomy with blended skin weights; sculpted face, five-finger hands and distinct hair','animation_fps':24,'mount_offset_m':[0,0,0]},rig=rig)

def animate(rig):
    clips={'idle':48,'walk':24,'run':18,'sprint':16,'jump':30,'pedal':24,'coast':48,'skate':36,'fly':48,'sit':48,'lie':48}
    for clip,duration in clips.items():
        action=bpy.data.actions.new(clip);action.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=action
        for frame in sorted(set(range(1,duration+2,2))|{duration+1}):
            t=(frame-1)/duration*math.tau;riding=clip in ('pedal','coast');moving=clip in ('walk','run','sprint')
            hips=Vector((0,-.18 if riding else 0,1.04 if riding else .98));lean=.70 if riding else (.20 if clip in ('run','sprint','skate') else 0)
            if clip=='idle':hips.z-=.008-.006*math.sin(t)
            if moving:hips.z={'walk':.94,'run':.86,'sprint':.84}[clip]+.012*math.cos(2*t)
            if clip=='skate':hips.x=.04*math.sin(t);hips.z-=.06
            if clip=='jump':hips.z+=.35*math.sin(t/2)**2
            if clip=='fly':hips.z+=.04*math.sin(t);lean=.12
            if clip=='sit':hips=Vector((0,0,.58))
            if clip=='lie':hips=Vector((0,0,.42));lean=-math.pi/2+.12
            base=hips+Vector((0,0,.12));top=base+Vector((0,math.sin(lean)*.38,math.cos(lean)*.38))
            segment_pose(rig,'hips',hips,base);segment_pose(rig,'spine',base,top)
            neckend=top+Vector((0,math.sin(lean)*.07,math.cos(lean)*.07));headend=neckend+Vector((0,0,.23))
            if clip=='lie':headend=neckend+Vector((0,-.22,.04))
            segment_pose(rig,'neck',top,neckend);segment_pose(rig,'head',neckend,headend)
            for side,sign in [('L',1),('R',-1)]:
                phase=t+(0 if sign==1 else math.pi);hip=hips+Vector((sign*.145,0,0))
                if riding:
                    angle=phase if clip=='pedal' else (math.pi/2 if sign==1 else 3*math.pi/2)
                    ankle=Vector((sign*.145,.02+.165*math.sin(angle),.36+.165*math.cos(angle)+.10))
                elif moving:
                    stride={'walk':.24,'run':.38,'sprint':.43}[clip]
                    ankle=Vector((sign*.145,stride*math.sin(phase),.12+(.10 if clip=='walk' else .24)*max(0,math.cos(phase))))
                elif clip=='skate':ankle=Vector((sign*(.145+.22*max(0,math.sin(phase))),.08*math.cos(phase),.12))
                elif clip=='sit':ankle=Vector((sign*.145,.42,.12))
                elif clip=='lie':ankle=hip+Vector((0,.80,-.02))
                elif clip=='fly':ankle=hip+Vector((sign*.04,-.20,-.73))
                elif clip=='jump':ankle=hip+Vector((0,.10,-.82))
                else:ankle=Vector((sign*.145,0,.12))
                assert (ankle-hip).length<=.861,(clip,side,'unreachable ankle',(ankle-hip).length)
                knee=solve_joint(hip,ankle,.43,.43,(0,1,0));segment_pose(rig,'thigh.'+side,hip,knee);segment_pose(rig,'shin.'+side,knee,ankle)
                footend=ankle+Vector((0,.14,-.045));segment_pose(rig,'foot.'+side,ankle,footend);segment_pose(rig,'toe.'+side,footend,footend+Vector((0,.09,-.01)))
                shoulder=top+Vector((sign*.239,0,-.04))
                if riding:wrist=Vector((sign*.295,.425,1.14))
                elif clip=='sit':wrist=hips+Vector((sign*.19,.34,.10))
                elif clip=='lie':wrist=shoulder+Vector((sign*.08,.43,.02))
                elif clip=='fly':wrist=shoulder+Vector((sign*.15,.16,-.40))
                else:wrist=shoulder+Vector((sign*.065,-.22*math.sin(phase) if moving else .02*math.sin(phase),-.35 if clip in ('run','sprint') else (-.44 if moving else -.47)))
                assert (wrist-shoulder).length<=.5165,(clip,side,'unreachable wrist',(wrist-shoulder).length)
                elbow=solve_joint(shoulder,wrist,rig.data.bones['upper_arm.'+side].length,rig.data.bones['forearm.'+side].length,(0,-1,0));segment_pose(rig,'upper_arm.'+side,shoulder,elbow);segment_pose(rig,'forearm.'+side,elbow,wrist)
                handend=wrist+((wrist-elbow).normalized()*.09 if not riding else Vector((0,.06,-.025)))
                segment_pose(rig,'hand.'+side,wrist,handend)
            for b in rig.pose.bones:
                b.keyframe_insert('location',frame=frame,group=b.name);b.keyframe_insert('rotation_quaternion',frame=frame,group=b.name)

if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:body(name)
