extends "res://../tools/check_guest_sync.gd"
## Verify Reedy Rides and FoodCounter stay in sync with delayed online receipts,
## refusals, rewards, cross-store holds, and host disconnects.
const WALLET := preload("res://ride_wallet.gd")
const INDEX := "user://slots.json"

class Link extends Pipe:
	var live := true
	func _get_connection_status() -> ConnectionStatus:
		return CONNECTION_CONNECTED if live else CONNECTION_DISCONNECTED
	func _close(): live = false
	func _poll():
		if not live: return

class Rider extends CharacterBody3D:
	var free_play := false
	var allowed := []
	var outfit := "casual"
	var appearance := {}
	var parked := false
	var indoors := false
	var _last_ride := "walk"
	var cam: Camera3D
	var coop_index := 0
	var mode := "walk"
	var hold_clip := ""
	var gear_fuel := 1.0
	var gear_endurance := 1.0
	var gear_walk_endurance := 1.0
	var gear_jump := 1.0
	var gear_speed := 1.0
	var gear_regen := 1.0
	var stamina := 1.0
	var stamina_rings := 1
	var cam_yaw := 0.0
	var cam_pitch := 0.0
	var _cam_fresh := false
	var speed_mult := 1.0
	var regen_mult := 1.0
	func _build_visual(): pass
	func select_vehicle(id: String): mode = id

var wire: Node
var ui: Node
var ctr: Node
var life: Node
var menu: Control
var rider: Rider
var host_side_net: Node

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

func setup_env():
	stub = load("res://../tools/guest_sync_fixture.gd")
	multiplayer_poll = false
	for child in root.get_children():
		if child.name != "ControllerUI": child.process_mode = Node.PROCESS_MODE_DISABLED
	for child in root.get_node("Interact").find_children("*", "Node", true, false):
		child.process_mode = Node.PROCESS_MODE_DISABLED
	guest = root.get_multiplayer()
	b = Link.new(2)
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	h = side("HostScope", server)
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
	rider = Rider.new()
	rider.name = "2"
	c.players.add_child(rider)
	rider.global_position = c.counter()
	rider.appearance = c.save.get("appearance", {})
	guest.multiplayer_peer = b
	a.peer_connected.emit(2)
	b.peer_connected.emit(1)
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
	for side: Node in [c, h]:
		var garden = load("res://content/community.gd").new()
		garden.main = side
		garden.name = "Community"
		side.community = garden
		side.add_child(garden)
	h.players.get_node("2").free()
	var visitor := Rider.new()
	visitor.name = "2"
	h.players.add_child(visitor)
	var plot: Dictionary = h.community.data.plots[0]
	var spot := Vector2(plot.xz[0], plot.xz[1])
	visitor.position = h.ground(spot)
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
	visitor.position = h.lifestyle.rabbit_tokens.position_for(coin, true)
	rider.stamina = 0.5
	var cookie: Dictionary = life.progression.snack("trail_cookie")
	require(life.progression.buy_snack(cookie), "buy a Trail Cookie")
	flush()
	life.progression.magnet_claim.rpc_id(1, str(coin.id), 3.0)
	flush()
	require(coin.id in SF.read(ONE).get("rabbit_tokens", []), "the cookie's magnet collects a coin at a friend's place")
	# Outdoor guest gardening and magnet pickups still work while the host is indoors.
	var host_rider := Rider.new()
	host_rider.name = "1"
	h.players.add_child(host_rider)
	h.lifestyle.enter({"id": "visit", "name": "Cafe", "kind": "cafe"})
	var plot2: Dictionary = h.community.data.plots[1]
	visitor.position = h.outdoor_ground(Vector2(plot2.xz[0], plot2.xz[1]))
	c.community.request.rpc_id(1, plot2.id)
	flush()
	require(c.community.state(c.save).plots.has(plot2.id), "outdoor guest can garden while host is indoors")
	var coin2: Dictionary = h.lifestyle.rabbit_tokens.tokens[1]
	visitor.position = h.lifestyle.rabbit_tokens.position_for(coin2, true)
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
	create_timer(45).timeout.connect(func(): quit(5))
	if FileAccess.file_exists(ONE) or FileAccess.file_exists(INDEX):
		print("Run in a disposable profile.")
		quit(2)
		return
	await setup_env()
	await check_reward_unlocks_reedy()
	await check_cafe_receipts_update_reedy()
	await check_cross_hold_in_food_counter()
	await check_garden_and_snacks()
	await check_host_loss_closes_counters()
	guest.multiplayer_peer = OfflineMultiplayerPeer.new()
	server.multiplayer_peer = OfflineMultiplayerPeer.new()
	a.partner = null
	b.partner = null
	print("COUNTER SYNC ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
