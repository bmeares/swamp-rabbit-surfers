"""Close-range brown/white mixed-breed dog; continuous anatomy and weighted appendages."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector,Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from build_wildlife import G,marker,finish
from geometry import armature,segment_pose,solve_joint

def main():
 P.reset();bpy.context.scene.render.fps=24
 body=(0,0,.48);head=(0,.29,.66)
 bones={'root':((0,0,0),(0,0,.05),None),'body':(body,(0,.16,.48),'root'),'head':((0,.19,.53),head,'body')}
 for end in ['front','rear']:
  for side,s in [('L',1),('R',-1)]:
   h=(s*.105,.175,.50) if end=='front' else (s*.10,-.19,.48);k=(s*.108,.145,.275) if end=='front' else (s*.108,-.085,.29);a=(s*.105,.19,.055) if end=='front' else (s*.10,-.19,.055);bn=end+'_'+side
   bones[bn]=(h,k,'body');bones[bn+'_lower']=(k,a,bn);bones[bn+'_paw']=(a,(a[0],a[1]+.06,a[2]),bn+'_lower')
 tailpts=[(0,-.245,.525),(.025,-.35,.52),(.06,-.455,.59),(.09,-.52,.65)]
 for j in range(3):bones['tail'+str(j)]=(tailpts[j],tailpts[j+1],'body' if j==0 else 'tail'+str(j-1))
 for side,s in [('L',1),('R',-1)]:bones['ear.'+side]=((s*.065,.274,.717),(s*.103,.281,.582),'head')
 rig=armature('dog_rig',bones);g=G()
 # Continuous torso loft: rump, tucked loin, deep rib cage, withers and rising neck.
 keys=[(-.29,.48,.027,.045),(-.25,.49,.075,.095),(-.19,.49,.112,.129),(-.12,.49,.107,.111),(-.05,.50,.095,.092),(.03,.50,.117,.139),(.10,.49,.138,.189),(.16,.50,.137,.205),(.205,.535,.112,.170),(.242,.585,.089,.125),(.275,.632,.073,.095),(.30,.67,.057,.067)]
 smooth=[]
 for i in range(len(keys)-1):
  p0=Vector(keys[max(0,i-1)]);p1=Vector(keys[i]);p2=Vector(keys[i+1]);p3=Vector(keys[min(len(keys)-1,i+2)])
  for k in range(3):
   t=k/3;smooth.append(tuple(.5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t*t+(-p0+3*p1-3*p2+p3)*t*t*t)))
 keys=smooth+[keys[-1]];rows=[]
 for j,(y,z,rx,rz) in enumerate(keys):
  row=[]
  for k in range(28):
   a=k*math.tau/28;x=rx*math.cos(a);zz=z+rz*math.sin(a);u=max(0,min(1,(y-.18)/.14));row.append(g.vert((x,y,zz),{'body':1-u*.7,'head':u*.7}))
  rows.append(row)
 for j in range(len(rows)-1):
  for k in range(28):
   ids=[rows[j][k],rows[j+1][k],rows[j+1][(k+1)%28],rows[j][(k+1)%28]];c=sum((Vector(g.v[i]) for i in ids),Vector())/4
   col='gray'
   g.face(ids,[g.uv_at(col,u,v) for u,v in [(k/28,j/len(keys)),(k/28,(j+1)/len(keys)),((k+1)/28,(j+1)/len(keys)),((k+1)/28,j/len(keys))]])
 for row in [rows[0][::-1],rows[-1]]:g.face(row,[g.uv_at('brown',.5,.5)]*len(row))
 # Skull, cheek/jaw and a tapered, projecting muzzle. White blaze is pigment on skin.
 start=len(g.f);g.ell((0,.315,.697),(.078,.106,.089),'red','head',28,14)
 for fi in range(start,len(g.f)):
  face=g.f[fi];c=sum((Vector(g.v[i]) for i in face),Vector())/len(face)
  pass # continuous white blaze is painted in the head atlas cell
 g.tube([(0,.358,.671),(0,.418,.661),(0,.471,.661)],[ (.052,.039),(.042,.031),(.035,.026)],'cream','head',18)
 g.ell((0,.394,.632),(.043,.083,.018),'cream','head',16,8);g.ell((0,.481,.668),(.034,.016,.023),'black','head',16,8)
 for s in [-1,1]:
  g.tube([(s*.044,.376,.646),(s*.042,.424,.641),(s*.031,.466,.646)],[.0027]*3,'black','head',6)
  g.ell((s*.053,.379,.711),(.010,.008,.012),'black','head',12,8);g.ell((s*.053,.384,.714),(.004,.003,.004),'yellow','head',8,4);g.ell((s*.054,.386,.716),(.002,.002,.002),'white','head',6,4)
  for k in range(3):g.ell((s*(.036+k*.002),.448-k*.014,.666),(.0015,.0015,.0015),'black','head',6,4)
 # Drooping ears have a rounded silhouette and thickness; root stays blended with the skull.
 for side,s in [('L',1),('R',-1)]:
  pts=[(s*.060,.270,.724),(s*.086,.251,.688),(s*.107,.267,.629),(s*.106,.292,.590),(s*.094,.309,.591)]
  g.tube(pts,[(.024,.029),(.032,.016),(.031,.012),(.023,.009),(.006,.005)],'chestnut',lambda t:{'head':max(0,1-t*3),'ear.'+side:min(1,t*3)},12)
 # Limb contours include shoulder/thigh muscles, elbows, hocks, pasterns and splayed toes.
 for end in ['front','rear']:
  for side,s in [('L',1),('R',-1)]:
   bn=end+'_'+side;h,k,_=bones[bn];a=bones[bn+'_lower'][1]
   pts=[h,tuple(Vector(h).lerp(Vector(k),.45)),k,tuple(Vector(k).lerp(Vector(a),.73)),a] if end=='front' else [h,(s*.117,-.153,.375),k,(s*.104,-.225,.142),a]
   rr=[(.056,.070),(.043,.048),(.032,.035),(.019,.024),(.022,.021)] if end=='front' else [(.077,.081),(.064,.063),(.036,.041),(.022,.024),(.021,.022)]
   def wt(t):
    if t<.5:return {'body':max(0,.2-t),'%s'%bn:1-max(0,.2-t)}
    f=(t-.5)*2;return {bn:1-f,bn+'_lower':f}
   pts[0]=(pts[0][0]*.7,pts[0][1],pts[0][2]);ps=[];rs=[]
   for j in range(len(pts)-1):
    a0=Vector(pts[max(0,j-1)]);a1=Vector(pts[j]);a2=Vector(pts[j+1]);a3=Vector(pts[min(len(pts)-1,j+2)])
    for k in range(3):
     t=k/3;ps.append(tuple(.5*(2*a1+(-a0+a2)*t+(2*a0-5*a1+4*a2-a3)*t*t+(-a0+3*a1-3*a2+a3)*t*t*t)));rs.append(tuple(Vector(rr[j]).lerp(Vector(rr[j+1]),t)))
   start=len(g.f);g.tube(ps+[pts[-1]],rs+[rr[-1]],'brown',wt,14)
   for fi in range(start,len(g.f)):
    face=g.f[fi];c=sum((Vector(g.v[i]) for i in face),Vector())/len(face)
    if c.z<(.18 if side=='L' else .105):g.uv[fi]=[g.uv_at('cream',.35,.65)]*len(face)
   g.ell((a[0],a[1]+.025,.029),(.031,.058,.027),'cream',bn+'_paw',14,8)
   for j in range(4):
    x=a[0]+(j-1.5)*.015;y=a[1]+.065-abs(j-1.5)*.006
    g.ell((x,y,.018),(.009,.020,.015),'cream',bn+'_paw',8,4);g.ell((x,y+.015,.015),(.004,.009,.005),'black',bn+'_paw',6,3)
 # Curved tail with smoothly varying weights across the existing three joints.
 tail=[]
 for j in range(3):
  for k in range(4):tail.append(tuple(Vector(tailpts[j]).lerp(Vector(tailpts[j+1]),k/4)))
 tail.append(tailpts[-1])
 def tw(t):
  u=t*3;j=min(2,int(u));f=u-j;return {'tail'+str(j):1-f,'tail'+str(min(j+1,2)):f} if j<2 else {'tail2':1}
 g.tube(tail,[.037*(1-i/12)**.6+.003 for i in range(13)],'brown',tw,12)
 # Collar follows the head joint, with buckle, D-ring and a hanging tag.
 g.torus((0,.260,.626),.084,.009,'blue','head',24,8,axis='Z');g.box((.080,.26,.627),(.013,.037,.023),'gray','head',.003,2);g.torus((0,.343,.623),.017,.003,'gray','head',14,6,axis='X');g.ell((0,.348,.598),(.017,.004,.023),'yellow','head',12,8);marker('leash_attach',(0,.176,.635),rig,'head')
 mat=P.material('dog_b',P.OUT/'wildlife');o=g.object('body',mat,rig)
 o.data.calc_loop_triangles();bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('close_view_budget','DECIMATE');mod.ratio=5750/len(o.data.loop_triangles);bpy.ops.object.modifier_move_up(modifier=mod.name);bpy.ops.object.modifier_apply(modifier=mod.name)
 # Smooth authored normals survive triangle export. All shapes are weighted to the old contract plus ear joints.
 for clip,duration in [('walk',32),('sit',48),('trot',20)]:
  act=bpy.data.actions.new(clip);act.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=act
  for frame in range(1,duration+2,2):
   t=(frame-1)/duration*math.tau
   for b in rig.pose.bones:b.matrix_basis.identity()
   sitting=clip=='sit';shift=Vector((0,-.045,-.15)) if sitting else Vector((0,0,-.016+.008*math.cos(t*2)));rig.pose.bones['body'].location=rig.data.bones['body'].matrix_local.to_3x3().inverted()@shift;bpy.context.view_layer.update()
   for end in ['front','rear']:
    for side,s in [('L',1),('R',-1)]:
     bn=end+'_'+side;h,k,_=bones[bn];h=Vector(h)+shift;a=Vector(bones[bn+'_lower'][1]);l1=rig.data.bones[bn].length;l2=rig.data.bones[bn+'_lower'].length
     if sitting:
      if end=='rear':a.y+=.11
     else:
      phase=t+(math.pi if side=='R' else 0)+(math.pi if end=='rear' else 0);a.y+=(.10 if clip=='walk' else .145)*math.sin(phase);a.z+=(.05 if clip=='walk' else .08)*max(0,math.cos(phase))
     if (a-h).length>l1+l2-.00001:a=h+(a-h).normalized()*(l1+l2-.00001)
     knee=solve_joint(h,a,l1,l2,(0,1 if end=='rear' else -1,0));segment_pose(rig,bn,h,knee);segment_pose(rig,bn+'_lower',knee,a);segment_pose(rig,bn+'_paw',a,a+Vector((0,.06,0)))
   rig.pose.bones['head'].rotation_quaternion=Quaternion((0,1,0),.025*math.sin(t))
   for j in range(3):
    bn='tail'+str(j);rig.pose.bones[bn].rotation_quaternion=Quaternion((0,0,1),(.15 if sitting else .28)*math.sin(2*t-j*.45))
   for side,s in [('L',1),('R',-1)]:rig.pose.bones['ear.'+side].rotation_quaternion=Quaternion((1,0,0),(.025 if sitting else .16)*math.sin(t*2+s*.3))
   for b in rig.pose.bones:b.keyframe_insert('location',frame=frame,group=b.name);b.keyframe_insert('rotation_quaternion',frame=frame,group=b.name)
 finish('dog',rig,['walk','sit','trot'],{'revision':'dog-b','kind':'medium brown-and-white mixed breed','looping':{'walk':True,'sit':True,'trot':True},'root_motion':'in place','leash_marker':'leash_attach follows head/collar; existing rig joint names retained, ear.L/R added','anatomy':'Continuous deep chest/tucked abdomen/rising neck, elbow and hock contours, pasterns, four toes per paw, curved weighted tail, swinging floppy ears, collar buckle/tag'},stem='dog_b')
if __name__=='__main__':main()
