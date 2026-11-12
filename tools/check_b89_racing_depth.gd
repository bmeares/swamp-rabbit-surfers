extends "res://../tools/check_b87_racing_progress.gd"
# Native collision/progress evidence on the three authored circuits. It proves
# readable geometry and rules, not human shortcut discovery or enjoyment.
class Venue extends Node3D:
 var track: Node3D
 func sync_visuals():pass
func check(value: bool,label: String):
 checks+=1;print("RACE89_DEPTH ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func scene():
 reset()
 for id: String in owner.actors:
  if id not in ["1","2"]:owner.actors[id].position=Vector3(500,0,500)
 owner.actors["1"].position=game.at_distance(0);owner.actors["1"].rotation.y=PI
 owner.actors["2"].position=game.at_distance(10)
func fire():
 owner.state.roster["1"].item="confetti";owner.state.roster["1"].ready=0;game.action("1","use")
func animate(seconds: float):
 for i in ceili(seconds/.025):
  owner._clock+=.025;owner.state.elapsed+=.025;game._shot_tick(.025,owner.actors)
func course_case(course: String):
 reset();owner.state.course=course;owner.state.erase("racing")
 game=RACE.new(owner);game._ensure()
 var venue:=Venue.new();owner.main.add_child(venue);venue.track=load("res://party/race_track.gd").new();venue.add_child(venue.track)
 check(venue.track.setup(owner.state.racing.track),course+" published profile builds its actual road collision")
 game._venue=venue
 await physics_frame;await physics_frame
 # b93 replaced the b89 ground-level inside cuts with rooftop runs (racing_routes.DESIGN "roofs"; skill_cuts() now
 # names one landmark line per run). Their deck heights, gaps, gate roofs and street-beside progress are asserted by
 # check_b93_cup_lines; this check keeps the continuous-progress guarantee along each landmark line.
 var roofs: Array=load("res://party/racing_routes.gd").design(course).get("roofs",[])
 check(game.skill_cuts.size()==roofs.size() and roofs.size()>=3,course+" names every authored rooftop run as a landmark line")
 for cut: Dictionary in game.skill_cuts:
  var old_cut: Vector3=game.cut_position(cut,0)
  var row: Dictionary=owner.state.roster["1"];game._sync_progress(row,float(cut.start));row.race.corner_credit=1.0;row.race.motion_credit=8.0
  owner.actors["1"].position=old_cut;row.last=[old_cut.x,old_cut.y,old_cut.z]
  for index in range(1,111):
   var inside: Vector3=game.cut_position(cut,float(cut.span)*index/110.0)
   step("1",inside,.03)
  print("RACE89_CUT ",course," ",cut.name," span_m=",cut.span," progress=",row.race.progress)
  check(row.race.tracked and absf(float(row.race.cursor)-float(cut.start)-float(cut.span))<.3 and row.race.recoveries==0,str(cut.name)+" advances legitimate continuous progress without waypoint resets")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 for course in ["unity","downtown","falls"]:await course_case(course)
 scene();fire();animate(.20)
 check(owner.state.roster["2"].slow==0 and not game.incoming("2").is_empty() and owner.state.racing.shots.size()==1,"a visible windup warns the target before a close Popper can slow them")
 check(game.incoming("1").is_empty(),"the sender never receives its own incoming warning")
 owner.state.roster["2"].item="bubble";game.action("2","use");animate(1.0)
 check(owner.state.roster["2"].slow==0 and owner.state.roster["2"].race.get("blocks",0)==1 and owner.state.racing.shots.is_empty(),"a Bubble activated after the warning intercepts the real traveling shot")
 scene();fire();animate(.20);owner.actors["2"].position.y=2.2;animate(1.3)
 check(owner.state.roster["2"].slow==0 and owner.state.roster["1"].race.get("poppers_hit",0)==0,"hopping above the warned ground shot avoids its actual swept contact")
 scene();var row: Dictionary=owner.state.roster["2"];game._sync_progress(row,10.0);row.race.safe_at=game.at_distance(10.0);row.race.safe_forward=game.forward_at(10.0)
 # b93 review: only the host's automatic rescue protects the rider while it lands;
 # a manual Reset no longer does (it was a way to dodge a Popper; check_b93_cup_rules).
 game._recover("2");row.shield=0;fire();animate(1.0)
 check(row.slow==0 and float(row.race.recovery_until)>owner.state.elapsed,"automatic return grace survives a consumed Bubble and prevents an immediate unavoidable re-tag")
 owner.main.free();await process_frame
 print("RACE89_DEPTH_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
