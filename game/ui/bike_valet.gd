extends PanelContainer
# A timed carry-and-sort station: every job must be parked AND returned to its owner.
var life: Node
var festival := "Bike Valet"
var config: Dictionary
var elapsed := 0.0
var running := false
var finished := false
var served := 0
var mistakes := 0
var score := 0
var combo := 0
var touch_direction := Vector2i.ZERO
var pad_direction := Vector2i.ZERO
var stick := Vector2.ZERO
var pad_device := -1
var held_pad := {}
var app_focused := true
var cancelled := false
var route: Array[Vector2i] = []
var route_interact := false
var queues: Label
var spawned := 0
var next_arrival := 0.0
var move_wait := 0.0
var courier := Vector2i(4, 3)
var carrying := -1
var jobs: Array = []
var racks: Array = []
var feedback := "Collect at DROP-OFF → numbered rack → PICKUP."
var status: Label
var hint: Label
var start_button: Button
var board: Control
var objective: Label
var action_button: Button
var use_button: Button
var movement_hint: Label
var tutorial := true
const DROP := Vector2i(0, 3)
const PICKUP := Vector2i(8, 3)
const COLORS := [Color("ee985e"), Color("74b8e2"), Color("a6cb73"), Color("cf96d7"), Color("e6c465"), Color("6dc8ba")]

static func rules(tier: int) -> Dictionary:
 return [{"racks":3,"customers":12,"goal":10,"duration":180,"arrival":13.0,"patience":55.0,"visit":20.0},
 {"racks":4,"customers":18,"goal":16,"duration":240,"arrival":12.0,"patience":45.0,"visit":18.0},
 {"racks":6,"customers":24,"goal":22,"duration":300,"arrival":11.0,"patience":35.0,"visit":16.0}][clampi(tier,0,2)].duplicate()

func _ready():
 name = "BikeValet"
 add_to_group("shoulder_capture")
 config = rules(load("res://content/difficulty.gd").level(life.main))
 racks.resize(config.racks); racks.fill(-1)
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 add_theme_stylebox_override("panel",preload("res://ui/menus.gd")._box(Color("13272d"),Color.TRANSPARENT,0,0,0,0))
 var screen:=MarginContainer.new(); add_child(screen)
 for edge in ["left","right","top","bottom"]: screen.add_theme_constant_override("margin_"+edge,16)
 var layout:=VBoxContainer.new(); layout.add_theme_constant_override("separation",8); screen.add_child(layout)
 var top:=HBoxContainer.new(); top.add_theme_constant_override("separation",20); layout.add_child(top)
 var heading:=Label.new(); heading.text="BIKE VALET"; heading.add_theme_font_size_override("font_size",24); top.add_child(heading)
 status=Label.new(); status.size_flags_horizontal=Control.SIZE_EXPAND_FILL; status.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT; status.add_theme_font_size_override("font_size",18); top.add_child(status)
 board=preload("res://ui/bike_valet_board.gd").new(); board.setup(self)
 board.size_flags_vertical=Control.SIZE_EXPAND_FILL; board.custom_minimum_size.y=180; layout.add_child(board)
 board.mouse_filter=Control.MOUSE_FILTER_STOP; board.gui_input.connect(board_input)
 var footer:=PanelContainer.new(); layout.add_child(footer)
 footer.add_theme_stylebox_override("panel",preload("res://ui/menus.gd")._box(Color("1c353a"),Color("55756b"),1,10,14,10))
 var bottom:=VBoxContainer.new(); bottom.add_theme_constant_override("separation",6); footer.add_child(bottom)
 objective=Label.new(); objective.add_theme_font_size_override("font_size",22); objective.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; bottom.add_child(objective)
 queues=Label.new(); queues.add_theme_font_size_override("font_size",16); bottom.add_child(queues)
 hint=Label.new(); hint.add_theme_font_size_override("font_size",17); hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; bottom.add_child(hint)
 var controls:=HBoxContainer.new(); controls.add_theme_constant_override("separation",8); bottom.add_child(controls)
 movement_hint=Label.new(); movement_hint.text="L / D-pad  Move"; movement_hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL; controls.add_child(movement_hint)
 start_button=control_button(controls,"A  Begin shift",begin_shift)
 use_button=control_button(controls,"A  Interact",interact)
 action_button=control_button(controls,"Y  Next task",go_to_task)
 control_button(controls,"B  Leave",cancel)
 # Touch movement is available without taking space from the board on desktop.
 if preload("res://ui/touch_controls.gd").wanted():
  for entry in [["←",Vector2i.LEFT],["↑",Vector2i.UP],["↓",Vector2i.DOWN],["→",Vector2i.RIGHT]]:
   var button:=Button.new(); button.text=entry[0]; button.custom_minimum_size=Vector2(48,48); button.focus_mode=Control.FOCUS_NONE
   button.button_down.connect(func(): route.clear(); touch_direction=entry[1]; move_wait=0.0)
   button.button_up.connect(func(): touch_direction=Vector2i.ZERO); controls.add_child(button)
 heading.add_theme_color_override("font_color",Color("f5e7c8"))
 status.add_theme_color_override("font_color",Color("a8c3bc"))
 objective.add_theme_color_override("font_color",Color("ffe1a0"))
 hint.add_theme_color_override("font_color",Color("a8c3bc"))
 for control in controls.get_children():
  control.add_theme_font_size_override("font_size",16)
  control.add_theme_color_override("font_color",Color("f5e7c8"))
  for state in ["normal","hover","pressed"]:
   control.add_theme_stylebox_override(state,preload("res://ui/menus.gd")._box(Color("365e5d") if state=="hover" else Color("274443"),Color("64847b"),1,8,12,8))
 refresh()
 Input.joy_connection_changed.connect(pad_connection)

