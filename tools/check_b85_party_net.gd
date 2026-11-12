extends "res://../tools/check_b81_party_net.gd"
# SRS-CHECK: peer - run by tools/check_b85_party_net.py
# Real two-process ENet integration. Only deterministic host scoring/physics is
# stepped manually; all guest input and state travel through production RPCs.
const COURSES85:=["unity","downtown","falls"]
func check(value: bool,label: String):
 print("PARTY_NET85 ",role," ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func wait_mark(id: String):
 check(await until(func():return seen(id)),"barrier "+id)
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 var error:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(error==OK,"ENet socket opens")
 get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two real peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var gid:=str(guest)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=SessionWorld.new(); world.name="Main"; root.add_child(world); current_scene=world
 for id in [1,guest]:
  var rider=fx.Human.new(); rider.name=str(id); world.players.add_child(rider); rider.set_multiplayer_authority(id); rider._build_visual()
 var floor_body:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(5000,1,5000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var local: Node3D=world.players.get_node(gid)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":gid}]
 if role=="host":
  party.set_profile("1","Host Racer",{});party.choose_loadout(world.players.get_node("1"),{"vehicle":"cart"});mark("host_ready")
  await wait_mark("guest_profile")
  check(await until(func():return party.loadouts.get(gid,{}).get("vehicle","")=="longboard" and party._profile_choices.get(gid,{}).get("name","")=="Zoë🐸 Racer"),"guest profile and vehicle RPC arrive")
  check(party.loadouts["1"].vehicle=="cart","guest vehicle cannot overwrite host selection")
  check(party.start_round("greenville_race","unity",{"format":"racing","participants":crew}),"host starts three-race series")
  freeze();party.state.circuit_paused=true;party._publish()
 else:
  await wait_mark("host_ready")
  check(not party.set_profile("1","Stolen host",{}),"guest cannot rename another rider")
  party.set_profile(gid,"Zoë🐸 Racer",{"gear":{"costume":"party_costume_frog"}})
  party.choose_loadout(local,{"vehicle":"longboard"});mark("guest_profile")
 var expected: Dictionary={"1":0,gid:0}
 for index in 3:
  var tag: String="race"+str(index)
  if role=="host":
   freeze();check(party.state.course==COURSES85[index] and party.state.stage_number==index+1,"host exact series course "+str(index+1))
   check(party.state.config.format=="racing" and party.state.config.playlist.size()==3,"series always has exactly three races")
   check(party.state.roster["1"].tuning.vehicle=="cart" and party.state.roster[gid].tuning.vehicle=="longboard","owned vehicles persist into stage "+str(index+1))
   check(party.state.roster[gid].name=="Zoë🐸 Racer","chosen Unicode name persists")
   await wait_mark(tag+"_countdown")
   party.state.phase="playing";party.state.circuit_paused=true;party._clock=10.0
   # b93 crates hold Bubble, Trail Popper and Jetpack (racing_items.NAMES); the b85 Tailwind is gone. The guest's
   # owned item is a Bubble (shield + bubble_until), the host keeps its own Bubble unspent.
   party.state.roster[gid].item="bubble";party.state.roster[gid].ready=0.0;party.state.roster[gid].shield=0.0;party.state.roster["1"].item="bubble"
   party._publish();await wait_mark(tag+"_paused");await create_timer(.1).timeout
   check(party.state.roster[gid].item=="bubble" and party.state.roster["1"].item=="bubble","pause rejects owned and spoofed item RPC")
   party.state.circuit_paused=false;party._publish();await wait_mark(tag+"_invalid");await create_timer(.1).timeout
   check(party.state.roster[gid].item=="bubble" and party.state.roster["1"].item=="bubble","owner, stale-round and nonfinite aim guards preserve items")
   mark(tag+"_valid_go");await wait_mark(tag+"_valid")
   check(await until(func():return party.state.roster[gid].item==""),"real owned item RPC is accepted")
   check(party.state.roster["1"].item=="bubble" and party.state.roster[gid].shield>=3.0 and float(party.state.roster[gid].race.get("bubble_until",0))>float(party.state.elapsed) and party.state.roster[gid].race.item_seq==1,"only sender spends one item and receives its Bubble")
   if index==1:
    party._publish();await wait_mark(tag+"_reconstructed")
   var host_time:=40.0 if index==0 else 38.0 if index==1 else 44.0
   var guest_time:=40.0 if index==0 else 42.0 if index==1 else 39.0
   party.state.roster["1"].finish=host_time;party.state.roster[gid].finish=guest_time
   var hp:=12 if index<2 else 9;var gp:=9 if index==1 else 12
   expected["1"]+=hp;expected[gid]+=gp
   party._finish();party._publish()
   check(party.scores==expected and party.state.race_series.totals==expected and party.state.race_series.events.size()==index+1,"host awards exact cumulative race points once")
   var before: Dictionary=party.scores.duplicate();party._finish()
   check(party.scores==before and party.state.race_series.events.size()==index+1,"repeated finish cannot duplicate race points")
   await wait_mark(tag+"_results")
   if index<2:check(party.advance_stage(),"host advances to next exact course");freeze();party.state.circuit_paused=true;party._publish()
  else:
   check(await until(func():return party.state.get("kind","")=="greenville_race" and party.state.get("phase","")=="countdown" and int(party.state.stage_number)==index+1),"guest receives course countdown "+str(index+1));freeze()
   check(party.state.course==COURSES85[index] and party.state.race_series.events.size()==index,"guest sees matching course and prior ledger")
   check(party.state.roster["1"].tuning.vehicle=="cart" and party.state.roster[gid].tuning.vehicle=="longboard","guest sees each owned vehicle")
   check(party._game_module().points==party.state.racing.gates and party.state.racing.gates.size()>=8,"guest reconstructs exact host Vector3 route gates")
   check(local.party_stats.race_vehicle=="longboard","guest actual rider uses chosen race handling")
   mark(tag+"_countdown")
   check(await until(func():return party.state.phase=="playing" and party.state.get("circuit_paused",false)),"guest sees paused racing")
   var rid: int=party.state.round
   party.round_action_up.rpc_id(1,gid,"use",rid,Vector3.FORWARD);party.round_action_up.rpc_id(1,"1","use",rid,Vector3.FORWARD);mark(tag+"_paused")
   check(await until(func():return not party.state.circuit_paused),"guest sees resumed racing")
   party.round_action_up.rpc_id(1,"1","use",rid,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,gid,"use",rid-1,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,gid,"use",rid,Vector3(NAN,0,0));mark(tag+"_invalid")
   await wait_mark(tag+"_valid_go")
   party.round_action_up.rpc_id(1,gid,"use",rid,Vector3.FORWARD);party.round_action_up.rpc_id(1,gid,"use",rid,Vector3.FORWARD);mark(tag+"_valid")
   if index==1:
    check(await until(func():return party.state.roster[gid].item==""),"spent item snapshot arrives")
    var prior: Dictionary=party.state.race_series.duplicate(true)
    party.stop_round();party.request_state.rpc_id(1)
    check(await until(func():return party.state.get("phase","")=="playing" and party.state.get("course","")=="downtown"),"late guest rebuild receives running downtown race")
    freeze();check(party.state.race_series==prior,"late rebuild preserves prior race totals and names");mark(tag+"_reconstructed")
   check(await until(func():return party.state.get("phase","")=="results" and party.state.race_series.events.size()==index+1),"race result and points replicate")
   expected["1"]+=12 if index<2 else 9;expected[gid]+=9 if index==1 else 12
   check(party.scores==expected and party.state.race_series.totals==expected,"guest cumulative points agree with host")
   check(not party.advance_stage(),"guest cannot advance host series");mark(tag+"_results")
 if role=="host":
  check(party.scores=={"1":33,gid:33} and party.state.cup_complete,"three races produce deliberate tied final total")
  check(party._result_place(0)==1 and party._result_place(1)==1 and "2 champions" in party.result_headline(),"both tied racers are displayed as champions")
  await wait_mark("guest_tamper");party._publish();await wait_mark("restored")
  check(party.scores==expected,"guest cannot author host totals")
  check(party.rematch(),"host can rematch racing series");freeze();party._publish();await wait_mark("rematch")
  check(party.scores.is_empty() and party.state.race_series.events.is_empty(),"rematch clears cumulative race scores")
  party.stop_round();await wait_mark("stopped")
 else:
  check(party.scores=={"1":33,gid:33} and party.state.cup_complete and "2 champions" in party.result_headline(),"guest sees exact tied three-race champions")
  var final: Dictionary=party.scores.duplicate();party.scores[gid]=999;party._finish()
  check(not party.start_round("greenville_race","unity",{"format":"racing"}),"guest cannot replace series")
  mark("guest_tamper");party.request_state.rpc_id(1)
  check(await until(func():return party.scores==final),"host snapshot repairs local score tampering");mark("restored")
  check(await until(func():return party.state.phase=="countdown" and party.state.stage_number==1 and party.state.race_series.events.is_empty()),"guest sees fresh racing rematch");freeze()
  check(party.scores.is_empty() and party.state.course=="unity","guest rematch resets score and first course");mark("rematch")
  check(await until(func():return party.state.is_empty()),"stop clears racing peer state");mark("stopped")
 # The b85 rooftop Bounce Blasters foam-dart half (platform_climb + flight_shot_up / projectiles) was removed with
 # that game in b93; Bounce Bump over ENet is check_b88_competition_net.py --suite=bounce / check_b91_bounce_net.py.
 await create_timer(.15).timeout
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("PARTY_NET85_RESULT ",role," failures=",failures);quit(failures)

