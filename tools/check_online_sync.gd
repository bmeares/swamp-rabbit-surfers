extends SceneTree
## Online wallet, reward, wardrobe, Reedy Rides, FoodCounter, garden, magnet,
## and host-disconnect synchronization checks (merged from check_guest_sync,
## check_guest_rewards, and check_counter_sync).
## Run with: tools/run_check.sh check_online_sync -- --no-opening --safe-updates
const SF = preload("res://save_file.gd")
const WALLET = preload("res://ride_wallet.gd")
const ONE := "user://slot_1.json"
const INDEX := "user://slots.json"

var stub: Script
var fx
var server := SceneMultiplayer.new()
var guest := SceneMultiplayer.new()
var a
var b
var c: Node
var h: Node
var wire: Node
var ui: Node
var ctr: Node
var life: Node
var menu: Control
var rider: Node
var host_side_net: Node

func _initialize():
	run.call_deferred()

func require(ok: bool, label: String):
	fx.require(ok, label)

func flush():
	stub.flush(server, guest)

func wallet(expected: int, label: String):
	fx.wallet(c, h, expected, label)

func frames(n := 4):
	for i in n: await process_frame

func click(target: Control):
	var at := target.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e, true)
		await process_frame

func reset_save(amount: int):
	h.econ.erase(2)
	c.save = {"bucks": amount, "owned": [], "found": [], "free_play": false, "flags": [], "home": {"key": true}}
	c.join_profile()
	flush()

# --- Part 1: guest wallet, in-flight purchases, fishing, secrets, home, rejoin ---
func cafe_receipt():
	# A second visit before the receipt must show spendable cash and update
	# in place, keeping the gift row in focus when an order is declined.
	var food = load("res://ui/food_counter.gd").new()
	food.visible = false
	c.content.menu = food
	c.add_child(food)
	c.content.data.restaurants = c.content._by_id(JSON.parse_string(FileAccess.get_file_as_string("res://data/content/restaurants.json")).restaurants)
	reset_save(500)
	c.content.open_menu("swamp_rabbit_cafe")
	food.choices.get_node("Ride_bike").pressed.emit()
	food.purchase.pressed.emit()
	server.poll()
	c.content.open_menu("swamp_rabbit_cafe")
	food.choices.get_node("Gift_wrapped_gift").pressed.emit()
	require(food.cash == 0 and food.purchase.disabled, "the cafe shows only unreserved Bucks")
	flush()
	food.choices.get_node("Ride_bike").pressed.emit()
	require(food.purchase.disabled and food.caption.text.contains("yours"), "the cafe acknowledges a bike bought on the previous visit")
	food.hide()
	reset_save(500)
	h.players.get_node("2").position += Vector3(200, 0, 0)
	c.content._buy_ride("bike")
	server.poll()
	c.content.open_menu("swamp_rabbit_cafe")
	food.choices.get_node("Gift_wrapped_gift").pressed.emit()
	var selected = food.selected
	require(food.purchase.disabled, "order held while host checks distance")
	flush()
	require(food.selected == selected and food.cash == 500 and not food.purchase.disabled, "restore the spendable balance after a refusal")
	food.purchase.pressed.emit()
	flush()
	wallet(460, "gift paid after refusal")
	h.players.get_node("2").global_position = h.counter()
	food.hide()

