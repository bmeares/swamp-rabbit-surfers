extends SceneTree
# Real joypad GUI events, real menus/Party widgets, isolated flat-world launch.
const KEYBOARD = preload("res://ui/controller_keyboard.gd")
var main: Node
var ui: Node
var checks := 0
var failures := 0
var guard := PackedByteArray()
func _initialize(): call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
	checks+=1;print("COUCH_UI ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
	if not ok: failures+=1
func frames(count:=3):
	for index in count: await process_frame
func tap(index: int,device:=3):
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new();event.device=device;event.button_index=index;event.pressed=pressed
		Input.parse_input_event(event)
		await process_frame
func path_to(target: Control) -> Array:
	var screen: Node=ui.screen()
	ui.focus_screen(screen)
	var start:=root.gui_get_focus_owner()
	if start==null:return []
	var pending: Array=[start];var seen: Dictionary={start:[]}
	var directions: Array=[["focus_neighbor_top",JOY_BUTTON_DPAD_UP],["focus_neighbor_bottom",JOY_BUTTON_DPAD_DOWN],["focus_neighbor_left",JOY_BUTTON_DPAD_LEFT],["focus_neighbor_right",JOY_BUTTON_DPAD_RIGHT]]
	while not pending.is_empty():
		var current: Control=pending.pop_front()
		if current==target:return seen[current]
		for direction in directions:
			var link: NodePath=current.get(direction[0]);var next: Control=current.get_node_or_null(link) if not link.is_empty() else null
			if next==null or seen.has(next) or not next.is_visible_in_tree() or next.focus_mode!=Control.FOCUS_ALL:continue
			seen[next]=seen[current]+[direction[1]];pending.append(next)
	return []
func navigate(target: Control) -> bool:
	if not is_instance_valid(target):check(false,"target exists for navigation");return false
	for attempt in 100:
		if root.gui_get_focus_owner()==target:return true
		var path:=path_to(target)
		var before:=root.gui_get_focus_owner()
		if path.is_empty():
			# Scrolling changes spatial neighbors. Traverse toward the pinned
			# footer before rebuilding; a static graph need not yet reach it.
			var scroll: ScrollContainer=ui._scroll_of(before)
			if scroll==null or scroll.is_ancestor_of(target):break
			await tap(JOY_BUTTON_DPAD_DOWN if target.get_global_rect().get_center().y>=scroll.get_global_rect().get_center().y else JOY_BUTTON_DPAD_UP)
		else:await tap(path[0])
		if root.gui_get_focus_owner()==before:break
	check(false,"D-pad can reach "+str(target.name),{"focus":root.gui_get_focus_owner(),"screen":ui.screen()})
	return false
# Party uses an independent pointer for each seat. The controller's shared
# focus is pinned to the start button, even while that hand edits a rider.
func party_pointer(target: Control):
	var view:Node=ui.screen()
	if not is_instance_valid(view) or not view.has_meta("participant_cards"): return null
	var cards=view.get_meta("participant_cards")
	if is_instance_valid(cards.editor) or not is_instance_valid(target) or not view.is_ancestor_of(target): return null
	return cards.seat_controls.hands

func activate(target: Control):
	var hand=party_pointer(target)
	if hand:
		hand.point_to(3,target)
		await frames(2)
		check(hand.target_at(hand.hands[3].position)==target,"host pointer reaches "+str(target.name))
		await tap(JOY_BUTTON_A)
		await frames(2)
	elif await navigate(target):await tap(JOY_BUTTON_A);await frames(2)
func choose(option: OptionButton,down:=1):
	if party_pointer(option):
		var before:=option.selected
		for i in down: await activate(option)
		check(option.selected==posmod(before+down,option.item_count),"pointer advances "+str(option.name))
		return
	if not await navigate(option):return
	if DisplayServer.get_name()=="headless":
		# PopupMenu::_input_from_window_internal rejects joypads without an OS
		# focused window. Dummy has none; native HID QA covers that routing.
		# Exercise the engine popup's real selection callback, not widget wiring.
		var next:=posmod(option.selected+down,option.item_count)
		option.get_popup().index_pressed.emit(next)
		check(option.selected==next,"popup selection applies "+str(option.name))
		option.get_popup().hide()
	else:
		await tap(JOY_BUTTON_A)
		for index in down:await tap(JOY_BUTTON_DPAD_DOWN)
		await tap(JOY_BUTTON_A)
	await frames(2)
func find_button(parent: Node,text: String) -> Button:
	for button in parent.find_children("*","Button",true,false):
		if button.text==text and button.is_visible_in_tree():return button
	return null
func keyboard_character(character: String):
	var keyboard: Control=get_first_node_in_group("controller_keyboard")
	await activate(keyboard.find_child("Key_"+str(character.to_lower().unicode_at(0)),true,false))
func keyboard_checks(field: LineEdit):
	var before:=field.text
	await activate(field)
	var keyboard: Control=get_first_node_in_group("controller_keyboard")
	check(keyboard!=null and ui.screen()==keyboard,"A on a name opens the top controller keyboard")
	if keyboard==null:return
	check(keyboard._draft==before and field.text==before,"opening A does not type a key or alter the underlying name")
	await keyboard_character("j");await keyboard_character("o");await keyboard_character("e")
	check(keyboard._draft=="joe" and field.text==before,"controller letters replace the selected draft without saving early")
	await tap(JOY_BUTTON_X);await tap(JOY_BUTTON_Y)
	check(keyboard._draft=="jo ","X deletes and Y adds a space without gameplay aliases")
	await tap(JOY_BUTTON_B);await frames(2)
	check(get_first_node_in_group("controller_keyboard")==null and field.text==before and root.gui_get_focus_owner()==field,"B cancels only text entry and restores name focus")
	await activate(field);keyboard=get_first_node_in_group("controller_keyboard")
	await keyboard_character("r");await keyboard_character("i");await keyboard_character("v");await keyboard_character("e");await keyboard_character("r")
	await tap(JOY_BUTTON_START);await frames(2)
	check(field.text=="river" and get_first_node_in_group("controller_keyboard")==null,"Start accepts the draft without submitting or starting Party")
	check(not Input.is_action_pressed("pause") and not Input.is_action_pressed("use") and not Input.is_action_pressed("cycle_mode"),"keyboard hotkeys release gameplay aliases")
	for size in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(640,360),Vector2i(390,844),Vector2i(844,390)]:
		root.size=size;await frames(2)
		keyboard=KEYBOARD.open(field);await frames(3)
		ui.focus_screen(keyboard)
		check(root.get_visible_rect().grow(1).encloses(keyboard.panel.get_global_rect()),"keyboard fits "+str(size),keyboard.panel.get_global_rect())
		await activate(keyboard.find_child("Done",true,false))
		check(get_first_node_in_group("controller_keyboard")==null,"D-pad and A can reach Done at "+str(size))
	root.size=Vector2i(1280,720);await frames(2)
	field.text="Zoë🐸";keyboard=KEYBOARD.open(field);await frames(2)
	keyboard.move_cursor(99);keyboard.insert("x".repeat(30));check(keyboard._draft.length()==18,"Unicode text entry obeys the real18-character field limit")
	keyboard.erase();check(keyboard._draft.length()==17,"deleting a bounded Unicode draft removes one character safely")
	keyboard.cancel();field.text="river"
