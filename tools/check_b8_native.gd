# Focused native regressions for b7; run with an isolated XDG_DATA_HOME.
extends SceneTree
var failures := []
func check(ok: bool, message: String):
 if not ok: failures.append(message); push_error(message)
func _initialize(): call_deferred("run")
func run():
 var env_script = load("res://world/env.gd")
 env_script.save_quality("Ultra")
 check(env_script.load_quality()=="Ultra", "Saved Ultra must survive settings reload")
 env_script.save_quality("Low")
 var w: Node3D = load("res://world/world_builder.gd").new()
 w.force_quality="Low"
 root.add_child(w)
 await process_frame
 var target := Vector2(-317.125,921.186)
 var best := INF
 var house := ""
 var gazebos := 0
 for id in w.kits:
  for xf: Transform3D in w.kits[id]:
   var pos := Vector2(xf.origin.x,xf.origin.z)
   if id == "rectangular_gazebo" and pos.distance_to(target)<24: gazebos+=1
   if not str(id).begins_with("house_"): continue
   if pos.distance_to(target)<best: best=pos.distance_to(target);house=id
 check(best<6 and "craftsman_bungalow" in house,"4 McHan must use a two-story Craftsman: %s %.2f" % [house,best])
 check(JSON.parse_string(FileAccess.get_file_as_string("res://data/community.json")).plots.size()==6,"McHan must have six interactive garden beds")
 for id in w.house_catalog:
  if str(id).begins_with("house_craftsman_bungalow_"):
   check(float(w.house_catalog[id].visual_bounds_godot_m[1][1])>8.0,"McHan model must retain two full floors: %s" % id)
 for tent in w.market_tents:
  for body in tent.find_children("*","StaticBody3D",true,false):check(body.collision_layer==0,"Hidden market tent must not block Main Street")
 check(gazebos==1,"Exactly one open gazebo next to 4 McHan, got %d" % gazebos)
 var tower: Node3D = load("res://assets/v3/heroes/falls_tower.glb").instantiate()
 root.add_child(tower)
 w._dt_meshes(tower,"dt_p0051_m0087",0,800)
 for mesh in tower.find_children("*","MeshInstance3D",true,false):
  for surface in mesh.mesh.get_surface_count():
   check(mesh.get_active_material(surface).vertex_color_use_as_albedo,"Falls Tower authored materials must retain facade colors")
 tower.queue_free()
 var capsule := CapsuleShape3D.new()
 capsule.radius=.32; capsule.height=1.7
 var bridge_samples := 0
 for id in ["unity_park_bridge","unity_park_bridge_west"]:
  var node: Node3D = w.landmarks.get(id)
  check(node != null,"Unity bridge missing: %s" % id)
  if node==null:continue
  w.stream([Vector2(node.position.x,node.position.z)],-1)
  for frame in 3: await physics_frame
  var guard: Node = node.get_node_or_null("bridge_edge_guardrails")
  check(guard!=null,"Unity bridge edge guards missing: %s" % id)
  var lm: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")).filter(func(e):return e.id==id)[0]
  for i in range(-int(lm.span_m*.5)+3,int(lm.span_m*.5)-3,2):
   var point: Vector3 = node.transform*Vector3(i,0,0)
   var p := Vector2(point.x,point.z)
   var y: float = w._span_deck_top(p)
   var query := PhysicsShapeQueryParameters3D.new()
   query.shape=capsule;query.collision_mask=1
   query.transform=Transform3D(Basis(),Vector3(p.x,y+.95,p.y))
   var hits: Array = root.world_3d.direct_space_state.intersect_shape(query,8)
   check(hits.is_empty(),"Unity bridge center blocked: %s at %s" % [id,p])
   bridge_samples+=1
 var district: FallsDistrict
 for child in w.get_children():
  if child is FallsDistrict:district=child
 check(district!=null,"Falls district missing")
 if district:
  check(district.find_child("Eugenia_Duke_bridge_floor",false,false)!=null,"Eugenia Duke timber deck missing")
  check(district.find_child("One_City_Plaza_night_lights",false,false)!=null,"Downtown overhead lights missing")
  var stair_count := 0
  for stair in district.plan.tiers.stairs:
   for flight in stair.flights:
    var n: int = flight.n
    if n==0:continue
    for i in n:
     var t := (float(i)+.5)/n
     var a := Vector2(flight.a[0],flight.a[1]);var b := Vector2(flight.b[0],flight.b[1])
     var p: Vector2 = district._lw(a.lerp(b,t).x,a.lerp(b,t).y)
     var y: float = district.falls.origin.y+lerpf(flight.y0,flight.y1,float(i+1)/n)
     var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,y+.05,p.y),Vector3(p.x,y-.6,p.y),1)
     var hit := root.world_3d.direct_space_state.intersect_ray(ray)
     check(not hit.is_empty() and absf(hit.position.y-y)<.025,"Missing/grass-clipped Falls stair tread at %s" % p)
     stair_count+=1
  print("B7_STAIRS sampled_treads=",stair_count)
 var life: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
 check(life.homes.any(func(v):return v.id=="mchan_4"),"4 McHan interior entry required")
 check(life.venues.any(func(v):return v.id=="falls_cottage" and v.kind=="cafe"),"Falls Cottage must offer existing coffee ordering")
 print("B8_NATIVE ","PASS" if failures.is_empty() else "FAIL"," bridge_samples=",bridge_samples," failures=",failures)
 quit(int(not failures.is_empty()))
