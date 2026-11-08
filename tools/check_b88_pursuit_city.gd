extends SceneTree
# Actual authored city and streamed prop collision, not a flat-floor stand-in.
func _initialize():call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("High")
 var host: Node3D=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await process_frame;host.begin_party()
 if not await host.launch_party("manhunt","downtown",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}):quit(1);return
 var party: Node=host.competitive_party();party.set_physics_process(false);host.set_physics_process(false)
 var world: Node=host.get_node("World");world.set_process(false);world.set_physics_process(false)
 var excluded: Array[RID]=[]
 for rider: Node3D in party._riders().values():
  rider.set_physics_process(false)
  if rider is CollisionObject3D:excluded.append(rider.get_rid())
 var downtown: RefCounted=load("res://party/downtown_manhunt.gd").new(party)
 var anchors: Array=Array(load("res://party/downtown_pursuit.gd").REFUGES).duplicate()
 var survey: bool="--survey" in OS.get_cmdline_user_args()
 if survey:
  var nearby: Array=[]
  for id in downtown.graph.get_point_ids():
   var point: Vector2=downtown.graph.get_point_position(id)
   if point.distance_to(Vector2(91.1,-339.5))<22 and not downtown.graph.is_point_disabled(id):nearby.append(point)
  nearby.sort_custom(func(a: Vector2,b: Vector2):return a.distance_squared_to(Vector2(91.1,-339.5))<b.distance_squared_to(Vector2(91.1,-339.5)))
  anchors.append_array(nearby.slice(0,18))
 var focus: Array=[]
 for at: Vector2 in anchors:focus.append(downtown.nearest(at))
 var deadline:=Time.get_ticks_msec()+25000
 while Time.get_ticks_msec()<deadline:
  world.stream(focus,24);world._pump(24);world._stream_glbs(focus,-1,-1.0,true);await process_frame
  if focus.all(func(p):return world.ring_progress(p,55,false)>.999):break
 var collider_focus: Array=[]
 for point: Vector2 in focus:collider_focus.append(Vector3(point.x,world.ground_y(point,true),point.y))
 world.update_colliders(collider_focus)
 for i in 4:await physics_frame
 var shape:=CapsuleShape3D.new();shape.radius=.40;shape.height=1.8
 var space:=host.get_world_3d().direct_space_state;var failures:=0;var samples: Array=[]
 for anchor: Vector2 in anchors:
  var xz: Vector2=downtown.nearest(anchor);var foot: Vector3=host.ground(xz)+Vector3.UP*.06
  var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=1;query.exclude=excluded;query.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*.92)
  var contacts:=space.intersect_shape(query,12)
  shape.radius=2.5;shape.height=5.0;query.transform.origin=foot+Vector3.UP*2.6
  var zone_contacts:=space.intersect_shape(query,12)
  shape.radius=.40;shape.height=1.8
  var ray:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.3,foot-Vector3.UP*.5,1,excluded);ray.hit_back_faces=true
  var hit:=space.intersect_ray(ray);var valid: bool=contacts.is_empty() and not hit.is_empty() and hit.normal.y>.8
  var row: Dictionary={"requested":anchor,"actual":xz,"clear":valid,"floor":hit.get("position",Vector3.INF),"hits":contacts.map(func(h):return str(h.collider.get_path())),"zone_hits":zone_contacts.map(func(h):return str(h.collider.get_path()))}
  samples.append(row);print("PURSUIT88_CITY ","PASS " if valid else "FAIL ",row)
  failures+=int(not valid)
 FileAccess.open("user://pursuit-city.json",FileAccess.WRITE).store_string(JSON.stringify({"samples":samples,"failures":failures},"  "))
 party.stop_round();host.queue_free();downtown=null;await process_frame;await process_frame
 print("PURSUIT88_CITY_RESULT samples=",samples.size()," failures=",failures);quit(0 if survey else int(failures>0))