func run_guest_sync():
	server = SceneMultiplayer.new()
	guest = SceneMultiplayer.new()
	a = stub.Pipe.new(1)
	b = stub.Pipe.new(2)
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	guest.multiplayer_peer = b
	h = stub.side(self, "HostScope", server)
	c = stub.side(self, "GuestScope", guest)
	c.SAVE = ONE
	a.peer_connected.emit(2)
	b.peer_connected.emit(1)
	flush()
	cafe_receipt()
	reset_save(1000)
	wallet(1000, "joined")
	c.content.friends.buy_gift("wrapped_gift")
	require(SF.read(ONE).bucks == 960, "a gift is safe on disk before the next packet")
	flush()
	wallet(960, "gift costs 40")
	c.content.commit("an unrelated choice")
	c.content.commit("another unrelated choice")
	flush()
	wallet(960, "two later commits")
	reset_save(1000)
	c.content._visit_green("greenville_theatre")
	require(SF.read(ONE).bucks == 1015, "a dropped connection cannot lose the visit")
	flush()
	wallet(1015, "playbill paid once")
	reset_save(1000)
	c.content._buy_ride("bike")
	flush()
	wallet(500, "bought bike")
	c.buy.rpc_id(1, "bike")
	flush()
	wallet(500, "identical balance repeated")
	reset_save(1000)
	c.content._buy_ride("bike")
	server.poll()
	require("bike" in h.econ[2].owned and not "bike" in c.save.owned, "purchase accepted and reply in flight")
	c.content.friends.buy_gift("wrapped_gift")
	flush()
	wallet(460, "bike and gift in flight")
	require("bike" in h.econ[2].owned and "bike" in SF.read(ONE).owned, "the bike stays bought")
	require(SF.read(ONE).gift_bag.wrapped_gift == 1, "the gift stays in the bag")
	reset_save(500)
	require(c.content._buy_ride("bike"), "request a bike with exact change")
	server.poll()
	require(not c.content.friends.buy_gift("wrapped_gift"), "cannot spend the pending bike payment")
	require(not c.content._buy_ride("bike"), "cannot order the same bike twice while waiting")
	flush()
	wallet(0, "exact bike price")
	require("bike" in c.save.owned and c.save.get("gift_bag", {}).is_empty(), "only the paid item delivered")
	h._award(2, 15, "Another visit")
	flush()
	c.content.commit("later")
	flush()
	wallet(15, "next payment after exact change")
	reset_save(540)
	require(c.content._buy_ride("bike"), "buy bike before a gift")
	server.poll()
	require(c.content.friends.buy_gift("wrapped_gift"), "can still spend the unreserved balance")
	flush()
	wallet(0, "exact payment for both purchases")
	reset_save(500)
	h.players.get_node("2").position += Vector3(200, 0, 0)
	require(c.content._buy_ride("bike"), "request after leaving the cafe on the host")
	flush()
	require("bike" not in c.save.owned and c.content.friends.buy_gift("wrapped_gift"), "declined purchase releases the hold")
	flush()
	wallet(460, "only the gift was paid for")
	h.players.get_node("2").global_position = h.counter()
	reset_save(1000)
	c.env = stub.ClockStub.new()
	c.add_child(c.env)
	var secrets = stub.SecretsOnly.new()
	c.add_child(secrets)
	var diary = stub.BookOnly.new()
	c.add_child(diary)
	diary.give_rod()
	var spot = stub.Spot.new()
	spot.p = c.me()
	diary.caught(spot, diary.book.data.great[0])
	var caught = SF.read(ONE).get("fishing", {})
	require(not caught.is_empty(), "caught the big one")
	c.content._buy_ride("bike")
	flush()
	var after = SF.read(ONE)
	require(caught == after.get("fishing", {}), "a bike reply cannot erase the fishing diary")
	require("goes_fishing" in after.flags and "fish_bartholomew" in after.flags, "catch and rod story flags survive")
	reset_save(495)
	secrets.pay(5, "local coin")
	c.content._buy_ride("bike")
	flush()
	wallet(0, "the fifth Buck can buy the bike immediately")
	require("bike" in SF.read(ONE).owned, "the host honored the new balance")
	h._award(2, 300, "Delivery")
	secrets.pay(5, "another coin")
	c.content.friends.buy_gift("wrapped_gift")
	flush()
	wallet(305, "a reward pending during a find cannot be spent until it arrives")
	c.content.friends.buy_gift("wrapped_gift")
	flush()
	wallet(265, "spend the shared reward")
	reset_save(1000)
	var home = load("res://../tools/slot_home_fixture.gd").new()
	home.main = c
	c.add_child(home)
	home._layer.free()
	home._fade.free()
	home.buy("dining_chair")
	flush()
	wallet(910, "personal room purchase")
	c.content.commit("unrelated visit")
	flush()
	wallet(910, "same chair after a visit")
	require(home.owned_n("dining_chair") == 1, "one chair")
	# Reconnect with the same rider but a different transport, like a fresh invitation.
	var saved = SF.read(ONE)
	reset_save(0)
	h.econ.erase(2)
	c.save = saved
	c.join_profile()
	flush()
	wallet(910, "rejoin")
	# Teardown Part 1
	server.multiplayer_peer = OfflineMultiplayerPeer.new()
	guest.multiplayer_peer = OfflineMultiplayerPeer.new()
	a.partner = null
	b.partner = null
	h.get_parent().free()
	c.get_parent().free()
	h = null
	c = null
	for p in [ONE, INDEX]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	await process_frame

