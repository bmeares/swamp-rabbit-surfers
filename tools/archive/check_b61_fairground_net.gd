extends SceneTree
# ARCHIVED b93: same: fairground_games.gd deleted; see check_b93_party_net.py
var role:=""
var directory:=""
var failures:=0
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--dir="): directory=arg.trim_prefix("--dir=")
 call_deferred("run")
func check(value: bool,label: String):
 print("FAIRGROUND_NET ","PASS " if value else "FAIL ",role," ",label)
 if not value: failures+=1
func until(test: Callable) -> bool:
 var deadline:=Time.get_ticks_msec()+12000
 while not test.call():
  if Time.get_ticks_msec()>deadline: return false
  await process_frame
 return true
func mark(key: String): FileAccess.open(directory+"/"+key,FileAccess.WRITE).store_string("ready")
func marked(key: String) -> bool: return FileAccess.file_exists(directory+"/"+key)
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var peer:=ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(17859,1)
 else: peer.create_client("127.0.0.1",17859)
 get_multiplayer().multiplayer_peer=peer
 check(await until(func(): return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"ENet connects")
 var other: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main)
 for id in [1,other]:
  var human=fx.Human.new(); human.name=str(id); human.set_multiplayer_authority(id); main.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.name="Party"; party.main=main; main.party=party; main.add_child(party)
 var owned: Node=main.players.get_node(str(other))
 if role=="host":
  await create_timer(.5).timeout
  for kind in ["cornhole","balloon_pop","platform_climb"]:
   check(party.start_round(kind,"unity",{"participants":[{"type":"human","id":"1"},{"type":"human","id":str(other)},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]}),kind+" starts")
   party.set_physics_process(false); party.state.phase="playing"
   if kind=="balloon_pop":
    # Isolate the gold target so the valid cone cannot select a closer neighbor.
    for index in range(1,party.state.fairground.targets.size()): party.state.fairground.targets[index].live=false
   party._publish()
   check(await until(func(): return marked(kind+"_invalid")),kind+" spoof requests arrive")
   await create_timer(.15).timeout
   check(party.state.roster["1"].charge==-1.0 and party.state.roster[str(other)].charge==-1.0 and int(party.state.fairground.popped)==0,kind+" rejects other-owner, stale-round and unqualified action")
   mark(kind+"_valid")
   if kind=="cornhole":
    check(await until(func(): return party.state.fairground.shots.size()==1),"guest owns charge then toss")
    check(party.state.fairground.shots[0].id==str(other) and party.state.roster["1"].bags==6,"host bag remains untouched")
    for i in 120: party._game_module().tick(1.0/60.0,party._riders())
    party._publish()
   elif kind=="balloon_pop":
    check(await until(func(): return int(party.state.fairground.popped)==1),"guest aim + pop reaches authoritative target")
    check(party.state.roster["1"].points==0 and party.state.roster[str(other)].points==3,"gold balloon credits only its owner")
    party._publish()
   else:
    var module=party._game_module()
    check(await until(func(): return owned.position.distance_to(module.platform(1))<.2),"guest platform pose reaches host synchronizer")
    module.tick(.01,party._riders()); party._publish()
    check(party.state.roster[str(other)].step==1,"host validates remote feet-at-platform snapshot")
    check(await until(func(): return marked("platform_climb_scored")),"guest sees ordered progress")
    party._effect(str(other),"trampoline",Vector3.ZERO,Vector2.ZERO,"15.0")
   check(await until(func(): return marked(kind+"_done")),kind+" authoritative snapshot acknowledged")
   party.stop_round(); await create_timer(.25).timeout
  peer.disconnect_peer(other)
 else:
  for kind in ["cornhole","balloon_pop","platform_climb"]:
   check(await until(func(): return party.state.get("kind","")==kind and party.state.get("phase","")=="playing"),kind+" receives current-round snapshot")
   party.action_up.rpc_id(1,"use")
   party.playground_action_up.rpc_id(1,"1","use",int(party.state.round))
   party.playground_action_up.rpc_id(1,str(other),"use",int(party.state.round)-1)
   mark(kind+"_invalid")
   check(await until(func(): return marked(kind+"_valid")),kind+" invalid requests rejected")
   if kind=="cornhole":
    party.rider_action(owned,"use"); await create_timer(.15).timeout; party.rider_action(owned,"use")
    check(await until(func(): return party.state.fairground.shots.size()==1 and party.state.fairground.shots[0].landed),"settled guest bag returns in snapshot")
   elif kind=="balloon_pop":
    var target: Array=party.state.fairground.targets[0].at
    owned.position=Vector3(target[0],0,target[2]+3); owned.rotation.y=0
    await create_timer(.2).timeout; party.rider_action(owned,"use")
    check(await until(func(): return int(party.state.fairground.popped)==1),"guest receives authoritative pop")
    var before: int=party.state.roster[str(other)].points
    party._game_module().tick(1,party._riders())
    check(before==party.state.roster[str(other)].points,"guest tick cannot award points")
   else:
    owned.position=party._game_module().platform(1)
    check(await until(func(): return int(party.state.roster[str(other)].step)==1),"ordered platform progress returns to owner")
    mark("platform_climb_scored")
    check(await until(func(): return owned.velocity.y==15.0),"reliable trampoline effect changes owner velocity")
    check(main.players.get_node("1").velocity.y==0,"guest trampoline leaves host actor untouched")
   mark(kind+"_done")
  await until(func(): return peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED)
 main.queue_free(); await process_frame
 print("FAIRGROUND_NET DONE ",role," failures=",failures); quit(1 if failures else 0)
