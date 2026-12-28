extends "res://../tools/check_guest_sync.gd"
# Exercise the same autoload, wardrobe and checkpoint as a connected player.
# Poll each direction by hand to put the reward in flight during the change.
class ClientRider extends CharacterBody3D:
	var free_play := false
	var allowed := []
	var outfit := "casual"
	var appearance := {}
	var parked := false
	var indoors := false
	var _last_ride := "bike"
	var cam: Camera3D
	var coop_index := 0

func run():
	if FileAccess.file_exists(ONE) or FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	create_timer(90).timeout.connect(func(): quit(5))
	multiplayer_poll = false
	stub = load("res://../tools/guest_sync_fixture.gd")
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	guest = root.get_multiplayer()
	a.partner = b
	b.partner = a
	server.multiplayer_peer = a
	h = side("HostScope", server)
	var hn = stub.LoopNet.new()
	hn.game = h
	h.get_parent().add_child(hn)
	c = stub.GuestAtTitle.new()
	c.name = "Main"
	c.process_mode = Node.PROCESS_MODE_DISABLED
	c.save = {"bucks":625, "owned":[], "found":[], "free_play":false, "appearance":{"outfit":"casual"}, "outfit":"casual"}
	c.SAVE = ONE
	SF.write(ONE, c.save)
	SF.write("user://slots.json", {"active":1})
	root.add_child(c)
	c.players.get_node("2").free()
	var rider := ClientRider.new()
	rider.name = "2"
	c.players.add_child(rider)
	rider.global_position = c.counter()
	guest.multiplayer_peer = b
	a.peer_connected.emit(2)
	b.peer_connected.emit(1)
	c.join_profile()
	flush()
	c.menus.hide_title()
	wallet(625, "new guest")
	var ix := root.get_node("Interact")
	ix.main = c
	ix.p = rider
	var circuit = ix.loop
	circuit.route = PackedVector3Array([rider.global_position, Vector3(300,0,0), Vector3(2000,0,0)])
	circuit.cp_idx = PackedInt32Array([0,1,2])
	circuit.cum = PackedFloat32Array([0,300,2000])
	circuit.line = MeshInstance3D.new()
	c.add_child(circuit.line)
	for i in 5: circuit.tick(1.0/60.0)
	require(circuit.paid == [[0,50]] and c.msg.contains("Unity Park"), "one Unity checkpoint")
	require(SF.read(ONE).bucks == 675, "save the checkpoint before the next network frame")
	flush()
	c.save_time()
	wallet(675, "checkpoint")
	h._award(2,70,"shared reward")
	c.menus.commit_look({"outfit":"hoodie"})
	require(SF.read(ONE).appearance.outfit == "hoodie", "guest's new hoodie saved")
	flush()
	wallet(745, "delayed award still credited")
	require(c.me().appearance.outfit == "hoodie" and h.econ[2].appearance.outfit == "hoodie", "same look for host and guest")
	require(SF.read(ONE).appearance.outfit == "hoodie" and c.me().outfit == "hoodie", "no rollback on an old award")
	h._award(2,5,"a little extra")
	flush()
	wallet(750, "another award after the new look")
	require(not SF.read(ONE).has("_ride_look"), "appearance revision stays out of the slot")
	c.to_title()
	await process_frame
	require(SF.read(ONE).appearance.outfit == "hoodie" and SF.read(ONE).bucks == 750, "both survive a trip to the title")
	a.partner = null
	b.partner = null
	print("GUEST REWARDS ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