func case(count: int):
	main=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main
	main.SAVE="user://couch_story_guard.json";main.save={"bucks":241,"free_play":false,"time":{"season":"fall","hour":6.75,"day":9,"frozen":false}}
	guard="unchanged story guard".to_utf8_buffer();FileAccess.open(main.SAVE,FileAccess.WRITE).store_buffer(guard)
	var crew: Node=main.local_coop()
	for index in range(2,count+1):crew.members.append({"index":index,"device":index+2,"appearance":{}})
	main.menus.show_title();await frames(3)
	check(ui.screen()==main.menus.title_ui,"controller begins on actual title screen")
	await activate(main.menus.title_ui.find_child("Play",true,false))
	var friends:Button=main.menus.title_ui.find_child("Friends",true,false)
	check(friends.is_visible_in_tree(),"Play reveals the Friends route")
	await activate(friends)
	check(ui.screen().get_meta("screen","")=="friends","D-pad/A opens Friends from title")
	await activate(ui.screen().find_child("Competitive",true,false))
	var party: Node=main.competitive_party();party.set_physics_process(false)
	check(ui.screen()==party.panel and main.party_session and main.me()==null,"Friends opens standalone Party setup before world/player loading")
	var cards=party.panel.get_meta("participant_cards")
	# 2.59.0: A on a human card opens that pad's private in-card editor (party/lobby_seats.gd; check_b91_lobby covers
	# its fields). The full participant editor is the pointer/touch path (cards.edit), which the pad then drives.
	var seats: Node=cards.seat_controls
	await frames(7)
	var hand=seats.hands
	hand.point_to(3,cards.buttons[0])
	await tap(JOY_BUTTON_DPAD_LEFT)
	check(hand.target_at(hand.hands[3].position)!=cards.buttons[0],"host D-pad navigates from their seat to game selection")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(hand.target_at(hand.hands[3].position)==cards.buttons[0],"host D-pad returns to their seat")
	await tap(JOY_BUTTON_A)
	check(seats.drafts.has(0) and not is_instance_valid(cards.editor),"A on the host's card opens its private in-card editor")
	await tap(JOY_BUTTON_B);await frames(2)
	check(not seats.drafts.has(0) and is_instance_valid(party.panel) and ui.screen()==party.panel,"B closes only the private editor and stays in setup")
	cards.edit(count-1);await frames(3)
	check(is_instance_valid(cards.editor),"full participant editor opens for the selected seat")
	if not is_instance_valid(cards.editor):party._close_menu();main.free();await frames(3);return
	var field: LineEdit=cards.editor.find_child("PlayerName",true,false)
	if count==1:await keyboard_checks(field)
	else:
		await activate(field);await keyboard_character("s");await keyboard_character("i");await keyboard_character("x");await tap(JOY_BUTTON_START);await frames(2)
	# Costume and hat are left/right carousels since 2.59.0 (their OptionButtons stay hidden); check_b91_lobby covers them.
	await activate(cards.editor.find_child("Wardrobe",true,false))
	check(is_instance_valid(cards.wardrobe),"controller opens detailed dressing room")
	if is_instance_valid(cards.wardrobe):
		await tap(JOY_BUTTON_RIGHT_SHOULDER);check(not cards.wardrobe.dress_up,"RB switches dressing room to face and hair")
		await tap(JOY_BUTTON_LEFT_SHOULDER);check(cards.wardrobe.dress_up,"LB switches dressing room back to costumes")
		await tap(JOY_BUTTON_START);await frames(3)
		check(not is_instance_valid(cards.wardrobe) and is_instance_valid(cards.editor),"Start accepts a look and returns to the same participant editor")
	await activate(cards.editor.find_child("ApplyParticipant",true,false))
	check(not is_instance_valid(cards.editor) and cards.cards[count-1].name==("river" if count==1 else "six"),"Ready keeps the controller-entered participant name")
	var profile_key: String="1" if count==1 else "local6"
	var saved: Dictionary=load("res://party/profiles.gd").read_saved().get(profile_key,{})
	check(saved.get("name","")==cards.cards[count-1].name and saved.get("appearance",{})==cards.cards[count-1].appearance,"Ready persists the selected seat's name and complete costume/hat appearance")
	if count==6:
		# The format is chosen on visual cards since 2.59.0 (CircuitFormat stays as the hidden canonical value).
		await activate(party.panel.find_child("FormatCards",true,false).cards[2])
		check(party.panel.find_child("CircuitFormat",true,false).selected==2,"D-pad/A on the Practice card selects practice")
		# Pick Soccer explicitly: the practice card no longer leaves the picker one step before it, and only kinds without
		# a fixed clock (Soccer) show MatchDuration.
		var picker: OptionButton=party.panel.find_child("GameChoice",true,false)
		await choose(picker,posmod(party.CIRCUIT.find("soccer")-picker.selected,picker.item_count))
	await activate(party.panel.find_child("OptionsToggle",true,false))
	check(party.panel.find_child("CupSeason",true,false)==null,"atmosphere has no controller menu setting")
	var duration: OptionButton=party.panel.find_child("MatchDuration",true,false)
	check(duration!=null and duration.item_count==2,"soccer duration uses two controller-selectable choices")
	if count==6:await choose(duration)
	var pending: Array=[]
	for index in range(2,count+1):pending.append({"index":index})
	if not pending.is_empty():set_meta("coop_pending",pending)
	await activate(party.panel.find_child("StartParty",true,false))
	var deadline:=Time.get_ticks_msec()+10000
	while main.begin_pending and Time.get_ticks_msec()<deadline:await process_frame
	check(not main.begin_pending and main.me()!=null and party.state.get("phase","")=="countdown","A starts the real prepared round and finishes loading")
	check(party.state.get("roster",{}).values().filter(func(row):return not row.get("bot",false)).size()>=count,"round retains the selected human crew")
	check(party.state.roster.get(profile_key,{}).get("name","")==("river" if count==1 else "six"),"prepared gameplay roster receives the edited seat name")
	if count==6:check(party.state.kind=="soccer" and int(party.state.config.duration)==90,"controller-selected practice and90-second duration reach gameplay")
	party.set_physics_process(false);party.state.phase="playing";party._finish();party.set_physics_process(false);party._show_result_controls();await frames(3)
	check(ui.screen()==party._results_scroll,"results own controller focus")
	var next_text: String="Play again" if party.state.config.get("format","")=="practice" else "Restart Party Games" if party.state.get("cup_complete",false) else "Next event"
	await activate(find_button(party._results_controls,next_text));await frames(4)
	check(party.state.phase=="countdown","controller advances or replays results into a fresh round")
	party.set_physics_process(false);party.state.phase="playing";party._finish();party._show_result_controls();await frames(2)
	await tap(JOY_BUTTON_B);await frames(2)
	check(is_instance_valid(party.panel) and ui.screen()==party.panel,"B on results opens Party setup")
	check(FileAccess.get_file_as_bytes(main.SAVE)==guard,"controller customization and round actions preserve Story file bytes")
	party._close_menu();party.stop_round();paused=false;main.free();await frames(3)
func run():
	root.size=Vector2i(1280,800)
	root.gui_embed_subwindows=true
	for node in root.find_children("*","Node",true,false):
		if node.name!="ControllerUI" and not root.get_node("ControllerUI").is_ancestor_of(node):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
	ui=root.get_node("ControllerUI");ui.pad_active=true
	await case(1)
	await case(6)
	print("COUCH_UI_RESULT checks=",checks," failures=",failures)
	quit(1 if failures else 0)
