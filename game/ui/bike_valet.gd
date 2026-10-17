extends PanelContainer
# A timed carry-and-sort station: every job must be parked AND returned to its owner.
var life: Node
var festival := "Fall for Greenville"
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
const DROP := Vector2i(0, 3)
const PICKUP := Vector2i(8, 3)
const COLORS := [Color("ee985e"), Color("74b8e2"), Color("a6cb73"), Color("cf96d7"), Color("e6c465"), Color("6dc8ba")]

static func rules(tier: int) -> Dictionary:
 return [{"racks":3,"customers":4,"goal":3,"duration":95,"arrival":9.0,"patience":45.0,"visit":9.0},
 {"racks":4,"customers":6,"goal":5,"duration":110,"arrival":7.0,"patience":32.0,"visit":8.0},
 {"racks":6,"customers":8,"goal":7,"duration":120,"arrival":4.5,"patience":22.0,"visit":7.0}][clampi(tier,0,2)].duplicate()

func _ready():
 name = "BikeValet"
 add_to_group("shoulder_capture")
 config = rules(load("res://content/difficulty.gd").level(life.main))
 racks.resize(config.racks); racks.fill(-1)
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 offset_left=24; offset_right=-24; offset_top=24; offset_bottom=-24
 add_theme_stylebox_override("panel",preload("res://ui/menus.gd")._box(Color("142526"),Color("b7bf9a"),2,12,16,16))
 var rows:=VBoxContainer.new(); add_child(rows)
 var heading:=Label.new(); heading.text="BIKE VALET · " + festival; heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; rows.add_child(heading)
 status=Label.new(); status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; rows.add_child(status)
 queues=Label.new(); queues.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; queues.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; rows.add_child(queues)
 board=preload("res://ui/bike_valet_board.gd").new(); board.setup(self); board.size_flags_vertical=Control.SIZE_EXPAND_FILL; board.custom_minimum_size.y=minf(300,get_viewport_rect().size.y*.38); board.mouse_filter=Control.MOUSE_FILTER_STOP; board.gui_input.connect(board_input); rows.add_child(board)
 hint=Label.new(); hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; rows.add_child(hint)
 start_button=Button.new(); start_button.text="Start shift · F / A"; start_button.focus_mode=Control.FOCUS_NONE; start_button.pressed.connect(begin_shift); rows.add_child(start_button)
 var controls:=HBoxContainer.new(); controls.alignment=BoxContainer.ALIGNMENT_CENTER; rows.add_child(controls)
 for entry in [["←",Vector2i.LEFT],["↑",Vector2i.UP],["↓",Vector2i.DOWN],["→",Vector2i.RIGHT]]:
  var b:=Button.new(); b.text=entry[0]; b.custom_minimum_size=Vector2(64,52); b.focus_mode=Control.FOCUS_NONE; b.button_down.connect(func(): route.clear(); touch_direction=entry[1]; move_wait=0.0); b.button_up.connect(func(): touch_direction=Vector2i.ZERO); controls.add_child(b)
 var use_button:=Button.new(); use_button.custom_minimum_size.y=52; use_button.text="Pick up / hand over · F / A"; use_button.focus_mode=Control.FOCUS_NONE; use_button.pressed.connect(interact); controls.add_child(use_button)
 var exit_button:=Button.new(); exit_button.text="Leave · Esc / Start"; exit_button.focus_mode=Control.FOCUS_NONE; exit_button.pressed.connect(cancel); controls.add_child(exit_button)
 refresh()

func is_capturing_shoulder_input() -> bool: return visible
func begin_shift():
 if running or finished: return
 running=true; start_button.hide(); tick(0.0)
func cancel():
 running=false; finished=true; cancelled=true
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
func ticket_label(j: Dictionary) -> String: return "#%02d → rack %d" % [int(j.id)+1,int(j.slot)+1]

func interact():
 if not running: begin_shift(); return
 if finished: return
 if courier.distance_to(DROP)<=1.0:
  if carrying>=0: feedback="Hands full. Park " + ticket_label(job(carrying)) + " first."
  else:
   for j in jobs:
    if j.state=="drop":
     carrying=int(j.id); j.state="carry_in"; feedback="Tag " + ticket_label(j) + ". Bring it to the matching rack."; refresh(); return
   feedback="Drop-off is clear. Check the pickup tickets."
 elif courier.distance_to(PICKUP)<=1.0:
  if carrying<0: feedback="Bring a requested bike from its numbered rack."
  else:
   var j:=job(carrying)
   if j.state=="carry_out":
    j.state="done"; racks[int(j.slot)]=-1; carrying=-1; served+=1; cue("party_pickup",-10.0); combo+=1; score+=100+mini(combo-1,5)*20+maxi(0,int(float(j.deadline)-elapsed))*2; feedback="Correct owner! Ticket #%02d returned." % (int(j.id)+1)
   else: feedback="This owner is still at the festival. Park the bike first."
 else:
  for slot in racks.size():
   if courier.distance_to(rack_cell(slot))>1.0: continue
   if carrying>=0:
    var j:=job(carrying)
    if int(j.slot)!=slot:
     feedback="Wrong rack. " + ticket_label(j); mistakes+=1; combo=0; cue("ui_back",-8.0)
    elif j.state=="carry_in":
     racks[slot]=carrying; carrying=-1; j.state="parked"; cue("ui_click",-8.0); j.ready_at=elapsed+float(config.visit); feedback="Parked safely. Watch for ticket #%02d at PICKUP." % (int(j.id)+1)
    elif j.state=="carry_out":
     j.state="pickup"; carrying=-1; feedback="Bike set back in rack %d." % (slot+1)
   elif int(racks[slot])>=0:
    var j:=job(int(racks[slot]))
    if j.state=="pickup": carrying=int(j.id); j.state="carry_out"; feedback="Return ticket #%02d at PICKUP." % (int(j.id)+1)
    else: feedback="Owner is still enjoying " + festival + "."
   else: feedback="Rack %d is empty." % (slot+1)
   refresh(); return
 refresh()
 check_end()

