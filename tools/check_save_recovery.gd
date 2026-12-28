extends SceneTree
## Slot safety, online profile recovery, connection-world serialization, and
## co-op SUNK_Y ground-patch checks (merged from check_slot_safety and
## check_online_recovery).
## Run with: tools/run_check.sh check_save_recovery -- --no-opening --safe-updates
const SF = preload("res://save_file.gd")
const ONE := "user://slot_1.json"
const TWO := "user://slot_2.json"
const THREE := "user://slot_3.json"
const INDEX := "user://slots.json"
const LEGACY := "user://save.json"

class OldWorld extends Node3D:
	func state(): return {"hour": 22.0, "season": "winter"}

class SunkTerrain extends RefCounted:
	const SUNK_Y := -90.0
	func height(x: float, z: float) -> float:
		if is_equal_approx(x, 5.0) and is_equal_approx(z, 0.0): return NAN
		return 12.5
	func opened(x: float, z: float) -> bool:
		return absf(x) <= 2.0 and absf(z) <= 2.0

class CustomSunkTerrain extends RefCounted:
	const SUNK_Y := -77.5
	func height(_x: float, _z: float) -> float: return 4.0
	func opened(x: float, z: float) -> bool: return is_equal_approx(x, 0.0) and is_equal_approx(z, 0.0)

class PlainTerrain extends RefCounted:
	func height(_x: float, _z: float) -> float: return 6.0
	func opened(x: float, z: float) -> bool: return is_equal_approx(x, 0.0) and is_equal_approx(z, 0.0)

class TerrainWorld extends Node3D:
	var terrain
	func _init(t): terrain = t

var stub: Script
var fx
var server := SceneMultiplayer.new()
var guest := SceneMultiplayer.new()
var a
var b
var h: Node
var c: Node
var net: Node
var scope: Node

func _initialize():
	run.call_deferred()

func require(ok: bool, label: String):
	fx.require(ok, label)

func flush():
	stub.flush(server, guest)

func frames(n := 5):
	for i in n: await process_frame

func clean_user_files():
	var SLOT = load("res://ui/slot_info.gd")
	for path in [ONE, TWO, THREE, LEGACY, INDEX, SLOT.thumb_path(ONE), SLOT.thumb_path(TWO), SLOT.thumb_path(THREE)]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)

