extends Control
# Each controller owns a pointer. Never inject a shared mouse event or GUI focus.
const SEATS=preload("res://coop/seat_limits.gd")
const DEADZONE:=.22
const SPEED:=640.0
var seats: Node
var hands: Dictionary={}
var active:=true
var layout_frames:=0

func setup(owner_seats: Node):
 seats=owner_seats
 name="LobbyHands"
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_as_top_level(true)
 z_index=100
 process_mode=Node.PROCESS_MODE_ALWAYS
 if not Input.joy_connection_changed.is_connected(connection_changed): Input.joy_connection_changed.connect(connection_changed)

func _exit_tree():
 if Input.joy_connection_changed.is_connected(connection_changed): Input.joy_connection_changed.disconnect(connection_changed)

func connection_changed(device: int,connected: bool):
 if not is_instance_valid(seats) or not is_instance_valid(seats.cards.panel):return
 if not connected:hands.erase(device)
 else:ensure_hand(device)
 queue_redraw()

func ensure_hand(device: int):
 if hands.has(device) or hands.size()>=SEATS.MAX_PLAYERS:return
 var index: int=seats.seat_for_device(device)
 var start:=get_viewport_rect().size*.5
 if index>=0 and index<seats.cards.buttons.size():start=seats.cards.buttons[index].get_global_rect().get_center()
 else:start+=Vector2((device%4)*24,(device%3)*24)
 var bounds:=pointer_bounds()
 if index>=0 and not bounds.has_point(start):start=bounds.position+Vector2(bounds.size.x*(float(index%6)+.5)/6.0,bounds.size.y-80-float(index/6)*44)
 hands[device]={"position":start,"axes":Vector2.ZERO,"scroll":0.0,"hover":null,"placed":false,"seat":index}

func _notification(what: int):
 if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
  active=false
  for hand in hands.values():hand.axes=Vector2.ZERO;hand.scroll=0.0
 elif what==NOTIFICATION_APPLICATION_FOCUS_IN:active=true

func _process(delta: float):
 if not is_instance_valid(seats) or not is_instance_valid(seats.cards.panel):return
 var panel: Control=seats.cards.panel
 var ui:=get_node_or_null("/root/ControllerUI")
 visible=panel.is_visible_in_tree() and not is_instance_valid(seats.cards.editor) and not get_tree().get_first_node_in_group("controller_keyboard") and (ui==null or ui.screen()==panel)
 if not visible:
  for hand in hands.values():hand.axes=Vector2.ZERO;hand.scroll=0.0
  return
 layout_frames+=1
 if layout_frames<3 or pointer_bounds().size.y<100:return
 for device in Input.get_connected_joypads():ensure_hand(device)
 var coop: Node=seats.cards.session.main.coop
 if coop.host_device()>=0:ensure_hand(coop.host_device())
 for member in coop.members:
  if not member.get("disconnected",false):ensure_hand(int(member.device))
 for device in hands:
  var hand: Dictionary=hands[device]
  var index: int=seats.seat_for_device(device)
  if index!=int(hand.seat):hand.seat=index;hand.placed=false
  if not hand.placed:
   var bounds:=pointer_bounds().intersection(get_viewport_rect())
   var at:=bounds.get_center()
   if index>=0:
    var target: Control=seats.cards.buttons[index]
    if target.size.x<10 or target.size.y<10:continue
    at=target.get_global_rect().get_center()
    if seats.cards.panel.has_meta("coop_lobby"):at.x+=18*(1 if index%2 else -1)
    if not bounds.grow(-8).has_point(at):at=bounds.position+Vector2(bounds.size.x*(float(index%6)+.5)/6,bounds.size.y-80-float(index/6)*70)
   hand.position=at;hand.placed=true
  if index>=0 and seats.drafts.has(index):
   var card: Control=seats.cards.buttons[index]
   hand.position=card.get_global_rect().position+Vector2(24,card.size.y-28)
  elif active:
   var axes: Vector2=hand.axes
   if axes.length()>DEADZONE:hand.position+=axes.normalized()*pow(clampf((axes.length()-DEADZONE)/(1.0-DEADZONE),0,1),1.3)*SPEED*minf(delta,.05)
  var bounds:=pointer_bounds().intersection(get_viewport_rect()).grow(-8)
  # Clamp the fingertip. Reserving the cuff here made footer controls unreachable.
  hand.position=hand.position.clamp(bounds.position,bounds.end.max(bounds.position))
  hand.hover=target_at(hand.position)
 var scroll: ScrollContainer=scroll_panel()
 if scroll and active:
  var scroll_axis:=0.0
  for hand in hands.values():scroll_axis+=float(hand.scroll)
  if absf(scroll_axis)>.3:scroll.scroll_vertical+=roundi(clampf(scroll_axis,-1,1)*900*minf(delta,.05))
 queue_redraw()

