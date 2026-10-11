extends SceneTree
var failures := 0
func check(ok: bool, message: String):
	print("B53JOIN ","PASS " if ok else "FAIL ",message)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	var fixture = load("res://../tools/b53_join_fixture.gd")
	var net = fixture.new()
	root.add_child(net)
	net._join_generation = 1
	net._join_pending = true
	net._join_room("ABCDE",1)
	var first = net.probe
	await process_frame
	net.cancel_join()
	check(first.closed and not net._busy and not net._join_pending,"Back closes pending relay probe and releases busy state")
	first.error = "ok"
	first.state = MultiplayerPeer.CONNECTION_DISCONNECTED
	await process_frame
	check(net.connected.is_empty() and net.status=="","late success after Back cannot connect or change status")
	net._join_generation += 1
	var token: int = net._join_generation
	net._join_pending = true
	net._join_room("BCDEF",token)
	var second = net.probe
	first.error = "full"
	await process_frame
	check(net._busy and net.status=="Looking for room BCDEF...","old completion cannot clear a newer attempt")
	second.error = "ok"
	second.state = MultiplayerPeer.CONNECTION_DISCONNECTED
	await process_frame
	check(net.connected==["BCDEF"],"new attempt succeeds once after cancelled lookup")
	net.cancel_join()
	var host = fixture.BuildHost.new()
	root.add_child(host)
	net.build_host = host
	net._join_generation += 1
	net._join_pending = true
	var builds := []
	net._build_then_connect(func(): builds.append("connected"),net._join_generation)
	for i in 4: await process_frame
	net.cancel_join()
	net._join_generation += 1
	net._join_pending = true
	net._busy = true
	net.status = "new request"
	host.finish.emit()
	await process_frame
	check(builds.is_empty() and net._busy and net.status=="new request","cancelled build completion cannot connect or overwrite newer request")
	net.cancel_join()
	host.free()
	var stray := ENetMultiplayerPeer.new()
	check(stray.create_server(0)==OK,"scratch peer creates without external connection")
	net.multiplayer.multiplayer_peer = stray
	net._join_pending = true
	net._join_peer = OfflineMultiplayerPeer.new()
	net.cancel_join()
	check(net.multiplayer.multiplayer_peer==stray,"cancellation preserves another session's peer")
	stray.close()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	net.free()
	print("B53JOIN DONE failures=",failures)
	quit(1 if failures else 0)
