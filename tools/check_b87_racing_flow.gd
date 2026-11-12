extends "res://../tools/check_b81_party_ui.gd"
# Continuous racing rules against six actual riders and the round's published road.
var game: RefCounted
var actor: Node3D
var row: Dictionary
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("RACING87_FLOW ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func tick(dt:=.05):
 party._clock+=dt;party.state.elapsed+=dt;game.tick(dt,party._riders())
func reset_rows():
 for id: String in party.state.roster:
  var data: Dictionary=party.state.roster[id];data.race.round=-1;game._row(id)
  var index: int=party.state.roster.keys().find(id)
  var rider: Node3D=party._riders()[id]
  rider.position=game.at_distance(-5-index*.55)+Vector3.UP*.35
  rider.velocity=Vector3.ZERO
 party.state.racing.finished_at=-1;party.state.remaining=240.0;party.state.elapsed=0.0;party._clock=10
 tick()
func drive_one(from: float,to: float,elevation:=.35):
 var distance:=from
 while distance<to-.0001:
  distance=minf(to,distance+.75)
  actor.position=game.at_distance(distance)+Vector3.UP*elevation
  actor.velocity=game.forward_at(distance)*15
  tick()
func corner_distance() -> float:
 var best:=0.0;var distance:=40.0
 while distance<game.length-40:
  var bend: float=1.0-game.forward_at(distance-9).dot(game.forward_at(distance+9))
  if bend>best:best=bend;distance_hint=distance
  distance+=3
 return distance_hint
var distance_hint:=80.0
func rules(course: String):
 reset_rows();row=party.state.roster["1"];actor=main.me()
 var initial: Vector3=actor.position
 for n in 180:tick()
 check(row.finish<0 and float(row.race.progress)<1 and actor.position.is_equal_approx(initial),course+" idle time never awards a finish or moves the rider")
 var corner:=corner_distance();var start:=maxf(0,corner-10.0)
 drive_one(-5,start)
 var a: Vector3=game.at_distance(start)+Vector3.UP*.35
 var b: Vector3=game.at_distance(corner+10)+Vector3.UP*.35
 var before: float=row.race.progress;var recoveries: int=row.race.recoveries
 var steps:=maxi(1,ceili(a.distance_to(b)/.75))
 var stable:=true
 for n in range(1,steps+1):
  var at: Vector3=a.lerp(b,float(n)/steps);actor.position=at;actor.velocity=(b-a).normalized()*15;tick()
  stable=stable and actor.position.is_equal_approx(at) and int(row.race.recoveries)==recoveries
 check(stable and float(row.race.progress)>before+8,course+" inside corner chord advances without gate hunting or teleport")
 var current: float=row.race.cursor
 drive_one(current,current+12)
 current=float(row.race.cursor);before=float(row.race.progress)
 for n in range(1,65):
  var d: float=current+float(n)*.75
  var at: Vector3=game.at_distance(d)+Vector3.UP*(.35+sin(float(n)/64*PI)*6.5)
  actor.position=at;actor.velocity=game.forward_at(d)*15;tick()
  stable=stable and actor.position.is_equal_approx(at) and int(row.race.recoveries)==recoveries
 check(stable and float(row.race.progress)>before+40,course+" high multi-hop arc keeps road progress without repositioning")
 current=float(row.race.cursor);before=float(row.race.progress)
 for n in range(1,17):actor.position=game.at_distance(current-float(n)*.5)+Vector3.UP*.35;tick()
 check(float(row.race.progress)<before-5 and row.finish<0,course+" reversing honestly loses progress")
 var safe: Vector3=row.race.safe_at;var forward: Vector3=row.race.safe_forward
 var outside:=safe+forward.cross(Vector3.UP)*30+Vector3.UP*.35
 actor.position=outside;before=float(row.race.progress)
 # b93 review A1: an untracked rider is left alone for AUTO_RECOVER (3 s), then
 # returned to the last accepted road position (it used to stay untracked for good).
 for n in 50:tick()
 check(actor.position.is_equal_approx(outside) and int(row.race.recoveries)==recoveries and float(row.race.progress)<before+1,course+" leaving road and waiting never triggers a waypoint teleport or free progress")
 for n in 20:tick()
 check(int(row.race.recoveries)==recoveries+1 and actor.position.distance_to(safe)<2 and float(row.race.progress)<before+1,course+" b93: 3 s off the road returns the rider to the last accepted road position with no free progress")
 recoveries=int(row.race.recoveries);tick();tick()
 var warped: Vector3=game.at_distance(float(row.race.cursor)+game.length*.4)+Vector3.UP*.35
 actor.position=warped;before=float(row.race.progress);tick()
 check(actor.position.is_equal_approx(warped) and int(row.race.recoveries)==recoveries and float(row.race.progress)<before+10,course+" implausible pose jump grants no shortcut credit and never teleports")
 party.state.circuit_paused=true
 var paused_state: Dictionary=party.state.duplicate(true);game.action("1","interact");game.tick(.1,party._riders())
 check(party.state==paused_state and actor.position.is_equal_approx(warped),course+" pause blocks manual recovery and progress")
 party.state.circuit_paused=false;actor.velocity=forward*8;party._clock+=3;game.action("1","interact") # (past the Return cooldown the automatic return started)
 check(int(row.race.recoveries)==recoveries+1 and actor.position.distance_to(safe)<2,course+" explicit Return recovers to last accepted road position")
 reset_rows()
 var distance:=-5.0;var at_lap_one:=false;var first_lap_correct:=true
 while distance<game.length*game.laps+8:
  distance+=.75
  for id: String in party.state.roster:
   var index: int=party.state.roster.keys().find(id)
   var d: float=distance-float(index)*.55
   var rider: Node3D=party._riders()[id]
   rider.position=game.at_distance(d)+Vector3.UP*.35;rider.velocity=game.forward_at(d)*15
  tick()
  if not at_lap_one and distance>=game.length+3:
   at_lap_one=true
   for data: Dictionary in party.state.roster.values():first_lap_correct=first_lap_correct and data.finish<0 and data.race.lap==2
 check(first_lap_correct and at_lap_one,course+" all six riders must complete the second lap")
 var finished:=true;var no_recovery:=true;var times:=true
 var diagnostics: Dictionary={}
 for data: Dictionary in party.state.roster.values():
  finished=finished and data.finish>=0 and absf(float(data.race.progress)-game.length*game.laps)<.1
  no_recovery=no_recovery and int(data.race.recoveries)==0
  times=times and data.race.lap_times.size()==game.laps and float(data.race.best_lap)>0
  diagnostics[data.name]={"progress":data.race.progress,"cursor":data.race.cursor,"tracked":data.race.tracked,"finish":data.finish,"recoveries":data.race.recoveries,"splits":data.race.lap_times,"length":game.length}
 check(finished and no_recovery,course+" six moving riders complete exactly the course's laps with zero recovery",diagnostics)
 check(times and party.state.remaining<=game.GRACE,course+" lap splits and finish grace are authoritative")
 check(game.guidance_target("1").is_empty(),course+" racing never creates obsolete waypoint dot")
func road_collision(course: String):
 check(is_instance_valid(game._venue) and game._venue.get("track")!=null,course+" actual dedicated track exists")
 if not is_instance_valid(game._venue) or game._venue.get("track")==null:return
 await physics_frame;await physics_frame
 var space: PhysicsDirectSpaceState3D=main.get_world_3d().direct_space_state
 var floor_ok:=true;var clearance:=true;var samples:=0
 var cap:=CapsuleShape3D.new();cap.radius=.35;cap.height=1.8
 var distance:=0.0
 while distance<game.length:
  var center: Vector3=game.at_distance(distance);var side: Vector3=game.forward_at(distance).cross(Vector3.UP)
  for lane in [-3.5,0.0,3.5]:
   # b93: rooftop decks are the high line (checked in check_b93_cup_geometry);
   # this probes the street lanes beside them.
   if game.roof_height(distance,-lane)>0.0 or game.roof_height(distance-2.5,-lane)>0.0 or game.roof_height(distance+2.5,-lane)>0.0 or absf(game._venue.track.bank_at(distance))>.001 or game._venue.track.lane_lift(distance,-lane)>0.0:continue
   var at: Vector3=center+side*lane
   var hit: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*3,at-Vector3.UP*3,16384))
   floor_ok=floor_ok and not hit.is_empty() and hit.normal.y>.65 and absf(hit.position.y-at.y)<.75
   var query:=PhysicsShapeQueryParameters3D.new();query.shape=cap;query.collision_mask=16384;query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*1.1)
   clearance=clearance and space.intersect_shape(query,1).is_empty();samples+=1
  distance+=20
 check(floor_ok,course+" exact published floor supports all three driving lanes · "+str(samples)+" probes")
 check(clearance,course+" real vehicle capsule has continuous clear racing lanes")
