extends SceneTree
# ARCHIVED b93: peer of check_greenville_cup_net.py: starts the three-event Cup on trail_sprint (unreachable; greenville_events.gd deleted in b93); see check_b93_party_net.py, check_b93_party_night_net.py
const CUP=preload("res://party/greenville_cup.gd")
var role:=""
var work:=""
var port:=0
var failures:=0
var party: Node
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--work="): work=arg.trim_prefix("--work=")
  if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
 call_deferred("run")
func check(value: bool,label: String):
 print("CUP_NET ",role," ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func until(test: Callable) -> bool:
 var end:=Time.get_ticks_msec()+10000
 while not test.call() and Time.get_ticks_msec()<end: await process_frame
 return bool(test.call())
func mark(id: String): FileAccess.open(work+"/"+id,FileAccess.WRITE).store_string("ready")
func seen(id: String) -> bool: return FileAccess.file_exists(work+"/"+id)
func freeze():
 party.set_physics_process(false)
 if is_instance_valid(party._bots):
  party._bots.set_physics_process(false)
  for bot in party._bots.actors.values(): bot.set_physics_process(false)
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(port,1)
 else: peer.create_client("127.0.0.1",port)
 get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"real ENet Cup connection opens")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 for id in [1,guest]:
  var rider=fx.Human.new(); rider.name=str(id); world.players.add_child(rider); rider._build_visual()
 var floor_body:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(5000,1,5000); shape.shape=box; floor_body.position.y=-.5; floor_body.add_child(shape); world.add_child(floor_body)
 party=load("res://party/competition.gd").new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 var local: Node3D=world.players.get_node(str(guest))
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":str(guest)},{"type":"bot"},{"type":"bot"}]
 if role=="guest": mark("guest_ready")
 else:
  check(await until(func():return seen("guest_ready")),"guest scene is ready before first Cup snapshot")
  check(party.start_round("trail_sprint","unity",{"format":"cup","participants":crew}),"host starts five-event Party Games")
  freeze(); party.state.circuit_paused=true; party._publish()
 var assignments: Dictionary={}
 var expected_totals: Array=[0,0]
 for index in 4:
  var kind: String=CUP.EVENTS[index]
  if role=="host":
   freeze(); check(party.state.kind==kind and party.state.stage_number==index+1,kind+" is the correct next event")
   if index==0: assignments=party.state.cup.assignments.duplicate(true)
   check(party.state.cup.assignments==assignments,kind+" keeps host Cup teams")
   check(await until(func():return seen(kind+"_countdown")),kind+" guest receives countdown ledger")
   party.state.phase="playing"; party.state.circuit_paused=true
   if kind=="soccer": party.state.elapsed=17.25
   party._prepare(); party._publish()
   check(await until(func():return seen(kind+"_paused")),kind+" guest attempts paused actions")
   await create_timer(.12).timeout
   check(local._dive_t==0 and world.players.get_node("1")._dive_t==0,kind+" pause rejects owned and spoofed dive RPC")
   party.state.circuit_paused=false; party._publish()
   check(await until(func():return seen(kind+"_invalid")),kind+" stale/owner/aim guard requests arrive")
   await create_timer(.12).timeout
   check(local._dive_t==0 and world.players.get_node("1")._dive_t==0 and party.toybox().held_player(str(guest))=="",kind+" malformed requests cannot move or seize players")
   if kind=="soccer":
    check(await until(func():return int(party.state.roster[str(guest)].get("kicks",0))>0),"guest primary action kicks the real Soccer ball")
    await physics_frame; await physics_frame
    check(party._game_module().soccer_body().linear_velocity.length()>3,"owned Soccer action changes host rigid-body velocity")
    party.state.team_game.scores=[2,1]
   elif kind=="baseball":
    check(await until(func():return int(party.state.roster[str(guest)].get("swing_seq",0))>0),"guest primary action starts its own real batting rig")
    check(int(party.state.roster["1"].get("swing_seq",0))==0,"guest swing never starts host batting rig")
    party.state.longball.totals=[0,3]
   check(await until(func():return seen(kind+"_played")),kind+" guest completes live event probe")
   var metric: Array=party._event_metrics(); var result:=CUP.result(metric)
   for team in 2: expected_totals[team]+=int(result.points[team])
   party._finish(); party._publish()
   check(party.state.cup.totals==expected_totals and party.state.cup.events.size()==index+1,kind+" writes one authoritative team result")
   check(await until(func():return seen(kind+"_results")),kind+" event result reaches guest")
   if index<3:
    check(party.advance_stage(),kind+" advances once")
    freeze(); party.state.circuit_paused=true; party._publish()
  else:
   check(await until(func():return party.state.get("kind","")==kind and party.state.get("phase","")=="countdown" and party.state.get("cup",{}).get("events",[]).size()==index),kind+" Cup snapshot arrives in order")
   freeze()
   if index==0: assignments=party.state.cup.assignments.duplicate(true)
   check(party.state.cup.assignments==assignments and party.state.roster[str(guest)].team==assignments[str(guest)],kind+" peer sees stable exact team assignment")
   check(party.state.venue.theme=="greenville" and party.state.atmosphere.season=="summer",kind+" stays in same Greenville season")
   mark(kind+"_countdown")
   check(await until(func():return party.state.phase=="playing" and party.state.circuit_paused),kind+" paused live event arrives")
   var round_id: int=party.state.round
   party.round_action_up.rpc_id(1,str(guest),"dive",round_id,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,"1","dive",round_id,Vector3.FORWARD); mark(kind+"_paused")
   check(await until(func():return not party.state.circuit_paused),kind+" host resumes")
   if kind=="soccer":
    var before: Dictionary=party.state.cup.duplicate(true)
    party.stop_round(); party.request_state.rpc_id(1)
    check(await until(func():return party.state.get("kind","")==kind and party.state.get("phase","")=="playing"),"late state reconstruction receives already-running second event")
    check(party.state.cup==before,"late reconstruction preserves previous Cup result and teams")
    check(is_equal_approx(float(party.state.elapsed),17.25),"late reconstruction preserves running event clock")
    freeze(); round_id=party.state.round
   party.round_action_up.rpc_id(1,"1","dive",round_id,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,str(guest),"dive",round_id-1,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,str(guest),"dive",round_id,Vector3(NAN,0,0))
   party.toybox().action_up.rpc_id(1,str(guest),round_id,"ghost",Vector3.FORWARD)
   mark(kind+"_invalid")
   if kind=="soccer":
    local.position=party._game_module().ball_start()+Vector3(0,-.2,1.8)
    await create_timer(.25).timeout; party.rider_action(local,"use")
    await create_timer(.1).timeout
   elif kind=="baseball": party.rider_action(local,"use")
   mark(kind+"_played")
   check(await until(func():return party.state.phase=="results" and party.state.cup.events.size()==index+1),kind+" result ledger replicates")
   check(party.state.fun_awards.is_empty() and party.state.replay.is_empty(),kind+" result omits old award/replay clutter")
   check(party.state.cup.assignments==assignments and CUP.totals(party.state.cup)==party.state.cup.totals,kind+" replicated standings are coherent")
   mark(kind+"_results")
 if role=="host":
  check(party.state.cup_complete and party.state.cup.events.size()==CUP.MAX_EVENTS,"host finishes exactly five Cup events")
  check(await until(func():return seen("client_guard")),"guest probes score authority")
  check(party.state.cup.totals==expected_totals,"guest cannot author Cup totals or advance event")
  party._publish()
  check(await until(func():return seen("coherent_final")),"guest sees restored authoritative final ledger")
  check(party.rematch(),"host can restart Cup")
  freeze(); check(await until(func():return seen("restart")),"guest receives fresh Cup")
  party.stop_round(); check(await until(func():return seen("stopped")),"guest acknowledges final cleanup")
 else:
  check(party.state.cup_complete and party.state.stage_number==4,"guest gets final two-team Cup standings")
  var final: Dictionary=party.state.cup.duplicate(true)
  party.state.cup.totals=[999,0]; party._finish()
  check(not party.advance_stage() and not party.start_round("baseball","unity",{"format":"cup"}),"guest cannot start or advance authoritative Cup")
  mark("client_guard"); party.request_state.rpc_id(1)
  check(await until(func():return party.state.cup==final),"host snapshot replaces local scoreboard tampering")
  mark("coherent_final")
  check(await until(func():return party.state.stage_number==1 and party.state.phase=="countdown" and party.state.cup.events.is_empty()),"rematch resets Cup history and stage")
  check(party.state.cup.totals==[0,0],"rematch resets both team totals")
  mark("restart")
  check(await until(func():return party.state.is_empty()),"final stop clears peer Cup state")
  check(local.party_stats.is_empty() and local.toybox_holder=="","stop restores exploration controls")
  mark("stopped")
 await create_timer(.15).timeout
 get_multiplayer().multiplayer_peer=null; world.queue_free(); await process_frame
 print("CUP_NET_RESULT ",role," failures=",failures); quit(failures)
