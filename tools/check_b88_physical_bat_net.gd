extends "res://../tools/check_b81_party_net.gd"
# SRS-CHECK: peer - run by tools/check_b88_competition_net.py --suite=physical-bat
# Actual ENet swing requests and snapshots, with both peers running real rigs.
# The report compares local physical wrists by swing phase; it is not a WAN test.
var session: Node3D
var live:=false
var guest_id:=""
var samples: Array=[]
var end_idle_samples: Array=[]
var sampled_frame:=-1
var predictions:=0
var contacts: Array=[]
var contact_count:=0
var owned_sent: Array=[]
var sent_at:=-99.0
const RAGDOLL=preload("res://party/physical_ragdoll.gd")
func check(value: bool,label: String):
 print("PHYSICAL_BAT_NET88 ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func drive_actor(_actor: Node3D,_module: RefCounted,_dt: float):pass
func request_swing(actor: Node3D):party.rider_action(actor,"use")
func accepted_swing(_actor: Node3D):pass
func _physics_process(dt: float) -> bool:
 if live and is_instance_valid(session) and not party.state.is_empty():
  drive_actor(session.me(),party._game_module().baseball(),dt)
  for actor in session.players.get_children():actor._physics_process_body(dt)
  # Both peers sample the solved wrist before Party advances its clock or the
  # rig's own physics callback updates its target/local-bone cache. A scoring
  # phase after Party.tick is not the phase of a later rendered wrist.
  # The host advances state.elapsed inside the upcoming Party tick; the guest
  # already extrapolates that clock from snapshot receipt time. Compare at the
  # host's scoring clock while retaining the unadvanced visual clock explicitly.
  if role=="host" and party.state.get("kind","")=="baseball":sway_tee_ball(party._game_module().baseball())
  var before_party:=capture_sample("pre_party_physics",dt if party._authority() else 0.0)
  if not before_party.is_empty():samples.append(before_party)
  party._physics_process(dt)
  var module: RefCounted=party._game_module().baseball()
  if role=="host" and party.state.get("kind","")=="baseball":
   var row: Dictionary=party.state.roster.get(guest_id,{})
   if int(row.get("bat_hits",0))>contact_count:
    contact_count=int(row.bat_hits)
    var hit: Dictionary=module.last_owned_contact
    check(not hit.is_empty() and hit.id==guest_id,"host scores the owned physical shaft, not its remote-view wrist")
    if not hit.is_empty():
     check(float(hit.history_bracket[0])<=float(hit.at)+.00001 and float(hit.history_bracket[1])>=float(hit.at)-.00001 and float(hit.distance)<=.62,"contact uses matching authoritative bag history and unchanged radius")
     contacts.append({"seq":hit.seq,"at":hit.at,"phase":hit.phase,"scoring_phase":hit.phase,"stage":"owned_physical_sample","tip":[hit.tip.x,hit.tip.y,hit.tip.z],"shaft":[[hit.base.x,hit.base.y,hit.base.z],[hit.tip.x,hit.tip.y,hit.tip.z]],"bag_at":[hit.bag.x,hit.bag.y,hit.bag.z],"history_bracket":hit.history_bracket,"history_bags":[[hit.history_bags[0].x,hit.history_bags[0].y,hit.history_bags[0].z],[hit.history_bags[1].x,hit.history_bags[1].y,hit.history_bags[1].z]],"bag_now":[hit.bag_now.x,hit.bag_now.y,hit.bag_now.z],"received_at":hit.received_at,"distance":hit.distance,"pre_sample_error_m":0.0})
 return false
# The tethered tee ball settles and sleeps a second or two after each reset, so whether a contact
# happened while it still moved was timing luck (b93). Keep the waiting ball in a deterministic
# ~2 cm sway on the host so every contact compares a genuinely moving authoritative history.
func sway_tee_ball(module: RefCounted):
 var team: int=module.team_of(guest_id)
 var body: RigidBody3D=module.toys().body(module.bag_id(team))
 if not is_instance_valid(body) or str(module._team_row(team).get("phase",""))!="ready":return
 body.sleeping=false;body.linear_velocity=Vector3(0,0,.15*cos(float(party.state.get("elapsed",0))*9.0))
func _process(_dt: float) -> bool:
 if not live or not is_instance_valid(session) or sampled_frame==Engine.get_physics_frames() or party.state.is_empty():return false
 sampled_frame=Engine.get_physics_frames()
 capture_end_idle.call_deferred()
 return false
func capture_end_idle():
 # SceneTree._process is before ordinary presentation callbacks. A zero-time
 # idle timer observes the completed callbacks and deferred skeleton flush,
 # and records its own actual frame/clock rather than reusing a physics label.
 await create_timer(0).timeout
 var sample:=capture_sample("end_idle")
 if not sample.is_empty():end_idle_samples.append(sample)
func capture_sample(stage: String,clock_advance:=0.0) -> Dictionary:
 if not live or not is_instance_valid(session) or party.state.is_empty():return {}
 var actor: Node3D=session.players.get_node(guest_id)
 var pose: Node=actor.get_node_or_null("PartyBatSwing")
 var row: Dictionary=party.state.roster.get(guest_id,{})
 if pose==null:return {}
 var serial:=int(row.get("swing_seq",0));var began:=float(row.get("swing_at",-99))
 if not pose._prediction.is_empty():serial=int(pose._prediction.seq);began=float(pose._prediction.at)
 if serial<1:return {}
 var visual_phase: float=party._game_module().baseball().visual_time()-began
 var phase: float=visual_phase+clock_advance
 if phase<0 or phase>.66:return {}
 var points: Array=pose.shaft()
 var physical: Node=RAGDOLL.find_pose(actor)
 if points.size()!=2 or physical==null:return {}
 var tip: Vector3=points[1];var root_at:=actor.global_position
 var source: Skeleton3D=physical.live_rigs[0]
 var cached: Transform3D=source.global_transform*physical.animated_poses[0][source.find_bone("hand.L")]
 var cached_tip: Vector3=cached.origin+cached.basis.y*pose.REACH
 return {"seq":serial,"phase":phase,"visual_phase":visual_phase,"clock_advance_seconds":clock_advance,"swing_at":began,"predicted":not pose._prediction.is_empty(),"stage":stage,"physics_frame":Engine.get_physics_frames(),"process_frame":Engine.get_process_frames(),"wall_ms":Time.get_ticks_msec(),"animation_phase":pose.animators[0].current_animation_position,"cached_target_tip":[cached_tip.x,cached_tip.y,cached_tip.z],"tip":[tip.x,tip.y,tip.z],"shaft":[[points[0].x,points[0].y,points[0].z],[tip.x,tip.y,tip.z]],"root":[root_at.x,root_at.y,root_at.z],"bodies":physical.bodies.size()}
func record_owned_sample(sent: Dictionary):
 owned_sent.append({"seq":sent.seq,"at":sent.at,"base":[sent.base.x,sent.base.y,sent.base.z],"tip":[sent.tip.x,sent.tip.y,sent.tip.z]})
func shaft_rejections(module: RefCounted):
 var row: Dictionary=party.state.roster[guest_id];var saved:=row.duplicate(true)
 var game: Dictionary=party.state.longball;var at:=float(party.state.elapsed)-1.0/30.0
 var historical: Dictionary=module._history_at(at,module.team_of(guest_id),guest_id)
 check(not historical.is_empty(),"rejection fixture has authoritative bag and owner history")
 if historical.is_empty():return
 var root_at: Vector3=historical.root;var base:=root_at+Vector3.UP;var tip:=base+Vector3.RIGHT*1.47
 row.swing_seq=100;row.swing_at=at-.2;row.swing_phase=game.phase;row.hit_swing=100
 var args: Array=[int(guest_id),int(party.state.round),int(game.heat),100,str(game.phase),at,base,tip,root_at]
 var saved_previous: Dictionary=module._owned_previous.duplicate(true)
 var bag: RigidBody3D=module.toys().body(module.bag_id(module.team_of(guest_id)))
 var saved_bag:=bag.global_position
 var remote: Node3D=session.players.get_node(guest_id)
 var view_shaft: Array=remote.get_node("PartyBatSwing").shaft()
 var target: Dictionary=module._team_row(module.team_of(guest_id));var saved_contact: float=target.last_contact
 bag.global_position=view_shaft[1];target.last_contact=float(party.state.elapsed)-1;row.swing_at=float(party.state.elapsed)-.28;row.hit_swing=-1
 module.shafts.erase(guest_id);module._owned_previous.erase(guest_id)
 module._bat_contacts(guest_id,remote,float(party.state.elapsed))
 check(int(row.bat_hits)==int(saved.bat_hits) and not module.shafts.has(guest_id),"a touching host remote-view shaft cannot score without an owner sample")
 bag.global_position=saved_bag;target.last_contact=saved_contact;row.swing_at=at-.2;row.hit_swing=100
 module._owned_previous.erase(guest_id)
 check(module.receive_owned_shaft.callv(args),"host accepts a bounded owned physical sample without trusting a hit")
 check(not module.receive_owned_shaft.callv(args),"duplicate sample cannot replay or extend a sweep")
 var cases: Array=[
  ["foreign sender",0,1],["old round",1,int(party.state.round)-1],["old heat",2,int(game.heat)-1],
  ["unaccepted swing",3,101],["old phase",4,"flight"],["stale timestamp",5,at-1.0],
  ["future timestamp",5,float(party.state.elapsed)+.01],["nonfinite timestamp",5,NAN],
  ["nonfinite geometry",6,Vector3(INF,0,0)],["spoofed shaft length",7,base+Vector3.RIGHT*4],
  ["out of reach root",8,root_at+Vector3.RIGHT*8]]
 for entry: Array in cases:
  module._owned_previous.erase(guest_id)
  var invalid:=args.duplicate();invalid[entry[1]]=entry[2]
  check(not module.receive_owned_shaft.callv(invalid),"rejects "+str(entry[0]))
 module._owned_previous.erase(guest_id)
 var displaced:=args.duplicate();displaced[6]=base+Vector3.RIGHT*8;displaced[7]=tip+Vector3.RIGHT*8
 check(not module.receive_owned_shaft.callv(displaced),"rejects a correct-length shaft outside owner reach")
 var saved_history: Array=module._bag_history.duplicate(true)
 for frame: Dictionary in module._bag_history:frame.bags[module.team_of(guest_id)]=root_at+Vector3.UP
 target.last_contact=float(party.state.elapsed)-1;row.hit_swing=-1
 var far_base:=root_at+Vector3.UP+Vector3.RIGHT;var far_tip:=far_base+Vector3.FORWARD*1.47
 module._owned_previous[guest_id]={"seq":100,"at":at-1.0/30.0,"base":root_at+Vector3.UP-Vector3.RIGHT*.5,"tip":root_at+Vector3.UP-Vector3.RIGHT*.5+Vector3.FORWARD*1.47}
 var disconnected:=args.duplicate();disconnected[6]=far_base;disconnected[7]=far_tip
 check(module.receive_owned_shaft.callv(disconnected) and int(row.bat_hits)==int(saved.bat_hits),"a discontinuous owner sample cannot sweep across an invalid recovery gap")
 module._bag_history=saved_history;target.last_contact=saved_contact
 check(int(row.bat_hits)==int(saved.bat_hits),"rejected inputs and accepted geometry alone never award points")
 row.clear();row.merge(saved);module._owned_previous=saved_previous
func report_directory() -> String:return "res://../build/b88/ragdoll/network/"
func create_peer() -> MultiplayerPeer:
 var peer:=ENetMultiplayerPeer.new();var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");return peer
func run():
 Engine.physics_ticks_per_second=30
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer: MultiplayerPeer=await create_peer();get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"actual host and guest connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();guest_id=str(guest)
 session=SessionWorld.new();session.name="Main";root.add_child(session);current_scene=session
 var fixture: Script=load("res://../tools/party_bots_fixture.gd")
 for id: int in [1,guest]:
  var actor: Node3D=fixture.Human.new();actor.name=str(id);session.players.add_child(actor);actor.set_multiplayer_authority(id);actor._build_visual()
  actor.cam=Camera3D.new();actor.add_child(actor.cam)
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(500,1,500);floor.position.y=-.5;floor.add_child(shape);session.add_child(floor)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=session;session.party=party;session.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":guest_id}]
 if role=="host":
  mark("host_ready");await barrier("guest_ready")
  check(party.start_round("baseball","unity",{"format":"practice","participants":crew}),"host starts actual two-player Launch Off")
  freeze();party.state.phase="playing";party.state.elapsed=0;party._clock=0;party._prepare();party._publish();mark("playing")
 else:
  await barrier("host_ready");mark("guest_ready");await barrier("playing")
  check(await until(func():return party.state.get("phase","")=="playing"),"guest receives Launch Off");freeze()
 var actor: Node3D=session.me()
 actor.position=party._game_module().spawn(str(actor.name),0);actor.velocity=Vector3.ZERO
 party._game_module().baseball().owned_shaft_sample.connect(record_owned_sample)
 live=true
 mark(role+"_live");await barrier(("guest" if role=="host" else "host")+"_live")
 await create_timer(.6).timeout
 if role=="guest":
  for swing_index in 4:
   check(await until(func():return float(party.state.elapsed)>=float(party.state.roster[guest_id].swing_ready)+.05),"authoritative cooldown ready for swing "+str(swing_index+1))
   request_swing(actor)
   if not actor.get_node("PartyBatSwing")._prediction.is_empty():predictions+=1
   check(await until(func():return int(party.state.roster[guest_id].swing_seq)==swing_index+1),"owned request accepted for swing "+str(swing_index+1))
   accepted_swing(actor)
   await create_timer(.72).timeout
  check(await until(func():return int(party.state.roster[guest_id].swing_seq)==4),"four owned guest requests replicate without a swing limit")
  check(predictions==4,"all four guest swings begin presentation before their authoritative acknowledgement")
  mark("swings_done");await barrier("host_observed")
 else:
  await barrier("swings_done")
  check(int(party.state.roster[guest_id].swing_seq)==4 and int(party.state.roster["1"].swing_seq)==0,"host scores only the guest's requested swings")
  check(party._game_module().baseball().owned_sample_count>10,"host receives sustained accepted owner shaft samples")
  check(int(party.state.roster[guest_id].bat_hits)>0,"a real simulated guest bat contacts the authoritative moving bag")
  shaft_rejections(party._game_module().baseball())
  mark("host_observed")
 var remote: Node3D=session.players.get_node(guest_id)
 var physical: Node=RAGDOLL.find_pose(remote)
 var bat: Node=remote.get_node_or_null("PartyBatSwing")
 check(physical!=null and physical.bodies.size()==11 and bat!=null and bat.visible_skeleton(0)==physical.rig_maps[0].skeleton,"this peer displays the guest's actual physical wrist")
 check(samples.size()>35 and samples.all(func(sample):return sample.bodies==11),"ordinary network play yields sustained physical swing samples")
 check(end_idle_samples.size()>35 and end_idle_samples.all(func(sample):return sample.stage=="end_idle"),"render-stage samples are retained separately from contact-stage samples")
 var output:=report_directory();DirAccess.make_dir_recursive_absolute(output)
 var source_hashes: Dictionary={}
 for source: String in ["res://party/physical_ragdoll.gd","res://party/baseball_swing.gd","res://party/bat_chaos.gd","res://player/player.gd"]:source_hashes[source]=FileAccess.get_sha256(source)
 FileAccess.open(output+role+".json",FileAccess.WRITE).store_string(JSON.stringify({"role":role,"physics_hz":Engine.physics_ticks_per_second,"source_sha256":source_hashes,"sample_stage":"pre_party_physics","samples":samples,"end_idle_samples":end_idle_samples,"contacts":contacts,"owned_sent":owned_sent,"owned_received":party._game_module().baseball().owned_sample_count,"swings":party.state.roster[guest_id].swing_seq,"hits":party.state.roster[guest_id].bat_hits,"predictions":predictions,"failures":failures},"  "))
 mark(role+"_saved");await barrier(("guest" if role=="host" else "host")+"_saved")
 live=false
 if role=="host":party.stop_round();await barrier("stopped")
 else:check(await until(func():return party.state.is_empty()),"stop propagates and removes the round");mark("stopped")
 get_multiplayer().multiplayer_peer=null;session.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("PHYSICAL_BAT_NET88_RESULT ",role," failures=",failures);quit(failures)
