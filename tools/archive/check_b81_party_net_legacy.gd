extends SceneTree
# ARCHIVED b93: the three-event Cup run split out of check_b81_party_net.gd: it starts trail_sprint (unreachable; greenville_events.gd deleted in b93); the fixture stays in check_b81_party_net.gd for the b85-b93 *_net peers; online Party Games: check_b93_party_net.py, check_b93_party_night_net.py
const CUP=preload("res://party/greenville_cup.gd")
class SessionWorld extends Node3D:
 var players:=Node3D.new()
 var party: Node
 var save: Dictionary={"free_play":true}
 var menus=null
 var content=null
 var lifestyle=null
 var cutscenes=null
 var world_missions=null
 var trial: Dictionary={}
 var ride: Dictionary={}
 var env=null
 var freecam=null
 var travel_pending:=false
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var msg:=""
 var lmx: Dictionary={"fluor_field":Transform3D.IDENTITY}
 func _ready():players.name="Players";add_child(players)
 func me() -> Node:
  return players.get_node_or_null(str(get_multiplayer().get_unique_id())) if get_multiplayer().has_multiplayer_peer() else null
 func local_riders() -> Array:return [me()] if me()!=null else []
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3:return Vector3(xz.x,0,xz.y)
 func recover_stuck(_rider=null) -> bool:return false
 func free_play() -> bool:return true
