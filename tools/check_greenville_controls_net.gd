extends SceneTree
var role:=""
var work:=""
var port:=0
var failures:=0
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--work="): work=arg.trim_prefix("--work=")
  if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
 call_deferred("run")
func check(value: bool,label: String):
 print("CUP_CONTROLS_NET ",role," ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func until(test: Callable) -> bool:
 var end:=Time.get_ticks_msec()+10000
 while not test.call() and Time.get_ticks_msec()<end: await process_frame
 return bool(test.call())
func mark(id: String): FileAccess.open(work+"/"+id,FileAccess.WRITE).store_string("ready")
func seen(id: String) -> bool: return FileAccess.file_exists(work+"/"+id)
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(port,1)
 else: peer.create_client("127.0.0.1",port)
 get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"real transport connects")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var fx=load("res://../tools/physics_toybox_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 for id in [1,guest]:
  var rider=fx.Human.new(); rider.name=str(id); world.players.add_child(rider); rider.position=Vector3(1.7,0,0) if id==1 else Vector3.ZERO
 var party=fx.Party.new(); party.name="Party"; party.main=world; world.party=party
 party.state.roster={"1":{"eliminated":false,"team":0},str(guest):{"eliminated":false,"team":1}}
 world.add_child(party)
 var box: Node=party.toybox()
 for kind in ["soccer","baseball","manhunt"]: # b93: the reachable calm events; the Market Relay basket branches below are never entered (kind gone)
  if role=="host":
   box.reset(); party.state.kind=kind; party.state.round+=1
   box.spawn_prop("sports_ball","ball",Vector3(0,1,-1),{"grabbable":true})
   check(await until(func():return seen(kind+"_grab")),kind+" guest sends direct forbidden toybox RPC")
   await create_timer(.15).timeout
   check(box.held_prop(str(guest))=="" and box.held_player(str(guest))=="" and box.held_by("1")=="",kind+" raw RPC cannot grab a ball or player")
   party.state.roster[str(guest)].eliminated=true
   check(await until(func():return seen(kind+"_ghost")),kind+" eliminated guest attempts raw ghost RPC")
   await create_timer(.15).timeout
   check(party.state.toybox.props.size()==1 and party.state.toybox.ghost_ready.is_empty(),kind+" raw RPC cannot create eliminated mischief")
   party.state.roster[str(guest)].eliminated=false
   if kind=="market_relay":
    box.remove_prop("sports_ball")
    box.spawn_prop("market_basket_guest","basket",Vector3(0,1,-1),{"hold_seconds":180,"data":{"team":1}})
    check(await until(func():return box.held_prop(str(guest))=="market_basket_guest"),"owned guest can carry its own tagged Market basket")
    check(not box.grab_prop("1","market_basket_guest",true),"forced host API cannot transfer a rival team's basket")
    check(float(box.prop_state("market_basket_guest").held_until)-float(party.state.elapsed)>170,"full-event basket hold duration is authoritative")
    check(await until(func():return seen("market_held")),"guest sees same basket ownership and lifetime")
  else:
   check(await until(func():return party.state.kind==kind and not box.prop_state("sports_ball").is_empty() and not party.state.roster[str(guest)].eliminated),kind+" authoritative event snapshot arrives")
   var round_id: int=party.state.round
   box.action_up.rpc_id(1,str(guest),round_id,"interact",Vector3.FORWARD)
   box.action_up.rpc_id(1,"1",round_id,"interact",Vector3.FORWARD)
   mark(kind+"_grab")
   check(await until(func():return party.state.roster[str(guest)].eliminated),kind+" eliminated snapshot arrives")
   box.action_up.rpc_id(1,str(guest),round_id,"ghost",Vector3.FORWARD); mark(kind+"_ghost")
   if kind=="market_relay":
    check(await until(func():return not box.prop_state("market_basket_guest").is_empty() and not party.state.roster[str(guest)].eliminated),"same-team basket becomes available")
    await create_timer(.12).timeout
    box.action_up.rpc_id(1,str(guest),round_id,"interact",Vector3.FORWARD)
    check(await until(func():return box.held_prop(str(guest))=="market_basket_guest"),"legal Market pickup replicates")
    check(box.body("market_basket_guest").freeze and box.prop_state("market_basket_guest").hold_seconds==180,"client carries inert bounded basket proxy")
    mark("market_held")
 if role=="host":
  party.state.phase="results"; box.reset()
  check(await until(func():return seen("cleaned")),"client acknowledges cleanup")
 else:
  check(await until(func():return party.state.phase=="results" and box._state().get("props",{}).is_empty()),"all props removed at end of guarded session")
  mark("cleaned")
 await create_timer(.15).timeout
 get_multiplayer().multiplayer_peer=null; box.reset(); world.queue_free(); await process_frame
 print("CUP_CONTROLS_NET_RESULT ",role," failures=",failures); quit(failures)
