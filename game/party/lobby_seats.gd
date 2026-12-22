extends Node
# Independent controller editing lives on each crew card, without changing the
# shared GUI focus. Only the paired controller can change its own draft.
var cards: RefCounted
var hands: Control
var drafts: Dictionary={}
var fields: Dictionary={}
var _axis_latches: Dictionary={}
var name_carets: Dictionary={}
var ready_seats: Dictionary={}
var _previous_ready: Dictionary={}
const LETTERS := " ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"

func setup(owner_cards: RefCounted):
 cards=owner_cards
 process_mode=Node.PROCESS_MODE_ALWAYS
 hands=load("res://party/lobby_hands.gd").new()
 hands.setup(self)
 cards.panel.add_child(hands)

func seat_for_device(device: int) -> int:
 var coop: Node=cards.party.main.get("coop")
 if not is_instance_valid(coop): return -1
 var own: Node=cards.party.main.me() if cards.party.main.has_method("me") else null
 var own_id: String=cards.party._id(own) if own else "1"
 var id: String=own_id if device==coop.host_device() else ""
 for member in coop.members:
  if int(member.device)==device and not member.get("disconnected",false):id="local%d" % int(member.index)
 if id=="":return -1
 for index in cards.cards.size():
  var card: Dictionary=cards.cards[index]
  if card.get("type","")=="human" and str(card.get("id",""))==id:return index
 return -1

func _input(event: InputEvent):
 if handle_input(event):get_viewport().set_input_as_handled()

func handle_input(event: InputEvent) -> bool:
 if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):return false
 if not is_instance_valid(cards.panel) or not cards.panel.is_visible_in_tree():return false
 var join_coop: Node=cards.party.main.get("coop")
 if is_instance_valid(join_coop) and join_coop.has_method("handle_join_input") and join_coop.handle_join_input(event):return true
 if is_instance_valid(cards.editor):
  var owner_device:=int(cards.panel.get_meta("editor_device",cards.party.main.coop.host_device()))
  return event.device!=owner_device
 if get_tree().get_first_node_in_group("controller_keyboard"):return false
 if event is InputEventJoypadMotion and absf(event.axis_value)<.3:_axis_latches.erase(Vector2i(event.device,event.axis))
 var index:=seat_for_device(event.device)
 if index<0:
  # Unpaired pads can explicitly join, but cannot press the host's focused UI.
  var coop: Node=cards.party.main.get("coop")
  if is_instance_valid(coop) and coop.has_method("_input"):coop._input(event)
  return hands.handle_input(event)
 var is_host: bool=event.device==cards.party.main.coop.host_device()
 if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_Y:
  if not drafts.has(index):begin_edit(index)
  else:finish_edit(index,true)
  return true
 if not drafts.has(index):
  if event is InputEventJoypadButton and event.pressed:
   # A guest only owns their rider. A cursor left over a carousel arrow,
   # or a layout change while another guest was editing, must not swallow A.
   if not is_host and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_START]:
    begin_edit(index);return true
   if is_host and event.button_index==JOY_BUTTON_START:
    var start: Button=cards.panel.find_child("StartParty",true,false)
    if start and not start.disabled:start.pressed.emit()
    return true
  return hands.handle_input(event)
 if event is InputEventJoypadButton and event.pressed:
  match event.button_index:
   JOY_BUTTON_DPAD_UP:navigate(index,true,-1)
   JOY_BUTTON_DPAD_DOWN:navigate(index,true,1)
   JOY_BUTTON_DPAD_LEFT:navigate(index,false,-1)
   JOY_BUTTON_DPAD_RIGHT:navigate(index,false,1)
   JOY_BUTTON_A:
    if name_carets.has(index):name_carets.erase(index)
    else:finish_edit(index,true)
   JOY_BUTTON_START:finish_edit(index,true)
   JOY_BUTTON_LEFT_SHOULDER:
    if name_carets.has(index):name_delete(index)
   JOY_BUTTON_RIGHT_SHOULDER:
    if name_carets.has(index):name_insert(index)
   JOY_BUTTON_B:finish_edit(index,false)
   JOY_BUTTON_X:
    if name_carets.has(index):name_carets.erase(index)
    else:name_carets[index]=0
  refresh_card(index)
 elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
  var key:=Vector2i(event.device,event.axis)
  if absf(event.axis_value)<.3:_axis_latches.erase(key)
  elif absf(event.axis_value)>.6 and not _axis_latches.has(key):
   _axis_latches[key]=true
   var direction:=1 if event.axis_value>0 else -1
   navigate(index,event.axis==JOY_AXIS_LEFT_Y,direction)
   refresh_card(index)
 # Includes releases: no shared A/B action may leak out of a private editor.
 return true

