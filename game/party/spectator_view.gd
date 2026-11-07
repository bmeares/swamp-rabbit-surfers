extends RefCounted
# Waiting friends watch a participant without taking part in their physics.
static func apply(rider: Node3D) -> bool:
 if not rider.get_meta("party_waiting",false): return false
 var party: Node=rider.get_node_or_null("/root/Main/Party")
 if not party or not party.engaged() or not is_instance_valid(rider.cam): return false
 for id in party.state.get("roster",{}):
  var target: Node3D=party._riders().get(id)
  if not is_instance_valid(target) or not target.global_position.is_finite(): continue
  var focus: Vector3=target.global_position+Vector3.UP*1.3
  var desired:=focus+Vector3(5,6,9)
  var exclude: Array[RID]=[rider.get_rid()]
  for actor in party._riders().values(): exclude.append(actor.get_rid())
  var query:=PhysicsRayQueryParameters3D.create(focus,desired,1,exclude)
  var hit:=rider.get_world_3d().direct_space_state.intersect_ray(query)
  if not hit.is_empty(): desired=hit.position+(focus-hit.position).normalized()*.35
  rider.cam_xf=Transform3D(Basis.looking_at(focus-desired,Vector3.UP),desired);rider.cam.global_transform=rider.cam_xf;rider.cam.fov=65;rider._cam_fresh=true
  return true
 return false
