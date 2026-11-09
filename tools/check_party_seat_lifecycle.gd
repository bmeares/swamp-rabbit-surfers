extends SceneTree
# Real Main/Coop lifecycle and input maps; tiny actors/world keep this focused.
var checks := 0
var failures := 0

func _initialize(): call_deferred("run")

func check(value: bool, label: String):
	checks+=1
	print("PARTY_SEATS ", "PASS " if value else "FAIL ", label)
	if not value: failures+=1

func frames(count:=3):
	for frame in count: await process_frame

func start(device: int) -> InputEventJoypadButton:
	var event:=InputEventJoypadButton.new(); event.device=device; event.button_index=JOY_BUTTON_START; event.pressed=true
	return event

func bound_to(action: String, device: int) -> bool:
	var pads:=InputMap.action_get_events(action).filter(func(event): return event is InputEventJoypadButton or event is InputEventJoypadMotion)
	return not pads.is_empty() and pads.all(func(event): return event.device==device)

func run():
	for autoload in root.get_children():
		var nodes: Array=[autoload]; nodes.append_array(autoload.find_children("*","",true,false))
		for node in nodes:
			node.process_mode=Node.PROCESS_MODE_DISABLED
			node.set_process(false); node.set_physics_process(false)
	var fixture=load("res://../tools/party_seat_fixture.gd")
	var host: Node=fixture.Host.new(); host.name="Main"; root.add_child(host); current_scene=host
	host.SAVE="user://seat-story.json"
	host.save={"bucks":917,"outfit":"casual","found":[],"owned":[],"free_play":true}
	FileAccess.open(host.SAVE,FileAccess.WRITE).store_string("Story sentinel")
	var crew: Node=host.local_coop()
	crew._claim_host(4)
	host._enter_party_session()
	var second: Dictionary=crew.join(7,0)
	var third: Dictionary=crew.join(9,0)
	second.appearance={"outfit":"cycling"}; third.appearance={"outfit":"casual","helmet_colour":3}
	host._offline(); crew.restore_pending()
	var old_riders: Array=crew.riders().duplicate()
	Input.action_press("jump"); Input.action_press("p2_jump"); Input.action_press("p3_jump")
	host.to_title()
	check(not host.party_session and crew._party_suspended and crew.members.size()==2,"Party return suspends both paired seats")
	check(crew.members.map(func(member):return [member.index,member.device])==[[2,7],[3,9]] and crew.host_device()==4,"title preserves host and guest device/seat identity")
	check(crew.riders().is_empty() and not has_meta("coop_pending"),"title retains no guest actors or pending gameplay spawns")
	check(not Input.is_action_pressed("jump") and not Input.is_action_pressed("p2_jump") and not Input.is_action_pressed("p3_jump"),"held actions are released on Party exit")
	check(bound_to("p2_jump",2147483647) and bound_to("p3_jump",2147483647),"suspended gameplay aliases cannot consume controller input")
	check(FileAccess.get_file_as_string(host.SAVE)=="Story sentinel","Party exit preserves the Story save bytes")
	await frames()
	check(old_riders.all(func(rider):return not is_instance_valid(rider)),"old riders are freed after the title transition")
	crew._process(0.1)
	check(crew.riders().is_empty(),"a title tick cannot respawn suspended riders")
	crew._joy_connection_changed(9,false); crew.connected=[4,7,12]
	check(third.get("disconnected",false) and crew._reconnect_member(start(12)),"a replacement controller reconnects the reserved guest on the title")
	check(third.index==3 and third.device==12 and not third.disconnected and bound_to("p3_jump",2147483647),"reconnection retains seat/look without waking gameplay aliases")
	var replacement:=InputEventJoypadButton.new(); replacement.button_index=JOY_BUTTON_X
	InputMap.action_erase_events("jump"); InputMap.action_add_event("jump",replacement)
	crew.refresh_input_bindings()
	host._enter_party_session()
	check(not crew._party_suspended and crew.members.size()==2 and has_meta("coop_pending"),"Party reentry restores the paired roster before loading")
	check(bound_to("p2_jump",7) and bound_to("p3_jump",12) and bound_to("jump",4),"restored maps follow each current device after a runtime rebind")
	check(InputMap.action_get_events("p3_jump")[0].button_index==JOY_BUTTON_X and third.appearance.helmet_colour==3,"new bindings and personal appearance survive the round trip")
	host.cancel_party_setup()
	check(crew._party_suspended and crew.members.size()==2 and not has_meta("coop_pending"),"canceling an unopened Party lobby preserves seats too")
	crew._joy_connection_changed(4,false)
	check(crew.host_device()<0 and not crew._reconnect_member(start(27)),"unfamiliar reconnect cannot take a guest while P1 is missing")
	crew._claim_host(27); crew.connected=[27,7,12]
	crew.leave(2)
	host._enter_party_session()
	check(crew.members.size()==1 and third.index==3 and third.device==12 and not InputMap.has_action("p2_jump"),"explicit leave stays removed while the remaining seat number is stable")
	host._offline(); crew.restore_pending()
	check(crew.riders().size()==1 and crew.riders()[0].name=="Local3","only the retained seat spawns when a new world begins")
	var selected: Node=host.me(); selected.outfit="selected_party_costume"
	var save_before: Dictionary=host.save.duplicate(true)
	var stale: Dictionary={"bucks":9999,"outfit":"cycling","found":[],"owned":[],"free_play":true}
	host.set_save(stale,"late pickup"); host._award(1,100,"late award")
	check(host.save==save_before and host.econ[1].bucks==save_before.bucks and selected.outfit=="selected_party_costume" and host.applied==0,"late Story currency cannot replace Party save, wallet or costume")
	host._physics_process_body(0.1)
	check(not host.get_node("World/springer_street_tunnel/pickup").visible,"Party hides the tunnel pickup immediately and during physics")
	host.to_title()
	check(host.get_node("World/springer_street_tunnel/pickup").visible,"return restores an uncollected Story tunnel pickup")
	FileAccess.open("user://slot_2.json",FileAccess.WRITE).store_string("Guest Story sentinel")
	third.slot=2; third.save={"bucks":44}; third.dirty=true
	crew.save_profiles()
	check(FileAccess.get_file_as_string("user://slot_2.json")=="Guest Story sentinel","title suspension cannot write Party data into an attached Story slot")
	await host.begin(false)
	check(not host.begin_pending and host.me()!=null and not host.party_session and not crew._party_suspended and crew.members.is_empty() and crew.riders().is_empty() and not has_meta("coop_pending"),"ordinary Story begin discards Party-only seats before spawning")
	check(FileAccess.get_file_as_string("user://slot_2.json")=="Guest Story sentinel" and not InputMap.has_action("p3_jump"),"Story transition leaves guest saves untouched and removes old aliases")
	host.me().outfit="selected_party_costume"; host.competitive_party().state={"phase":"playing"}
	var balance: int=host.econ[1].bucks
	host.set_save(stale,"late embedded round pickup"); host._award(1,100,"embedded award")
	check(host.me().outfit=="selected_party_costume" and host.econ[1].bucks==balance,"an embedded Story competition has the same stale-award protection")
	host.competitive_party().stop_round()
	host.set_save(stale,"ordinary Story save")
	check(host.save==stale and host.me().outfit=="cycling" and host.applied==1 and JSON.parse_string(FileAccess.get_file_as_string(host.SAVE)).bucks==9999,"ordinary Story saving and appearance application still work")
	crew.join(16,0); Input.action_press("p2_jump")
	host.free(); await frames()
	check(not InputMap.has_action("p2_jump") and not Engine.has_meta("coop_pads"),"scene exit drops old guest aliases and controller reservations")
	print("PARTY_SEATS RESULT ",checks," checks ",failures," failures")
	quit(1 if failures else 0)
