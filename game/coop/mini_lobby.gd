extends VBoxContainer
# Co-op staging stays on the title. Nothing loads until a game is selected.
var menus: Node
var coop: Node
var roster: VBoxContainer
var signature:=""
var cards: RefCounted
var hands: Control
var drafts: Dictionary={}
func setup(owner_menus: Node):
 menus=owner_menus;coop=menus.main.local_coop()
 name="CoopMiniLobby";process_mode=Node.PROCESS_MODE_ALWAYS
 cards=load("res://coop/lobby_pointer_cards.gd").new()
 cards.session.main=menus.main
 cards.panel=menus.title_ui.get_node("ModeChoice")
 cards.panel.set_meta("coop_lobby",self)
 hands=load("res://coop/lobby_hands.gd").new();hands.setup(self);cards.panel.add_child(hands)
 add_theme_constant_override("separation",8)
 var note:=Label.new();note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 note.text="Up to 12 players. Controllers already connected to your PC are assigned here: press Start on each extra controller, choose Guest or a saved rider, then pick a wardrobe. Choose a game below when everyone is ready."
 add_child(note)
 roster=VBoxContainer.new();roster.name="CoopRoster";add_child(roster)
 var add:=Button.new();add.name="PairControllers";add.text="Add players / pair connected controllers"
 add.pressed.connect(func():coop.open_join(menus.title_ui.get_node("ModeChoice")))
 add_child(add)
 refresh()
func _process(_delta: float):
 var next:=str(coop.host_device())+str(coop.members.map(func(member):return [member.index,member.device,member.slot,member.get("disconnected",false)]))
 if next!=signature:signature=next;refresh()
func refresh():
 cards.buttons.clear();cards.cards.clear()
 for node in roster.get_children():roster.remove_child(node);node.queue_free()
 var host:=HBoxContainer.new();roster.add_child(host)
 var title:=Label.new();title.text="P1 · Keyboard / mouse"+(" + controller" if coop.host_device()>=0 else " · first controller used also belongs to P1");title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;host.add_child(title)
 var wardrobe:=Button.new();wardrobe.name="HostWardrobe";wardrobe.text="Wardrobe";host.add_child(wardrobe);wardrobe.pressed.connect(menus.open_coop_host_wardrobe)
 cards.buttons.append(wardrobe);cards.cards.append({"type":"human","id":"1"})
 for member in coop.members:
  var row:=HBoxContainer.new();roster.add_child(row)
  var label:=Label.new();label.text="P%d · %s%s" % [member.index,"Guest" if member.slot==0 else "Saved rider %d" % member.slot," · Disconnected: press Start to reconnect" if member.get("disconnected",false) else " · Controller connected"]
  label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.modulate=coop.COLORS[member.index-1];row.add_child(label)
  var edit:=Button.new();edit.name="Wardrobe%d" % member.index;edit.text="Wardrobe";edit.disabled=member.get("disconnected",false);row.add_child(edit)
  var index: int=member.index;edit.pressed.connect(func():coop.edit_member_look(index))
  cards.buttons.append(edit);cards.cards.append({"type":"human","id":"local%d" % index})
 var count:=Label.new();count.name="CoopPlayerCount";count.text="%d / %d players ready to load" % [coop.members.size()+1,coop.max_players()];roster.add_child(count)

func seat_for_device(device: int) -> int:
 if device==coop.host_device():return 0
 for index in coop.members.size():
  if coop.members[index].device==device and not coop.members[index].get("disconnected",false):return index+1
 return -1

func begin_edit(index: int):
 if index==0:menus.open_coop_host_wardrobe()
 elif index>0 and index<=coop.members.size():coop.edit_member_look(int(coop.members[index-1].index))

func handle_input(event: InputEvent) -> bool:
 if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_Y,JOY_BUTTON_START]:
  var index:=seat_for_device(event.device)
  if index>=0:begin_edit(index)
  return true
 return hands.handle_input(event)
