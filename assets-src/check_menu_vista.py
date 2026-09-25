"""Check saved Blender reference against the engine-neutral camera/instance recipe."""
from pathlib import Path
import sys,json,hashlib,math,bpy
from mathutils import Vector
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2/vista';m=json.loads((O/'menu_vista.json').read_text());bpy.ops.wm.open_mainfile(filepath=str(R/m['reference']['source']));s=bpy.context.scene;c=s.camera
p=m['camera']['position_m'];look=m['camera']['look_at_m'];bp=Vector((p[0],-p[2],p[1]));bl=Vector((look[0],-look[2],look[1]));assert (c.location-bp).length<1e-5;direction=c.rotation_euler.to_quaternion()@Vector((0,0,-1));assert direction.dot((bl-bp).normalized())>.999999
fov=math.degrees(2*math.atan(c.data.sensor_height/(2*c.data.lens)));assert abs(fov-m['camera']['vertical_fov_degrees'])<1e-4
assert abs(c.data.clip_start-m['camera']['clip_near_m'])<1e-6 and abs(c.data.clip_end-m['camera']['clip_far_m'])<1e-6
assert [s.render.resolution_x,s.render.resolution_y]==m['reference']['resolution']
for i,item in enumerate(m['instances']):
 path=R/'game'/item['asset'];assert hashlib.sha256(path.read_bytes()).hexdigest()==item['sha256'];o=bpy.data.objects['instance_'+str(i)];p=item['position_m'];assert (o.location-Vector((p[0],-p[2],p[1]))).length<1e-4;assert abs(o.rotation_euler.z-math.radians(item['rotation_y_degrees']))<1e-5
for dep,digest in m['texture_dependencies_sha256'].items():assert hashlib.sha256((R/'game'/dep).read_bytes()).hexdigest()==digest
assert hashlib.sha256((R/m['terrain_context']['source']).read_bytes()).hexdigest()==m['terrain_context']['sha256']
assert 'engine_heightmap_reference' in bpy.data.objects
assert all(o.hide_render for o in s.objects if o.name.split('.')[0].endswith(('-col','-colonly')))
report={'status':'PASS','instances':len(m['instances']),'camera_position_godot':m['camera']['position_m'],'look_at_godot':look,'vertical_fov_degrees':fov,'checks':['saved camera position and optical axis match JSON','vertical sensor FOV and resolution match JSON','every saved instance transform matches JSON','all dependencies match recorded SHA256','all collision meshes hidden'],'hashes':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in O.iterdir() if p.suffix in ['.json','.png']}};(R/'.claude/mailbox/game-v2-unreal/evidence/codex-menu-vista-check.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
