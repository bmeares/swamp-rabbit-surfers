extends "res://../tools/check_b59_party_world.gd"
# ARCHIVED b93: extends check_b59_party_world; ring race and jetpack race are unreachable; see check_b87_racing_progress
func run():
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); host._offline()
 if host.menus.title_ui: host.menus.hide_title()
 host.set_physics_process(false)
 var party: Node=host.competitive_party(); party.set_physics_process(false)
 var world: Node=host.get_node("World")
 for kind in ["race","jetpack_race"]:
  for course in ["falls","downtown","unity"]:
   check(party.start_round(kind,course,{"items":false}),kind+" "+course+" starts")
   for rider in party._riders().values(): rider.set_physics_process(false)
   var excluded:=exclusions(party)
   var models: Array=[]
   for child in party._world.get_children():
    if child is MeshInstance3D and child.mesh is TorusMesh: models.append(child)
   for index in models.size():
    var model: MeshInstance3D=models[index]
    var at: Vector3=model.global_position
    host.me().position=at+Vector3(0,0,6)
    await prepare_at(party,world,Vector2(at.x,at.z))
    for i in 10:
     world.update_colliders([at]); await physics_frame
    var hits: Dictionary={}; var leafy:=false
    for ratio in [0.0,.25,.50,.75,1.0]:
     for angle in 24:
      var sample: Vector3=model.global_transform*Vector3(cos(angle*TAU/24)*model.mesh.outer_radius*ratio,0,sin(angle*TAU/24)*model.mesh.outer_radius*ratio)
      for hit in clear_at(sample,excluded,1.0 if kind=="jetpack_race" else .35): hits[str(hit.collider.get_path())]=true
      if CANOPY.is_in_canopy(sample,world): leafy=true
    print("B61_RING ",JSON.stringify({"kind":kind,"course":course,"ring":index+1,"center":str(at),"hits":hits.keys(),"canopy":leafy}))
    check(hits.is_empty() and not leafy,"ring opening/rim clear "+kind+" "+course+" "+str(index+1))
    if kind=="race":
     var feet: Vector3=party._race_ground(Vector2(at.x,at.z))-Vector3.UP*1.2
     var ray:=PhysicsRayQueryParameters3D.create(feet+Vector3.UP*.7,feet-Vector3.UP*1.5,1,excluded)
     var support: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(ray)
     var supported: bool=not support.is_empty() and absf(support.position.y-feet.y)<.7 and support.normal.y>.55
     print("B61_RING_SUPPORT ",JSON.stringify({"course":course,"ring":index+1,"supported":supported,"feet":str(feet),"support":str(support.get("position",Vector3.ZERO)),"collider":str(support.get("collider",null))}))
     check(supported,"ground ring reachable on solid support "+course+" "+str(index+1))
   party.stop_round()
 host.queue_free(); await process_frame
 print("B61_RINGS DONE failures=",failures); quit(1 if failures else 0)