func control_button(parent: Node, text: String, callback: Callable) -> Button:
 var button:=Button.new(); button.text=text; button.custom_minimum_size.y=48
 button.focus_mode=Control.FOCUS_NONE; button.pressed.connect(callback); parent.add_child(button)
 return button

# The shared menu/coop router releases gameplay actions while a modal is open.
# Read this modal's stick events directly instead of relying on those actions.
func manages_pad_focus() -> bool: return true
func reset_movement():
 stick=Vector2.ZERO; held_pad.clear(); pad_direction=Vector2i.ZERO; touch_direction=Vector2i.ZERO
 route.clear(); route_interact=false; move_wait=0.0
func pad_connection(device: int, connected: bool):
 if not connected and device==pad_device: reset_movement(); pad_device=-1
func _notification(what: int):
 if what==NOTIFICATION_APPLICATION_FOCUS_OUT: app_focused=false; reset_movement()
 elif what==NOTIFICATION_APPLICATION_FOCUS_IN: app_focused=true

func is_capturing_shoulder_input() -> bool: return visible
func begin_shift():
 if running or finished: return
 running=true; start_button.hide(); tick(0.0)
func cancel():
 running=false; finished=true; cancelled=true
 # pad_input consumes Back before the shared menu router can clear aliases.
 # Do not carry B's gear/dive or Start's pause into the restored rider.
 for action in ["gear","jet_down","dive","pause","jump","use","interact","cycle_mode","ui_cancel"]:
  if InputMap.has_action(action): Input.action_release(action)
 life.main._pause_escape_frame=Engine.get_process_frames()
 life.end_story_concert(); life.close_panel()
func rack_cell(slot: int) -> Vector2i:
 return Vector2i(2+(slot%3)*2,0 if slot<3 else 5)
func move(direction: Vector2i):
 if not running or finished: return
 var target:=courier+direction
 if target.x<0 or target.x>8 or target.y<0 or target.y>5: return
 # Racks are stations, approached from the aisle instead of walked through.
 for slot in racks.size():
  if target==rack_cell(slot): return
 courier=target; refresh()
func job(id: int) -> Dictionary:
 for j in jobs:
  if int(j.id)==id: return j
 return {}
func ticket_label(j: Dictionary) -> String:
 return "#%02d · any open rack" % (int(j.id)+1) if int(j.slot)<0 else "#%02d · rack %d" % [int(j.id)+1,int(j.slot)+1]

func interact():
 if not running: begin_shift(); return
 if finished: return
 if courier.distance_to(DROP)<=1.0:
  if carrying>=0: feedback="Hands full. Park " + ticket_label(job(carrying)) + " first."
  else:
   for j in jobs:
    if j.state=="drop":
     carrying=int(j.id); j.state="carry_in"; feedback="Tag " + ticket_label(j) + ". Park it in any open rack."; refresh(); return
   feedback="Drop-off is clear. Check the pickup tickets."
 elif courier.distance_to(PICKUP)<=1.0:
  if carrying<0: feedback="Bring a requested bike from its numbered rack."
  else:
   var j:=job(carrying)
   if j.state=="carry_out":
    j.state="done"; racks[int(j.slot)]=-1; carrying=-1; served+=1; tutorial=false; next_arrival=elapsed; cue("party_pickup",-10.0); combo+=1; score+=100+mini(combo-1,5)*20+maxi(0,int(float(j.deadline)-elapsed))*2; feedback="Correct owner! Ticket #%02d returned." % (int(j.id)+1)
   else: feedback="This owner is still away. Park the bike first."
 else:
  for slot in racks.size():
   if courier.distance_to(rack_cell(slot))>1.0: continue
   if carrying>=0:
    var j:=job(carrying)
    if int(racks[slot])>=0 and int(racks[slot])!=carrying:
     feedback="Rack %d is full. Choose any open rack." % (slot+1)
    else:
     if int(j.slot)>=0: racks[int(j.slot)]=-1
     racks[slot]=carrying; carrying=-1; j.slot=slot
     if j.state=="carry_in":
      j.state="parked"; j.ready_at=elapsed+(0.0 if tutorial else float(config.visit))
      feedback="Parked in rack %d. Ticket #%02d is on the bike." % [slot+1,int(j.id)+1]
     else: j.state="pickup"; feedback="Bike moved to rack %d." % (slot+1)
     cue("ui_click",-8.0)
   elif int(racks[slot])>=0:
    var j:=job(int(racks[slot]))
    if j.state=="pickup": carrying=int(j.id); j.state="carry_out"; feedback="Return ticket #%02d at PICKUP." % (int(j.id)+1)
    else: feedback="Owner is still away."
   else: feedback="Rack %d is empty." % (slot+1)
   refresh(); return
 refresh()
 check_end()

