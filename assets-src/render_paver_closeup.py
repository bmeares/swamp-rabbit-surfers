"""One-square-meter delivered-map review, camera exactly 1.5 m above surface."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
name=sys.argv[-1];P.reset()
# Four-meter repeat means one quarter of the map on this one-meter crop.
o=P.mesh(name,[(-.5,-.5,0),(.5,-.5,0),(.5,.5,0),(-.5,.5,0)],[(0,1,2,3)],[[(.375,.375),(.625,.375),(.625,.625),(.375,.625)]])
o.data.materials.append(P.material(name,P.OUT/'roads'))
bpy.ops.object.camera_add(location=(.25,-.45,1.5));cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,0))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=35
scene=bpy.context.scene;scene.camera=cam
bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=Vector((-.6,-.77,-math.sin(math.radians(12)))).to_track_quat('-Z','Y').to_euler();sun.data.energy=4.5;sun.data.angle=math.radians(1);sun.data.color=(1,.66,.37)
scene.world=bpy.data.worlds.new('warm_sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.60,.55,.45,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.42
scene.view_settings.exposure=1.15;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=64;scene.cycles.use_denoising=False;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1200;scene.render.resolution_y=1200;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/('codex-closeup-'+name+'.png'));bpy.ops.render.render(write_still=True)
