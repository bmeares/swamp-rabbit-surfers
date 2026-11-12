extends "res://../tools/check_b81_party_ui.gd"
# b93 review Scope A, the cases that need real Player capsules and the real hub
# (competition.gd): A2 platform settings and the kart clamp counter, A5 a
# mid-race pause, A7 an aborted race returning to Story, A6 a three-race series
# on the same CPU riders through the real results -> advance path.
#   tools/run_check.sh --timeout=1500 check_b93_cup_lifecycle [-- --only=platform,pause,abort,toggle,series]
const KR=preload("res://party/racing_kart_rider.gd")
const DT:=1.0/60
const SERIES_RIDES:=["bike","skates","bmx","scooter"]
const SERIES_COURSES:=["unity","downtown","falls"]
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value)
 print("CUP93_LIFE ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))
func arg(name: String,fallback: String) -> String:
 for value: String in OS.get_cmdline_user_args():
  if value.begins_with("--"+name+"="):return value.trim_prefix("--"+name+"=")
 return fallback
## Times the kart's velocity clamp fired in this process (-1: no counter yet).
func clamps() -> int:
 var value: Variant=(load("res://party/racing_kart_rider.gd") as Script).get("clamps")
 return int(value) if value!=null else -1
func crew(rides: Array,level: String) -> Array:
 var out: Array=[{"type":"human","id":"1"}]
 for ride in rides:out.append({"type":"bot","vehicle":ride,"difficulty":level})
 return out
func bots() -> Array:return party._bots.actors.values()
func step():
 for cpu in bots():cpu._physics_process(DT)
 party._physics_process(DT)
## One tick of a rider's own body with these inputs (no CPU thinking).
func body_tick(cpu: Node,controls: Dictionary):
 cpu._previous_controls=cpu.controls.duplicate();cpu.controls=controls.duplicate();cpu._physics_process_body(DT)
func staged():
 freeze();party.state.circuit_paused=false;party._prepare();freeze()
## Runs the real countdown; returns the game module once play starts.
func go(label: String) -> RefCounted:
 staged()
 var count:=0
 await physics_frame # move_and_slide uses the engine's physics delta: step from inside a physics frame
 while party.state.phase=="countdown" and count<900:
  step();count+=1
  if count%120==0:await physics_frame
 check(party.state.phase=="playing","countdown hands over to play ("+label+")")
 return party._game_module()
func start(course: String,rides: Array,label: String) -> RefCounted:
 check(party.start_round("greenville_race",course,{"format":"practice","participants":crew(rides,"hard"),"items":true}),"practice race starts ("+label+")")
 return await go(label)
func play(ticks: int):
 await physics_frame
 for i in ticks:
  step()
  if i%240==239:await physics_frame

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 var only: PackedStringArray=arg("only","platform,pause,abort,toggle,series").split(",")
 if "platform" in only:await platform_case()
 if "pause" in only:await pause_case()
 if "abort" in only:await abort_case()
 if "toggle" in only:await toggle_case()
 if "series" in only:await series_case()
 await clear();print("CUP93_LIFE_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

## The reviewer's engine probe: a body resting on another body's capsule, the
## lower one teleported 12 m (a rescue). Returns how far the upper one was carried.
func carried(layers: int,leave: int) -> float:
 var origin:=Vector3(2600,400,2600)
 var floor_body:=StaticBody3D.new();var fc:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(200,1,200);fc.shape=box;fc.position.y=-.5
 floor_body.add_child(fc);floor_body.collision_layer=16384;floor_body.position=origin;root.add_child(floor_body)
 var pair: Array=[]
 for height: float in [0.0,1.82]:
  var body:=CharacterBody3D.new();var c:=CollisionShape3D.new();var s:=CapsuleShape3D.new();s.radius=.35;s.height=1.8;c.shape=s;c.position.y=.9;body.add_child(c)
  body.collision_layer=16384;body.collision_mask=16384;body.position=origin+Vector3.UP*height;root.add_child(body);pair.append(body)
 var low: CharacterBody3D=pair[0];var top: CharacterBody3D=pair[1]
 top.platform_floor_layers=layers;top.platform_on_leave=leave
 var from:=top.global_position
 for f in 40:
  await physics_frame
  top.velocity.y-=9.8/60.0;top.move_and_slide()
  if top.is_on_floor():top.velocity.y=0
  low.velocity=Vector3.ZERO;low.move_and_slide()
  if f==30:low.global_position+=Vector3(12,0,0)
 var moved:=Vector2(top.global_position.x-from.x,top.global_position.z-from.z).length()
 for node: Node in [low,top,floor_body]:node.free()
 return moved

func platform_case():
 var me: Node=main.me()
 var layers:=int(me.platform_floor_layers);var leave:=int(me.platform_on_leave)
 check(await carried(layers,leave)>6.0,"A2 fixture: with a Story rider's platform settings the upper body is carried by the teleport")
 await start("unity",["bike","bmx"],"platform")
 await play(180)
 var racers: Array=bots()+[me];var settings: Array=[]
 for rider: CharacterBody3D in racers:settings.append([int(rider.platform_floor_layers),int(rider.platform_on_leave)])
 check(settings.all(func(row):return row==[0,CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING]),"A2: every racing rider ignores moving platforms (floor layers 0, on leave: do nothing)",settings)
 var moved:=await carried(int(racers[0].platform_floor_layers),int(racers[0].platform_on_leave))
 check(moved<.5,"A2: with a racing rider's settings a rider resting on a teleported rider is not carried (moved %.2f m)"%moved)
 await physics_frame
 var before:=clamps()
 check(before==0,"A2: the kart velocity clamp has a counter and it has not fired in ordinary play",before)
 var cpu: Node3D=racers[0];var kept: Vector3=cpu.velocity
 cpu.velocity=Vector3(900,0,0);KR.after_move(cpu,Vector2(20,0),Vector2.ZERO)
 check(clamps()==before+1 and absf(cpu.velocity.x-20.0)<.01,"A2: an absurd slide velocity is clamped and counted",[clamps(),cpu.velocity])
 cpu.velocity=kept;(load("res://party/racing_kart_rider.gd") as Script).set("clamps",0)
 party.stop_round();await frames(2)
 check(int(me.platform_floor_layers)==layers and int(me.platform_on_leave)==leave,"A2: the rider's own platform settings are restored when the race ends",[me.platform_floor_layers,me.platform_on_leave])

func pause_case():
 await start("unity",["bike"],"pause")
 await play(300)
 var cpu: Node3D=bots()[0];var kart: RefCounted=cpu.race_kart
 var speed_before: float=kart.planar.length()
 check(speed_before>8.0,"A5 fixture: the rider is at speed before the pause (%.1f m/s)"%speed_before)
 kart.sprint=.4;kart.sprinting=false;var seq:=int(kart.release_seq)
 # What a guest's rider lives through while the host is paused: locked on
 # every tick (competition._prepare), the player still holding throttle.
 cpu.party_locked=true
 for i in 90:body_tick(cpu,{"move_forward":1.0})
 check(not bool(kart.locked_before) and float(kart.start_hold)==0.0,"A5: a mid-race lock does not arm the start logic",[kart.locked_before,kart.start_hold])
 check(absf(float(kart.sprint)-.4)<.001,"A5: a mid-race lock does not refill the sprint meter (%.2f)"%float(kart.sprint))
 cpu.party_locked=false;body_tick(cpu,{"move_forward":1.0})
 check(float(kart.stall)<=0.0 and float(kart.turbo)<=0.0 and int(kart.release_seq)==seq,"A5: 1.5 s of held throttle across a pause gives no stall and no start turbo",[kart.stall,kart.turbo,kart.release_seq-seq])
 check(kart.planar.length()>speed_before*.8,"A5: the rider resumes at the speed it was paused at (%.1f of %.1f m/s)"%[kart.planar.length(),speed_before])
 cpu.party_locked=true
 for i in 18:body_tick(cpu,{"move_forward":1.0})
 cpu.party_locked=false;body_tick(cpu,{"move_forward":1.0})
 check(float(kart.turbo)<=0.0 and int(kart.release_seq)==seq,"A5: a 0.3 s throttle tap across a resume earns no rocket start",[kart.turbo,kart.release_seq-seq])
 party.stop_round();await frames(2)
 # The countdown is still the one place the start is armed.
 check(party.start_round("greenville_race","unity",{"format":"practice","participants":crew(["bike"],"hard"),"items":true}),"practice race restarts (countdown)")
 staged();await physics_frame
 cpu=bots()[0]
 check(party.state.phase=="countdown" and bool(cpu.party_locked),"A5 fixture: the rider is locked by the countdown")
 for i in 20:body_tick(cpu,{"move_forward":1.0})
 kart=cpu.race_kart
 check(kart!=null and float(kart.start_hold)>.3 and bool(kart.locked_before),"A5: throttle held in the countdown still arms the start (%.2f s)"%(float(kart.start_hold) if kart else -1.0))
 party.state.phase="playing";cpu.party_locked=false;body_tick(cpu,{"move_forward":1.0})
 check(float(kart.turbo)>0.0,"A5: ...and still earns the rocket start at GO (turbo %.2f s)"%float(kart.turbo))
 party.stop_round();await frames(2)

## A8: a Sprint: Toggle player rides this body (the CPU flag is dropped so the
## kart takes the player's latch; the line follower still steers).
func toggle_tick(cpu: Node,sprint: bool):
 cpu._previous_controls=cpu.controls.duplicate();cpu.manager.think(cpu,DT)
 cpu.controls.move_forward=1.0;cpu.controls.move_back=0.0;cpu.controls.sprint=1.0 if sprint else 0.0
 cpu._physics_process_body(DT);party._physics_process(DT)
func toggle_case():
 var feel: Script=load("res://player/feel_prefs.gd")
 feel.set_sprint_toggle(true)
 await start("unity",["bike"],"toggle")
 await play(240)
 var cpu: Node3D=bots()[0];var kart: RefCounted=cpu.race_kart
 cpu.remove_meta("party_bot")
 await physics_frame
 toggle_tick(cpu,false);toggle_tick(cpu,true) # one press of Sprint
 check(bool(cpu._sprint_latch),"A8 fixture: one press latches Sprint (Sprint: Toggle)")
 var late_from:=0.0
 for i in 780:
  toggle_tick(cpu,false)
  if i==540:late_from=float(kart.sprint_time)
  if i%240==239:await physics_frame
 check(bool(cpu._sprint_latch),"A8: the latch is still on after 13 s of racing (Story stamina no longer cancels it)")
 check(float(cpu.stamina)>.99 and not bool(cpu.sprint_exhausted),"A8: Story stamina does not drain in a race (%.2f)"%float(cpu.stamina))
 check(float(kart.sprint_time)-late_from>.5,"A8: the Cup meter still sprints 9-13 s in (%.1f s of sprint)"%(float(kart.sprint_time)-late_from))
 toggle_tick(cpu,true)
 check(not bool(cpu._sprint_latch),"A8: a second press still ends the toggled sprint")
 cpu.set_meta("party_bot",true);feel.set_sprint_toggle(false)
 party.stop_round();await frames(2)

func leftovers(rider: Node) -> Array:
 var found: Array=[]
 for helper in ["PartyRaceSprintFx","PartyRacingHop","PartyRaceFinish","PartyRaceJetpack","PartyRaceCart"]:
  if rider.get_node_or_null(helper)!=null:found.append(helper)
 for visual in ["SprintFlame","SprintStreaks"]:
  if rider.find_child(visual,true,false)!=null:found.append(visual)
 if rider.race_kart!=null:found.append("race_kart")
 if rider.has_meta("party_race_game"):found.append("party_race_game meta")
 if not rider.party_stats.is_empty():found.append("party_stats")
 return found

func abort_case():
 var me: Node=main.me()
 var layers:=int(me.platform_floor_layers);var leave:=int(me.platform_on_leave)
 var game: RefCounted=await start("unity",["bike","skates"],"abort")
 await play(240)
 KR.ensure(me).sprinting=true
 await frames(3)
 var fx: Node=me.get_node_or_null("PartyRaceSprintFx")
 check(fx!=null and fx.get_node("SprintFlame").visible,"A7 fixture: the rider is sprinting mid-race with its flame lit")
 # The effect only draws for a rider that is racing.
 var stats: Dictionary=me.party_stats;me.party_stats={}
 await frames(2)
 check(fx!=null and not fx.get_node("SprintFlame").visible and not fx.get_node("SprintStreaks").visible,"A7: the sprint effect draws nothing unless party_stats.racing is set")
 me.party_stats=stats;KR.ensure(me).sprinting=true
 await frames(2)
 var riders: Array=bots()+[me]
 # "Return to Greenville" from the pause menu while sprinting.
 party.stop_round();await frames(3)
 check(party.state.is_empty() and not bool(me.party_locked),"A7 fixture: the aborted race is over and the rider is back in Story")
 var left: Array=leftovers(me)
 check(left.is_empty(),"A7: an aborted race leaves nothing of the Cup on the Story rider (no sprint FX, kart, flame, streaks, meta, stats)",left)
 check(int(me.platform_floor_layers)==layers and int(me.platform_on_leave)==leave,"A7/A2: the aborted race restores the rider's platform settings",[me.platform_floor_layers,me.platform_on_leave])
 for rider in riders:
  if is_instance_valid(rider) and rider!=me:
   left=leftovers(rider)
   check(left.is_empty(),"A7: an aborted race leaves nothing of the Cup on CPU rider "+str(rider.name),left)
 check(game.has_method("release_rider"),"A7: the Cup implements the hub's release_rider hook")
 if game.has_method("release_rider"):
  game.release_rider(me);game.release_rider(me)
  check(leftovers(me).is_empty() and int(me.platform_floor_layers)==layers,"A7: release_rider is idempotent")

func series_case():
 var me: Node=main.me()
 var clamps_before:=clamps()
 check(party.start_round("greenville_race","unity",{"format":"racing","participants":crew(SERIES_RIDES,"hard")}),"Greenville Cup series starts")
 var actors: Dictionary={};var first: Dictionary={}
 for race in 3:
  # The fixture's idle human must not block the grid (it sits out below).
  for cpu: Node3D in bots():cpu.add_collision_exception_with(me);me.add_collision_exception_with(cpu)
  var game: RefCounted=await go("race %d"%(race+1))
  var round_id:=int(party.state.round)
  check(str(party.state.course)==SERIES_COURSES[race] and int(party.state.stage_number)==race+1,"A6: race %d is %s"%[race+1,SERIES_COURSES[race]],[party.state.course,party.state.stage_number])
  # The fixture's human sits out so the field is CPU-only.
  # (Moved on a real physics frame: a body moved mid-loop still blocks the grid until the server syncs.)
  me.global_position+=Vector3(60,0,60);party.state.roster["1"].eliminated=true
  await physics_frame;await physics_frame
  var stats: Dictionary={}
  for cpu: Node3D in bots():
   stats[str(cpu.name)]={"roof":0.0,"c0":float(game._projection(cpu.global_position,0.0,40.0).get("distance",0.0)),"c3":0.0,"c15":0.0}
   if race==0:actors[str(cpu.name)]=cpu.get_instance_id()
  if race>0:check(bots().all(func(cpu):return actors.get(str(cpu.name),0)==cpu.get_instance_id()),"A6: race %d runs on the same CPU rider objects as race 1"%(race+1))
  var frame:=0;var limit:=roundi(260.0*60)
  await physics_frame
  while frame<limit and party.state.phase=="playing":
   step();frame+=1
   for cpu: Node3D in bots():
    var entry: Dictionary=stats[str(cpu.name)];var cursor:=float(party.state.roster[str(cpu.name)].race.cursor)
    if frame==180:entry.c3=cursor
    if frame==900:entry.c15=cursor
    # --watch=race:vehicle:from_s:to_s  dense driver trace for one rider
    var watch:=arg("watch","").split(":")
    if watch.size()==4 and int(watch[0])==race+1 and watch[1]==str(cpu.get_meta("bot_card").vehicle) and frame>=int(watch[2])*60 and frame<=int(watch[3])*60 and frame%6==0:
     var side: Vector3=Vector3.UP.cross(game.forward_at(cursor));var off: float=(cpu.global_position-game.at_distance(cursor)).dot(side)
     print("CUP93_LIFE_WATCH t=",snappedf(frame/60.0,.1)," cursor=",snappedf(cursor,.1)," off=",snappedf(off,.1)," dy=",snappedf(cpu.global_position.y-game.at_distance(cursor).y,.1)," v=",snappedf(Vector2(cpu.velocity.x,cpu.velocity.z).length(),.1)," along=",snappedf(Vector3(cpu.velocity.x,0,cpu.velocity.z).dot(game.forward_at(cursor)),.1)," half=",snappedf(game.half_width_at(cursor),.1)," roof_here=",snappedf(game.roof_height(cursor,off),.1)," roof+6=",snappedf(game.roof_height(cursor+6,off),.1)," side=",game.roof_side(cursor)," win=",game.lane_window(cursor+10,false)," tracked=",party.state.roster[str(cpu.name)].race.tracked," gapm=",snappedf(float(game._projection(cpu.global_position,cursor,36.0).get("gap",-1)),.1)," ctl=",cpu.controls," line=",snappedf(float(cpu.decisions.get("line_offset",0)),.1)," stalled=",snappedf(float(cpu.decisions.get("stalled",0)),.1)," rev=",snappedf(float(cpu.decisions.get("reverse_left",0)),.1)," street=",snappedf(float(cpu.decisions.get("street_until",-1)),.1)," credit=",snappedf(float(party.state.roster[str(cpu.name)].race.corner_credit),.1)," pace=",snappedf(float(party.state.roster[str(cpu.name)].race.get("pace",0)),.1))
    if frame%600==0 and "--trace" in OS.get_cmdline_user_args():print("CUP93_LIFE_TRACE race=",race+1," t=",frame/60," ",cpu.get_meta("bot_card").vehicle," cursor=",snappedf(cursor,.1)," y=",snappedf(cpu.global_position.y-game.at_distance(cursor).y,.1)," v=",snappedf(Vector2(cpu.velocity.x,cpu.velocity.z).length(),.1)," tracked=",party.state.roster[str(cpu.name)].race.tracked," memory=",cpu.decisions)
    var base: Vector3=game.at_distance(cursor)
    if cpu.global_position.y-base.y>2.5 and game.roof_height(cursor,(cpu.global_position-base).dot(Vector3.UP.cross(game.forward_at(cursor))))>2.0:entry.roof=float(entry.roof)+DT
   # Off the grid on real engine steps (the physics server only sees bodies move
   # between engine frames: a rider behind another would be held by its stale shape).
   if frame<=180 or frame%240==0:await physics_frame
  check(party.state.phase=="results","A6: race %d reaches the results"%(race+1),party.state.phase)
  var roof_total:=0.0
  for cpu: Node3D in bots():
   var id:=str(cpu.name);var row: Dictionary=party.state.roster[id];var entry: Dictionary=stats[id]
   roof_total+=float(entry.roof)
   print("CUP93_LIFE_ROW race=",race+1," ",cpu.get_meta("bot_card").vehicle," finish=",snappedf(float(row.finish),.1)," c3=",snappedf(float(entry.c3),.1)," c15=",snappedf(float(entry.c15),.1)," roof_s=",snappedf(float(entry.roof),.1)," recoveries=",int(row.race.recoveries)," rejects=",int(row.race.get("rejects",0)))
   check(float(row.finish)>=0,"A6: race %d %s finishes"%[race+1,cpu.get_meta("bot_card").vehicle],row.finish)
   check(int(row.race.recoveries)==0 and int(row.race.get("rejects",0))==0,"A6: race %d %s needs no recovery and is never rejected by the host"%[race+1,cpu.get_meta("bot_card").vehicle],[row.race.recoveries,row.race.get("rejects",0)])
   # The first 3 s from each grid slot match race 1's (the grid order follows the
   # standings); a rider that starts in reverse loses most of it.
   var slot:=roundi(float(entry.c0));var gain:=float(entry.c3)-float(entry.c0)
   if race==0:first[slot]=gain
   elif first.has(slot):
    check(gain>=float(first[slot])*.6,"A6: race %d %s leaves the grid forwards (%.0f m in 3 s from the slot at %d m; race 1: %.0f m)"%[race+1,cpu.get_meta("bot_card").vehicle,gain,slot,float(first[slot])])
   if float(row.finish)<0:print("CUP93_LIFE_DNF race=",race+1," ",cpu.get_meta("bot_card").vehicle," cursor=",snappedf(float(row.race.cursor),.1)," of ",snappedf(float(game.length)*int(game.laps),.1)," elapsed=",snappedf(float(party.state.elapsed),.1)," tracked=",row.race.tracked," at=",cpu.global_position," memory=",cpu.decisions)
   check(float(entry.c15)>100.0,"A6: race %d %s travels (%.0f m after 15 s)"%[race+1,cpu.get_meta("bot_card").vehicle,float(entry.c15)])
   check(float(entry.roof)>2.0,"A6: race %d %s uses the rooftops (%.1f s on roofs)"%[race+1,cpu.get_meta("bot_card").vehicle,float(entry.roof)])
  if race==2:break
  # The worst a race can leave in a CPU's driver memory (review A6): a line cursor
  # at the end of the race, a street-only order far ahead, a pending reverse.
  # (Each arises in play: every race ends with the cursor at length x laps, a
  # missed climb sets street_until, a rider pinned at a face at the flag is reversing.)
  var order:=0
  for cpu: Node3D in bots():
   cpu.decisions.line_cursor=float(party.state.roster[str(cpu.name)].race.cursor)
   cpu.decisions.street_until=float(party.state.roster[str(cpu.name)].race.cursor)+90.0
   if order%2==0:cpu.decisions.reverse_left=1.2
   order+=1
  # The real path to the next race: the results clock runs out and the hub advances.
  var wait:=0
  await physics_frame
  while wait<3600 and (party.state.phase=="results" or int(party.state.round)==round_id):
   step();wait+=1
   if wait%240==0:await physics_frame
  check(party.state.phase=="countdown" and int(party.state.round)!=round_id,"A6: the results screen advances to race %d by itself"%(race+2),[party.state.phase,wait])
 check(bool(party.state.get("cup_complete",false)) and party.state.get("race_series",{}).get("events",[]).size()==3,"A6: the series completes with three scored races")
 check(clamps()==clamps_before and clamps_before>=0,"A2: the kart clamp never fired during the series",[clamps_before,clamps()])
 party.stop_round();await frames(2)