# --- Part 2: checkpoint rewards and wardrobe look updates in flight ---
func run_guest_rewards():
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	server = SceneMultiplayer.new()
	guest = root.get_multiplayer()
	a = stub.Pipe.new(1)
	b = stub.Pipe.new(2)
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	h = stub.side(self, "HostScope", server)
	var hn = stub.LoopNet.new()
	hn.game = h
	h.get_parent().add_child(hn)
	c = stub.GuestAtTitle.new()
	c.name = "Main"
	c.process_mode = Node.PROCESS_MODE_DISABLED
	c.save = {"bucks": 625, "owned": [], "found": [], "free_play": false, "appearance": {"outfit": "casual"}, "outfit": "casual"}
	c.SAVE = ONE
	SF.write(ONE, c.save)
	SF.write(INDEX, {"active": 1})
	root.add_child(c)
	c.players.get_node("2").free()
	var r = stub.ClientRider.new()
	r._last_ride = "bike"
	r.name = "2"
	c.players.add_child(r)
	r.global_position = c.counter()
	guest.multiplayer_peer = b
	a.peer_connected.emit(2)
	b.peer_connected.emit(1)
	c.join_profile()
	flush()
	c.menus.hide_title()
	wallet(625, "new guest")
	var ix := root.get_node("Interact")
	ix.main = c
	ix.p = r
	var circuit = ix.loop
	circuit.route = PackedVector3Array([r.global_position, Vector3(300, 0, 0), Vector3(2000, 0, 0)])
	circuit.cp_idx = PackedInt32Array([0, 1, 2])
	circuit.cum = PackedFloat32Array([0, 300, 2000])
	circuit.line = MeshInstance3D.new()
	c.add_child(circuit.line)
	for i in 5: circuit.tick(1.0 / 60.0)
	require(circuit.paid == [[0, 50]] and c.msg.contains("Unity Park"), "one Unity checkpoint")
	require(SF.read(ONE).bucks == 675, "save the checkpoint before the next network frame")
	flush()
	c.save_time()
	wallet(675, "checkpoint")
	h._award(2, 70, "shared reward")
	c.menus.commit_look({"outfit": "hoodie"})
	require(SF.read(ONE).appearance.outfit == "hoodie", "guest's new hoodie saved")
	flush()
	wallet(745, "delayed award still credited")
	require(c.me().appearance.outfit == "hoodie" and h.econ[2].appearance.outfit == "hoodie", "same look for host and guest")
	require(SF.read(ONE).appearance.outfit == "hoodie" and c.me().outfit == "hoodie", "no rollback on an old award")
	h._award(2, 5, "a little extra")
	flush()
	wallet(750, "another award after the new look")
	require(not SF.read(ONE).has("_ride_look"), "appearance revision stays out of the slot")
	c.to_title()
	await process_frame
	require(SF.read(ONE).appearance.outfit == "hoodie" and SF.read(ONE).bucks == 750, "both survive a trip to the title")
	# Teardown Part 2
	ix.main = null
	ix.p = null
	server.multiplayer_peer = OfflineMultiplayerPeer.new()
	guest.multiplayer_peer = OfflineMultiplayerPeer.new()
	a.partner = null
	b.partner = null
	h.get_parent().free()
	c.free()
	h = null
	c = null
	for p in [ONE, INDEX]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	await process_frame

# --- Part 3: Reedy Rides, FoodCounter cross-holds, garden/magnet indoors, host loss ---
func install_life(game: Node) -> Node:
	var x = load("res://content/lifestyle.gd").new()
	x.main = game
	x.name = "Lifestyle"
	game.lifestyle = x
	game.add_child(x)
	if game == c:
		x.process_mode = Node.PROCESS_MODE_PAUSABLE
		x.set_process(false)
		for q in x.get_children():
			if q != x.layer: q.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		x.mission_music.process_mode = Node.PROCESS_MODE_DISABLED
	return x

