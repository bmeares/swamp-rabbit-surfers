extends "res://../tools/check_b81_party_net.gd"
# Real ENet state replication, with deterministic ball crossings and manual
# render-pose sampling. No native renderer, human input or real profile is used.
class ReplayWorld extends SessionWorld:
 var coop: Node
 var _pause_escape_frame:=-1
class LocalSeats extends Node:
 var members: Array=[{"device":5,"disconnected":false},{"device":7,"disconnected":true}]
 var replaying:=false
 func active() -> bool:return false
 func effective_shared() -> bool:return true
 func host_device() -> int:return 2
 func set_party_replay(value: bool):replaying=value

var checks:=0
var outcomes: Array=[]
var details: Array=[]

func check(value: bool,label: String):
 checks+=1;outcomes.append({"pass":value,"label":label})
 print("GOAL_REPLAY89 ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1

func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)

func hold_bodies():
 freeze();party.toybox().set_physics_process(false)
 for body: RigidBody3D in party.toybox().find_children("*","RigidBody3D",true,false):body.freeze=true

func pose_riders(index: int):
 var game: RefCounted=party._game_module()
 var offset:=0
 for rider: Node3D in party._riders().values():
  rider.global_position=game.floor_at(game.center())+Vector3(float(index)*.15,.1,6+offset*4)
  for node: Node in rider.visual.find_children("*","Node",true,false):
   node.set_process(false);node.set_physics_process(false)
   if node is AnimationPlayer:node.stop()
   if node is SkeletonModifier3D:node.active=false
  if is_instance_valid(rider.rider_skel) and rider.rider_skel.get_bone_count()>0:
   rider.rider_skel.set_bone_pose_position(0,Vector3(0,.02*index,0))
  offset+=1

func bodies() -> Dictionary:
 var out: Dictionary={}
 for rider: Node3D in party._riders().values():
  out[str(rider.get_path())]={"transform":rider.global_transform,"velocity":rider.velocity,"visible":rider.visible}
 for body: RigidBody3D in party.toybox().find_children("*","RigidBody3D",true,false):
  out[str(body.get_path())]={"transform":body.global_transform,"velocity":body.linear_velocity,"angular":body.angular_velocity,"visible":body.visible}
 return out

func pad(device: int,button: int,pressed:=true) -> InputEventJoypadButton:
 var event:=InputEventJoypadButton.new();event.device=device;event.button_index=button;event.pressed=pressed
 return event

func verify_endpoint_guards(moments: Node,gid: String,case_id: String):
 var game: Dictionary=party.state.team_game
 var original: Dictionary=game.goal_endpoint
 var before_state: Dictionary=party.state.duplicate(true)
 var before_bodies:=bodies()
 var count_before: int=moments.frames.size()
 check(not moments._capture_goal_endpoint(gid) and moments.frames.size()==count_before,case_id+" duplicate endpoint cannot append another sample")
 var probe: Node=load("res://party/moments.gd").new();probe.party=party;probe._round=int(party.state.round);party.add_child(probe)
 var malformed: Array=[]
 var changed:=original.duplicate(true);changed.round=int(changed.round)-1;malformed.append({"label":"old round","event":changed})
 changed=original.duplicate(true);changed.seq=int(changed.seq)+1;malformed.append({"label":"unmatched sequence","event":changed})
 changed=original.duplicate(true);changed.scorer="1";malformed.append({"label":"foreign scorer","event":changed})
 changed=original.duplicate(true);changed.ball_transform=Transform3D(Basis.IDENTITY,Vector3(NAN,0,0));malformed.append({"label":"nonfinite transform","event":changed})
 changed=original.duplicate(true);changed.erase("ball_transform");malformed.append({"label":"missing transform","event":changed})
 for entry: Dictionary in malformed:
  game.goal_endpoint=entry.event
  check(not probe._capture_goal_endpoint(gid) and probe.frames.is_empty(),case_id+" rejects "+str(entry.label)+" endpoint")
 game.goal_endpoint=original
 check(probe._capture_goal_endpoint(gid) and probe.frames.size()==1,case_id+" valid endpoint is eligible after rejected alternatives")
 check(bodies()==before_bodies and party.state==before_state,case_id+" endpoint handling never moves the live ball or changes scores")
 probe.queue_free()