func navigate(index: int,vertical: bool,direction: int):
 if name_carets.has(index):
  var value:=str(cards.cards[index].get("name","Player %d" % (index+1)))
  if value.is_empty():value="A"
  var caret:=clampi(int(name_carets[index]),0,value.length()-1)
  if vertical:
   var at:=LETTERS.find(value[caret])
   value=value.substr(0,caret)+LETTERS[posmod(at+direction,LETTERS.length())]+value.substr(caret+1)
   cards.cards[index].name=value;cards.cards[index].name_edited=true
  else:name_carets[index]=posmod(caret+direction,value.length())
  cards._render_card(index)
 elif vertical:fields[index]=posmod(int(fields[index])+direction,field_count())
 else:step(index,direction)

func name_delete(index: int):
 var value:=str(cards.cards[index].get("name",""))
 if value.length()<=1:return
 var caret:=clampi(int(name_carets[index]),0,value.length()-1)
 cards.cards[index].name=value.substr(0,caret)+value.substr(caret+1)
 name_carets[index]=mini(caret,value.length()-2);cards.cards[index].name_edited=true

func name_insert(index: int):
 var value:=str(cards.cards[index].get("name",""))
 if value.length()>=18:return
 var caret:=clampi(int(name_carets[index])+1,0,value.length())
 cards.cards[index].name=value.substr(0,caret)+"A"+value.substr(caret)
 name_carets[index]=caret;cards.cards[index].name_edited=true

func field_keys() -> Array:
 return ["costume","head","vehicle","build","skin_tone","hair","hair_colour"] if cards.panel.get_meta("racing_format",false) else ["costume","head","build","skin_tone","hair","hair_colour"]

func field_count() -> int:return field_keys().size()

func begin_edit(index: int):
 if drafts.has(index):return
 var id:=str(cards.cards[index].get("id",""))
 _previous_ready[index]=ready_seats.get(id,false);ready_seats[id]=false
 drafts[index]=cards.cards[index].duplicate(true);fields[index]=0
 refresh_card(index)

func finish_edit(index: int, apply: bool):
 if not drafts.has(index):return
 if str(cards.cards[index].get("id",""))==str(drafts[index].get("id","")):
  if apply:
   cards.save_card(index);ready_seats[str(cards.cards[index].get("id",""))]=true
  else:
   cards.cards[index]=drafts[index]
   ready_seats[str(cards.cards[index].get("id",""))]=_previous_ready.get(index,false)
 drafts.erase(index);fields.erase(index);name_carets.erase(index);_previous_ready.erase(index)
 cards.refresh()

func step(index: int,direction: int):
 var card: Dictionary=cards.cards[index]
 var look: Dictionary=cards.PLAYER.normalize(card.get("appearance",{}))
 if not look.has("gear"):look.gear={}
 var field:=posmod(int(fields.get(index,0)),field_count())
 var key: String=field_keys()[field]
 if key=="vehicle":
  card.vehicle=cards.VEHICLES[posmod(cards.VEHICLES.find(card.get("vehicle","bike"))+direction,cards.VEHICLES.size())]
 elif key=="costume":
  var choices: Array=[{"id":"","name":"Casual","outfit":"casual","hat":""}]
  choices.append_array(cards.GEAR.PARTY_ITEMS.filter(func(item):return item.slot=="costume"))
  var selected:=0
  for at in choices.size():
   if choices[at].id==cards.GEAR.equipped(look,"costume"):selected=at
  var choice: Dictionary=choices[posmod(selected+direction,choices.size())]
  look.gear.erase("costume");look.gear.erase("head");look.outfit=choice.outfit
  if choice.id!="":look.gear.costume=choice.id
  if choice.hat!="":look.gear.head=choice.hat
 elif key=="head":
  var choices: Array=[{"id":"","name":"No hat"}]
  for item in cards.GEAR.items().values():
   if item.get("slot","")=="head" and str(item.id).begins_with("party_hat_"):choices.append(item)
  var selected:=0
  for at in choices.size():
   if choices[at].id==cards.GEAR.equipped(look,"head"):selected=at
  var choice: Dictionary=choices[posmod(selected+direction,choices.size())]
  look.gear.erase("head")
  if choice.id!="":look.gear.head=choice.id
 else:
  var options: Array=["male","female"] if key=="build" else cards.PLAYER.ids("hair") if key=="hair" else range(cards.PLAYER.wardrobe().skin_tones.size() if key=="skin_tone" else cards.PLAYER.wardrobe().hair_colours.size())
  look[key]=options[posmod(options.find(look[key])+direction,options.size())]
  look=cards.PLAYER.normalize(look)
 card.appearance=look;card.appearance_edited=true
 cards._render_card(index)

