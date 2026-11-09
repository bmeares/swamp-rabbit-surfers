extends Control
var party: Node
var card: PanelContainer
var tip: Label
var button: Button
var progress_rows: GridContainer
var progress: Dictionary={}
var progress_labels: Dictionary={}
var _round:=-1
var _progress_text:=""
const TASKS=preload("res://party/warmup_tasks.gd")
var _key: Array=[]
const TIPS:={
 "soccer":"Tap Fire to pass · Hold and release to shoot · Dive to defend",
 "platform_climb":"Gold: one claim each; contest it for 4s · Bump rivals away · Jump on landing for extra height",
 "shootout":"Aim with the crosshair · Tag the other team · Use cover · Most team tags wins",
 "greenville_race":"Follow the road · Draft behind a rider · Hop and land facing forward",
 "baseball":"Bat your team's baseball · Break cover +1 · Tag rivals +3 · Dodge incoming shots",
 "manhunt":"Learn the alleys · Use cover and change direction"
}
func _ready():
 name="WarmupCoach";mouse_filter=Control.MOUSE_FILTER_IGNORE
 card=PanelContainer.new();add_child(card)
 var style:=StyleBoxFlat.new();style.bg_color=Color("102b25");style.border_color=Color("e7c782")
 style.set_border_width_all(1);style.set_corner_radius_all(10)
 style.content_margin_left=14;style.content_margin_right=14;style.content_margin_top=10;style.content_margin_bottom=10
 card.add_theme_stylebox_override("panel",style)
 var body:=VBoxContainer.new();body.add_theme_constant_override("separation",5);card.add_child(body)
 var heading:=Label.new();heading.text="WARM UP · Scores reset when the match starts";heading.add_theme_font_size_override("font_size",17);heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_child(heading)
 tip=Label.new();tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;tip.add_theme_font_size_override("font_size",15);body.add_child(tip)
 progress_rows=GridContainer.new();progress_rows.columns=2;progress_rows.add_theme_constant_override("h_separation",14);progress_rows.add_theme_constant_override("v_separation",3);body.add_child(progress_rows)
 button=Button.new();button.text="Start match";button.focus_mode=Control.FOCUS_NONE;button.custom_minimum_size.y=40;body.add_child(button)
 button.pressed.connect(begin_match)
 hide()
func showing() -> bool:
 return is_instance_valid(party) and party.active() and party.state.get("config",{}).get("warmup",false) and not get_tree().paused and not party.preparing_round()
func tip_text() -> String:
 if party.state.get("kind","")=="manhunt" and party.state.get("playground",{}).get("pursuit_mode",false):return "+2 for a different refuge · +3 for a hunter tag · Everyone hunts"
 return str(TASKS.GUIDES.get(str(party.state.get("kind","")),"Try your controls. Start when everyone is ready.")).format({"fire":preload("res://ui/input_prompts.gd").key("party_fire"),"jump":preload("res://ui/input_prompts.gd").key("jump"),"look":preload("res://ui/input_prompts.gd").key("look")})

func _update_progress():
 var round_id:=int(party.state.get("round",-1))
 if _round!=round_id:
  _round=round_id;progress.clear();progress_labels.clear()
  for child in progress_rows.get_children():child.free()
 var kind: String=str(party.state.kind)
 var local: Array=party.main.local_riders() if party.main and party.main.has_method("local_riders") else []
 var visible_ids: Array=[]
 var copy: PackedStringArray=[]
 for index in local.size():
  var rider: Node=local[index]
  var id: String=party._id(rider)
  if not party.state.get("roster",{}).has(id):continue
  visible_ids.append(id)
  var row: Dictionary=party.state.roster[id]
  var done: Dictionary=TASKS.observe(progress,kind,id,TASKS.sample(kind,row,rider))
  var parts: PackedStringArray=[]
  for task in TASKS.TASKS.get(kind,[]):parts.append(("✓ " if done.get(task[0],false) else "○ ")+str(task[1]))
  var text: String=str(row.get("name","P%d" % (index+1))).left(18)+" · "+" / ".join(parts)
  copy.append(text)
  if not progress_labels.has(id):
   var label:=Label.new();label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.custom_minimum_size.x=180;label.add_theme_font_size_override("font_size",13)
   label.add_theme_color_override("font_color",party.COLORS[index%party.COLORS.size()]);progress_rows.add_child(label);progress_labels[id]=label
  progress_labels[id].text=text
 for id in progress_labels.keys():
  if id not in visible_ids:progress_labels[id].free();progress_labels.erase(id)
 _progress_text="\n".join(copy)
func _process(_dt: float):
 visible=showing()
 if not visible:return
 _update_progress()
 var view:=get_viewport_rect().size
 # Wrapped labels settle their height after Container sorting. Refit on the
 # following frames as well, so their initial narrow size cannot leave a tall
 # empty panel covering the pitch for the entire warmup.
 _fit_card(view)
 var key: Array=[view,party.state.kind,party.state.get("playground",{}).get("pursuit_mode",false),party._authority(),preload("res://ui/input_prompts.gd").device(),_progress_text]
 if key==_key:return
 _key=key
 tip.text=tip_text()
 button.text="Start match · "+("Start" if preload("res://ui/input_prompts.gd").pad() else "Enter") if party._authority() else "Waiting for the host"
 button.disabled=not party._authority()
 progress_rows.columns=2 if view.x>=540 else 1
 _fit_card(view)

func _fit_card(view: Vector2):
 var width:=minf(560,view.x-24)
 if not is_equal_approx(card.size.x,width):card.size.x=width
 var height:=card.get_combined_minimum_size().y
 if not is_equal_approx(card.size.y,height):card.size.y=height
 card.position=Vector2((view.x-card.size.x)*.5,maxf(12,view.y-card.size.y-16))
func begin_match():
 if not showing() or not party._authority():return
 var config: Dictionary=party.state.config.duplicate(true);config.warmup=false
 party.start_round(str(party.state.kind),str(party.state.course),config)
func _input(event: InputEvent):
 if not showing() or not party._authority():return
 var ui: Node=get_node_or_null("/root/ControllerUI")
 if ui and ui.blocks_gameplay():return
 var accept: bool=event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ENTER
 if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_START:
  var coop: Node=party.main.get("coop")
  accept=coop!=null and event.device==coop.host_device()
 if accept:
  # Main also polls the mapped Pause action in physics. Consuming the event
  # alone must not let the same Start press pause the freshly started match.
  if "_pause_escape_frame" in party.main:party.main._pause_escape_frame=Engine.get_process_frames()
  get_viewport().set_input_as_handled();Input.action_release("pause");begin_match()
