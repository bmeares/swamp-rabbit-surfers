"""Two extra outfits on the accepted cycling anatomy and shared rider rig."""
from pathlib import Path
import sys,json,math,fcntl,hashlib,bpy,bmesh
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from neighborhood_export import write_glb
from validate_assets import read_glb

def main(name):
 bpy.ops.wm.open_mainfile(filepath=str(P.SOURCE/'rider/rider_cycling.blend'));bpy.context.preferences.filepaths.save_version=0;rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');o=next(o for o in bpy.context.scene.objects if o.type=='MESH');rig.animation_data.action=None
 for b in rig.pose.bones:b.matrix_basis.identity()
 for obj in list(bpy.context.scene.objects):
  if obj not in [rig,o]:bpy.data.objects.remove(obj,do_unlink=True)
 mat=P.material(name,P.OUT/'rider');o.data.materials.clear();o.data.materials.append(mat);g=Geometry()
 if name=='rider_jogger':
  g.ellipsoid((0,-.005,1.78),(.096,.09,.063),'cloth','head',28,12);g.ellipsoid((0,.098,1.80),(.107,.10,.009),'cloth','head',28,8)
  g.torus((0,-.003,1.746),.089,.003,'white','head',28,6,axis='Z')
 else:
  # Vented helmet and soft elbow/knee/wrist protection for the inline-skater kit.
  rows=[]
  for j in range(9):
   phi=.05+j/8*1.52;row=[]
   for k in range(32):
    a=k*math.tau/32;row.append(g.vert((.104*math.sin(phi)*math.cos(a),-.006+.10*math.sin(phi)*math.sin(a),1.735+.13*math.cos(phi)),'head'))
   rows.append(row)
  for j in range(8):
   for k in range(32):g.face((rows[j][k],rows[j+1][k],rows[j+1][(k+1)%32],rows[j][(k+1)%32]),[g.uv_at('paint',u,v) for u,v in [(k/32,j/8),(k/32,(j+1)/8),((k+1)/32,(j+1)/8),((k+1)/32,j/8)]])
  for x in [-.06,-.03,0,.03,.06]:g.ellipsoid((x,.010,1.845-abs(x)*.42),(.007,.05,.003),'black','head',12,6)
  for s,side in [(1,'L'),(-1,'R')]:
   g.ellipsoid((s*.145,.055,.565),(.064,.026,.072),'dark_paint','thigh.'+side,20,10);g.ellipsoid((s*.291,-.023,1.171),(.043,.022,.05),'dark_paint','forearm.'+side,16,8);g.torus((s*.298,.023,.95),.043,.008,'dark_paint','hand.'+side,20,6,axis='Z');g.tube([(s*.083,0,1.75),(s*.072,.054,1.61),(s*.012,.075,1.595)],[.003]*3,'rubber','head',6)
 detail=g.object('outfit_details',mat,rig);bpy.ops.object.select_all(action='DESELECT');o.select_set(True);detail.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.join();o.name=name
 o.data.calc_loop_triangles()
 if len(o.data.loop_triangles)>30000:
  bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('outfit_budget','DECIMATE');mod.ratio=30000/len(o.data.loop_triangles);bpy.ops.object.modifier_move_up(modifier=mod.name);bpy.ops.object.modifier_apply(modifier=mod.name)
 from outfit_hems import clean_hems
 clean_hems(o,name)
 clips=sorted(a.name for a in bpy.data.actions);meta={'outfit':'jogger shorts/tank/cap' if name.endswith('jogger') else 'inline-skater jersey/shorts/helmet/protective pads','animations':clips,'animation_fps':24,'rig':'Accepted18bone rider contract','life_animation_extensions':{c:{'loop':c not in ['climb_out','dive'],'root_motion':c in ['climb_out','dive']} for c in ['glide','swim','tread','climb_out','dive']}}
 r=P.export('rider',name,meta,rig=rig);p=P.OUT/'rider'/(name+'.glb');d,b=read_glb(p);d.setdefault('extras',{})['life_animation_extensions']=meta['life_animation_extensions'];write_glb(p,d,b);r.update(sha256=hashlib.sha256(p.read_bytes()).hexdigest(),bytes=p.stat().st_size);(P.EVIDENCE/f'codex-{name}.json').write_text(json.dumps(r,indent=2)+'\n')
 with (P.SOURCE/'asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);m['rider/'+name]=r;f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:main(name)
