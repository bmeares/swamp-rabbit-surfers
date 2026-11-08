extends Node3D
# Brief local victory hop/wave. Uses the same visual-copy pattern as PartyBonkPose.
# The peer-owned rider, collisions and animation state remain untouched.
var original: Node3D
var copy: Node3D
var rider: Node3D
var original_visible:=true
var elapsed:=0.0
var duration:=2.2
var skeletons: Array=[]
var bone_poses: Array=[]
var finished:=false
var style:=0

func begin(source: Node3D, owner_rider: Node3D, variant: int):
 original=source
 rider=owner_rider
 original_visible=source.visible
 style=posmod(variant,3)
 copy=source.duplicate(0)
 copy.visible=original_visible
 add_child(copy)
 for animator in copy.find_children("*","AnimationPlayer",true,false):
  animator.process_mode=Node.PROCESS_MODE_DISABLED
 skeletons=copy.find_children("*","Skeleton3D",true,false)
 for skeleton: Skeleton3D in skeletons:
  var poses: Array=[]
  for i in skeleton.get_bone_count(): poses.append(skeleton.get_bone_pose_rotation(i))
  bone_poses.append(poses)
 original.set_meta("party_pose_hidden",true)
 original.set_meta("party_victory_active",true)
 original.visible=false
 global_transform=rider.global_transform

func _process(dt: float):
 if finished: return
 if not is_instance_valid(original) or not is_instance_valid(rider): finish(); return
 original.visible=false
 elapsed+=dt
 if elapsed>=duration: finish(); return
 var t:=elapsed/duration
 var envelope:=sin(t*PI)
 global_transform=rider.global_transform
 # Three bounded patterns: two happy hops, a sway, and a little victory nod.
 position.y+=maxf(0,sin(t*TAU*(2 if style==0 else 1)))*envelope*0.24
 rotation.z+=sin(t*TAU*2)*envelope*(0.08 if style==1 else 0.035)
 rotation.x+=sin(t*TAU)*envelope*(0.07 if style==2 else 0.025)
 for index in skeletons.size():
  var skeleton: Skeleton3D=skeletons[index]
  for i in skeleton.get_bone_count():
   var bone: String=skeleton.get_bone_name(i).to_lower()
   if "arm" in bone and "fore" not in bone:
    var side: float=-1.0 if "left" in bone or bone.ends_with(".l") or "_l" in bone else 1.0
    skeleton.set_bone_pose_rotation(i,bone_poses[index][i]*Quaternion(Vector3.FORWARD,side*envelope*(0.9+0.12*sin(t*TAU*3))))
   elif "forearm" in bone or "hand" in bone:
    skeleton.set_bone_pose_rotation(i,bone_poses[index][i]*Quaternion(Vector3.RIGHT,envelope*(0.25+0.22*sin(t*TAU*4))))

func finish():
 if finished: return
 finished=true
 if is_instance_valid(copy): copy.visible=false
 if is_instance_valid(original):
  original.remove_meta("party_pose_hidden")
  original.remove_meta("party_victory_active")
  original.visible=original_visible
 queue_free()

func _exit_tree():
 if finished: return
 if is_instance_valid(copy): copy.visible=false
 if is_instance_valid(original):
  original.remove_meta("party_pose_hidden")
  original.remove_meta("party_victory_active")
  original.visible=original_visible
