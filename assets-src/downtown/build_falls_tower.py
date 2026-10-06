#!/usr/bin/env python3
"""Shared Falls Tower: brick podium, stepped glass middle and smaller glass top.
Uses the surveyed native footprint and elevation; no reference photograph is packaged.
"""
import json, sys
from pathlib import Path
import numpy as np
from shapely.geometry import Polygon
sys.path.insert(0,str(Path(__file__).parent))
from v3_hero_facades import Mesh
import glb
ROOT=Path(__file__).resolve().parents[2]
cat=json.loads((ROOT/'game/assets/v2/downtown/downtown_catalog.json').read_text())
b=next(b for b in cat['buildings'] if b['slug']=='dt_p0051_m0087')
p=max((Polygon(r).buffer(0) for r in b['footprint'] if len(r)>=4),key=lambda p:p.area).minimum_rotated_rectangle
ring=list(p.exterior.coords)[:-1];center=np.mean(ring,axis=0);x0,_,z0=b['position'];height=b['height_m'];m=Mesh()
def color(rgb):return [*rgb,1]
def quad(a,b,c,d,n,col):
 start=len(m.pos);m.quad(a,b,c,d,n,color(col))
 for offset in (-6,-3):
  ids=m.idx[offset:offset+3] if offset==-6 else m.idx[-3:]
  q=[np.array(m.pos[i]) for i in ids]
  if np.dot(np.cross(q[1]-q[0],q[2]-q[0]),n)<0:m.idx[offset+1],m.idx[offset+2]=m.idx[offset+2],m.idx[offset+1]
# Preserve the transverse width and the rear plane. Only the depth toward
# the falls retreats, leaving real terrace strips instead of concentric boxes.
axes=[(np.array(ring[(i+1)%4])-ring[i]) for i in range(2)]
axes=[a/np.linalg.norm(a) for a in axes]
toward_falls=np.array([0.,95.])-center
depth_axis=max(axes,key=lambda a:abs(np.dot(a,toward_falls)))
if np.dot(depth_axis,toward_falls)<0:depth_axis=-depth_axis
projected=[np.dot(np.array(q)-center,depth_axis) for q in ring]
rear=min(projected);front=max(projected)
levels=[]
for lo,hi,scale,wall in [(0,19.5,1,(.43,.19,.13)),(19.5,56,.82,(.12,.32,.39)),(56,height,.64,(.24,.44,.51))]:
 corners=[np.array(q)+depth_axis*((rear+(d-rear)*scale)-d) for q,d in zip(ring,projected)]
 levels.append((lo,hi,corners))
 for i,a in enumerate(corners):
  z=corners[(i+1)%4];u=(z-a)/np.linalg.norm(z-a);n=np.array([u[1],-u[0]]);L=np.linalg.norm(z-a)
  # Ring from shapely is clockwise; choose the normal that points away from the centre.
  if np.dot(n,(a+z)/2-center)<0:n=-n
  def pt(t,y,off=0):
   q=a+u*t+n*off;return(q[0]-x0,y,q[1]-z0)
  quad(pt(0,lo),pt(L,lo),pt(L,hi),pt(0,hi),(n[0],0,n[1]),wall)
  step=3.9 if lo else 4.4
  y=lo+.7
  while y+2.5<hi:
   t=.6
   while t+2.2<L:
    glass=(.13,.27,.31) if lo==0 else ((.31,.48,.53) if int(t/2.6+y/step)%3 else (.18,.34,.41))
    quad(pt(t,y,.035),pt(t+2,y,.035),pt(t+2,y+2.5,.035),pt(t,y+2.5,.035),(n[0],0,n[1]),glass)
    for v in [t,t+2]:quad(pt(v,y-.07,.06),pt(v+.07,y-.07,.06),pt(v+.07,y+2.57,.06),pt(v,y+2.57,.06),(n[0],0,n[1]),(.78,.79,.76))
    t+=2.6
   quad(pt(0,y+2.55,.065),pt(L,y+2.55,.065),pt(L,y+2.65,.065),pt(0,y+2.65,.065),(n[0],0,n[1]),(.77,.79,.77))
   y+=step
  quad(pt(0,hi-.35,.06),pt(L,hi-.35,.06),pt(L,hi,.06),pt(0,hi,.06),(n[0],0,n[1]),(.8,.81,.78))
 roof=[(q[0]-x0,hi,q[1]-z0) for q in corners]
 quad(*roof,(0,1,0),(.56,.59,.57))
# Fine dark mullions distinguish the middle curtain wall. Terrace parapets
# follow the falls-facing edge of each exposed roof strip.
for li,(lo,hi,corners) in enumerate(levels):
 if li==2:continue
 edge=max(range(4),key=lambda i:np.dot((corners[i]+corners[(i+1)%4])/2-center,depth_axis))
 a=corners[edge];b=corners[(edge+1)%4];u=(b-a)/np.linalg.norm(b-a);L=np.linalg.norm(b-a)
 def terrace_pt(t,y):
  q=a+u*t;return(q[0]-x0,y,q[1]-z0)
 quad(terrace_pt(0,hi),terrace_pt(L,hi),terrace_pt(L,hi+.95),terrace_pt(0,hi+.95),(depth_axis[0],0,depth_axis[1]),(.44,.56,.59))
 for t in np.arange(0,L,.9):
  quad(terrace_pt(t,hi),terrace_pt(min(t+.06,L),hi),terrace_pt(min(t+.06,L),hi+1.05),terrace_pt(t,hi+1.05),(depth_axis[0],0,depth_axis[1]),(.18,.22,.23))
out=ROOT/'game/assets/v3/heroes/falls_tower.glb' 
glb.write(out,[m.glb_mesh('Falls_Tower_three_stepped_blocks')],material_name='Brick_windows_and_glass')
print('Falls Tower',len(m.idx)//3,'triangles',out)
