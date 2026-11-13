extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("MULTI99 ","PASS " if ok else "FAIL ",label)
func frames(count:=3):
 for n in count:await process_frame
func button(device: int,index: int) -> InputEventJoypadButton:
 var event:=InputEventJoypadButton.new();event.device=device;event.button_index=index;event.pressed=true;return event
func axis(device: int,index: int,value: float) -> InputEventJoypadMotion:
 var event:=InputEventJoypadMotion.new();event.device=device;event.axis=index;event.axis_value=value;return event
func geometry():
 var coop: Node=load("res://coop/coop.gd").new()
 var dash: Script=load("res://party/racing_dashboard.gd")
 for size in [Vector2(1280,800),Vector2(1920,1080),Vector2(800,1280)]:
  for count in range(2,13):
   var rects: Array=coop._rects(count,size);var valid:=rects.size()==count
   for i in rects.size():
    var layout: Dictionary=dash.view_layout(rects[i])
    var parts: Array=[layout.item,layout.position,layout.gauge,layout.power]
    for a in parts.size():
     valid=valid and rects[i].grow(.5).encloses(parts[a])
     for b in range(a+1,parts.size()):valid=valid and not parts[a].intersects(parts[b])
    valid=valid and Rect2(Vector2.ZERO,size).encloses(rects[i]) and rects[i].size.x>100 and rects[i].size.y>100
    for j in range(i+1,rects.size()):valid=valid and not rects[i].intersects(rects[j])
   check(valid,"%d split views fit without overlaps at %s" % [count,size])
  var shared: Dictionary=dash.shared_layout(Rect2(Vector2.ZERO,size),12)
  var good: bool=shared.cards.size()==12
  for rect: Rect2 in shared.cards:good=good and Rect2(Vector2.ZERO,size).encloses(rect)
  check(good,"12 shared-view player HUD chips stay on-screen at %s" % size)
 coop.free()
func camera():
 var feel: Script=load("res://player/feel_prefs.gd")
 check(feel.separate_camera(),"independent camera is the default for new and existing preferences")
 var rider: Node=load("res://../tools/party_bots_fixture.gd").Human.new();root.add_child(rider)
 for mode in ["walk","bike","skates","jetpack"]:
  rider.mode=mode;rider.rotation.y=0;rider._cam_fresh=true;rider.cam_yaw=0;rider._cam_home=0
  rider._follow_cam(.1);var heading: float=rider._cam_heading
  rider.rotation.y=.75;rider.speed=5
  for n in 30:rider._follow_cam(.1)
  check(absf(angle_difference(heading,rider._cam_heading))<.001,"%s movement does not turn or idle-recenter the independent camera" % mode)
  rider._mouse_look=Vector2(100,0);rider._follow_cam(.1)
  check(absf(angle_difference(heading,rider._cam_heading))>.005,"%s look input turns the separate camera" % mode)
 var before_pad: float=rider._cam_heading
 Input.action_press("look_right",1)
 for n in 8:rider._follow_cam(.1)
 Input.action_release("look_right")
 check(absf(angle_difference(before_pad,rider._cam_heading))>.05,"the controller's right-stick action turns the independent camera")
 feel.set_first_person(true);rider.mode="bike";rider.rotation.y=0;rider._cam_fresh=true;rider.cam_yaw=0
 rider._follow_cam(.1);rider.rotation.y=.5;rider._follow_cam(.1)
 check(absf(angle_difference(0,rider.rotation.y+rider.cam_yaw))<.001,"mounted first-person independent look also resists left-stick steering")
 rider._mouse_look=Vector2(100,0);var facing: float=rider.rotation.y;rider._follow_cam(.1)
 check(is_equal_approx(facing,rider.rotation.y) and absf(rider.cam_yaw)>.5,"mounted first-person look does not steer the vehicle")
 feel.set_first_person(false)
 feel.set_separate_camera(false);feel.reload()
 check(not feel.separate_camera(),"united camera choice survives preference reload")
 rider.mode="bike";rider.rotation.y=0;rider._cam_fresh=true;rider.cam_yaw=0;rider._follow_cam(.1)
 rider.rotation.y=1
 for n in 40:rider._follow_cam(.1)
 check(absf(angle_difference(1,rider._cam_heading))<.01,"united camera restores following the rider")
 feel.set_separate_camera(true);rider.free()