func setup_counter_env():
	for child in root.get_children():
		if child.name != "ControllerUI": child.process_mode = Node.PROCESS_MODE_DISABLED
	for child in root.get_node("Interact").find_children("*", "Node", true, false):
		child.process_mode = Node.PROCESS_MODE_DISABLED
	server = SceneMultiplayer.new()
	guest = root.get_multiplayer()
	a = stub.Pipe.new(1)
	b = stub.Link.new(2)
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	h = stub.side(self, "HostScope", server)
	var host_world = stub.FastWorld.new()
	host_world.name = "World"
	h.add_child(host_world)
	host_side_net = stub.LoopNet.new()
	host_side_net.game = h
	h.get_parent().add_child(host_side_net)
	install_life(h)
	root.size = Vector2i(1280, 720)
	wire = root.get_node("Net")
	wire.process_mode = Node.PROCESS_MODE_ALWAYS
	wire.set_physics_process(false)
	ui = root.get_node("ControllerUI")
	SF.write(ONE, {"bucks": 450, "owned": [], "found": [], "free_play": false, "appearance": {"outfit": "casual"}, "outfit": "casual"})
	SF.write(INDEX, {"active": 1, "legacy_migrated": true})
	c = stub.GuestAtTitle.new()
	c.name = "Main"
	c.process_mode = Node.PROCESS_MODE_DISABLED
	c._restore_slot_binding()
	c.save = SF.read(c.SAVE)
	root.add_child(c)
	require(c.prepare_online_profile(), "online profile ready")
	current_scene = c
	ctr = c.content
	ctr.data.restaurants = ctr._by_id(JSON.parse_string(FileAccess.get_file_as_string("res://data/content/restaurants.json")).restaurants)
	menu = load("res://ui/food_counter.gd").new()
	menu.process_mode = Node.PROCESS_MODE_PAUSABLE
	menu.visible = false
	ctr.menu = menu
	c.add_child(menu)
	c.content = null
	life = install_life(c)
	c.players.get_node("2").free()
	rider = stub.ClientRider.new()
	rider.name = "2"
	c.players.add_child(rider)
	rider.global_position = c.counter()
	rider.appearance = c.save.get("appearance", {})
	guest.multiplayer_peer = b
	a.peer_connected.emit(2)
	b.peer_connected.emit(1)
	if not guest.server_disconnected.is_connected(wire._on_host_gone):
		guest.server_disconnected.connect(wire._on_host_gone)
	c.join_profile()
	flush()
	c.menus.hide_title()
	c.world_ready = true
	await frames()

func reseed(bucks: int):
	h.econ.erase(2)
	c.save = {"bucks": bucks, "owned": [], "found": [], "free_play": false, "appearance": {"outfit": "casual"}, "outfit": "casual"}
	SF.write(ONE, c.save)
	rider.mode = "walk"
	rider.allowed = ["walk"]
	rider.parked = false
	h.players.get_node("2").global_position = h.counter()
	c.join_profile()
	flush()
	await frames()

func check_reward_unlocks_reedy():
	await reseed(450)
	c.menus.open_store()
	await frames()
	var store = life.panel
	await click(store.tab_buttons["Vehicles"])
	await frames()
	require(store.purchase.disabled and store.balance.text == "450", "Reedy Buy disabled when short of funds")
	h._award(2, 60, "+60 reward")
	flush()
	await frames()
	require(not store.purchase.disabled and store.purchase.text == "Buy" and store.balance.text == "510", "sufficient reward enables Buy without tab switch")
	await click(store.purchase)
	require(store.purchase.text == "Yes, buy for 500", "enabled Buy opens confirmation")
	life.close_panel()
	await frames()

func check_cafe_receipts_update_reedy():
	for approved in [false, true]:
		await reseed(500)
		h.players.get_node("2").global_position = h.counter() if approved else h.counter() + Vector3(200, 0, 0)
		require(ctr._buy_ride("bike"), "cafe order sent")
		server.poll()
		c.menus.open_store()
		await frames()
		var store = life.panel
		await click(store.tab_buttons["Vehicles"])
		await frames()
		require(store.purchase.disabled and store.purchase.text == "Ordering…" and store.balance.text == "0", "Reedy shows pending cafe order")
		flush()
		await frames()
		if approved:
			require(not store.purchase.disabled and store.purchase.text == "Ride it now", "cafe approval updates Reedy to Ride it now")
			await click(store.purchase)
			await frames()
			require(not is_instance_valid(life.panel) and rider.mode == "bike", "Ride it now mounts confirmed cafe bike")
		else:
			require(not store.purchase.disabled and store.purchase.text == "Buy" and store.balance.text == "500", "cafe refusal restores Reedy Buy")
			await click(store.purchase)
			require(store.purchase.text == "Yes, buy for 500", "refused cafe bike can be bought in Reedy")
			life.close_panel()
			await frames()

