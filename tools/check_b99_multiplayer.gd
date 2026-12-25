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
 for size in [Vector2(1280,800),Vector2(1920,1080),Vector2(800,1280)]:
  for count in range(2,13):
   var rects: Array=coop._rects(count,size);var valid:=rects.size()==count
   for i in rects.size():
    valid=valid and Rect2(Vector2.ZERO,size).encloses(rects[i]) and rects[i].size.x>100 and rects[i].size.y>100
    for j in range(i+1,rects.size()):valid=valid and not rects[i].intersects(rects[j])
   check(valid,"%d split views fit without overlaps at %s" % [count,size])
 coop.free()
func camera():
 var feel: Script=load("res://player/feel_prefs.gd")
 check(not feel.separate_camera(),"the camera comes round behind her by default")      # since 2.66.1
 feel.set_separate_camera(true);feel.reload()
 var rider: Node=load("res://../tools/rider_fixture.gd").Human.new();root.add_child(rider)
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
 check(seats.MAX_PLAYERS==12 and seats.COLORS.size()==12 and load("res://net/net.gd").MAX_PLAYERS==12,"local and network capacities share 12 distinct player colours")
 print("MULTI99 RESULT checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
