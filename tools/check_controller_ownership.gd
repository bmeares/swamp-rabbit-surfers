# Isolated controller ownership and real GUI event routing, without world boot or slot writes.
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_controller_ownership.gd
extends SceneTree
var COOP: GDScript
var failures := 0
var pressed := 0
var backed := 0
class Rider extends Node3D:
	var coop_index := 0
class MenuStub extends Node:
	var title_ui = null
	var pause_ui = null
	var pauses := 0
	func toggle_pause(): pauses += 1
class Host extends Node3D:
	var world_ready := false
	var begin_pending := false
	var party_session := false
	var SAVE := "user://slot_1.json"
	var save := {}
	var msg := ""
	var menus := MenuStub.new()
	var coop: Node
	var map = null
	var lifestyle = null
	var content = null
	var travel = null
	var menu = null
	var shop = null
	var rider: Rider
	var _pause_escape_frame := -1
	func me(): return rider
func check(ok: bool, message: String):
	print("OWNERSHIP ","PASS " if ok else "FAIL ",message)
	if not ok: failures += 1
func button(device: int, index: int, down := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = index
	e.pressed = down
	return e
func motion(device: int, amount: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = JOY_AXIS_LEFT_Y
	e.axis_value = amount
	return e
func tap(device: int, index: int):
	Input.parse_input_event(button(device,index))
	await process_frame
	Input.parse_input_event(button(device,index,false))
	await process_frame
func _initialize(): call_deferred("run")
func run():
	COOP = load("res://coop/coop.gd")
	var fixture = load("res://../tools/controller_ownership_fixture.gd")
	for child in root.get_children():
		if child.name != "ControllerUI": child.process_mode = Node.PROCESS_MODE_DISABLED
	var ui := root.get_node("ControllerUI")
	ui.set_process(false)
	if Engine.has_meta("coop_host_device"): Engine.remove_meta("coop_host_device")
	var main := Host.new()
	main.name = "Main"
	root.add_child(main)
	main.add_child(main.menus)
	var coop = fixture.CoopProbe.new()
	main.coop = coop
	coop.main = main
	main.add_child(coop)
	var panel := VBoxContainer.new()
	panel.name = "OwnershipMenu"
	panel.position = Vector2(20,20)
	panel.add_to_group("coop_join_panel")
	panel.set_meta("on_back",func(): backed += 1)
	root.add_child(panel)
	var a := Button.new()
	a.text = "First"
	panel.add_child(a)
	var b := Button.new()
	b.text = "Second"
	panel.add_child(b)
	a.pressed.connect(func(): pressed += 1)
	b.pressed.connect(func(): pressed += 1)
	await process_frame
	coop._input(motion(0,0.2))
	check(COOP.host_device()==-1,"idle stick noise does not claim P1")
	a.grab_focus()
	await tap(3,JOY_BUTTON_A)
	check(COOP.host_device()==3 and coop.members.is_empty(),"first intentional nonzero pad claims P1 without joining")
	check(pressed==1,"first nonzero controller accepts a real GUI button")
	var mapped := true
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_") or COOP._local_action(String(action)): continue
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion: mapped = mapped and e.device==3
	check(mapped,"all serialized and any-device gameplay events bind to claimed P1")
	await tap(0,JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner()==b and coop._choosers.is_empty(),"unseated device zero navigates shared menu without joining")
	await tap(0,JOY_BUTTON_A)
	check(pressed==2 and coop.members.is_empty(),"A from another pad accepts menu without accidental join")
	check(not Input.is_action_pressed("jump"),"menu acceptance releases P1 gameplay alias")
	await tap(3,JOY_BUTTON_B)
	check(backed==1,"host B backs shared menu")
	var guest: Dictionary = coop.join(0,0)
	check(not guest.is_empty() and guest.index==2,"device zero can be P2 when P1 is nonzero")
	a.grab_focus()
	await tap(0,JOY_BUTTON_DPAD_DOWN)
	await tap(0,JOY_BUTTON_A)
	check(root.gui_get_focus_owner()==b and pressed==3,"joined device zero navigates and accepts real GUI")
	check(not Input.is_action_pressed("p2_jump") and not Input.is_action_pressed("p2_move_back"),"guest menu aliases and movement remain released")
	await tap(0,JOY_BUTTON_B)
	check(backed==2,"joined device zero backs shared menu")
	panel.remove_from_group("coop_join_panel")
	panel.hide()
	await tap(0,JOY_BUTTON_START)
	check(main.menus.pauses==1,"joined controller Start opens pause")
	coop._input(button(5,JOY_BUTTON_A))
	check(coop._choosers.is_empty(),"unseated gameplay A never starts a chooser")
	coop._input(button(5,JOY_BUTTON_START))
	check(coop._choosers.has(5),"explicit Start starts regular co-op slot chooser")
	coop._input(button(5,JOY_BUTTON_B))
	check(coop._choosers.is_empty(),"only chooser owner cancels its slot chooser")
	main.party_session = true
	coop._input(button(7,JOY_BUTTON_START))
	check(coop.members.size()==2 and coop.members[1].device==7 and coop.members[1].slot==0 and coop._choosers.is_empty(),"Party Start joins a guest immediately without a slot chooser")
	await process_frame
	await process_frame
	check(not is_instance_valid(coop.guest_wardrobe),"Party guest enters the shared crew without a forced wardrobe")
	# The optional guest-owned editor remains available separately from pairing.
	coop._wardrobe_queue.append(int(coop.members[1].index))
	coop._open_next_wardrobe()
	await process_frame
	check(is_instance_valid(coop.guest_wardrobe) and coop.guest_wardrobe.pad_device==7,"explicit optional wardrobe belongs to its guest controller")
	await tap(7,JOY_BUTTON_B)
	check(not is_instance_valid(coop.guest_wardrobe),"guest keeps the default look before returning to shared menus")
	var host_rider := Rider.new()
	host_rider.name = "1"
	main.add_child(host_rider)
	main.rider = host_rider
	var party = fixture.VoteProbe.new()
	party.main = main
	party.name = "Party"
	main.add_child(party)
	party.state={"phase":"results","vote_open":true,"roster":{"1":{}},"scheduled_course":"falls"}
	party._input(button(3,JOY_BUTTON_A))
	check(party.voter==host_rider,"Party voting recognizes actual nonzero P1 device")
	party.state.vote_open = false
	party._results_scroll = ScrollContainer.new()
	party._results_scroll.position = Vector2(20,20)
	party._results_scroll.size = Vector2(400,200)
	party.add_child(party._results_scroll)
	var result_column := VBoxContainer.new()
	party._results_scroll.add_child(result_column)
	var result_button := Button.new()
	result_button.text = "Next stage"
	result_button.pressed.connect(func(): pressed += 1)
	result_column.add_child(result_button)
	await process_frame
	result_button.grab_focus()
	await tap(0,JOY_BUTTON_A)
	check(ui.screen()==party._results_scroll and pressed==4,"guest accepts Party result actions when course voting is closed")
	check(not Input.is_action_pressed("p2_jump"),"non-voting Party results release guest gameplay alias")
	party.free()
	coop._joy_connection_changed(3,false)
	check(COOP.host_device()==-1,"host disconnection clears stale controller ownership")
	coop._input(motion(0,-1.0))
	check(COOP.host_device()==-1,"existing guest cannot silently claim disconnected host seat")
	check(not InputMap.event_is_action(motion(0,-1.0),"move_forward"),"guest cannot drive P1 while host is disconnected")
	coop._input(motion(9,-1.0))
	check(COOP.host_device()==9 and Input.is_action_pressed("move_forward"),"first unseated replacement stick claims host and immediately drives its action")
	for member in coop.members: coop._drop_actions(member.index)
	coop.members.clear()
	coop.free()
	var restored = fixture.CoopProbe.new()
	restored.main = main
	main.add_child(restored)
	check(COOP.host_device()==9,"host ownership persists through manager scene replacement")
	restored.free()
	main.free()
	panel.free()
	if Engine.has_meta("coop_host_device"): Engine.remove_meta("coop_host_device")
	if has_meta("coop_pending"): remove_meta("coop_pending")
	print("OWNERSHIP DONE failures=",failures)
	quit(1 if failures else 0)