func run():
 for node in root.get_children():
  if node.name!="ControllerUI":
   var nodes: Array=[node];nodes.append_array(node.find_children("*","Node",true,false))
   for child in nodes:child.process_mode=Node.PROCESS_MODE_DISABLED;child.set_process(false);child.set_physics_process(false)
 root.get_node("ControllerUI").set_process(false)
 geometry();camera()
 var seats: Script=load("res://coop/seat_limits.gd")
 check(seats.MAX_PLAYERS==12 and seats.COLORS.size()==12 and load("res://net/net.gd").MAX_PLAYERS==12,"local, Party and network capacities share 12 distinct player colours")
 var settings: Script=load("res://party/session_config.gd");var profiles: Script=load("res://party/profiles.gd")
 check(profiles.save("local12","Twelfth",{},"skates","nimble") and profiles.read_saved().has("local12") and not profiles.save("local13","No",{}),"player 12 wardrobe/name persists; player 13 is rejected")
 var ids: Array=["1"]
 for n in range(2,13):ids.append("local%d" % n)
 var config: Dictionary=load("res://party/quick_start.gd").selection(ids)
 check(config.config.participants.size()==12 and config.config.participants.back().id=="local12","Quick Party retains every connected local player")
 check(settings.write_saved("soccer","unity",config.config) and settings.read_saved().crew.size()==12,"saved session retains all 12 seat preferences")
 var roster: Dictionary={}
 for id in ids:roster[id]={}
 var assignments: Dictionary=load("res://party/greenville_cup.gd").assign(roster)
 check(assignments.size()==12 and assignments.values().count(0)==6 and assignments.values().count(1)==6,"Party Games assigns all 12 players to balanced teams")
 var main: Node=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main
 main.begin_party();await frames(5)
 var party: Node=main.competitive_party();var crew: Node=main.local_coop()
 for n in range(2,13):crew.members.append({"index":n,"device":n+5,"appearance":{}})
 var cards: RefCounted=party.panel.get_meta("participant_cards");cards.refresh();await frames(5)
 check(cards.cards.size()==12 and cards.cards.all(func(card):return card.type=="human"),"actual Party lobby represents 12 paired humans without CPUs replacing them")
 var controls: Node=cards.seat_controls;var hands: Control=controls.hands
 hands._process(.016)
 check(hands.hands.size()==12 and hands.visible,"Party lobby shows an independent hand for each of 12 controllers")
 var device1: int=crew.host_device();var device2:=int(crew.members[0].device)
 var old1: Vector2=hands.hands[device1].position;var old2: Vector2=hands.hands[device2].position
 controls.handle_input(axis(device1,JOY_AXIS_LEFT_X,1));hands._process(.05)
 check(hands.hands[device1].position.x>old1.x and hands.hands[device2].position==old2,"moving one controller hand leaves every other hand independent")
 controls.handle_input(axis(device1,JOY_AXIS_LEFT_X,0))
 hands.point_to(device2,cards.buttons[0]);controls.handle_input(button(device2,JOY_BUTTON_A))
 check(not controls.drafts.has(0) and not controls.drafts.has(1),"a guest hand cannot activate the host's rider")
 hands.point_to(device2,cards.buttons[1]);controls.handle_input(button(device2,JOY_BUTTON_A))
 check(controls.drafts.has(1) and not controls.drafts.has(0),"guest A on their own rider opens only their private editor")
 controls.handle_input(button(device2,JOY_BUTTON_A))
 check(controls.ready_seats.get("local2",false) and not controls.pending(),"guest confirms their own look without launching or changing anyone else")
 var add: Button=party.panel.find_child("AddCPU",true,false)
 check(not hands.allowed(device2,add),"guest hands cannot change host-only shared lobby controls")
 Input.joy_connection_changed.emit(device2,false)
 check(not hands.hands.has(device2),"disconnect removes that controller's hand")
 for path in main.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 main.party_session=false;main._party_lobby_frame();main.free();await frames()
 print("MULTI99 RESULT checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
