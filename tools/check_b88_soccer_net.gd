extends "res://../tools/check_b81_party_net.gd"
# SRS-CHECK: peer - run by tools/check_b88_competition_net.py --suite=soccer
func check(value: bool,label: String):
 print("SOCCER_NET88 ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func send(id: String,action: String,round_delta:=0,aim:=Vector3.RIGHT):
 party.round_action_up.rpc_id(1,id,action,int(party.state.round)+round_delta,aim)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two real peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();var gid:=str(guest)
 var world:=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world
 var fx: Script=load("res://../tools/party_bots_fixture.gd")
 for id: int in [1,guest]:
  var rider: Node3D=fx.Human.new();rider.name=str(id);world.players.add_child(rider);rider.set_multiplayer_authority(id);rider._build_visual()
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(5000,1,5000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":gid}]
 if role=="host":
  mark("host_ready");await barrier("guest_ready")
  check(party.start_round("soccer","unity",{"format":"practice","participants":crew}),"host creates Soccer")
  freeze();party.state.phase="playing";party.state.elapsed=10;party._clock=10;party._prepare();party._publish()
 else:
  await barrier("host_ready");mark("guest_ready")
  check(await until(func():return party.state.get("phase","")=="playing"),"guest receives playing Soccer");freeze()
 var game: RefCounted=party._game_module();var own: Node3D=world.me()
 if role=="guest":
  own.position=game.floor_at(game.center())+Vector3(-2,0,0);own.rotation.y=-PI/2
  send("1","use");send(gid,"use",-1);send(gid,"use",0,Vector3(NAN,0,0));send(gid,"use");send(gid,"use");mark("pressed")
  await barrier("charged")
  check(await until(func():return game.charge_info(gid).active and game.charge_info("1").active),"both independent charge states replicate")
  send("1","use_cancel");send(gid,"use_cancel",-1);mark("bad_cancel")
  await barrier("cancel_go");send(gid,"use_cancel");mark("canceled")
  await barrier("cancel_done")
  check(await until(func():return not game.charge_info(gid).active and game.charge_info("1").active),"cancel snapshot clears only the guest's held kick")
  send(gid,"use_release");mark("late_release")
  await barrier("new_press");send(gid,"use");mark("second_press")
  await barrier("held")
  check(await until(func():return float(party.state.elapsed)>=12.7 and game.charge_info(gid).active),"guest receives held charge before releasing")
  send(gid,"use_release");send(gid,"use_release");mark("released")
  await barrier("contact")
  check(await until(func():return party.state.roster[gid].kick_seq==1 and party.state.team_game.kick_seq==1),"one real charged contact and sound event replicate")
  mark("contact_seen")
  await barrier("paused_cancel")
  check(await until(func():return party.state.circuit_paused and game.charge_info(gid).active),"guest sees paused held input")
  send(gid,"use_cancel");mark("paused_canceled")
  await barrier("pause_done")
 else:
  await barrier("pressed")
  check(await until(func():return game.charge_info(gid).active),"owned use RPC begins a host charge")
  check(not game.charge_info("1").active and party.state.roster[gid].kick_seq==0,"spoofed stale and malformed presses cannot charge host or kick early")
  game.action("1","use");party._publish();mark("charged");await barrier("bad_cancel");await create_timer(.12).timeout
  check(game.charge_info("1").active and game.charge_info(gid).active,"spoofed and stale cancel cannot stop either current charge")
  mark("cancel_go");await barrier("canceled")
  check(await until(func():return not game.charge_info(gid).active),"owned cancel clears charge at authority")
  check(game.charge_info("1").active,"guest local modal preserves host charge")
  party._publish();mark("cancel_done");await barrier("late_release");await create_timer(.12).timeout
  check(party.state.roster[gid].kick_seq==0,"release after modal cancel remains inert")
  game.cancel_charges();party.state.elapsed=12;party._clock=12;party._publish();mark("new_press");await barrier("second_press")
  check(await until(func():return game.charge_info(gid).active),"a fresh owned press works after cancellation")
  party.state.elapsed=12.7;party._clock=12.7;party._publish();mark("held");await barrier("released")
  check(await until(func():return party.state.roster[gid].kick_seq==1),"one release starts one kick despite duplicate RPC")
  check(party.state.roster[gid].kick_power>.8 and party.state.roster[gid].kick_power<1 and party.state.roster["1"].kick_seq==0,"host bounds charge duration and preserves opponent rig")
  check(await until(func():return world.players.get_node(gid).position.distance_to(game.floor_at(game.center())+Vector3(-2,0,0))<.25),"actual guest movement reaches the host toe-contact position")
  party.toybox().reset_prop(game.BALL_ID,game.ball_start());party.state.elapsed+=game.KICK.CONTACT+.002
  game._kick_tick(gid,world.players.get_node(gid));await physics_frame;await physics_frame
  check(party.state.team_game.kick_seq==1 and game.soccer_body().linear_velocity.length()>20,"host real foot contact accelerates authoritative rigid ball")
  party._publish();mark("contact");await barrier("contact_seen")
  party.state.elapsed=15;party._clock=15;party.state.roster[gid].ready=0;game.action(gid,"use");party.state.circuit_paused=true;party._publish();mark("paused_cancel");await barrier("paused_canceled")
  check(await until(func():return not game.charge_info(gid).active),"owner cancellation remains accepted while the host simulation is paused")
  party._publish();mark("pause_done")
 # Separate displays retain hiding rather than accidentally adopting couch chase.
 if role=="host":
  await barrier("soccer_done");party.stop_round();check(party.start_round("manhunt","downtown",{"format":"practice","participants":crew}),"host starts separate-screen Manhunt")
  freeze();party._publish();check(not party._game_module().pursuit_mode(),"remote-only game retains hidden pursuit rules");await barrier("online_seen");party.stop_round();await barrier("stopped")
 else:
  mark("soccer_done");check(await until(func():return party.state.get("kind","")=="manhunt"),"guest receives downtown hide-and-seek")
  freeze();check(not party._game_module().pursuit_mode(),"guest agrees separate-screen mode has no public refuge scoring");mark("online_seen")
  check(await until(func():return party.state.is_empty()),"stop clears both modes");mark("stopped")
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("SOCCER_NET88_RESULT ",role," failures=",failures);quit(failures)
