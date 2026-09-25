"""Cut opaque garment borders into the skin mesh; keep interpolated rig weights."""
import bmesh,math
from geometry import Geometry

def clean_hems(obj,name):
 bm=bmesh.new();bm.from_mesh(obj.data);uv=bm.loops.layers.uv.active;deform=bm.verts.layers.deform.active
 # Exact planes replace nearest-surface color labels at shirt, sleeve, short and sock edges.
 planes=[(2,z) for z in [.23,.55,.564,1.01,1.024,1.18,1.192]]
 if name.endswith('jogger'):planes += [(0,x) for x in [-.187,-.180,.180,.187]]
 for axis,value in planes:
  co=[0,0,0];co[axis]=value;normal=[0,0,0];normal[axis]=1
  bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),dist=1e-7,plane_co=co,plane_no=normal)
 g=Geometry()
 for face in bm.faces:
  p=face.calc_center_median();ref=face.loops[0][uv].uv;cell=int(ref.x*4)+4*int((1-ref.y)*4);region=None
  if cell in [5,7,8,9]:
   if .16<p.z<.30:region='white' if p.z<.23 else 'skin'
   if .52<p.z<.595:region='skin' if p.z<.55 else 'dark_paint' if p.z<.564 else 'pants'
   if .94<p.z<1.08 and abs(p.x)<.23:region='pants' if p.z<1.01 else 'dark_paint' if p.z<1.024 else 'cloth'
   if name.endswith('skater') and 1.145<p.z<1.225 and abs(p.x)>.22:region='skin' if p.z<1.18 else 'dark_paint' if p.z<1.192 else 'cloth'
   if name.endswith('jogger') and 1.024<p.z<1.5:
    region='skin' if abs(p.x)>.187 else 'dark_paint' if abs(p.x)>.180 else ('cloth' if cell==8 else None)
  if region:
   for loop in face.loops:
    v=loop.vert.co;loop[uv].uv=g.uv_at(region,(math.atan2(v.y,v.x)/math.tau+.5)*.94+.03,(v.z/1.85)*.94+.03)
 # Plane intersections interpolate weights; restrict to the same four-influence contract.
 for vert in bm.verts:
  w=vert[deform];pairs=sorted(w.items(),key=lambda x:x[1],reverse=True)[:4];total=sum(v for _,v in pairs)
  w.clear()
  for key,value in pairs:w[key]=value/total
 bmesh.ops.triangulate(bm,faces=list(bm.faces));bm.to_mesh(obj.data);bm.free();obj.data.update()
