extends Control
var party: Node
var card: PanelContainer
var tip: Label
var button: Button
var _key: Array=[]
const TIPS:={
 "soccer":"Tap Fire to pass · Hold and release to shoot · Dive to defend",
 "platform_climb":"Gold: one claim each; contest it for 4s · Bump rivals away · Jump on landing for extra height",
 "shootout":"Aim with the crosshair · Tag the other team · Use cover · Most team tags wins",
 "greenville_race":"Follow the road · Draft behind a rider · Hop and land facing forward",
 "baseball":"Follow the bag · Trade clean hits · Find your launch angle",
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
 button=Button.new();button.text="Start match";button.focus_mode=Control.FOCUS_NONE;button.custom_minimum_size.y=40;body.add_child(button)
 button.pressed.connect(begin_match)
 hide()
func showing() -> bool:
 return is_instance_valid(party) and party.active() and party.state.get("config",{}).get("warmup",false) and not get_tree().paused and not party.preparing_round()
func tip_text() -> String:
 if party.state.get("kind","")=="manhunt" and party.state.get("playground",{}).get("pursuit_mode",false):return "+2 for a different refuge · +3 for a hunter tag · Everyone hunts"
 return TIPS.get(str(party.state.get("kind","")),"Try your controls. Start when everyone is ready.")
func _process(_dt: float):
 visible=showing()
 if not visible:return
 var view:=get_viewport_rect().size
 var key: Array=[view,party.state.kind,party.state.get("playground",{}).get("pursuit_mode",false),party._authority(),preload("res://ui/input_prompts.gd").device()]
 if key==_key:return
 _key=key
 tip.text=tip_text()
 button.text="Start match · "+("Start" if preload("res://ui/input_prompts.gd").pad() else "Enter") if party._authority() else "Waiting for the host"
 button.disabled=not party._authority()
 card.size=Vector2(minf(480,view.x-24),0)
 card.position=Vector2((view.x-card.size.x)*.5,maxf(12,view.y-card.get_combined_minimum_size().y-16))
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
