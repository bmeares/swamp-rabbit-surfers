extends SceneTree
## tools/run_check.sh check_family_saves. Disposable data only.
const SF = preload("res://save_file.gd")
const ONE := "user://slot_1.json"
const TWO := "user://slot_2.json"
const THREE := "user://slot_3.json"
const BAD := "user://slot_4.json"
const BROKEN := '{"bucks":100,"time":{'
var checks := 0
var failures := 0

# A client receiving the host's shop reply, without opening a network socket.
class GuestPeer extends MultiplayerPeerExtension:
	func _get_unique_id() -> int: return 2
	func _is_server() -> bool: return false
	func _get_connection_status() -> ConnectionStatus: return CONNECTION_CONNECTED
	func _get_available_packet_count() -> int: return 0
	func _poll(): pass
	func _close(): pass
	func _is_server_relay_supported() -> bool: return false
	func _is_refusing_new_connections() -> bool: return false
	func _set_refuse_new_connections(_v: bool): pass
	func _set_target_peer(_p: int): pass
	func _get_max_packet_size() -> int: return 1048000
	func _put_packet_script(_buf: PackedByteArray) -> Error: return OK
	func _get_packet_script() -> PackedByteArray: return PackedByteArray()
	func _get_packet_peer() -> int: return 0
	func _disconnect_peer(_p: int,_force: bool): pass

func _initialize(): run.call_deferred()

