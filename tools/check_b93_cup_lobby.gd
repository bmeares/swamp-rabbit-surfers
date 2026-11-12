extends SceneTree
# b93 Greenville Cup lobby: real widgets and real pad/keyboard events drive the
# course strip, ready feedback, points table and responsive no-scroll layout.
var failures:=0
var checks:=0
var main: Node
var party: Node
var panel: Control
var cards: RefCounted
var lobby: Control
func _initialize():call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok)
 print("B93_CUP_LOBBY ","PASS " if ok else "FAIL ",label,"" if ok else " "+str(detail))
func frames(count:=3):
 for n in count:await process_frame
func tap(button: int,device: int):
 for pressed in [true,false]:
  var event:=InputEventJoypadButton.new();event.device=device;event.button_index=button;event.pressed=pressed
  Input.parse_input_event(event);await process_frame
func key(code: Key,shift:=false):
 for pressed in [true,false]:
  var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.shift_pressed=shift;event.pressed=pressed
  Input.parse_input_event(event);await process_frame
func open_lobby():
 if is_instance_valid(party.panel):party._close_menu()
 await frames()
 party.open_menu();await frames(4)
 panel=party.panel;cards=panel.get_meta("participant_cards");lobby=panel.find_child("RacingLobby",true,false)
func seats(count: int):
 var members: Array=[]
 for index in range(2,count+1):members.append({"index":index,"device":5+index*2,"appearance":{}})
 main.local_coop().members=members;cards.refresh();await frames(6)
func layout_issues() -> Array:
 var issues: Array=[]
 var view:=root.get_visible_rect()
 var scroll: ScrollContainer=panel.find_child("LobbyScroll",true,false)
 if scroll.get_v_scroll_bar().visible:issues.append("lobby scrolls")
 var start: Control=panel.find_child("StartParty",true,false)
 if not view.encloses(start.get_global_rect()):issues.append("Start off-screen")
 for control: Control in panel.find_children("*","Control",true,false):
  if not control.is_visible_in_tree() or control.get_global_rect().size==Vector2.ZERO:continue
  if not view.grow(1).encloses(control.get_global_rect()):issues.append("off-screen "+str(panel.get_path_to(control)));continue
  if control is Label and control.text!="":
   var pixels: int=control.get_theme_font_size("font_size")
   if pixels<13:issues.append("small text %dpx %s"%[pixels,control.text])
 for parent_path in ["RacingLobby","RacingLobby/CupHero","RacingLobby/CourseStrip","Participants","RaceControls","Footer"]:
  var parent: Node=panel.find_child(parent_path.get_file(),true,false)
  if parent==null:issues.append("missing "+parent_path);continue
  var shown: Array=parent.get_children().filter(func(child):return child is Control and child.visible)
  for i in shown.size():
   for j in range(i+1,shown.size()):
    if shown[i].get_global_rect().grow(-1).intersects(shown[j].get_global_rect().grow(-1)):issues.append("overlap %s: %s/%s"%[parent_path,shown[i].name,shown[j].name])
 return issues
# Spare height in the lobby scroll once everything is laid out (negative = it scrolls).
func headroom() -> float:
 var scroll: ScrollContainer=panel.find_child("LobbyScroll",true,false)
 return scroll.size.y-scroll.get_child(0).get_combined_minimum_size().y
# Measure only after layout has settled: the roster line ("N players racing ...") is rewritten by the
# lobby's 0.25 s seat timer (wall clock, so how many frames it takes depends on machine load), and its
# refit plus the card refresh land over the next frames. Run that tick now, let a real timer period pass,
# then wait for scroll size, content height and card height to hold still for 8 frames.
func settle():
 lobby.tick();await create_timer(.3).timeout
 var last: Array=[];var still:=0
 for step in 240:
  await process_frame
  var scroll: ScrollContainer=panel.find_child("LobbyScroll",true,false)
  var now: Array=[scroll.size,scroll.get_child(0).get_combined_minimum_size(),cards.card_height,lobby.who.text]
  still=still+1 if now==last else 0;last=now
  if still>=8:return
 check(false,"lobby layout settles within 240 frames",last)
func layout_cases():
 for size in [Vector2i(1280,800),Vector2i(1920,1080)]:
  root.size=size;await frames(4)
  for count in range(1,7):
   await seats(count);await frames(6)
   await settle()
   var issues:=layout_issues()
   var room:=headroom()
   check(issues.is_empty(),"%d seats at %s: no scroll, overlap, off-screen control or text under 13px"%[count,str(size)],issues)
   check(room>=16.0,"%d seats at %s: at least 16 px of headroom below the crew (%.1f px)"%[count,str(size),room],room)
 root.size=Vector2i(1280,800);await seats(3);await frames(6)
