extends SkeletonModifier3D
# Two bone arm IK on the existing wardrobe rig. The authored gait keeps its
# spine and legs; both wrists meet the same rigid grip without stretching limbs.
const MOTION=preload("res://player/locomotion.gd")
const RIGHT_GRIP:=Vector3(0,-.08,.025)
const LEFT_GRIP:=Vector3(.10,-.11,-.10)
var owner_ref: WeakRef
var primary:=false
var scale_value:=1.0
var right_upper:=-1
var right_fore:=-1
var right_hand:=-1
var left_upper:=-1
var left_fore:=-1
var left_hand:=-1
var right_a:=0.0
var right_b:=0.0
var left_a:=0.0
var left_b:=0.0
var right_rest:=Transform3D.IDENTITY
var right_elbow_rest:=Transform3D.IDENTITY
var right_wrist_rest:=Transform3D.IDENTITY
var left_rest:=Transform3D.IDENTITY
var left_elbow_rest:=Transform3D.IDENTITY
var left_wrist_rest:=Transform3D.IDENTITY
var last_grip:=Transform3D.IDENTITY
var applied_frames:=0

func setup(toy: Node3D,is_primary: bool):
 owner_ref=weakref(toy);primary=is_primary

func _ready():
 var sk:=get_skeleton()
 if sk==null:return
 right_upper=sk.find_bone("upper_arm.R");right_fore=sk.find_bone("forearm.R");right_hand=sk.find_bone("hand.R")
 left_upper=sk.find_bone("upper_arm.L");left_fore=sk.find_bone("forearm.L");left_hand=sk.find_bone("hand.L")
 if mini(mini(right_upper,right_fore),mini(right_hand,mini(left_upper,mini(left_fore,left_hand))))<0:active=false;return
 right_rest=sk.get_bone_global_rest(right_upper);right_elbow_rest=sk.get_bone_global_rest(right_fore);right_wrist_rest=sk.get_bone_global_rest(right_hand)
 left_rest=sk.get_bone_global_rest(left_upper);left_elbow_rest=sk.get_bone_global_rest(left_fore);left_wrist_rest=sk.get_bone_global_rest(left_hand)
 right_a=right_rest.origin.distance_to(right_elbow_rest.origin);right_b=right_elbow_rest.origin.distance_to(right_wrist_rest.origin)
 left_a=left_rest.origin.distance_to(left_elbow_rest.origin);left_b=left_elbow_rest.origin.distance_to(left_wrist_rest.origin)
 var hips:=sk.find_bone("hips")
 if hips>=0:scale_value=clampf(sk.get_bone_global_rest(hips).origin.y/.98,.6,1.6)

func _arm(sk: Skeleton3D,right: bool,at: Vector3,target: Vector3,gun_basis: Basis):
 var first: Transform3D=right_rest if right else left_rest
 var middle: Transform3D=right_elbow_rest if right else left_elbow_rest
 var end: Transform3D=right_wrist_rest if right else left_wrist_rest
 var a:=right_a if right else left_a;var b:=right_b if right else left_b
 var elbow:=MOTION.joint(at,target,a,b,gun_basis*Vector3(-1 if right else 1,-.5,.65))
 first.basis=Basis(Quaternion((middle.origin-first.origin).normalized(),(elbow-at).normalized()))*first.basis
 middle.basis=Basis(Quaternion((end.origin-middle.origin).normalized(),(target-elbow).normalized()))*middle.basis
 first.origin=at;middle.origin=elbow;end.origin=target
 end.basis=gun_basis*(Basis.IDENTITY if right else Basis(Vector3.RIGHT,1.3))*end.basis
 sk.set_bone_global_pose(right_upper if right else left_upper,first)
 sk.set_bone_global_pose(right_fore if right else left_fore,middle)
 sk.set_bone_global_pose(right_hand if right else left_hand,end)

func _process_modification_with_delta(_dt: float):
 var toy: Node3D=owner_ref.get_ref() if owner_ref else null
 var sk:=get_skeleton()
 if not is_instance_valid(toy) or not toy.pose_enabled or sk==null or right_hand<0 or left_hand<0:return
 var right_at:=sk.get_bone_global_pose(right_upper).origin
 var left_at:=sk.get_bone_global_pose(left_upper).origin
 var aimed: Basis=sk.global_basis.orthonormalized().inverse()*toy.aim_basis
 var gun_at: Vector3=(right_at+left_at)*.5+aimed*(Vector3(-.04,-.10,-.33)+Vector3(0,0,toy.recoil*.045))*scale_value
 var right_offset:=aimed*RIGHT_GRIP*scale_value;var left_offset:=aimed*LEFT_GRIP*scale_value
 # Keep both grips attainable on either wardrobe build and through torso bob.
 # Move the entire tool instead of pulling a hand away or stretching an arm.
 for pass_index in 4:
  var delta:=gun_at+right_offset-right_at;var reach:=right_a+right_b-.012*scale_value
  if delta.length()>reach:gun_at-=delta.normalized()*(delta.length()-reach)
  delta=gun_at+left_offset-left_at;reach=left_a+left_b-.012*scale_value
  if delta.length()>reach:gun_at-=delta.normalized()*(delta.length()-reach)
 _arm(sk,true,right_at,gun_at+right_offset,aimed)
 _arm(sk,false,left_at,gun_at+left_offset,aimed)
 last_grip=Transform3D(aimed.scaled(Vector3.ONE*scale_value),gun_at)
 applied_frames+=1
 if primary and not toy.following_physics:toy.global_transform=sk.global_transform*last_grip
