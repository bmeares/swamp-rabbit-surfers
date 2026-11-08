extends SceneTree
# Actual Main, World, Player, MultiplayerSpawner and Net authentication; only
# the ENet socket's port differs from the LAN UI so this cannot take port 7777.
var role := ""
var work := ""
var port := 0
var host: Node
var net: Node
var failures := 0
var checks := 0
var original := {}
var original_bytes := PackedByteArray()

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--work="): work = arg.trim_prefix("--work=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
	call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("B88_SESSION_NET ",role," ","PASS " if ok else "FAIL ",label)
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds := 120) -> bool:
	var stop := Time.get_ticks_msec() + seconds * 1000
	while not test.call() and Time.get_ticks_msec() < stop: await process_frame
	return bool(test.call())
func mark(id: String): FileAccess.open(work.path_join(id),FileAccess.WRITE).store_string("ready")
func seen(id: String) -> bool: return FileAccess.file_exists(work.path_join(id))
func barrier(id: String) -> bool:
	var ok := await until(func():return seen(id))
	check(ok,"barrier "+id)
	return ok
func close_lobby():
	if is_instance_valid(host.party.panel): host.party._close_menu()
	paused = false
func open_host():
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_server(port,2) == OK,"isolated ENet listener opens")
	await net._become_host(peer)
func connect_socket():
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_client("127.0.0.1",port) == OK,"isolated ENet guest connects")
	net._join_peer = peer
	get_multiplayer().multiplayer_peer = peer
	net._patient(peer,1,false)
	net._client_hooks()
func join_session():
	net._join_context = host.party_context()
	net._join_generation += 1
	net._join_pending = true
	if net._needs_build(): net._build_then_connect(connect_socket,net._join_generation)
	else: connect_socket()
	return await until(func(): return net._session_received and host.me() != null and not host.begin_pending and host.menus.title_ui == null)
func story_ready() -> bool:
	return host._exploration_ready and host.content != null and host.content._world_entities_ready and host.content.npcs.has("ty_houck") and host.content.npcs.has("calin_owens")
func party_preserved() -> bool:
	# Retained city systems may normalize missing empty dictionaries on the title.
	# Existing progress must stay identical and all persisted bytes stay untouched.
	var ok: bool = FileAccess.get_file_as_bytes(host.SAVE) == original_bytes
	for key in original: ok = ok and host.save.get(key) == original[key]
	if not ok:
		print("B88_SESSION_NET_SAVE ",role," ",JSON.stringify({"path":host.SAVE,"expected":original,"actual":host.save,"file":FileAccess.get_file_as_string(host.SAVE),"before":original_bytes.get_string_from_utf8()}))
	return ok
func run():
	var profile := ProjectSettings.globalize_path("user://")
	if not profile.begins_with("/tmp/"): printerr("isolated userdata required"); quit(2); return
	load("res://world/env.gd").save_quality("Ultra")
	host = load("res://main.tscn").instantiate(); root.add_child(host); current_scene = host
	await frames(2)
	host.SAVE = "user://slot_2.json"
	original = {"bucks":700 if role == "host" else 900,"owned":["bike"],"found":[role+"_marker","park:Unity Park"],"quests":{},"done":[],"free_play":false,"time":{"hour":14.0,"season":"summer","day":8,"frozen":false}}
	host.save = original.duplicate(true)
	FileAccess.open(host.SAVE,FileAccess.WRITE).store_string(JSON.stringify(original))
	FileAccess.open(host.SLOT_INDEX,FileAccess.WRITE).store_string("{\"active\":2}")
	original_bytes = FileAccess.get_file_as_bytes(host.SAVE)
	net = root.get_node("Net"); net.my_name = "Boot " + role
	if role == "host":
		host.begin_party(); close_lobby(); await host.begin(false); close_lobby()
		check(not host._exploration_ready and host.content == null,"Party host begins without Story nodes")
		await open_host(); mark("party_listening")
		if not await barrier("party_guest_ready"): quit(1); return
		check(host.players.get_child_count() == 2 and net.names.size() == 2,"actual players, accounts and names replicate")
		check(host.party.start_round("soccer","unity",{"format":"practice"}),"network host starts the actual Soccer round")
		if not await barrier("party_guest_round"): quit(1); return
		host.party.stop_round(); mark("party_stopped")
		if not await barrier("party_guest_stopped"): quit(1); return
		host.to_title(); mark("party_host_left")
		if not await barrier("party_guest_left"): quit(1); return
		check(party_preserved(),"network Party preserves host Story data")
		await host.begin(false)
		check(story_ready(),"retained host world restores full Story content")
		await open_host(); mark("story_listening")
		if not await barrier("story_guest_ready"): quit(1); return
		check(host.players.get_child_count() == 2 and host.get_node("StoryCoop") != null,"actual Story session retains both replicated riders")
		net.world_state.rpc(net._state()); await create_timer(1.0).timeout
		host.to_title(); mark("story_host_left")
		if not await barrier("story_guest_left"): quit(1); return
	else:
		if not await barrier("party_listening"): quit(1); return
		check(await join_session(),"cold guest authenticates and reaches actual Party lobby")
		check(host.party_session and not host._exploration_ready and host.content == null and host.lifestyle == null,"unknown-host city preparation waits for Party authentication")
		check(host.has_node("District") and host.has_node("UnitySign") and host.get_node("StoryCoop") != null,"guest retains shared city and RPC node paths")
		mark("party_guest_ready")
		check(await until(func():return host.party.active()),"actual Party round snapshot reaches guest")
		check(host.party.state.get("kind","") == "soccer" and host.party.state.roster.size() == 2,"guest starts the same two-player match")
		mark("party_guest_round")
		if not await barrier("party_stopped"): quit(1); return
		check(await until(func():return not host.party.engaged()),"network stop restores guest exploration controls")
		mark("party_guest_stopped")
		check(await until(func():return not net.online() and host.menus.title_ui != null),"host leaving returns guest to title")
		await frames(4)
		check(not host.party_session and party_preserved(),"network Party preserves guest Story data")
		mark("party_guest_left")
		if not await barrier("story_listening"): quit(1); return
		check(await join_session(),"guest joins Story on its retained Party world")
		check(not host.party_session and story_ready() and host.has_node("Home") and host.has_node("ExploreSecrets"),"Story auth creates NPCs, activities and home before gameplay")
		mark("story_guest_ready")
		check(await until(func():return not net.online() and host.menus.title_ui != null),"Story disconnect returns guest to title")
		if int(host.save.bucks) != 900 or "guest_marker" not in host.save.found:
			print("B88_SESSION_NET_STORY_SAVE ",JSON.stringify(host.save))
		check(int(host.save.bucks) == 900 and "guest_marker" in host.save.found,"Story session preserves guest economy and progression")
		mark("story_guest_left")
	print("B88_SESSION_NET_RESULT ",role," checks=",checks," failures=",failures)
	quit(int(failures > 0))
