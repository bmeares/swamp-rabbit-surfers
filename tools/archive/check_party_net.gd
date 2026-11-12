extends "res://../tools/check_party.gd"
# ARCHIVED b93: asserts bumper, race and the removed weapon-rack shootout; see check_b93_party_net.py
var role := ""
var dir := ""
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--dir="): dir=arg.trim_prefix("--dir=")
 call_deferred("net_run")
func until(test: Callable) -> bool:
 var end := Time.get_ticks_msec()+15000
 while not test.call():
  if Time.get_ticks_msec()>end: return false
  await process_frame
 return true
func net_run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var peer := ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(17851,2)
 else: peer.create_client("127.0.0.1",17851)
 get_multiplayer().multiplayer_peer=peer
 var ready := await until(func(): return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (get_multiplayer().get_peers().size()>0 if role=="host" else true))
 ok(ready,"network connected")
 var client_id := get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var w := World.new()
 w.name="PartyFixture"
 root.add_child(w)
 for id in [1,client_id]:
  var r := Rider.new()
  r.name=str(id)
  r.set_multiplayer_authority(id)
  w.players.add_child(r)
 var party: Node=PARTY.new()
 party.main=w
 w.add_child(party)
 if role=="host":
  await create_timer(0.6).timeout
  for id in range(1001,1005):
   var rider:=Rider.new()
   rider.name=str(id)
   w.players.add_child(rider)
  party.start_round("shootout","falls",{"circuit_rounds":6,"twist":"extra_hop","playlist":[{"kind":"shootout","course":"falls"},{"kind":"race","course":"falls"},{"kind":"bumper","course":"falls"},{"kind":"shootout","course":"falls"},{"kind":"race","course":"falls"},{"kind":"bumper","course":"falls"}]})
  ok(party.state.roster.size()==6,"six-player authoritative roster")
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_ready")),"client received countdown")
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_countdown")),"countdown updates replicate before GO")
  party.state.phase="playing"
  party._publish()
  ok(await until(func(): return not party.projectiles.is_empty()),"guest firing routed to host")
  party._effect(str(client_id),"hit",Vector3.ZERO,Vector2(18,0))
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_hit")),"guest applied authoritative recoil")
  var held_elapsed: float=party.state.elapsed
  var held_remaining: float=party.state.remaining
  var held_round: int=party.state.round
  var held_scores: Dictionary=party.scores.duplicate()
  paused=true
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_paused")),"host menu pause reaches guest movement lock")
  var held_shots: int=party.projectiles.size()
  party.state.roster[str(client_id)].ready=0.0
  party._action(str(client_id),"use")
  await create_timer(0.25).timeout
  ok(party.projectiles.size()==held_shots and party.state.elapsed==held_elapsed and party.state.remaining==held_remaining,"host pause holds clock and rejects guest firing")
  paused=false
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_resumed")),"host resume unlocks guests")
  ok(party.state.round==held_round and party.scores==held_scores,"pause resume preserves round and standings")
  party.set_physics_process(false)
  party._finish()
  FileAccess.open(dir+"/results_ready",FileAccess.WRITE).store_string("ready")
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_results")),"results replicated")
  ok(await until(func(): return party.state.votes.get(str(client_id),"")=="unity"),"host receives owned guest ballot")
  ok(party.state.votes.size()==1 and not party.state.votes.has("1") and party.state.next_in==4.0,"spoof invalid stale packets rejected without extending results")
  ok(await until(func(): return FileAccess.file_exists(dir+"/late_received")),"late spectator receives results and replicated guest ballot")
  var late_id:=0
  for id in get_multiplayer().get_peers():
   if id!=client_id: late_id=id
  var late_rider:=Rider.new()
  late_rider.name=str(late_id)
  late_rider.set_multiplayer_authority(late_id)
  w.players.add_child(late_rider)
  party._physics_process(4.1)
  ok(party.state.course=="unity" and party.state.config.playlist.size()==6,"host resolves network vote over authored race course at unchanged deadline")
  ok(party.state.roster.size()==6 and str(late_id) in party.state.spectators,"seventh online friend explicitly spectates")
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_next") and FileAccess.file_exists(dir+"/late_next")),"automatic next stage replicated to guests")
  w.players.get_node("1001").queue_free()
  await process_frame
  party.state.phase="playing"
  party._finish()
  party._physics_process(4.1)
  ok(party.state.kind=="bumper" and party.state.roster.has(str(late_id)),"online spectator enters free next-stage slot")
  ok(await until(func(): return FileAccess.file_exists(dir+"/late_entered")),"late peer prepares new active stage")
  for stage in range(3,7):
   party.state.phase="playing"
   party._finish()
   if stage<6: party.advance_stage()
  ok(party.state.cup_complete and party.state.stage_number==6,"host completes six-stage cup")
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_cup") and FileAccess.file_exists(dir+"/late_cup")),"cup podium reaches playing and late peers")
  ok(party.rematch() and party.state.stage_number==1 and party.scores.is_empty(),"host restarts cup with fresh totals")
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_restart") and FileAccess.file_exists(dir+"/late_restart")),"cup restart reaches all peers")
  party.stop_round()
  ok(await until(func(): return FileAccess.file_exists(dir+"/client_stopped") and FileAccess.file_exists(dir+"/late_stopped")),"all guests acknowledge final stop before ENet shutdown")
  peer.disconnect_peer(client_id)
  ok(await until(func(): return client_id not in get_multiplayer().get_peers()),"first guest disconnect completes before closing remaining peer")
  await create_timer(0.1).timeout
  peer.disconnect_peer(late_id)
  ok(await until(func(): return get_multiplayer().get_peers().is_empty()),"remaining spectator disconnect completes")
  await create_timer(0.25).timeout
 elif role=="late":
  ok(await until(func(): return party.state.get("phase","")=="results"),"late join receives authoritative results")
  ok(not party.state.roster.has(str(client_id)) and w.players.get_node(str(client_id)).party_stats.is_empty(),"late join spectates until rematch")
  ok(await until(func(): return party.state.votes.values().has("unity")),"late spectator receives replicated ballot")
  party.vote_up.rpc_id(1,str(client_id),"falls",int(party.state.round))
  party.vote_up.rpc_id(1,"1","falls",int(party.state.round))
  party.request_state.rpc_id(1)
  await create_timer(0.1).timeout
  ok(party.state.votes.size()==1 and not party.state.votes.has(str(client_id)),"late spectator and host impersonation ballots rejected")
  FileAccess.open(dir+"/late_received",FileAccess.WRITE).store_string("late")
  ok(await until(func(): return party.state.get("kind","")=="race"),"late spectator receives automatic stage")
  ok(party.state.roster.size()==6 and str(client_id) in party.state.spectators,"late seventh sees full roster and spectator status")
  FileAccess.open(dir+"/late_next",FileAccess.WRITE).store_string("next")
  ok(await until(func(): return party.state.get("kind","")=="bumper" and party.state.roster.has(str(client_id))),"late spectator enters next stage when spot opens")
  ok(not w.players.get_node(str(client_id)).party_stats.is_empty(),"promoted late peer receives active tuning")
  FileAccess.open(dir+"/late_entered",FileAccess.WRITE).store_string("entered")
  ok(await until(func(): return party.state.get("cup_complete",false)),"late peer receives final cup podium")
  FileAccess.open(dir+"/late_cup",FileAccess.WRITE).store_string("cup")
  ok(await until(func(): return party.state.get("stage_number",0)==1),"late peer receives fresh cup restart")
  FileAccess.open(dir+"/late_restart",FileAccess.WRITE).store_string("restart")
  ok(await until(func(): return party.state.is_empty()),"spectator sees round stop")
  FileAccess.open(dir+"/late_stopped",FileAccess.WRITE).store_string("stop")
  ok(await until(func(): return peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED),"late peer closes gracefully after final state")
 else:
  ok(await until(func(): return party.active()),"received host round")
  ok(party.state.kind=="shootout" and party.state.roster.has(str(client_id)),"shared roster and mode")
  ok(party.state.config.circuit_rounds==6 and party.state.config.twist=="extra_hop" and w.players.get_node(str(client_id)).air_hops_max==2,"cup format and extra-hop rules replicate")
  FileAccess.open(dir+"/client_ready",FileAccess.WRITE).store_string("ready")
  ok(await until(func(): return party.state.countdown<3.0 and party.state.phase=="countdown"),"guest sees countdown progress before GO")
  FileAccess.open(dir+"/client_countdown",FileAccess.WRITE).store_string("countdown")
  ok(await until(func(): return party.state.phase=="playing"),"host released countdown")
  party.rider_action(w.players.get_node(str(client_id)),"use")
  ok(await until(func(): return w.players.get_node(str(client_id)).knock_t>0),"owner receives remote hit")
  FileAccess.open(dir+"/client_hit",FileAccess.WRITE).store_string("hit")
  ok(await until(func(): return party.state.get("circuit_paused",false)),"guest receives host pause flag")
  var owned: Node=w.players.get_node(str(client_id))
  var held_position: Vector3=owned.position
  ok(owned.party_locked and not paused,"host pause locks guest without pausing its own menus")
  party.rider_action(owned,"use")
  FileAccess.open(dir+"/client_paused",FileAccess.WRITE).store_string("paused")
  ok(await until(func(): return not party.state.get("circuit_paused",false)),"guest receives host resume")
  ok(not owned.party_locked and owned.position==held_position,"resume unlocks without respawning rider")
  FileAccess.open(dir+"/client_resumed",FileAccess.WRITE).store_string("resumed")
  ok(await until(func(): return party.state.phase=="results"),"received results")
  var result_round:int=party.state.round
  party.vote_up.rpc_id(1,"1","falls",result_round)
  party.vote_up.rpc_id(1,str(client_id),"invalid",result_round)
  party.vote_up.rpc_id(1,str(client_id),"falls",result_round-1)
  party.vote_course(w.players.get_node(str(client_id)),"unity")
  ok(await until(func(): return party.state.votes.get(str(client_id),"")=="unity"),"guest sees authoritative ballot replication")
  ok(party.state.votes.size()==1 and party.state.next_in==4.0,"guest sees rejected spoof invalid and stale ballots")
  party._physics_process(10)
  ok(not party.advance_stage() and party.state.round==result_round,"guest cannot advance results clock")
  FileAccess.open(dir+"/client_results",FileAccess.WRITE).store_string("results")
  ok(await until(func(): return party.state.get("kind","")=="race" and party.state.round>result_round),"guest receives host automatic next stage")
  FileAccess.open(dir+"/client_next",FileAccess.WRITE).store_string("next")
  ok(await until(func(): return party.state.get("cup_complete",false)),"guest receives final cup standings")
  var final_round: int=party.state.round
  party._physics_process(30)
  ok(not party.advance_stage() and not party.rematch() and party.state.round==final_round,"guest cannot restart or advance final cup podium")
  FileAccess.open(dir+"/client_cup",FileAccess.WRITE).store_string("cup")
  ok(await until(func(): return party.state.get("stage_number",0)==1 and party.scores.is_empty()),"guest receives cup restart with reset totals")
  FileAccess.open(dir+"/client_restart",FileAccess.WRITE).store_string("restart")
  ok(await until(func(): return party.state.is_empty()),"stop replicated and restored exploration")
  FileAccess.open(dir+"/client_stopped",FileAccess.WRITE).store_string("stop")
  ok(await until(func(): return peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED),"guest closes gracefully after final state")
 print("PARTY NET ",role," ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