func tick(dt: float):
 if not running or finished: return
 if not tutorial: elapsed+=dt
 for j in jobs:
  if j.state=="parked" and elapsed>=float(j.ready_at):
   j.state="pickup"; j.deadline=elapsed+float(config.patience); cue("party_ring",-14.0); feedback="Owner back! Return " + ticket_label(j) + "."
  if j.state in ["drop","carry_in","pickup","carry_out"] and elapsed>float(j.deadline):
   j.state="missed"; mistakes+=1; combo=0
   if int(j.slot)>=0: racks[int(j.slot)]=-1
   if carrying==int(j.id): carrying=-1
   feedback="Ticket #%02d ran out of patience. Keep the remaining queue moving." % (int(j.id)+1)
 if spawned<int(config.customers) and elapsed>=next_arrival and (not tutorial or spawned==0):
  var active_count:=0
  for j in jobs:
   if j.state not in ["done","missed"]: active_count+=1
  if active_count<racks.size():
   jobs.append({"id":spawned,"slot":-1,"state":"drop","deadline":elapsed+float(config.patience),"ready_at":0.0})
   spawned+=1; next_arrival=elapsed+float(config.arrival)
 check_end(); refresh()

func check_end():
 if finished: return
 var active:=false
 for j in jobs:
  if j.state not in ["done","missed"]: active=true
 if elapsed>=float(config.duration) or (spawned>=int(config.customers) and not active):
  finished=true; running=false
  call_deferred("finish_shift")

func finish_shift():
 if not cancelled and not is_queued_for_deletion(): life.finish_bike_valet(served>=int(config.goal),served,mistakes)

# A single suggested task keeps tickets readable. Pickups take priority; the
# suggested path uses the exact same legal aisle search as manual station clicks.
func next_task() -> Dictionary:
 if carrying>=0:
  var j:=job(carrying)
  if j.state=="carry_in":
   for slot in racks.size():
    if int(racks[slot])<0: return {"cell":rack_cell(slot),"text":"Park #%02d in any open rack" % (carrying+1)}
  return {"cell":PICKUP,"text":"Return #%02d to its owner →" % (carrying+1)}
 for j in jobs:
  if j.state=="pickup": return {"cell":rack_cell(int(j.slot)),"text":"Pick up #%02d from rack %d" % [int(j.id)+1,int(j.slot)+1]}
 for j in jobs:
  if j.state=="drop": return {"cell":DROP,"text":"← Collect bike #%02d" % (int(j.id)+1)}
 return {"cell":Vector2i(-1,-1),"text":"All parked. Owners will be back soon."}

func go_to_task():
 if not running: begin_shift(); return
 var task:=next_task()
 if task.cell.x<0: return
 route_to(task.cell)

func route_to(target: Vector2i):
 route_interact=target in [DROP,PICKUP]
 for slot in racks.size():
  if target==rack_cell(slot):
   target+=Vector2i.DOWN if slot<3 else Vector2i.UP
   route_interact=true
 route=path_to(target)
 if route.is_empty() and courier==target: route_interact=false; interact()

func refresh():
 if not is_instance_valid(status): return
 status.text="%s   |   %d / %d returned   |   %d pts" % ["Practice · no timer" if tutorial else "%d:%02d" % [maxi(0,ceili(float(config.duration)-elapsed))/60,maxi(0,ceili(float(config.duration)-elapsed))%60],served,int(config.goal),score]
 var drops:=0; var pickups:=0
 for j in jobs:
  if j.state=="drop": drops+=1
  elif j.state in ["pickup","carry_out"]: pickups+=1
 queues.text="%s   ·   %d drop-offs   ·   %d pickups" % ["Hands free" if carrying<0 else "Carrying bike #%02d" % (carrying+1),drops,pickups]
 objective.text=next_task().text if running else "Park anywhere. Match tickets at pickup."
 hint.text=feedback if running else "First bike is untimed: collect at DROP-OFF, park in a rack, then return it at PICKUP."
 hint.show()
 action_button.visible=running
 use_button.visible=running
 start_button.visible=not running
 use_button.text="A  "+interaction_label()
 board.queue_redraw()
