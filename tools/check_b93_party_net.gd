extends "res://../tools/check_b81_party_net.gd"
# b93 two-peer ENet coverage for guest input into the new mechanics: a guest's
# Dive (validated round_action_up) slide-tackles the host carrier in Soccer and
# STOMPs a Bounce Bump pad; golden-goal, tackle, stomp and Downtown ping
# counters replicate to the guest for its own comic presentation.
#   python3 tools/check_b93_party_net.py
func check(value: bool,label: String):
 print("PARTY_NET93 ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func dive(id: String,aim:=Vector3.RIGHT):party.round_action_up.rpc_id(1,id,"dive",int(party.state.round),aim)
func start(kind: String,course: String,crew: Array,tag: String):
 if role=="host":
  await barrier(tag+"_guest_ready")
  check(party.start_round(kind,course,{"format":"practice","participants":crew}),"host starts "+kind)
  freeze();party.state.phase="playing";party.state.elapsed=10;party._clock=10;party._prepare();party._publish();mark(tag+"_started")
 else:
  mark(tag+"_guest_ready");await barrier(tag+"_started")
  check(await until(func():return party.state.get("kind","")==kind and party.state.get("phase","")=="playing"),"guest receives playing "+kind);freeze()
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
 # --- Soccer: guest slide tackle on the host's carrier ---
 await start("soccer","unity",crew,"soccer")
 var game: RefCounted=party._game_module();var own: Node3D=world.me();var host_rider: Node3D=world.players.get_node("1")
 if role=="guest":
  check(game.team_of(gid)!=game.team_of("1"),"guest and host are on opposite teams")
  own.global_position=game.ball_start()+Vector3(2.0,-1.0,0);own.rotation.y=PI/2;mark("guest_placed")
  await barrier("carrier_ready")
  dive("1");dive(gid,Vector3(NAN,0,0));party.round_action_up.rpc_id(1,gid,"dive",int(party.state.round)-1,Vector3.RIGHT);mark("bad_dives")
  await barrier("bad_checked");dive(gid);mark("dived")
  check(await until(func():return int(party.state.get("team_game",{}).get("tackle_seq",0))==1),"guest sees exactly one tackle counter")
  var fx_node: Node=party._world.get_node_or_null("SoccerFX")
  check(is_instance_valid(fx_node),"guest builds its own soccer comic observer")
  check(await until(func():return bool(party.state.team_game.get("overtime",false))),"guest receives golden-goal overtime")
  mark("soccer_seen")
 else:
  await barrier("guest_placed")
  var target: Vector3=game.ball_start()+Vector3(2.0,-1.0,0)
  check(await until(func():return world.players.get_node(gid).global_position.distance_to(target)<.3),"guest owned movement reaches the host")
  party.toybox().reset_prop(game.BALL_ID,game.ball_start());host_rider.global_position=game.ball_start()+Vector3(.9,-1.0,0);party.state.team_game.reset=0;mark("carrier_ready")
  await barrier("bad_dives");await create_timer(.25).timeout
  check(float(party.state.roster[gid].get("dive_ready",0))<=party._clock and float(party.state.roster["1"].get("dive_ready",0))<=party._clock,"spoofed, malformed and stale dives are rejected")
  mark("bad_checked");await barrier("dived")
  check(await until(func():return float(party.state.roster[gid].get("dive_ready",0))>party._clock),"the guest's own dive is accepted by the host")
  var actor: Node3D=world.players.get_node(gid);actor.global_position=host_rider.global_position+Vector3(.9,0,0)
  # The ball has been simulated since carrier_ready; on a loaded machine physics catches up more steps and it can
  # roll off the carrier. Put it back at the carrier's feet so this asserts the dive resolution, not ball drift.
  party.toybox().reset_prop(game.BALL_ID,game.ball_start())
  game.plays.tackle_tick(party._riders())
  check(int(party.state.team_game.tackle_seq)==1 and int(party.state.roster[gid].tackles)==1,"host resolves the guest's dive as a tackle on the carrier")
  party.state.team_game.scores=[1,1];party.state.remaining=0;game.tick(.016,party._riders());party._clock_expired(game);party._publish()
  await barrier("soccer_seen");party.stop_round()
 # --- Bounce Bump: guest STOMP ---
 await start("platform_climb","unity",crew,"bounce")
 game=party._game_module()
 if role=="guest":
  own=world.me();own.global_position=game.pads[0].at+Vector3(0,3,0);mark("over_pad")
  await barrier("pad_ready");dive(gid);mark("bounce_dived")
  check(await until(func():return int(party.state.get("arcade",{}).get("stomp_seq",0))==1),"guest sees the stomp counter it caused")
  mark("bounce_seen")
 else:
  await barrier("over_pad")
  for row in party.state.roster.values():row.shield=0
  host_rider.global_position=game.pads[0].at+Vector3(2.5,.6,0);party.state.arcade.goal_ready=999.0;mark("pad_ready")
  await barrier("bounce_dived")
  check(await until(func():return float(party.state.roster[gid].get("dive_ready",0))>party._clock),"guest dive reaches Bounce Bump")
  var actor: Node3D=world.players.get_node(gid);actor.global_position=game.pads[0].at+Vector3(0,.1,0);actor.velocity=Vector3(0,-6,0)
  game._bounce_ready.clear();party._clock+=.02;party.state.elapsed+=.02;game.tick(.02,party._riders())
  check(int(party.state.arcade.get("stomp_seq",0))==1 and str(party.state.roster["1"].bounce_last_hit)==gid,"host resolves the guest's landing dive as a stomp on its rider")
  party._publish();await barrier("bounce_seen");party.stop_round()
 # --- Downtown After Dark (separate screens): pings replicate ---
 await start("manhunt","downtown",crew,"downtown")
 game=party._game_module()
 if role=="guest":
  check(not game.pursuit_mode(),"online play keeps hidden-searching rules")
  check(await until(func():return int(party.state.playground.get("ping_seq",0))>=1 and not party.state.playground.get("pings",[]).is_empty()),"guest receives the hider ping")
  mark("ping_seen")
 else:
  party.state.playground.headstart=0;party.state.playground.ping_left=.01
  game.tick(.05,party._riders());party._publish()
  check(int(party.state.playground.get("ping_seq",0))==1,"host pings the hider")
  await barrier("ping_seen");party.stop_round();mark("all_done")
 if role=="guest":await barrier("all_done")
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("PARTY_NET93_RESULT ",role," failures=",failures);quit(failures)