const GUEST_NAME:="  Zoë🐸 Guest\n"+"ABCDEFGHIJKLMNOPQRST"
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
 print("PARTY_NET81 ",role," ","PASS " if value else "FAIL ",label)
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
 var world=SessionWorld.new(); world.name="Main"; root.add_child(world); current_scene=world
 for id in [1,guest]:
  var rider=fx.Human.new(); rider.name=str(id); world.players.add_child(rider); rider._build_visual()
 var floor_body:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(5000,1,5000); shape.shape=box; floor_body.position.y=-.5; floor_body.add_child(shape); world.add_child(floor_body)
 party=load("res://party/competition.gd").new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 var local: Node3D=world.players.get_node(str(guest))
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":str(guest)},{"type":"bot"},{"type":"bot"}]
 if role=="host": mark("host_profile_ready")
 else: check(await until(func():return seen("host_profile_ready")),"host Party exists before any profile RPC")
 if role=="guest":
  check(not party.set_profile("1","Stolen host",{}),"client cannot edit another participant profile")
  check(party.set_profile(str(guest),"First guest",{"gear":{"costume":"party_costume_frog"},"outfit":"jogger"}),"client can submit its own profile")
  await create_timer(.32).timeout
  party.profile_up.rpc_id(1,GUEST_NAME,{"gear":{"head":"invalid_head","costume":"party_costume_frog"},"outfit":"jogger"})
  mark("guest_ready")
 else:
  check(party.set_profile("1","Host Captain",{}),"host chooses a separate display name")
  check(await until(func():return seen("guest_ready")),"guest scene is ready before first Cup snapshot")
  var clean_name: String=load("res://party/profiles.gd").clean(GUEST_NAME)
  check(await until(func():return party._profile_choices.get(str(guest),{}).get("name","")==clean_name),"real profile RPC sanitizes and caps the sender's own name")
  check(party._profile_choices["1"].name=="Host Captain" and not party._profile_choices[str(guest)].appearance.get("gear",{}).has("head"),"profile RPC cannot rename host or equip invalid gear")
  check(party.start_round("trail_sprint","unity",{"format":"cup","participants":crew}),"host starts three-event Cup")
  freeze(); party.state.circuit_paused=true; party._publish()
 var assignments: Dictionary={}
 var expected_totals: Array=[0,0]
 for index in 3:
  var kind: String=CUP.EVENTS[index]
  if role=="host":
   freeze(); check(party.state.kind==kind and party.state.stage_number==index+1,kind+" is the correct next event")
   if index==0: assignments=party.state.cup.assignments.duplicate(true)
   check(party.state.cup.assignments==assignments,kind+" keeps host Cup teams")
   check(party.state.roster["1"].name=="Host Captain" and party.state.roster[str(guest)].name==load("res://party/profiles.gd").clean(GUEST_NAME),kind+" preserves authoritative custom names across stages")
   check(await until(func():return seen(kind+"_countdown")),kind+" guest receives countdown ledger")
   party.state.phase="playing"; party.state.circuit_paused=true
   if kind=="soccer": party.state.elapsed=17.25
   party._prepare(); party._publish()
   check(await until(func():return seen(kind+"_paused")),kind+" guest attempts paused actions")
   await create_timer(.12).timeout
   check(local._dive_t==0 and world.players.get_node("1")._dive_t==0,kind+" pause rejects owned and spoofed dive RPC")
   check(party._profile_choices[str(guest)].name==load("res://party/profiles.gd").clean(GUEST_NAME),kind+" mid-round profile changes are rejected")
   party.state.circuit_paused=false; party._publish()
   check(await until(func():return seen(kind+"_invalid")),kind+" stale/owner/aim guard requests arrive")
   await create_timer(.12).timeout
   check(local._dive_t==0 and world.players.get_node("1")._dive_t==0 and party.toybox().held_player(str(guest))=="",kind+" malformed requests cannot move or seize players")
   if kind=="soccer":
    check(await until(func():return int(party.state.roster[str(guest)].get("kicks",0))>0),"guest primary action kicks the real Soccer ball")
    party.state.elapsed=maxf(float(party.state.elapsed),float(party.state.roster[str(guest)].kick_at)+party._game_module().KICK.CONTACT+.02)
    party._game_module().tick(.016,party._riders());await physics_frame;await physics_frame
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
   if index<2:
    check(party.advance_stage(),kind+" advances once")
    freeze(); party.state.circuit_paused=true; party._publish()
  else:
   check(await until(func():return party.state.get("kind","")==kind and party.state.get("phase","")=="countdown" and party.state.get("cup",{}).get("events",[]).size()==index),kind+" Cup snapshot arrives in order")
   freeze()
   if index==0: assignments=party.state.cup.assignments.duplicate(true)
   check(party.state.cup.assignments==assignments and party.state.roster[str(guest)].team==assignments[str(guest)],kind+" peer sees stable exact team assignment")
   check(party.state.venue.theme=="greenville" and party.state.atmosphere.season=="summer",kind+" stays in same Greenville season")
   if index==0: party.profile_up.rpc_id(1,"Mid-round rename",{})
   check(party.state.roster["1"].name=="Host Captain" and party.state.roster[str(guest)].name==load("res://party/profiles.gd").clean(GUEST_NAME),kind+" guest sees the sanitized chosen display names")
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
    local.position=party._game_module().ball_start()+Vector3(0,-.2,1.8);local.rotation.y=0
    await create_timer(.25).timeout; party.rider_action(local,"use")
    await create_timer(.1).timeout
   elif kind=="baseball": party.rider_action(local,"use")
   mark(kind+"_played")
   check(await until(func():return party.state.phase=="results" and party.state.cup.events.size()==index+1),kind+" result ledger replicates")
   check(party.state.fun_awards.is_empty() and party.state.replay.is_empty(),kind+" result omits old award/replay clutter")
   check(party.state.cup.assignments==assignments and CUP.totals(party.state.cup)==party.state.cup.totals,kind+" replicated standings are coherent")
   mark(kind+"_results")
 if role=="host":
  check(party.state.cup_complete and party.state.cup.events.size()==3,"host finishes exactly three Cup events")
  check(await until(func():return seen("client_guard")),"guest probes score authority")
  check(party.state.cup.totals==expected_totals,"guest cannot author Cup totals or advance event")
  party._publish()
  check(await until(func():return seen("coherent_final")),"guest sees restored authoritative final ledger")
  check(party.rematch(),"host can restart Cup")
  freeze(); check(await until(func():return seen("restart")),"guest receives fresh Cup")
  party.stop_round(); check(await until(func():return seen("stopped")),"guest acknowledges final cleanup")
 else:
  check(party.state.cup_complete and party.state.stage_number==3,"guest gets final two-team Cup standings")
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
 print("PARTY_NET81_RESULT ",role," failures=",failures); quit(failures)
