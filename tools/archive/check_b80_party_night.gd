extends SceneTree
# ARCHIVED b93: starts crown_chase, bumper, hot_potato; see check_b93_party_night
# Run with tools/run_check.sh --fps: all eight rounds use actual fixed physics
# frames, real host bots, real RigidBodies and the normal countdown/results loop.
var failures:=0
var main: Node
var party: Node
var metrics: Dictionary={}
var order: Array=[]
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("PARTY_NIGHT ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd")
 var fx=load("res://../tools/party_bots_fixture.gd")
 main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
 var floor:=StaticBody3D.new(); var collision:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(1600,.4,1200); collision.shape=box; floor.add_child(collision); floor.position=Vector3(-400,-.2,-300); main.add_child(floor)
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human); human._build_visual()
 party=load("res://party/competition.gd").new(); party.name="Party"; party.main=main; main.party=party; main.add_child(party)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5: crew.append({"type":"bot","difficulty":"normal" if i<4 else "hard","vehicle":"bike"})
 var playlist: Array=party.PLAYLIST.park_mix()
 check(party.start_round("crown_chase","unity",{"participants":crew,"format":"party","practice":false,"playlist":playlist,"duration":45,"course_vote":false}),"default eight-round Party Night starts with full real CPU roster")
 var frames_seen:=0; var stage:=-1; var nonfinite:=false; var previous: Dictionary={}
 while not party.state.get("cup_complete",false) and frames_seen<60*600:
  await physics_frame; frames_seen+=1
  var now:=int(party.state.get("stage_number",0))
  if now!=stage:
   stage=now; order.append(str(party.state.kind)); previous.clear()
   metrics[str(stage)]={"kind":party.state.kind,"frames":0,"distance":0.0,"points":0,"swings":0,"hits":0,"picks":0,"cycle":0,"props":0,"events":0}
   print("PARTY_NIGHT_STAGE ",stage," ",party.state.kind)
  var stats: Dictionary=metrics[str(stage)]
  stats.frames+=1
  if party.state.phase=="playing":
   human._physics_process_body(1.0/60)
   var points:=0; var swings:=0; var hits:=0; var picks:=0
   for id in party.state.roster:
    var row: Dictionary=party.state.roster[id]; var actor: Node3D=party._riders().get(id)
    if not is_instance_valid(actor): continue
    if not actor.global_position.is_finite(): nonfinite=true
    if previous.has(id) and actor.global_position.distance_to(previous[id])<8: stats.distance+=actor.global_position.distance_to(previous[id])
    previous[id]=actor.global_position
    points+=int(row.points); swings+=int(row.get("swing_seq",0)); hits+=int(row.get("bat_hits",0)); picks+=int(row.get("bumper_picks",0))
   stats.points=maxi(int(stats.points),points); stats.swings=maxi(int(stats.swings),swings); stats.hits=maxi(int(stats.hits),hits); stats.picks=maxi(int(stats.picks),picks)
   stats.cycle=maxi(int(stats.cycle),int(party.state.get("mayhem",{}).get("cycle",0)))
   stats.props=maxi(int(stats.props),party.state.get("toybox",{}).get("props",{}).size())
   stats.events=maxi(int(stats.events),party.state.get("toybox",{}).get("events",[]).size())
   for body in party.toybox()._bodies.values():
    if not body.position.is_finite() or not body.linear_velocity.is_finite(): nonfinite=true
  if party.state.phase=="results":
   if not stats.get("checked",false): check(party.state.get("fun_awards",[]).size()<=3 and party.state.get("replay",{}).get("frames",[]).size()<=18,"bounded awards/replay in stage "+str(stage))
   stats.checked=true
 for key in metrics: print("PARTY_NIGHT_METRIC ",key," ",metrics[key])
 check(party.state.get("cup_complete",false) and order==playlist.map(func(entry): return entry.kind),"all eight stages reach the final podium in authored order")
 check(not nonfinite,"all real actors and physical props remain finite for the entire session")
 check(metrics.size()==8 and metrics.values().all(func(row): return float(row.distance)>8),"every stage has actual physical movement")
 var bat: Dictionary=metrics.values().filter(func(row): return row.kind=="baseball")[0] if metrics.values().any(func(row): return row.kind=="baseball") else {}
 check(int(bat.get("swings",0))>12 and int(bat.get("hits",0))>=2,"CPUs repeatedly swing and contact physical balls during full baseball round")
 var bounce: Dictionary=metrics.values().filter(func(row): return row.kind=="platform_climb")[0] if metrics.values().any(func(row): return row.kind=="platform_climb") else {}
 check(int(bounce.get("points",0))>=2,"full Bounce round produces actual aerial tags/targets")
 var bumper: Dictionary=metrics.values().filter(func(row): return row.kind=="bumper")[0] if metrics.values().any(func(row): return row.kind=="bumper") else {}
 check(int(bumper.get("picks",0))>=1,"CPUs collect powerups in the full-session bumper round")
 var potato: Dictionary=metrics.values().filter(func(row): return row.kind=="hot_potato")[0] if metrics.values().any(func(row): return row.kind=="hot_potato") else {}
 check(int(potato.get("cycle",0))>=2 and int(potato.get("events",0))>=1,"real potato timers and physical transfers play through multiple cycles")
 party.stop_round()
 check(party.state.is_empty() and human.party_stats.is_empty() and human.get_node_or_null("PartyBatSwing")==null,"leaving final podium clears physical stage and bat pose")
 main.free(); await process_frame
 print("PARTY_NIGHT_RESULT failures=",failures," simulated_frames=",frames_seen); quit(failures)