# --- Part 1: slot safety (from check_slot_safety.gd) ---
func slot_safety():
	var SLOT = load("res://ui/slot_info.gd")
	var main = load("res://../tools/startup_loading_fixture.gd").new()
	root.add_child(main)
	current_scene = main
	await frames()
	var occupied := TWO
	var original := {"bucks": 502, "appearance": {"outfit": "hoodie"}, "difficulty": 2, "flags": ["keep"]}
	require(SF.write(occupied, original), "seed old slot")
	var image := Image.create_empty(6, 6, false, Image.FORMAT_RGB8)
	image.save_jpg(SLOT.thumb_path(occupied))
	var raw := FileAccess.get_file_as_bytes(occupied)
	# A second player filled the slot while the wardrobe was open.
	main.menus.start_new_game(2, "free", 0, {"outfit": "casual"})
	await frames()
	require(FileAccess.get_file_as_bytes(occupied) == raw and SLOT.load_thumb(occupied) != null, "a late Start preserves both the other rider and the thumbnail")
	require(main.begin_calls.is_empty(), "a failed start never continues somebody else's game")
	var error = main.menus.title_ui.get_node_or_null("ModeChoice")
	require(error != null and error.find_child("SlotProblem", true, false) != null, "the player can get back to their slots")
	if error: main.menus._close_slots(error)
	await frames()
	main.begin_calls.clear()
	main.menus.start_new_game(3, "story", 2, {"outfit": "hoodie"})
	var third = SF.read(THREE)
	require(third is Dictionary and third.appearance.outfit == "hoodie" and int(third.difficulty) == 2, "appearance and difficulty on the new slot")
	main.select_slot(3)
	require(not main.create_slot(4, "free"), "a pending slot selection prevents a second creation")
	await frames()
	require(main.begin_calls.size() == 1, "a double tap starts only once")
	main.begin_calls.clear()
	# A directory at the index path simulates a write failure even as root.
	DirAccess.rename_absolute(main.SLOT_INDEX, "user://held-index")
	DirAccess.make_dir_absolute(main.SLOT_INDEX)
	main.select_slot(2)
	await frames()
	require(main.begin_calls.is_empty() and main.SAVE == THREE, "no switch with unwritable index")
	require(not main.delete_slot(2) and FileAccess.get_file_as_bytes(occupied) == raw, "no deletion with an unwritable index")
	require(not FileAccess.file_exists(main.SLOT_INDEX + ".new"), "a failed rename leaves no misleading partial index")
	DirAccess.remove_absolute(main.SLOT_INDEX)
	DirAccess.rename_absolute("user://held-index", main.SLOT_INDEX)
	var broken := ONE
	var file := FileAccess.open(broken, FileAccess.WRITE)
	file.store_string('{"time":')
	file.close()
	main.select_slot(1)
	require(main.begin_calls.is_empty() and main.slots()[0].exists and not main.create_slot(1, "story"), "an unreadable slot stays occupied")
	require(main.delete_slot(3) and SF.read(main.SLOT_INDEX).active == 2 and main.save.bucks == 502, "deleting the current ride skips a broken save on the way to the next good one")
	# After returning to the title, the last ride's environment is still in
	# memory. A subsequent window close should never write that world's clock.
	main.env = OldWorld.new()
	main.add_child(main.env)
	main.save_time()
	require(FileAccess.get_file_as_bytes(occupied) == raw, "the previous world's clock cannot enter the next ride")
	# A failed scene reload must leave the buttons usable and forget the
	# pending request so it cannot fire during a different scene change.
	main.env.name = "World"
	current_scene = null
	paused = true
	main.select_slot(2)
	require(paused and not has_meta("start_slot") and not main._slot_pending, "a failed reload leaves the title ready for another selection")
	current_scene = main
	paused = false
	main.env.name = "Previous"
	require(main.delete_slot(1) and SF.read(main.SLOT_INDEX).active == 2, "deleting a different slot keeps Continue")
	require(main.delete_slot(2) and not FileAccess.file_exists(SLOT.thumb_path(occupied)), "successful deletion removes the matching image")
	require(SF.read(main.SLOT_INDEX).legacy_migrated, "last deletion keeps the migration flag")
	main.save_time()
	require(main.slots().all(func(slot): return not slot.exists), "quitting at the title does not bring an erased game back")
	main.env = null
	while not main._title_preloads_complete: await process_frame
	current_scene = null
	main.free()
	await process_frame
	clean_user_files()

# --- Part 2: online recovery (from check_online_recovery.gd) ---
func attach_guest(game: Node, custom_net: Node = null):
	# New transport on both ends clears per-connection RPC path caches.
	server.multiplayer_peer = OfflineMultiplayerPeer.new()
	if a: a.partner = null
	if b: b.partner = null
	a = stub.Pipe.new(1)
	b = stub.Pipe.new(2)
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	a.peer_connected.emit(2)
	c = game
	c.name = "Main"
	scope.add_child(c)
	net = custom_net if custom_net else stub.LoopNet.new()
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
	var original := {"bucks": 8123, "owned": ["bike"], "free_play": false, "found": ["photo:statue"]}
	SF.write(INDEX, {"active": 1})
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
	SF.write(ONE, original)
	join_pair()
	require(SF.read(ONE).bucks == 8123, "a real greeting keeps the selected rider")
	net._on_host_gone()
	await detach_guest(true)
	DirAccess.remove_absolute(ONE)
	DirAccess.remove_absolute(INDEX)