func require(ok: bool, what: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAMILY SAVES FAIL ", what)

func run():
	if FileAccess.file_exists("user://slots.json") or FileAccess.file_exists("user://save.json") or [ONE, TWO, THREE, BAD].any(FileAccess.file_exists):
		quit(2)
		return
	var old := {"bucks":100, "owned":[], "found":[], "free_play":false, "slot_marker":"Story"}
	var second := {"bucks":320, "owned":[], "found":[], "free_play":true, "slot_marker":"Free",
		"journal":{"postcards":[{"place":"Unity Park"}]}}
	SF.write("user://slots.json", {"active":4})
	SF.write(ONE, old)
	SF.write(TWO, second)
	SF.write(THREE, {"bucks":800, "owned":[], "found":[], "rabbit_ears":["test"]})
	var f := FileAccess.open(BAD, FileAccess.WRITE)
	f.store_string(BROKEN)
	f.close()
	var m = load("res://../tools/startup_loading_fixture.gd").new()
	m.name = "Main"
	root.add_child(m)
	current_scene = m
	for i in 6: await process_frame
	require(m.SAVE == BAD and m.slots()[3].unreadable, "damaged active ride stays occupied")
	var net := root.get_node("Net")
	require(net.join("!") == ERR_FILE_CORRUPT and net.status.contains("Game Slots"), "online play directs the rider to select a readable slot first")
	m.hello.rpc_id(1, m.save)
	m.menus.commit_look({"outfit":"hoodie"})
	require(FileAccess.get_file_as_string(BAD) == BROKEN, "neither an online hello nor a wardrobe change overwrites a damaged profile")
	require(not m.local_coop()._slot_choices().any(func(entry): return entry.slot == 4), "a damaged profile can't be added as player two")
	m.select_slot(1)
	for i in 4: await process_frame
	m.hello.rpc_id(1, m.save)
	require(m.SAVE == ONE and m.save.slot_marker == "Story", "a healthy ride still loads")
	m.world_ready = true
	var home = load("res://../tools/slot_home_fixture.gd").new()
	home.main = m
	m.add_child(home)
	var raw := FileAccess.get_file_as_bytes(TWO)
	require(m.delete_slot(1) and m.SAVE == TWO, "delete the last played Story and fall back to Free Play")
	home._slow_tick()
	require(FileAccess.get_file_as_bytes(TWO) == raw, "the cottage timer on the title cannot grant a key or write to another slot")
	require(m.save.slot_marker == "Free" and not m.econ.has(1), "the previous rider's wallet is detached")
	# Return to the lobby and put another player in a saved seat.
	m.world_ready = false
	SF.write(ONE, old)
	var member: Dictionary = m.coop.join(1, 1)
	require(member.get("slot") == 1, "player two chose slot one")
	if member.get("slot") == 1:
		require(not m.delete_slot(1) and FileAccess.file_exists(ONE), "a joined profile cannot be deleted")
		require(m.delete_slot(2) and m.SAVE == THREE, "Continue skips a slot used by a local guest")
		m.coop.save_profiles()
		require(FileAccess.file_exists(ONE) and SF.read(ONE).bucks == 100 and member.earned == 0, "a profile switch grants no Rabbit Bucks to the guest")
		require(not "test" in member.save.get("rabbit_ears", []), "no collectibles move between slots")
		m.coop._commit_member_look(member, {"outfit":"hoodie"})
		require(SF.read(ONE).get("outfit") == "hoodie" and SF.read(THREE).bucks == 800, "the guest can still dress their own rider")
		m.save.bucks += 5
		m.coop.save_profiles()
		require(SF.read(ONE).bucks == 105, "earning five after the switch shares just five")
		m.coop.leave_all()
		require(m.delete_slot(1), "after leaving, the guest slot can be removed")
	# A later authority snapshot must update the wallet and rides while leaving
	# discoveries earned on this device intact.
	var remote := {"bucks":200, "owned":["bike"], "found":[], "free_play":false,
		"trail_finds":{"stems":["cosmos","cosmos","cosmos","cosmos"]}, "journal":{"postcards":[{"place":"Old"}], "frames":[]}}
	m.SAVE = THREE
	m.save = remote.duplicate(true)
	m.econ.clear()
	var ex = root.get_node("Interact").explore
	ex.main = m
	var mp := root.get_multiplayer()
	mp.multiplayer_peer = GuestPeer.new()
	m.set_save(remote.duplicate(true), "Welcome")
	m.save.bucks += 5
	m.save.secrets = {"daily":{"ride":true}}
	m.save.minigames = {"progress":{"mice_on_main":{"mouse_1":true}}}
	m.save.found.append("lore:liberty")
	m.save.rabbit_ears = ["ear_local"]
	m.save.shortcuts = {"open":["bridge_cleveland_park"], "docks":[]}
	m.save.trail_finds.stems.append("tulip")
	m.save.gift_bag = {"wildflowers":1}
	m.save.home = {"bunch":"trail cosmos cosmos cosmos cosmos tulip"}
	m.save.bike_tricks = {"chain":4}
	ex.journal().postcards.append({"place":"New", "frame":"pressed_flowers"})
	ex.commit()
	remote.bucks = 150
	remote.owned.append("skates")
	remote.found.append("photo:mouse")
	remote.rabbit_ears = ["q_delivery"]
	m.set_save(remote.duplicate(true), "At the shop")
	var latest = SF.read(THREE)
	require(latest.bucks == 155 and "skates" in latest.owned, "online purchases keep five locally earned bucks")
	require(latest.get("secrets",{}).has("daily") and latest.get("minigames",{}).has("progress"), "personal finds and outings stay on the guest's device")
	require(latest.found.has("lore:liberty") and latest.found.has("photo:mouse") and latest.get("shortcuts",{}).has("open"), "keep both riders' discoveries")
	require(latest.rabbit_ears.has("ear_local") and latest.rabbit_ears.has("q_delivery"), "a quest reward and a found ear both count")
	require(latest.trail_finds.stems.size() == 5 and latest.get("gift_bag",{}).get("wildflowers") == 1 and latest.get("home",{}).has("bunch"), "the fifth flower, gift and vase stay together")
	require(latest.journal.postcards.size() == 2 and "pressed_flowers" in latest.journal.frames and latest.bike_tricks.chain == 4, "the journal and personal records stay with the rider")
	m.set_save(remote.duplicate(true), "Already owned")
	require(m.save.bucks == 155, "a repeated balance cannot pay or charge twice")
	require(m.save.rabbit_ears.size() == 2, "another reply does not duplicate a hop")
	remote.bucks += 300
	m.set_save(remote.duplicate(true), "Helped finish the delivery")
	require(m.save.bucks == 455, "a shared reward is added once")
	mp.multiplayer_peer = GuestPeer.new()
	var next_ride: Dictionary = m.save.duplicate(true)
	m.set_save(next_ride, "Welcome back")
	require(m.save.bucks == 455, "on a new connection the host already knows about the five bucks")
	mp.multiplayer_peer = OfflineMultiplayerPeer.new()
	while not m._title_preloads_complete: await process_frame
	print("FAMILY SAVES ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
