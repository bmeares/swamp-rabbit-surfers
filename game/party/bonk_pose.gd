extends Node3D
# Visual-only soft tumble. Freeze the animated pose; never reset a rig to identity.
var original: Node3D
var copy: Node3D
var original_visible:=true
var elapsed:=0.0
var duration:=1.9
var direction:=1.0
var skeletons: Array=[]
var bone_poses: Array=[]
var base_transform:=Transform3D.IDENTITY
var finished:=false
func begin(source: Node3D, push: Vector2, seconds: float):
 original=source
 original_visible=source.visible
 base_transform=source.transform
 copy=source.duplicate(0)
 copy.visible=original_visible
 add_child(copy)
 copy.transform=Transform3D.IDENTITY
 position=base_transform.origin
 copy.basis=base_transform.basis
 # Disabling processing keeps the captured clip's bone pose, unlike stop() which resets it.
 for animator in copy.find_children("*","AnimationPlayer",true,false):
  animator.process_mode=Node.PROCESS_MODE_DISABLED
 # A frozen copy does not retain live contact/hop modifiers from the real rig.
 for modifier in copy.find_children("*","SkeletonModifier3D",true,false):
  modifier.active=false
  if modifier.get_parent():modifier.get_parent().remove_child(modifier)
  modifier.queue_free()
 skeletons=copy.find_children("*","Skeleton3D",true,false)
 for skeleton: Skeleton3D in skeletons:
  var poses: Array=[]
  for i in skeleton.get_bone_count(): poses.append(skeleton.get_bone_pose_rotation(i))
  bone_poses.append(poses)
 original.set_meta("party_pose_hidden",true)
 original.visible=false
 restart(push,seconds)
func restart(push: Vector2, seconds: float):
 elapsed=0.0
 duration=clampf(seconds,.35,2.2)
 direction=-1.0 if push.x<0 else 1.0
func _process(dt: float):
 if finished: return
 if not is_instance_valid(original) or not is_instance_valid(copy): finish(); return
 original.visible=false
 elapsed+=dt
 if elapsed>=duration: finish(); return
 var t:=elapsed/duration
 var envelope:=smoothstep(0.0,.18,t)*(1.0-smoothstep(.58,1.0,t))
 # Tumble around the feet, with only a small ground clearance; no floating waist pivot.
 rotation.z=direction*envelope*1.20
 rotation.x=envelope*.28
 position=base_transform.origin+Vector3.UP*(.07*envelope)
 copy.basis=base_transform.basis
 for index in skeletons.size():
  var skeleton: Skeleton3D=skeletons[index]
  for i in skeleton.get_bone_count():
   var bone: String=skeleton.get_bone_name(i).to_lower()
   var floppy:=Quaternion.IDENTITY
   if "arm" in bone or "hand" in bone:
    floppy=Quaternion(Vector3.FORWARD,sin(t*TAU*2+i)*envelope*.65)
   elif "leg" in bone or "thigh" in bone or "shin" in bone:
    floppy=Quaternion(Vector3.RIGHT,sin(t*TAU*2+i)*envelope*.48)
   skeleton.set_bone_pose_rotation(i,bone_poses[index][i]*floppy)
func finish():
 if finished: return
 finished=true
 # queue_free defers deletion; hide the clone now so recovery never shows two riders.
 if is_instance_valid(copy): copy.visible=false
 if is_instance_valid(original):
  original.remove_meta("party_pose_hidden")
  original.visible=original_visible
 # Remove immediately so a new bonk/victory can own the next pose in this frame.
 if get_parent(): get_parent().remove_child(self)
 queue_free()
func _exit_tree():
 if finished: return
 if is_instance_valid(original):
  original.remove_meta("party_pose_hidden")
  original.visible=original_visible
