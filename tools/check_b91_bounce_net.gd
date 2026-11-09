extends "res://../tools/check_b81_party_net.gd"
# Actual reliable fall/return effects and movement snapshots between two peers.
func check(value: bool,label: String):
 print("BOUNCE91_NET ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new();var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"actual peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();var gid:=str(guest)
 var world:=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world
 var fx: Script=load("res://../tools/party_bots_fixture.gd")
 for id: int in [1,guest]:
  var actor: Node3D=fx.Human.new();actor.name=str(id);world.players.add_child(actor);actor.set_multiplayer_authority(id)
  actor.cam=Camera3D.new();actor.add_child(actor.cam)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 if role=="host":
  mark("host_ready");await barrier("guest_ready")
  check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"human","id":gid}]}),"host starts Bounce")
  freeze();party.state.phase="playing";party.state.elapsed=10;party._clock=20;party._prepare();party._publish();mark("playing")
 else:
  await barrier("host_ready");mark("guest_ready");await barrier("playing")
  check(await until(func():return party.state.get("phase","")=="playing"),"guest receives active round");freeze()
 var game: RefCounted=party._game_module();var own: Node3D=world.me();var falling: Node3D=world.players.get_node(gid)
 # Let the initial ON_CHANGE appearance/mode snapshot settle before retaining
 # a rig reference; Human deliberately skips the normal per-frame rebuild sync.
 await create_timer(.4).timeout
 for actor in world.players.get_children():
  actor._build_visual();game.prepare_rider(actor,party.state.roster[party._id(actor)])
  load("res://party/physical_ragdoll.gd").sync(actor)
  # Disable automatic local fall detection so only the real RPC can satisfy
  # the visual assertion. The rig, bodies and owned capsule stay production.
  load("res://party/physical_ragdoll.gd").find_pose(actor).set_physics_process(false)
 var pose: Node=load("res://party/physical_ragdoll.gd").find_pose(falling)
 if role=="guest":
  mark("guest_rig");await barrier("host_rig")
  own.position=game.pads[0].at+Vector3(22,-2,0);own.velocity=Vector3(4,-12,0);own.motion_hint=Vector2(-12,0);own.party_locked=false
  var at:=own.position;var velocity: Vector3=own.velocity;mark("edge")
  check(await until(func():return pose.state=="fall"),"reliable host effect loosens the owner's existing physical rig")
  check(own.position==at and own.velocity==velocity and not own.party_locked,"received fall presentation cannot move or lock the owner")
  check(await until(func():return party.state.roster[gid].get("bounce_falling",false)),"fall marker replicates without premature ring-out credit")
  check(party.state.arcade.ringout_seq==0 and party.state.roster[gid].points==0,"a recoverable drop has no ring-out score or sound event")
  mark("fall_seen");await barrier("drop_go")
  own.position.y=game.floor_y-8;mark("dropped")
  check(await until(func():return own.position.y>game.floor_y and pose.state=="upright"),"owner receives immediate return and cleared physical fall")
  check(await until(func():return party.state.arcade.ringout_seq==1 and party.state.roster[gid].shield>=1.3),"exactly one fall and existing return protection replicate")
  mark("return_seen");await barrier("stop")
  check(await until(func():return party.state.is_empty()),"round stop reaches the guest")
  check(own.party_stats.is_empty(),"guest returns to ordinary movement rules");mark("guest_done")
 else:
  own.position=game.pads[0].at+Vector3(0,12,0);mark("host_rig");await barrier("guest_rig");await barrier("edge")
  check(await until(func():return falling.position.y<game.floor_y-1 and falling.motion_hint.x< -2),"real Sync delivers remote height and falling motion")
  var at:=falling.position;var velocity: Vector3=falling.velocity
  game.tick(.02,party._riders());party._publish()
  check(pose.state=="fall" and falling.position==at and falling.velocity==velocity,"host presents the remote fall without applying remote capsule physics")
  await barrier("fall_seen");mark("drop_go");await barrier("dropped")
  check(await until(func():return falling.position.y<game.floor_y-7),"confirmed fall crosses the unchanged return threshold")
  party.state.elapsed+=.2;party._clock+=.2;game.tick(.02,party._riders());party._publish()
  check(pose.state=="upright" and falling.velocity==velocity,"reliable return clears the host replica's fall pose too")
  await barrier("return_seen")
  check(await until(func():return falling.position.y>game.floor_y),"only the owner's recovered transform returns through Sync")
  check(party.state.arcade.ringout_seq==1 and party.state.roster[gid].points==0,"an uncredited fall cannot manufacture a point")
  mark("stop");party.stop_round();await barrier("guest_done")
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.1).timeout
 print("BOUNCE91_NET_RESULT ",role," failures=",failures);quit(failures)
