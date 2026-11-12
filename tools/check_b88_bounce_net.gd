extends "res://../tools/check_b81_party_net.gd"
# SRS-CHECK: peer - run by tools/check_b88_competition_net.py --suite=bounce
# Two actual ENet peers: the host detects spatial contact, each player owns
# capsule movement, and reliable effects/snapshots carry recovery and scoring.
func check(value: bool,label: String):
 print("BOUNCE_NET88 ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new();var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"actual peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();var gid:=str(guest)
 var world:=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world;var fx: Script=load("res://../tools/party_bots_fixture.gd")
 for id: int in [1,guest]:
  var actor: Node3D=fx.Human.new();actor.name=str(id);world.players.add_child(actor);actor.set_multiplayer_authority(id)
  actor.cam=Camera3D.new();actor.add_child(actor.cam)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":gid}]
 if role=="host":
  mark("host_ready");await barrier("guest_ready")
  check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"host prepares online Bounce Bump")
  freeze();party.state.phase="playing";party.state.elapsed=10;party._clock=20;party._prepare()
  for row: Dictionary in party.state.roster.values():row.shield=0
  var game: RefCounted=party._game_module();world.me().position=game.pads[0].at+Vector3.UP*8;world.me().velocity=Vector3.ZERO
  party.state.arcade.goal_ready=999.0;party._publish();mark("playing")
 else:
  await barrier("host_ready");mark("guest_ready");await barrier("playing")
  check(await until(func():return party.state.get("phase","")=="playing"),"guest receives active Bounce Bump");freeze()
 var game: RefCounted=party._game_module();var own: Node3D=world.me();var center: Vector3=game.pads[0].at+Vector3.UP*8
 var other: Node3D=world.players.get_node(gid if role=="host" else "1")
 if role=="guest":
  check(await until(func():return other.position.distance_to(center)<.05),"real Sync places the host capsule")
  own.position=center-Vector3.RIGHT*3;own.velocity=Vector3.ZERO;own.reset_party_bounce();mark("positioned")
  await barrier("approach_go")
  own.position=center-Vector3.RIGHT*1.1;own.velocity=Vector3.RIGHT*12
  # RPC input is not a scoring source; all of these must remain inert.
  party.round_action_up.rpc_id(1,"1","use",party.state.round,Vector3.RIGHT)
  party.round_action_up.rpc_id(1,gid,"use",party.state.round-1,Vector3.RIGHT)
  party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3(NAN,0,0))
  party.rider_action(own,"use");mark("approached")
  check(await until(func():return own._contact_push.x< -1),"host contact produces recoil on the owning guest")
  await barrier("hit")
  check(await until(func():return party.state.roster[gid].points==1 and party.state.arcade.bump_seq==1),"the authoritative body contact and point replicate")
  check(other._contact_push==Vector2.ZERO and other.velocity==Vector3.ZERO,"guest never simulates the remote host impulse")
  var snapshot: Dictionary=party.state.duplicate(true)
  check(not game.award(gid,2,"AIR BUMP"),"guest cannot author points")
  game.tick(.1,party._riders());check(party.state==snapshot,"guest tick cannot author contact or gold state")
  mark("hit_seen");await barrier("pause")
  check(await until(func():return party.state.circuit_paused),"paused state reaches guest")
  party.rider_action(own,"dive");party.rider_action(own,"use");mark("pause_input");await barrier("resume")
  check(await until(func():return not party.state.circuit_paused),"host resumes")
  own.position=Vector3(center.x,game.floor_y-8,center.z);own._dive_t=.5;mark("fell")
  check(await until(func():return own.position.y>game.floor_y and own._dive_t==0),"owner receives quick fall recovery and clears dive")
  await barrier("returned")
  check(await until(func():return party.state.roster[gid].shield>1 and party.state.arcade.ringout_seq==1),"return protection and one fall replicate")
  check(not party.state.roster[gid].eliminated and own._contact_push==Vector2.ZERO,"return remains playable without leftover impulse")
  mark("return_seen");await barrier("gold_go")
  own.position=game.pads[0].at+Vector3.UP*.2;own.velocity=Vector3.DOWN;mark("landed")
  check(await until(func():return own.velocity.y>=19),"automatic trampoline launch moves the actual owner")
  check(await until(func():return party.state.arcade.goal_pad==0 and party.state.roster[gid].points==2 and party.state.arcade.goal_claims.has(gid)),"gold landing and personal claim replicate while the pad stays contested")
  mark("gold_seen")
  await barrier("gold_closed")
  check(await until(func():return party.state.arcade.goal_pad==1 and party.state.arcade.goal_claims.is_empty()),"authoritative contest timeout and new destination replicate")
  mark("window_seen")
 else:
  await barrier("positioned")
  check(await until(func():return other.position.distance_to(center-Vector3.RIGHT*3)<.05),"real guest Sync settles the starting point")
  game._bumps.reset();game.tick(.02,party._riders());mark("approach_go");await barrier("approached")
  check(await until(func():return other.position.distance_to(center-Vector3.RIGHT*1.1)<.05),"real guest Sync carries the approach")
  party.state.elapsed+=.15;party._clock+=.15;game.tick(.15,party._riders())
  check(party.state.roster[gid].points==1 and own._contact_push.x>1 and own.velocity.x>6,"host infers remote approach and receives a real body impulse")
  check(other._contact_push==Vector2.ZERO and other.velocity==Vector3.ZERO,"host never simulates the remote guest impulse")
  check(party.projectiles.is_empty(),"spoofed stale malformed and fire input cannot create a weapon")
  party._publish();mark("hit");await barrier("hit_seen")
  var score: int=party.state.roster[gid].points;party.state.circuit_paused=true;party._publish();mark("pause");await barrier("pause_input")
  await create_timer(.12).timeout;game.tick(.1,party._riders())
  check(party.state.roster[gid].points==score and other._dive_t==0 and own._dive_t==0,"paused input and overlap cannot move or score")
  party.state.circuit_paused=false;party._publish();mark("resume");await barrier("fell")
  check(await until(func():return other.position.y<game.floor_y-7),"host receives the owner's real fall")
  party.state.elapsed+=.2;party._clock+=.2;game.tick(.2,party._riders());party._publish();mark("returned");await barrier("return_seen")
  check(await until(func():return other.position.y>game.floor_y),"recovered owner position returns through Sync")
  check(party.state.arcade.ringout_seq==1 and party.state.roster[gid].points==score,"uncredited fall cannot manufacture a ring-out point")
  own.position=center+Vector3.RIGHT*20;own.velocity=Vector3.ZERO;party.state.roster[gid].shield=0;party.state.arcade.goal_ready=0;game._bounce_ready.clear();party._publish();mark("gold_go");await barrier("landed")
  check(await until(func():return other.position.distance_to(game.pads[0].at+Vector3.UP*.2)<.05),"owner physically reaches the gold membrane")
  party.state.elapsed+=1;party._clock+=1;game.tick(1,party._riders());party._publish()
  check(party.state.arcade.goal_pad==0 and party.state.arcade.goal_claims.has(gid) and party.state.roster[gid].points==2 and other.velocity==Vector3.ZERO,"host awards gold and starts a contest without moving remote velocity")
  await barrier("gold_seen")
  party.state.elapsed+=4.1;party._clock+=4.1;game.tick(.01,party._riders());party._publish();mark("gold_closed")
  await barrier("window_seen")
 if role=="host":await barrier("guest_done");party.stop_round();await barrier("stopped")
 else:
  own.party_bump(Vector2.RIGHT*9,3);mark("guest_done")
  check(await until(func():return party.state.is_empty()),"stop clears replicated Bounce state")
  check(own.party_stats.is_empty() and not own.has_node("PartyBounceBumper") and own._contact_push==Vector2.ZERO and not own._bounce_air_control,"online teardown removes models, movement rules and live impulse");mark("stopped")
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("BOUNCE_NET88_RESULT ",role," failures=",failures);quit(failures)
