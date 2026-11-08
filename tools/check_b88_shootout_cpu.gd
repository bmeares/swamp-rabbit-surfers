extends "res://../tools/check_b81_party_ui.gd"
# Ordinary CPU inputs and real rider/collision physics on the authored cover map.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FOAM_CPU88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"split","participants":crew}),"six-player ground match starts with five ordinary CPU riders")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var game: RefCounted=party._game_module();var travel: Dictionary={};var previous: Dictionary={};var finite:=true;var flanked: Dictionary={};var tags:=0
 for id: String in party._bots.actors:travel[id]=0.0;previous[id]=party._bots.actors[id].position;flanked[id]=false
 Engine.time_scale=8;Engine.physics_ticks_per_second=480;Engine.max_physics_steps_per_frame=24
 for frame in 3600:
  if frame%600==0:print("FOAM_CPU88_PROGRESS frame=",frame," elapsed=",party.state.elapsed)
  for bot in party._bots.actors.values():bot._physics_process(1.0/60)
  party._physics_process(1.0/60)
  for id: String in party._bots.actors:
   var actor: Node3D=party._bots.actors[id]
   finite=finite and actor.position.is_finite() and actor.velocity.is_finite() and actor.position.y>game.floor_y-.1
   travel[id]+=actor.position.distance_to(previous[id]);previous[id]=actor.position
   var local: Vector2=Vector2(actor.position.x,actor.position.z)-game.center()
   if absf(local.x)<12 and absf(local.y)>6:flanked[id]=true
  await physics_frame
 freeze();Engine.time_scale=1;Engine.physics_ticks_per_second=60
 var points: Dictionary={};var shots:=0
 for id: String in party.state.roster:points[id]=party.state.roster[id].points;tags+=int(points[id]);shots+=int(party.state.roster[id].get("shot_seq",0))
 var data: Dictionary={"elapsed":party.state.elapsed,"travel":travel,"points":points,"tags":tags,"shots":shots,"flanked":flanked,"finite":finite}
 print("FOAM_CPU88_SIM ",JSON.stringify(data))
 check(finite and travel.values().all(func(distance):return distance>50),"all CPU riders move on real ground without falling through it",travel)
 check(flanked.values().count(true)>=3,"CPU riders use open flank routes around actual cover",flanked)
 check(tags>=5 and game.team_score(0)>0 and game.team_score(1)>0,"both teams land real swept tags through fair firing windows",points)
 check(shots>tags and shots<200,"cover and misses remain meaningful without nonstop automatic volleys",{"shots":shots,"tags":tags})
 data.checks=checks;data.failures=failures;FileAccess.open("res://../build/b88/competition/shootout-cpu.json",FileAccess.WRITE).store_string(JSON.stringify(data,"  "))
 await clear();print("FOAM_CPU88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
