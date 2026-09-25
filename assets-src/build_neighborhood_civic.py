"""1920s neighborhood school, profile-key monument sign and blank historic marker."""
from pathlib import Path
import sys,math,shutil,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import brick_box,quad,bevel,marker
from build_storefronts import window,text
from build_museums import merge,masonry_detail
from build_neighborhood_churches import entrance
from neighborhood_export import finish,selectable_quad

def school():
 P.reset();name='school_1920s';g,bc,walk=Geometry(),Geometry(),Geometry();w,d,h=28,18,8.6;brick_box(g,(0,0,h/2),(w,d,h));box(bc,(0,0,h/2),(w,d,h))
 for side in range(4):
  t=Geometry();length=w if side%2==0 else d;depth=d if side%2==0 else w;count=9 if side%2==0 else 5
  for floor in range(2):
   for j in range(count):
    x=-length/2+2.8+(length-5.6)*j/(count-1)
    if side==0 and floor==0 and abs(x)<1.8:continue
    window(t,x,depth/2+.07,2.3+floor*3.8,1.7,2.5,'stone')
    for dx in [-.42,.42]:box(t,(x+dx,depth/2+.18,2.3+floor*3.8),(.045,.09,2.4),'white')
  for x in [-length/2+.18,length/2-.18]:brick_box(t,(x,depth/2+.08,h/2),(.42,.18,h))
  for z in [.52,4.25,8.25]:bevel(t,(0,depth/2+.07,z),(length+.18,.24,.18),'skin',.02)
  merge(g,t,angle=side*math.pi/2)
 box(g,(0,0,h+.04),(w,d,.1),'rubber')
 for y in [-d/2,d/2]:brick_box(g,(0,y,h+.35),(w,.38,.7));bevel(g,(0,y,h+.75),(w+.2,.60,.16),'skin',.02)
 for x in [-w/2,w/2]:brick_box(g,(x,0,h+.35),(.38,d,.7));bevel(g,(x,0,h+.75),(.60,d+.2,.16),'skin',.02)
 # Central limestone portal and raised pediment, visually distinct from shops.
 entrance(g,walk,0,d/2,4.6)
 for x in [-1.65,1.65]:
  bevel(g,(x,d/2+.17,2.05),(.36,.42,3.2),'skin',.025);bevel(g,(x,d/2+.18,3.68),(.52,.55,.22),'skin',.02)
 bevel(g,(0,d/2+.18,3.9),(4.05,.58,.28),'skin',.02);text(g,'SCHOOL',(0,d/2+.32,4.35),.28,'skin')
 for x in [-2.35,2.35]:brick_box(g,(x,d/2+.03,6.85),(.4,.14,4.1))
 # Closed shallow triangular pediment prism.
 ps=[(-2.6,d/2+.01,9.12),(2.6,d/2+.01,9.12),(0,d/2+.01,10.45)];start=len(g.v)
 for yy in [0,.30]:
  for x,y,z in ps:g.vert((x,y+yy,z))
 for f in [(0,2,1),(3,4,5),(0,1,4,3),(1,2,5,4),(2,0,3,5)]:g.face([start+i for i in f],[g.uv_at('dark_paint',.5,.5)]*len(f))
 for a,b in [(ps[0],ps[2]),(ps[2],ps[1])]:g.rod((a[0],a[1]+.35,a[2]),(b[0],b[1]+.35,b[2]),.11,'skin',sides=4)
 box(g,(0,d/2+.18,9.10),(5.5,.50,.2),'skin');masonry_detail(g,-5.8,5.8,d/2+.026,.06,.31)
 for x in [-12,12]:g.rod((x,-d/2+.12,.05),(x,-d/2+.12,h+.4),.06,'steel',sides=10)
 P.mesh('shell-colonly',bc.v,bc.f);P.mesh('entry-colonly',walk.v,walk.f);stem='mill_brick_atlas';mat=P.material(name,P.OUT/'buildings',stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish('buildings',name,{'footprint_m':[w,d],'total_floors':2,'entrance_height_m':.45,'entry_depth_m':2.6,'style':'1920s brick neighborhood school, regional archetype','double_sided':True,'neighborhood_group':4,'collision':'Closed exterior shell plus supported entry platform and three steps; no interior.'},stem)
def monument():
 P.reset();name='neighborhood_sign';g,col=Geometry(),Geometry();stem='neighborhood_masonry_atlas'
 for suffix in ['albedo','normal','orm','emissive']:shutil.copyfile(P.OUT/'buildings'/f'mill_brick_atlas_{suffix}.png',P.OUT/'props'/f'{stem}_{suffix}.png')
 brick_box(g,(0,0,.71),(4,.75,1.42));box(col,(0,0,.71),(4,.75,1.42));bevel(g,(0,0,.12),(4.12,.88,.24),'skin',.035);bevel(g,(0,0,1.5),(4.24,1.0,.20),'skin',.035)
 for x in [-1.78,1.78]:brick_box(g,(x,.03,.78),(.43,.9,1.56));bevel(g,(x,.03,1.60),(.62,1.08,.16),'skin',.025)
 bevel(g,(0,.393,.91),(3.35,.10,.87),'skin',.025);mat=P.material(name,P.OUT/'props',stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));P.mesh('shell-colonly',col.v,col.f);selectable_quad('sign',3.17,.70,.454,.56,mat,(4,16),(4096,4096));marker('sign_center',(0,.46,.91))
 finish('props',name,{'footprint_m':[4,1],'double_sided':True,'neighborhood_group':4,'collision':'Closed monument base','labels_source':'data/neighborhoods/profiles.json display_name mapped by original profile key; Cleveland Park omitted per Fable.'},stem,{'sign':{'atlas':'neighborhood_names_atlas.png','catalog':'neighborhood_names_atlas.json','default_cell':0}})
