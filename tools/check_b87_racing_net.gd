extends "res://../tools/check_b81_party_net.gd"
# Guest movement uses the actual owned rider's MultiplayerSynchronizer. Only
# deterministic route input and host simulation stepping are fixture-controlled.
const COURSES87:=["unity","downtown","falls"]
const STEP87:=.2
func check(value: bool,label: String):
 print("RACING87_NET ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func network_time_scale() -> float:return 12.0
func network_step() -> float:return STEP87
func drive_owned(world: Node3D,gid: String,tag: String):
 var step:=network_step()
 var game: RefCounted=party._game_module()
 var own_id: String="1" if role=="host" else gid
 var actor: Node3D=world.players.get_node(own_id)
 var projected: Dictionary=game._projection(actor.position,0,40)
 var distance: float=projected.get("distance",-5.0)
 var frame:=0;var done:=false
 # Sync lag under machine load can land the guest's finish well after the host's
 # own: keep ticking (bounded) until both finishes are accepted.
 while frame<ceili((game.length*game.laps+100)/(16*step))*2+900:
  await physics_frame
  if float(party.state.roster[own_id].finish)<0:
   distance+=16*step
   actor.position=game.at_distance(distance)+Vector3.UP*.35;actor.velocity=game.forward_at(distance)*16
  if role=="host":
   party._clock+=step;party.state.elapsed+=step;game.tick(step,party._riders())
   if frame%6==0:party._publish()
   done=party.state.roster["1"].finish>=0 and party.state.roster[gid].finish>=0
  else:done=float(party.state.roster[gid].finish)>=0
  frame+=1
  if done:break
 check(done,tag+" owned riders finish from real replicated movement")
 if role=="host":party._publish()
 else:mark(tag+"_driven")
 if role=="host":await barrier(tag+"_driven")
 check(float(party.state.roster[own_id].race.progress)>=game.length*game.laps-.1 and party.state.roster[own_id].race.lap_times.size()==game.laps,tag+" peer sees exactly the course's accepted laps")
 # b93: a finisher keeps riding a ghosted victory lap from its own peer.
 if role=="guest":
  var start: Vector3=actor.position
  check(await until(func():return actor.get_node_or_null("PartyRaceFinish")!=null and not actor.party_locked),tag+" guest's own finished rider is an unlocked ghost")
  for n in 90:actor._physics_process_body(1.0/60);await physics_frame
  check(actor.position.distance_to(start)>3.0,tag+" guest's own finished rider keeps riding its victory lap (owner-peer autopilot)")
  mark(tag+"_victory")
 else:
  var guest_actor: Node3D=world.players.get_node(gid);var seen_at: Vector3=guest_actor.position
  await barrier(tag+"_victory")
  check(await until(func():return guest_actor.position.distance_to(seen_at)>2.0 and guest_actor.collision_layer==0),tag+" host sees the guest's ghosted victory lap move through real Sync")
 check(int(party.state.roster[own_id].race.recoveries)==0,tag+" normal network racing never triggers automatic recovery")
func owned_projectiles(world: Node3D,gid: String):
 var game: RefCounted=party._game_module()
 var own: Node3D=world.players.get_node("1" if role=="host" else gid)
 var distance:=80.0 if role=="host" else 68.0
 own.position=game.at_distance(distance)+Vector3.UP*.35;own.velocity=Vector3.ZERO
 var forward: Vector3=game.forward_at(distance);own.rotation.y=atan2(-forward.x,-forward.z)
 if role=="guest":mark("pop_positioned")
 else:
  await barrier("pop_positioned")
  check(await until(func():return world.players.get_node(gid).position.distance_to(game.at_distance(68)+Vector3.UP*.35)<1),"actual guest Sync positions its projectile owner")
  for id: String in party.state.roster:
   if id.begins_with("bot"):party._riders()[id].position=game.at_distance(300)+Vector3.UP*6
  party.state.phase="playing";party.state.circuit_paused=false;party._clock=100
  party.state.roster["1"].item="bubble";party.state.roster["1"].shield=2;party.state.roster["1"].slow=0
 for shot_index in 2:
  var tag: String="pop"+str(shot_index)
  if role=="host":
   party.state.roster[gid].item="confetti";party.state.roster[gid].ready=0
   party._publish();mark(tag+"_go");await barrier(tag+"_sent")
   check(await until(func():return party.state.racing.shots.size()==1),tag+" owned RPC creates exactly one visible projectile")
   check(party.state.racing.shots[0].owner==gid and party.state.roster["1"].item=="bubble",tag+" host owns projectile identity and inventory")
   party._publish();await barrier(tag+"_visible")
   party.state.circuit_paused=true;var frozen: Array=party.state.racing.shots.duplicate(true)
   game._shot_tick(.2,party._riders())
   check(party.state.racing.shots==frozen,tag+" host pause freezes active projectile")
   party.state.circuit_paused=false
   for n in 12:
    if party.state.racing.shots.is_empty():break
    game._shot_tick(.1,party._riders())
   check(party.state.racing.shots.is_empty(),tag+" swept projectile is consumed by its hit")
   check(party.state.roster["1"].shield==0 and (party.state.roster["1"].slow==0 if shot_index==0 else party.state.roster["1"].slow==.85),tag+" guard intercepts once then exposed rival receives bounded slowdown")
   party._clock+=1;party._publish();await barrier(tag+"_hit")
  else:
   await barrier(tag+"_go")
   check(await until(func():return party.state.roster[gid].item=="confetti" and party.state.phase=="playing"),tag+" guest receives owned Trail Popper")
   var seq: int=party.state.racing.shot_seq
   party.round_action_up.rpc_id(1,"1","use",party.state.round,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,gid,"use",party.state.round-1,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3(NAN,0,0))
   party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3.FORWARD);mark(tag+"_sent")
   check(await until(func():return party.state.racing.shots.size()==1),tag+" projectile pose replicates to peer")
   check(party.state.racing.shots[0].owner==gid and party.state.racing.shot_seq==posmod(seq+1,1000000),tag+" malformed/spoofed/repeated input cannot multiply owned projectile")
   var frozen: Array=party.state.racing.shots.duplicate(true);game._shot_tick(.2,party._riders())
   check(party.state.racing.shots==frozen,tag+" guest cannot simulate authoritative projectile hit")
   mark(tag+"_visible")
   check(await until(func():return party.state.racing.shots.is_empty() and party.state.roster["1"].shield==0 and (party.state.roster["1"].slow==0 if shot_index==0 else party.state.roster["1"].slow==.85)),tag+" authoritative collision/guard/slowdown replicates")
   mark(tag+"_hit")