func check_cross_hold_in_food_counter():
	await reseed(1000)
	c.menus.open_store()
	await frames()
	var store = life.panel
	await click(store.tab_buttons["Vehicles"])
	await frames()
	await click(store.purchase)
	await click(store.purchase)
	require(WALLET.pending(c, "store/bike") and WALLET.available(c, c.save) == 500, "Reedy bike hold active with 500 spare")
	life.close_panel()
	await frames()
	ctr.open_menu("swamp_rabbit_cafe")
	await frames()
	menu.choices.get_node("Ride_bike").pressed.emit()
	await frames()
	require(menu.cash == 500 and menu.purchase.disabled and "Waiting" in menu.caption.text, "FoodCounter blocks duplicate bike order while Reedy order is pending")
	# Decline from Reedy Rides (does not emit _guest_progress.updated) must still unlock FoodCounter.
	h.econ[2].bucks = 0
	server.poll()
	guest.poll()
	await frames()
	require(menu.cash == 1000 and not menu.purchase.disabled and menu.caption.text == "", "FoodCounter restores balance after Reedy purchase_declined")
	menu.hide()
	await frames()

func check_garden_and_snacks():
	await reseed(600)
	for side_game: Node in [c, h]:
		var garden = load("res://content/community.gd").new()
		garden.main = side_game
		garden.name = "Community"
		side_game.community = garden
		side_game.add_child(garden)
	h.players.get_node("2").free()
	var visitor = stub.ClientRider.new()
	visitor.name = "2"
	h.players.add_child(visitor)
	var plot: Dictionary = h.community.data.plots[0]
	var spot := Vector2(plot.xz[0], plot.xz[1])
	visitor.position = Vector3(spot.x, 0.0, spot.y)
	for step in ["planted", "watered"]:
		c.community.request.rpc_id(1, plot.id)
		flush()
		require(SF.read(ONE).get("community", {}).get("plots", {}).has(plot.id) and c.community.state(c.save).plots == h.community.state(h.econ[2]).plots, "guest keeps the bed they " + step)
	h.econ[2].community.elapsed += h.community.data.grow_seconds + 5
	c.community.request.rpc_id(1, plot.id)
	flush()
	require(SF.read(ONE).get("community", {}).get("harvests", 0) == 1 and c.save.community.plots.is_empty(), "guest keeps the harvest")
	wallet(600 + int(h.community.data.harvest_bucks), "harvest paid once")
	# A Trail Cookie bought during the visit collects coins right away.
	var coin: Dictionary = h.lifestyle.rabbit_tokens.tokens[0]
	var coin_xz: Vector2 = h.lifestyle.rabbit_tokens.authored_xz(coin)
	visitor.position = Vector3(coin_xz.x, 0.0, coin_xz.y)
	rider.stamina = 0.5
	var cookie: Dictionary = life.progression.snack("trail_cookie")
	require(life.progression.buy_snack(cookie), "buy a Trail Cookie")
	flush()
	life.progression.magnet_claim.rpc_id(1, str(coin.id), 3.0)
	flush()
	require(coin.id in SF.read(ONE).get("rabbit_tokens", []), "the cookie's magnet collects a coin at a friend's place")
	# Outdoor guest gardening and magnet pickups still work while the host is indoors.
	# Place the guest at independent outdoor coordinates (y = 0.0 from HostScope/Main/World)
	# so reverting outdoor_ground() to ground() (ROOM_Y) genuinely fails both checks.
	var host_rider = stub.ClientRider.new()
	host_rider.name = "1"
	h.players.add_child(host_rider)
	h.lifestyle.enter({"id": "visit", "name": "Cafe", "kind": "cafe"})
	var plot2: Dictionary = h.community.data.plots[1]
	var plot2_xz := Vector2(plot2.xz[0], plot2.xz[1])
	require(absf(h.ground(plot2_xz).y) > 5.0 and is_equal_approx(h.outdoor_ground(plot2_xz).y, 0.0), "indoor host separates ground() from outdoor_ground()")
	visitor.position = Vector3(plot2_xz.x, 0.0, plot2_xz.y)
	c.community.request.rpc_id(1, plot2.id)
	flush()
	require(c.community.state(c.save).plots.has(plot2.id), "outdoor guest can garden while host is indoors")
	var coin2: Dictionary = h.lifestyle.rabbit_tokens.tokens[1]
	var coin2_xz: Vector2 = h.lifestyle.rabbit_tokens.authored_xz(coin2)
	visitor.position = Vector3(coin2_xz.x, 0.0, coin2_xz.y)
	life.progression.magnet_claim.rpc_id(1, str(coin2.id), 3.0)
	flush()
	require(coin2.id in SF.read(ONE).get("rabbit_tokens", []), "outdoor guest magnet works while host is indoors")
	h.lifestyle.leave()
	host_rider.free()

