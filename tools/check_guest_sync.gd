extends SceneTree
# Two real SceneMultiplayers exchanging ordered packets in process, no sockets.
const SF = preload("res://save_file.gd")
class Pipe extends MultiplayerPeerExtension:
	var who: int
	var partner: Pipe
	var packets: Array = []
	var chan := 0
	var target := 0
	var mode := TRANSFER_MODE_RELIABLE
	func _init(which: int): who = which
	func _get_unique_id() -> int: return who
	func _is_server() -> bool: return who == 1
	func _get_connection_status() -> ConnectionStatus: return CONNECTION_CONNECTED
	func _get_available_packet_count() -> int: return packets.size()
	func _poll(): pass
	func _close(): pass
	func _is_server_relay_supported() -> bool: return true
	func _is_refusing_new_connections() -> bool: return false
	func _set_refuse_new_connections(_v: bool): pass
	func _set_target_peer(p: int): target = p
	func _set_transfer_channel(ch: int): chan = ch
	func _get_transfer_channel() -> int: return chan
	func _set_transfer_mode(m: TransferMode): mode = m
	func _get_transfer_mode() -> TransferMode: return mode
	func _get_max_packet_size() -> int: return 1048000
	func _put_packet_script(buf: PackedByteArray) -> Error:
		if (target == 0 or target == partner.who) and not buf.is_empty():
			partner.packets.append([who, chan, mode, buf.duplicate()])
		return OK
	func _get_packet_script() -> PackedByteArray: return packets.pop_front()[3]
	func _get_packet_peer() -> int: return packets[0][0] if not packets.is_empty() else 0
	func _get_packet_channel() -> int: return packets[0][1] if not packets.is_empty() else 0
	func _get_packet_mode() -> TransferMode: return packets[0][2] if not packets.is_empty() else TRANSFER_MODE_RELIABLE
	func _disconnect_peer(_p: int,_force: bool): pass

var server := SceneMultiplayer.new()
var guest := SceneMultiplayer.new()
var a := Pipe.new(1)
var b := Pipe.new(2)
var c: Node
var h: Node

func _initialize():
	run.call_deferred()

func side(label: String, api: SceneMultiplayer) -> Node:
	var scope := Node.new()
	scope.name = label
	scope.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(scope)
	set_multiplayer(api, scope.get_path())
	var game = load("res://../tools/guest_sync_fixture.gd").MinimalGame.new()
	game.name = "Main"
	scope.add_child(game)
	return game

func flush():
	for i in 8:
		server.poll()
		guest.poll()

var stub: Script
const ONE := "user://slot_1.json"
var checks := 0
var failures := 0

func require(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("GUEST SYNC FAIL ", label)

func wallet(expected: int, label: String):
	var disk = SF.read(c.SAVE)
	var totals := [int(c.save.bucks), int(h.econ[2].bucks), int(disk.get("bucks", -1))]
	require(totals == [expected, expected, expected], "%s: wanted %d, got rider / host / disk %s" % [label,expected,totals])
	require(not disk.has("_ride_adjustment"), "session bookkeeping stays off disk")

func reset_save(amount: int):
	h.econ.erase(2)
	c.save = {"bucks":amount,"owned":[],"found":[],"free_play":false,"flags":[],"home":{"key":true}}
	c.join_profile()
	flush()

func cafe_receipt():
	# A second visit before the receipt must show spendable cash and update
	# in place, keeping the gift row in focus when an order is declined.
	var menu = load("res://ui/food_counter.gd").new()
	menu.visible = false
	c.content.menu = menu
	c.add_child(menu)
	c.content.data.restaurants = c.content._by_id(JSON.parse_string(FileAccess.get_file_as_string("res://data/content/restaurants.json")).restaurants)
	reset_save(500)
	c.content.open_menu("swamp_rabbit_cafe")
	menu.choices.get_node("Ride_bike").pressed.emit()
	menu.purchase.pressed.emit()
	server.poll()
	c.content.open_menu("swamp_rabbit_cafe")
	menu.choices.get_node("Gift_wrapped_gift").pressed.emit()
	require(menu.cash == 0 and menu.purchase.disabled, "the cafe shows only unreserved Bucks")
	flush()
	menu.choices.get_node("Ride_bike").pressed.emit()
	require(menu.purchase.disabled and menu.caption.text.contains("yours"), "the cafe acknowledges a bike bought on the previous visit")
	menu.hide()
	reset_save(500)
	h.players.get_node("2").position += Vector3(200,0,0)
	c.content._buy_ride("bike")
	server.poll()
	c.content.open_menu("swamp_rabbit_cafe")
	menu.choices.get_node("Gift_wrapped_gift").pressed.emit()
	var selected = menu.selected
	require(menu.purchase.disabled, "order held while host checks distance")
	flush()
	require(menu.selected == selected and menu.cash == 500 and not menu.purchase.disabled, "restore the spendable balance after a refusal")
	menu.purchase.pressed.emit()
	flush()
	wallet(460, "gift paid after refusal")
	h.players.get_node("2").global_position = h.counter()
	menu.hide()

func run():
	create_timer(30).timeout.connect(func(): quit(5))
	stub = load("res://../tools/guest_sync_fixture.gd")
	if FileAccess.file_exists(ONE) or FileAccess.file_exists("user://slots.json"):
		print("Run in a disposable profile with tools/run_check.sh.")
		quit(2)
		return
	multiplayer_poll = false
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	guest.multiplayer_peer = b
	h = side("HostScope",server)
	c = side("GuestScope",guest)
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
	c.buy.rpc_id(1,"bike")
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
	h._award(2,15,"Another visit")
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
	h.players.get_node("2").position += Vector3(200,0,0)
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
	diary.caught(spot,diary.book.data.great[0])
	var caught = SF.read(ONE).get("fishing", {})
	require(not caught.is_empty(), "caught the big one")
	c.content._buy_ride("bike")
	flush()
	var after = SF.read(ONE)
	require(caught == after.get("fishing",{}), "a bike reply cannot erase the fishing diary")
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
	a.partner = null
	b.partner = null
	print("GUEST SYNC ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
