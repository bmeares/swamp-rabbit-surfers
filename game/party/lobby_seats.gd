extends Node
# Independent controller editing lives on each crew card, without changing the
# shared GUI focus. Only the paired controller can change its own draft.
var cards: RefCounted
var drafts: Dictionary={}
var fields: Dictionary={}
var _axis_latches: Dictionary={}

func setup(owner_cards: RefCounted):
 cards=owner_cards
 process_mode=Node.PROCESS_MODE_ALWAYS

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
 if not is_instance_valid(cards.panel) or not cards.panel.is_visible_in_tree() or is_instance_valid(cards.editor):return false
 if get_tree().get_first_node_in_group("controller_keyboard"):return false
 var index:=seat_for_device(event.device)
 if index<0:return false # Start remains the explicit join/reconnect action.
 if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_Y:
  if not drafts.has(index):begin_edit(index)
  else:finish_edit(index,true)
  return true
 if not drafts.has(index):return false
 if event is InputEventJoypadButton and event.pressed:
  match event.button_index:
   JOY_BUTTON_DPAD_UP:fields[index]=posmod(int(fields[index])-1,field_count())
   JOY_BUTTON_DPAD_DOWN:fields[index]=posmod(int(fields[index])+1,field_count())
   JOY_BUTTON_DPAD_LEFT:step(index,-1)
   JOY_BUTTON_DPAD_RIGHT:step(index,1)
   JOY_BUTTON_A, JOY_BUTTON_START:finish_edit(index,true)
   JOY_BUTTON_B:finish_edit(index,false)
   JOY_BUTTON_X:
    finish_edit(index,true);cards.edit(index)
  refresh_card(index)
 elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
  var key:=Vector2i(event.device,event.axis)
  if absf(event.axis_value)<.3:_axis_latches.erase(key)
  elif absf(event.axis_value)>.6 and not _axis_latches.has(key):
   _axis_latches[key]=true
   var direction:=1 if event.axis_value>0 else -1
   if event.axis==JOY_AXIS_LEFT_Y:fields[index]=posmod(int(fields[index])+direction,field_count())
   else:step(index,direction)
   refresh_card(index)
 # Includes releases: no shared A/B action may leak out of a private editor.
 return true

func field_count() -> int:return 3 if cards.panel.get_meta("racing_format",false) else 2

func begin_edit(index: int):
 drafts[index]=cards.cards[index].duplicate(true);fields[index]=0
 refresh_card(index)

func finish_edit(index: int, apply: bool):
 if not drafts.has(index):return
 if str(cards.cards[index].get("id",""))==str(drafts[index].get("id","")):
  if apply:cards.save_card(index)
  else:cards.cards[index]=drafts[index]
 drafts.erase(index);fields.erase(index)
 cards.refresh()

func step(index: int,direction: int):
 var card: Dictionary=cards.cards[index]
 var look: Dictionary=cards.PLAYER.normalize(card.get("appearance",{}))
 if not look.has("gear"):look.gear={}
 var field:=posmod(int(fields.get(index,0)),field_count())
 if field==2:
  card.vehicle=cards.VEHICLES[posmod(cards.VEHICLES.find(card.get("vehicle","bike"))+direction,cards.VEHICLES.size())]
 elif field==0:
  var choices: Array=[{"id":"","name":"Casual","outfit":"casual","hat":""}]
  choices.append_array(cards.GEAR.PARTY_ITEMS.filter(func(item):return item.slot=="costume"))
  var selected:=0
  for at in choices.size():
   if choices[at].id==cards.GEAR.equipped(look,"costume"):selected=at
  var choice: Dictionary=choices[posmod(selected+direction,choices.size())]
  look.gear.erase("costume");look.gear.erase("head");look.outfit=choice.outfit
  if choice.id!="":look.gear.costume=choice.id
  if choice.hat!="":look.gear.head=choice.hat
 else:
  var choices: Array=[{"id":"","name":"No hat"}]
  for item in cards.GEAR.items().values():
   if item.get("slot","")=="head" and str(item.id).begins_with("party_hat_"):choices.append(item)
  var selected:=0
  for at in choices.size():
   if choices[at].id==cards.GEAR.equipped(look,"head"):selected=at
  var choice: Dictionary=choices[posmod(selected+direction,choices.size())]
  look.gear.erase("head")
  if choice.id!="":look.gear.head=choice.id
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
  label.add_theme_font_size_override("font_size",roundi(13*cards.dp));summary.add_child(label)
 var card: Dictionary=cards.cards[index]
 if drafts.has(index) and str(card.get("id",""))!=str(drafts[index].get("id","")):
  drafts.erase(index);fields.erase(index)
 var editing: bool=drafts.has(index)
 var own: Node=cards.party.main.me() if cards.party.main.has_method("me") else null
 var own_id: String=cards.party._id(own) if own else "1"
 var local_human: bool=card.get("type","")=="human" and (str(card.get("id",""))==own_id or str(card.get("id","")).begins_with("local"))
 label.visible=local_human
 if editing:
  var field:=posmod(int(fields[index]),field_count())
  var look: Dictionary=card.get("appearance",{})
  var value: String=str(cards.GEAR.item(cards.GEAR.equipped(look,"costume")).get("name","Casual")) if field==0 else str(cards.GEAR.item(cards.GEAR.equipped(look,"head")).get("name","No hat")) if field==1 else cards.RIDES[maxi(0,cards.VEHICLES.find(card.get("vehicle","bike")))]
  label.text="‹ %s: %s ›\nA ready · B undo · X name" % [["Costume","Hat","Wheels"][field],value]
  label.add_theme_color_override("font_color",Color("f4ce89"))
 else:
  label.text="Y · Customize your rider"
  label.add_theme_color_override("font_color",Color("b6cabd"))
 button.custom_minimum_size.y=(136 if editing else 102)*cards.dp

func pending() -> bool:return not drafts.is_empty()