def historic():
 P.reset();name='historic_marker';g,col=Geometry(),Geometry();stem='street_prop_atlas';g.rod((0,0,0),(0,0,2.6),.065,'steel',sides=16);g.rod((0,0,0),(0,0,.12),.15,'steel',sides=16);box(col,(0,0,1.3),(.14,.14,2.6));bevel(g,(0,0,2.12),(1.32,.13,1.06),'steel',.06);box(col,(0,0,2.12),(1.32,.13,1.06));bevel(g,(0,.077,2.1),(1.18,.045,.88),'skin',.04)
 # Scalloped cast crown and original stylized palmetto silhouette.
 ps=[(-.65,0,2.60),(.65,0,2.60)]+[(.65*math.cos(i*math.pi/20),0,2.60+.34*math.sin(i*math.pi/20)) for i in range(21)]
 start=len(g.v);count=len(ps)
 for yy in [0,.13]:
  for x,y,z in ps:g.vert((x,y+yy,z))
 for f in [tuple(reversed(range(count))),tuple(range(count,2*count))]+[(i,(i+1)%count,(i+1)%count+count,i+count) for i in range(count)]:g.face([start+j for j in f],[g.uv_at('steel',.5,.5)]*len(f))
 g.rod((0,.16,2.56),(0,.16,2.82),.014,'skin',sides=6)
 for i in range(7):
  a=.12+i*math.pi/6.5;g.rod((0,.16,2.79),(.18*math.cos(a),.16,2.79+.1*math.sin(a)),.012,'skin',sides=4)
 text(g,'HISTORIC MARKER',(0,.118,2.43),.075,'steel');mat=P.material(name,P.OUT/'props',stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));panel=Geometry();quad(panel,[(.52,.108,1.78),(-.52,.108,1.78),(-.52,.108,2.30),(.52,.108,2.30)],'skin');panel.object('text_plate',mat);P.mesh('shell-colonly',col.v,col.f);marker('marker_text',(0,.12,2.04));finish('props',name,{'footprint_m':[1.4,.3],'double_sided':True,'neighborhood_group':4,'runtime_text':{'mesh':'text_plate','marker':'marker_text','area_m':[1.04,.52],'front':'-Z','blank':True},'collision':'Closed metal post and plaque; original stylized SC-type marker, no historical claim supplied.'},stem)
if __name__=='__main__':
 for n in sys.argv[sys.argv.index('--')+1:]:{'school_1920s':school,'neighborhood_sign':monument,'historic_marker':historic}[n]()
