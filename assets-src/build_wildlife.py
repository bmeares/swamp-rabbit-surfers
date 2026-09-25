"""Metre-scale Greenville wildlife with authored skins, field markings and clips."""
from pathlib import Path
import sys,math,json,bpy
from mathutils import Vector,Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry,armature,segment_pose,solve_joint
REG=['red','black','gray','blue','cream','orange','green','chestnut','gray_feather','blue_feather','red_feather','white','yellow','bark','fur','brown']
class G(Geometry):
 def uv_at(self,region,u,v):
  i=REG.index(region);return ((i%4+.02+u*.96)/4,1-(i//4+.02+(1-v)*.96)/4)
 def ell(self,c,s,r,b='body',seg=16,rings=8):self.ellipsoid(c,s,r,b,seg,rings)
 def feather(self,a,b,w,r,bone):
  a,b=Vector(a),Vector(b);axis=(b-a).normalized();side=axis.cross(Vector((0,0,1)))
  if side.length<.001:side=Vector((1,0,0))
  side.normalize();up=axis.cross(side).normalized();rows=[]
  for t,f in [(0,.35),(.20,1),(.60,.83),(.91,.35),(1,.01)]:
   c=a.lerp(b,t);rows.append([self.vert(c+side*w*f*math.cos(k*math.tau/6)+up*w*.13*f*math.sin(k*math.tau/6),bone) for k in range(6)])
  for j in range(4):
   for k in range(6):self.face([rows[j][k],rows[j][(k+1)%6],rows[j+1][(k+1)%6],rows[j+1][k]],[self.uv_at(r,u,v) for u,v in [(k/6,j/4),((k+1)/6,j/4),((k+1)/6,(j+1)/4),(k/6,(j+1)/4)]])
  for row in [rows[0][::-1],rows[-1]]:self.face(row,[self.uv_at(r,.5,.5)]*6)
def marker(name,loc,rig=None,bone=None):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=loc
 if rig:
  o.parent=rig
  if bone:
   o.parent_type='BONE';o.parent_bone=bone;o.matrix_world.translation=Vector(loc)
 return o
def bird(name):
 large=name=='great_blue_heron';duck=name=='mallard';scale=1 if large else 1 if duck else .28
 # Coordinates authored at real species size. Heron has a separate articulated S neck.
 if large:body=(0,-.08,.65);bs=(.12,.28,.16);head=(0,.20,1.06);hs=(.055,.105,.055);neck=[(0,.12,.72),(0,.02,.91),(0,.15,1.04)];tail=(0,-.43,.67);feet=.0;bill=.20;wing=.83
 elif duck:body=(0,-.045,.155);bs=(.115,.235,.13);head=(0,.19,.35);hs=(.067,.081,.076);neck=[(0,.10,.19),(0,.15,.26),(0,.18,.32)];tail=(0,-.31,.23);feet=0;bill=.085;wing=.36
 else:body=(0,0,.086);bs=(.031,.051,.043);head=(0,.036,.135);hs=(.023,.028,.025);neck=[(0,.018,.107),(0,.025,.12),(0,.032,.13)];tail=(0,-.125,.052);feet=0;bill=.021 if name=='cardinal' else .029;wing=.11
 bones={'root':((0,0,0),(0,0,.04),None),'body':(body,(body[0],body[1],body[2]+.06),'root'),'neck':(neck[0],neck[1],'body'),'neck_upper':(neck[1],neck[2],'neck'),'head':(neck[2],head,'neck_upper'),'tail':((0,body[1]-.06,body[2]),tail,'body')}
 for s,sgn in [('L',1),('R',-1)]:
  h=(sgn*bs[0]*.67,body[1]+.04,body[2]+bs[2]*.40);e=(sgn*(bs[0]+wing*.50),body[1]-.01,body[2]+bs[2]*.25);t=(sgn*(bs[0]+wing),body[1]-.08,body[2])
  bones['wing.'+s]=(h,e,'body');bones['wingtip.'+s]=(e,t,'wing.'+s)
  hip=(sgn*bs[0]*.43,body[1],body[2]-.05);knee=(hip[0],body[1]-.02,.28 if large else .047 if duck else .033);ankle=(hip[0],body[1]+.02,.025 if large else .008)
  bones['leg.'+s]=(hip,knee,'body');bones['foot.'+s]=(knee,ankle,'leg.'+s)
 rig=armature(name+'_rig',bones);g=G();color='gray' if name in ('mockingbird','great_blue_heron') else 'red' if name=='cardinal' else 'blue' if name=='blue_jay' else 'gray';feather='red_feather' if name=='cardinal' else 'blue_feather' if name=='blue_jay' else 'gray_feather';belly='red' if name=='cardinal' else 'cream'
 g.ell(body,bs,color,seg=24,rings=12)
 # Feather coloration follows the body surface instead of overlapping shells.
 for fi,face in enumerate(g.f):
  c=sum((Vector(g.v[i]) for i in face),Vector())/len(face)
  if c.z<body[2]-bs[2]*.18 and c.y>body[1]-bs[1]*.60:g.uv[fi]=[g.uv_at(belly,.25,.5)]*len(face)
 nr=.023 if large else .032 if duck else .017
 g.tube(neck+[head],[nr,nr*.75,nr*.78,nr],'cream' if large else 'green' if duck else color,lambda t:{'neck':max(0,1-t*2),'neck_upper':1-abs(t*2-1),'head':max(0,t*2-1)},12)
 f0=len(g.f);g.ell(head,hs,'green' if duck else color,'head',24,12)
 if name=='cardinal':
  for fi in range(f0,len(g.f)):
   face=g.f[fi];c=sum((Vector(g.v[i]) for i in face),Vector())/len(face)
   if c.y>head[1]+hs[1]*.30 and c.z<head[2]+hs[2]*.4:g.uv[fi]=[g.uv_at('black',.5,.5)]*len(face)
 beakbase=(0,head[1]+hs[1]*.78,head[2]-.009 if large else head[2]);beakend=(0,beakbase[1]+bill,beakbase[2]-.009)
 g.tube([beakbase,beakend],[((.024,.009) if duck else (.009,.012) if not large else (.012,.014)),(.001,.001)],'orange' if name=='cardinal' or duck else 'yellow' if large else 'black','head',8)
 for s,sgn in [('L',1),('R',-1)]:
  x=sgn*hs[0]*.89;eye=(x,head[1]+hs[1]*.32,head[2]+hs[2]*.19);er=.004 if not (large or duck) else .007
  if name=='blue_jay':g.tube([(x,head[1]+hs[1]*.55,head[2]),(x,head[1]-.001,head[2]-.011),(sgn*.015,.032,.112)],[.003]*3,'black','head',6)
  g.ell(eye,(er*.55,er,er),'black','head',10,6);g.ell((eye[0]+sgn*.0007,eye[1]+er*.20,eye[2]+er*.32),(er*.57,er*.25,er*.25),'white','head',6,4)
  h,e,_=bones['wing.'+s];t=bones['wingtip.'+s][1]
  g.tube([h,e,t],[bs[0]*.16,bs[0]*.12,bs[0]*.03],feather,lambda u:{'wing.'+s:1-u,'wingtip.'+s:u},8)
  # A continuous covert surface closes gaps between layered flight feathers.
  rows=[]
  for j in range(9):
   u=j/8;a=Vector(h).lerp(Vector(t),u);length=bs[1]*(1.10-.42*u)*(.70 if duck else 1);bw={'wing.'+s:1-u,'wingtip.'+s:u}
   rows.append([g.vert(a+Vector((0,-length*v,bs[2]*.05*math.sin(v*math.pi))),bw) for v in [0,.35,.72]])
  for j in range(8):
   for k in range(2):g.face([rows[j][k],rows[j+1][k],rows[j+1][k+1],rows[j][k+1]],[g.uv_at(feather,u,v) for u,v in [(j/8,k/2),((j+1)/8,k/2),((j+1)/8,(k+1)/2),(j/8,(k+1)/2)]])
  # Overlapping primary and secondary feathers fan aft from leading edge.
  for j in range(14):
   u=j/13;a=Vector(h).lerp(Vector(t),u);length=bs[1]*(1.10-.42*u)*(.70 if duck else 1);b=a+Vector((sgn*wing*.16,-length,-bs[2]*.18));bone='wing.'+s if u<.45 else 'wingtip.'+s
   g.feather(a,b,bs[0]*(.28 if large else .25),feather,bone)
   if name in ('mockingbird','blue_jay') and j in (2,3,4):g.feather(a.lerp(b,.55),a.lerp(b,.73),bs[0]*.25,'white',bone)
   if duck and j in (3,4):g.feather(a.lerp(b,.30),a.lerp(b,.63),bs[0]*.23,'blue',bone)
  hip,knee,_=bones['leg.'+s];ankle=bones['foot.'+s][1];rad=.009 if large else .008 if duck else .002
  g.rod(hip,knee,rad,'gray' if large else 'orange' if duck else 'brown','leg.'+s,8);g.rod(knee,ankle,rad*.65,'gray' if large else 'orange' if duck else 'brown','foot.'+s,8)
  for dx in [-1,0,1]:g.rod(ankle,(ankle[0]+dx*rad*2,ankle[1]+rad*5,.002),rad*.45,'orange' if duck else 'gray','foot.'+s,6)
  if duck:
   ids=[g.vert(p,'foot.'+s) for p in [ankle,(ankle[0]-.025,ankle[1]+.043,.002),(ankle[0]+.025,ankle[1]+.043,.002)]];g.face(ids,[g.uv_at('orange',u,v) for u,v in [(0,.5),(.5,0),(1,1)]])
 for j in range(5):g.feather((.006*(j-2),body[1]-.03,body[2]),(tail[0]+(j-2)*bs[0]*.35,tail[1],tail[2]),bs[0]*.25,feather,'tail')
 if name in ('cardinal','blue_jay'):
  for j in range(4):g.feather((0,head[1]+.009-j*.006,head[2]+.014),(0,head[1]-.026-j*.002,head[2]+.056-j*.004),.008,color,'head')
 if large:
  for s in [-1,1]:g.feather((s*.025,.21,1.10),(s*.018,.005,1.10),.012,'black','head')
 if duck:g.torus((0,.16,.29),.034,.006,'white','neck_upper',16,6,axis='Z')
 g.object('body',P.material('bird_atlas',P.OUT/'wildlife'),rig)
 clips=['stand','fish','takeoff'] if large else ['float','idle','preen'] if duck else ['perch','fly']
 for clip in clips:
  duration=48 if clip not in ('fly','takeoff') else 24;action=bpy.data.actions.new(clip);action.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=action
  for frame in range(1,duration+2,2):
   t=(frame-1)/duration*math.tau
   for b in rig.pose.bones:b.matrix_basis.identity()
   # Rest geometry has spread wings; action rotations fold them aft or beat them.
   for s,sgn in [('L',1),('R',-1)]:
    for bn in ['wing.'+s,'wingtip.'+s]:
     b=rig.pose.bones[bn];a=0 if clip in ('fly','takeoff') else -sgn*1.12
     q=(Quaternion((0,0,1),-sgn*1.40)@Quaternion((1,0,0),1.30)) if bn.startswith('wing.') else Quaternion((0,0,1),sgn*.35)
     b.rotation_quaternion=b.bone.matrix_local.to_quaternion().inverted()@q@b.bone.matrix_local.to_quaternion()
     if clip not in ('fly','takeoff') and bn.startswith('wing.'):b.scale.y=.55
     if clip in ('fly','takeoff'):b.rotation_quaternion=b.bone.matrix_local.to_quaternion().inverted()@Quaternion((0,1,0),sgn*(.65*math.sin(t*2) if bn.startswith('wing.') else .20*math.sin(t*2-.5)))@b.bone.matrix_local.to_quaternion()
   rig.pose.bones['head'].rotation_quaternion=Quaternion((0,1,0),.10*math.sin(t))
   if clip=='fish':
    bend=.5-.5*math.cos(t);rig.pose.bones['neck'].rotation_quaternion=Quaternion((1,0,0),-.85*bend);rig.pose.bones['neck_upper'].rotation_quaternion=Quaternion((1,0,0),-.40*bend)
   if clip=='preen':rig.pose.bones['neck'].rotation_quaternion=Quaternion((0,0,1),1.1*(.5-.5*math.cos(t)));rig.pose.bones['head'].rotation_quaternion=Quaternion((1,0,0),.8*(.5-.5*math.cos(t)))
   rig.pose.bones['root'].location.z=(.008 if duck else .002)*math.sin(t)
   if clip=='takeoff':rig.pose.bones['root'].location.z=.4*(frame-1)/duration
   for b in rig.pose.bones:b.keyframe_insert('rotation_quaternion',frame=frame,group=b.name);b.keyframe_insert('location',frame=frame,group=b.name);b.keyframe_insert('scale',frame=frame,group=b.name)
 finish(name,rig,clips,{'kind':'bird','double_sided':True,'rest_pose':'Wings spread; select perch/idle/stand for grounded placement.','waterline_m':.085 if duck else None,'looping':{c:c!='takeoff' for c in clips},'root_motion':'takeoff rises 0.4 m; other clips in place'})

def mammal(name):
 dog=name=='dog';body=(0,0,.48) if dog else (0,0,.13);bs=(.12,.28,.14) if dog else (.062,.12,.066);head=(0,.29,.63) if dog else (0,.115,.20);hs=(.084,.105,.10) if dog else (.036,.043,.035)
 bones={'root':((0,0,0),(0,0,.05),None),'body':(body,(0,.16 if dog else .06,body[2]),'root'),'head':((0,.19 if dog else .075,.53 if dog else .155),head,'body')}
 for end,y in [('front',.20 if dog else .08),('rear',-.20 if dog else -.08)]:
  for s,sgn in [('L',1),('R',-1)]:
   h=(sgn*(.084 if dog else .043),y,body[2]);k=(h[0],y+(.01 if end=='front' else -.035),body[2]*.53);a=(h[0],y+(.025 if end=='front' else .01),.042 if dog else .016);bn=end+'_'+s
   bones[bn]=(h,k,'body');bones[bn+'_lower']=(k,a,bn);bones[bn+'_paw']=(a,(a[0],a[1]+(.05 if dog else .02),a[2]),bn+'_lower')
 tailpts=[(0,-.23,.52),(0,-.34,.62),(0,-.41,.78),(0,-.43,.88)] if dog else [(0,-.10,.14),(0,-.20,.19),(0,-.22,.31),(0,-.15,.38),(0,-.08,.33)]
 for j in range(len(tailpts)-1):bones['tail'+str(j)]=(tailpts[j],tailpts[j+1],'body' if j==0 else 'tail'+str(j-1))
 rig=armature(name+'_rig',bones);g=G();col='brown' if dog else 'fur';g.ell(body,bs,col,seg=20,rings=10)
 g.tube([(0,.12 if dog else .05,body[2]),head],[.10 if dog else .042,.063 if dog else .025],col,lambda t:{'body':1-t,'head':t},14);g.ell(head,hs,col,'head',20,10)
 muzzle=(0,head[1]+hs[1]*.82,head[2]-.025 if dog else head[2]-.009);g.ell(muzzle,(hs[0]*.64,hs[1]*.67,hs[2]*.42),'cream','head',14,8);g.ell((0,muzzle[1]+hs[1]*.55,muzzle[2]+.014 if dog else muzzle[2]),(hs[0]*.29,hs[1]*.18,hs[2]*.18),'black','head',12,6)
 for s,sgn in [('L',1),('R',-1)]:
  g.ell((sgn*hs[0]*.82,head[1]+hs[1]*.43,head[2]+hs[2]*.22),(hs[0]*.10,hs[0]*.14,hs[0]*.14),'black','head',10,6)
  if dog:g.tube([(sgn*.068,.27,.69),(sgn*.105,.235,.63),(sgn*.11,.265,.55)],[(.035,.018),(.04,.018),(.013,.008)],'chestnut','head',10)
  else:g.ell((sgn*.024,.105,.235),(.014,.011,.029),'fur','head',12,6);g.ell((sgn*.024,.114,.237),(.009,.003,.019),'chestnut','head',8,6)
  for end in ['front','rear']:
   bn=end+'_'+s;h,k,_=bones[bn];a=bones[bn+'_lower'][1];r=.040 if dog else .019
   g.tube([h,k,a],[r*1.2,r*.70,r*.50],col,lambda t:{bn:1-t,bn+'_lower':t},10)
   g.ell((a[0],a[1]+(.025 if dog else .01),.025 if dog else .009),(.033,.055,.025) if dog else (.016,.024,.009),'cream' if dog else 'fur',bn+'_paw',12,6)
 def tailweights(t):
  u=t*(len(tailpts)-1);j=min(len(tailpts)-2,int(u));f=u-j;return {'tail'+str(j):1-f,'tail'+str(min(j+1,len(tailpts)-2)):f} if j<len(tailpts)-2 else {'tail'+str(j):1}
 g.tube(tailpts,[.038,.031,.024,.006] if dog else [.028,.065,.078,.052,.006],col,tailweights,16)
 if dog:
  g.torus((0,.215,.59),.080,.011,'blue','head',20,8,axis='Z');marker('leash_attach',(0,.16,.63),rig,'head')
 g.object('body',P.material('bird_atlas',P.OUT/'wildlife'),rig)
 clips=['walk','sit','trot'] if dog else ['run','sit']
 for clip in clips:
  duration=32 if clip=='sit' else 24 if clip=='walk' else 16;action=bpy.data.actions.new(clip);action.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=action
  for frame in range(1,duration+2,2):
   t=(frame-1)/duration*math.tau
   for b in rig.pose.bones:b.matrix_basis.identity()
   shift=Vector((0,0,0));sitting=clip=='sit'
   if sitting:shift=Vector((0,-.06 if dog else -.018,-.18 if dog else -.05));rig.pose.bones['body'].location=rig.data.bones['body'].matrix_local.to_3x3().inverted()@shift
   else:rig.pose.bones['body'].location.z=.008*math.cos(t*2)
   bpy.context.view_layer.update()
   for end in ['front','rear']:
    for s,sgn in [('L',1),('R',-1)]:
     bn=end+'_'+s;h,k,_=bones[bn];a=Vector(bones[bn+'_lower'][1]);h=Vector(h)+shift;l1=rig.data.bones[bn].length;l2=rig.data.bones[bn+'_lower'].length
     if sitting:
      if end=='rear':a.y+=.13 if dog else .05
     else:
      phase=t+(math.pi if s=='R' else 0)+(math.pi if end=='rear' and clip!='run' else 0);a.y+=(.105 if dog else .055)*math.sin(phase);a.z+=(.065 if dog else .034)*max(0,math.cos(phase))
     if (a-h).length>l1+l2-.00001:a=h+(a-h).normalized()*(l1+l2-.00001)
     knee=solve_joint(h,a,l1,l2,(0,-1 if end=='rear' else 1,0));segment_pose(rig,bn,h,knee);segment_pose(rig,bn+'_lower',knee,a);segment_pose(rig,bn+'_paw',a,a+Vector((0,.05 if dog else .02,0)))
   rig.pose.bones['head'].rotation_quaternion=Quaternion((0,1,0),.04*math.sin(t));rig.pose.bones['tail0'].rotation_quaternion=Quaternion((0,1,0),.17*math.sin(t*2))
   for b in rig.pose.bones:b.keyframe_insert('location',frame=frame,group=b.name);b.keyframe_insert('rotation_quaternion',frame=frame,group=b.name)
 finish(name,rig,clips,{'kind':'mammal','looping':{c:True for c in clips},'root_motion':'in place','leash_marker':'leash_attach parented to head bone' if dog else None})

def butterfly(name):
 rig=armature(name+'_rig',{'root':((0,0,0),(0,0,.01),None),'wing.L':((0,0,0),(.03,0,0),'root'),'wing.R':((0,0,0),(-.03,0,0),'root')});g=G();span=.10 if name.endswith('monarch') else .12
 for s,sign in [('L',1),('R',-1)]:
  ids=[g.vert(p,'wing.'+s) for p in [(0,-span/2,0),(sign*span/2,-span/2,0),(sign*span/2,span/2,0),(0,span/2,0)]];u0,u1=(.5,1) if sign==1 else (.5,0);g.face(ids,[(u0,0),(u1,0),(u1,1),(u0,1)])
 g.object('wings',P.material(name,P.OUT/'wildlife',masked=True),rig);act=bpy.data.actions.new('flutter');act.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=act
 for f in range(1,14):
  for s,sign in [('L',1),('R',-1)]:
   b=rig.pose.bones['wing.'+s];b.rotation_quaternion=b.bone.matrix_local.to_quaternion().inverted()@Quaternion((0,1,0),sign*.9*math.sin((f-1)/12*math.tau))@b.bone.matrix_local.to_quaternion();b.keyframe_insert('rotation_quaternion',frame=f,group=b.name)
 finish(name,rig,['flutter'],{'kind':'butterfly card','looping':{'flutter':True},'wingspan_m':span,'double_sided':True},stem=name,masked=True)

def turtle():
 g=G();mat=P.material('bird_atlas',P.OUT/'wildlife');g.rod((-.42,0,.095),(.42,0,.095),.095,'bark',None,16);g.rod((.20,.02,.12),(.30,.20,.23),.035,'bark',None,10,radius2=.016)
 g.ell((0,0,.235),(.15,.20,.085),'green',None,20,10);g.ell((0,0,.203),(.14,.19,.022),'yellow',None,16,6)
 # Raised scute plates, with shell colored seams between them.
 for j in [-1,0,1]:
  for i in [-1,0,1]:g.ell((i*.078,j*.105,.299-.02*abs(i)-.015*abs(j)),(.047,.062,.017),'brown',None,8,4)
 g.ell((0,.205,.235),(.035,.062,.029),'green',None,12,6)
 for s in [-1,1]:
  g.ell((s*.030,.225,.244),(.003,.006,.006),'black',None,8,4)
  for y in [-.10,.10]:g.rod((s*.095,y,.218),(s*.18,y+.02,.18),.025,'green',None,8,radius2=.014)
 g.rod((0,-.16,.211),(0,-.26,.185),.019,'green',None,8,radius2=.002);g.object('turtle_and_log',mat);col=G();col.rod((-.42,0,.095),(.42,0,.095),.09,'bark',None,8);col.object('log-colonly',mat);marker('perch',(0,0,.32));finish('turtle_on_log',None,[],{'kind':'static turtle/log','collision':'log only'})

def finish(name,rig,clips,meta,stem='bird_atlas',masked=False):
 meta.update(animations=clips,scale='metres',front='Godot -Z',collision=meta.get('collision','Engine-managed animal avoidance; no baked rigid collider.'),authorship='Original procedural modeled wildlife')
 report=P.export('wildlife',name,meta,rig=rig,texture_stem=stem,masked=masked)
 assert report['triangles']<6000,(name,report['triangles'])
 if report['triangles']>3000:
  for o in bpy.context.scene.objects:
   if o.type!='MESH' or o.name.endswith('-colonly'):continue
   bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('distance_lod','DECIMATE');mod.ratio=2400/report['triangles']
   while o.modifiers.find(mod.name)>0:bpy.ops.object.modifier_move_up(modifier=mod.name)
   bpy.ops.object.modifier_apply(modifier=mod.name)
  for o in list(bpy.context.scene.objects):
   if o.name=='front_reference':bpy.data.objects.remove(o,do_unlink=True)
  P.export('wildlife',name+'_lod1',dict(meta,lod_of=name),rig=rig,texture_stem=stem,masked=masked)
if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:
  P.reset();bpy.context.scene.render.fps=24
  if name in ['cardinal','mockingbird','blue_jay','mallard','great_blue_heron']:bird(name)
  elif name in ['grey_squirrel','dog']:mammal(name)
  elif name.startswith('butterfly_'):butterfly(name)
  else:turtle()