func course_cases():
 var strip: Control=lobby.get_node("CourseStrip")
 check(strip.get_child_count()==3 and lobby.course_cards.all(func(card):return lobby.outline(str(card.get_meta("course"))).size()>=40),"three course cards each draw a real centre-line outline")
 var routes:=preload("res://party/racing_routes.gd");var units:=preload("res://ui/units.gd")
 var facts_ok:=true;var facts: Array=[]
 for card in lobby.course_cards:
  var course:=str(card.get_meta("course"));var text: String=card.get_node("Row/Copy/Facts").text;facts.append(text)
  facts_ok=facts_ok and text.begins_with(units.distance(lobby.lap_length(course))) and ("%d laps"%routes.laps(course)) in text and not " km" in text
 check(facts_ok,"each circuit shows its lap length in US units and its own lap count from racing_routes",facts)
 var lines: Array=lobby.course_cards.map(func(card):return card.get_node("Row/Copy").get_child(2).text if card.get_node("Row/Copy").get_child_count()>2 else "")
 var roofs_ok:=true
 for card in lobby.course_cards:
  var course:=str(card.get_meta("course"));var roofs: Array=lobby.roof_names(course)
  roofs_ok=roofs_ok and (roofs.is_empty() or lobby.course_line(course).contains(str(roofs[0]) if roofs.size()==1 else "%d rooftop runs"%roofs.size()))
  for roof in roofs:roofs_ok=roofs_ok and card.tooltip_text.contains(roof)
 check(roofs_ok and lobby.roof_names("downtown").size()>=1,"course lines and tooltips name the rooftop runs published in racing_routes.DESIGN",lines)
 check(lobby.course_cards[0].button_pressed and lobby.course_cards[0].get_node("Row/Copy/Kicker").text.contains("Up first"),"Cup highlights race one as up first")
 check(lobby.course_cards.all(func(card):return card.focus_mode==Control.FOCUS_NONE),"Cup course order is information, not a focus trap")
 var table: Control=lobby.points
 check(table.values==[12,9,7,5,3,1] and table.is_visible_in_tree(),"series points table shows 12/9/7/5/3/1",table.values)
 var formats: Control=panel.find_child("FormatCards",true,false)
 formats.cards[2].pressed.emit();await frames()
 var picker: OptionButton=panel.find_child("GameChoice",true,false)
 for i in picker.item_count:
  if picker.get_item_text(i)=="Greenville Cup":picker.select(i);picker.item_selected.emit(i)
 await frames(4)
 check(lobby.practice_mode and not table.is_visible_in_tree(),"practice race hides series points")
 var course: OptionButton=panel.find_child("RaceCourse",true,false)
 var falls: Button=lobby.course_cards[2];falls.pressed.emit();await frames()
 check(["unity","falls","downtown"][course.selected]=="falls" and falls.button_pressed and not lobby.course_cards[0].button_pressed,"pressing a course card selects that Practice course")
 # Keyboard: Tab traversal reaches the course strip and Start; Enter picks a course.
 var start: Button=panel.find_child("StartParty",true,false);start.grab_focus();await frames()
 var seen: Dictionary={}
 for step in 60:
  await key(KEY_TAB)
  var focus: Control=root.gui_get_focus_owner()
  if focus:seen[focus.name]=true
 check(seen.has("Course_unity") and seen.has("Course_downtown") and seen.has("StartParty"),"Tab focus reaches every course card and Start",seen.keys())
 lobby.course_cards[0].grab_focus();await frames();await key(KEY_ENTER)
 check(["unity","falls","downtown"][course.selected]=="unity","keyboard Enter on a course card selects it")
 formats.cards[1].pressed.emit();await frames(4)
