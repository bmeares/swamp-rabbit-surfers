extends SceneTree
var role:=""
var work:=""
var port:=0
var failures:=0
var main: Node
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 failures+=int(not ok);print("SPAWN99 ",role," PASS " if ok else " FAIL ",label)
func until(test: Callable,seconds:=15.0) -> bool:
 var end:=Time.get_ticks_msec()+int(seconds*1000)
 while not test.call():
  if Time.get_ticks_msec()>end:return false
  await process_frame
 return true
func run():
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--role="):role=argument.trim_prefix("--role=")
  elif argument.begins_with("--work="):work=argument.trim_prefix("--work=")
  elif argument.begins_with("--port="):port=int(argument.trim_prefix("--port="))
 for node in root.get_children():
  var nodes: Array=[node];nodes.append_array(node.find_children("*","Node",true,false))
  for child in nodes:child.process_mode=Node.PROCESS_MODE_DISABLED;child.set_process(false);child.set_physics_process(false)
 main=load("res://../tools/b99_online_spawn_fixture.gd").new();main.name="Main";root.add_child(main);current_scene=main
 main.save={"position":[-950,0,-455],"free_play":false,"appearance":{}}
 var peer:=ENetMultiplayerPeer.new()
 if role=="host":
  check(peer.create_server(port,11)==OK,"host ENet listener starts")
  main.multiplayer.multiplayer_peer=peer
  var host: Node=main.spawner.spawn(1);host.position=Vector3(173,.05,-552);host.rotation.y=.4;host.set_physics_process(false)
  main.multiplayer.peer_connected.connect(func(id):main.spawner.spawn(main.online_spawn_data(id)))
  FileAccess.open(work.path_join("host-ready"),FileAccess.WRITE).store_string("ready")
  check(await until(func():return main.players.get_child_count()==2),"joining rider arrives through the real MultiplayerSpawner")
  check(await until(func():return FileAccess.file_exists(work.path_join("client-done"))),"client validates the replicated spawn")
  var other: Node=main.players.get_children().filter(func(rider):return rider.name!="1")[0] if main.players.get_child_count()>1 else null
  print("SPAWN99 positions host=",host.position," guest=",other.position if other else Vector3.INF)
  check(other!=null and other.position.distance_to(host.position)<8 and other.position.distance_to(host.position)>.8,"host sees P2 beside P1, clear of the host's body")
 else:
  check(peer.create_client("127.0.0.1",port)==OK,"client ENet connection starts")
  main.multiplayer.multiplayer_peer=peer
  check(await until(func():return main.me()!=null and main.players.get_node_or_null("1")!=null),"client receives both players and its own authority")
  var own: Node=main.me();var host: Node=main.players.get_node_or_null("1")
  print("SPAWN99 positions host=",host.position if host else Vector3.INF," guest=",own.position if own else Vector3.INF)
  check(own!=null and host!=null and own.position.distance_to(Vector3(173,.05,-552))<8,"client uses host-provided spawn instead of its old Unity Park save")
  check(own!=null and absf(own.rotation.y-.4)<.001,"joining rider starts facing the same direction as P1")
  await create_timer(.5).timeout
  check(own!=null and host!=null and own.position.distance_to(host.position)<8,"owner synchronization does not overwrite the host's initial placement")
  FileAccess.open(work.path_join("client-done"),FileAccess.WRITE).store_string("done")
  await create_timer(.2).timeout
 peer.close();main.multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new();main.free();await process_frame;await process_frame
 print("SPAWN99 RESULT ",role," failures=",failures)
 quit(0 if failures==0 else 1)
