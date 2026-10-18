extends RefCounted
# Session-only participant choices. No wardrobe/profile or story-save writes.
const PLAYER = preload("res://player/player.gd")
const VEHICLES := ["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx"]
const RIDES := ["Bike","E-bike","Skates","Scooter","Cargo bike","Trishaw","Longboard","BMX"]
const BUILDS := ["balanced","nimble","cruiser"]
const HANDLING := ["Balanced · 2 hops","Nimble · 3 hops","Cruiser · 1 hop"]
const DIFFICULTIES := ["easy","normal","hard"]
var party: Node
var panel: Control
var lobby: Control
var margin: Control
var grid: GridContainer
var cards: Array = []
var buttons: Array[Button] = []
var dp := 1.0
var portraits: Node
var editor: Control
var _editing := -1
var wardrobe: Control
var _old_back: Callable
var cpu_toggle: Button
var roster_note: Label
var toolbar: GridContainer
var rng:=RandomNumberGenerator.new()

func _init(p: Node, root_panel: Control, body: Control, root_margin: Control, parent: Control, density: float):
 party=p
 panel=root_panel
 lobby=body
 margin=root_margin
 dp=density
 rng.randomize()
 toolbar=GridContainer.new()
 toolbar.columns=4 if panel.size.x/dp>=640 else 2
 toolbar.name="CPUControls"
 toolbar.add_theme_constant_override("h_separation",roundi(8*dp))
 toolbar.add_theme_constant_override("v_separation",roundi(8*dp))
 var heading:=Label.new()
 heading.text="Your crew"
 parent.add_child(heading)
 parent.add_child(toolbar)
 cpu_toggle=Button.new()
 cpu_toggle.name="CPUToggle"
 cpu_toggle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 cpu_toggle.toggle_mode=true
 cpu_toggle.text="CPUs OFF"
 toolbar.add_child(cpu_toggle)
 cpu_toggle.toggled.connect(func(enabled):
  if enabled:
   for i in cards.size():
    if cards[i].get("type","")=="open": cards[i]=random_cpu(i); break
  else:
   for i in cards.size():
    if cards[i].get("type","")=="bot": cards[i]=_default_card(i)
  refresh())
 for action in ["Add CPU","Fill seats","Shuffle CPUs"]:
  var control:=Button.new()
  control.name={"Add CPU":"AddCPU","Fill seats":"FillCPUs","Shuffle CPUs":"ShuffleCPUs"}[action]
  control.text=action
  control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  toolbar.add_child(control)
  control.pressed.connect(func():
   if action=="Shuffle CPUs":
    for i in cards.size():
     if cards[i].get("type","")=="bot": cards[i]=random_cpu(i)
   else:
    for i in cards.size():
     if cards[i].get("type","")=="open":
      cards[i]=random_cpu(i)
      if action=="Add CPU": break
   refresh())
 roster_note=Label.new()
 roster_note.name="RosterSummary"
 roster_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 roster_note.add_theme_font_size_override("font_size",roundi(14*dp))
 parent.add_child(roster_note)
 grid=GridContainer.new()
 grid.name="Participants"
 grid.columns=3 if panel.size.x/dp>=740 else 2 if panel.size.x/dp>=440 else 1
 grid.add_theme_constant_override("h_separation",roundi(8*dp))
 grid.add_theme_constant_override("v_separation",roundi(8*dp))
 grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 parent.add_child(grid)
 parent.move_child(toolbar,parent.get_child_count()-1)
 portraits=load("res://party/lobby_portraits.gd").new()
 portraits.process_mode=Node.PROCESS_MODE_ALWAYS
 panel.add_child(portraits)
 for index in 6:
  var button:=Button.new()
  button.name="Participant%d" % (index+1)
  button.custom_minimum_size=Vector2(0,78*dp)
  button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  button.alignment=HORIZONTAL_ALIGNMENT_LEFT
  button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  button.add_theme_font_size_override("font_size",roundi(16*dp))
  button.add_theme_color_override("font_color",party.COLORS[index])
  button.pressed.connect(func(): edit(index))
  grid.add_child(button)
  buttons.append(button)
  var content:=HBoxContainer.new()
  content.name="Content"
  content.mouse_filter=Control.MOUSE_FILTER_IGNORE
  button.add_child(content)
  content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  content.offset_left=10*dp
  content.offset_right=-10*dp
  content.offset_top=5*dp
  content.offset_bottom=-5*dp
  var portrait:=TextureRect.new()
  portrait.name="Portrait"
  portrait.custom_minimum_size=Vector2(52,64)*dp
  portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
  portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
  content.add_child(portrait)
  var summary:=VBoxContainer.new()
  summary.name="Summary"
  summary.mouse_filter=Control.MOUSE_FILTER_IGNORE
  summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  summary.size_flags_vertical=Control.SIZE_SHRINK_CENTER
  summary.add_theme_constant_override("separation",roundi(2*dp))
  content.add_child(summary)
  for name in ["Name","Ride"]:
   var label:=Label.new()
   label.name=name
   label.mouse_filter=Control.MOUSE_FILTER_IGNORE
   label.autowrap_mode=TextServer.AUTOWRAP_OFF
   label.clip_text=true
   label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
   label.add_theme_font_size_override("font_size",roundi((18 if name=="Name" else 14)*dp))
   label.add_theme_color_override("font_color",party.COLORS[index] if name=="Name" else Color("dfd2bd"))
   summary.add_child(label)
 var prior: Array=party._last_config.get("participants",[])
 cards=prior.duplicate(true)
 refresh()