func refresh_card(index: int):
 if index>=cards.buttons.size():return
 var button: Button=cards.buttons[index]
 var summary: Node=button.get_node("Content/Summary")
 var label: Label=summary.get_node_or_null("SeatControls")
 if label==null:
  label=Label.new();label.name="SeatControls";label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  label.mouse_filter=Control.MOUSE_FILTER_IGNORE
  label.add_theme_font_size_override("font_size",roundi(13*cards.dp));label.add_theme_constant_override("line_spacing",roundi(-4*cards.dp));summary.add_child(label)
 var card: Dictionary=cards.cards[index]
 if drafts.has(index) and str(card.get("id",""))!=str(drafts[index].get("id","")):
  drafts.erase(index);fields.erase(index);name_carets.erase(index)
 var editing: bool=drafts.has(index)
 var own: Node=cards.party.main.me() if cards.party.main.has_method("me") else null
 var own_id: String=cards.party._id(own) if own else "1"
 var local_human: bool=card.get("type","")=="human" and (str(card.get("id",""))==own_id or str(card.get("id","")).begins_with("local"))
 label.visible=local_human and (editing or cards.party.main.coop.host_device()>=0 or str(card.get("id","")).begins_with("local"))
 if editing:
  var field:=posmod(int(fields[index]),field_count())
  var look: Dictionary=card.get("appearance",{})
  var key: String=field_keys()[field]
  var value: String=""
  match key:
   "costume","head":value=str(cards.GEAR.item(cards.GEAR.equipped(look,key)).get("name","Casual" if key=="costume" else "No hat"))
   "vehicle":value=cards.RIDES[maxi(0,cards.VEHICLES.find(card.get("vehicle","bike")))]
   "build":value="Male" if look.get("build","male")=="male" else "Female"
   "skin_tone":value=cards.PLAYER.wardrobe().skin_tones[int(look.get(key,0))].display
   "hair_colour":value=cards.PLAYER.wardrobe().hair_colours[int(look.get(key,0))].display
   "hair":
    for entry in cards.PLAYER.wardrobe().hair:
     if entry.id==look.get("hair",""):value=entry.display
  label.text="‹ %s: %s ›" % [{"costume":"Costume","head":"Hat","vehicle":"Wheels","build":"Body type","skin_tone":"Skin tone","hair":"Hair","hair_colour":"Hair color"}[key],value]
  label.add_theme_color_override("font_color",Color("f4ce89"))
 else:
  var host: bool=index==seat_for_device(cards.party.main.coop.host_device())
  var what:="rider and wheels" if cards.panel.get_meta("racing_format",false) else "your rider"
  label.text=("Y" if host else "A / Y")+" · Customize "+what
  if ready_seats.get(str(card.get("id","")),false):label.text="Y · Change "+what
  label.add_theme_color_override("font_color",Color("e9d2ac"))
 if editing and name_carets.has(index):
  var value:=str(card.get("name",""))
  var caret:=clampi(int(name_carets[index]),0,maxi(0,value.length()-1))
  label.text="Name: %s[%s]%s" % [value.substr(0,caret),value.substr(caret,1),value.substr(caret+1)]
 _edit_help(index,label,editing)
 if cards.panel.get_meta("racing_format",false):button.custom_minimum_size.y=cards.card_height*cards.dp
 else:button.custom_minimum_size.y=(176 if editing else 124)*cards.dp
 cards._render_badge(index)
 button.add_theme_stylebox_override("normal",cards._card_style(index,str(card.get("type","open"))))

# Racing cards keep a fixed height: while editing, the perk line becomes the
# private help so the value line never pushes content off the card.
func _edit_help(index: int,label: Label,editing: bool):
 var help:="↑↓ letter · ←→ move · LB − · RB + · A done" if name_carets.has(index) else "↑↓ field · A ready · X name · B undo"
 var racing: bool=cards.panel.get_meta("racing_format",false)
 if editing and not racing:label.text+="\n"+help
 if not racing or not editing:return
 var perk: Label=cards.buttons[index].get_node("Content/Summary/Garage/StatsColumn/WheelsStats")
 perk.text=help;perk.add_theme_color_override("font_color",Color("f4ce89"))

func pending() -> bool:return not drafts.is_empty()
