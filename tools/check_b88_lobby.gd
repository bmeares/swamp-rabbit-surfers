extends SceneTree
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1
 print("B88_LOBBY ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func frames(count:=3):
 for n in count:await process_frame
func tap(button: int,device: int):
 for pressed in [true,false]:
  var event:=InputEventJoypadButton.new();event.device=device;event.button_index=button;event.pressed=pressed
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
 check(panel.find_child("CourseStrip",true,false).get_child_count()==3 and panel.find_child("PointsTable",true,false).is_visible_in_tree(),"Cup lobby shows its three circuits and the points per place")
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
 check(FileAccess.get_file_as_string(main.SAVE)=="story untouched","lobby never touches Story slot")
 var saved: Dictionary=load("res://party/profiles.gd").read_saved()
 check(saved.has("local3") and not saved.has("local2"),"only accepted owner profile persists")
 for size in [Vector2i(1280,800),Vector2i(1920,1080),Vector2i(640,360),Vector2i(390,844)]:
  root.size=size;await frames(6)
  check(root.get_visible_rect().grow(2).encloses(panel.get_global_rect()),"lobby frame fits "+str(size))
  var start: Control=panel.find_child("StartParty",true,false)
  check(panel.get_global_rect().grow(2).encloses(start.get_global_rect()),"primary action remains inside "+str(size))
 root.size=Vector2i(1280,800);await frames()
 cards.edit(0);await frames(6)
 var editor: Control=cards.editor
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
 print("B88_LOBBY RESULT ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
