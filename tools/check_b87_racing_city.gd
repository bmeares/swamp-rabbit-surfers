extends "res://../tools/check_b85_trail_bridges.gd"
const TRACK=preload("res://party/race_track.gd")
const LEASE=preload("res://party/race_track_lease.gd")
class RacingParty extends Node3D:
 var main: Node
 func _ground(xz: Vector2) -> Vector3:return Vector3(xz.x,main.get_node("World").ground_y(xz,true)+1.2,xz.y)
func _station(track: Node,distance: float) -> Vector3:
 var d:=fposmod(distance,float(track.data.length));var index:=0
 for i in track.center.size():
  if float(track.data.cumulative[i])<=d:index=i
 var a: Vector3=track.center[index];var b: Vector3=track.center[(index+1)%track.center.size()]
 return a.lerp(b,(d-float(track.data.cumulative[index]))/a.distance_to(b))
func run():
 var course:="unity"
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
  if arg.begins_with("--course="):course=arg.trim_prefix("--course=")
 host=Host.new();host.name="Race87City";host.env=Clock.new();host.add_child(host.env);root.add_child(host)
 focus_actor=Node3D.new();host.add_child(focus_actor);focus_actor.position=Vector3(-950,6,-492);focus_actor.add_to_group("collide_focus")
 host.wj=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"));load("res://world/deck_clean.gd").clean(host.wj)
 var start: Vector2=load("res://party/racing_routes.gd").start_xz(course)
 world=load("res://world/world_builder.gd").new();world.name="World";world.async_boot=true;world.party_boot=true;world.force_quality="Ultra";world.pump_budget_ms=24.0;world.stream_focus=start;world.world_json=host.wj
 host.add_child(world);var began:=Time.get_ticks_msec();await world.build();print("RACE87_CITY_WORLD ms=",Time.get_ticks_msec()-began);world.set_process(false);world.set_physics_process(false)
 var party:=RacingParty.new();party.main=host;host.add_child(party)
 var data: Dictionary=TRACK.profile(party,course);var track:=TRACK.new();host.add_child(track);track.setup(data)
 var lease:=LEASE.new();host.add_child(lease);began=Time.get_ticks_msec();lease.setup(track,world)
 print("RACE87_CITY_LEASE_INITIAL ms=",Time.get_ticks_msec()-began," queue=",lease.pending.size()," stats=",lease.stats)
 began=Time.get_ticks_msec()
 while lease.busy():lease.flush(2500);await process_frame
 print("RACE87_CITY_LEASE_COMPLETE ms=",Time.get_ticks_msec()-began," stats=",lease.stats)
 var bad: Array=[];var samples:=0;var space:=host.get_world_3d().direct_space_state
 await physics_frame;await physics_frame
 var shape:=CapsuleShape3D.new();shape.radius=.38;shape.height=1.8
 for i in track.center.size():
  var at: Vector3=track.center[i];var direction: Vector3=track.center[(i+1)%track.center.size()]-track.center[posmod(i-1,track.center.size())];direction.y=0;direction=direction.normalized();var side:=direction.cross(Vector3.UP)
  for wanted: float in [-5.1,0.0,5.1]:
   # b93: probe the drivable street (pinches narrow it; rooftop runs are solid set pieces).
   var offset:=signf(wanted)*minf(absf(wanted),track.half[i]-.9)
   var station: float=float(track.data.cumulative[i]);var near_roof:=false
   for ds: float in [-3.0,0.0,3.0]:near_roof=near_roof or track.roof_height(station+ds,-offset)>0.0 or track.roof_height(station+ds,-offset*.5)>0.0
   # Optional rollers are deliberate raised lanes (check_b88_racing_skills owns them).
   if near_roof or track.lane_lift(station,-offset)>0.0 or track.lane_lift(station,-offset*.6)>0.0:continue
   var p:=at+side*offset;p.y=track.surface_y(Vector2(p.x,p.z));samples+=1
   var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.5,p-Vector3.UP*.5,16384);ray.hit_back_faces=true;var hit:=space.intersect_ray(ray)
   var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=16384;query.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.94)
   var contacts:=space.intersect_shape(query,8)
   if hit.is_empty():
    # A zero-width ray can slip through a shared triangle seam; nudge it 3 cm.
    var nudged:=PhysicsRayQueryParameters3D.create(p+Vector3(.03,.5,.03),p+Vector3(.03,-.5,.03),16384);nudged.hit_back_faces=true;hit=space.intersect_ray(nudged)
   if hit.is_empty() or not contacts.is_empty():bad.append({"i":i,"offset":offset,"at":p,"hit":not hit.is_empty(),"contacts":contacts.map(func(h):return str(h.collider.get_path()))})
 var starts: Array=[];var gates:=ceili(float(data.length)/22.0)
 var forward: Vector3=_station(track,float(data.length)/gates)-_station(track,-float(data.length)/gates);forward.y=0;forward=forward.normalized();var side:=forward.cross(Vector3.UP)
 for seat in 6:
  var at: Vector3=track.center[0]-forward*(5.0+floorf(seat/2.0)*2.7)+side*((seat%2-.5)*1.9)
  at.y=track.surface_y(Vector2(at.x,at.z))
  var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.8,at-Vector3.UP*.5,16384);ray.hit_back_faces=true;var hit:=space.intersect_ray(ray)
  var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=16384;query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*1.25)
  var contacts:=space.intersect_shape(query,8);var okay:=at.is_finite() and not hit.is_empty() and contacts.is_empty()
  starts.append({"seat":seat+1,"at":at,"clear":okay})
  if not okay:bad.append({"seat":seat+1,"at":at,"start":true})
 while lease.busy():lease.flush(2500);await process_frame
 print("RACE87_CITY_SURVEY course=",course," stations=",track.center.size()," samples=",samples," bad=",bad.size()," starts=",starts)
 for entry: Dictionary in bad.slice(0,8):print("RACE87_CITY_BAD ",entry)
 var lease_stats: Dictionary=lease.stats.duplicate();lease.restore()
 var result: Dictionary={"complete":true,"course":course,"length":data.length,"stations":track.center.size(),"samples":samples,"starts":starts,"bad":bad,"lease":lease_stats,"world":world.stats}
 FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
 host.free();await process_frame;quit(int(not bad.is_empty()))