func controls(node: Node,out: Array[Control]):
 if node==self or node.is_queued_for_deletion():return
 if node is CanvasItem and not node.is_visible_in_tree():return
 if node is BaseButton and not node.disabled and node.mouse_filter!=Control.MOUSE_FILTER_IGNORE:out.append(node)
 for child in node.get_children():controls(child,out)

func target_at(at: Vector2) -> Control:
 var targets: Array[Control]=[]
 controls(seats.cards.panel,targets)
 targets.reverse()
 for control in targets:
  if not control.get_global_rect().has_point(at):continue
  var parent: Node=control.get_parent();var clipped:=false
  while parent and parent!=seats.cards.panel:
   if parent is Control and parent.clip_contents and not parent.get_global_rect().has_point(at):clipped=true;break
   parent=parent.get_parent()
  if not clipped:return control
 return null

func allowed(device: int,target: Control) -> bool:
 if not is_instance_valid(target):return false
 var own: int=seats.seat_for_device(device)
 if own<0:return false
 var at: int=seats.cards.buttons.find(target)
 if at>=0 and seats.cards.cards[at].get("type","")=="human":return at==own
 return device==seats.cards.session.main.coop.host_device()

func point_to(device: int,target: Control):
 ensure_hand(device)
 if not hands.has(device):return
 var parent: Node=target.get_parent()
 while parent and parent!=seats.cards.panel:
  if parent is ScrollContainer:parent.ensure_control_visible(target)
  parent=parent.get_parent()
 hands[device].position=target.get_global_rect().get_center()
 hands[device].hover=target
 hands[device].placed=true
 hands[device].seat=seats.seat_for_device(device)
 queue_redraw()

func step(device: int,direction: Vector2):
 ensure_hand(device)
 if not hands.has(device):return
 var choices: Array[Control]=[];controls(seats.cards.panel,choices)
 var origin: Vector2=hands[device].position
 var best: Control=null;var cost:=INF
 for target in choices:
  if not allowed(device,target):continue
  var offset:=target.get_global_rect().get_center()-origin
  var forward:=offset.dot(direction)
  if forward<4:continue
  var side:=absf(offset.cross(direction))
  var score:=forward+side*3
  if score<cost:cost=score;best=target
 if best:point_to(device,best)

func activate(device: int) -> bool:
 if not hands.has(device):return false
 var target: Control=target_at(hands[device].position)
 if not allowed(device,target):return false
 var index: int=seats.cards.buttons.find(target)
 if index>=0 and seats.cards.cards[index].get("type","")=="human":
  seats.begin_edit(index);return true
 if target is OptionButton:
  target.select(posmod(target.selected+1,target.item_count));target.item_selected.emit(target.selected)
 elif target is BaseButton:
  if target.toggle_mode:target.button_pressed=not target.button_pressed
  target.pressed.emit()
 return true