func damaged_index():
	# Never silently resurrect the old, pre-slots save if only the small
	# Continue index was lost. The late slot may be the only ride left.
	var leftover := {"bucks": 900, "owned": [], "found": []}
	var second := {"bucks": 402, "owned": ["bike"], "found": [], "free_play": false}
	SF.write(LEGACY, leftover)
	SF.write(TWO, second)
	var previous := FileAccess.get_file_as_bytes(LEGACY)
	var numbered := FileAccess.get_file_as_bytes(TWO)
	var expected = SF.read(TWO)  # JSON loads the number as a float.
	var index := FileAccess.open(INDEX, FileAccess.WRITE)
	index.store_string('{"active":')
	index.close()
	attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
	require(c.SAVE == TWO and c.save == expected, "a damaged index finds the sole remaining slot")
	c.menus._continue_game()
	for i in 4: await process_frame
	require(c.begin_calls.size() == 1 and SF.read(INDEX).get("active") == 2, "Continue rebinds the numbered slot")
	await detach_guest(true)
	SF.write(ONE, {"bucks": 100, "owned": [], "found": []})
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
	SF.write(ONE, {"bucks": 100, "owned": [], "found": []})
	DirAccess.remove_absolute(INDEX)
	attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
	require(not c.prepare_online_profile() and c.delete_slot(2) and c.prepare_online_profile() and int(c.save.bucks) == 100, "deleting the other ride resolves the choice too")
	await detach_guest(true)
	# Deleting one of three ambiguous slots must keep the choice unresolved across restarts.
	for remove in [3, 1]:
		DirAccess.remove_absolute(INDEX)
		SF.write(ONE, {"bucks": 100, "owned": [], "found": []})
		SF.write(TWO, {"bucks": 200, "owned": [], "found": []})
		SF.write(THREE, {"bucks": 300, "owned": [], "found": []})
		attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
		require(c.delete_slot(remove) and not c.prepare_online_profile() and not SF.read(INDEX).has("active"), "deleting slot %d of three keeps the index unresolved" % remove)
		await detach_guest(true)
		attach_guest(load("res://../tools/startup_loading_fixture.gd").new())
		c.menus._continue_game()
		for i in 4: await process_frame
		require(c.begin_calls.is_empty() and not c.prepare_online_profile() and c.menus.title_ui.has_node("ModeChoice"), "restarting after deleting slot %d still opens the slot picker" % remove)
		await detach_guest(true)
	for path in [LEGACY, ONE, TWO, THREE, INDEX]: DirAccess.remove_absolute(path)

func legacy_ride():
	var prior := {"bucks": 900, "owned": [], "found": ["photo:statue"], "free_play": false}
	SF.write(LEGACY, prior)
	var raw := FileAccess.get_file_as_bytes(LEGACY)
	var rider = stub.GuestAtTitle.new()
	rider.save = SF.read(LEGACY)
	attach_guest(rider)
	c.menus.show_slots()
	c.menus._close_slots(c.menus.title_ui.get_node("ModeChoice"), false)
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
	a = stub.Pipe.new(1)
	b = stub.Pipe.new(2)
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
	SF.write(TWO, {"bucks": 100, "found": [], "owned": []})
	c.hello.rpc_id(1, c.save)
	var coop = c.local_coop()
	var member = coop.join(1, 2)
	var p1 = stub.HostRider.new()
	p1.name = "1"
	c.players.add_child(p1)
	var prior := int(c.save.bucks)
	c._award(1, 250, "finished")
	coop._share()
	# With a directory at the target path both rename and fallback fail,
	# even when the check runs as root.
	for path: String in [ONE, TWO]:
		DirAccess.rename_absolute(path, path + ".original")
		DirAccess.make_dir_absolute(path)
		c.to_title()
		require(c.me() == p1 and c.menus.title_ui == null and coop.members.size() == 1, "failed write keeps the ride open for " + path)
		require(c.msg.to_lower().contains("save"), "explain why the ride is still open")
		DirAccess.remove_absolute(path)
		DirAccess.rename_absolute(path + ".original", path)
		if coop.members.is_empty(): break
	require(member.save.bucks == 350 and c.save.bucks == prior + 250, "both pending rewards remain in memory")
	c.to_title()
	require(c.menus.title_ui != null and SF.read(ONE).bucks == prior + 250 and SF.read(TWO).bucks == 350, "retry saves both and then exits")
	await detach_guest()

# --- Part 3: prepare_connection_world() serialization across cancel + retry ---
func prepare_connection_world_serialized():
	var prep_game = stub.SlowPrepGame.new()
	prep_game.SAVE = ONE
	prep_game.save = SF.read(ONE)
	var prep_net = stub.PrepLoopNet.new()
	attach_guest(prep_game, prep_net)
	# Attempt 1 begins initial city prep on LAN join.
	require(net.join("127.0.0.1") == OK, "start initial LAN join with world prep")
	var gen1: int = net._join_generation
	for i in 6:
		await process_frame
		if c._connection_world_pending and c.start_calls == 1: break
	require(c._connection_world_pending and c.start_calls == 1 and not c.has_node("World"), "initial city prep is in flight before World is added")
	# Cancel during initial prep and immediately retry.
	net.cancel_join()
	require(not net._join_pending and not net._busy and not net._joining_build and c._connection_world_pending, "cancel clears join state while active prep unwinds")
	require(net.join("127.0.0.1") == OK, "retry LAN join while active prep is still running")
	var gen2: int = net._join_generation
	require(gen2 > gen1 and net._joining_build and net.connect_calls == 0, "retry awaits active prep instead of connecting early")
	for i in 30:
		await process_frame
		if net.connect_calls > 0 and not c._connection_world_pending: break
	var world_count := 0
	for child in c.get_children():
		if child.has_method("ring_progress"): world_count += 1
	require(c.start_calls == 1 and world_count == 1, "cancel + retry during city prep builds exactly one World node")
	require(net.connect_calls == 1 and net.connected_generations == [gen2], "only the retried generation connects after shared prep finishes")
	require(c.world_ready and not c._connection_world_pending and net.online(), "retried join settles cleanly on the single prepared World")
	net.cancel_join()
	await detach_guest()