func create_peer() -> MultiplayerPeer:
 var peer:=ENetMultiplayerPeer.new();var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");return peer
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 Engine.time_scale=network_time_scale()
 var peer: MultiplayerPeer=await create_peer();get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two actual peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();var gid:=str(guest)
 var world=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world
 var fx=load("res://../tools/party_bots_fixture.gd")
 for id in [1,guest]:
  var rider=fx.Human.new();rider.name=str(id);world.players.add_child(rider);rider.set_multiplayer_authority(id);rider._build_visual()
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1","vehicle":"cart"},{"type":"human","id":gid,"vehicle":"bmx"}]
 for n in 4:crew.append({"type":"bot","difficulty":"normal"})
 if role=="host":
  party.choose_loadout(world.players.get_node("1"),{"vehicle":"cart"});party.set_profile("1","Host Rider",{});mark("host_ready")
  await barrier("guest_ready")
  check(await until(func():return party.loadouts.get(gid,{}).get("vehicle","")=="bmx"),"guest chosen vehicle reaches host")
  check(party.start_round("greenville_race","unity",{"format":"racing","participants":crew}),"host starts six-rider three-course Cup")
  freeze();party.state.circuit_paused=true;party._publish()
 else:
  await barrier("host_ready");party.choose_loadout(world.players.get_node(gid),{"vehicle":"bmx"});party.set_profile(gid,"Zoë🐸 Rider",{});mark("guest_ready")
 var expected: Dictionary={}
 for index in 3:
  var tag: String="race"+str(index)
  if role=="host":
   freeze();check(party.state.course==COURSES87[index] and party.state.roster.size()==6,"host uses correct six-rider course "+str(index+1))
   await physics_frame;await physics_frame
   check(party._riders().values().all(func(r):return r.collision_mask==16384),"host next-course lease survives deferred cleanup frames")
   if index==0:
    for id: String in party.state.roster:expected[id]=0
   await barrier(tag+"_countdown")
   party.state.phase="playing";party.state.circuit_paused=true;party.state.elapsed=0;party._clock=10
   party.state.roster[gid].item="bubble";party.state.roster[gid].ready=0;party.state.roster["1"].item="confetti"
   party._publish();await barrier(tag+"_invalid");await create_timer(.15).timeout
   check(party.state.roster[gid].item=="bubble" and party.state.roster["1"].item=="confetti","paused/spoofed/stale item requests cannot spend another rider's item")
   party.state.circuit_paused=false;party._publish();mark(tag+"_use_go");await barrier(tag+"_used")
   check(await until(func():return party.state.roster[gid].item==""),"owned item request is accepted once")
   check(party.state.roster["1"].item=="confetti" and float(party.state.roster[gid].shield)>0 and float(party.state.roster["1"].get("race",{}).get("bubble_until",0))<=float(party.state.elapsed),"item effect belongs only to sender")
   party._publish();mark(tag+"_drive_go")
  else:
   check(await until(func():return party.state.get("phase","")=="countdown" and party.state.get("stage_number",0)==index+1),"guest receives correct countdown")
   freeze();check(party.state.course==COURSES87[index] and party.state.roster.size()==6,"guest sees same course and all six riders")
   await physics_frame;await physics_frame
   check(party._riders().values().all(func(r):return r.collision_mask==16384),"guest next-course lease survives deferred cleanup frames")
   check(party._game_module().line==party.state.racing.track.center,"guest scoring and floor use exact authoritative profile")
   check(party.state.roster[gid].tuning.vehicle=="bmx" and party.state.roster["1"].tuning.vehicle=="cart","chosen vehicles survive authoritative stage snapshot")
   mark(tag+"_countdown")
   check(await until(func():return party.state.phase=="playing" and party.state.circuit_paused),"guest sees host pause")
   party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,"1","use",party.state.round,Vector3.FORWARD)
   party.round_action_up.rpc_id(1,gid,"use",party.state.round-1,Vector3.FORWARD);mark(tag+"_invalid")
   await barrier(tag+"_use_go")
   check(await until(func():return not party.state.circuit_paused),"guest sees resume")
   party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3.FORWARD);party.round_action_up.rpc_id(1,gid,"use",party.state.round,Vector3.FORWARD);mark(tag+"_used")
   await barrier(tag+"_drive_go")
  await drive_owned(world,gid,tag)
  if role=="host":
   var idle:=true
   for id: String in party.state.roster:
    if id.begins_with("bot"):idle=idle and party.state.roster[id].finish<0
   check(idle,"four idle opponents never receive free lap progress or finishes")
   # Deterministic ties test the actual three-event ledger after real lap proof.
   party.state.roster["1"].finish=40.0 if index==0 else 38.0 if index==1 else 44.0
   party.state.roster[gid].finish=40.0 if index==0 else 42.0 if index==1 else 39.0
   for id: String in party.state.roster:
    if id.begins_with("bot"):party.state.roster[id].race.progress=0.0
   expected["1"]+=12 if index<2 else 9;expected[gid]+=9 if index==1 else 12
   for id: String in expected:
    if id.begins_with("bot"):expected[id]+=7
   party._finish();party._publish()
   check(party.scores==expected and party.state.race_series.events.size()==index+1,"three-race ledger uses exact tied-place points")
   await barrier(tag+"_results")
   if index<2:check(party.advance_stage(),"host advances course");freeze();party.state.circuit_paused=true;party._publish()
  else:
   check(await until(func():return party.state.phase=="results" and party.state.race_series.events.size()==index+1),"authoritative result reaches guest")
   check(not party.advance_stage(),"guest cannot advance course")
   mark(tag+"_results")
 if role=="host":
  check(party.scores["1"]==33 and party.scores[gid]==33 and "2 champions" in party.result_headline(),"final tied champions are authoritative")
  await barrier("guest_final");check(party.rematch(),"host can rematch revised Cup");freeze();party._publish();await barrier("rematch")
 else:
  check(party.state.cup_complete and party.scores["1"]==33 and party.scores[gid]==33,"guest final standings match all three races")
  mark("guest_final")
  check(await until(func():return party.state.phase=="countdown" and party.state.stage_number==1 and party.state.race_series.events.is_empty()),"rematch restores first course and empty race history")
  check(party.scores.is_empty(),"rematch clears cumulative score");mark("rematch")
 await owned_projectiles(world,gid)
 if role=="host":party.stop_round();await barrier("stopped")
 else:
  check(await until(func():return party.state.is_empty()),"stop clears peer race state");mark("stopped")
 Engine.time_scale=1.0;get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("RACING87_NET_RESULT ",role," failures=",failures);quit(failures)
