extends SceneTree
var role:=""
var work:=""
var port:=17931
var failures:=0
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--work="): work=arg.trim_prefix("--work=")
  if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
 call_deferred("run")
func check(ok: bool,label: String):
 print("TOYBOX_NET ",role," ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func until(test: Callable) -> bool:
 var end:=Time.get_ticks_msec()+10000
 while not test.call():
  if Time.get_ticks_msec()>end: return false
  await process_frame
 return true
func mark(label: String): FileAccess.open(work+"/"+label,FileAccess.WRITE).store_string("ok")
func seen(label: String) -> bool: return FileAccess.file_exists(work+"/"+label)
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 if role=="host": peer.create_server(port,1)
 else: peer.create_client("127.0.0.1",port)
 get_multiplayer().multiplayer_peer=peer
 check(await until(func(): return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"real ENet peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id()
 var fx=load("res://../tools/physics_toybox_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world; fx.new().floor_at(world)
 for id in [1,guest]:
  var rider=fx.Human.new(); rider.name=str(id); world.players.add_child(rider); rider.set_physics_process(true); rider.simulate=true
  rider.position=Vector3(1.7,0,0) if id==1 else Vector3.ZERO
 var party=fx.Party.new(); party.name="Party"; party.main=world; world.party=party
 party.state.phase="countdown"; party.state.roster={"1":{"eliminated":false},str(guest):{"eliminated":false}}
 world.add_child(party)
 var toys: Node=party.toybox(); var local: Node3D=world.players.get_node(str(guest)); var host_rider: Node3D=world.players.get_node("1")
 if role=="host":
  toys.spawn_prop("net_ball","ball",Vector3(0,1,-1),{"radius":.4,"data":{"goal":2}})
  check(await until(func(): return seen("countdown")),"guest attempts countdown grab")
  await create_timer(.15).timeout
  check(toys.held_prop(str(guest))=="","host rejects countdown RPC")
  party.state.phase="playing"; party.state.circuit_paused=true
  check(await until(func(): return seen("paused")),"guest attempts paused grab")
  await create_timer(.15).timeout
  check(toys.held_prop(str(guest))=="","host rejects paused RPC")
  party.state.circuit_paused=false
  check(await until(func(): return toys.held_prop(str(guest))=="net_ball"),"owned guest request grabs host-simulated prop")
  check(await until(func(): return seen("held")),"guest sees carried prop")
  check(toys.held_prop("1")=="","spoofed host rider request rejected")
  check(await until(func(): return toys.prop_state("net_ball").last_thrower==str(guest) and toys.held_prop(str(guest))==""),"owned throw reaches server")
  check(await until(func(): return seen("thrown")),"guest sees host throw snapshot")
  toys.remove_prop("net_ball")
  check(toys.grab_player("1",str(guest)),"host holds peer-owned player")
  check(await until(func(): return seen("carried")),"peer applies own carried movement")
  var original: Vector3=local.position
  toys.release("1",true,Vector3.FORWARD)
  check(await until(func(): return seen("launched")),"peer validates persistent throw motion")
  check(not toys.grab_player("1",str(guest)),"host enforces thrown player immunity")
  check(await until(func(): return seen("recovered")),"peer recovers control after bounded throw")
  # The owner's local timer and the host's authoritative timer can finish on
  # adjacent physics frames. A file barrier observes the former, not the latter.
  var recovery_started:=Time.get_ticks_msec()
  if not toys._active(str(guest)):
   print("TOYBOX_RECOVERY_BOUNDARY host_at=",party.state.elapsed," throw_until=",party.state.toybox.players[str(guest)].throw_until," remote_throw_t=",local._toybox_throw_t)
  var recovered: bool=await until(func():return toys._active(str(guest)))
  check(recovered and Time.get_ticks_msec()-recovery_started<500,"recovered remote player regains server pickup eligibility at the authoritative boundary")
  party.state.roster[str(guest)].eliminated=true; local.party_locked=true
  check(await until(func(): return seen("ghost")),"eliminated guest tries limited mischief")
  await create_timer(.2).timeout
  var count:=0
  for row in party.state.toybox.props.values():
   if row.kind=="mischief": count+=1
  check(count==1 and toys.held_prop(str(guest))=="","ghost request makes exactly one host-owned projectile")
  check(party.state.toybox.ghost_ready.has(str(guest)),"ghost cooldown is authoritative snapshot state")
  party.state.phase="results"
  check(await until(func(): return seen("results")),"guest attempts results action")
  await create_timer(.15).timeout
  check(party.state.toybox.props.size()==1,"results cannot spawn more ghost props")
  toys.reset()
  check(await until(func(): return seen("reset")),"guest sees round cleanup")
 else:
  check(await until(func(): return not toys.prop_state("net_ball").is_empty()),"guest receives real prop snapshot")
  check(toys.body("net_ball").freeze and toys.prop_state("net_ball").data.goal==2,"client gets inert proxy and data payload")
  toys.action_up.rpc_id(1,str(guest),12,"interact",Vector3.FORWARD); mark("countdown")
  check(await until(func(): return party.state.circuit_paused),"host pause arrives")
  toys.action_up.rpc_id(1,str(guest),12,"interact",Vector3.FORWARD); mark("paused")
  check(await until(func(): return party.state.phase=="playing" and not party.state.circuit_paused),"host resumes")
  check(not toys.grab_or_throw(str(guest)) and not toys.ghost_action(str(guest)),"client cannot author prop changes")
  toys.action_up.rpc_id(1,"1",12,"interact",Vector3.FORWARD)
  await create_timer(.12).timeout
  toys.request_action(local,"interact",Vector3.FORWARD)
  check(await until(func(): return toys.held_prop(str(guest))=="net_ball"),"owned request and holder replicate")
  check(toys.body("net_ball").get_collision_exceptions().has(local),"carried client proxy cannot obstruct its own holder")
  mark("held"); await create_timer(.13).timeout
  toys.request_action(local,"interact",Vector3.FORWARD)
  check(await until(func(): return toys.prop_state("net_ball").get("last_thrower","")==str(guest)),"throw credit replicates")
  check(toys._vec(toys.prop_state("net_ball").velocity).length()>5 and toys.body("net_ball").freeze,"snapshot carries velocity while client proxy stays inert")
  mark("thrown")
  check(await until(func(): return local.toybox_holder=="1"),"server hold reaches target owner")
  await create_timer(.25).timeout
  check(local.position.distance_to(host_rider.position)<2.3,"owner sweeps its own carried capsule")
  mark("carried")
  check(await until(func(): return local._toybox_throw_t>.4),"server throw reaches target owner")
  var at: Vector3=local.position
  await create_timer(.2).timeout
  check(local.toybox_holder=="" and local.position.z<at.z-.8 and local.velocity.z< -4,"peer throw velocity survives multiple movement frames")
  check(host_rider.position.distance_to(Vector3(1.7,0,0))<.1,"peer does not move other rider authority")
  mark("launched")
  check(await until(func(): return local._toybox_throw_t<=0),"owner regains control after throw")
  mark("recovered")
  check(await until(func(): return party.state.roster[str(guest)].eliminated),"elimination snapshot arrives")
  toys.action_up.rpc_id(1,str(guest),12,"interact",Vector3.FORWARD)
  toys.action_up.rpc_id(1,str(guest),12,"ghost",Vector3.FORWARD)
  await create_timer(.13).timeout
  toys.action_up.rpc_id(1,str(guest),12,"ghost",Vector3.FORWARD)
  mark("ghost")
  check(await until(func(): return party.state.phase=="results"),"results snapshot arrives")
  toys.action_up.rpc_id(1,str(guest),12,"ghost",Vector3.FORWARD); mark("results")
  check(await until(func(): return toys._state().get("props",{}).is_empty()),"authoritative cleanup removes all client proxies")
  check(local.toybox_holder=="" and local._toybox_throw_t==0,"cleanup leaves no stale local hold/throw")
  mark("reset")
 await create_timer(.2).timeout
 get_multiplayer().multiplayer_peer=null
 toys.reset(); world.queue_free(); await process_frame
 print("TOYBOX_NET_RESULT ",role," failures=",failures); quit(failures)