# --- Part 4: co-op SUNK_Y ground patch over Falls Park openings ---
func coop_sunk_y_ground_patch():
	for case_spec in [
		{"name": "default SUNK_Y", "terrain": SunkTerrain.new(), "sunk": -90.0, "solid": 12.5, "nan_cell": true},
		{"name": "custom SUNK_Y", "terrain": CustomSunkTerrain.new(), "sunk": -77.5, "solid": 4.0, "nan_cell": false},
		{"name": "fallback -90.0", "terrain": PlainTerrain.new(), "sunk": -90.0, "solid": 6.0, "nan_cell": false},
	]:
		var host_stub = stub.MinimalGame.new()
		host_stub.name = "CoopMain"
		scope.add_child(host_stub)
		var w := TerrainWorld.new(case_spec.terrain)
		w.name = "World"
		host_stub.add_child(w)
		var coop = load("res://coop/coop.gd").new()
		coop.main = host_stub
		host_stub.add_child(coop)
		var far_rider := Node3D.new()
		far_rider.position = Vector3.ZERO
		host_stub.add_child(far_rider)
		coop._ground_patch({"index": 2}, far_rider, coop.PATCH_FROM + 10.0)
		var body: StaticBody3D = coop.get_node_or_null("CoopGround2")
		require(body != null, "CoopGround2 created for " + case_spec.name)
		if body != null:
			var shape: HeightMapShape3D = body.get_child(0).shape
			var data: PackedFloat32Array = shape.map_data
			var all_finite := true
			for v in data:
				if not is_finite(v):
					all_finite = false
					break
			require(data.size() == 33 * 33 and all_finite, "CoopGround2 HeightMapShape3D has only finite heights for " + case_spec.name)
			var center_idx := 16 * 33 + 16
			var solid_idx := 26 * 33 + 26
			require(is_equal_approx(data[center_idx], float(case_spec.sunk)), "opened cell uses SUNK_Y for " + case_spec.name)
			require(is_equal_approx(data[solid_idx], float(case_spec.solid)), "solid cell keeps terrain height for " + case_spec.name)
			if case_spec.nan_cell:
				var nan_idx := 16 * 33 + (16 + 5)
				require(is_equal_approx(data[nan_idx], float(case_spec.sunk)), "non-finite terrain height falls back to SUNK_Y")
		host_stub.free()
		await process_frame

func run():
	for path in [ONE, TWO, THREE, LEGACY, INDEX]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			print("Run in a disposable profile with tools/run_check.sh.")
			quit(2)
			return
	create_timer(120.0).timeout.connect(func(): quit(5))
	stub = load("res://../tools/guest_sync_fixture.gd")
	fx = stub.new()
	fx.fail_tag = "SAVE RECOVERY FAIL"
	multiplayer_poll = false
	await slot_safety()
	guest.multiplayer_peer = OfflineMultiplayerPeer.new()
	h = stub.side(self, "HostScope", server)
	var hn = stub.LoopNet.new()
	hn.game = h
	h.get_parent().add_child(hn)
	scope = Node.new()
	scope.name = "GuestScope"
	scope.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(scope)
	set_multiplayer(guest, scope.get_path())
	await profile_read()
	await damaged_index()
	await legacy_ride()
	await cancel_after_connect()
	await disconnected("early")
	await disconnected("waiting")
	await rejoin_during_startup()
	await failed_writes()
	await prepare_connection_world_serialized()
	await coop_sunk_y_ground_patch()
	if a: a.partner = null
	if b: b.partner = null
	print("SAVE RECOVERY ", fx.checks, " checks, ", fx.failures, " failures")
	quit(1 if fx.failures else 0)
