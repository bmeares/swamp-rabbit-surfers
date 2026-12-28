extends "res://../tools/check_guest_sync.gd"
# The same title, slot and network transitions as the game, with a two-node
# world. The test never changes permissions or writes outside a disposable slot.
const TWO := "user://slot_2.json"
const THREE := "user://slot_3.json"
const INDEX := "user://slots.json"
const LEGACY := "user://save.json"
var net: Node
var scope: Node

func attach_guest(game: Node):
	# New transport on both ends clears per-connection RPC path caches.
	server.multiplayer_peer = OfflineMultiplayerPeer.new()
	a.partner = null
	b.partner = null
	a = Pipe.new(1)
	b = Pipe.new(2)
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	a.peer_connected.emit(2)
	c = game
	c.name = "Main"
	scope.add_child(c)
	net = stub.LoopNet.new()
	net.game = c
	net.wire = b
	scope.add_child(net)

func detach_guest(wait_for_title := false):
	guest.multiplayer_peer = OfflineMultiplayerPeer.new()
	if wait_for_title:
		while not c._title_preloads_complete:
			c._keep_title_preloads()
			await process_frame
	c.free()
	net.free()
	h.econ.erase(2)

func join_pair():
	var result = net.join("127.0.0.1")
	require(result == OK, "join a local host")
	if result == OK:
		net._on_joined()
		flush()

func profile_read():
	var original := {"bucks":8123,"owned":["bike"],"free_play":false,"found":["photo:statue"]}
	SF.write(INDEX,{"active":1})
	var f := FileAccess.open(ONE, FileAccess.WRITE)
	f.store_string("{")
	f.close()
	attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
	require(SF.unreadable(ONE) and net.join("127.0.0.1") == ERR_FILE_CORRUPT, "unreadable on startup")
	# Restore the bytes without ever applying them to the in-memory profile.
	f = FileAccess.open(ONE, FileAccess.WRITE)
	f.store_string(JSON.stringify(original))
	f.close()
	require(c.slots()[0].data.bucks == 8123, "the profile can be previewed again")
	require(net.join("127.0.0.1") == ERR_FILE_CORRUPT, "previewing cannot authorize the blank startup profile")
	if net.online(): net._on_host_gone()
	c.hello.rpc_id(1, c.save)
	require(SF.read(ONE).bucks == 8123, "startup defaults cannot overwrite recovered bytes")
	c.select_slot(1)
	for i in 3: await process_frame
	require(not SF.unreadable(ONE) and c.save.get("bucks") == 8123 and "bike" in c.save.owned, "selecting a working profile enables it")
	SF.write(ONE,original)
	join_pair()
	require(SF.read(ONE).bucks == 8123, "a real greeting keeps the selected rider")
	net._on_host_gone()
	await detach_guest(true)
	DirAccess.remove_absolute(ONE)
	DirAccess.remove_absolute(INDEX)

func damaged_index():
	# Never silently resurrect the old, pre-slots save if only the small
	# Continue index was lost. The late slot may be the only ride left.
	var leftover := {"bucks":900, "owned":[], "found":[]}
	var second := {"bucks":402, "owned":["bike"], "found":[], "free_play":false}
	SF.write(LEGACY, leftover)
	SF.write(TWO, second)
	var previous := FileAccess.get_file_as_bytes(LEGACY)
	var numbered := FileAccess.get_file_as_bytes(TWO)
	var expected = SF.read(TWO) # JSON loads the number as a float.
	var index := FileAccess.open(INDEX, FileAccess.WRITE)
	index.store_string('{"active":')
	index.close()
	attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
	require(c.SAVE == TWO and c.save == expected, "a damaged index finds the sole remaining slot")
	c.menus._continue_game()
	for i in 4: await process_frame
	require(c.begin_calls.size() == 1 and SF.read(INDEX).get("active") == 2, "Continue rebinds the numbered slot")
	await detach_guest(true)
	SF.write(ONE, {"bucks":100, "owned":[], "found":[]})
	DirAccess.remove_absolute(INDEX)
	attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
	c.menus._continue_game()
	for i in 4: await process_frame
	require(c.begin_calls.is_empty() and c.menus.title_ui.has_node("ModeChoice"), "several riders with no index see the slot picker")
	c.menus._close_slots(c.menus.title_ui.get_node("ModeChoice"), false)
	c.menus.show_play_here()
	var lobby: Node = c.menus.title_ui.get_node("ModeChoice")
	lobby.find_child("Continue", true, false).pressed.emit()
	for i in 4: await process_frame
	var choices: Node = c.menus.title_ui.get_node("ModeChoice")
	require(choices.find_child("Slot1", true, false) != null and choices.find_child("Slot2", true, false) != null,
		"local co-op Continue also opens the slot picker when no host has been chosen")
	require(not c.prepare_online_profile(), "joining cannot guess between profiles")
	require(FileAccess.get_file_as_bytes(LEGACY) == previous and FileAccess.get_file_as_bytes(TWO) == numbered, "the original and both rides are separate")
	c.select_slot(2)
	for i in 4: await process_frame
	require(c.SAVE == TWO and c.save == expected and c.prepare_online_profile(), "selecting a profile resolves the choice")
	await detach_guest(true)
	SF.write(ONE, {"bucks":100, "owned":[], "found":[]})
	DirAccess.remove_absolute(INDEX)
	attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
	require(not c.prepare_online_profile() and c.delete_slot(2) and c.prepare_online_profile() and int(c.save.bucks) == 100, "deleting the other ride resolves the choice too")
	await detach_guest(true)
	# Deleting one of three ambiguous slots must keep the choice unresolved across restarts.
	for remove in [3, 1]:
		DirAccess.remove_absolute(INDEX)
		SF.write(ONE, {"bucks":100, "owned":[], "found":[]})
		SF.write(TWO, {"bucks":200, "owned":[], "found":[]})
		SF.write(THREE, {"bucks":300, "owned":[], "found":[]})
		attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
		var idx_before = SF.read(INDEX)
		require(c.delete_slot(remove) and not c.prepare_online_profile() and not SF.read(INDEX).has("active"), "deleting slot %d of three keeps the index unresolved" % remove)
		await detach_guest(true)
		attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
		c.menus._continue_game()
		for i in 4: await process_frame
		require(c.begin_calls.is_empty() and not c.prepare_online_profile() and c.menus.title_ui.has_node("ModeChoice"), "restarting after deleting slot %d still opens the slot picker" % remove)
		await detach_guest(true)
	for path in [LEGACY,ONE,TWO,THREE,INDEX]: DirAccess.remove_absolute(path)

