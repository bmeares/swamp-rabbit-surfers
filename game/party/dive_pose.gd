extends "res://party/bonk_pose.gd"
# The capsule owns contact. This bounded puppet follows its launch, impact and
# recovery instead of completing a canned tumble while the rider is still flying.
const FEEL = preload("res://player/feel_prefs.gd")
const CONTACT = preload("res://player/contact_pose.gd")
var springs: Array=[]
var speeds: Array=[]
var bone_indices: Array=[]
var flop:=0.0
var roll:=0.0
var roll_speed:=0.0
var recoil:=0.0
var _recovery_left:=-1.0
var _recovery_duration:=.16
var _recovery_flop:=0.0
var _last_floor_time:=-1.0

func begin(source: Node3D,push: Vector2,seconds: float):
 super.begin(source,push,seconds)
 for sk: Skeleton3D in skeletons:
  var angles: Array=[];var velocities: Array=[]
  var indices: Dictionary={}
  for i in sk.get_bone_count():
   angles.append(0.0);velocities.append(sin(i*2.7)*2.1)
   indices[sk.get_bone_name(i)]=i
  springs.append(angles);speeds.append(velocities);bone_indices.append(indices)

func impact(normal:=Vector3.UP,strength:=6.0):
 if not normal.is_finite() or not is_finite(strength):return
 var amount:=clampf(strength/10.0,.15,1.3)
 recoil=minf(1.0,recoil+amount*.6)
 var rider: Node3D=get_parent()
 var side: float=rider.global_basis.x.dot(normal) if is_instance_valid(rider) else .0
 roll_speed=clampf(roll_speed-side*amount*2.4,-3,3)
 for index in speeds.size():
  for i in speeds[index].size():
   speeds[index][i]=clampf(float(speeds[index][i])+sin(i*2.3+1.0)*amount*3.8,-7,7)

func recover(seconds:=.16):
 if _recovery_left >= 0:return
 _recovery_duration=clampf(seconds,.08,.25)
 _recovery_left=_recovery_duration
 _recovery_flop=flop

func _process(dt: float):
 if finished:return
 if not is_instance_valid(original) or not is_instance_valid(copy):finish();return
 original.visible=false
 dt=clampf(dt,0,.12)
 elapsed+=dt
 var rider: Node3D=get_parent()
 var left: float=float(rider.get("_dive_t")) if rider and rider.get("_dive_t")!=null else duration-elapsed
 var floor_time: float=float(rider.get("_dive_floor_time")) if rider and rider.get("_dive_floor_time")!=null else -1.0
 # Remote players receive the contact phase with movement replication; their
 # presentation responds even though only the owner moves the capsule.
 if floor_time>=0 and _last_floor_time<0:impact(Vector3.UP,6.0)
 _last_floor_time=floor_time
 if left<=.16 and elapsed>.08:recover(maxf(.08,left))
 if _recovery_left>=0:
  _recovery_left=maxf(0,_recovery_left-dt)
  flop=_recovery_flop*smoothstep(0,1,_recovery_left/_recovery_duration)
  if _recovery_left<=0:finish();return
 else:
  flop=smoothstep(0,.20,elapsed)
 var quiet:=FEEL.reduce_motion()
 var steps:=maxi(1,ceili(dt*120.0))
 var step:=dt/steps
 for substep in steps:
  roll_speed+=(-roll*52.0-roll_speed*10.0)*step
  roll=clampf(roll+roll_speed*step,-.28,.28)
 recoil=move_toward(recoil,0,dt*4.5)
 var contact:=smoothstep(0,.12,floor_time) if floor_time>=0 else 0.0
 rotation.x=-flop*(lerpf(1.40,1.51,contact)-(0.0 if quiet else recoil*.08))
 rotation.z=0.0 if quiet else roll*flop
 position=base_transform.origin+Vector3(0,lerpf(.27,.14,contact)*flop,.40*flop)
 copy.basis=base_transform.basis
 for index in skeletons.size():
  var sk: Skeleton3D=skeletons[index]
  for i in sk.get_bone_count():
   var bone:=sk.get_bone_name(i).to_lower()
   var arm: bool="arm" in bone or "hand" in bone
   var leg: bool="thigh" in bone or "shin" in bone or "leg" in bone
   if not arm and not leg:continue
   var stance:=(-.25 if "forearm" in bone else .16 if arm else .26 if "shin" in bone else -.13)*flop
   var target:=stance if quiet else stance+sin(elapsed*6.5+i*2.3)*.12*flop
   for substep in steps:
    var speed: float=speeds[index][i]
    speed+=((target-float(springs[index][i]))*72.0-speed*8.0)*step
    speeds[index][i]=clampf(speed,-7,7)
    springs[index][i]=clampf(float(springs[index][i])+speed*step,-.85,.85)
   var angle: float=target if quiet else float(springs[index][i])*flop
   sk.set_bone_pose_rotation(i,bone_poses[index][i]*Quaternion(Vector3.FORWARD if arm else Vector3.RIGHT,angle))
  # Reach into the leap, brace the elbows, and let the heels kick up behind.
  # Global hinge axes make this work on both wardrobe builds and their LODs.
  for side in ["L","R"]:
   CONTACT.turn(sk,bone_indices[index],"upper_arm."+side,flop*2.65)
   CONTACT.turn(sk,bone_indices[index],"forearm."+side,flop*.40)
   CONTACT.turn(sk,bone_indices[index],"thigh."+side,flop*.12)
   CONTACT.turn(sk,bone_indices[index],"shin."+side,-flop*(.82 if side=="L" else 1.02))
