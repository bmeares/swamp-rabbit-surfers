extends SceneTree
## tools/run_check.sh check_couch_ledger. Real local rewards, receipts and slot writes.
const SF = preload("res://save_file.gd")
const ONE := "user://slot_1.json"
const TWO := "user://slot_2.json"
const THREE := "user://slot_3.json"
const CHAIR := "dining_chair"
var checks := 0
var failures := 0

func _initialize(): run.call_deferred()

func require(ok: bool, what: String):
	checks += 1
	if not ok:
		failures += 1
		print("COUCH LEDGER FAIL ", what)

func run():
	var paths := ["user://slots.json", "user://save.json"]
	for i in 7: paths.append("user://slot_%d.json" % i)
	for path in paths:
		for target in [path, path + ".new"]:
			if FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target):
				quit(2)
				return
	var game = load("res://../tools/guest_sync_fixture.gd").MinimalGame.new()
	game.name = "CouchTest"
	game.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(game)
	game.SAVE = ONE
	game.save = {"bucks":1200, "owned":[], "found":[], "free_play":false, "home":{"key":true}}
	game.hello.rpc_id(1, game.save)
	for path in [TWO, THREE]:
		require(SF.write(path, {"bucks":100, "owned":[], "found":[], "free_play":false}), "create " + path)
	var coop: Node = game.local_coop()
	var original := FileAccess.get_file_as_bytes(TWO)
	var file := FileAccess.open(TWO, FileAccess.WRITE)
	file.store_string("{")
	file.close()
	require(coop.join(1, 2).is_empty() and SF.unreadable(TWO), "a damaged slot cannot join")
	file = FileAccess.open(TWO, FileAccess.WRITE)
	file.store_buffer(original)
	file.close()
	var member: Dictionary = coop.join(1, 2)
	require(member.get("slot") == 2 and not SF.unreadable(TWO), "joining installs the recovered profile")
	var guest: Dictionary = coop.join(2, 0)
	var home = load("res://../tools/slot_home_fixture.gd").new()
	home.main = game
	game.add_child(home)
	home._layer.free()
	home._fade.free()
	var price := int(home.items[CHAIR].price)
	require(price > 0 and home.try_piece(CHAIR) and home.primary(), "place a paid chair")
	for i in 3:
		if i > 0: home.decor_history.step(home, true)
		require(coop.save_profiles() and SF.read(ONE).bucks == 1200 - price, "pay the chair receipt")
		home.decor_history.step(home, false)
		require(coop.save_profiles() and SF.read(ONE).bucks == 1200, "undo returns the receipt to P1")
		require(SF.read(TWO).bucks == 100 and member.earned == 0 and guest.earned == 0, "a refund earns nothing")

	# An award smaller than the price must survive either side of a catalog order.
	game._award(1, 3, "Three Bucks")
	require(home.buy(CHAIR) == "" and coop.save_profiles() and SF.read(TWO).bucks == 103, "earn three before paying")
	game._award(1, 1, "One Buck")
	home.adjust_order(CHAIR, price, false)
	home.commit()
	require(coop.save_profiles() and coop.save_profiles() and SF.read(TWO).bucks == 104 and guest.earned == 4, "earn one before a refund exactly once")

	# Join and Leave All both happen before the next periodic sync.
	game.econ[1].rabbit_legs = ["shared"]
	game.econ[1].friends = {"mike":{"pts":1}}
	game._award(1, 123, "Earned 123")
	var late: Dictionary = coop.join(3, 3)
	require(coop.save_profiles() and SF.read(TWO).bucks == 227 and guest.earned == 127, "existing riders get the pending award")
	require(SF.read(TWO).rabbit_legs == ["shared"] and SF.read(TWO).friends.mike.pts == 1, "share power-ups and friendship too")
	require(late.earned == 0 and SF.read(THREE).bucks == 100 and not late.save.get("rabbit_legs", []).has("shared"), "no back pay for a new rider")
	game._award(1, 100, "Earned 100")
	require(coop.leave_all() and SF.read(TWO).bucks == 327 and SF.read(THREE).bucks == 200, "save the final reward for everyone")
	require(guest.earned == 227 and not FileAccess.file_exists("user://slot_0.json"), "guest earnings last for this session only")

	member = coop.join(1, 2)
	guest = coop.join(2, 0)
	late = coop.join(3, 3)
	game._award(1, 1, "One Buck")
	require(coop.leave(late.index) and SF.read(THREE).bucks == 201 and guest.earned == 1, "one rider leaves before sync")
	late = coop.join(3, 3)
	var pending: Array = get_meta("coop_pending").duplicate(true)
	# Block the scratch file with a directory. An empty target leaves no
	# previous bytes for SaveFile's in-place fallback, even as root.
	original = FileAccess.get_file_as_bytes(TWO)
	require(DirAccess.make_dir_absolute(TWO + ".new") == OK, "block the scratch file")
	file = FileAccess.open(TWO, FileAccess.WRITE)
	file.close()
	game._award(1, 2, "Two Bucks")
	require(not coop.save_profiles() and member.dirty and member.save.bucks == 330, "keep the failed write in memory")
	require(SF.read(THREE).bucks == 203 and not late.dirty, "the other slot still saves")
	require(not coop.leave(member.index) and coop.members.has(member) and InputMap.has_action("p2_jump"), "failed removal preserves the seat and controls")
	require(not coop.leave_all() and coop.members.size() == 3 and get_meta("coop_pending") == pending, "failed group exit keeps all pending joins")
	coop._commit_member_look(member, {"outfit":"cycling"})
	require(member.dirty and member.save.appearance.outfit == "cycling", "a wardrobe change is also kept for retry")
	require(game.msg.contains("slot 2") and coop.toast_text().contains("slot 2"), "the warning is visible even with the HUD hidden")
	require(FileAccess.get_file_as_bytes(TWO).is_empty() and guest.earned == 3, "retries preserve the file and never repeat rewards")
	var saved = SF.read(THREE)
	require(DirAccess.remove_absolute(THREE) == OK, "simulate a missing slot")
	game._award(1, 1, "One Buck")
	require(not coop.leave_all() and late.dirty and member.dirty and not FileAccess.file_exists(THREE), "keep both riders without recreating a missing file")
	require(coop.toast_text().contains("slot 2") and coop.toast_text().contains("slot 3"), "identify both failed saves")
	require(DirAccess.remove_absolute(TWO + ".new") == OK, "restore the scratch path")
	file = FileAccess.open(TWO, FileAccess.WRITE)
	file.store_buffer(original)
	file.close()
	require(coop.leave(member.index) and SF.read(TWO).bucks == 331, "retry saves the restored slot with the newest award")
	require(SF.read(TWO).appearance.outfit == "cycling" and not member.dirty and not InputMap.has_action("p2_jump"), "save the look and release the seat")
	require(not coop.toast_text().contains("slot 2") and coop.toast_text().contains("slot 3"), "keep the remaining warning")
	require(SF.write(THREE, saved) and coop.leave_all() and SF.read(THREE).bucks == 204, "group exit retries the missing profile once")
	require(not coop.active() and not has_meta("coop_pending") and guest.earned == 4 and coop.toast_text().is_empty(), "the party disbands after a successful save")
	# Neighborhood homes have a separate furnishing menu. Pay and remove
	# on different sync ticks, like a rider looking around between purchases.
	member = coop.join(1, 2)
	var baseline := int(member.save.bucks)
	var life = load("res://content/lifestyle.gd").new()
	life.main = game
	game.add_child(life)
	life.current = life.catalog.homes[0]
	life.state().owned.append(life.current.id)
	life.state().rooms[life.current.id] = {"palette": 0, "furniture": []}
	var rider = load("res://../tools/guest_sync_fixture.gd").HostRider.new()
	rider.name = "1"
	game.players.add_child(rider)
	life.room = Node3D.new()
	life.add_child(life.room)
	for i in 2:
		var before := int(game.save.bucks)
		life.add_furniture(life.catalog.furniture[0])
		require(coop.save_profiles() and game.save.bucks < before, "pay for neighborhood furniture")
		life.remove_last()
		require(coop.save_profiles() and game.save.bucks == before, "remove the sofa for its price")
		require(SF.read(TWO).bucks == baseline and member.earned == 0, "neighborhood refunds aren't earnings")
	game._award(1, 15, "Fifteen Bucks")
	require(game.content.friends.buy_gift("wrapped_gift"), "spend immediately after a reward")
	require(coop.leave_all() and SF.read(TWO).bucks == baseline + 15, "share the full award before checkout")
	print("COUCH LEDGER ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
