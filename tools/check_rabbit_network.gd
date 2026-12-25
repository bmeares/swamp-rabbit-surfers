extends SceneTree
# One actual ENet peer for check_rabbit_network.py. Economy and token calls use
# shipped RPCs; shared files only coordinate startup and observe host state.
var main: Node
var role := ""
var work := ""
var port := 0
var failures := 0
const PERK := "perk_rabbit_radar"
const INITIAL := 2000

func check(ok: bool, label: String):
	print("RABBIT_NET ", role, " ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}

func write_json(path: String, data: Dictionary):
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(data)); f.close()
	DirAccess.rename_absolute(path + ".tmp", path)

func until(test: Callable, seconds := 30.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call():
		if Time.get_ticks_msec() > deadline: return false
		await create_timer(0.05).timeout
	return true

func _initialize(): call_deferred("run")
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--work="): work = arg.trim_prefix("--work=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	await process_frame
	if role == "client": main.save = {"bucks": INITIAL, "owned": [], "found": [], "free_play": false}
	if role == "host": main.save = {"bucks": 0, "owned": [], "found": [], "free_play": false}
	if role == "reload": check(PERK in main.save.get("owned", []), "fresh process loaded owned perk from native save")
	# During client world construction, reproduce the real joining-client branch
	# (no server-only Content). Reconnect a fresh peer after synchronous loading,
	# so loading time cannot consume ENet's connection timeout.
	var warm_peer: ENetMultiplayerPeer
	if role != "host":
		warm_peer = ENetMultiplayerPeer.new()
		warm_peer.create_client("127.0.0.1", port + 1)
		main.multiplayer.multiplayer_peer = warm_peer
	main._start()
	if warm_peer:
		warm_peer.close(); main.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.menus.hide_title()
	main.set_process(false); main.set_physics_process(false)
	main.lifestyle.set_process(false)
	main.lifestyle.director.set_process(false)
	main.lifestyle.guide.set_process(false)
	main.lifestyle.rabbit_tokens.set_process(false)
	main.world_missions.set_process(false)
	if main.content: main.content.set_physics_process(false); main.content.zones_enabled = false
	check(str(main.lifestyle.get_path()) == "/root/Main/Lifestyle", "stable lifestyle RPC path")
	if role == "host": await host_run()
	else: await client_run()
	print("RABBIT_NET ", role, " COMPLETE failures=", failures)
	main.multiplayer.multiplayer_peer.close()
	quit(int(failures > 0))

func host_run():
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_server(port, 2) == OK, "isolated host UDP port %d" % port)
	main.multiplayer.multiplayer_peer = peer
	main.multiplayer.peer_connected.connect(func(id):
		var p = main.spawner.spawn(id)
		if p: p.set_physics_process(false))
	main.multiplayer.peer_disconnected.connect(main._on_left)
	write_json(work + "/ready.json", {"port":port})
	var deadline := Time.get_ticks_msec() + 600000
	var saw_purchase := false
	var saw_reward := false
	while not FileAccess.file_exists(work + "/reload.done") and Time.get_ticks_msec() < deadline:
		for id in main.econ:
			var p = main.players.get_node_or_null(str(id))
			if p == null: continue
			var account: Dictionary = main.econ[id]
			var pos: Vector3 = p.global_position
			write_json(work + "/account.json", {"peer":id,"account":account,"position":[pos.x,pos.y,pos.z]})
			if PERK in account.get("owned", []):
				if account.get("rabbit_tokens", []).is_empty(): saw_purchase = true
				else: saw_reward = true
		await create_timer(0.1).timeout
	check(FileAccess.file_exists(work + "/reload.done"), "fresh client process completed reload checks")
	check(saw_purchase and saw_reward, "host observed purchased perk before and after token reward")

func host_snapshot() -> Dictionary:
	var snapshot := read_json(work + "/account.json")
	return snapshot if int(snapshot.get("peer", -1)) == main.multiplayer.get_unique_id() else {}