func handle_input(event: InputEvent) -> bool:
 if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):return false
 ensure_hand(event.device)
 if not hands.has(event.device):return true
 if event is InputEventJoypadMotion:
  if event.axis==JOY_AXIS_LEFT_X:hands[event.device].axes.x=event.axis_value
  elif event.axis==JOY_AXIS_LEFT_Y:hands[event.device].axes.y=event.axis_value
  elif event.axis==JOY_AXIS_RIGHT_Y:hands[event.device].scroll=event.axis_value
  return true
 if not event.pressed:return true
 match event.button_index:
  JOY_BUTTON_DPAD_LEFT:step(event.device,Vector2.LEFT)
  JOY_BUTTON_DPAD_RIGHT:step(event.device,Vector2.RIGHT)
  JOY_BUTTON_DPAD_UP:step(event.device,Vector2.UP)
  JOY_BUTTON_DPAD_DOWN:step(event.device,Vector2.DOWN)
  JOY_BUTTON_A:activate(event.device)
  JOY_BUTTON_B:
   if event.device==seats.cards.session.main.coop.host_device():
    var back: Callable=seats.cards.panel.get_meta("on_back",Callable())
    if back.is_valid():back.call()
 return true

func scroll_panel() -> ScrollContainer:
 var scroll: ScrollContainer=seats.cards.panel.find_child("LobbyScroll",true,false)
 if scroll==null:
  var scrolls: Array=seats.cards.panel.find_children("*","ScrollContainer",true,false)
  if not scrolls.is_empty():scroll=scrolls[0]
 return scroll

func pointer_bounds() -> Rect2:
 var panel: Control=seats.cards.panel
 var card: Control=panel.get_node_or_null("Center/Panel")
 return card.get_global_rect() if card else panel.get_global_rect()

func _draw():
 if not is_instance_valid(seats):return
 for device in hands:
  var hand: Dictionary=hands[device]
  var index: int=seats.seat_for_device(device)
  var color: Color=SEATS.COLORS[index] if index>=0 else Color("adb6b3")
  var target: Control=hand.hover
  if is_instance_valid(target) and allowed(device,target):
   draw_style_box(outline(color),target.get_global_rect().grow(3))
  var at: Vector2=hand.position
  var points:=PackedVector2Array([Vector2(0,0),Vector2(5,-3),Vector2(10,0),Vector2(11,16),Vector2(15,12),Vector2(20,13),Vector2(23,21),Vector2(26,18),Vector2(31,20),Vector2(34,29),Vector2(33,43),Vector2(27,50),Vector2(10,50),Vector2(2,41),Vector2(-7,27),Vector2(-6,23),Vector2(-2,22),Vector2(4,29)])
  var scale_factor:=clampf(seats.cards.dp,.7,1.4)
  var direction:=Vector2(-1 if at.x+36*scale_factor>get_viewport_rect().end.x else 1,-1 if at.y+64*scale_factor>get_viewport_rect().end.y else 1)
  for n in points.size():points[n]=at+points[n]*scale_factor*direction
  draw_colored_polygon(points,Color("fff8e8"))
  var edge:=points.duplicate();edge.append(points[0]);draw_polyline(edge,Color("152e2a"),2.5,true)
  var cuff:=Rect2(at+Vector2(8 if direction.x>0 else -31,43 if direction.y>0 else -61)*scale_factor,Vector2(23,18)*scale_factor)
  draw_style_box(cuff_style(color),cuff)
  var label:="P%d" % (index+1) if index>=0 else "Join"
  draw_string(get_theme_default_font(),cuff.position+Vector2(2,13)*scale_factor,label,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(12*scale_factor),Color("132b2c"))

func outline(color: Color) -> StyleBoxFlat:
 var style:=StyleBoxFlat.new();style.bg_color=Color(color,.08);style.border_color=color;style.set_border_width_all(3);style.set_corner_radius_all(8);return style
func cuff_style(color: Color) -> StyleBoxFlat:
 var style:=StyleBoxFlat.new();style.bg_color=color;style.border_color=Color("152e2a");style.set_border_width_all(2);style.set_corner_radius_all(4);return style
