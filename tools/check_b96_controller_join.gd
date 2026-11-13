extends SceneTree
# Exercise shared-UI-first dispatch, paused setup, and a foreign pad while the
# host edits a Party card. No physical controllers, world boot or player saves.
var failures := 0
var checks := 0
var backs := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1; failures += int(not ok)
	print("JOIN96 ","PASS " if ok else "FAIL ",label)
func tap(device: int, button: int):
	for down in [true,false]:
		var event := InputEventJoypadButton.new()
		event.device=device; event.button_index=button; event.pressed=down
		Input.parse_input_event(event)
		await process_frame
func run():
	var fixture: Script=load("res://../tools/b96_controller_join_fixture.gd")
	for child in root.get_children():
		if child.name != "ControllerUI": child.process_mode=Node.PROCESS_MODE_DISABLED
	var ui := root.get_node("ControllerUI")
	ui.set_process(false)
	var main: Node = load("res://../tools/b84_couch_fixture.gd").Main.new()
	main.name="Main"; root.add_child(main); main.add_child(main.menus)
	var coop: Node = fixture.Crew.new(); coop.main=main; main.coop=coop; main.add_child(coop)
	var panel := Control.new(); panel.name="PartyGames"
	panel.set_meta("participant_cards", {"seat_controls":null})
	panel.add_to_group("coop_join_panel"); panel.set_meta("on_back",func():backs+=1)
	root.add_child(panel)
	# Godot can dispatch the autoload before the co-op node. Joining must not
	# depend on which node was added last or on the controller's device number.
	root.move_child(ui,root.get_child_count()-1)
	await process_frame
	await tap(3,JOY_BUTTON_A)
	paused=true
	await tap(0,JOY_BUTTON_START)
	check(coop.members.size()==1 and coop.members[0].device==0,"Party Start joins device zero even when shared UI runs first and setup is paused")
	check(backs==0,"joining never triggers Party Back")
	var party: Node = fixture.Party.new(); party.main=main; root.add_child(party)
	var cards: RefCounted = fixture.Cards.new(); cards.party=party; cards.panel=panel; cards.editor=Control.new()
	panel.add_child(cards.editor); panel.set_meta("editor_device",3)
	var seats: Node = load("res://party/lobby_seats.gd").new(); seats.setup(cards)
	panel.add_child(seats)
	await tap(7,JOY_BUTTON_START)
	check(coop.members.size()==2 and coop.members[1].device==7,"a friend joins while the host's Party card editor stays open")
	check(is_instance_valid(cards.editor) and backs==0,"joining leaves the host editor and page intact")
	for device in [9,11,13,15,17,19,21,23,25]: await tap(device,JOY_BUTTON_START)
	check(coop.members.size()==11 and coop.members.map(func(member):return member.index)==range(2,13),"twelve distinct controllers fill twelve seats without duplicates")
	await tap(27,JOY_BUTTON_START)
	check(coop.members.size()==11 and backs==0,"an extra controller cannot exceed twelve seats or close the page")
	seats.free(); panel.remove_from_group("coop_join_panel"); panel.free(); party.free()
	coop.leave_all(); main.party_session=false
	var setup := Control.new(); setup.name="FreePlaySetup"
	setup.set_meta("on_back",func():backs+=1)
	main.menus.add_child(setup); main.menus.title_ui=setup
	await tap(0,JOY_BUTTON_START)
	check(coop._choosers.has(0) and is_instance_valid(coop.join_panel),"Free Play setup Start opens the guest/slot picker instead of Back")
	await tap(0,JOY_BUTTON_A)
	check(coop.members.size()==1 and coop.members[0].device==0 and not coop._choosers.has(0),"Free Play picker A confirms exactly one guest")
	check(backs==0 and is_instance_valid(setup),"Free Play setup remains open throughout joining")
	coop.close_join(); coop.leave_all()
	# The host still controls Back; routing only reserves other pads' join input.
	await tap(3,JOY_BUTTON_START)
	check(backs==1,"host Start retains ordinary menu Back behavior")
	paused=false
	main.queue_free(); await process_frame
	print("JOIN96 RESULT checks=",checks," failures=",failures)
	quit(1 if failures else 0)
