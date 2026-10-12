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

func _init(p: Node, root_panel: Control, body: Control, root_margin: Control, parent: Control, density: float):
 party=p
 panel=root_panel
 lobby=body
 margin=root_margin
 dp=density
 grid=GridContainer.new()
 grid.name="Participants"
 grid.columns=3 if panel.size.x/dp>=740 else 2 if panel.size.x/dp>=440 else 1
 grid.add_theme_constant_override("h_separation",roundi(8*dp))
 grid.add_theme_constant_override("v_separation",roundi(8*dp))
 grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 parent.add_child(grid)
 portraits=load("res://party/lobby_portraits.gd").new()
 portraits.process_mode=Node.PROCESS_MODE_ALWAYS
 panel.add_child(portraits)
 for index in 6:
  var button:=Button.new()
  button.name="Participant%d" % (index+1)
  button.custom_minimum_size=Vector2(0,90*dp)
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
  portrait.custom_minimum_size=Vector2(70,80)*dp
  portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
  portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
  content.add_child(portrait)
  var summary:=VBoxContainer.new()
  summary.name="Summary"
  summary.mouse_filter=Control.MOUSE_FILTER_IGNORE
  summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  summary.size_flags_vertical=Control.SIZE_SHRINK_CENTER
  content.add_child(summary)
  for name in ["Name","Kind","Ride"]:
   var label:=Label.new()
   label.name=name
   label.mouse_filter=Control.MOUSE_FILTER_IGNORE
   label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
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
  humans.append({"id":str(id),"appearance":rider.get("appearance") if rider.get("appearance") is Dictionary else {},"name":"Player %d" % (humans.size()+1)})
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

func _default_card(index: int) -> Dictionary:
 var look:=PLAYER.normalize({"build":"female" if index%2 else "male","skin_tone":index%7,"hair_colour":index%6,"hair":["crop","bob","curls","swept","afro","bun"][index]})
 return {"type":"bot","id":"bot%d" % (index+1),"vehicle":party._last_config.get("vehicle","bike"),"build":party._last_config.get("build","balanced"),"difficulty":"normal","appearance":look}

func _render_card(index: int):
 var card: Dictionary=cards[index]
 var kind: String=card.get("type","bot")
 var look: Dictionary=PLAYER.normalize(card.get("appearance",{}))
 var name: String=card.get("name","Player %d" % (index+1)) if kind=="human" else "NPC %d" % (index+1) if kind=="bot" else "Open"
 var ride_index:=maxi(0,VEHICLES.find(card.get("vehicle","bike")))
 buttons[index].text=""
 var summary: Node=buttons[index].get_node("Content/Summary")
 summary.get_node("Name").text="%d · %s" % [index+1,name]
 summary.get_node("Kind").text="Human" if kind=="human" else "%s NPC" % str(card.get("difficulty","normal")).capitalize() if kind=="bot" else "Press Start to join"
 summary.get_node("Ride").text=RIDES[ride_index]+" · "+str(card.get("build","balanced")).capitalize() if kind!="open" else "Or choose NPC"
 var portrait: TextureRect=buttons[index].get_node("Content/Portrait")
 portrait.visible=kind!="open"
 if kind!="open": portraits.request(portrait,look)

 buttons[index].tooltip_text="Choose participant, wardrobe, ride and handling"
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
 var type:=_choice(fields,"Participant","Type",["Human · Controller joined"] if card.type=="human" else ["NPC","Open · Waiting for controller"],0 if card.type in ["human","bot"] else 1)
 type.disabled=card.type=="human"
 var difficulty:=_choice(fields,"NPC difficulty","Difficulty",["Easy","Normal","Hard"],DIFFICULTIES.find(card.get("difficulty","normal")))
 difficulty.disabled=card.type!="bot"
 type.item_selected.connect(func(selection): difficulty.disabled=selection==1)
 var vehicle:=_choice(fields,"Ride","Ride",RIDES,VEHICLES.find(card.get("vehicle","bike")))
 var tuning:=_choice(fields,"Handling","Handling",HANDLING,BUILDS.find(card.get("build","balanced")))
 var appearance:=Button.new()
 appearance.name="Wardrobe"
 appearance.text="Wardrobe · %s · %s" % [str(look.outfit).capitalize(),str(look.hair).capitalize()]
 appearance.custom_minimum_size.y=48*dp
 fields.add_child(appearance)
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
  if card.type!="human": edited.type="bot" if type.selected==0 else "open"
  edited.vehicle=VEHICLES[vehicle.selected]
  edited.build=BUILDS[tuning.selected]
  edited.difficulty=DIFFICULTIES[difficulty.selected]
  edited.appearance=PLAYER.normalize(look)
  edited.appearance_edited=true
  var live_matches: Array=cards.filter(func(c): return c.id==card.id)
  if not live_matches.is_empty():
   var live_index:=cards.find(live_matches[0])
   cards[live_index]=edited
   _render_card(live_index)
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
