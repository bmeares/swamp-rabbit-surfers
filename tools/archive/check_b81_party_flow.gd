extends SceneTree
# ARCHIVED b93: stale since the b88/b89 four-event Party Games Cup; its awards and duplicate-finish assertions live in check_b93_round_flow.gd.
const CUP=preload("res://party/greenville_cup.gd")
var failures:=0
var party: Node
var world: Node3D
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("CUP_FLOW81 ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func freeze_bots():
 party.set_physics_process(false)
 if is_instance_valid(party._bots):
  party._bots.set_physics_process(false)
  for bot in party._bots.actors.values(): bot.set_physics_process(false)
func ram_probe(kind: String):
 var riders: Dictionary=party._riders(); var actor: Node3D=riders["1"]
 var target_id:=""
 for id in party.state.roster:
  if int(party.state.roster[id].team)!=int(party.state.roster["1"].team): target_id=str(id); break
 var target: Node3D=riders[target_id]
 var actor_at:=actor.global_position; var target_at:=target.global_position
 var actor_velocity: Vector3=actor.velocity; var target_velocity: Vector3=target.velocity
 var shield: float=party.state.roster[target_id].shield
 actor.global_position=Vector3(0,1,0); target.global_position=Vector3(1,1,0)
 actor.velocity=Vector3.RIGHT*16; target.velocity=Vector3.ZERO; party.state.roster[target_id].shield=0
 var contact=load("res://party/bonks.gd").new()
 var pair: Dictionary={"1":actor,target_id:target}
 check(not contact.contacts(pair,.016).is_empty(),kind+" probe supplies a real ram-contact candidate")
 party._bonk_tick(pair,.016)
 check(target.knock_t==0 and target._toybox_throw_t==0 and party.state.roster[target_id].shield==0,kind+" suppresses generic contact knockdown effects")
 actor.global_position=actor_at; target.global_position=target_at; actor.velocity=actor_velocity; target.velocity=target_velocity; party.state.roster[target_id].shield=shield
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 var rider=fx.Human.new(); rider.name="1"; world.players.add_child(rider)
 party=load("res://party/competition.gd").new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 var saved: Dictionary=world.save.duplicate(true)
 check(party.CIRCUIT.size()==7 and CUP.EVENTS.all(func(kind):return party.CIRCUIT.has(kind)) and party.CIRCUIT.has("manhunt"),"launcher catalog has the five Party Games events and After Dark")
 if not party.CIRCUIT.has("trail_sprint"):
  check(false,"new core integration is required before flow proof"); world.queue_free(); await process_frame; quit(failures); return
 for count in range(1,7):
  var cards: Array=[{"type":"human","id":"1"}]
  for index in range(count-1): cards.append({"type":"bot","difficulty":"normal"})
  check(party.start_round("trail_sprint","unity",{"format":"cup","participants":cards}),"Cup starts with %d requested seats" % count)
  freeze_bots(); await physics_frame; await physics_frame
  var expected_count:=count if count%2==0 else count+1
  var team_counts: Array=[0,0]
  var assignments: Dictionary=party.state.get("cup",{}).get("assignments",{}).duplicate(true)
  for id in party.state.roster:
   var team: int=party.state.roster[id].get("team",-1)
   if team in [0,1]: team_counts[team]+=1
  check(party.state.roster.size()==expected_count and team_counts[0]==team_counts[1] and not assignments.is_empty(),"%d-seat request becomes two equal teams with CPU opposition" % count)
  var atmosphere: Dictionary=party.state.get("atmosphere",{}).duplicate(true)
  var expected_totals: Array=[0,0]
  for event_index in 3:
   freeze_bots()
   var kind: String=CUP.EVENTS[event_index]
   check(party.state.kind==kind and party.state.stage_number==event_index+1,"Cup event %d uses authored order %s" % [event_index+1,kind])
   check(party.state.remaining=={"trail_sprint":180.0,"soccer":120.0,"baseball":90.0}[kind] and not party.state.config.items and party.state.config.twist=="standard","%s has authored trail/soccer/launch duration" % kind)
   check(party.state.get("cup",{}).get("assignments",{})==assignments and party.state.atmosphere.get("season")==atmosphere.get("season"),"%s preserves Cup teams and season" % kind)
   check(party.state.get("venue",{}).get("theme","greenville")=="greenville","%s remains in physical Greenville" % kind)
   var before: Dictionary=party.state.get("cup",{}).duplicate(true)
   party._action("1","use")
   check(party.state.cup==before,"%s countdown cannot alter Cup scores" % kind)
   party.state.phase="playing"; party._prepare()
   ram_probe(kind)
   var module: RefCounted=party._game_module()
   check(module!=null and module.has_method("team_score"),kind+" exposes host team event metrics")
   if module==null or not module.has_method("team_score"): continue
   var metrics: Array=[module.team_score(0),module.team_score(1)]
   var result: Dictionary=CUP.result(metrics)
   check(result.valid,kind+" event metrics are finite")
   var remaining: float=party.state.remaining
   paused=true; party._physics_process(.2); party._action("1","dive")
   check(party.state.cup==before and is_equal_approx(float(party.state.remaining),remaining),kind+" host pause holds Cup and event clocks")
   paused=false; party._physics_process(0)
   if kind=="baseball":
    var launch: RefCounted=module.baseball()
    party.state.longball.totals=[0.0,0.0]
    for heat in 3:
     for team in 2:
      var target: Dictionary=launch._team_row(team);target.phase="flight";target.landed=false;target.distance=54.3512+team*.00012
      launch._land(team)
    var precise: Array=party._event_metrics()
    check(roundi(float(precise[0])*3.28084)==roundi(float(precise[1])*3.28084) and CUP.result(precise).tie,"equal visible whole-foot launch totals remain a Cup tie, including tiny physics noise")
    check("ft" in party._event_score_line(),"Launch Off scoreboard labels team distances in feet")
   result=CUP.result([module.team_score(0),module.team_score(1)])
   for team in 2: expected_totals[team]+=int(result.points[team])
   party._finish()
   check(party.state.phase=="results" and party.state.cup.events.size()==event_index+1 and party.state.cup.totals==expected_totals,kind+" contributes exactly one 3/1/0 team result")
   var once: Dictionary=party.state.cup.duplicate(true)
   party._finish()
   check(party.state.cup==once,kind+" duplicate finish cannot double Cup points")
   var awards: Array=party.state.get("fun_awards",[])
   check(awards.size()<=3 and awards.all(func(award):return party.state.roster.has(str(award.id)) and int(award.value)>0) and party.state.get("replay",{}).is_empty(),kind+" results show at most three earned MVP callouts and no replay clutter (b93)")
   if event_index<2:
    check(party.advance_stage(),"host advances from "+kind)
    freeze_bots(); await physics_frame; await physics_frame
  check(party.state.get("cup_complete",false) and party.state.cup.complete and party.state.cup.events.size()==3,"three events reach final Cup standings")
  var standings: Array=CUP.standings(party.state.cup)
  check(standings.size()==2 and standings.all(func(row):return row.played==3),"final standings contain two teams with three results")
  var final: Dictionary=party.state.cup.duplicate(true)
  party._physics_process(20)
  check(party.state.cup==final and party.state.stage_number==3,"completed Cup never creates an accidental extra final")
  check(world.save==saved,"Cup remains independent of Story saves")
  party.stop_round(); await process_frame
 var cards: Array=[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]
 check(party.start_round("trail_sprint","unity",{"format":"cup","participants":cards}),"late-join audit starts a four-seat Cup")
 freeze_bots(); var initial: Dictionary=party.state.cup.assignments.duplicate(true)
 party.state.phase="playing"; party._prepare(); party._finish()
 var extra=fx.Human.new(); extra.name="local2"; extra.coop_index=2; world.players.add_child(extra)
 check(party.advance_stage(),"new local friend joins at next Cup event")
 freeze_bots(); await physics_frame; await physics_frame
 var preserved:=true
 for id in initial:
  if party.state.roster.has(id): preserved=preserved and party.state.roster[id].team==initial[id]
 check(party.state.roster.has("local2") and preserved and party.state.cup.events.size()==1,"late join preserves existing teams and Cup score history")
 var extra_team: int=party.team_of("local2")
 party.state.phase="playing"; party._prepare()
 party._remove_rider("local2"); extra.queue_free(); await process_frame
 check(party.state.cup.assignments.get("local2",-1)==extra_team,"departure retains original team for a future rejoin")
 party._finish()
 extra=fx.Human.new(); extra.name="local2"; extra.coop_index=2; world.players.add_child(extra)
 check(party.advance_stage(),"friend rejoins final event")
 freeze_bots(); await physics_frame; await physics_frame
 check(party.state.roster.has("local2") and party.team_of("local2")==extra_team and party.state.cup.events.size()==2,"rejoin restores same Cup team without resetting two results")
 party.stop_round(); extra.queue_free(); await process_frame
 check(party.start_round("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"standalone Practice starts")
 freeze_bots(); party.state.phase="playing"; party._prepare(); party._finish()
 check(not party.state.get("cup_complete",false) and party.state.config.circuit_rounds==0,"Practice cannot accidentally complete a Cup")
 party.stop_round(); world.queue_free(); await process_frame
 print("CUP_FLOW81_RESULT failures=",failures); quit(failures)
