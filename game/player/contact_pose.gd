extends RefCounted
# Contact compression keeps feet/pedals and grips fixed while hips, knees and
# elbows absorb the weight. All edits use the current animated pose and preserve
# its segment lengths; nothing replaces the wardrobe's existing animation.
const MOTION = preload("res://player/locomotion.gd")

static func turn(sk: Skeleton3D,indices: Dictionary,bone: String,angle: float):
 if not indices.has(bone) or absf(angle)<.00001:return
 var index: int=indices[bone];var pose:=sk.get_bone_global_pose(index)
 pose.basis=Basis(Vector3.RIGHT,angle)*pose.basis
 sk.set_bone_global_pose(index,pose)

static func chain(sk: Skeleton3D,indices: Dictionary,names: Array,poses: Array):
 if poses.size()!=3:return
 var first: Transform3D=poses[0];var middle: Transform3D=poses[1];var end: Transform3D=poses[2]
 var start:=sk.get_bone_global_pose(indices[names[0]]).origin
 var a:=first.origin.distance_to(middle.origin)
 var b:=middle.origin.distance_to(end.origin)
 if minf(a,b)<.001:return
 var pole:=middle.origin-(first.origin+end.origin)*.5
 if pole.length_squared()<.00001:pole=Vector3.FORWARD if str(names[0]).begins_with("thigh") else Vector3.BACK
 var target:=end.origin
 if start.distance_to(target)>a+b-.0001:target=start+(target-start).normalized()*(a+b-.0001)
 var elbow:=MOTION.joint(start,target,a,b,pole)
 first.basis=Basis(Quaternion((middle.origin-first.origin).normalized(),(elbow-start).normalized()))*first.basis
 middle.basis=Basis(Quaternion((end.origin-middle.origin).normalized(),(target-elbow).normalized()))*middle.basis
 first.origin=start;middle.origin=elbow;end.origin=target
 sk.set_bone_global_pose(indices[names[0]],first)
 sk.set_bone_global_pose(indices[names[1]],middle)
 sk.set_bone_global_pose(indices[names[2]],end)

static func apply(sk: Skeleton3D,indices: Dictionary,scale_value: float,tuck: float,crouch: float,launch: float,planted: bool,inertia:=0.0):
 var chains: Array=[]
 if planted:
  for side in ["L","R"]:
   for names in [["thigh."+side,"shin."+side,"foot."+side],["upper_arm."+side,"forearm."+side,"hand."+side]]:
    if not names.all(func(n):return indices.has(n)):continue
    chains.append([names,[sk.get_bone_global_pose(indices[names[0]]),sk.get_bone_global_pose(indices[names[1]]),sk.get_bone_global_pose(indices[names[2]])]])
 if indices.has("hips"):
  var index: int=indices.hips;var pose:=sk.get_bone_global_pose(index)
  pose.origin.y-=(.11*tuck+.085*crouch)*scale_value
  sk.set_bone_global_pose(index,pose)
 turn(sk,indices,"spine",-.13*tuck-.07*crouch+.035*launch+inertia)
 for side in ["L","R"]:
  if not planted:
   turn(sk,indices,"thigh."+side,.85*tuck+.36*crouch)
   turn(sk,indices,"shin."+side,-1.45*tuck-.72*crouch)
   turn(sk,indices,"foot."+side,.60*tuck+.36*crouch)
  turn(sk,indices,"upper_arm."+side,.10*tuck-.08*launch)
  turn(sk,indices,"forearm."+side,-.16*tuck-.12*crouch)
 if planted:
  for data: Array in chains:chain(sk,indices,data[0],data[1])
