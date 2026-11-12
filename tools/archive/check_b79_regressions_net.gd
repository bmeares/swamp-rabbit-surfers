extends "res://../tools/check_party.gd"
# ARCHIVED b93: starts bumper and jetpack_race; see check_b93_party_net.py
var role: String
var work: String
var port:=17853
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--work="): work=arg.trim_prefix("--work=")
  if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
 call_deferred("transport_run")
func until(test: Callable) -> bool:
 var end:=Time.get_ticks_msec()+12000
 while not test.call():
  if Time.get_ticks_msec()>end: return false
  await process_frame
 return true
func mark(name: String): FileAccess.open(work+"/"+name,FileAccess.WRITE).store_string("done")
func seen(name: String) -> bool: return FileAccess.file_exists(work+"/"+name)
func transport_run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(port,1)
 else: peer.create_client("127.0.0.1",port)
 get_multiplayer().multiplayer_peer=peer
 ok(await until(func(): return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (get_multiplayer().get_peers().size()>0 if role=="host" else true)),"real bumper peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var w:=World.new(); w.name="B79NetworkFixture"; root.add_child(w)
 for id in [1,guest]:
  var rider:=Rider.new(); rider.name=str(id); rider.set_multiplayer_authority(id); w.players.add_child(rider)
 var party: Node=PARTY.new(); party.name="Party"; party.main=w; w.add_child(party); party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":str(guest)},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]
 if role=="host":
  await create_timer(.25).timeout
  ok(party.start_round("bumper","unity",{"participants":crew,"items":true}),"host creates hazard arena")
  var row: Dictionary=party.state.roster[str(guest)]
  row.item="bumper_pulse"; row.ready=0; row.shield=0
  party.state.roster["1"].shield=0
  party.state.bumper.pickups[0]=7.25
  w.players.get_node("1").position=party._spawn("1",0)
  w.players.get_node(str(guest)).position=w.players.get_node("1").position+Vector3(0,0,1)
  party._publish()
  ok(await until(func(): return seen("countdown")),"guest tests countdown request")
  await create_timer(.12).timeout
  ok(row.item=="bumper_pulse" and w.players.get_node("1").knock_t==0,"server rejects raw countdown item request")
  party.state.phase="playing"; party.state.circuit_paused=true; party._publish()
  ok(await until(func(): return seen("paused")),"guest tests host pause")
  await create_timer(.12).timeout
  ok(row.item=="bumper_pulse" and w.players.get_node("1").knock_t==0,"server rejects item request while paused")
  party.state.circuit_paused=false; party._publish()
  ok(await until(func(): return row.item==""),"owned guest request consumes host item")
  ok(w.players.get_node("1").knock_t>0,"legitimate guest pulse reaches host-owned rider")
  party._publish()
  ok(await until(func(): return seen("used")),"guest sees authoritative item consumption")
  var initial_boost: float=row.boost
  row.item="bumper_boost"; row.ready=0; party.state.config.items=false; party._publish()
  ok(await until(func(): return seen("disabled")),"guest tests disabled items")
  await create_timer(.12).timeout
  ok(row.item=="bumper_boost" and row.boost==initial_boost,"server rejects stale held item with items disabled")
  party.state.config.items=true; row.eliminated=true; party._publish()
  ok(await until(func(): return seen("eliminated")),"guest tests eliminated rider")
  await create_timer(.12).timeout
  ok(row.item=="bumper_boost" and row.boost==initial_boost,"eliminated guest cannot activate item")
  row.eliminated=false; party.state.phase="results"; party._publish()
  ok(await until(func(): return seen("results")),"guest tests result screen action")
  await create_timer(.12).timeout
  ok(row.item=="bumper_boost" and row.boost==initial_boost,"results reject raw item request")
  party.stop_round(); await create_timer(.1).timeout
  ok(party.start_round("jetpack_race","unity",{"participants":crew}),"host starts expanded flight round")
  party.state.phase="playing"; party._publish()
  ok(await until(func(): return seen("flight")),"guest tests replicated flight boundary")
  ok(party.state.roster[str(guest)].points==0,"guest presentation cannot author treasure scores")
  var flight: RefCounted=party._game_module()
  var top: float=flight.ceiling_y(party.rings[0])
  var remote: Node3D=w.players.get_node(str(guest))
  remote.position=party.rings[0]+Vector3.UP*(top-party.rings[0].y+20)
  flight.tick(.1,party._riders())
  ok(await until(func(): return seen("ceiling")),"owner receives authoritative expanded-ceiling correction")
  ok(remote.position.y>top+10,"host does not move peer-owned flight body locally")
  party.stop_round()
  ok(await until(func(): return seen("stopped")),"guest receives final stop")
  peer.disconnect_peer(guest)
  await until(func(): return get_multiplayer().get_peers().is_empty())
 else:
  ok(await until(func(): return party.state.get("kind","")=="bumper" and party.state.get("phase","")=="countdown" and party.state.roster.get(str(guest),{}).get("item","")=="bumper_pulse"),"guest receives held item and countdown")
  ok(party.state.bumper.pickups.size()==6 and is_equal_approx(float(party.state.bumper.pickups[0]),7.25),"pickup refill deadlines replicate as snapshot data")
  party.action_up.rpc_id(1,"use"); mark("countdown")
  ok(await until(func(): return party.state.get("circuit_paused",false)),"host pause flag replicates")
  party.action_up.rpc_id(1,"use"); mark("paused")
  ok(await until(func(): return party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false)),"host resumes bumper")
  var before: Dictionary=party.state.roster[str(guest)].duplicate(true)
  party._bumper_game().action(str(guest),"use")
  ok(party.state.roster[str(guest)]==before,"guest cannot apply helper action locally")
  party.rider_action(w.players.get_node(str(guest)),"use")
  ok(await until(func(): return party.state.roster[str(guest)].item==""),"host item consumption replicates")
  party.action_up.rpc_id(1,"use")
  mark("used")
  ok(await until(func(): return party.state.get("config",{}).get("items",true)==false),"items-off setting replicates")
  party.action_up.rpc_id(1,"use"); mark("disabled")
  ok(await until(func(): return party.state.roster[str(guest)].eliminated),"elimination replicates")
  party.action_up.rpc_id(1,"use"); mark("eliminated")
  ok(await until(func(): return party.state.get("phase","")=="results"),"results replicate")
  party.action_up.rpc_id(1,"use"); mark("results")
  ok(await until(func(): return party.state.get("kind","")=="jetpack_race" and party.state.get("phase","")=="playing"),"expanded flight state replicates")
  var flight: RefCounted=party._game_module()
  var bounds: Rect2=flight.play_bounds()
  var points: int=party.state.roster[str(guest)].points
  var owned: Node3D=w.players.get_node(str(guest))
  owned.position=Vector3(bounds.end.x+10,party.rings[0].y,bounds.get_center().y)
  var original: Vector3=owned.position
  flight.tick(.1,party._riders())
  ok(owned.position==original and party.state.roster[str(guest)].points==points,"non-authoritative flight tick cannot rescue or award points")
  ok(bounds.size.x>200 and bounds.size.y>200,"larger flight envelope reconstructs on guest")
  var top: float=flight.ceiling_y(party.rings[0])
  owned.position=Vector3(party.rings[0].x,top+20,party.rings[0].z); owned.velocity.y=9
  mark("flight")
  ok(await until(func(): return owned.position.y<=top+.001),"remote owner applies host world-height ceiling")
  ok(owned.velocity.y<=0,"remote correction stops upward velocity")
  mark("ceiling")
  await until(func(): return party.state.is_empty()); mark("stopped")
  await until(func(): return peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED)
 w.queue_free(); await process_frame; peer.close()
 print("B79_REGRESSION_NET ",role," failures=",fails)
 quit(fails)
