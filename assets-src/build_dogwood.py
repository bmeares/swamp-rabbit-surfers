"""Original flowering dogwood with low spreading tiers and opposite sprays."""
from pathlib import Path
import math,random,sys,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from build_foliage import Geometry

def build(age,low=False):
 P.reset();ai=['young','medium','mature'].index(age);scale=[.4,.7,1][ai];h=7.5*scale;spread=4.1*scale;R=random.Random(831+ai*37);g=Geometry();tips=[];sides=5 if low else 12
 trunk=[(math.sin(j*.6)*.055*scale,0,h*j/10) for j in range(9)]
 g.tube(trunk,[.18*scale*(1-.85*j/8) for j in range(9)],sides,'bark')
 for tier in range(6):
  z=h*(.28+tier*.105);reach=spread*(1-.11*tier)
  for k in range(4):
   a=k*math.pi/2+tier*.55;start=Vector((0,0,z));end=Vector((math.cos(a)*reach,math.sin(a)*reach,z+h*.07));mid=start.lerp(end,.5)+Vector((0,0,-h*.025));radius=.055*scale*(1-tier*.09)
   g.tube([start,mid,end],[radius,radius*.5,.006*scale],4 if low else 8,'bark')
   for j in range(3):
    t=.4+j*.23;origin=mid.lerp(end,(t-.5)*2) if t>=.5 else start.lerp(mid,t*2)
    for side in [-1,1]:
     aa=a+side*.72;e=origin+Vector((math.cos(aa),math.sin(aa),.24))*reach*.28
     g.tube([origin,origin.lerp(e,.55),e],[radius*.37,radius*.16,.003*scale],3 if low else 6,'bark',.05);tips.append((origin,e,aa))
 count=680 if low else [1800,2300,2800][ai]
 for i in range(count):
  start,end,a=tips[i%len(tips)];c=start.lerp(end,R.uniform(.25,1.25));c+=Vector((R.uniform(-.24,.24),R.uniform(-.24,.24),R.uniform(-.16,.16)))*scale
  w=R.uniform(.45,.75)*scale**.35*(1.7 if low else 1);cell='blossom' if i%3==0 else 'twig';tilt=R.uniform(.55,1.35)
  if low:
   right=Vector((math.cos(a),math.sin(a),0));up=Vector((-math.sin(a)*math.sin(tilt),math.cos(a)*math.sin(tilt),math.cos(tilt)))
   ids=[g.vertex(c+right*(u-.5)*w+up*(v-.5)*w,.5+.5*v) for u,v in [(0,0),(1,0),(1,1),(0,1)]];g.face(ids,[g.atlas(cell,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
  else:g.card(c,w,w,cell,a+R.uniform(-.45,.45),tilt,1,cols=1)
 top=max(v[2] for v in g.v);g.v=[(x,y,max(0,z*h/top)) for x,y,z in g.v]
 name='dogwood_'+age+('_lod1' if low else '');g.object(name).data.materials.append(P.material(name,P.OUT/'foliage','dogwood_atlas_summer',True))
 col=Geometry();col.tube([(0,0,0),(0,0,h*.28)],[.22*scale,.14*scale],8,'bark');col.object('trunk-col')
 P.export('foliage',name,{'species':'dogwood','age':age,'nominal_height_m':h,'reference':'https://plants.ces.ncsu.edu/plants/cornus-florida/','modeled_limit':'Original understory silhouette with broad horizontal tiers and four-bract spring cards; not a surveyed specimen.','lod':1 if low else 0,'wind':'COLOR_0.r; disable vertex_color_use_as_albedo'},texture_stem='dogwood_atlas_summer',masked=True)
if __name__=='__main__':
 for age in ['young','medium','mature']:
  for low in [False,True]:build(age,low)
