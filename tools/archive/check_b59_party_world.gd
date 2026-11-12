extends SceneTree
# ARCHIVED b93: starts the unreachable race and jetpack_race kinds; see check_b87_racing_city, check_b87_racing_flow
const CANOPY = preload("res://camera/canopy.gd")
var host: Node
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("B59_PARTY_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func prepare_at(party: Node,world: Node,at: Vector2):
 for rider in party._riders().values(): rider.set_physics_process(false)
 var deadline:=Time.get_ticks_msec()+25000
 while Time.get_ticks_msec()<deadline:
  world.terrain.stream(at); world.stream([at],2.0); world.update_colliders([host.ground(at)])
  await physics_frame
  if world.ring_progress(at,75,true)>=.999: break
func exclusions(party: Node) -> Array[RID]:
 var out: Array[RID]=[]
 for rider in party._riders().values():
  if rider is CollisionObject3D: out.append(rider.get_rid())
 return out
func clear_at(at: Vector3,exclude: Array[RID],radius:=.65) -> Array:
 var query:=PhysicsShapeQueryParameters3D.new(); var sphere:=SphereShape3D.new(); sphere.radius=radius
 query.shape=sphere; query.transform=Transform3D(Basis(),at); query.collision_mask=1; query.exclude=exclude
 return host.get_world_3d().direct_space_state.intersect_shape(query,8)
func run():
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); host._offline()
 if host.menus.title_ui: host.menus.hide_title()
 host.set_physics_process(false)
 var party: Node=host.competitive_party(); party.set_physics_process(false)
 var world: Node=host.get_node("World")
 for course in ["unity","falls","downtown"]:
  check(party.start_round("jetpack_race",course,{"participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}),course+" airborne race starts")
  var module=party._game_module(); var center: Vector2=module.center()
  await prepare_at(party,world,center)
  var excluded:=exclusions(party)
  for index in party.state.roster.size():
   var id: String=str(party.state.roster.keys()[index]); var at: Vector3=module.spawn(id,index)
   world.update_colliders([at]); await physics_frame
   var collisions:=clear_at(at+Vector3.UP*.9,excluded)
   var rider: Node3D=party._riders()[id]
   var target: Vector3=party.rings[0]
   var forward: Vector3=-rider.global_basis.z
   var delta: Vector3=target-at; delta.y=0
   check(collisions.is_empty() and at.y>=target.y-4-.01 and forward.dot(delta.normalized())>.99,course+" airborne spawn %d clear, elevated and faces first gate"%index)
  var separated:=true; var closest_pair:=INF
  for left in party.rings.size():
   for right in range(left+1,party.rings.size()):
    var distance: float=party.rings[left].distance_to(party.rings[right])
    closest_pair=minf(closest_pair,distance)
    if distance<9.4: separated=false
  check(separated,course+" every torus pair is separated by at least its full diameter (minimum %.2fm)"%closest_pair)
  for index in party.rings.size():
   var at: Vector3=party.rings[index]
   world.update_colliders([at]); await physics_frame
   var direction: Vector3=(party.rings[index+1]-at).normalized() if index+1<party.rings.size() else Vector3.FORWARD
   var frame:=Basis.looking_at(direction,Vector3.UP)
   var physical_clear:=true; var leaf_clear:=true
   for radius in [0.0,1.2,2.4,3.6,4.7]:
    for angle in 16:
     var sample: Vector3=at+frame.x*cos(angle*TAU/16)*radius+frame.y*sin(angle*TAU/16)*radius
     if not clear_at(sample,excluded,1.0).is_empty(): physical_clear=false
     if CANOPY.is_in_canopy(sample,world): leaf_clear=false
   check(physical_clear and leaf_clear,course+" full gate %d plus rider margin clears world and tree crowns (physical=%s canopy=%s)"%[index+1,physical_clear,leaf_clear])
  party.stop_round()
 for course in ["falls","downtown","unity"]:
  check(party.start_round("race",course,{"items":true}),course+" picnic race starts")
  for rider in party._riders().values(): rider.set_physics_process(false)
  party.state.phase="playing"; party._prepare()
  var excluded:=exclusions(party)
  for index in party.stations.size():
   var station: Dictionary=party.stations[index]
   if station.kind!="gift": continue
   var xz:=Vector2(station.at.x,station.at.z)
   var model: Node3D=station.model
   var at: Vector3=model.global_position
   # Terrain3D dynamic collision follows the real rider/proxy, not stream() alone.
   host.me().global_position=at+Vector3.UP*.1
   for settle in 10:
    world.terrain.stream(xz); world.stream([xz],2.0); world.update_colliders([station.at]); await physics_frame
   var hits:=clear_at(at+Vector3.UP*1.0,excluded,.55)
   var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.2,at-Vector3.UP*2,1,excluded)
   var support: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(ray)
   print("B59_PICNIC_EVIDENCE ",JSON.stringify({"course":course,"index":index,"visual_at":str(at),"station_at":str(station.at),"terrain_y":world.terrain.height(at.x,at.z),"focus":str(world.terrain.cam.global_position) if world.terrain.cam else "none","hits":hits.map(func(hit):return str(hit.collider.get_path())),"support":str(support.get("collider",null)),"support_at":str(support.get("position",Vector3.ZERO))}))
   check(hits.is_empty() and not support.is_empty(),course+" picnic %d visual surface reachable and supported"%index)
   var row: Dictionary=party.state.roster["1"]; row.item=""; row.pickup=0
   var collected: bool=party._race_pickup("1",at)
   check(collected and row.item!="",course+" picnic %d collects at visual-ground contact"%index)
  party.stop_round()
 host.queue_free(); await process_frame
 print("B59_PARTY_WORLD DONE failures=",failures); quit(1 if failures else 0)
