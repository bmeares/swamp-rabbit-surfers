"""Four original civilian traffic vehicles with the accepted Greenlink wheel-axis contract."""
from pathlib import Path
import sys,math,json,hashlib,fcntl,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry,armature
from build_airplane import panel
DATA={'sedan':(1.82,4.65,1.46,.32,1.36,-1.36),'small_suv':(1.86,4.35,1.72,.36,1.25,-1.27),'pickup':(1.98,5.28,1.80,.39,1.60,-1.56),'delivery_van':(1.94,5.00,2.35,.36,1.54,-1.46)}
def marker(name,p):o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=p;return o

def main(name):
 P.reset();w,L,H,r,fy,ry=DATA[name];g=Geometry();hw=w/2;front=L/2;rear=-L/2;waist=.95 if name=='sedan' else 1.12;roofrear=-.85 if name=='sedan' else -1.55 if name=='small_suv' else -.48 if name=='pickup' else -2.20;rooffront=.68 if name=='sedan' else .78 if name=='small_suv' else .88;windbottom=1.21 if name=='sedan' else 1.35 if name=='small_suv' else 1.55;roofw=hw-.18
 bones={'chassis':((0,0,0),(0,0,.30),None)}
 for axle,y in [('front',fy),('rear',ry)]:
  for side,s in [('L',-1),('R',1)]:
   c=(s*(hw-.09),y,r);parent='chassis'
   if axle=='front':parent='steer_front_'+side;bones[parent]=(c,(c[0],c[1],c[2]+.25),'chassis')
   bones['wheel_'+axle+'_'+side]=(c,(c[0]+.25,c[1],c[2]),parent)
 rig=armature(name+'_rig',bones)
 # Central underbody and formed side panels with actual arch openings.
 g.box((0,0,.46),(w-.40,L-.30,.28),'rubber','chassis',.10)
 g.box((0,0,waist-.10),(w-.08,L-.12,.20),'paint','chassis',.095,4)
 for s in [-1,1]:
  x=s*hw
  for j in range(100):
   y0=rear+.07+(L-.14)*j/100;y1=rear+.07+(L-.14)*(j+1)/100
   def bottom(y):
    z=.32 if name=='sedan' else .40
    for axle in [fy,ry]:
     d=abs(y-axle)
     if d<r+.06:z=max(z,r+math.sqrt((r+.06)**2-d*d))
    return z
   panel(g,[(x,y0,bottom(y0)),(x,y1,bottom(y1)),(x,y1,waist),(x,y0,waist)],'paint','chassis')
  for y in [fy,ry]:
   ps=[(s*(hw+.007),y+(r+.062)*math.cos(a),r+(r+.062)*math.sin(a)) for a in [j*math.pi/32 for j in range(33)]];g.tube(ps,[.018]*len(ps),'dark_paint' if name!='sedan' else 'paint','chassis',8)
  g.rod((s*(hw+.01),rear+.22,waist-.09),(s*(hw+.01),front-.25,waist-.09),.013,'chrome','chassis',8)
  # Visible door seams, handles and side mirror housings.
  for y in ([.14,-.91] if name!='pickup' else [.25,-.45]):
   g.rod((x+s*.006,y,.45),(x+s*.006,y,waist),.0028,'dark_paint','chassis',6);g.box((x+s*.014,y+.15,waist-.15),(.025,.15,.032),'chrome','chassis',.012,3)
  g.rod((s*(hw-.02),windbottom-.11,waist+.10),(s*(hw+.11),windbottom-.16,waist+.16),.022,'rubber','chassis',10);g.box((s*(hw+.13),windbottom-.15,waist+.19),(.15,.24,.14),'paint','chassis',.05,4);g.box((s*(hw+.215),windbottom-.15,waist+.19),(.010,.18,.092),'chrome','chassis',.03,3)
 # Hood and cabin: sculpted bevels, sloped windshield, roof and greenhouse.
 hoodlen=front-windbottom;g.box((0,windbottom+hoodlen/2,waist+.025),(w-.065,hoodlen+.035,.10),'paint','chassis',.06,4)
 # Cabin closed prism has independent planar glass inserts, with painted pillars.
 points=[(-hw+.06,windbottom,waist),(hw-.06,windbottom,waist),(roofw,rooffront,H-.055),(-roofw,rooffront,H-.055)]
 panel(g,points,'glass','chassis');panel(g,[(-roofw,roofrear,H-.055),(roofw,roofrear,H-.055),(hw-.06,roofrear-.40,waist),(-hw+.06,roofrear-.40,waist)],'glass' if name!='delivery_van' else 'paint','chassis')
 g.box((0,(roofrear+rooffront)/2,H-.025),(roofw*2+.09,rooffront-roofrear+.09,.09),'paint','chassis',.045,4)
 for s in [-1,1]:
  q=[(s*(hw-.045),windbottom,waist+.008),(s*(hw-.045),roofrear-.40,waist+.008),(s*roofw,roofrear,H-.055),(s*roofw,rooffront,H-.055)]
  panel(g,q,'paint' if name=='delivery_van' else 'glass','chassis')
  for a,b in [(q[0],q[3]),(q[1],q[2]),(q[2],q[3]),(q[0],q[1])]:g.rod(a,b,.033,'paint','chassis',10)
  py=.10;g.rod((s*(hw-.04),py,waist),(s*roofw,py,H-.035),.034,'dark_paint','chassis',10)
  if name=='delivery_van':
   panel(g,[(s*(hw-.040),windbottom-.09,waist+.07),(s*(hw-.040),.08,waist+.07),(s*(roofw+.006),.08,H-.14),(s*(roofw+.006),rooffront-.09,H-.14)],'glass','chassis')
   for y in [-.18,-1.75]:g.rod((s*(hw-.035),y,waist),(s*(roofw+.006),y,H-.15),.004,'dark_paint','chassis',6)
   g.rod((s*(hw+.008),-1.9,waist-.27),(s*(hw+.008),-.22,waist-.27),.016,'steel','chassis',8)
  if name=='small_suv':
   g.rod((s*.57,-1.37,H+.025),(s*.57,.51,H+.025),.023,'steel','chassis',10)
 for x in [-.43,.43]:g.rod((x,windbottom+.01,waist+.07),(x+.23,windbottom-.12,waist+.27),.010,'rubber','chassis',8)
 # Pickup cargo bed is genuinely open; other bodies have a closed rear deck/tailgate.
 if name=='pickup':
  g.box((0,(rear-.58)/2,.83),(w-.30,abs(rear+.58),.075),'rubber','chassis',.025)
  for s in [-1,1]:g.box((s*(hw-.055),(rear-.55)/2,1.17),(.15,abs(rear+.55),.41),'paint','chassis',.045);g.rod((s*(hw-.055),rear+.04,1.40),(s*(hw-.055),-.55,1.40),.045,'rubber','chassis',10)
  g.box((0,rear+.07,1.16),(w-.06,.15,.43),'paint','chassis',.045);g.box((0,rear-.014,1.27),(.28,.023,.050),'black','chassis',.015)
  for x in [-.6,-.3,0,.3,.6]:g.rod((x,rear+.13,.88),(x,-.60,.88),.012,'steel','chassis',6)
 else:
  if name=='sedan':g.box((0,(rear+roofrear-.40)/2,waist+.015),(w-.07,abs(rear-roofrear+.4),.08),'paint','chassis',.045)
  if name=='delivery_van':
   g.box((0,rear+.07,(H+waist)/2),(w-.15,.12,H-waist),'paint','chassis',.045);g.rod((0,rear-.005,waist),(0,rear-.005,H-.15),.004,'dark_paint','chassis',6)
   for x in [-.12,.12]:g.box((x,rear-.021,1.23),(.050,.020,.17),'rubber','chassis',.015)
 # Fascias, grille slots, plates and dedicated emissive light UV regions.
 for y in [front-.025,rear+.025]:g.box((0,y,.68),(w-.03,.17,.46),'paint','chassis',.07,4)
 for y in [front+.025,rear-.025]:g.box((0,y,.41),(w-.08,.15,.16),'dark_paint','chassis',.055,3);g.box((0,y+(.09 if y>0 else -.09),.66),(.39,.018,.15),'black','chassis',.018)
 g.box((0,front+.073,.76),(.91,.035,.24),'black','chassis',.028)
 for j in range(6):g.rod((-.42,front+.096,.67+j*.035),(.42,front+.096,.67+j*.035),.006,'chrome','chassis',6)
 for s in [-1,1]:
  x=s*(hw-.24);g.box((x,front+.052,.91),(.35,.07,.145),'white','chassis',.045,4);g.box((x,rear-.07,1.0 if name=='pickup' else .92),(.23,.055,.19),'red','chassis',.037,4)
  g.box((s*(hw-.075),front+.031,.81),(.085,.036,.055),'gold','chassis',.018);marker('headlight_'+('L' if s<0 else 'R'),(x,front+.12,.91));marker('taillight_'+('L' if s<0 else 'R'),(x,rear-.12,.95))
 # Treaded wheels, recessed alloy spokes and wheel-specific skin weights.
 for axle,y in [('front',fy),('rear',ry)]:
  for side,s in [('L',-1),('R',1)]:
   bn='wheel_'+axle+'_'+side;c=Vector((s*(hw-.09),y,r));g.torus(c,r-.09,.09,'rubber',bn,48,12)
   g.rod(c+Vector((s*.06,0,0)),c+Vector((s*.09,0,0)),r-.10,'black',bn,32)
   g.torus(c+Vector((s*.10,0,0)),r-.125,.023,'chrome',bn,32,8)
   for j in range(5):
    a=j*math.tau/5;g.rod(c+Vector((s*.113,.055*math.sin(a),.055*math.cos(a))),c+Vector((s*.10,(r-.13)*math.sin(a+.13),(r-.13)*math.cos(a+.13))),.025,'steel',bn,8)
    at=c+Vector((s*.12,.055*math.sin(a),.055*math.cos(a)));g.rod(at,at+Vector((s*.009,0,0)),.009,'chrome',bn,6)
   g.rod(c+Vector((s*.105,0,0)),c+Vector((s*.126,0,0)),.038,'chrome',bn,16)
   for j in range(36):
    a=j*math.tau/36;at=c+Vector((0,(r-.004)*math.sin(a),(r-.004)*math.cos(a)));g.rod(at+Vector((-.053,0,0)),at+Vector((.053,0,0)),.0035,'dark_paint',bn,4)
 o=g.object(name,P.material('ambient_vehicle',P.OUT/'vehicles'),rig);marker('driver_seat',(-.36,.42,.74));marker('exhaust',(-.52,rear-.12,.31))
 meta={'kind':'original civilian ambient vehicle','size_m':[w,L,H],'wheel_radius_m':r,'wheel_axes':'Wheels local Y=world X, spin -distance/radius forward Godot-Z. steer_front_L/R localY up.','rig':'chassis; steer_front_L/R parents wheel_front_L/R; wheel_rear_L/R','collision':'Engine vehicle/controller collision','paint_mask':'ambient_vehicle_paint_mask.png','paint_variants_srgb':{'slate_blue':[65,96,137],'warm_red':[145,58,43]},'paint_default_srgb':[190,196,202],'paint_formula':'albedo *= mix(vec3(1), srgb_to_linear(selected)/srgb_to_linear(default), mask.r); mask is linear','double_sided':True,'emission_strength':2.0}
 o.data.calc_loop_triangles();count=len(o.data.loop_triangles)
 if count>14500:
  bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('base_budget','DECIMATE');mod.ratio=14000/count;bpy.ops.object.modifier_move_up(modifier=mod.name);bpy.ops.object.modifier_apply(modifier=mod.name)
 export(name,meta,rig)
 bpy.context.view_layer.objects.active=o;o.data.calc_loop_triangles();mod=o.modifiers.new('lod1_budget','DECIMATE');mod.ratio=4000/len(o.data.loop_triangles);bpy.ops.object.modifier_move_up(modifier=mod.name);bpy.ops.object.modifier_apply(modifier=mod.name)
 for obj in list(bpy.context.scene.objects):
  if obj.name=='front_reference':bpy.data.objects.remove(obj,do_unlink=True)
 export(name+'_lod1',dict(meta,lod_of=name),rig)

def export(name,meta,rig):
 r=P.export('vehicles',name,meta,rig=rig,texture_stem='ambient_vehicle');mask=P.OUT/'vehicles/ambient_vehicle_paint_mask.png';r['textures']['paint_mask']={'file':str(mask.relative_to(P.ROOT)),'size':[2048,2048],'sha256':hashlib.sha256(mask.read_bytes()).hexdigest()};(P.EVIDENCE/f'codex-{name}.json').write_text(json.dumps(r,indent=2)+'\n')
 with (P.SOURCE/'asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);m['vehicles/'+name]=r;f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:main(name)
