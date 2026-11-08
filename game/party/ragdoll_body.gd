extends RigidBody3D
# The engine solves these bodies and their joints. Only the pelvis has a soft
# controller tether; all segment transforms come back from the physics server.
var pose_ref: WeakRef
var segment:=0
var contacts_seen:=0
var floor_contacts:=0
var wall_contacts:=0
var peak_impulse:=0.0

func _integrate_forces(state: PhysicsDirectBodyState3D):
 var pose: Node=pose_ref.get_ref() if pose_ref else null
 if not is_instance_valid(pose) or pose.finished:return
 pose.integrate_body(self,state)
 for i in state.get_contact_count():
  contacts_seen+=1
  var normal:=state.get_contact_local_normal(i)
  if normal.y>.55:floor_contacts+=1
  else:wall_contacts+=1
  peak_impulse=maxf(peak_impulse,state.get_contact_impulse(i).length())