func _humans() -> Array:
 var humans:=[]
 var riders: Dictionary=party._riders()
 for id in riders:
  var rider: Node=riders[id]
  if rider.get_meta("party_bot",false): continue
  var net:=party.get_node_or_null("/root/Net")
  var rider_name: String=str(net.names.get(int(str(id)),"Player %d" % (humans.size()+1))) if net and net.online() else "Player %d" % (humans.size()+1)
  humans.append({"id":str(id),"appearance":rider.get("appearance") if rider.get("appearance") is Dictionary else {},"name":rider_name})
 if humans.is_empty():
  var save: Dictionary=party.main.get("save") if party.main.get("save") is Dictionary else {}
  humans.append({"id":"1","appearance":PLAYER.saved_look(save),"name":"Player 1"})
  var coop: Node=party.main.get("coop")
  if coop and coop.get("members") is Array:
   for member in coop.members:
    humans.append({"id":"local%d" % int(member.index),"appearance":member.get("appearance",{}),"name":"Player %d" % int(member.index)})
 return humans.slice(0,6)

func refresh():
 if not is_instance_valid(panel): return
 var humans:=_humans()
 while cards.size()<6: cards.append(_default_card(cards.size()))
 cards=cards.slice(0,6)
 var human_ids:=humans.map(func(human): return human.id)
 for index in 6:
  if cards[index].get("type","")=="human" and cards[index].get("id","") not in human_ids: cards[index]=_default_card(index)
 for human in humans:
  var position: int=-1
  for index in 6:
   if cards[index].get("type","")=="human" and cards[index].get("id","")==human.id: position=index; break
  if position<0:
   for index in 6:
    if cards[index].get("type","")=="open": position=index; break
  if position<0:
   for index in 6:
    if cards[index].get("type","")!="human": position=index; break
  if position<0: continue
  var card: Dictionary=cards[position]
  var joined: bool=card.get("type","")!="human"
  card.type="human"
  card.id=human.id
  card.name=human.name
  if joined or not card.get("appearance_edited",false):
   card.appearance=PLAYER.normalize(human.appearance)
   card.appearance_edited=false
 for index in 6:
  if cards[index].get("type","")=="bot": cards[index].id="bot%d" % (index+1)
  _render_card(index)
 var cpu_count:=cards.filter(func(card): return card.get("type","")=="bot").size()
 cpu_toggle.set_pressed_no_signal(cpu_count>0)
 cpu_toggle.text="CPUs ON" if cpu_count>0 else "CPUs OFF"
 cpu_toggle.disabled=humans.size()>=6 or not party._authority()
 roster_note.text="%d human%s · %d CPU%s · %d open · Select a rider to customize" % [humans.size(),"" if humans.size()==1 else "s",cpu_count,"" if cpu_count==1 else "s",6-humans.size()-cpu_count]
 var full:=humans.size()+cpu_count>=6
 panel.find_child("AddCPU",true,false).disabled=full or not party._authority()
 panel.find_child("FillCPUs",true,false).disabled=full or not party._authority()
 panel.find_child("ShuffleCPUs",true,false).disabled=cpu_count==0 or not party._authority()

func _default_card(index: int) -> Dictionary:
 return {"type":"open","id":"seat%d" % (index+1),"vehicle":party._last_config.get("vehicle","bike"),"build":party._last_config.get("build","balanced"),"difficulty":"normal","appearance":PLAYER.normalize({})}

