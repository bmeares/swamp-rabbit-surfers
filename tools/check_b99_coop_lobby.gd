extends SceneTree
var checks:=0
var failures:=0
class SaveStub extends Node3D:
 var inside := false
 var director: Node
 var panel: Control
 var concert_return: Dictionary={}
 func save():pass
class RiderStub extends Node3D:      # ui/info_cards.gd asks how fast she rides
 var mode:="walk"
 var speed:=0.
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("COOP99 ","PASS " if ok else "FAIL ",label)
func frames(count:=3):
 for n in count:await process_frame
func tap(device: int,index: int):
 for down in [true,false]:
  var event:=InputEventJoypadButton.new();event.device=device;event.button_index=index;event.pressed=down;Input.parse_input_event(event);await process_frame
func run():
 for node in root.get_children():
  if node.name!="ControllerUI":
   var nodes: Array=[node];nodes.append_array(node.find_children("*","Node",true,false))
   for child in nodes:child.process_mode=Node.PROCESS_MODE_DISABLED;child.set_process(false);child.set_physics_process(false)
 var ui:=root.get_node("ControllerUI");ui.set_process(false)
 var main: Node=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main
 main.world_ready=false
 var coop: Node=load("res://../tools/b99_coop_lobby_fixture.gd").Crew.new();coop.main=main;main.coop=coop;main.add_child(coop);coop._claim_host(3)
 var menus: Node=main.menus
 var title:=Control.new();title.name="Title";menus.add_child(title);menus.title_ui=title
 menus.show_play_here();await frames(5)
 var mini: Control=title.find_child("CoopMiniLobby",true,false)
 check(mini!=null and mini.find_child("CoopRoster",true,false)!=null and title.find_child("ChooseGame",true,false)!=null,"main-menu local co-op opens a pairing roster before any game loads")
 mini.find_child("HostWardrobe",true,false).pressed.emit();await frames()
 check(is_instance_valid(menus.wardrobe_ui),"P1 can choose a wardrobe before selecting a game")
 var look: Dictionary=main.PLAYER.normalize({"build":"female","hair":"bob","outfit":"cycling"})
 menus.wardrobe_ui.done.emit(look);menus.wardrobe_ui.queue_free();await frames()
 check(get_meta("coop_host_look",{}).get("build","")=="female" and not FileAccess.file_exists(main.SAVE),"pre-game host wardrobe is staged without modifying an unselected save")
 await tap(7,JOY_BUTTON_START);await frames()
 check(coop._choosers.has(7) and is_instance_valid(coop.join_panel),"Start assigns an already-connected extra controller through its own Guest/save picker")
 check(coop.join_panel.find_child("PairConnectedControllers",true,false)!=null,"pairing page also offers an explicit connected-controller button")
 await tap(7,JOY_BUTTON_A);await frames(6)
 check(coop.members.size()==1 and coop.members[0].device==7 and is_instance_valid(coop.guest_wardrobe),"confirming Guest assigns P2 and opens that player's wardrobe before loading")
 coop.guest_wardrobe.done.emit(look);await frames(4)
 check(coop.members[0].appearance.build=="female" and get_meta("coop_pending",[])[0].appearance.build=="female","P2 wardrobe choice follows the pending crew through game loading")
 coop.close_join();await frames();mini.refresh()
 check(mini.find_child("Wardrobe2",true,false)!=null and mini.find_child("CoopPlayerCount",true,false).text.begins_with("2 / 12"),"mini lobby lists paired P2 with wardrobe access and the 12-player capacity")
 for n in 4:mini.hands._process(.016)
 check(mini.hands.hands.size()==2 and mini.hands.hands[3].position!=mini.hands.hands[7].position,"co-op mini lobby gives P1 and P2 distinct hand positions after layout")
 mini.find_child("Wardrobe2",true,false).pressed.emit();await frames(4)
 check(is_instance_valid(coop.guest_wardrobe) and coop._wardrobe_index==2,"an already-paired player's wardrobe can be reopened from the mini lobby")
 coop._close_guest_wardrobe();await frames()
 # Exercise the real Friends-page routing, with a pause page above gameplay.
 menus.title_ui=null;title.queue_free();await frames()
 var pause:=Control.new();pause.name="Pause";menus.add_child(pause);menus.pause_ui=pause
 var friends: Control=menus.open_friends()
 check(ui.screen()==friends,"in-game Friends page owns controller input")
 paused=true
 await tap(9,JOY_BUTTON_START);await frames()
 check(coop._choosers.has(9) and is_instance_valid(coop.join_panel),"already-connected controller Start pairs from Friends instead of navigating Back")
 await tap(9,JOY_BUTTON_A);await frames(4)
 check(coop.members.size()==2 and coop.members[1].index==3 and coop.members[1].device==9,"Friends confirms a new P3 without replacing the host or P2")
 coop._close_guest_wardrobe();coop.close_join();await frames()
 var controls: Control=menus._controller_sensitivity();var toggle: CheckButton=controls.find_child("SeparateCamera",true,false)
 check(toggle!=null and not toggle.button_pressed,"Controls exposes separate camera disabled by default")
 toggle.button_pressed=true
 var feel: Script=load("res://player/feel_prefs.gd");feel.reload()
 check(feel.separate_camera(),"Controls toggle saves the independent camera choice")
 toggle.button_pressed=false;feel.reload()
 check(not feel.separate_camera(),"Controls toggle immediately saves the united camera choice")
 controls.free()
 paused=false
 menus.pause_ui=null;pause.free()
 var rider:=RiderStub.new();rider.name="1";main.players.add_child(rider)
 main.lifestyle=SaveStub.new();main.add_child(main.lifestyle)
 var hud: Node=load("res://ui/hud.gd").new(main);main.add_child(hud);hud.set_process(false)
 var cards: Node=load("res://ui/info_cards.gd").new();cards.main=main;main.add_child(cards);cards.set_process(false)
 hud.show_card("Now entering North Main","Found during shared-camera play.")
 cards._process(0.1)
 check(not cards.panel.visible,"a place that only says its name opens no card (it is on the small sign of the HUD)")
 hud.show_card("Mice on Main","Found during shared-camera play.")
 cards._process(0.1)
 check(cards.panel.visible,"a discovery card appears while sharing one view")
 coop._set_split(true)
 coop.members[0].view=coop._new_view(2)
 coop._layout()
 cards._process(0.1)
 check(not cards.panel.visible,"an open discovery card clears when split screen begins")
 hud.show_card("Shoeless Joe Jackson","Found while the split-screen views are active.")
 cards._process(0.1)
 check(not cards.panel.visible,"a discovery card stays off split-screen views")
 check(cards.state().history.any(func(entry):return entry.title=="Shoeless Joe Jackson"),"split-screen discovery is saved to the Scrapbook")
 coop._set_split(false)
 cards._process(0.1)
 check(not cards.panel.visible,"a split-screen discovery does not pop up after leaving split screen")
 hud.show_card("The Reedy River falls","Found after leaving split screen.")
 cards._process(0.1)
 check(cards.panel.visible,"new discoveries can pop up again after leaving split screen")
 for key in ["coop_host_look","coop_pending"]:
  if has_meta(key):remove_meta(key)
 for path in main.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 main.free();await frames()
 print("COOP99 RESULT checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
