extends SceneTree
# ARCHIVED b93: same; see check_b87_racing_city, check_b91_cup_geometry
# Real prepared Greenville geometry: every path sample must have ground support
# and room for the actual rider capsule, including six-player starting rows.
class ProbeParty extends Node3D:
 var main: Node
 var state: Dictionary={}
 var _world: Node3D
 const COLORS:=[Color("e8c547"),Color("5fc9b8")]
 func _ground(xz: Vector2) -> Vector3: return main.ground(xz)+Vector3.UP*1.2
 func _authority() -> bool: return true
var host: Node
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("TRAIL81_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func _clear(at: Vector3,excluded: Array[RID]) -> Dictionary:
 var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.0,at-Vector3.UP*2.5,1,excluded)
 var floor_hit: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(ray)
 var foot:=at
 if not floor_hit.is_empty(): foot.y=floor_hit.position.y+.03
 var query:=PhysicsShapeQueryParameters3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.38;capsule.height=1.75;query.shape=capsule;query.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*.9);query.exclude=excluded;query.collision_mask=1
 var hits: Array=host.get_world_3d().direct_space_state.intersect_shape(query,6)
 return {"clear":hits.is_empty(),"floor":not floor_hit.is_empty(),"hits":hits.map(func(hit): return str(hit.collider.get_path()))}

func run():
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await process_frame;host._offline();await process_frame
 if host.menus.title_ui: host.menus.hide_title()
 host.set_physics_process(false);host.me().set_physics_process(false)
 var world: Node=host.get_node("World")
 var adapter:=ProbeParty.new();adapter.main=host;host.add_child(adapter)
 var excluded: Array[RID]=[host.me().get_rid()]
 for kind in ["trail_sprint"]:
  adapter.state={"kind":kind,"round":1 if kind=="trail_sprint" else 2,"roster":{},"course":"unity"}
  for i in 6: adapter.state.roster[str(i+1)]={"team":i%2}
  var game=load("res://party/greenville_events.gd").new(adapter);game._ensure()
  var focus: Array=[]
  for i in range(0,game.points.size(),5): focus.append(Vector2(game.points[i].x,game.points[i].z))
  var started:=Time.get_ticks_msec()
  while Time.get_ticks_msec()-started<12000:
   world.stream(focus,8.0);world.terrain.stream(Vector2(game.points[0].x,game.points[0].z));await physics_frame
   if Time.get_ticks_msec()-started>1500 and world.ring_progress(focus[0],180,false)>.999: break
  var tests: Array=game.points.duplicate()
  for i in 6: tests.append(game.spawn(str(i+1),i))
  var clear_count:=0;var support_count:=0;var bad: Array=[]
  for at: Vector3 in tests:
   host.me().position=at+Vector3.UP*.2
   var xz:=Vector2(at.x,at.z)
   world.terrain.stream(xz);world.stream([xz],8.0);world.update_colliders([at]);await physics_frame;await physics_frame
   var result:=_clear(at,excluded)
   if result.clear: clear_count+=1
   if result.floor: support_count+=1
   if not result.clear or not result.floor:
    bad.append({"at":at,"floor":result.floor,"hits":result.hits})
  print("TRAIL81_WORLD_ROUTE kind=",kind," points=",tests.size()," clear=",clear_count," supported=",support_count," length=",game.distances.back()," bad=",bad)
  check(clear_count==tests.size(),kind+" complete city route and six launch capsules clear scenery")
  check(support_count==tests.size(),kind+" every path sample has actual world collision support")
 adapter.free();host.queue_free();await process_frame
 print("TRAIL81_WORLD_RESULT failures=",failures)
 quit(failures)
