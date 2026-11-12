extends SceneTree
# ARCHIVED b93: iterates unreachable kinds (had no runner left); see check_b93_party_net.py, check_fort_roles_net.py
var role:=""
var directory:=""
var failures:=0
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--dir="): directory=arg.trim_prefix("--dir=")
 call_deferred("run")
func check(ok: bool,label: String):
 print("PARTY_BOTS_NET ","PASS " if ok else "FAIL ",role," ",label)
 if not ok: failures+=1
func until(test: Callable) -> bool:
 var deadline:=Time.get_ticks_msec()+12000
 while not test.call():
  if Time.get_ticks_msec()>deadline: return false
  await process_frame
 return true
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var peer:=ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(17853,1)
 else: peer.create_client("127.0.0.1",17853)
 get_multiplayer().multiplayer_peer=peer
 var connected:=await until(func(): return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true))
 check(connected,"connected")
 if not connected: quit(1); return
 var other: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main)
 for id in [1,other]:
  var human=fx.Human.new(); human.name=str(id); human.set_multiplayer_authority(id); main.players.add_child(human)
 var floor:=StaticBody3D.new(); var collision:=CollisionShape3D.new(); var box:=BoxShape3D.new()
 box.size=Vector3(10000,1,10000); collision.shape=box; collision.position.y=-.5; floor.add_child(collision); main.add_child(floor)
 var party=load("res://party/competition.gd").new(); party.name="Party"; party.main=main; main.party=party; main.add_child(party)
 if role=="host":
  await create_timer(.5).timeout
  for kind in ["ctf","soccer","jetpack_race","jetpack_battle","manhunt","crown_chase","bulldog"]:
   check(party.start_round(kind,"unity",{"participants":[{"type":"human","id":"1"},{"type":"human","id":str(other)},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}),kind+" host starts")
   party.state.phase="playing"
   if kind in ["ctf","manhunt","crown_chase","bulldog"]:
    party.set_physics_process(false)
    for bot in party._bots.actors.values(): bot.set_physics_process(false)
    party.state.roster[str(other)].knock_until=float(party.state.elapsed)+1.9
   party._publish()
   if kind in ["manhunt","crown_chase","bulldog"]:
    check(await until(func(): return FileAccess.file_exists(directory+"/"+kind+"_invalid")),kind+" invalid requests arrive")
    await create_timer(.2).timeout
    check(float(party.state.roster["1"].dive_until)==0 and float(party.state.roster[str(other)].dive_until)==0,kind+" rejects other-owner, stale-round and recovering actor dive")
    party.state.roster[str(other)].knock_until=0
    if kind=="bulldog": party.state.playground.wave_pause=0
    party._publish()
    FileAccess.open(directory+"/"+kind+"_validated",FileAccess.WRITE).store_string("ready")
    check(await until(func(): return float(party.state.roster[str(other)].dive_until)>float(party.state.elapsed)),kind+" accepts owned current-round dive")
    check(float(party.state.roster["1"].dive_until)==0,kind+" remote dive leaves host actor untouched")
    party._publish()
   check(await until(func(): return FileAccess.file_exists(directory+"/"+kind)),kind+" guest acknowledges bots and state")
   if kind=="ctf":
    var module=party._game_module()
    var local: Node=party._riders()["1"]; var remote: Node=party._riders()[str(other)]
    local.global_position=module._base(1); remote.global_position=module._base(0)
    module.tick(.1,{"1":local,str(other):remote})
    check(party.state.team_game.flags[0].carrier==str(other) and party.state.team_game.flags[1].carrier=="1","remote player picks up enemy flag while own flag stolen")
    remote.global_position=module._base(1); local.global_position=party._ground(module.CENTER)
    module.tick(.1,{"1":local,str(other):remote}); party._publish()
    check(party.state.team_game.scores[1]==1,"host accepts remote carrier delivery while own flag away")
    check(await until(func(): return FileAccess.file_exists(directory+"/ctf_capture")),"guest acknowledges real capture score and flag reset")
   if kind=="bulldog":
    party._game_module()._end_heat(); party.state.playground.heat_pause=0
    party._game_module()._begin_heat(party._riders()); party._publish()
    check(await until(func(): return FileAccess.file_exists(directory+"/bulldog_heat2")),"second heat rejoin and score snapshot acknowledged")
   if kind=="jetpack_battle":
    check(await until(func(): return party.projectiles.any(func(shot): return shot.owner==str(other) and shot.vel.y>1)),"guest camera pitch reaches host-owned airborne projectile")
   party.stop_round()
   await create_timer(.25).timeout
  check(await until(func(): return FileAccess.file_exists(directory+"/stopped")),"guest cleans up borrowed actors")
  peer.disconnect_peer(other)
 else:
  for kind in ["ctf","soccer","jetpack_race","jetpack_battle","manhunt","crown_chase","bulldog"]:
   var received:=await until(func(): return party.state.get("kind","")==kind and party.state.get("phase","")=="playing" and party.state.get("bot_poses",{}).size()==4)
   check(received,kind+" replicated roster and four bot poses")
   if not received: break
   check(party._bots.actors.size()==4,kind+" creates four peer visuals")
   var bot: Node=party._bots.actors.values()[0]
   check(bot.remote_ready and not bot.is_multiplayer_authority() and bot.get_node_or_null("Sync")==null,kind+" client renders host-owned snapshot actors")
   if kind in ["ctf","soccer"]:
    check(party.state.team_game.scores.size()==2 and party.state.roster[str(other)].has("team"),kind+" team objective state replicates")
   elif kind in ["manhunt","crown_chase","bulldog"]:
    check(party.state.playground.has("holder") and party.state.playground.has("wave") and party.state.roster[str(other)].has("searcher"),kind+" objective roles and wave snapshot replicate")
    check(bot.mode=="walk" and main.players.get_node(str(other)).mode=="walk",kind+" peer on-foot mode prepared")
    check(float(party.state.roster[str(other)].knock_until)>float(party.state.elapsed),kind+" host recovery timer replicates")
    party.playground_action_up.rpc_id(1,str(other),"use",int(party.state.round))
    party.playground_action_up.rpc_id(1,"1","use",int(party.state.round))
    party.playground_action_up.rpc_id(1,str(other),"use",int(party.state.round)-1)
    FileAccess.open(directory+"/"+kind+"_invalid",FileAccess.WRITE).store_string("ready")
    check(await until(func(): return FileAccess.file_exists(directory+"/"+kind+"_validated")),kind+" host rejects spoofed requests")
    party.rider_action(main.players.get_node(str(other)),"use")
    check(await until(func(): return float(party.state.roster[str(other)].dive_until)>float(party.state.elapsed)),kind+" accepted remote dive snapshot returns")
   else: check(bot.mode=="jetpack" and main.players.get_node(str(other)).mode=="jetpack",kind+" peer flight mode prepared")
   if kind=="jetpack_battle":
    var owned: Node=main.players.get_node(str(other))
    owned.cam=Camera3D.new(); owned.add_child(owned.cam)
    owned.cam.look_at(owned.cam.global_position+Vector3(0,5,-8))
    party.rider_action(owned,"use")
   FileAccess.open(directory+"/"+kind,FileAccess.WRITE).store_string("ready")
   if kind=="ctf":
    check(await until(func(): return int(party.state.team_game.scores[1])==1),"remote team capture score replicates")
    check(party.state.team_game.flags.all(func(flag): return flag.home and flag.carrier==""),"capture resets both flags on replica")
    party._game_module().tick(1,party._riders())
    check(party.state.team_game.scores==[0,1],"guest tick cannot add objective scores")
    FileAccess.open(directory+"/ctf_capture",FileAccess.WRITE).store_string("ready")
   if kind=="bulldog":
    check(await until(func(): return int(party.state.playground.get("heat",0))==2),"second heat replicates while same match continues")
    check(int(party.state.playground.total_heats)==3 and party.state.roster.values().filter(func(row): return row.searcher).size()==1,"three-heat roles reset on client")
    check(party.state.roster.values().any(func(row): return int(row.points)>=3),"cumulative heat score replicates")
    FileAccess.open(directory+"/bulldog_heat2",FileAccess.WRITE).store_string("ready")
  check(await until(func(): return party.state.is_empty() and party._bots.actors.is_empty()),"stop removes peer bots")
  FileAccess.open(directory+"/stopped",FileAccess.WRITE).store_string("ready")
  await until(func(): return peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED)
 main.queue_free(); await process_frame
 print("PARTY_BOTS_NET DONE ",role," failures=",failures); quit(1 if failures else 0)