func verify_playback(world: ReplayWorld,clip: Dictionary,case_id: String):
 check(clip.get("kind","")=="goal" and clip.get("frames",[]).size()>=4,case_id+" selects an attributed local goal clip")
 if clip.get("frames",[]).size()<4:return
 var before_state: Dictionary=party.state.duplicate(true)
 var before_bodies:=bodies()
 var replay: Node=load("res://party/moment_replay.gd").new();replay.party=party;replay.set_process(false);party.add_child(replay)
 replay.begin(clip)
 check(replay.active() and replay._copies.size()==2 and world.coop.replaying,case_id+" begins two actual rider visual copies")
 if not replay.active():replay.queue_free();return
 var path: String=clip.frames[-1].props.keys()[0]
 var endpoint: Transform3D=clip.frames[-1].props[path]
 var actor: String=clip.actor
 check(clip.frames[-1].riders[actor].transform.origin.distance_to(endpoint.origin)>20,case_id+" fixture is a long-range goal")
 replay._process(replay.LEAD_HOLD+replay._playback_seconds+.02)
 check(replay.active() and replay._time>replay.LEAD_HOLD+replay._playback_seconds and replay._props[path].global_transform.is_equal_approx(endpoint),case_id+" reaches and holds the recorded final ball pose")
 var focused: Vector3=replay._camera.global_position-Vector3(7,5.5,9)
 check(focused.distance_to(endpoint.origin)<.001 and (-replay._camera.global_basis.z).dot((endpoint.origin+Vector3.UP-replay._camera.global_position).normalized())>.999,case_id+" goal camera focuses the ball beyond the shooter")
 var sample: Dictionary=clip.frames[-1].riders[actor]
 var bones_ok: bool=not sample.skeletons.is_empty()
 for skeleton_path: String in sample.skeletons:
  var skeleton:=replay._copies[actor].get_node_or_null(NodePath(skeleton_path)) as Skeleton3D
  if skeleton==null:bones_ok=false;continue
  for bone in sample.skeletons[skeleton_path].size():
   if not skeleton.get_bone_pose(bone).is_equal_approx(sample.skeletons[skeleton_path][bone]):bones_ok=false
 check(bones_ok,case_id+" final skinned skeleton uses recorded poses")
 replay._process(replay.END_HOLD*.5)
 check(replay.active() and replay._props[path].global_transform.is_equal_approx(endpoint),case_id+" holds the endpoint without snapping to kickoff")
 check(replay._duration>2.4 and replay._duration<=replay.MAX_SECONDS,case_id+" highlight remains within the duration cap")
 replay._process(replay.END_HOLD*.5)
 check(not replay.active() and not world.coop.replaying and bodies()==before_bodies and party.state==before_state,case_id+" automatic end restores presentation without changing bodies or score")
 replay.begin(clip);replay._input(pad(41,JOY_BUTTON_A))
 check(replay.active(),case_id+" unjoined controller cannot dismiss highlight")
 replay._input(pad(7,JOY_BUTTON_B));replay._input(pad(5,JOY_BUTTON_A,false))
 check(replay.active(),case_id+" disconnected controller and release edge cannot dismiss highlight")
 replay._input(pad(5,JOY_BUTTON_A))
 check(not replay.active() and not world.coop.replaying and world._pause_escape_frame==Engine.get_process_frames(),case_id+" joined local seat can skip and consumes the menu edge")
 replay.begin(clip);replay._input(pad(2,JOY_BUTTON_START))
 check(not replay.active(),case_id+" host controller can skip")
 check(bodies()==before_bodies and party.state==before_state,case_id+" skip leaves scores and gameplay bodies untouched")
 replay.queue_free()

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two real peers connect")
 if get_multiplayer().get_peers().is_empty():quit(1);return
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var gid:=str(guest)
 var world:=ReplayWorld.new();world.name="Main";root.add_child(world);current_scene=world
 var fx: Script=load("res://../tools/party_bots_fixture.gd")
 for id: int in [1,guest]:
  var rider: Node3D=fx.Human.new();rider.name=str(id);world.players.add_child(rider);rider.set_multiplayer_authority(id);rider._build_visual()
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(5000,1,5000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":gid}]
 if role=="host":mark("host_ready");await barrier("guest_ready")
 else:await barrier("host_ready");mark("guest_ready")
 var previous_round:=-1
 for case_id: String in ["playing_snapshot","final_snapshot"]:
  if role=="host":
   check(party.start_round("soccer","unity",{"format":"practice","participants":crew}),case_id+" host starts Soccer")
   hold_bodies();party.state.phase="playing";party.state.elapsed=10;party._clock=10;party._prepare();party._publish();hold_bodies()
  else:
   check(await until(func():return party.state.get("phase","")=="playing" and int(party.state.get("round",-1))!=previous_round),case_id+" guest receives a fresh playing round")
   hold_bodies()
  previous_round=int(party.state.round)
  var game: RefCounted=party._game_module()
  var scorer_team: int=party.team_of(gid)
  var side:=1.0 if scorer_team==0 else -1.0
  var moments: Node=party.moments();moments.reset()
  for frame in 8:
   var at: Vector3=game.ball_start()+Vector3(side*(game.HALF_LENGTH-12+frame*1.5),0,0)
   var elapsed:=10+frame*.2
   if role=="host":
    party.state.elapsed=elapsed;game.soccer_body().global_position=at;game._ball_tick(.016,party._riders())
    party.toybox().tick(0,party._riders());hold_bodies();pose_riders(frame)
    moments.tick(.14,party._riders());party._publish();hold_bodies()
    await barrier(case_id+"_sample_"+str(frame))
   else:
    check(await until(func():return float(party.state.elapsed)>=elapsed),case_id+" receives pre-goal pose "+str(frame))
    party.toybox().tick(.25,party._riders());hold_bodies();pose_riders(frame);moments.tick(.14,party._riders())
    mark(case_id+"_sample_"+str(frame))
  check(moments.frames.size()==8 and moments.stats.get(gid,{}).get("goal",0)==0,case_id+" sampling establishes a clean goal baseline")
  var crossing: Vector3=game.ball_start()+Vector3(side*(game.HALF_LENGTH+.6),0,0)
  if role=="host":
   pose_riders(8);game.soccer_body().global_position=crossing;game.soccer_body().linear_velocity=Vector3(side*18,0,0)
   party.state.team_game.last_touch=gid;party.state.team_game.reset=0;game._ball_tick(.016,party._riders());hold_bodies()
   var clip: Dictionary=moments.finish().replay
   var ball_path:=str(party.toybox().get_path_to(game.soccer_body()))
   check(party.state.team_game.scores[scorer_team]==1 and party.state.roster[gid].get("goals",0)==1,case_id+" actual line crossing attributes one goal to the guest scorer")
   check(clip.frames[-1].props[ball_path].origin.distance_to(crossing)<.001 and game.soccer_body().global_position.distance_to(game.ball_start())<.001,case_id+" clip saves the crossing before the real ball resets to kickoff")
   for attempt in 3:moments.observe_events()
   check(moments.stats[gid].goal==1,case_id+" host direct record and counter observation count once")
   if case_id=="playing_snapshot":
    party._publish();await barrier(case_id+"_goal_seen")
   party._finish();hold_bodies()
  else:
   if case_id=="playing_snapshot":
    check(await until(func():return party.state.roster[gid].get("goals",0)==1 and party.state.phase=="playing"),case_id+" real score snapshot reaches the guest before results")
    for attempt in 3:party._competition_tick(.016)
    check(moments.stats.get(gid,{}).get("goal",0)==1,case_id+" guest records replicated goal exactly once")
    check(moments.finish().replay.get("actor","")==gid,case_id+" guest chooses its own local footage from the replicated count")
    mark(case_id+"_goal_seen")
   check(await until(func():return party.state.get("phase","")=="results" and party.state.roster[gid].get("goals",0)==1),case_id+" final score and results arrive together")
   party._competition_tick(.016);hold_bodies()
  check(moments.stats.get(gid,{}).get("goal",0)==1,case_id+" result transition retains exactly one attributed goal")
  check(party.state.replay.is_empty() and party.state.fun_awards.is_empty(),case_id+" network results contain no recorded footage")
  var selected: Dictionary=moments.finish().replay
  check(selected.get("actor","")==gid,case_id+" selected highlight belongs to the scoring guest")
  var path:=str(party.toybox().get_path_to(game.soccer_body()))
  var endpoint_error:=INF
  if selected.get("frames",[]).size()>0 and selected.frames[-1].props.has(path):endpoint_error=selected.frames[-1].props[path].origin.distance_to(crossing)
  check(endpoint_error<.001,case_id+" peer clip ends at the actual host-scored crossing")
  if role=="guest":
   if selected.get("frames",[]).size()>0:
    check(selected.frames[-1].riders[gid]==moments.visual_sample(moments.visual_source(party._riders()[gid])),case_id+" endpoint supplements current local rider poses without inventing animation")
   verify_endpoint_guards(moments,gid,case_id)
  details.append({"case":case_id,"round":previous_round,"goal_count":party.state.roster[gid].get("goals",0),"recorded_goals":moments.stats.get(gid,{}).get("goal",0),"clip_frames":selected.get("frames",[]).size(),"clip_actor":selected.get("actor",""),"crossing_endpoint_error_m":endpoint_error})
  if world.coop==null:world.coop=LocalSeats.new();world.add_child(world.coop)
  verify_playback(world,selected,case_id)
  # A new observer attached at results has no earlier event baseline or clip.
  var joined_late: Node=load("res://party/moments.gd").new();joined_late.party=party;party.add_child(joined_late)
  var replay_round: int=party._replay_round
  party._moments=joined_late;party._replay_round=-1;party._observe_replay()
  check(joined_late.stats.is_empty() and joined_late.finish().replay.is_empty(),case_id+" joining at results invents neither an event nor footage")
  party._moments=moments;party._replay_round=replay_round;joined_late.queue_free()
  if role=="guest":mark(case_id+"_reviewed");await barrier(case_id+"_host_reviewed")
  else:await barrier(case_id+"_reviewed");mark(case_id+"_host_reviewed")
 if role=="host":party.stop_round();await barrier("stopped")
 else:check(await until(func():return party.state.is_empty()),"host stop clears guest round");mark("stopped")
 FileAccess.open(work+"/"+role+".json",FileAccess.WRITE).store_string(JSON.stringify({"role":role,"checks":checks,"failures":failures,"cases":details,"assertions":outcomes},"  "))
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("GOAL_REPLAY89_RESULT ",role," checks=",checks," failures=",failures);quit(failures)
