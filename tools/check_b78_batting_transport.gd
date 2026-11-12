extends "res://../tools/check_party.gd"
var role: String
var work: String
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--work="): work=arg.trim_prefix("--work=")
 call_deferred("transport_run")
func until(test: Callable) -> bool:
 var end:=Time.get_ticks_msec()+10000
 while not test.call():
  if Time.get_ticks_msec()>end: return false
  await process_frame
 return true
func transport_run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(17852,1)
 else: peer.create_client("127.0.0.1",17852)
 get_multiplayer().multiplayer_peer=peer
 ok(await until(func(): return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (get_multiplayer().get_peers().size()>0 if role=="host" else true)),"real batting peers connected")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var w:=World.new(); w.name="BattingFixture"; root.add_child(w)
 for id in [1,guest]:
  var rider:=Rider.new(); rider.name=str(id); rider.set_multiplayer_authority(id); w.players.add_child(rider)
 var party: Node=PARTY.new(); party.name="Party"; party.main=w; w.add_child(party); party.set_physics_process(false)
 if role=="host":
  await create_timer(.3).timeout
  ok(party.start_round("baseball","unity",{"participants":[{"type":"human","id":"1"},{"type":"human","id":str(guest)}]}),"authoritative derby starts")
  party.state.phase="playing"; party.state.elapsed=2.35; party._publish()
  ok(await until(func(): return FileAccess.file_exists(work+"/invalid")),"guest sends invalid timestamp and stale round")
  await create_timer(.1).timeout
  ok(party.state.roster[str(guest)].points==0 and party.state.roster["1"].points==0,"invalid packets cannot score for either participant")
  FileAccess.open(work+"/valid",FileAccess.WRITE).store_string("go")
  ok(await until(func(): return party.state.roster[str(guest)].points==3),"bounded delayed swing scores a home run on host")
  party._publish()
  ok(await until(func(): return FileAccess.file_exists(work+"/done")),"guest receives replicated home-run score")
  await create_timer(.1).timeout
  ok(party.state.roster[str(guest)].points==3 and party.state.roster["1"].points==0,"duplicate packet cannot score twice or affect host")
  party.stop_round(); await create_timer(.2).timeout
 else:
  ok(await until(func(): return party.state.get("kind","")=="baseball" and party.state.get("phase","")=="playing"),"guest receives batting snapshot")
  party.batting_swing_up.rpc_id(1,int(party.state.round)-1,2.1)
  party.batting_swing_up.rpc_id(1,int(party.state.round),NAN)
  FileAccess.open(work+"/invalid",FileAccess.WRITE).store_string("sent")
  ok(await until(func(): return FileAccess.file_exists(work+"/valid")),"host confirms invalid packets rejected")
  party.batting_swing_up.rpc_id(1,int(party.state.round),2.1)
  party.batting_swing_up.rpc_id(1,int(party.state.round),2.1)
  ok(await until(func(): return int(party.state.roster.get(str(guest),{}).get("points",0))==3),"guest sees authoritative compensated home run")
  FileAccess.open(work+"/done",FileAccess.WRITE).store_string("done")
  await until(func(): return party.state.is_empty())
 w.free(); peer.close(); print("B78_BATTING_TRANSPORT ",role," failures=",fails)
 quit(fails)