func _process(dt: float):
 if not running or finished or get_tree().paused or not app_focused: return
 move_wait-=dt
 var vector:=Input.get_vector("move_left","move_right","move_forward","move_back")
 if stick.length()>.35: vector=stick
 if move_wait<=0:
  if touch_direction!=Vector2i.ZERO: route.clear(); move(touch_direction); move_wait=.13
  elif pad_direction!=Vector2i.ZERO: route.clear(); move(pad_direction); move_wait=.13
  elif vector.length()>.4:
   route.clear()
   move(Vector2i(int(signf(vector.x)),0) if absf(vector.x)>absf(vector.y) else Vector2i(0,int(signf(vector.y))))
   move_wait=.13
  elif not route.is_empty():
   var next: Vector2i=route.pop_front()
   move(next-courier); move_wait=.13
   if route.is_empty() and route_interact: route_interact=false; interact()
 tick(dt)
func interaction_label() -> String:
 if courier.distance_to(DROP)<=1.0: return "Collect" if carrying<0 else "Hands full"
 if courier.distance_to(PICKUP)<=1.0: return "Return bike" if carrying>=0 else "Pickup"
 for slot in racks.size():
  if courier.distance_to(rack_cell(slot))<=1.0: return "Park bike" if carrying>=0 else "Get bike"
 return "Interact"

func _input(event: InputEvent):
 if pad_input(event): get_viewport().set_input_as_handled()

func pad_input(event: InputEvent) -> bool:
 if not visible or finished or get_tree().paused or not app_focused: return false
 if event is InputEventKey and event.echo: return false
 if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
  if pad_device>=0 and event.device!=pad_device and stick.length()>.35: return true
  if event.device!=pad_device: stick=Vector2.ZERO; held_pad.clear(); pad_direction=Vector2i.ZERO
  pad_device=event.device
  stick.x=event.axis_value if event.axis==JOY_AXIS_LEFT_X else stick.x
  stick.y=event.axis_value if event.axis==JOY_AXIS_LEFT_Y else stick.y
  if stick.length()>.35: route.clear()
  return true
 var back_pressed: bool=event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")
 if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B,JOY_BUTTON_START]: back_pressed=true
 if back_pressed:
  cancel(); return true
 var guide_pressed := false
 if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_Y: guide_pressed=true
 if guide_pressed:
  go_to_task(); return true
 var use_pressed: bool =event.is_action_pressed("use") or event.is_action_pressed("interact") or (event is InputEventKey and event.physical_keycode==KEY_SPACE and event.pressed)
 if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_A: use_pressed=true
 if use_pressed:
  interact(); return true
 elif event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
  var direction: Vector2i={JOY_BUTTON_DPAD_LEFT:Vector2i.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2i.RIGHT,JOY_BUTTON_DPAD_UP:Vector2i.UP,JOY_BUTTON_DPAD_DOWN:Vector2i.DOWN}[event.button_index]
  if event.device!=pad_device: reset_movement(); pad_device=event.device
  if event.pressed: route.clear(); held_pad[event.button_index]=direction; move_wait=0.0
  else: held_pad.erase(event.button_index)
  pad_direction=Vector2i.ZERO if held_pad.is_empty() else held_pad.values().back()
  return true
 return false

# Click/tap walks a legal route; racks route to an adjacent aisle cell.
func board_input(event: InputEvent):
 if not running or finished: return
 var point:=Vector2.INF
 if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT: point=event.position
 elif event is InputEventScreenTouch and event.pressed: point=event.position
 if not point.is_finite(): return
 var target: Vector2i=board.grid_from_local(point)
 if target.x<0: return
 route_to(target)
 board.accept_event()
func path_to(target: Vector2i) -> Array[Vector2i]:
 var frontier: Array[Vector2i]=[courier]
 var visited:={courier:courier}
 while not frontier.is_empty():
  var at: Vector2i=frontier.pop_front()
  if at==target: break
  for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
   var next: Vector2i=at+direction
   if next.x<0 or next.x>8 or next.y<0 or next.y>5 or visited.has(next): continue
   var blocked:=false
   for slot in racks.size():
    if next==rack_cell(slot): blocked=true; break
   if blocked: continue
   visited[next]=at; frontier.append(next)
 var path: Array[Vector2i]=[]
 if not visited.has(target): return path
 var at:=target
 while at!=courier: path.push_front(at); at=visited[at]
 return path

func cue(id: String, db: float):
 var audio:=get_node_or_null("/root/Audio")
 if audio: audio.play_event(id,null,db)
