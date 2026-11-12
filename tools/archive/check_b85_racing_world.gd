extends "res://../tools/check_b85_trail_bridges.gd"
# ARCHIVED b93: probes the city's own colliders along the route, but since b91 the Cup runs on its own lifted physical road (race_track.gd: terrain-clearing grade envelope, hills up to 7.5 m, rooftop runs) that this fixture never builds, so every lifted sample reports "no floor" (falls: 57/57 bad samples are floorless, 0 obstacle hits); see check_b90_cup_geometry, check_b91_cup_geometry, check_b93_cup_lines, check_b87_racing_city
class RacingParty extends Node3D:
 var main: Node
 var state: Dictionary={"kind":"greenville_race","round":1,"roster":{},"course":"unity","config":{"items":true}}
 func _authority() -> bool:return true
 func _riders() -> Dictionary:return {}
 func _ground(xz: Vector2) -> Vector3:return Vector3(xz.x,main.get_node("World").ground_y(xz,state.course=="unity")+1.2,xz.y)
func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 host=Host.new();host.name="RacingProbe";host.env=Clock.new();host.add_child(host.env);root.add_child(host)
 focus_actor=Node3D.new();host.add_child(focus_actor);focus_actor.position=Vector3(-950,6,-492);focus_actor.add_to_group("collide_focus")
 host.wj=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"));load("res://world/deck_clean.gd").clean(host.wj)
 world=load("res://world/world_builder.gd").new();world.name="World";world.async_boot=true;world.party_boot=true
 world.force_quality="Ultra";world.pump_budget_ms=24.0;world.stream_focus=Vector2(-950,-492);world.world_json=host.wj
 host.add_child(world);await world.build();world.set_process(false);world.set_physics_process(false)
 var party:=RacingParty.new();party.main=host;host.add_child(party)
 var route_helper=load("res://party/racing_routes.gd")
 var courses: Array=route_helper.COURSES;var warm_ms:=180000
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--course="):courses=[arg.trim_prefix("--course=")]
  if arg.begins_with("--warm-ms="):warm_ms=int(arg.trim_prefix("--warm-ms="))
 var all_focus: Array=[]
 for course in courses:
  var raw: Array=route_helper.sampled(course)
  for i in range(0,raw.size(),3):all_focus.append(raw[i])
 var until:=Time.get_ticks_msec()+warm_ms
 while Time.get_ticks_msec()<until:
  world.stream(all_focus,32.0);world._queue=world._queue.filter(func(k):return world._tile_dist(k,all_focus)<55)
  world._pump(32.0);world._stream_glbs(all_focus,-1,-1.0,true);await process_frame
  if all_focus.all(func(p):return world.ring_progress(p,55,false)>.999):break
 report={"courses":{},"complete":false};var bad_count:=0
 for course in courses:
  party.state.course=course;party.state.round+=1;party.state.erase("racing");party.state.roster={}
  for i in 6:party.state.roster[str(i+1)]={}
  var game: RefCounted=load("res://party/greenville_racing.gd").new(party);game._ensure()
  var result: Dictionary={"samples":[],"bad":[],"starts":[],"gates":game.points.size()}
  var raw: Array=route_helper.RAW[course]
  for i in raw.size():
   var a: Vector2=raw[i];var b: Vector2=raw[(i+1)%raw.size()];var count:=maxi(1,ceili(a.distance_to(b)/4.0))
   for j in count:
    var xz: Vector2=a.lerp(b,float(j)/count)
    focus_actor.position=Vector3(xz.x,world.ground_y(xz,course=="unity"),xz.y)
    world.terrain.stream(xz);world.update_colliders([focus_actor.position]);await physics_frame;await physics_frame
    var sample: Dictionary=_probe(game._surface(xz));sample.segment=i
    result.samples.append(sample)
    if not sample.floor or not sample.hits.is_empty():result.bad.append(sample)
  for i in 6:
   var at: Vector3=game.spawn(str(i+1),i);focus_actor.position=at
   world.terrain.stream(Vector2(at.x,at.z));world.update_colliders([at]);await physics_frame;await physics_frame
   result.starts.append(_probe(at-Vector3.UP*.35))
  report.courses[course]=result;bad_count+=result.bad.size()
  for start: Dictionary in result.starts:
   if not start.floor or not start.hits.is_empty():bad_count+=1
  print("RACING85_WORLD ",course," samples=",result.samples.size()," bad=",result.bad.size()," starts=",result.starts)
 report.complete=true;report.quality=world.fx_quality;report.stats=world.stats
 FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
 print("RACING85_WORLD_RESULT bad=",bad_count," output=",output)
 host.free();await process_frame;quit(0 if bad_count==0 else 1)
