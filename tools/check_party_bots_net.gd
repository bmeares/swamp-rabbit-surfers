extends SceneTree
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
  for kind in ["ctf","soccer","jetpack_race","jetpack_battle"]:
   check(party.start_round(kind,"unity"),kind+" host starts")
   party.state.phase="playing"; party._publish()
   check(await until(func(): return FileAccess.file_exists(directory+"/"+kind)),kind+" guest acknowledges bots and state")
   if kind=="jetpack_battle":
    check(await until(func(): return party.projectiles.any(func(shot): return shot.owner==str(other) and shot.vel.y>1)),"guest camera pitch reaches host-owned airborne projectile")
   party.stop_round()
   await create_timer(.25).timeout
  check(await until(func(): return FileAccess.file_exists(directory+"/stopped")),"guest cleans up borrowed actors")
  peer.disconnect_peer(other)
 else:
  for kind in ["ctf","soccer","jetpack_race","jetpack_battle"]:
   var received:=await until(func(): return party.state.get("kind","")==kind and party.state.get("phase","")=="playing" and party.state.get("bot_poses",{}).size()==4)
   check(received,kind+" replicated roster and four bot poses")
   if not received: break
   check(party._bots.actors.size()==4,kind+" creates four peer visuals")
   var bot: Node=party._bots.actors.values()[0]
   check(bot.remote_ready and not bot.is_multiplayer_authority() and bot.get_node_or_null("Sync")==null,kind+" client renders host-owned snapshot actors")
   if kind in ["ctf","soccer"]:
    check(party.state.team_game.scores.size()==2 and party.state.roster[str(other)].has("team"),kind+" team objective state replicates")
   else: check(bot.mode=="jetpack" and main.players.get_node(str(other)).mode=="jetpack",kind+" peer flight mode prepared")
   if kind=="jetpack_battle":
    var owned: Node=main.players.get_node(str(other))
    owned.cam=Camera3D.new(); owned.add_child(owned.cam)
    owned.cam.look_at(owned.cam.global_position+Vector3(0,5,-8))
    party.rider_action(owned,"use")
   FileAccess.open(directory+"/"+kind,FileAccess.WRITE).store_string("ready")
  check(await until(func(): return party.state.is_empty() and party._bots.actors.is_empty()),"stop removes peer bots")
  FileAccess.open(directory+"/stopped",FileAccess.WRITE).store_string("ready")
  await until(func(): return peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED)
 main.queue_free(); await process_frame
 print("PARTY_BOTS_NET DONE ",role," failures=",failures); quit(1 if failures else 0)