func legacy_ride():
	var prior := {"bucks":900,"owned":[],"found":["photo:statue"],"free_play":false}
	SF.write(LEGACY,prior)
	var raw := FileAccess.get_file_as_bytes(LEGACY)
	var rider = stub.GuestAtTitle.new()
	rider.save = SF.read(LEGACY)
	attach_guest(rider)
	c.menus.show_slots()
	c.menus._close_slots(c.menus.title_ui.get_node("ModeChoice"),false)
	join_pair()
	require(c.SAVE == ONE and FileAccess.file_exists(INDEX), "bind the migrated ride before joining directly")
	c.content._buy_ride("bike")
	flush()
	require(SF.read(ONE).bucks == 400 and "bike" in SF.read(ONE).owned, "the order went into Continue's slot")
	c.content._visit_green("greenville_theatre")
	net._on_host_gone()
	for i in 3: await process_frame
	c.menus._continue_game()
	for i in 3: await process_frame
	require(c.save.bucks == 415 and "bike" in c.save.owned, "Continue keeps both the bike and the just-earned playbill")
	require(raw == FileAccess.get_file_as_bytes(LEGACY), "the unnumbered original stays untouched")
	await detach_guest()

func cancel_after_connect():
	# The transport can finish while Join still has focus. Back must release
	# that connection before another slot can replace Main.
	attach_guest(stub.GuestAtTitle.new())
	c.SAVE = ONE
	c.save = SF.read(ONE)
	var before = SF.read(ONE)
	require(net.join("127.0.0.1") == OK, "start a slow join")
	net._session_received = false
	net._on_joined()
	await process_frame
	require(net.online() and net._join_pending, "Back still works until the first host update")
	require(c.me() != null and c.menus.title_ui != null, "the replicated rider can arrive ahead of the world")
	c.save_time()
	require(SF.read(ONE) == before and c.save == before, "an autosave during the handshake cannot relocate the guest")
	net.cancel_join()
	require(not net.online() and net._join_peer == null, "Back drops the connection before a slot switch")
	await process_frame
	require(c.players.get_child_count() == 0, "no replicated riders behind the title")
	require(c.menus.title_ui != null and not h.econ.has(2) and SF.read(ONE) == before, "cancelled guest never enters the ride")
	await detach_guest()

func disconnected(when: String):
	attach_guest(stub.MinimalGame.new())
	c.SAVE = ONE
	c.save = SF.read(ONE)
	c.menus = stub.SmallMenus.new()
	c.menus.main = c
	c.add_child(c.menus)
	c.menus.show_title()
	c.env = stub.ClockForLoading.new()
	c.add_child(c.env)
	var world = stub.FastWorld.new()
	world.name = "World"
	c.add_child(world)
	c.world_ready = true
	c._exploration_ready = true
	c.content._world_entities_ready = true
	if when == "waiting": c.players.get_node("2").free()
	join_pair()
	var at_join = SF.read(ONE)
	require(c.begin_pending and c.menus.has_node("Loading"), "loading started")
	for i in (1 if when == "early" else 6): await process_frame
	net._on_host_gone()
	for i in 8: await process_frame
	require(not c.begin_pending and c.menus.title_ui != null and not c.menus.has_node("Loading"), "the title survives a disconnect while " + when)
	require(c.me() == null and not net.online() and SF.read(ONE) == at_join, "no offline rider or writes on failed spawn")
	await detach_guest()

