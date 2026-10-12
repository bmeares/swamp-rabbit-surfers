extends Node3D
# Visual-only floppy limbs and a soft tumble; the rider collision body stays upright.
var original: Node3D
var copy: Node3D
var original_visible:=true
var elapsed:=0.0
var duration:=.85
var direction:=1.0
var skeletons: Array=[]
func begin(source: Node3D, push: Vector2, seconds: float):
 original=source
 original_visible=source.visible
 copy=source.duplicate(0)
 copy.visible=original_visible
 add_child(copy)
 for animator in copy.find_children("*","AnimationPlayer",true,false):
  animator.stop()
  animator.process_mode=Node.PROCESS_MODE_DISABLED
 skeletons=copy.find_children("*","Skeleton3D",true,false)
 original.visible=false
 restart(push,seconds)
func restart(push: Vector2, seconds: float):
 elapsed=0.0
 duration=clampf(seconds,.35,1.5)
 direction=-1.0 if push.x<0 else 1.0
func _process(dt: float):
 if not is_instance_valid(original) or not is_instance_valid(copy): finish(); return
 original.visible=false
 elapsed+=dt
 if elapsed>=duration: finish(); return
 var t:=elapsed/duration
 var envelope:=sin(t*PI)
 rotation.z=direction*envelope*1.18
 rotation.x=envelope*.42
 position.y=.18*envelope
 for skeleton: Skeleton3D in skeletons:
  for i in skeleton.get_bone_count():
   var bone: String=skeleton.get_bone_name(i).to_lower()
   if "arm" in bone or "hand" in bone:
    skeleton.set_bone_pose_rotation(i,Quaternion(Vector3.FORWARD,sin(t*TAU*2+i)*envelope*.85))
   elif "leg" in bone or "thigh" in bone or "shin" in bone:
    skeleton.set_bone_pose_rotation(i,Quaternion(Vector3.RIGHT,sin(t*TAU*2+i)*envelope*.65))
func finish():
 if is_instance_valid(original): original.visible=original_visible
 if is_instance_valid(copy): copy.queue_free()
 queue_free()
func _exit_tree():
 if is_instance_valid(original): original.visible=original_visible
