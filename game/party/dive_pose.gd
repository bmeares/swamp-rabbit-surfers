extends "res://party/bonk_pose.gd"
# Collision-driven belly flop: damped spring limbs and a recoverable physical slide.
var spin:=0.0
var impulse:=0.0
var springs: Array=[]
var speeds: Array=[]
func begin(source: Node3D,push: Vector2,seconds: float):
 super.begin(source,push,seconds)
 for sk: Skeleton3D in skeletons:
  var angles: Array=[]; var velocities: Array=[]
  for i in sk.get_bone_count(): angles.append(0.0); velocities.append(sin(i*2.7)*7.0)
  springs.append(angles); speeds.append(velocities)
func impact():
 impulse=5.0; spin+=.45
func _process(dt: float):
 if finished: return
 if not is_instance_valid(original) or not is_instance_valid(copy): finish(); return
 original.visible=false; elapsed+=dt
 var t:=elapsed/duration
 if t>=1: finish(); return
 var flop:=smoothstep(0,.22,t)*(1-smoothstep(.70,1,t))
 impulse=move_toward(impulse,0,dt*12)
 rotation.x=-flop*1.40
 rotation.z=flop*(sin(elapsed*8)*.22+spin)
 position=base_transform.origin+Vector3(0,.28*flop,.45*flop)
 for index in skeletons.size():
  var sk: Skeleton3D=skeletons[index]
  for i in sk.get_bone_count():
   var bone:=sk.get_bone_name(i).to_lower()
   if not ("arm" in bone or "hand" in bone or "thigh" in bone or "shin" in bone or "leg" in bone): continue
   var target:=sin(elapsed*12+i*2.3)*.55*flop
   var speed: float=speeds[index][i]
   speed+=(target-float(springs[index][i]))*65*dt-speed*5.5*dt+impulse*sin(i)*dt
   springs[index][i]=clampf(float(springs[index][i])+speed*dt,-1.0,1.0); speeds[index][i]=speed
   sk.set_bone_pose_rotation(i,bone_poses[index][i]*Quaternion(Vector3.FORWARD if "arm" in bone else Vector3.RIGHT,float(springs[index][i])))
