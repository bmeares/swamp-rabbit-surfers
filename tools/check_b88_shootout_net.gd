extends "res://../tools/check_b81_party_net.gd"
# SRS-CHECK: peer - run by tools/check_b88_competition_net.py --suite=shootout
func check(value: bool,label: String,detail: Variant=""):
 print("SHOOTOUT_NET88 ",role," ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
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
  actor.cam=Camera3D.new();actor.add_child(actor.cam);actor._build_visual()
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":gid}]
 if role=="host":
  mark("host_ready");await barrier("guest_ready")
  check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"host prepares online Foam Tag")
  freeze();party.state.phase="playing";party.state.elapsed=10;party._clock=20;party._prepare()
  for row: Dictionary in party.state.roster.values():row.shield=0
  var game: RefCounted=party._game_module();world.me().position=game.floor_at(game.center()+Vector2(-18,-5));world.me().cam.global_basis=Basis.looking_at(Vector3.BACK)
  party._publish();mark("playing")
 else:
  await barrier("host_ready");mark("guest_ready");await barrier("playing")
  check(await until(func():return party.state.get("phase","")=="playing"),"guest receives active Foam Tag");freeze()
 var game: RefCounted=party._game_module();var own: Node3D=world.me()
 if role=="guest":
  check(await until(func():return world.players.get_node("1").position.distance_to(game.floor_at(game.center()+Vector2(-18,-5)))<.2),"real Sync places the target")
  own.position=game.floor_at(game.center()+Vector2(-18,9));own.cam.global_position=own.position+Vector3.UP;own.cam.global_basis=Basis.looking_at(Vector3(.08,0,-1).normalized())
  mark("positioned");await barrier("fire_go")
  var solution: Dictionary=game.local_aim_solution(own);var feedback: Control=party._world.find_child("ShootoutAimFeedback",true,false)
  check(solution.target=="rider:1" and not solution.shared and feedback.entries()[0].solution.target==solution.target and feedback.entries()[0].reticle.is_finite(),"guest bracket uses its actual individual camera despite shared saved preference")
  FileAccess.open(work+"/chosen",FileAccess.WRITE).store_var(solution.aim)
  party.round_action_up.rpc_id(1,"1","use",party.state.round,solution.aim)
  party.round_action_up.rpc_id(1,gid,"use",party.state.round-1,solution.aim)
  party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3(NAN,0,0))
  party.rider_action(own,"use");party.rider_action(own,"use");mark("fired")
  await barrier("hit")
  check(await until(func():return party.state.roster[gid].points==1 and party.state.roster["1"].hits==1),"authoritative ground tag returns to the bracket owner")
  check(float(party.state.roster["1"].get("down_until",0))>float(party.state.elapsed) and float(party.state.roster["1"].shield)>1.5,"guest snapshot shows the host rider down and protected")
  var pose: Node=load("res://party/physical_ragdoll.gd").find_pose(world.players.get_node("1"))
  check(is_instance_valid(pose) and pose.state=="bonk" and absf(float(pose.duration)-game.KNOCKDOWN)<.01,"the knockdown ragdoll plays on the guest's copy of the host rider")
  var presenter: Node=party._world.get_node_or_null("FoamTagFx")
  if presenter:presenter._process(0)
  check(presenter!=null and presenter.last_seq>=1 and int(party.state.shootout.event_seq)>=1,"the guest presents the replicated ZAP event once by its seq")
  mark("hit_seen");await barrier("away_go")
  own.cam.global_basis=Basis.looking_at(Vector3.BACK);solution=game.local_aim_solution(own)
  check(solution.target=="" and solution.aim==Vector3.BACK,"guest camera-away clears indication")
  party.rider_action(own,"use");mark("away_fired");await barrier("away_done")
 else:
  await barrier("positioned")
  check(await until(func():return world.players.get_node(gid).position.distance_to(game.floor_at(game.center()+Vector2(-18,9)))<.2),"real guest Sync settles before the input arrives")
  mark("fire_go")
  await barrier("fired")
  check(await until(func():return party.projectiles.size()==1),"one owner request creates one authoritative dart")
  var chosen: Vector3=FileAccess.open(work+"/chosen",FileAccess.READ).get_var()
  check(party.projectiles[0].owner==gid and (party.projectiles[0].vel as Vector3).normalized().is_equal_approx(chosen),"host preserves exact guest-indicated direction instead of retargeting with its own camera")
  check(party.state.roster[gid].shot_seq==1 and party.state.roster["1"].get("shot_seq",0)==0,"spoof stale malformed and duplicate requests cannot create extra shots")
  check(await until(func():return world.players.get_node(gid).position.distance_to(game.floor_at(game.center()+Vector2(-18,9)))<.2),"actual owned rider position reaches host")
  game.projectile_tick(.7,party._riders())
  check(party.projectiles.is_empty() and party.state.roster[gid].points==1 and party.state.roster["1"].hits==1,"the indicated dart makes a real host-owned swept contact")
  check(world.me().knock_t>1.0 and game.down("1"),"the host's own rider is physically knocked down by the guest's dart",world.me().knock_t)
  party._publish();mark("hit");await barrier("hit_seen")
  party._clock+=1;party.state.elapsed+=2;party.state.roster["1"].shield=0;party._publish();mark("away_go");await barrier("away_fired")
  check(await until(func():return party.projectiles.size()==1),"camera-away shot still fires normally")
  check((party.projectiles[0].vel as Vector3).normalized().is_equal_approx(Vector3.BACK),"host does not snap an away-facing guest shot back toward an opponent")
  mark("away_done")
 if role=="host":await barrier("guest_done");party.stop_round();await barrier("stopped")
 else:mark("guest_done");check(await until(func():return party.state.is_empty()),"stop clears replicated Foam Tag state");mark("stopped")
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("SHOOTOUT_NET88_RESULT ",role," failures=",failures);quit(failures)
