extends SceneTree
# Real event construction, actor rigs, audio observer and loopback ENet snapshots.
var failures:=0
var checks:=0
var ui: Script
var fx: Script
var main: Node
var party: Node
var sound: Node
var audio: Node
const SENTINEL := '{"schema":4,"kind":"soccer","course":"unity","config":{"format":"practice","season":"winter"},"proof":"prepare"}'
const CANCEL_SENTINEL := '{"schema":4,"kind":"soccer","course":"unity","config":{"format":"practice","season":"winter"},"proof":"cancel"}'
func _initialize(): call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;print("PARTY_PREP83 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
 if not ok: failures+=1
func frames(count:=2):
 for index in count: await process_frame
func setup(count: int,name_label:="Main",api: MultiplayerAPI=null):
 var world: Node=ui.World.new();world.name=name_label;root.add_child(world)
 if api: set_multiplayer(api,world.get_path())
 world.coop=ui.LocalViews.new();world.add_child(world.coop)
 var floor_body:=StaticBody3D.new();var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(5000,.4,5000);collision.shape=shape;floor_body.add_child(collision);floor_body.position.y=-.2;world.add_child(floor_body)
 for index in count:
  var actor=fx.Human.new();actor.name="1" if index==0 else "local%d" % (index+1);actor.coop_index=0 if index==0 else index+1
  if api:
   var sync: Node=actor.get_node_or_null("Sync")
   if sync: actor.remove_child(sync);sync.free() # Party RPCs are the protocol under test.
  world.players.add_child(actor);actor.set_multiplayer_authority(1);actor._build_visual();actor.set_physics_process(index!=count-1 or count==1)
  actor.cam=Camera3D.new();actor.add_child(actor.cam)
  if index==0: actor.cam.make_current()
  else: world.coop.members.append({"index":index+1,"device":index,"rider":actor,"appearance":actor.appearance})
 var competition: Node=load("res://../tools/b83_prepared_party_receiver.gd").new();competition.name="Party";competition.main=world;world.party=competition;world.add_child(competition);competition.set_physics_process(false)
 var observer: Node=load("res://party/audio.gd").new();observer.name="PartyAudio";observer.party=competition;competition.add_child(observer)
 await process_frame # Let PartyAudio attach its deferred presentation children before teardown tests.
 return world
func crew_for(world: Node,count:=6) -> Array:
 var crew: Array=[]
 for actor in world.local_riders(): crew.append({"type":"human","id":world.party._id(actor)})
 while crew.size()<count: crew.append({"type":"bot","difficulty":"normal"})
 return crew
func local_case(kind: String,count: int,view: String):
 main=await setup(count);party=main.party;sound=party.get_node("PartyAudio")
 var before: Dictionary={}
 for actor in main.local_riders(): before[actor.get_instance_id()]=actor.is_physics_processing()
 var config_path: String="user://party_config.json"
 FileAccess.open(config_path,FileAccess.WRITE).store_string(SENTINEL)
 var save: Dictionary=main.save.duplicate(true);audio.played.clear()
 var began:=Time.get_ticks_usec()
 var ok: bool=party.prepare_round(kind,"unity",{"format":"practice","arena_camera":view,"participants":crew_for(main)})
 var elapsed:=Time.get_ticks_usec()-began
 var label:=kind+" "+str(count)+"human "+view
 print("PARTY_PREP83_CONSTRUCT ",label," us=",elapsed," rigs=",party._riders().size())
 check(ok and party.preparing_round(),label+" stages the actual first event")
 if not ok: main.free();await frames();return
 var world_id: int=party._world.get_instance_id();var round_id: int=party.state.round
 var rigs: Dictionary={}
 for id in party._riders(): rigs[id]=party._riders()[id].rider_skel.get_instance_id()
 check(party.state.phase=="countdown" and party.state.countdown==3.0 and party.state.elapsed==0.0,label+" stages a fresh clock")
 check(party._riders().values().all(func(actor):return not actor.is_physics_processing()),label+" holds real human and CPU physics")
 check(not sound.is_processing() and party._play_clock.text=="START 3",label+" builds HUD while suppressing the cue observer")
 check(party._world.get_child_count()>0 and is_instance_valid(party._arena_camera),label+" actual arena and view exist before warmup")
 var readable: bool=party._arena_camera.enabled() or not party._arena_camera.fallback_reason.is_empty()
 check(root.get_camera_3d()!=null and (readable if count>1 and view=="shared" else not party._arena_camera.enabled()),label+" selects the actual follow/shared presentation")
 var clock: float=party._clock;var state: Dictionary=party.state.duplicate(true)
 for step in 6:
  party._physics_process(10.0);party._sync_state(10.0);party._publish();party.rider_action(main.me(),"use");party._action("1","dive");party._effect("1","rescue",Vector3(900,900,900),Vector2.ZERO)
 await frames(12)
 check(party.state==state and party._clock==clock,label+" timers, scores, sports counters and actions stay frozen under cover")
 check(audio.played.filter(func(cue):return cue.begins_with("party_")).is_empty(),label+" plays no countdown/gameplay cues during preparation",audio.played)
 check(party.toybox()._bodies.values().all(func(body):return body.freeze),label+" every real event rigid body stays frozen")
 check(FileAccess.get_file_as_string(config_path)==SENTINEL and main.save==save,label+" does not write session settings or Story state before commit")
 check(not party.start_round("soccer","unity",{}),label+" cannot replace a prepared event through another start request")
 check(party.commit_prepared_round() and not party.preparing_round(),label+" commits once")
 check(not party.commit_prepared_round(),label+" rejects a duplicate commit")
 check(party._world.get_instance_id()==world_id and party.state.round==round_id and party._riders().keys().all(func(id):return party._riders()[id].rider_skel.get_instance_id()==rigs[id]),label+" retains the exact warmed arena and rider rigs")
 check(party.state.countdown==3.0 and party.state.elapsed==0.0,label+" begins with all three countdown seconds remaining")
 check(main.local_riders().all(func(actor):return actor.is_physics_processing()==before[actor.get_instance_id()]) and sound.is_processing(),label+" restores every original processing flag")
 await frames(2)
 check(audio.played.count("party_tick")==1,label+" emits exactly the first real countdown cue after commit",audio.played)
 check(FileAccess.get_file_as_string(config_path)!=SENTINEL,label+" saves successful session settings at commit")
 party.stop_round();main.free();await frames(2)
func cancel_case():
 main=await setup(7);party=main.party;sound=party.get_node("PartyAudio")
 var before: Dictionary={}
 for actor in main.local_riders(): before[actor.get_instance_id()]=actor.is_physics_processing()
 sound.set_process(false)
 FileAccess.open("user://party_config.json",FileAccess.WRITE).store_string(CANCEL_SENTINEL)
 check(party.prepare_round("baseball","unity",{"format":"practice","participants":crew_for(main,7)}),"six seats plus outside actor can be prepared")
 check(party._riders().values().all(func(actor):return not actor.is_physics_processing()) and party._waiting.size()==1,"outside/waiting actors cannot move while the cover is held")
 party.cancel_prepared_round()
 check(not party.preparing_round() and party.state.is_empty() and party._prepared_physics.is_empty() and party._prepared_audio.is_empty(),"cancel clears all private preparation and round state")
 check(main.local_riders().all(func(actor):return actor.is_physics_processing()==before[actor.get_instance_id()]) and not sound.is_processing(),"cancel restores mixed human/audio processing flags exactly")
 check(FileAccess.get_file_as_string("user://party_config.json")==CANCEL_SENTINEL,"cancel preserves saved session settings")
 party.scores={"prior_cup":91}
 check(party.prepare_round("platform_climb","unity",{"format":"cup","participants":crew_for(main,7)}) and party.scores=={"prior_cup":91},"Cup preparation preserves previously earned scores until commit")
 party._remove_rider("1")
 check(party.preparing_round() and party.state.phase=="countdown" and party.scores=={"prior_cup":91},"a departure during preparation cannot award a hidden forfeit or change scores")
 check(not party.commit_prepared_round() and not party.preparing_round() and party.state.is_empty() and party.scores=={"prior_cup":91},"a changed roster aborts cleanly at the safe commit point")
 check(not party.prepare_round("retired_event","unity",{} ) and not party.preparing_round(),"failed validation releases the preparation hold")
 check(main.local_riders().all(func(actor):return actor.is_physics_processing()==before[actor.get_instance_id()]),"failed preparation restores original rider processing")
 check(party.prepare_round("soccer","unity",{"format":"practice","participants":crew_for(main,7)}),"scene replacement proof begins with held riders")
 main.remove_child(party)
 check(main.local_riders().all(func(actor):return actor.is_physics_processing()==before[actor.get_instance_id()]),"scene removal releases all held actor physics even without Main's explicit cancel")
 main.add_child(party);party.stop_round() # Normal event cleanup after the exit-hook assertion.
 main.free();await frames(2)
func network_case():
 var server_peer:=ENetMultiplayerPeer.new()
 if not check_server(server_peer): return
 var server:=SceneMultiplayer.new();server.multiplayer_peer=server_peer
 var client_peer:=ENetMultiplayerPeer.new();client_peer.create_client("127.0.0.1",server_peer.get_host().get_local_port())
 var client:=SceneMultiplayer.new();client.multiplayer_peer=client_peer
 var host: Node=await setup(1,"PreparedHost",server)
 var guest: Node=await setup(1,"PreparedGuest",client)
 var deadline:=Time.get_ticks_msec()+4000
 while (client_peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED or server.get_peers().is_empty()) and Time.get_ticks_msec()<deadline: await process_frame
 check(client_peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and not server.get_peers().is_empty(),"real loopback ENet fixture connects")
 var host_party: Node=host.party;var guest_party: Node=guest.party
 check(host_party.prepare_round("soccer","unity",{"format":"practice","participants":crew_for(host)}),"network host prepares the actual Soccer scene locally")
 host_party._publish();host_party._sync_state(1.0);guest_party.request_state.rpc_id(1)
 await frames(24)
 check(guest_party.received.is_empty() and guest_party.state.is_empty(),"publish, periodic sync and peer state requests cannot reveal a prepared round")
 check(host_party.commit_prepared_round(),"network host commits the retained event")
 deadline=Time.get_ticks_msec()+3000
 while guest_party.received.is_empty() and Time.get_ticks_msec()<deadline: await process_frame
 check(guest_party.received.size()==1 and guest_party.state.get("phase","")=="countdown" and guest_party.state.get("countdown",0)==3.0 and guest_party.state.get("elapsed",-1)==0.0,"peer receives exactly one fresh countdown snapshot at commit",guest_party.received.size())
 host_party.stop_round();guest_party.stop_round()
 server.multiplayer_peer=OfflineMultiplayerPeer.new();client.multiplayer_peer=OfflineMultiplayerPeer.new()
 server_peer.close();client_peer.close();await frames(2)
 var host_path: NodePath=host.get_path();var guest_path: NodePath=guest.get_path()
 host.free();guest.free();await frames(2)
 set_multiplayer(null,host_path);set_multiplayer(null,guest_path)
func check_server(peer: ENetMultiplayerPeer) -> bool:
 var ok: bool=peer.create_server(0,1)==OK
 check(ok,"isolated ENet server binds an ephemeral port")
 return ok
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 ui=load("res://../tools/check_b81_party_ui.gd");fx=load("res://../tools/party_bots_fixture.gd");audio=root.get_node("Audio")
 for kind in ["platform_climb","soccer","baseball","manhunt"]:
  for count in [1,6]:
   for view in ["shared","split"]: await local_case(kind,count,view)
 await cancel_case();await network_case()
 print("PARTY_PREP83_RESULT checks=",checks," failures=",failures);quit(failures)