func random_cpu(index: int) -> Dictionary:
 var body: String=["male","female"][rng.randi_range(0,1)]
 var looks:=PLAYER.wardrobe()
 var look:=PLAYER.normalize({"build":body,"outfit":PLAYER.ids("outfits").pick_random(),"hair":PLAYER.ids("hair").pick_random(),"face":PLAYER.ids("faces",body).pick_random(),"skin_tone":rng.randi_range(0,maxi(0,looks.get("skin_tones",[]).size()-1)),"hair_colour":rng.randi_range(0,maxi(0,looks.get("hair_colours",[]).size()-1)),"helmet_colour":rng.randi_range(0,PLAYER.HELMET_COLOURS.size()-1)})
 return {"type":"bot","id":"bot%d" % (index+1),"vehicle":VEHICLES[rng.randi_range(0,VEHICLES.size()-1)],"build":BUILDS[rng.randi_range(0,BUILDS.size()-1)],"difficulty":DIFFICULTIES[rng.randi_range(0,DIFFICULTIES.size()-1)],"appearance":look}

func _render_card(index: int):
 var card: Dictionary=cards[index]
 var kind: String=card.get("type","open")
 var look: Dictionary=PLAYER.normalize(card.get("appearance",{}))
 var name: String=card.get("name","Player %d" % (index+1)) if kind=="human" else "CPU %d" % (index+1) if kind=="bot" else "Open"
 var ride_index:=maxi(0,VEHICLES.find(card.get("vehicle","bike")))
 buttons[index].disabled=not party._authority()
 buttons[index].text=""
 var summary: Node=buttons[index].get_node("Content/Summary")
 summary.get_node("Name").text="%d · CPU · %s" % [index+1,str(card.get("difficulty","normal")).capitalize()] if kind=="bot" else "%d · %s" % [index+1,name if kind=="human" else "Open seat"]
 summary.get_node("Ride").text=RIDES[ride_index]+" · "+str(card.get("build","balanced")).capitalize() if kind!="open" else "Select to add CPU"
 var portrait: TextureRect=buttons[index].get_node("Content/Portrait")
 portrait.visible=kind!="open"
 if kind!="open": portraits.request(portrait,look)

 var style:=StyleBoxFlat.new()
 style.bg_color=Color("173c32") if kind=="human" else Color("263a40") if kind=="bot" else Color("13231e")
 style.border_color=party.COLORS[index] if kind!="open" else Color("315044")
 style.set_border_width_all(1)
 style.set_corner_radius_all(roundi(8*dp))
 buttons[index].add_theme_stylebox_override("normal",style)
 buttons[index].tooltip_text="Customize rider, wardrobe, ride and handling" if kind!="open" else "Open seat · Join with a controller or select to add a CPU"
 buttons[index].set_meta("participant",card)

func config() -> Array:
 return cards.map(func(card):
  var out: Dictionary=card.duplicate(true)
  out.erase("name")
  out.erase("appearance_edited")
  return out)

func _choice(parent: Control, label_text: String, node_name: String, labels: Array, selected: int) -> OptionButton:
 var row:=VBoxContainer.new()
 row.add_theme_constant_override("separation",roundi(2*dp))
 var label:=Label.new()
 label.text=label_text
 label.add_theme_font_size_override("font_size",roundi(15*dp))
 row.add_child(label)
 var choice:=OptionButton.new()
 choice.name=node_name
 choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 choice.custom_minimum_size.y=42*dp
 for text in labels: choice.add_item(str(text))
 choice.selected=maxi(0,selected)
 row.add_child(choice)
 parent.add_child(row)
 return choice

