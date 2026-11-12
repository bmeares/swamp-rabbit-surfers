extends SceneTree
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1
 print("B91_LOBBY ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func frames(count:=3):
 for n in count:await process_frame
func tap(button: int,device: int):
 for pressed in [true,false]:
  var event:=InputEventJoypadButton.new();event.device=device;event.button_index=button;event.pressed=pressed
  Input.parse_input_event(event);await process_frame
func motion(device: int,value: float):
 var event:=InputEventJoypadMotion.new();event.device=device;event.axis=JOY_AXIS_LEFT_X;event.axis_value=value
 Input.parse_input_event(event);await process_frame
func run():
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 root.content_scale_factor=1.0
 var main: Node=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main
 main.SAVE="user://story-guard.json";main.save={"bucks":423,"free_play":false}
 FileAccess.open(main.SAVE,FileAccess.WRITE).store_string("story untouched")
 var coop: Node=main.local_coop()
 coop.members=[]
 main.begin_party();await frames()
 var party: Node=main.competitive_party();party.set_physics_process(false)
 var panel: Control=party.panel
 var cards: RefCounted=panel.get_meta("participant_cards")
 check(cards.cards[1].type=="bot","fresh solo lobby has a CPU opponent")
 coop.members=[{"index":2,"device":7,"appearance":{}},{"index":3,"device":9,"appearance":{}}]
 cards.refresh();await frames()
 check(cards.cards.slice(0,3).map(func(card):return card.id)==["1","local2","local3"],"joining controllers replace the earliest CPU and keep player order")
 var seats: Node=cards.seat_controls
 var formats: Control=panel.find_child("FormatCards",true,false)
 check(formats!=null and formats.cards.size()==3,"three large format choices")
 formats.cards[1].pressed.emit();await frames()
 check(panel.get_meta("racing_format",false),"visual racing choice configures the real lobby")
 check(seats.seat_for_device(3)==0 and seats.seat_for_device(7)==1 and seats.seat_for_device(9)==2,"controller ownership maps to actual local seats")
 check(seats.seat_for_device(11)==-1,"unpaired controller cannot edit a rider")
 var before: Array=cards.config().duplicate(true)
 await tap(JOY_BUTTON_Y,7);await tap(JOY_BUTTON_Y,9)
 check(seats.drafts.size()==2,"two controllers enter independent editors simultaneously")
 await tap(JOY_BUTTON_DPAD_RIGHT,7)
 check(cards.cards[1].appearance!=before[1].appearance and cards.cards[2].appearance==before[2].appearance,"player two changes only their costume")
 await tap(JOY_BUTTON_DPAD_DOWN,9);await tap(JOY_BUTTON_DPAD_DOWN,9);await tap(JOY_BUTTON_DPAD_RIGHT,9)
 check(cards.cards[2].vehicle!=before[2].vehicle and cards.cards[1].vehicle==before[1].vehicle,"player three changes only their vehicle")
 check(cards.cards[0].appearance==before[0].appearance and cards.cards[0].vehicle==before[0].vehicle and cards.cards[0].name==before[0].name,"host selection is untouched by parallel input")
 var snapshot: Array=cards.config().duplicate(true)
 await tap(JOY_BUTTON_Y,11);await tap(JOY_BUTTON_DPAD_RIGHT,11)
 check(cards.config()==snapshot,"foreign pad does not mutate player cards")
 await tap(JOY_BUTTON_B,7)
 check(is_instance_valid(party.panel) and not seats.drafts.has(1) and seats.drafts.has(2),"cancel closes only the owner's editor")
 check(cards.cards[1].appearance==before[1].appearance,"cancel restores the owner's original costume")
 await tap(JOY_BUTTON_A,9);await frames()
 check(not seats.pending() and main.me()==null,"ready saves only the rider without launching the match")
 check(cards.cards[2].vehicle==snapshot[2].vehicle,"ready keeps the selected vehicle")
 var racing_lobby: Control=panel.find_child("RacingLobby",true,false);racing_lobby.tick()
 check(cards.buttons[2].get_node("Badge").text=="Ready" and racing_lobby.pips.caption=="1 of 3 ready","pad A ready shows on the owner's card and in Start's ready count")
 check(FileAccess.get_file_as_string(main.SAVE)=="story untouched","lobby never touches Story slot")
 var saved: Dictionary=load("res://party/profiles.gd").read_saved()
 check(saved.has("local3") and not saved.has("local2"),"only accepted owner profile persists")
 # Exercise the real global ControllerUI before any shared focus can act.
 var start_button: Button=panel.find_child("StartParty",true,false)
 start_button.grab_focus();await frames()
 await tap(JOY_BUTTON_A,7)
 check(seats.drafts.has(1) and main.me()==null,"idle guest A edits own card while host Start is focused")
 var host_focus:=root.gui_get_focus_owner()
 await tap(JOY_BUTTON_DPAD_DOWN,7)
 check(root.gui_get_focus_owner()==host_focus,"private directional navigation never moves shared GUI focus")
 await tap(JOY_BUTTON_B,7)
 check(is_instance_valid(party.panel) and not seats.pending(),"idle guest cancel never leaves the lobby")
 await tap(JOY_BUTTON_Y,7);await motion(7,1.0);await tap(JOY_BUTTON_A,7)
 await motion(7,0.0);await tap(JOY_BUTTON_Y,7)
 var before_reopen: Dictionary=cards.cards[1].appearance.duplicate(true)
 await motion(7,1.0)
 check(cards.cards[1].appearance!=before_reopen,"neutral stick release between edits re-arms the next private selection")
 await motion(7,0.0);await tap(JOY_BUTTON_B,7)
 coop.members=[{"index":2,"device":7,"appearance":{}},{"index":3,"device":9,"appearance":{}},{"index":4,"device":12,"appearance":{}},{"index":5,"device":14,"appearance":{}},{"index":6,"device":16,"appearance":{}}]
 cards.refresh();await frames()
 var six_before: Array=cards.config().duplicate(true)
 for device in [3,7,9,12,14,16]:await tap(JOY_BUTTON_Y,device)
 check(seats.drafts.size()==6,"all six paired controllers customize simultaneously")
 await tap(JOY_BUTTON_X,7)
 await tap(JOY_BUTTON_DPAD_DOWN,7)
 var edited_name:=str(cards.cards[1].name)
 await tap(JOY_BUTTON_RIGHT_SHOULDER,7)
 check(str(cards.cards[1].name).length()==edited_name.length()+1,"private name editor supports adding letters")
 await tap(JOY_BUTTON_LEFT_SHOULDER,7)
 check(str(cards.cards[1].name)==edited_name,"private name editor supports deleting letters")
 await tap(JOY_BUTTON_DPAD_RIGHT,9)
 check(cards.cards[2].appearance!=six_before[2].appearance and str(cards.cards[0].name)==str(six_before[0].name),"another player changes costume while neighbor edits name")
 check(seats.drafts.size()==6 and seats.name_carets.has(1),"name selection never replaces the lobby with a shared modal")
 await tap(JOY_BUTTON_A,7)
 check(seats.drafts.has(1) and not seats.name_carets.has(1),"name Done returns to own character choices")
 for device in [3,7,9,12,14,16]:await tap(JOY_BUTTON_B,device)
 check(cards.config()==six_before and not seats.pending(),"six independent cancels restore all original choices")
 for size in [Vector2i(1280,800),Vector2i(1920,1080),Vector2i(640,360),Vector2i(390,844)]:
  root.size=size;await frames(6)
  check(root.get_visible_rect().grow(2).encloses(panel.get_global_rect()),"lobby frame fits "+str(size))
  var start: Control=panel.find_child("StartParty",true,false)
  check(panel.get_global_rect().grow(2).encloses(start.get_global_rect()),"primary action remains inside "+str(size))
 root.size=Vector2i(1280,800);await frames()
 cards.edit(0);await frames(6)
 var editor: Control=cards.editor
 var vehicle: Control=editor.find_child("Ride",true,false)
 check(vehicle!=null and not vehicle is OptionButton,"vehicle picker presents model carousel rather than dropdown")
 var selected_vehicle: String=vehicle.vehicle()
 vehicle.cycle(1)
 check(vehicle.vehicle()!=selected_vehicle and vehicle.find_child("VehicleStats",true,false)!=null,"visible arrows change vehicle and its comparable stats")
 var selectors:=editor.find_children("*","OptionButton",true,false)
 check(selectors.all(func(control):return not control.is_visible_in_tree()),"all rider choices use visible left and right controls")
 var portrait: Control=editor.find_child("PlayerPreview",true,false)
 check(portrait.custom_minimum_size.y>=300 and not editor.find_child("RiderColumns",true,false).vertical,"full editor presents a large rider beside the choices")
 for size in [Vector2i(1280,800),Vector2i(390,844),Vector2i(640,360)]:
  root.size=size;await frames(8)
  var ready: Control=editor.find_child("ApplyParticipant",true,false)
  check(root.get_visible_rect().grow(2).encloses(panel.get_global_rect()) and panel.get_global_rect().grow(2).encloses(ready.get_global_rect()),"name editor and Ready fit "+str(size))
  check(editor.find_child("RiderColumns",true,false).vertical==(size.x<700),"rider editor adapts columns "+str(size))
 cards.close_editor();root.size=Vector2i(1280,800);await frames(6)
 formats.cards[0].pressed.emit();await frames()
 await tap(JOY_BUTTON_Y,7)
 for field in seats.field_count():await tap(JOY_BUTTON_DPAD_DOWN,7)
 check(seats.fields[1]==0 and not seats.field_keys().has("vehicle"),"foot events omit the vehicle field")
 await tap(JOY_BUTTON_B,7)
 party._close_menu();paused=false
 # Let the background title/Party loaders finish before engine teardown.
 # Destroying ResourceLoader while a fixture still compiles World shaders
 # reports unrelated preload errors after every UI assertion has passed.
 main.party_session=false
 main._party_lobby_frame()
 for path in main.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 main.queue_free();await frames()
 print("B91_LOBBY RESULT ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