func tick(dt: float):
 if not running or finished: return
 elapsed+=dt
 for j in jobs:
  if j.state=="parked" and elapsed>=float(j.ready_at):
   j.state="pickup"; j.deadline=elapsed+float(config.patience); cue("party_ring",-14.0); feedback="Owner back! Return " + ticket_label(j) + "."
  if j.state in ["drop","carry_in","pickup","carry_out"] and elapsed>float(j.deadline):
   j.state="missed"; mistakes+=1; combo=0; racks[int(j.slot)]=-1
   if carrying==int(j.id): carrying=-1
   feedback="Ticket #%02d ran out of patience. Keep the remaining queue moving." % (int(j.id)+1)
 if spawned<int(config.customers) and elapsed>=next_arrival:
  var occupied:=[]
  for j in jobs:
   if j.state not in ["done","missed"]: occupied.append(int(j.slot))
  for offset in racks.size():
   var slot: int=(spawned+offset)%racks.size()
   if slot in occupied: continue
   jobs.append({"id":spawned,"slot":slot,"state":"drop","deadline":elapsed+float(config.patience),"ready_at":0.0})
   spawned+=1; next_arrival=elapsed+float(config.arrival); break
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

func refresh():
 if not is_instance_valid(status): return
 status.text="%d s  ·  Returned %d / %d  ·  %d racks  ·  Carrying %s" % [maxi(0,ceili(float(config.duration)-elapsed)),served,int(config.goal),int(config.racks),"nothing" if carrying<0 else "#%02d" % (carrying+1)]
 status.text+="  ·  %d pts · %dx chain" % [score,combo]
 var drop: Array[String]=[]; var pickup: Array[String]=[]
 for j in jobs:
  if j.state=="drop": drop.append(ticket_label(j)+" (%ds)" % maxi(0,ceili(float(j.deadline)-elapsed)))
  elif j.state in ["pickup","carry_out"]: pickup.append(ticket_label(j)+" (%ds)" % maxi(0,ceili(float(j.deadline)-elapsed)))
 queues.text="DROP-OFF: "+("clear" if drop.is_empty() else " · ".join(drop))+"\nPICKUP: "+("clear" if pickup.is_empty() else " · ".join(pickup))
 hint.text=feedback+"\nMove: WASD / arrows / stick / D-pad. F or A: take, park, retrieve, return. One bike at a time. Tap a station to walk there and interact."
 board.queue_redraw()
func _process(dt: float):
 if not running or finished or get_tree().paused: return
 move_wait-=dt
 var vector:=Input.get_vector("move_left","move_right","move_forward","move_back")
 if move_wait<=0:
  if touch_direction!=Vector2i.ZERO: move(touch_direction); move_wait=.13
  elif pad_direction!=Vector2i.ZERO: move(pad_direction); move_wait=.13
  elif vector.length()>.4:
   route.clear()
   move(Vector2i(int(signf(vector.x)),0) if absf(vector.x)>absf(vector.y) else Vector2i(0,int(signf(vector.y))))
   move_wait=.13
  elif not route.is_empty():
   var next: Vector2i=route.pop_front()
   move(next-courier); move_wait=.13
   if route.is_empty() and route_interact: route_interact=false; interact()
 tick(dt)
func _input(event: InputEvent):
 if not visible or finished or get_tree().paused: return
 if event is InputEventKey and event.echo: return
 var use_pressed:=event.is_action_pressed("use") or event.is_action_pressed("interact")
 if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_A: use_pressed=true
 if use_pressed:
  interact(); get_viewport().set_input_as_handled()
 elif event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
  var direction: Vector2i={JOY_BUTTON_DPAD_LEFT:Vector2i.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2i.RIGHT,JOY_BUTTON_DPAD_UP:Vector2i.UP,JOY_BUTTON_DPAD_DOWN:Vector2i.DOWN}[event.button_index]
  if event.pressed: route.clear(); pad_direction=direction; move_wait=0.0
  elif pad_direction==direction: pad_direction=Vector2i.ZERO
  get_viewport().set_input_as_handled()

# Click/tap walks a legal route; racks route to an adjacent aisle cell.
func board_input(event: InputEvent):
 if not running or finished: return
 var point:=Vector2.INF
 if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT: point=event.position
 elif event is InputEventScreenTouch and event.pressed: point=event.position
 if not point.is_finite(): return
 var target: Vector2i=board.grid_from_local(point)
 if target.x<0: return
 route_interact=target in [DROP,PICKUP]
 for slot in racks.size():
  if target==rack_cell(slot):
   target+=Vector2i.DOWN if slot<3 else Vector2i.UP
   route_interact=true
 route=path_to(target)
 if route.is_empty() and courier.distance_to(target)<=.1: interact()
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
