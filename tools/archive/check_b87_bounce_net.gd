extends "res://../tools/check_b81_party_net.gd"
# ARCHIVED b93: Bounce Bump has no blaster since b88 (Use = Return; darts, balloons and AIR TAG scoring removed); see check_b88_competition_net.py --suite=bounce (check_b88_bounce_net.gd), check_b91_bounce_net.py
var raw:=Vector3(.8,.35,-.45).normalized()
func check(value: bool,label: String):
 print("BOUNCE87_NET ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 check((peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port))==OK,"real ENet socket opens")
 get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two real peers connect")
 var gid:=str(get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id())
 var fx=load("res://../tools/party_bots_fixture.gd");var world:=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world
 for id: String in ["1",gid]:
  var actor=fx.Human.new();actor.name=id;actor.set_multiplayer_authority(int(id));world.players.add_child(actor);actor._build_visual()
  actor.cam=Camera3D.new();actor.add_child(actor.cam);actor.cam.global_basis=Basis.looking_at(raw)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 mark(role+"_ready");await barrier("guest_ready" if role=="host" else "host_ready")
 if role=="host":
  check(party.start_round("platform_climb","downtown",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"human","id":gid}]}),"host starts authoritative Bounce")
  freeze();party.state.phase="playing";party.state.elapsed=20;party._clock=20;party._prepare();party._publish()
 else:check(await until(func():return party.state.get("phase","")=="playing"),"guest receives active Bounce");freeze()
 var game: RefCounted=party._game_module();var at:=Vector3(game.center().x,game.floor_y+6,game.center().y)
 for id: String in ["1",gid]:world.players.get_node(id).position=at+Vector3(0,0,15 if id=="1" else 0);world.players.get_node(id).velocity=Vector3.ZERO
 if role=="host":game.targets=[]
 for index in 2:
  var tag:="aim"+str(index)
  if role=="host":
   party.set_camera_view("shared" if index==0 else "split");party.state.roster["1"].shield=3;party.state.roster[gid].ready=0;party._clock+=1;party.projectiles.clear();party._publish();mark(tag+"_go")
   await barrier(tag+"_sent")
   check(await until(func():return party.projectiles.size()==1),tag+" actual firing-device RPC creates one owned projectile")
   check(party.projectiles[0].owner==gid and (party.projectiles[0].vel as Vector3).is_equal_approx(raw*27),tag+" crossed host preference preserves exact pitched guest camera vector")
   check(int(party.state.roster["1"].points)==0,tag+" spoofed actor input never scores for host")
   party._publish();mark(tag+"_seen")
  else:
   await barrier(tag+"_go");party.set_camera_view("split" if index==0 else "shared");party._arena_camera.sync()
   var actor: Node3D=world.me();actor.cam.global_basis=Basis.looking_at(raw)
   check(not party._arena_camera.enabled(),tag+" firing device actually uses its own follow camera")
   party.round_action_up.rpc_id(1,"1","use",party.state.round,raw)
   party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3(NAN,0,0))
   party.rider_action(actor,"use");party.rider_action(actor,"use");mark(tag+"_sent");await barrier(tag+"_seen")
 if role=="host":
  party.projectiles.clear();party._clock+=1;party.state.roster[gid].ready=0;party.state.roster["1"].shield=0
  world.players.get_node("1").position=at+raw*6;party._publish();mark("tag_go");await barrier("tag_sent")
  check(await until(func():return party.projectiles.size()==1),"one real guest air shot arrives")
  check(party.projectiles[0].airborne,"host determines airborne eligibility from actor position")
  party._projectile_tick(.3,party._riders());party._publish()
  check(party.state.roster[gid].points==2 and party.state.roster[gid].bounce_notice.text=="+2 AIR TAG" and party.state.roster["1"].hits==1,"real remote collision awards exact points and bounded notice to its owner")
  check(game.team_score(party.team_of(gid))==2 and game.team_score(party.team_of("1"))==0,"remote award reaches exactly the owning team total")
  mark("tag_published");await barrier("tag_received")
  party.state.elapsed+=1.31;party._publish();mark("expired");await barrier("expired_received")
 else:
  await barrier("tag_go");world.me().cam.global_basis=Basis.looking_at(raw);party.rider_action(world.me(),"use");mark("tag_sent");await barrier("tag_published")
  check(await until(func():return int(party.state.roster[gid].points)==2 and party.state.roster[gid].get("bounce_notice",{}).get("text","")=="+2 AIR TAG"),"authoritative owner points and exact notice replicate to guest")
  check("+2 AIR TAG" in game.status(gid) and game.team_score(party.team_of(gid))==2,"guest status and team total agree with authoritative remote hit")
  var before: Dictionary=party.state.roster.duplicate(true)
  check(not game.award(gid,true,"balloon") and party.state.roster==before,"guest cannot manufacture a score or notice locally")
  mark("tag_received");await barrier("expired")
  check(await until(func():return "AIR TAG" not in game.status(gid)),"authoritative gameplay time expires remote notice")
  mark("expired_received")
 if role=="host":party.stop_round()
 else:check(await until(func():return party.state.is_empty()),"host stop reaches guest before transport teardown")
 mark(role+"_done");await barrier("guest_done" if role=="host" else "host_done")
 world.free();get_multiplayer().multiplayer_peer=null;peer.close();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("BOUNCE87_NET_RESULT ",role," failures=",failures);quit(1 if failures else 0)