func ready_cases():
 var seat_ui: Node=cards.seat_controls
 check(lobby.pips.caption=="0 of 3 ready","Start shows nobody ready before anyone confirms",lobby.pips.caption)
 await tap(JOY_BUTTON_Y,9);await frames()
 check(cards.buttons[1].get_node("Badge").text.begins_with("Choosing"),"an open private editor shows Choosing on its own card")
 await tap(JOY_BUTTON_A,9);await tap(JOY_BUTTON_Y,11);await tap(JOY_BUTTON_A,11);await create_timer(.45).timeout;await frames(2)
 check(seat_ui.ready_seats.get("local2",false) and seat_ui.ready_seats.get("local3",false),"pad A in private editors marks those seats ready")
 check(lobby.pips.caption=="2 of 3 ready" and lobby.pips.seats.filter(func(seat):return seat.ready).size()==2,"ready count matches the seats readied by pad A",lobby.pips.caption)
 check(cards.buttons[1].get_node("Badge").text=="Ready" and cards.buttons[0].get_node("Badge").text!="Ready","ready badge belongs only to the confirming seats")
 check(not seat_ui.pending() and main.me()==null,"readying never launches the race")
 # An online friend's card (numeric peer id) is listed but its ready state is
 # not replicated, so the count covers this screen's seats only.
 var saved: Dictionary=cards.cards[3].duplicate(true)
 cards.cards[3]={"type":"human","id":"42","name":"Remote","vehicle":"bike","appearance":saved.get("appearance",{})}
 lobby.tick()
 check(lobby.pips.caption=="2 of 3 here ready" and lobby.pips.seats.size()==3,"online players are not counted as never-ready local seats",lobby.pips.caption)
 cards.cards[3]=saved;lobby.tick()
func glyph_cases():
 var prompts: Script=load("res://ui/input_prompts.gd") # load, not preload: a preload compiles menus.gd before the ControllerUI autoload exists
 prompts.last_device="kb";lobby._refresh_glyphs()
 var caps: Array=lobby.glyphs.find_children("Key","Label",true,false).filter(func(label):return not label.get_parent().is_queued_for_deletion()).map(func(label):return label.text)
 var actions: Array=lobby.CONTROL_HINTS.map(func(hint):return hint[1])
 check(caps.size()==lobby.CONTROL_HINTS.size() and caps[0]==lobby.binding("move_forward",false) and caps[actions.find("use item")]==prompts.key("gear") and caps[actions.find("hold to sprint")]==prompts.key("sprint"),"keyboard hints follow the data table and read live bindings",caps)
 prompts.last_device="pad";lobby._refresh_glyphs();await frames()
 caps=lobby.glyphs.find_children("Key","Label",true,false).filter(func(label):return not label.get_parent().is_queued_for_deletion()).map(func(label):return label.text)
 check(caps.has("RT") and caps.count("RT")==1 and caps.has(prompts.key("jump")) and caps.has(prompts.key("gear")),"pad hints merge throttle and held sprint on the one right trigger, plus the real jump/item buttons",caps)
 prompts.last_device=""
func guest_case():
 var peer:=ENetMultiplayerPeer.new();peer.create_client("127.0.0.1",9)
 party.multiplayer.multiplayer_peer=peer
 await open_lobby()
 var start: Button=panel.find_child("StartParty",true,false)
 check(not party._authority() and start.disabled and lobby.course_cards.all(func(card):return card.disabled),"guest view cannot press Start or the course strip")
 await tap(JOY_BUTTON_START,3);await frames()
 check(main.me()==null and party.state.is_empty() and is_instance_valid(party.panel),"guest Start button on the host pad launches nothing")
 party.multiplayer.multiplayer_peer=null;peer.close()
func run():
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.content_scale_factor=1.0;root.size=Vector2i(1280,800)
 main=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main
 main.SAVE="user://story-guard.json";main.save={"bucks":423,"free_play":false}
 FileAccess.open(main.SAVE,FileAccess.WRITE).store_string("story untouched")
 main.local_coop().members=[]
 main.begin_party();await frames()
 party=main.competitive_party();party.set_physics_process(false)
 panel=party.panel;cards=panel.get_meta("participant_cards");lobby=panel.find_child("RacingLobby",true,false)
 panel.find_child("FormatCards",true,false).cards[1].pressed.emit();await frames(4)
 check(lobby!=null and lobby.visible and panel.find_child("CupTitle",true,false).text=="Greenville Cup","Cup format shows its own explainer header")
 await seats(3)
 await course_cases()
 await ready_cases()
 await glyph_cases()
 await layout_cases()
 panel.find_child("FormatCards",true,false).cards[0].pressed.emit();await frames(4)
 check(not lobby.visible and panel.find_child("CPUControls",true,false).get_parent().name=="PlayerSetup","Party Games restores its own crew toolbar and hides the Cup header")
 await guest_case()
 check(FileAccess.get_file_as_string(main.SAVE)=="story untouched","lobby never touches the Story slot")
 party._close_menu();paused=false
 main.party_session=false
 main._party_lobby_frame()
 for path in main.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 main.queue_free();await frames()
 print("B93_CUP_LOBBY RESULT ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
