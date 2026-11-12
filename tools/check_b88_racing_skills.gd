extends "res://../tools/check_b87_racing_progress.gd"
const SKILL=preload("res://party/racing_skills.gd")
const TRACK=preload("res://party/race_track.gd")
func check(value: bool,label: String):
 checks+=1;print("RACING88 ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func skill_scene():
 reset()
 for id: String in owner.state.roster:
  if id not in ["1","2"]:owner.actors[id].position=Vector3(500,0,500)
 owner.actors["2"].position=Vector3(500,0,500)
 owner.state.config.items=false
func sample(distance: float,height:=0.0,vy:=0.0,drafting:=false,dt:=.05):
 var row: Dictionary=owner.state.roster["1"];var old: float=row.race.cursor
 var actor: Node3D=owner.actors["1"];var forward: Vector3=game.forward_at(distance)
 actor.position=game.at_distance(distance)+Vector3.UP*height;actor.velocity=forward*14+Vector3.UP*vy
 if drafting:
  owner.actors["2"].position=game.at_distance(distance+8)
  owner.actors["2"].velocity=game.forward_at(distance+8)*14
  owner.state.roster["2"].race.tracked=true
 game._sync_progress(row,distance);owner.state.elapsed+=dt;owner._clock+=dt
 SKILL.tick(game,"1",actor,owner.actors,dt,{"old":old,"new":distance})
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 skill_scene()
 for i in range(1,28):sample(float(i)*.65,0,0,true)
 var row: Dictionary=owner.state.roster["1"]
 check(row.boost>.5 and row.race.get("earned_boosts",0)==1,"holding a real moving slipstream earns one bounded boost")
 check(row.race.feedback.kind=="draft" and owner.state.racing.events.back().kind=="draft","earned boost carries explicit authoritative feedback")
 for i in range(28,45):sample(float(i)*.65,0,0,true)
 check(row.race.earned_boosts==1,"cooldown prevents repeated stacked rewards")
 skill_scene()
 for i in 60:sample(0.0,0,0,true)
 row=owner.state.roster["1"]
 check(row.boost==0 and row.race.skill.draft==0,"standing behind a moving-looking opponent cannot farm a draft")
 skill_scene()
 var heights: Array=[0.0,.8,2.0,2.7,2.3,1.1,.1]
 for i in heights.size():sample(float(i+1)*1.3,float(heights[i]),7.0 if i<3 else -7.0,false,.1)
 row=owner.state.roster["1"]
 check(row.boost>.4 and row.race.feedback.kind=="landing","forward airborne travel and aligned contact earn a clean landing")
 skill_scene()
 for i in 30:sample(0.0,1.0 if i%2==0 else 0.0,-4.0,false,.05)
 check(owner.state.roster["1"].boost==0,"stationary hop oscillation never earns a landing boost")
 skill_scene()
 owner.state.course="downtown";owner.state.racing.track=TRACK.profile(owner,"downtown")
 owner.state.racing.course="downtown";owner.state.round+=1;game._ensure()
 for i in range(1,ceili(game.length/.7)):
  sample(float(i)*.7)
  if owner.state.roster["1"].race.get("earned_boosts",0)>0:break
 row=owner.state.roster["1"]
 check(row.race.get("earned_boosts",0)==1 and row.race.feedback.get("kind","")=="carve","following and exiting a real Main Street bend earns a corner boost")
 check(row.boost>.5 and row.boost<.7 and owner.state.racing.events.back().kind=="carve","corner reward is a bounded authoritative handling cue")
 skill_scene();sample(1.0)
 row=owner.state.roster["1"];row.race.tracked=false;sample(30,0,0,true)
 check(row.boost==0 and row.race.skill.draft==0,"invalid distance cancels skill accumulation without moving the rider")
 skill_scene();sample(.6,0,0,true);var saved: Dictionary=owner.state.duplicate(true)
 owner.host=false;SKILL.tick(game,"1",owner.actors["1"],owner.actors,.1,{"old":.6,"new":2.0})
 check(owner.state==saved,"client cannot award or charge riding skills")
 owner.host=true;owner.state.circuit_paused=true;saved=owner.state.duplicate(true)
 SKILL.tick(game,"1",owner.actors["1"],owner.actors,.1,{"old":.6,"new":2.0})
 check(owner.state==saved,"pause freezes all riding rewards")
 for course in ["unity","downtown","falls"]:
  var profile: Dictionary=TRACK.profile(owner,course)
  check(TRACK.valid(profile),course+" published riding-lane profile passes bounded validation")
  var track: Node3D=TRACK.new();owner.main.add_child(track);check(track.setup(profile),course+" physical road builds")
  var worst:=0.0;var minimum:=INF;var probes:=0;var tallest:=0.0
  for lane: Dictionary in profile.riding_lanes:
   tallest=maxf(tallest,float(lane.height))
   for along in range(0,int(lane.span)+1,2):
    var distance: float=float(lane.start)+along
    var nearest:=0
    for i in profile.cumulative.size():
     if float(profile.cumulative[i])<=distance:nearest=i
    var side: Vector3=(track.right[nearest]-track.left[nearest]).normalized()
    for offset: float in [-4.5,-3.0,0.0,3.0,4.5]:
     var at: Vector3=profile.center[nearest]+side*offset
     var y: float=track.surface_y(Vector2(at.x,at.z))
     check(is_finite(y),course+" optional lane has continuous floor")
     minimum=minf(minimum,y-at.y);worst=maxf(worst,y-at.y);probes+=1
  # 2.59.0 (b91) deliberately raised the optional rollers from .62/.85 m to 1.35/1.6 m ("real takeoffs",
  # docs/CHECKPOINT-b91-party.md); the bound is now the authored roller height, capped at the tallest b91 roller.
  check(probes==0 or minimum>-.001 and worst<=tallest+.01 and tallest<=1.6,course+" rolling lane never digs into road or becomes a tall obstacle")
  # b93 (racing_routes.DESIGN): downtown has no rollers; rollers never sit under a roof run, in a pinch or on a bank,
  # so a course gets raised road faces exactly where a roller survives those rules. Unity keeps its River roller.
  check(track._raised_faces.is_empty()==profile.riding_lanes.is_empty() and (course!="downtown" or profile.riding_lanes.is_empty()) and (course!="unity" or not profile.riding_lanes.is_empty()),course+" course has intended distinct physical treatment")
  track.free()
 owner.main.free();await process_frame
 print("RACING88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
