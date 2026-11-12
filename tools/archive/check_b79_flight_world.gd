extends SceneTree
# ARCHIVED b93: same; see check_cup_jetpack_motion
const CANOPY=preload("res://camera/canopy.gd")
var host: Node
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("B79_FLIGHT_WORLD ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func clear_at(at: Vector3,excluded: Array[RID],radius:=1.0) -> bool:
 var q:=PhysicsShapeQueryParameters3D.new(); var sphere:=SphereShape3D.new(); sphere.radius=radius
 q.shape=sphere; q.transform=Transform3D(Basis.IDENTITY,at); q.collision_mask=1; q.exclude=excluded
 return host.get_world_3d().direct_space_state.intersect_shape(q,8).is_empty() and not CANOPY.is_in_canopy(at,host.get_node("World"))
func run():
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await process_frame; host._offline(); await process_frame
 if host.menus.title_ui: host.menus.hide_title()
 host.set_physics_process(false)
 var world: Node=host.get_node("World")
 var party: Node=host.competitive_party(); party.set_physics_process(false)
 for course in ["unity","falls","downtown"]:
  check(party.start_round("jetpack_race",course,{"participants":[{"type":"human","id":"1"}]}),course+" starts")
  var module: RefCounted=party._game_module(); var excluded: Array[RID]=[]
  for rider in party._riders().values(): rider.set_physics_process(false); excluded.append(rider.get_rid())
  var points: Array=module.flight_points(); var focus: Array=[]
  for point: Vector3 in points: focus.append(Vector2(point.x,point.z))
  var start:=Time.get_ticks_msec()
  while Time.get_ticks_msec()-start<18000:
   world.terrain.stream(module.center()); world.stream(focus,6.0); world.update_colliders(points); await physics_frame
   if world.ring_progress(module.center(),240,true)>=.999 and Time.get_ticks_msec()-start>1500: break
  var spawn: Vector3=module.spawn("1",0)
  world.update_colliders([spawn]); await physics_frame
  check(clear_at(spawn+Vector3.UP*.9,excluded),course+" airborne launch clear")
  var previous:=spawn
  for index in points.size():
   var at: Vector3=points[index]
   world.update_colliders([at]); await physics_frame
   var direction: Vector3=(at-previous).normalized()
   var frame:=Basis.looking_at(direction,Vector3.UP)
   var rim_clear:=true
   for radius in [0.0,2.0,4.0,5.9]:
    for corner in 20:
     var sample: Vector3=at+frame.x*cos(corner*TAU/20)*radius+frame.y*sin(corner*TAU/20)*radius
     if not clear_at(sample,excluded): rim_clear=false
   check(rim_clear,course+" full hoop %d and rider margin clear world/crowns at %s" % [index+1,at])
   var corridor_clear:=true
   var steps:=maxi(2,ceili(previous.distance_to(at)/4.0))
   for step in range(1,steps):
    var sample: Vector3=previous.lerp(at,float(step)/steps)
    world.update_colliders([sample]); await physics_frame
    if not clear_at(sample,excluded,1.5): corridor_clear=false
   check(corridor_clear,course+" chevron corridor to hoop %d clear" % (index+1))
   previous=at
  party.stop_round(); await process_frame
 host.queue_free(); await process_frame
 print("B79_FLIGHT_WORLD_RESULT failures=",failures)
 quit(failures)