func dashboard_checks(course: String):
 var dashboard: Control=party._hud.get_node_or_null("RaceDashboard")
 check(dashboard!=null,course+" racing dashboard exists independently of generic HUD")
 if dashboard==null:return
 var layer:=CanvasLayer.new();main.add_child(layer)
 var boxes: Array[Control]=[]
 for i in 6:
  var box:=Control.new();layer.add_child(box);boxes.append(box)
  if i==0:main.coop._p1={"box":box}
  else:main.coop.members[i-1].view={"box":box}
 main.coop.set_party_view(0)
 for size in [Vector2(1280,800),Vector2(390,844),Vector2(844,390)]:
  var rects: Array=main.coop._rects(6,size)
  for i in 6:boxes[i].position=rects[i].position;boxes[i].size=rects[i].size
  dashboard._process(0)
  var views: Array=dashboard.views();var valid:=views.size()==6;var markers:=true;var pickups:=true
  for view: Dictionary in views:
   var shot: Dictionary=dashboard.snapshot(view)
   valid=valid and shot.map.position.x>=view.area.position.x and shot.map.position.y>=view.area.position.y and shot.map.end.x<=view.area.end.x+.1 and shot.map.end.y<=view.area.end.y+.1
   markers=markers and shot.racers.size()==6 and shot.racers.filter(func(r):return r.own).size()==1
   for marker: Dictionary in shot.racers:
    var rider: Node3D=party._riders()[marker.id]
    var expected: Vector2=dashboard.map_point(rider.global_position,shot.route.bounds,shot.route.inset)
    markers=markers and marker.point.is_equal_approx(expected) and marker.own==(marker.id==view.id)
   var expected_pickups:=0
   for i in game.supplies.size():
    if float(party.state.roster[view.id].race.pickup_ready.get(str(i),0))<=party._clock:expected_pickups+=1
   pickups=pickups and shot.items.size()==expected_pickups
  check(valid,course+" six minimaps fit real per-seat viewport boxes "+str(size))
  check(markers and pickups,course+" minimaps use all six canonical rider positions and current supplies "+str(size))
 check(load("res://party/racing_items.gd").NAMES.keys().all(func(kind):return dashboard.ITEM_NAMES.has(kind) and load("res://party/racing_hud_paint.gd").ITEM_COLORS.has(kind)),course+" held item icons cover every authoritative pickup kind")
 main.coop._p1={}
 for member: Dictionary in main.coop.members:member.erase("view")
 layer.free()