func check_host_loss_closes_counters():
	await reseed(600)
	var world := Node3D.new()
	world.name = "World"
	c.add_child(world)
	life.enter({"id": "visit", "name": "Cafe", "kind": "cafe"})
	require(life.inside and not world.visible, "guest is indoors before disconnect")
	# The disk is full when the bike's receipt arrives, and has room again later.
	DirAccess.rename_absolute(ONE, ONE + ".saved")
	DirAccess.make_dir_absolute(ONE)
	c.msg = ""
	h.econ[2].owned.append("bike")
	h.set_save.rpc_id(2, h.econ[2], "Bike!")
	flush()
	require(c.msg.contains("can’t save"), "a receipt that can't be saved says so")
	DirAccess.remove_absolute(ONE)
	DirAccess.rename_absolute(ONE + ".saved", ONE)
	ctr.open_menu("swamp_rabbit_cafe")
	await frames()
	require(menu.visible, "FoodCounter open before disconnect")
	c.menus.open_store()
	await frames()
	require(is_instance_valid(life.panel) and life.panel.is_visible_in_tree(), "Reedy Rides open before disconnect")
	var map_stub := Control.new()
	map_stub.visible = true
	c.map = map_stub
	c.add_child(map_stub)
	await c.menus.open_pause()
	await frames()
	c.menus.open_wardrobe()
	await frames()
	require(ui.screen() != null and ui.screen().name == "Wardrobe", "Wardrobe owns focus before disconnect")
	b.live = false
	b.peer_disconnected.emit(1)
	guest.poll()
	if wire.online(): guest.server_disconnected.emit()
	await frames(8)
	require(not wire.online() and c.menus.title_ui != null, "host loss returns to title")
	require(not is_instance_valid(life.panel) or not life.panel.is_visible_in_tree(), "host loss closes Reedy Rides")
	require(not menu.visible, "host loss hides FoodCounter")
	require(c.menus.pause_ui == null and c.menus.wardrobe_ui == null and not map_stub.visible, "host loss clears Pause, Wardrobe and Map")
	require(not life.inside and world.visible and world.process_mode == Node.PROCESS_MODE_INHERIT, "host loss brings the city back")
	require("bike" in SF.read(ONE).owned, "host loss saves the bike that didn't fit earlier")
	require(ui.screen() != null and ui.screen().get_meta("screen", "") == "join_friend", "reconnect screen owns focus instead of stale Wardrobe")
	if ui.screen() and ui.screen().get_meta("screen", "") == "join_friend":
		var back = ui.screen().find_child("Back", true, false)
		await click(back)
		await frames()
		require(ui.screen().get_meta("screen", "") != "join_friend", "mouse Back works immediately on reconnect screen")
	c.menus.hide_title()
	await frames()
	require(c.menus.pause_ui == null and not paused, "hiding title after disconnect leaves no stale Pause screen")

func run():
	create_timer(120).timeout.connect(func(): quit(5))
	if FileAccess.file_exists(ONE) or FileAccess.file_exists(INDEX):
		print("Run in a disposable profile with tools/run_check.sh.")
		quit(2)
		return
	stub = load("res://../tools/guest_sync_fixture.gd")
	fx = stub.new()
	fx.fail_tag = "ONLINE SYNC FAIL"
	multiplayer_poll = false
	await run_guest_sync()
	await run_guest_rewards()
	await setup_counter_env()
	await check_reward_unlocks_reedy()
	await check_cafe_receipts_update_reedy()
	await check_cross_hold_in_food_counter()
	await check_garden_and_snacks()
	await check_host_loss_closes_counters()
	if guest.server_disconnected.is_connected(wire._on_host_gone):
		guest.server_disconnected.disconnect(wire._on_host_gone)
	guest.multiplayer_peer = OfflineMultiplayerPeer.new()
	server.multiplayer_peer = OfflineMultiplayerPeer.new()
	a.partner = null
	b.partner = null
	print("ONLINE SYNC ", fx.checks, " checks, ", fx.failures, " failures")
	quit(1 if fx.failures else 0)
