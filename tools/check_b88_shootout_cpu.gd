extends "res://../tools/check_b81_party_ui.gd"
# Full 90-second CPU Foam Tag match: ordinary bot inputs and real rider physics
# on the two-storey arena. Reports deck time, stair stalls, power-ups and tags
# by attacker/victim level. Args: --crew=4|6 (all CPU), --view=split|shared.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FOAM_CPU88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var size:=6;var view:="split";var trace:="--trace" in OS.get_cmdline_user_args();var difficulty:="normal"
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--crew="):size=clampi(int(argument.trim_prefix("--crew=")),2,6)
  if argument.begins_with("--view="):view=argument.trim_prefix("--view=")
  if argument.begins_with("--difficulty="):difficulty=argument.trim_prefix("--difficulty=")
 fixture=load("res://../tools/foam_cpu_fixture.gd");await setup(1)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in size-1:crew.append({"type":"bot","difficulty":difficulty})
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":view,"participants":crew}),"%d-rider CPU Foam Tag match starts"%size)
 freeze();party.state.phase="playing";party._prepare();freeze()
 if view=="shared":
  var fake:=SharedCamera.new();party._arena_camera.free();party._arena_camera=fake;party.add_child(fake)
 var seat: Node3D=main.me();seat.manager=party._bots;seat.set_meta("party_bot",true);seat.set_meta("bot_card",{"difficulty":difficulty})
 var game: RefCounted=party._game_module();var bots: Dictionary=party._bots.actors.duplicate();bots["1"]=seat
 var travel: Dictionary={};var previous: Dictionary={};var high: Dictionary={};var stall: Dictionary={};var worst: Dictionary={};var finite:=true
 var powers:=0;var doubles:=0;var drops:=0;var seen:=0;var level_was: Dictionary={};var frames_run:=0
 var anchor: Dictionary={};var since: Dictionary={}
 for id: String in bots:travel[id]=0.0;previous[id]=bots[id].position;high[id]=0;stall[id]=0.0;worst[id]=0.0;level_was[id]=0;anchor[id]=bots[id].position;since[id]=0.0
 Engine.time_scale=8;Engine.physics_ticks_per_second=480;Engine.max_physics_steps_per_frame=24
 for frame in 5460:
  if party.state.get("phase","")!="playing":break
  if frame%900==0:print("FOAM_CPU88_PROGRESS frame=",frame," elapsed=",party.state.elapsed)
  if trace and frame%180==0:
   for id: String in bots:
    var mem: Dictionary=game.bots.memory.get(id,{})
    print("FOAM_CPU88_TRACE t=",snappedf(float(party.state.elapsed),.1)," ",id," role=",game.bots._seat(id)%3," at=",game.bots.local3(bots[id].global_position).snappedf(.1)," goal=",Vector3(mem.get("objective",Vector3.ZERO)).snappedf(.1)," path=",PackedVector3Array(mem.get("path",PackedVector3Array())).size()," idx=",mem.get("index",0)," target=",mem.get("target",""))
  for bot in bots.values():bot._physics_process(1.0/60)
  party._physics_process(1.0/60);frames_run+=1
  for id: String in bots:
   var actor: Node3D=bots[id];var at: Vector3=game.bots.local3(actor.global_position)
   finite=finite and actor.position.is_finite() and actor.velocity.is_finite() and at.y>-.3
   var moved: float=actor.position.distance_to(previous[id]);travel[id]+=moved;previous[id]=actor.position
   var level: int=game.bots.level(at);high[id]+=level
   if level_was[id]==1 and level==0 and game.bots.on_stair(at)<0:drops+=1
   level_was[id]=level
   # A stall near a stair: trying to move but within 1 m of the same spot,
   # anywhere within 3 m of a stair footprint (rails, foot, landing).
   var near_stair:=false
   for stair: Dictionary in game.arena.stairs:near_stair=near_stair or game.arena.stair_rect(stair).grow(3.0).has_point(Vector2(at.x,at.z))
   # Split steering: left/right only turn (aiming in place is not a stall).
   var intent: float=float(actor.controls.get("move_forward",0))+float(actor.controls.get("move_back",0))+(float(actor.controls.get("move_left",0))+float(actor.controls.get("move_right",0)) if view=="shared" else 0.0)
   if actor.position.distance_to(anchor[id])>1.0 or game.down(id) or intent<.3:anchor[id]=actor.position;stall[id]=0.0
   elif near_stair:stall[id]+=1.0/60
   if trace and stall[id]>1.4 and stall[id]<1.42:
    var mem: Dictionary=game.bots.memory.get(id,{})
    print("FOAM_CPU88_STALL ",id," at=",at.snappedf(.01)," goal=",Vector3(mem.get("objective",Vector3.ZERO)).snappedf(.1)," wp=",PackedVector3Array(mem.get("path",PackedVector3Array())).slice(int(mem.get("index",0)),int(mem.get("index",0))+2)," controls=",actor.controls," vel=",actor.velocity.snappedf(.01))
   worst[id]=maxf(worst[id],stall[id])
  for event: Dictionary in party.state.shootout.events:
   if int(event.seq)<=seen:continue
   seen=int(event.seq);powers+=int(event.kind=="power");doubles+=int(event.kind=="double")
  await physics_frame
 freeze();Engine.time_scale=1;Engine.physics_ticks_per_second=60
 var points: Dictionary={};var shots:=0;var tags:=0;var share: Dictionary={}
 for id: String in party.state.roster:points[id]=party.state.roster[id].points;tags+=int(party.state.roster[id].get("hits",0));shots+=int(party.state.roster[id].get("shot_seq",0))
 for id: String in bots:share[id]=snappedf(float(high[id])/maxf(1,frames_run),.01)
 var deck_share:=0.0
 for value: float in share.values():deck_share+=value/share.size()
 var data: Dictionary={"crew":size,"view":view,"difficulty":difficulty,"elapsed":party.state.elapsed,"travel":travel,"points":points,"tags":tags,"shots":shots,"team":[game.team_score(0),game.team_score(1)],"deck_share":share,"deck_share_mean":snappedf(deck_share,.01),"tally":party.state.shootout.tally,"stair_stall_max":worst,"powers":powers,"doubles":doubles,"deck_drops":drops,"finite":finite}
 print("FOAM_CPU88_SIM ",JSON.stringify(data))
 check(float(party.state.elapsed)>=89.0,"the match runs its full 90 seconds",party.state.elapsed)
 check(finite and travel.values().all(func(distance):return distance>50),"all CPU riders move on real floors and decks without falling through",travel)
 check(deck_share>=.10 and share.values().filter(func(value):return value>.02).size()>=ceili(size*.5),"CPU riders take the high ground (mean upper-level share %.0f%%)"%(deck_share*100),share)
 check(worst.values().all(func(value):return value<1.5),"no CPU rider stalls on or beside a stair",worst)
 check(tags>=5 and game.team_score(0)>0 and game.team_score(1)>0,"both teams land real swept knockdowns",points)
 check(int(party.state.shootout.tally.get("deck>ground",0))+int(party.state.shootout.tally.get("ground>deck",0))+int(party.state.shootout.tally.get("deck>deck",0))>0,"tags happen between storeys",party.state.shootout.tally)
 check(powers>=1,"CPU riders contest the bridge power-up",powers)
 # b93 data: 71-139 shots per 90 s match for 4-6 bots (at most 23 per rider);
 # 30 per rider is one shot per 3 s each, well under the 0.5 s reload.
 check(shots>tags and shots<size*30,"cover and misses remain meaningful without nonstop volleys",{"shots":shots,"tags":tags})
 if difficulty=="normal" and size==6:
  # Normal six-bot target: about 30-40 knockdowns per 90 s; run-to-run spread
  # across 8 b93 runs was 26-41, so the gate is 26-45.
  check(tags>=26 and tags<=45,"normal six-bot lethality lands near 30-40 knockdowns",tags)
 check(doubles*2<tags,"streak doubles stay a minority of tags",{"doubles":doubles,"tags":tags})
 data.checks=checks;data.failures=failures
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/foam"))
 FileAccess.open("res://../build/b93/foam/cpu-%d-%s.json"%[size,view],FileAccess.WRITE).store_string(JSON.stringify(data,"  "))
 await clear();print("FOAM_CPU88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
class SharedCamera extends Node:
 var camera: Camera3D
 func enabled() -> bool:return true
 func sync():pass
 func frame(_dt:=0.0):pass
 func stop():pass
 func walk_direction(input: Vector2) -> Vector3:return Vector3(input.x,0,input.y).limit_length(1.0)