func rejoin_during_startup():
	# Disconnect while startup is awaiting a slow operation: title stays behind
	# the unwinding loading cover, join refuses until unwinding completes, and
	# even a concurrent peer handoff waits and enters cleanly instead of stranding.
	var g = stub.SlowStartupGame.new()
	g.hold_frames = 20
	attach_guest(g)
	c.SAVE = ONE
	c.save = SF.read(ONE)
	c.menus = load("res://ui/menus.gd").new()
	c.menus.main = c
	c.add_child(c.menus)
	c.menus.show_title()
	c.env = stub.ClockForLoading.new()
	c.add_child(c.env)
	var world = stub.FastWorld.new()
	world.name = "World"
	c.add_child(world)
	c.world_ready = true
	c._exploration_ready = true
	c.content._world_entities_ready = true
	join_pair()
	while not c.waiting: await process_frame
	net._on_host_gone()
	for i in 2: await process_frame
	require(c.begin_pending and c.menus.title_ui == null and net.join("127.0.0.1") == ERR_UNAVAILABLE, "host loss during startup does not reopen title or allow overlapping join early")
	# Simulate a second connection arriving while the first startup is still unwinding.
	server.multiplayer_peer = OfflineMultiplayerPeer.new()
	a.partner = null
	b.partner = null
	a = Pipe.new(1)
	b = Pipe.new(2)
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	a.peer_connected.emit(2)
	net.wire = b
	h.econ.erase(2)
	var next_rider = stub.HostRider.new()
	next_rider.name = "2"
	c.players.add_child(next_rider)
	net._join_generation += 1
	net._join_pending = true
	net._connect("127.0.0.1", net._join_generation)
	net._on_joined()
	flush()
	for i in 35: await process_frame
	require(not c.begin_pending and c.menus.title_ui == null and world.visible and not c.env.frozen and not c.get_viewport().disable_3d and net.online() and c.me() != null, "rejoin after interrupted startup settles cleanly in the live world")
	net._on_host_gone()
	for i in 4: await process_frame
	require(not net.online() and c.menus.title_ui != null, "disconnecting the rejoined ride returns cleanly to the title")
	await detach_guest()

func failed_writes():
	attach_guest(stub.GuestAtTitle.new())
	c.menus.hide_title()
	c.SAVE = ONE
	c.save = SF.read(ONE)
	SF.write(TWO,{"bucks":100,"found":[],"owned":[]})
	c.hello.rpc_id(1,c.save)
	var coop = c.local_coop()
	var member = coop.join(1,2)
	var p1 = stub.HostRider.new()
	p1.name = "1"
	c.players.add_child(p1)
	var prior := int(c.save.bucks)
	c._award(1,250,"finished")
	coop._share()
	# With a directory at the target path both rename and fallback fail,
	# even when the check runs as root.
	for path: String in [ONE, TWO]:
		DirAccess.rename_absolute(path,path + ".original")
		DirAccess.make_dir_absolute(path)
		c.to_title()
		require(c.me() == p1 and c.menus.title_ui == null and coop.members.size() == 1, "failed write keeps the ride open for " + path)
		require(c.msg.to_lower().contains("save"), "explain why the ride is still open")
		DirAccess.remove_absolute(path)
		DirAccess.rename_absolute(path + ".original",path)
		if coop.members.is_empty(): break
	require(member.save.bucks == 350 and c.save.bucks == prior + 250, "both pending rewards remain in memory")
	c.to_title()
	require(c.menus.title_ui != null and SF.read(ONE).bucks == prior + 250 and SF.read(TWO).bucks == 350, "retry saves both and then exits")
	await detach_guest()

func run():
	for path in [ONE, TWO, THREE, LEGACY, INDEX]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			quit(2)
			return
	create_timer(120.0).timeout.connect(func(): quit(5))
	stub = load("res://../tools/guest_sync_fixture.gd")
	multiplayer_poll = false
	guest.multiplayer_peer = OfflineMultiplayerPeer.new()
	h = side("HostScope",server)
	var hn = stub.LoopNet.new()
	hn.game = h
	h.get_parent().add_child(hn)
	scope = Node.new()
	scope.name = "GuestScope"
	scope.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(scope)
	set_multiplayer(guest,scope.get_path())
	await profile_read()
	await damaged_index()
	await legacy_ride()
	await cancel_after_connect()
	await disconnected("early")
	await disconnected("waiting")
	await rejoin_during_startup()
	await failed_writes()
	a.partner = null
	b.partner = null
	print("ONLINE RECOVERY ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
