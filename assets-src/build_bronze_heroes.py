"""Static public-art studies from city photographs and original continuous anatomy."""
from pathlib import Path
import sys,math,bpy,bmesh,json
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry,segment_pose,solve_joint
from neighborhood_export import finish
from build_civic_v2 import marker

REFERENCE='https://storymaps.arcgis.com/stories/a7d64b2605374b3c9cb292a5c0a901f0'
def combine(objects):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 bpy.context.view_layer.objects.active=objects[0];bpy.ops.object.join();return objects[0]

def actor(kind,mat,offset=(0,0,0),scale=1):
 female=kind=='sterling_girl';source=P.SOURCE/('npc/average_female.blend' if female else 'rider/rider_casual.blend')
 with bpy.data.libraries.load(str(source),link=False) as (available,loaded):loaded.objects=available.objects
 objs=[o for o in loaded.objects if o]
 for o in objs:bpy.context.collection.objects.link(o)
 rig=next(o for o in objs if o.type=='ARMATURE');rig.animation_data_clear();rig.name=kind+'_rig';rig.hide_viewport=False
 selected=[]
 for o in objs:
  keep=o==rig or o.type=='MESH' and (not female or o.name.split('.')[0] in ['body','face_oval','hair_bob','outfit_casual'])
  if not keep:bpy.data.objects.remove(o,do_unlink=True)
  elif o.type=='MESH':o.hide_set(False);o.hide_render=False;selected.append(o)
 for b in rig.pose.bones:b.matrix_basis.identity()
 body=combine(selected);body.name=kind+'_figure';body.data.materials.clear();body.data.materials.append(mat)
 # Distinct proportions and shallow cast-cloth folds; faces keep the sculpted eyes/nose/lips.
 for v in body.data.vertices:
  p=v.co
  if not female and .40<p.z<1.48:
   p.y+=.0018*math.sin(p.z*62+p.x*17)*math.sin(p.z*13)**2
  if not female and p.z>1.55:
   fade=min(1,max(0,(p.z-1.55)/.07))
   if kind=='heller':p.x*=1+.10*fade;p.y+=.009*math.exp(-((p.z-1.66)/.055)**2)*max(0,p.y/.09)
   elif kind=='poinsett':p.x*=1+.07*fade
   elif kind=='townes':p.x*=1-.055*fade
 # Replace source scalp for Heller, Poinsett and Townes with authored hair profiles.
 if not female and kind!='sterling_boy':
  bm=bmesh.new();bm.from_mesh(body.data);uv=bm.loops.layers.uv.active;delete=[]
  for f in bm.faces:
   co=f.calc_center_median();p=f.loops[0][uv].uv;cell=int(p.x*4)+4*int((1-p.y)*4)
   if cell==6 and co.z>1.74:delete.append(f)
  bmesh.ops.delete(bm,geom=delete,context='FACES');bm.to_mesh(body.data);bm.free()
 g=Geometry()
 if not female:
  # Rounded skull and joint volumes close the cap surfaces before cast union.
  g.ellipsoid((0,-.004,1.754),(.089,.086,.059),'steel','head',48,24)
  g.ellipsoid((0,-.005,.97),(.207,.128,.133),'steel','hips',48,24)
 if kind in ['heller','townes','poinsett']:
  # Tailored jacket shell with lapels, pockets, cuffs and buttons.
  z0=.84 if kind=='poinsett' else .88
  ps=[];rs=[]
  for j in range(24):
   t=j/23;z=z0+(1.498-z0)*t;neckfade=max(0,(z-1.435)/.063);ps.append((0,-.008,z));rs.append(((.247-.036*math.sin(t*math.pi))*(1-neckfade)+.059*neckfade,(.118+.011*math.sin(t*math.pi))*(1-neckfade)+.052*neckfade))
  g.tube(ps,rs,'steel',lambda t:{'hips':max(0,1-t*2),'spine':min(1,t*2)},48)
  for sign in [-1,1]:
   points=[(sign*.044,.083,1.466),(sign*.119,.111,1.40),(sign*.083,.137,1.33),(sign*.026,.139,1.18)]
   ids=[g.vert(p,'spine') for p in points];g.face(ids,[g.uv_at('gold',u,v) for u,v in [(0,1),(1,1),(1,0),(0,0)]])
   g.tube(points,[.0028]*4,'dark_paint','spine',8)
   g.box((sign*.129,.113,1.095),(.082,.016,.030),'steel','hips',bevel=.007)
  for z in [1.18,1.095]:g.ellipsoid((.018,.139,z),(.006,.003,.006),'gold','spine',16,8)
  if kind=='heller':
   for x in [-.026,.026]:g.ellipsoid((x,.079,1.485),(.025,.012,.013),'dark_paint','neck',24,12)
   g.ellipsoid((0,.085,1.485),(.008,.01,.011),'gold','neck',16,8)
  elif kind=='poinsett':g.tube([(0,.086,1.486),(0,.118,1.42),(0,.129,1.30)],[(.030,.012),(.027,.014),(.016,.008)],'gold','spine',24)
 # Continuous cloth tubes with blended knee/elbow weights; rounded shoulder ends.
 if True:
  for side,sign in [('L',1),('R',-1)]:
   for parts,radii in [(('upper_arm','forearm'),(.067,.055,.042)),(('thigh','shin'),(.096,.074,.057))]:
    first,second=[rig.data.bones[p+'.'+side] for p in parts];a,b,c=first.head_local/(.94 if female else 1),first.tail_local/(.94 if female else 1),second.tail_local/(.94 if female else 1)
    ps=[];rs=[]
    arm=parts[0]=='upper_arm'
    for j in range(49):
     t=j/48;u=min(1,t*2);v=max(0,t*2-1);p=a.lerp(b,u) if t<.5 else b.lerp(c,v)
     r=radii[0]*(1-u)+radii[1]*u if t<.5 else radii[1]*(1-v)+radii[2]*v
     r+=.0025*math.sin(t*math.pi*16)*math.sin(t*math.pi)
     if not arm and t<.12:r*=.65+.35*t/.12
     if arm and t<.075:
      p+=(a-b).normalized()*(.045*(1-t/.075));r*=math.sqrt(max(.025,1-(1-t/.075)**2))
     ps.append(p);rs.append((r,r*.95))
    def clothweights(t):
     q=max(0,min(1,(t-.38)/.24));return {parts[0]+'.'+side:1-q,parts[1]+'.'+side:q}
    g.tube(ps,rs,'steel',clothweights,48)
 if kind in ['jackson','sterling_boy']:
  ps=[(0,-.005,z) for z in [.87,.94,1.04,1.16,1.30,1.42,1.46,1.495]]
  g.tube(ps,[(.218,.131),(.217,.132),(.19,.129),(.19,.123),(.205,.120),(.223,.11),(.165,.09),(.058,.052)],'steel',lambda t:{'hips':max(0,1-t*2),'spine':min(1,t*2)},48)
 if kind=='jackson':
  g.ellipsoid((0,-.006,1.766),(.096,.089,.066),'steel','head',48,24);g.ellipsoid((0,.085,1.795),(.105,.104,.010),'steel','head',40,12)
  for a in [-.8,-.4,0,.4,.8]:g.tube([(.093*math.sin(a)*math.sin(j*math.pi/24),-.006+.087*math.cos(a)*math.sin(j*math.pi/24),1.765+.065*math.cos(j*math.pi/24)) for j in range(13)],[.0015]*13,'dark_paint','head',6)
  g.torus((0,0,1.026),.160,.008,'dark_paint','hips',48,8,axis='Z');g.box((0,.118,1.025),(.041,.014,.031),'gold','hips',bevel=.004)
  for side,sign in [('L',1),('R',-1)]:g.torus((sign*.145,0,.55),.061,.008,'steel','thigh.'+side,32,8,axis='Z')
 elif kind!='heller' and not female:
  g.ellipsoid((0,-.01,1.759),(.09,.085,.046),'dark_paint','head',40,20)
  for i in range(20):
   x=-.075+i*.0075;g.tube([(x,-.060,1.766-abs(x)*.06),(x+.006,-.007,1.802-abs(x)*.14),(x+.012,.043,1.775-abs(x)*.12)],[.003]*3,'steel','head',8)
 elif kind=='heller':
  for sign in [-1,1]:g.ellipsoid((sign*.078,-.020,1.748),(.017,.061,.040),'dark_paint','head',24,12)
 if kind=='townes':
  for sign in [-1,1]:
   g.tube([(sign*.037+.027*math.cos(k*math.tau/48),.096,1.702+.023*math.sin(k*math.tau/48)) for k in range(49)],[.0018]*49,'gold','head',6);g.rod((sign*.064,.094,1.711),(sign*.087,-.005,1.715),.0018,'gold','head',8)
  g.tube([(-.01,.099,1.707),(0,.112,1.714),(.01,.099,1.707)],[.0017]*3,'gold','head',8)
 if kind=='sterling_boy':
  g.tube([(-.065,.073,1.474),(0,.129,1.36),(.065,.073,1.474)],[.006]*3,'gold','spine',12)
  # Raised school letter, authored curves rather than a texture from a photograph.
  g.tube([(.13,.127,1.38),(.08,.137,1.38),(.068,.140,1.355),(.12,.137,1.33),(.13,.137,1.305),(.075,.139,1.30)],[.009]*6,'gold','spine',12)
 if female:
  rows=[]
  for j in range(25):
   t=j/24;row=[]
   for k in range(64):
    a=k*math.tau/64;rx=.18+.14*t+.009*math.sin(a*14)*t;ry=.12+.10*t;z=1.04-.76*t;side=.5+.5*math.tanh(math.cos(a)*4);w={'hips':1-t*.65,'thigh.L':t*.65*side,'thigh.R':t*.65*(1-side)};row.append(g.vert((rx*math.cos(a),ry*math.sin(a),z),w))
   rows.append(row)
   if j:
    for k in range(64):g.face((rows[j-1][k],rows[j-1][(k+1)%64],row[(k+1)%64],row[k]),[g.uv_at('steel',u,v) for u,v in [(k/64,(j-1)/24),((k+1)/64,(j-1)/24),((k+1)/64,j/24),(k/64,j/24)]])
  for ring in [list(reversed(rows[0])),rows[-1]]:g.face(ring,[g.uv_at('steel',.5,.5)]*len(ring))
  for z in [1.38,1.29,1.20,1.11]:g.ellipsoid((0,.125,z),(.006,.003,.006),'gold','spine',12,8)
  # The native female rig is .94 scale relative to the shared adult proportions.
  g.v=[tuple(Vector(v)*.94) for v in g.v]
 detail=g.object(kind+'_tailoring',mat,rig);body=combine([body,detail])
 # Static statue posing. Canonical targets are scaled for the existing female rest rig.
 f=.94 if female else 1
 def pose(b,a,z):segment_pose(rig,b,Vector(a)*f,Vector(z)*f)
 seated=kind in ['townes','poinsett'];hips=Vector((0,0,.58 if seated else .76 if kind=='sterling_boy' else .98));lean=.08 if seated else -.015
 base=hips+Vector((0,0,.12));top=base+Vector((0,.38*math.sin(lean),.38*math.cos(lean)));pose('hips',hips,base);pose('spine',base,top);neck=top+Vector((0,0,.07));pose('neck',top,neck);pose('head',neck,neck+Vector((-.045 if kind=='townes' else 0,0,.23)))
 targets={
  'heller':{'R':(-.31,.26,1.28),'L':(.20,.065,1.02)},
  'townes':{'R':(-.075,.33,.75),'L':(.17,.36,.72)},
  'poinsett':{'R':(-.16,.34,.66),'L':(.16,.31,.67)},
  'jackson':{'R':(-.36,.24,1.30),'L':(-.27,.23,1.37)},
  'sterling_boy':{'R':(-.28,.18,1.06),'L':(.27,.19,1.14)},
  'sterling_girl':{'R':(-.15,.22,1.20),'L':(.29,.04,.87)}}[kind]
 for side,sign in [('L',1),('R',-1)]:
  hip=hips+Vector((sign*.145,0,0));ankle=Vector((sign*(.19 if kind=='jackson' else .145),.40 if seated else .06*sign if kind=='heller' else .08*sign if kind.startswith('sterling') else -.10*sign,.12))
  if kind=='heller' and side=='R':ankle.x=-.26;hip.z-=.012
  if kind=='sterling_boy' and side=='R':ankle.y=.32;ankle.z-=.14
  if kind=='sterling_girl' and side=='R':ankle.z+=.14/f;ankle.y=-.04
  knee=solve_joint(hip,ankle,rig.data.bones['thigh.'+side].length/f,rig.data.bones['shin.'+side].length/f,(0,1,0))
  pose('thigh.'+side,hip,knee);pose('shin.'+side,knee,ankle);foot=ankle+Vector((sign*.015,.14,-.045));pose('foot.'+side,ankle,foot);pose('toe.'+side,foot,foot+Vector((0,.09,-.01)))
  shoulder=top+Vector((sign*.239,0,-.04));wrist=Vector(targets[side]);wrist.z-=.22 if kind=='sterling_boy' else 0;elbow=solve_joint(shoulder,wrist,rig.data.bones['upper_arm.'+side].length/f,rig.data.bones['forearm.'+side].length/f,(sign*.25,-1,0));pose('upper_arm.'+side,shoulder,elbow);pose('forearm.'+side,elbow,wrist)
  tip=wrist+Vector((.08 if side=='R' and seated else -.07 if side=='L' and seated else 0,.025,-.02 if seated else -.08))
  if kind=='heller' and side=='R':tip=wrist+Vector((0,.09,.008))
  pose('hand.'+side,wrist,tip)
 # Apply the posed mesh, remove skeleton and all animation data from the static sculpture.
 bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT');body.select_set(True);bpy.context.view_layer.objects.active=body;bpy.ops.object.convert(target='MESH');body=bpy.context.object;body.parent=None;bpy.data.objects.remove(rig,do_unlink=True)
 # Fuse posed anatomy and tailoring into one sculptural surface before the final budget.
 mod=body.modifiers.new('cast_union','REMESH');mod.mode='VOXEL';mod.voxel_size=.0035;mod.use_smooth_shade=True;bpy.ops.object.modifier_apply(modifier=mod.name)
 mod=body.modifiers.new('cast_polish','SMOOTH');mod.factor=.6;mod.iterations=10;bpy.ops.object.modifier_apply(modifier=mod.name)
 body.data.calc_loop_triangles();mod=body.modifiers.new('hero_budget','DECIMATE');mod.ratio=min(1,(48000 if kind.startswith('sterling') else 56000)/len(body.data.loop_triangles));mod.use_collapse_triangulate=True;bpy.ops.object.modifier_apply(modifier=mod.name)
 uv=(body.data.uv_layers.active or body.data.uv_layers.new(name='UVMap')).data
 for poly in body.data.polygons:
  for li in poly.loop_indices:
   p=body.data.vertices[body.data.loops[li].vertex_index].co;uv[li].uv=g.uv_at('steel',(math.atan2(p.y,p.x)/math.tau+.5)*.94+.03,(p.z/2)*.94+.03)
 for layer in list(body.data.color_attributes):body.data.color_attributes.remove(layer)
 body.data.materials.clear();body.data.materials.append(mat);body.location=offset;body.scale=(scale,)*3;bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 return body