func edit(index: int):
 if editor: return
 _editing=index
 var card: Dictionary=cards[index].duplicate(true)
 var look:=PLAYER.normalize(card.get("appearance",{}))
 _old_back=panel.get_meta("on_back")
 panel.set_meta("on_back",close_editor)
 lobby.hide()
 editor=VBoxContainer.new()
 editor.name="ParticipantEditor"
 editor.add_theme_constant_override("separation",roundi(10*dp))
 margin.add_child(editor)
 var heading:=Label.new()
 heading.text="Participant %d · Next match" % (index+1)
 heading.add_theme_font_size_override("font_size",roundi(24*dp))
 editor.add_child(heading)
 var scroll:=ScrollContainer.new()
 scroll.name="ParticipantScroll"
 scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 scroll.follow_focus=true
 scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
 editor.add_child(scroll)
 var fields:=GridContainer.new()
 fields.name="ParticipantFields"
 fields.columns=2 if panel.size.x/dp>=540 else 1
 fields.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 fields.add_theme_constant_override("h_separation",roundi(14*dp))
 fields.add_theme_constant_override("v_separation",roundi(10*dp))
 scroll.add_child(fields)
 var type:=_choice(fields,"Participant","Type",["Human · Controller joined"] if card.type=="human" else ["Open · Waiting for controller","CPU"],0 if card.type in ["human","open"] else 1)
 type.disabled=card.type=="human"
 var difficulty:=_choice(fields,"CPU difficulty","Difficulty",["Easy","Normal","Hard"],DIFFICULTIES.find(card.get("difficulty","normal")))
 difficulty.disabled=card.type!="bot"
 type.item_selected.connect(func(selection): difficulty.disabled=selection==0)
 var vehicle:=_choice(fields,"Ride","Ride",RIDES,VEHICLES.find(card.get("vehicle","bike")))
 var tuning:=_choice(fields,"Handling","Handling",HANDLING,BUILDS.find(card.get("build","balanced")))
 var perk:=Label.new()
 perk.name="RidePerk"
 perk.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 perk.add_theme_font_size_override("font_size",roundi(15*dp))
 fields.add_child(perk)
 var explain_perk:=func(): perk.text="%s · %s" % [RIDES[vehicle.selected],load("res://party/vehicle_rules.gd").profile(VEHICLES[vehicle.selected]).perk]
 vehicle.item_selected.connect(func(_selection): explain_perk.call())
 explain_perk.call()
 var reroll:=Button.new()
 reroll.name="RerollCPU"
 reroll.text="Randomize CPU"
 reroll.disabled=card.type=="human"
 reroll.custom_minimum_size.y=48*dp
 fields.add_child(reroll)
 var appearance:=Button.new()
 appearance.name="Wardrobe"
 appearance.text="Wardrobe · %s · %s" % [str(look.outfit).capitalize(),str(look.hair).capitalize()]
 appearance.custom_minimum_size.y=48*dp
 fields.add_child(appearance)
 reroll.pressed.connect(func():
  var rolled:=random_cpu(index)
  card.assign(rolled)
  look.assign(rolled.appearance)
  type.selected=1
  difficulty.disabled=false
  difficulty.selected=DIFFICULTIES.find(rolled.difficulty)
  vehicle.selected=VEHICLES.find(rolled.vehicle)
  tuning.selected=BUILDS.find(rolled.build)
  explain_perk.call()
  appearance.text="Wardrobe · %s · %s" % [str(look.outfit).capitalize(),str(look.hair).capitalize()])
 type.item_selected.connect(func(selection):
  if selection==1 and card.type=="open": reroll.pressed.emit())
 appearance.pressed.connect(func():
  if is_instance_valid(wardrobe): return
  wardrobe=load("res://ui/wardrobe.gd").new(party.main.menus,look,{"new_game":true})
  panel.remove_from_group("coop_join_panel")
  editor.hide()
  var return_editor:=func():
   if is_instance_valid(wardrobe): wardrobe.queue_free()
   wardrobe=null
   if is_instance_valid(panel): panel.add_to_group("coop_join_panel")
   if is_instance_valid(editor):
    editor.show()
    appearance.grab_focus()
  wardrobe.done.connect(func(chosen):
   look.assign(chosen)
   appearance.text="Wardrobe · %s · %s" % [str(look.outfit).capitalize(),str(look.hair).capitalize()]
   return_editor.call())
  wardrobe.cancelled.connect(return_editor)
  party._menu_layer.add_child(wardrobe)
  wardrobe.add_to_group("coop_join_panel")
  wardrobe.panel.get_node("Body/Heading").text="Participant %d · Wardrobe" % (index+1)
  for control in wardrobe.find_children("*","Button",true,false):
   if control.text=="Start game": control.text="Use this look")
 var note:=Label.new()
 note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 note.text="Changes apply to this Party match. Your saved rider stays unchanged. Humans join with Start on their controller."
 note.add_theme_font_size_override("font_size",roundi(15*dp))
 editor.add_child(note)
 var footer:=HBoxContainer.new()
 editor.add_child(footer)
 var apply:=Button.new()
 apply.name="ApplyParticipant"
 apply.text="Ready"
 apply.custom_minimum_size.y=48*dp
 apply.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 footer.add_child(apply)
 apply.pressed.connect(func():
  var edited: Dictionary=card.duplicate(true)
  if card.type!="human": edited.type="bot" if type.selected==1 else "open"
  edited.vehicle=VEHICLES[vehicle.selected]
  edited.build=BUILDS[tuning.selected]
  edited.difficulty=DIFFICULTIES[difficulty.selected]
  edited.appearance=PLAYER.normalize(look)
  edited.appearance_edited=true
  if cards[index].get("type","")!="human" or cards[index].get("id","")==card.get("id",""):
   cards[index]=edited
   refresh()
  close_editor())
 var back:=Button.new()
 back.text="Back"
 back.custom_minimum_size.y=48*dp
 footer.add_child(back)
 back.pressed.connect(close_editor)
 party._touch_targets(editor,dp)
 vehicle.grab_focus()

func close_editor():
 if not editor: return
 editor.queue_free()
 editor=null
 panel.set_meta("on_back",_old_back)
 lobby.show()
 buttons[clampi(_editing,0,5)].grab_focus()
 _editing=-1