func road_profile_checks(course: String):
 var script: Script=load("res://party/race_track.gd")
 var profile: Dictionary=party.state.racing.track
 check(script.valid(profile),course+" published road profile validates")
 var invalid:=true
 for key in ["course","cumulative","length","center","width"]:
  var bad: Dictionary=profile.duplicate(true);bad.erase(key);invalid=invalid and not script.valid(bad)
 for kind in 3:
  var bad: Dictionary=profile.duplicate(true)
  if kind==0:bad.cumulative=[]
  elif kind==1:bad.cumulative[1]=NAN
  else:bad.length=float(profile.length)+100.0
  invalid=invalid and not script.valid(bad)
 check(invalid,course+" incomplete road profiles fail before geometry or lookup")
 var track: Node=game._venue.track
 var built: int=track.builds;var children: int=track.get_child_count()
 for n in 3:track.setup(profile.duplicate(true))
 check(track.builds==built and track.get_child_count()==children,course+" repeated immutable road profile never rebuilds geometry")
 var retained: Node=track
 for n in 3:party.receive_state(party.state,party.scores)
 check(game._venue.track==retained and retained.builds==built,course+" repeated same-round snapshots retain exact track and leases")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider),"vehicle":"bmx"})
 var only_rules: bool="--rules-only" in OS.get_cmdline_user_args()
 for course in ["unity","downtown","falls"]:
  check(party.prepare_round("greenville_race",course,{"format":"practice","participants":crew}),course+" prepares six real riders")
  game=party._game_module();check(not game.line.is_empty() and game.line==party.state.racing.track.center,course+" scoring uses exact authoritative road profile")
  var prepared: Dictionary=party.state.duplicate(true);game.tick(.2,party._riders());game.action("1","interact")
  check(party.state==prepared,course+" preparation freezes score, items and recovery")
  check(party.commit_prepared_round(),course+" commits prepared scene")
  freeze();party.state.phase="playing";party._prepare();freeze()
  rules(course)
  dashboard_checks(course)
  if not only_rules:
   await road_collision(course)
   if is_instance_valid(game._venue) and game._venue.get("track")!=null:road_profile_checks(course)
  party.stop_round();await frames(3)
  var restored:=true
  for rider in main.local_riders():restored=restored and rider.collision_mask==1 and rider.collision_layer==1 and rider.party_stats.is_empty()
  check(restored,course+" cleanup restores every rider collision mask/layer and exploration stats")
 game=null;await clear()
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("RACING87_FLOW_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
