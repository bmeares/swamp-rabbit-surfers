extends RefCounted
# The payoff follows the physical team bag, including each split-screen view.
static func apply(rider: Node3D,dt: float) -> bool:
 var party: Node=rider.get_node_or_null("/root/Main/Party")
 var follow:=false;var focus:=Vector3.INF;var basis:=Basis.IDENTITY
 if party and party.state.get("kind","")=="baseball" and party.state.get("phase","")=="playing" and party.state.has("longball") and party.state.get("roster",{}).has(party._id(rider)):
  var game: RefCounted=party._game_module();var info: Dictionary=game.phase_info(party._id(rider))
  follow=info.get("target_phase","") in ["flight","landed"] or info.get("phase","") in ["flight","result"]
  if follow: focus=game.camera_target(party._id(rider));basis=game.baseball().field.basis
 if not follow or not focus.is_finite() or not is_instance_valid(rider.cam):
  if rider.has_meta("party_launch_camera"): rider.remove_meta("party_launch_camera");rider._cam_fresh=true
  return false
 preload("res://player/first_person_visual.gd").apply(rider,false)
 var desired:=focus+basis*Vector3(7,6,12)
 var exclude: Array[RID]=[rider.get_rid()]
 for body in party.toybox()._bodies.values():
  if is_instance_valid(body): exclude.append(body.get_rid())
 var query:=PhysicsRayQueryParameters3D.create(focus+Vector3.UP*.6,desired,1,exclude)
 var hit:=rider.get_world_3d().direct_space_state.intersect_ray(query)
 if not hit.is_empty(): desired=hit.position+(focus+Vector3.UP*.6-hit.position).normalized()*.45
 var next:=Transform3D(Basis.looking_at(focus+Vector3.UP*.5-desired,Vector3.UP),desired)
 var fresh:=not rider.has_meta("party_launch_camera")
 rider.set_meta("party_launch_camera",true)
 rider.cam_xf=next if fresh else rider.cam_xf.interpolate_with(next,1-exp(-maxf(0,dt)*8))
 rider.cam.global_transform=rider.cam_xf;rider.cam.fov=62;rider.cam_fov=62;rider._cam_fresh=true
 return true