func host_at(at: Vector3) -> bool:
	var value: Dictionary = host_snapshot()
	if not value.has("position"): return false
	var p: Array = value.position
	return Vector3(p[0],p[1],p[2]).distance_to(at) < 0.2

func client_run():
	check(main.content == null, "real client branch has no server-only Content node")
	check(await until(func(): return FileAccess.file_exists(work + "/ready.json"), 240), "host ready")
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_client("127.0.0.1", port) == OK, "ENet client connects")
	main.multiplayer.multiplayer_peer = peer
	main.msg = ""
	main.multiplayer.connected_to_server.connect(func(): main.hello.rpc_id(1, main.save))
	check(await until(func(): return main.me() != null and not host_snapshot().is_empty() and main.msg != ""), "native player replication and hello response")
	if main.me() == null: return
	var player = main.me()
	player.set_physics_process(false)
	player.parked = false; player.mode = "walk"
	var life = main.lifestyle
	var coins = life.rabbit_tokens
	var token: Dictionary = coins.tokens[0]
	var at: Vector3 = coins.position_for(token)
	var item: Dictionary = life.catalog.store.filter(func(row): return row.id == PERK)[0]
	var bought := INITIAL - int(item.price)
	var rewarded := bought + 200
	if role == "client":
		check(at.is_finite() and coins.nearest_hint(at).is_empty(), "client resolves coin position and gates radar before perk purchase")
		life.purchase_item.rpc_id(1, "not_a_store_item")
		await create_timer(0.5).timeout
		check(main.save.bucks == INITIAL, "invalid purchase ID cannot debit wallet")
		life.purchase_item.rpc_id(1, PERK)
		check(await until(func(): return PERK in main.save.get("owned", []) and main.save.bucks == bought), "remote perk purchase debits exact catalog price")
		check(not coins.nearest_hint(at).is_empty(), "client resolves coin/radar without server Content")
		life.purchase_item.rpc_id(1, PERK)
		await create_timer(0.5).timeout
		check(main.save.bucks == bought, "owned perk cannot charge twice")
		player.global_position = at + Vector3.RIGHT * 30
		check(await until(func(): return host_at(player.global_position)), "host receives far client position")
		coins.claim.rpc_id(1, token.id)
		coins.claim.rpc_id(1, "not_a_coin")
		await create_timer(0.6).timeout
		check(main.save.bucks == bought and coins.remaining() == 12, "host rejects distant pickup and invalid token ID")
		player.global_position = at
		check(await until(func(): return host_at(at)), "host receives reachable client position")
		coins.claim.rpc_id(1, token.id)
		check(await until(func(): return main.save.bucks == rewarded and token.id in main.save.get("rabbit_tokens", [])), "remote token reward adds exactly 200")
	else:
		var next_at: Vector3 = coins.position_for(coins.tokens[1])
		check(at.is_finite() and next_at.is_finite() and not coins.nearest_hint(next_at).is_empty(), "client resolves coin/radar without server Content")
		check(main.save.bucks == rewarded and token.id in main.save.get("rabbit_tokens", []), "fresh process preserves reward and collected token")
		player.global_position = at
		check(await until(func(): return host_at(at)), "rejoined host receives saved client position")
	coins.claim.rpc_id(1, token.id)
	await create_timer(0.5).timeout
	check(main.save.bucks == rewarded and coins.remaining() == 11 and PERK in main.save.owned, "duplicate/reloaded claim preserves exact wallet and purchased perk")
	check(await until(func(): return host_snapshot().get("account", {}).get("bucks", -1) == rewarded), "client and authoritative account agree after reward")
	var disk := read_json(main.SAVE)
	check(disk.get("bucks", -1) == rewarded and PERK in disk.get("owned", []) and token.id in disk.get("rabbit_tokens", []), "native save persists perk, exact balance and token together")
	write_json(work + "/" + role + ".done", {"failures":failures,"wallet":main.save.bucks})