def text_mesh(g,text,location,size,region='gold'):
 bpy.ops.object.text_add(location=location,rotation=(math.pi/2,0,math.pi));o=bpy.context.object;o.data.body=text;o.data.align_x='CENTER';o.data.size=size;o.data.extrude=.0008;o.data.resolution_u=4;bpy.ops.object.convert(target='MESH');start=len(g.v)
 for v in o.data.vertices:g.vert(o.matrix_world@v.co)
 for p in o.data.polygons:g.face([start+i for i in p.vertices],[g.uv_at(region,.5,.5)]*len(p.vertices))
 bpy.data.objects.remove(o,do_unlink=True)

def main(name):
 P.reset();mat=P.material(name,P.OUT/'props','bronze_atlas');g,c=Geometry(),Geometry();actors=[];kind={'statue_max_heller':'heller','statue_shoeless_joe':'jackson','statue_joel_poinsett':'poinsett','statue_charles_townes':'townes','sterling_high_memorial':'sterling'}[name]
 if kind=='heller':
  for j,(w,h) in enumerate([(1.8,.12),(1.35,.10),(.76,.08)]):z=[0,.12,.22][j];g.box((0,0,z+h/2),(w,w*.72,h),'white',bevel=.012);c.box((0,0,z+h/2),(w,w*.72,h),'white')
  actors.append(actor(kind,mat,(0,0,.30),1.10));c.box((0,0,1.28),(.60,.52,1.96),'steel');text_mesh(g,'MAX HELLER',(0,.655,.075),.082)
 elif kind=='jackson':
  g.box((0,0,.17),(1.5,1.15,.34),'white',bevel=.04);c.box((0,0,.17),(1.5,1.15,.34),'white');actors.append(actor(kind,mat,(0,0,.34),1.04));c.box((0,0,1.26),(.7,.55,1.84),'steel')
  g.rod((-.40,.27,1.66),(.26,-.18,2.02),.018,'steel',sides=40,radius2=.044,segments=20);g.ellipsoid((.26,-.18,2.02),(.045,.043,.045),'steel',segments=32,rings=16);g.ellipsoid((-.40,.27,1.66),(.030,.03,.028),'steel',segments=24,rings=12);text_mesh(g,'SHOELESS JOE JACKSON',(0,.578,.17),.075)
 elif kind in ['townes','poinsett']:
  g.box((0,0,.05),(2.3,1.65,.10),'white',bevel=.025);c.box((0,0,.05),(2.3,1.65,.10),'white');actors.append(actor(kind,mat,(.40,0,.10),1.0));c.box((.40,.15,.71),(.50,.80,1.22),'steel')
  if kind=='townes':
   for x in [-.93,.90]:
    for y in [-.24,.25]:g.rod((x,y,.1),(x,y,.56),.035,'dark_paint',sides=16);c.rod((x,y,.1),(x,y,.56),.045,'steel',sides=8)
    g.tube([(x,-.25,.13),(x,-.29,.6),(x,-.38,.96)],[.032]*3,'dark_paint',sides=16)
   for y in [-.24,-.14,-.04,.06,.16,.26]:g.box((0,y,.55),(2.08,.086,.035),'gold',bevel=.009)
   for j in range(5):g.box((0,-.29-j*.018,.66+j*.075),(2.08,.039,.053),'dark_paint',bevel=.008)
   c.box((0,0,.54),(2.08,.60,.06),'steel');c.box((0,-.35,.81),(2.08,.08,.40),'steel');g.box((.45,.38,.77),(.25,.18,.012),'gold',bevel=.005);g.rod((.35,.36,.82),(.45,.44,.78),.003,'gold',sides=12);marker('seat',(-.58,0,.58))
  else:
   g.box((0,-.08,.32),(2.10,.72,.44),'dark_paint',bevel=.025);c.box((0,-.08,.32),(2.10,.72,.44),'steel');g.box((-.77,0,.70),(.35,.24,.28),'steel',bevel=.05);g.tube([(-.91,0,.83),(-.90,0,.93),(-.64,0,.93),(-.63,0,.83)],[.017]*4,'steel',sides=16);marker('seat',(-.3,0,.55))
  text_mesh(g,'CHARLES TOWNES' if kind=='townes' else 'JOEL POINSETT',(0,.828,.041),.07)
 elif kind=='sterling':
  # Brick school steps with low wing walls, two distinct student figures.
  for j in range(3):
   z=.14*(j+1);y=-.44*j;g.box((0,y,z/2),(2.5,.9,z),'white');c.box((0,y,z/2),(2.5,.9,z),'white')
   for k in range(10):g.box((-1.12+k*.25,y+.43,z-.069),(.237,.028,.127),'wood',bevel=.005)
   for k in range(10):g.box((-1.12+k*.25,y+.19,z+.009),(.237,.42,.018),'wood',bevel=.003)
  for sign in [-1,1]:
   for j in range(8):
    for k in range(5):g.box((sign*1.28,-1.02+k*.25,.068+j*.14),(.24,.237,.126),'wood',bevel=.006)
   c.box((sign*1.28,-.52,.56),(.26,1.5,1.12),'steel')
  actors.append(actor('sterling_boy',mat,(-.50,-.82,.42),1.0));actors.append(actor('sterling_girl',mat,(.48,-.06,.14),1.0))
  for x,y,z in [(-.5,-.50,1.33),(.48,.02,.99)]:c.box((x,y,z),(.50,.50,1.60),'steel')
  g.box((-.23,-.63,1.44),(.17,.065,.29),'steel',bevel=.008);g.box((-.78,-.62,1.38),(.12,.018,.20),'gold',bevel=.004)
  for y in [.145,.18]:g.box((.31,y,1.20),(.18,.04,.25),'steel',bevel=.008)
  g.box((.78,-.02,.68),(.20,.14,.24),'steel',bevel=.045);g.tube([(.70,-.02,.79),(.71,-.02,.93),(.84,-.02,.93),(.86,-.02,.79)],[.012]*4,'steel',sides=12);text_mesh(g,'STERLING HIGH SCHOOL',(0,.471,.064),.095)
 g.object('base_and_details',mat);c.object('structure-colonly',mat);meta={'family':'downtown bronze heroes','reference':REFERENCE,'representation':'Original modeled study from city photographs; approximate portrait and dimensions, not a scan or reproduction mesh','materials':'Original procedural cast bronze, patina, stone and brick; no photographic pixels shipped','lod1_target_triangles':14000 if kind=='sterling' else 9000,'double_sided':True}
 finish('props',name,meta,'bronze_atlas')

if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:main(name)
