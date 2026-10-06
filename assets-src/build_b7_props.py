from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'assets-src/downtown'))
from v3_hero_facades import Mesh
import glb
m=Mesh()
def box(c,s,col):
 x,y,z=c;a,b,d=[q/2 for q in s];vs=[(x+u*a,y+v*b,z+w*d)for u,v,w in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
 for f,n in [((0,3,2,1),(0,0,-1)),((4,5,6,7),(0,0,1)),((0,4,7,3),(-1,0,0)),((1,2,6,5),(1,0,0)),((0,1,5,4),(0,-1,0)),((3,7,6,2),(0,1,0))]:m.quad(*(vs[i]for i in f),n,[*col,1])
box((0,.06,0),(4,.12,6),(.57,.45,.3))
for x in [-1.85,1.85]:
 for z in [-2.85,0,2.85]:box((x,1.45,z),(.18,2.8,.18),(.68,.56,.39))
# Open front entry, railings on both long sides and the back; timber balusters.
for side in [-1,1]:
 for y in [.32,1.08]:box((side*1.85,y,0),(.12,.12,5.6),(.5,.36,.22))
 for z in [q*.35 for q in range(-7,8)]:box((side*1.85,.7,z),(.06,.76,.06),(.61,.46,.28))
for y in [.32,1.08]:box((0,y,2.85),(3.7,.12,.12),(.5,.36,.22))
for x in [q*.35 for q in range(-5,6)]:box((x,.7,2.85),(.06,.76,.06),(.61,.46,.28))
for side in [-1,1]:
 for z in [-3,3]:box((0,2.7,z),(4.4,.2,.18),(.43,.32,.22))
 roof=[(-2.35,2.8,-3.35),(0,3.5,-3.35),(0,3.5,3.35),(-2.35,2.8,3.35)] if side<0 else [(0,3.5,-3.35),(2.35,2.8,-3.35),(2.35,2.8,3.35),(0,3.5,3.35)]
 m.quad(*roof,(side*.3,1,0),[.25,.3,.27,1])
# This box helper supplies outward CCW faces; Mesh.quad's facade winding is reversed.
m.idx=[index for i in range(0,len(m.idx),3) for index in (m.idx[i],m.idx[i+2],m.idx[i+1])]
glb.write(str(ROOT/'game/assets/v2/buildings/rectangular_gazebo.glb'),[m.glb_mesh('Open_rectangular_gazebo')])
# Writer exports vertex colours; runtime and browser use them explicitly.
