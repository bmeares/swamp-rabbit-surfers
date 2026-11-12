extends "res://../tools/check_b85_trail_bridges.gd"
const TRACK=preload("res://party/race_track.gd")
var rider: CharacterBody3D
var motion_results: Array=[]
class RacingParty extends Node3D:
 var main: Node
 func _ground(at: Vector2)->Vector3:return Vector3(at.x,main.get_node("World").ground_y(at,true)+1.2,at.y)
func point(track: Node,distance: float,lane:=0.0) -> Vector3:
 var d:=fposmod(distance,float(track.data.length));var index:=0
 for i in track.center.size():
  if float(track.data.cumulative[i])<=d:index=i
 var a: Vector3=track.center[index];var b: Vector3=track.center[(index+1)%track.center.size()]
 var t: float=(d-float(track.data.cumulative[index]))/a.distance_to(b)
 # b93: a fixed lane keeps to the street: inside pinch points, and on the
 # street side wherever a rooftop run occupies that half of the road.
 lane=signf(lane)*minf(absf(lane),float(track.half_at(d))-1.0)
 if track.roof_height(d,-lane)>0.0 or track.roof_height(d+8.0,-lane)>0.0:lane=-lane
 # Beside a run (either direction), keep >=1.7 m street clearance from its inner
 # edge (ROOF_INNER 0.8) so a bend's corner-cut can't catch the run's end face.
 for candidate: float in [lane,-lane,1.7,-1.7,3.0,-3.0]:
  var clear:=true
  for probe: float in [d-8.0,d,d+8.0]:
   for margin: float in [-1.0,0.0,1.0]:clear=clear and track.roof_height(probe,-(candidate+margin))<=0.0
  if clear:lane=candidate;break
 var direction:=b-a;direction.y=0;direction=direction.normalized();var out:=a.lerp(b,t)+direction.cross(Vector3.UP)*lane
 out.y=track.surface_y(Vector2(out.x,out.z));return out
func drive(track: Node,lane: float,hops: bool,reverse:=false) -> Dictionary:
 var direction_sign:=-1.0 if reverse else 1.0
 var origin: Vector3=point(track,0,lane);rider.position=origin+Vector3.UP*.05;rider.velocity=Vector3.ZERO
 for f in 3:await physics_frame
 var distance:=0.0;var stuck:=0;var max_height:=0.0;var last_hop:=-200.0;var hops_made:=0;var bad:=false;var landing:=false;var max_lateral:=0.0
 var dt:=1.0/60;var speed:=28.0;var frame:=0
 for f in 9000:
  frame=f
  var at:=Vector2(rider.position.x,rider.position.z);var nearest: Dictionary=track.nearest(at)
  var cursor: float=nearest.along
  # Unwrap nearest around the previously accepted physical progress.
  var step:=wrapf((cursor*direction_sign)-distance,-float(track.data.length)*.5,float(track.data.length)*.5)
  if absf(step)<10:distance+=step
  if distance>=float(track.data.length)-1.0:break
  var target:=point(track,(distance+6)*direction_sign,lane);var aim: Vector3=target-rider.position;aim.y=0;aim=aim.normalized()
  var was_floor:=rider.is_on_floor();var vy: float=rider.velocity.y-24*dt
  if hops and distance-last_hop>150 and was_floor:
   vy=sqrt(2*24*1.8);last_hop=distance;hops_made+=1;landing=true
  var previous:=rider.position;rider.velocity=Vector3(aim.x*speed,vy,aim.z*speed);rider._move_with_curb_step(dt,was_floor)
  var ground: float=track.surface_y(Vector2(rider.position.x,rider.position.z))
  if not is_finite(ground) or rider.position.y<ground-.15 or not rider.position.is_finite():bad=true;break
  max_height=maxf(max_height,rider.position.y-ground);max_lateral=maxf(max_lateral,float(nearest.distance))
  stuck=stuck+1 if Vector2(rider.position.x-previous.x,rider.position.z-previous.z).length()<.02 else 0
  if "--debug" in OS.get_cmdline_user_args() and (stuck==1 or stuck==60 or (reverse and hops and f%20==0 and distance>480)):
   var hits: Array=[]
   for c in rider.get_slide_collision_count():hits.append([str(rider.get_slide_collision(c).get_collider().name),rider.get_slide_collision(c).get_position().snapped(Vector3.ONE*.1),rider.get_slide_collision(c).get_normal().snapped(Vector3.ONE*.01)])
   print("MOTION_DBG d=",snappedf(distance,.1)," pos=",rider.position.snapped(Vector3.ONE*.1)," ground=",snappedf(ground,.1)," off=",snappedf(float(nearest.offset),.1)," vy=",snappedf(rider.velocity.y,.1)," floor=",rider.is_on_floor()," stuck=",stuck," hits=",hits)
  if stuck>90:bad=true;break
  if f%15==0:await physics_frame
 var result: Dictionary={"course":track.data.course,"lane":lane,"hops":hops,"reverse":reverse,"finished":distance>=float(track.data.length)-1,"distance":distance,"length":track.data.length,"frames":frame,"stuck":stuck,"bad":bad,"max_height":max_height,"max_lateral":max_lateral,"hops_made":hops_made,"at":rider.position}
 motion_results.append(result);print("RACE87_MOTION ",result);return result
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 host=Host.new();host.name="Race87MotionCity";host.env=Clock.new();host.add_child(host.env);root.add_child(host)
 focus_actor=Node3D.new();host.add_child(focus_actor);focus_actor.position=Vector3(-950,6,-492);focus_actor.add_to_group("collide_focus")
 host.wj=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"));load("res://world/deck_clean.gd").clean(host.wj)
 world=load("res://world/world_builder.gd").new();world.name="World";world.async_boot=true;world.party_boot=true;world.force_quality="Ultra";world.pump_budget_ms=24;world.stream_focus=Vector2(-950,-492);world.world_json=host.wj;host.add_child(world);await world.build();world.set_process(false);world.set_physics_process(false)
 for node in world.find_children("*","Node",true,false):node.set_process(false);node.set_physics_process(false)
 rider=load("res://../tools/b85_bridge_rider.gd").new();rider.mode="bike";rider.coop_index=1;rider.collision_layer=16384;rider.collision_mask=16384;host.add_child(rider)
 var party:=RacingParty.new();party.main=host;host.add_child(party)
 var courses: Array=["unity","downtown","falls"]
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--course="):courses=[arg.trim_prefix("--course=")]
 for course in courses:
  var track:=TRACK.new();host.add_child(track);track.setup(TRACK.profile(party,course));await physics_frame;await physics_frame
  for lane: float in [-4.5,0.0,4.5]:await drive(track,lane,false)
  await drive(track,0.0,true);await drive(track,0.0,true,true)
  track.free();await physics_frame
 var failed: int=motion_results.filter(func(r):return not r.finished or r.bad).size()
 var out:="user://racing-motion.json"
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"complete":true,"failures":failed,"speed_mps":28,"rides":motion_results},"\t"))
 print("RACE87_MOTION_RESULT rides=",motion_results.size()," failures=",failed)
 host.free();await process_frame;quit(int(failed>0))
