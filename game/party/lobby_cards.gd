extends RefCounted
# Session-only participant choices. No wardrobe/profile or story-save writes.
const SEATS=preload("res://coop/seat_limits.gd")
const PROFILES=preload("res://party/profiles.gd")
const GEAR=preload("res://player/gear_visuals.gd")
const PLAYER = preload("res://player/player.gd")
const VEHICLES := ["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx","cart"]
const RIDES := ["Bike","E-bike","Skates","Scooter","Cargo bike","Trishaw","Longboard","BMX","Soapbox cart"]
const BUILDS := ["balanced","nimble","cruiser"]
const DIFFICULTIES := ["easy","normal","hard"]
const CARD_TAB := 6.0 # player-colour ownership tab on the card's left edge
const RACING_CARD_HEIGHT := 166.0
const ROOMY_SCALE := 1.25 # taller cards switch the stat bars to their large size
const PAPER := Color("f6efdc")
const INK := Color("132b2c")
const READY_COLOR := Color("79ddc4")
const CHOOSING_COLOR := Color("f4ce76")
const PERK_LINES:=2
var party: Node
var panel: Control
var lobby: Control
var margin: Control
var grid: GridContainer
var cards: Array = []
var buttons: Array[Button] = []
var dp := 1.0
var portraits: Node
var vehicle_previews: Node
var editor: Control
var _editing := -1
var wardrobe: Control
var _old_back: Callable
var cpu_toggle: Button
var roster_note: Label
var toolbar: GridContainer
var rng:=RandomNumberGenerator.new()
var _saved_profiles: Dictionary={}
var _advertised:=false
var seat_controls: Node
var card_height := RACING_CARD_HEIGHT # set by racing_lobby.fit for taller screens
var _badge_styles: Dictionary={}
var _card_styles: Dictionary={}
var layout_changed:=Callable() # racing_lobby resizes cards when the visible rows change

func _init(p: Node, root_panel: Control, body: Control, root_margin: Control, parent: Control, density: float):
 party=p
 panel=root_panel
 lobby=body
 margin=root_margin
 dp=density
 rng.randomize()
 _saved_profiles=PROFILES.read_saved()
 toolbar=GridContainer.new()
 toolbar.columns=4 if panel.size.x/dp>=640 else 2
 toolbar.name="CPUControls"
 toolbar.add_theme_constant_override("h_separation",roundi(8*dp))
 toolbar.add_theme_constant_override("v_separation",roundi(8*dp))
 var heading:=Label.new()
 heading.name="CrewHeading"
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
 for action in ["Add CPU"]:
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
 vehicle_previews=load("res://party/vehicle_preview.gd").new()
 vehicle_previews.process_mode=Node.PROCESS_MODE_ALWAYS
 panel.add_child(vehicle_previews)
 for index in SEATS.MAX_PLAYERS:_build_card(index)
 var prior: Array=party._last_config.get("participants",[])
 cards=prior.duplicate(true)
 seat_controls=load("res://party/lobby_seats.gd").new()
 seat_controls.setup(self)
 panel.add_child(seat_controls)
 refresh()
 if party._last_config.is_empty() and party._authority():
  var added:=0
  for index in cards.size():
   if cards[index].get("type","")=="open" and added<1:
    cards[index]=random_cpu(index)
    cards[index].difficulty="normal"
    added+=1
  refresh()

func _label(node_name: String,pixels: int,color: Color,wrap:=false) -> Label:
 var label:=Label.new();label.name=node_name;label.mouse_filter=Control.MOUSE_FILTER_IGNORE
 label.add_theme_font_size_override("font_size",roundi(pixels*dp));label.add_theme_color_override("font_color",color)
 if wrap:label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 else:label.clip_text=true;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
 return label

func _build_card(index: int):
 var button:=Button.new();button.name="Participant%d" % (index+1)
 button.custom_minimum_size=Vector2(0,78*dp);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 button.alignment=HORIZONTAL_ALIGNMENT_LEFT;button.clip_contents=true
 button.pressed.connect(func():
  var controls: Node=party.get_node_or_null("/root/ControllerUI")
  if controls and controls.pad_active and is_instance_valid(seat_controls) and cards[index].get("type","")=="human":
   var own_index: int=seat_controls.seat_for_device(party.main.coop.host_device())
   if own_index>=0:seat_controls.begin_edit(own_index)
  else:edit(index))
 grid.add_child(button);buttons.append(button)
 var content:=HBoxContainer.new();content.name="Content";content.mouse_filter=Control.MOUSE_FILTER_IGNORE
 button.add_child(content);content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 content.offset_left=CARD_TAB*dp+8*dp;content.offset_right=-10*dp;content.offset_top=7*dp;content.offset_bottom=-7*dp
 content.add_theme_constant_override("separation",roundi(8*dp))
 var portrait:=TextureRect.new();portrait.name="Portrait";portrait.custom_minimum_size=Vector2(56,96)*dp
 portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE;content.add_child(portrait)
 var summary:=VBoxContainer.new();summary.name="Summary";summary.mouse_filter=Control.MOUSE_FILTER_IGNORE
 summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL;summary.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 summary.add_theme_constant_override("separation",roundi(2*dp));content.add_child(summary)
 var title:=_label("Name",18,party.COLORS[index]);title.theme_type_variation="Heading";summary.add_child(title)
 title.add_theme_constant_override("outline_size",0)
 summary.add_child(_label("Ride",14,Color("dfd2bd")))
 summary.add_child(_build_garage(index))
 var badge:=_label("Badge",13,PAPER);badge.clip_text=false;badge.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING;button.add_child(badge)
 badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT);badge.grow_horizontal=Control.GROW_DIRECTION_BEGIN
 badge.offset_right=-8*dp;badge.offset_top=7*dp

# Racing-only: the actual model carousel beside comparable stats and a perk line.
func _build_garage(index: int) -> Control:
 var garage:=HBoxContainer.new();garage.name="Garage";garage.mouse_filter=Control.MOUSE_FILTER_IGNORE
 garage.add_theme_constant_override("separation",roundi(8*dp))
 var column:=VBoxContainer.new();column.name="WheelsColumn";column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 column.size_flags_stretch_ratio=1.05;column.mouse_filter=Control.MOUSE_FILTER_IGNORE
 column.add_theme_constant_override("separation",0);garage.add_child(column)
 var wheel_row:=HBoxContainer.new();wheel_row.name="WheelsRow";wheel_row.add_theme_constant_override("separation",roundi(2*dp));column.add_child(wheel_row)
 for direction in [-1,1]:
  var arrow:=Button.new();arrow.name="PreviousRide" if direction<0 else "NextRide"
  arrow.text="‹" if direction<0 else "›";arrow.custom_minimum_size=Vector2(30,44)*dp
  arrow.tooltip_text="Previous vehicle" if direction<0 else "Next vehicle"
  arrow.pressed.connect(func():cycle_ride(index,direction))
  wheel_row.add_child(arrow)
 var wheels:=TextureRect.new();wheels.name="WheelsPreview";wheels.custom_minimum_size=Vector2(0,62)*dp
 wheels.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;wheels.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 wheels.mouse_filter=Control.MOUSE_FILTER_IGNORE;wheels.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 wheel_row.add_child(wheels);wheel_row.move_child(wheels,1)
 var ride_name:=_label("VehicleName",15,PAPER);ride_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;column.add_child(ride_name)
 var stats_column:=VBoxContainer.new();stats_column.name="StatsColumn";stats_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 stats_column.mouse_filter=Control.MOUSE_FILTER_IGNORE;stats_column.add_theme_constant_override("separation",roundi(3*dp));garage.add_child(stats_column)
 var bars: Control=load("res://party/vehicle_stats.gd").new();stats_column.add_child(bars);bars.setup("bike",dp,true)
 var perk:=_label("WheelsStats",13,Color("b9d3c6"),true);perk.add_theme_constant_override("line_spacing",roundi(-5*dp));stats_column.add_child(perk)
 # Two lines at most so every card keeps its own hint row; the tooltip has the rest.
 perk.max_lines_visible=PERK_LINES
 return garage

func _badge(index: int,text: String,color: Color,filled: bool):
 var badge: Label=buttons[index].get_node("Badge")
 badge.text=text;badge.visible=text!=""
 badge.add_theme_color_override("font_color",INK if filled else color)
 var key:="%s%s" % [color.to_html(),filled]
 if not _badge_styles.has(key):
  var style:=StyleBoxFlat.new();style.bg_color=color if filled else Color(color,.12);style.border_color=color
  style.set_border_width_all(0 if filled else 1);style.set_corner_radius_all(roundi(9*dp))
  style.content_margin_left=8*dp;style.content_margin_right=8*dp;style.content_margin_top=1*dp;style.content_margin_bottom=1*dp
  _badge_styles[key]=style
 badge.add_theme_stylebox_override("normal",_badge_styles[key])

func device_name(index: int) -> String:
 var card: Dictionary=cards[index]
 var id:=str(card.get("id",""))
 var coop: Node=party.main.get("coop")
 if id.is_valid_int() and id!=_own_id():return "Online"
 if id.begins_with("local"):return "Controller"
 if coop and coop.host_device()>=0:return "Controller"
 return "Touch" if load("res://ui/input_prompts.gd").device()=="touch" else "Keyboard"

func _own_id() -> String:
 var own: Node=party.main.me() if party.main.has_method("me") else null
 return party._id(own) if own else "1"

func _humans() -> Array:
 var humans:=[]
 var riders: Dictionary=party._riders()
 for id in riders:
  var rider: Node=riders[id]
  if rider.get_meta("party_bot",false): continue
  var net:=party.get_node_or_null("/root/Net")
  var rider_name: String=str(net.names.get(int(str(id)),"Player %d" % (humans.size()+1))) if net and net.online() else "Player %d" % (humans.size()+1)
  var key: String="local%d" % int(rider.coop_index) if int(rider.get("coop_index")) in range(2,SEATS.MAX_PLAYERS+1) else "1"
  var local: bool=party.main.has_method("local_riders") and rider in party.main.local_riders()
  var profile: Dictionary=_saved_profiles.get(key,{}) if local else {}
  var chosen: String=PROFILES.clean(rider.get_meta("party_name",profile.get("name",rider_name)),rider_name)
  var look: Dictionary=rider.get_meta("party_look",profile.get("appearance",rider.get("appearance") if rider.get("appearance") is Dictionary else {}))
  humans.append({"id":str(id),"appearance":look,"name":chosen})
 if humans.is_empty():
  var save: Dictionary=party.main.get("save") if party.main.get("save") is Dictionary else {}
  var profile: Dictionary=_saved_profiles.get("1",{})
  humans.append({"id":"1","appearance":profile.get("appearance",PLAYER.saved_look(save)),"name":PROFILES.clean(profile.get("name",""),"Player 1")})
  var coop: Node=party.main.get("coop")
  if coop and coop.get("members") is Array:
   for member in coop.members:
    humans.append({"id":"local%d" % int(member.index),"appearance":_saved_profiles.get("local%d" % int(member.index),{}).get("appearance",member.get("appearance",{})),"name":PROFILES.clean(_saved_profiles.get("local%d" % int(member.index),{}).get("name",""),"Player %d" % int(member.index))})
 return humans.slice(0,SEATS.MAX_PLAYERS)

func refresh():
 if not is_instance_valid(panel): return
 if not _advertised and not party._authority() and not party.active() and party.main.has_method("me"):
  var own: Node=party.main.me()
  var profile: Dictionary=_saved_profiles.get("1",{})
  if own and not profile.is_empty(): _advertised=party.set_profile(party._id(own),str(profile.get("name","")),profile.get("appearance",{}))
 var humans:=_humans()
 while cards.size()<SEATS.MAX_PLAYERS: cards.append(_default_card(cards.size()))
 cards=cards.slice(0,SEATS.MAX_PLAYERS)
 var human_ids:=humans.map(func(human): return human.id)
 for index in SEATS.MAX_PLAYERS:
  if cards[index].get("type","")=="human" and cards[index].get("id","") not in human_ids: cards[index]=_default_card(index)
 for human in humans:
  var position: int=-1
  for index in SEATS.MAX_PLAYERS:
   if cards[index].get("type","")=="human" and cards[index].get("id","")==human.id: position=index; break
  if position<0:
   # A joining friend takes the first available seat, replacing a CPU there.
   # Otherwise the default CPU leaves P2 at the end of a full controller crew.
   for index in SEATS.MAX_PLAYERS:
    if cards[index].get("type","")!="human": position=index; break
  if position<0: continue
  var card: Dictionary=cards[position]
  var joined: bool=card.get("type","")!="human"
  card.type="human"
  card.id=human.id
  if joined:
   card.erase("name_edited")
   var profile: Dictionary=_saved_profiles.get(str(human.id),{})
   card.vehicle=profile.get("vehicle",party._last_config.get("vehicle","bike"))
   card.build=profile.get("build",party._last_config.get("build","balanced"))
  if not card.get("name_edited",false): card.name=human.name
  if joined or not card.get("appearance_edited",false):
   card.appearance=PLAYER.normalize(human.appearance)
   card.appearance_edited=false
 for index in SEATS.MAX_PLAYERS:
  if cards[index].get("type","")=="bot": cards[index].id="bot%d" % (index+1)
  _render_card(index)
 var cpu_count:=cards.filter(func(card): return card.get("type","")=="bot").size()
 cpu_toggle.set_pressed_no_signal(cpu_count>0)
 cpu_toggle.text="Remove CPUs" if cpu_count>0 else "Add opponent"
 cpu_toggle.disabled=humans.size()>=SEATS.MAX_PLAYERS or not party._authority()
 roster_note.text="%d player%s · %d CPU%s · Select a rider for %s" % [humans.size(),"" if humans.size()==1 else "s",cpu_count,"" if cpu_count==1 else "s","name, look and wheels" if panel.get_meta("racing_format",false) else "name and costume"]
 roster_note.visible=not panel.get_meta("racing_format",false)
 var full:=humans.size()+cpu_count>=SEATS.MAX_PLAYERS
 panel.find_child("AddCPU",true,false).disabled=full or not party._authority()
 var shown_open:=false
 for index in cards.size():
  var open: bool=cards[index].get("type","")=="open"
  # At six or more riders, the join hint above the grid advertises spare seats
  # without adding a mostly empty row to an already full-height lobby.
  buttons[index].visible=not open or (not shown_open and humans.size()+cpu_count<6)
  if open: shown_open=true
 if layout_changed.is_valid():layout_changed.call()

func _default_card(index: int) -> Dictionary:
 return {"type":"open","id":"seat%d" % (index+1),"vehicle":party._last_config.get("vehicle","bike"),"build":party._last_config.get("build","balanced"),"difficulty":"normal","appearance":PLAYER.normalize({})}

func random_cpu(index: int) -> Dictionary:
 var key: String="bot%d" % (index+1)
 var profile: Dictionary=_saved_profiles.get(key,{})
 if not profile.is_empty():
  return {"type":"bot","name":PROFILES.clean(profile.get("name",""),load("res://party/party_bots.gd").NAMES[index]),"id":key,"vehicle":"bike","build":"balanced","difficulty":"normal","appearance":PLAYER.normalize(profile.get("appearance",{}))}
 var body: String=["male","female"][rng.randi_range(0,1)]
 var looks:=PLAYER.wardrobe()
 var look:=PLAYER.normalize({"build":body,"outfit":PLAYER.ids("outfits").pick_random(),"hair":PLAYER.ids("hair").pick_random(),"face":PLAYER.ids("faces",body).pick_random(),"skin_tone":rng.randi_range(0,maxi(0,looks.get("skin_tones",[]).size()-1)),"hair_colour":rng.randi_range(0,maxi(0,looks.get("hair_colours",[]).size()-1)),"helmet_colour":rng.randi_range(0,PLAYER.HELMET_COLOURS.size()-1)})
 if not look.has("gear"): look.gear={}
 var costume: Dictionary=GEAR.PARTY_ITEMS.filter(func(entry): return entry.slot=="costume").pick_random()
 look.gear.costume=costume.id;look.gear.head=costume.hat;look.outfit=costume.outfit
 return {"type":"bot","name":load("res://party/party_bots.gd").NAMES[index],"id":"bot%d" % (index+1),"vehicle":"bike","build":"balanced","difficulty":"normal","appearance":PLAYER.normalize(look)}

func _render_card(index: int):
 var card: Dictionary=cards[index]
 var kind: String=card.get("type","open")
 var look: Dictionary=PLAYER.normalize(card.get("appearance",{}))
 var name: String=PROFILES.clean(card.get("name",""),"Player %d" % (index+1) if kind=="human" else load("res://party/party_bots.gd").NAMES[index] if kind=="bot" else "Open")
 var own: Node=party.main.me() if party.main.has_method("me") else null
 var own_id: String=_own_id()
 var remote_human: bool=kind=="human" and str(card.get("id","")).is_valid_int() and str(card.id)!=own_id
 buttons[index].disabled=remote_human or (not party._authority() and (own==null or str(card.get("id",""))!=own_id))
 buttons[index].text=""
 var racing: bool=panel.get_meta("racing_format",false)
 var summary: Node=buttons[index].get_node("Content/Summary")
 summary.get_node("Name").text=("" if name.begins_with("Player ") else "P%d  " % (index+1))+name if kind!="open" else "Open seat"
 var costume: Dictionary=GEAR.item(GEAR.equipped(look,"costume"))
 var ride: Label=summary.get_node("Ride")
 ride.text=_team_name(card)+str(costume.get("name","Casual")) if kind!="open" else "Press Start on a controller to join, or select to add a CPU"
 ride.visible=not racing or kind=="open"
 ride.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART if kind=="open" else TextServer.AUTOWRAP_OFF
 ride.clip_text=kind!="open"
 ride.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING if kind=="open" else TextServer.OVERRUN_TRIM_ELLIPSIS
 _render_garage(index,racing and kind!="open")
 var portrait: TextureRect=buttons[index].get_node("Content/Portrait")
 portrait.visible=kind!="open"
 if kind!="open": portraits.request(portrait,look,true)
 portrait.custom_minimum_size=Vector2(56,96 if racing else 112)*dp*_scale()
 _render_badge(index)
 buttons[index].add_theme_stylebox_override("normal",_card_style(index,kind))
 buttons[index].tooltip_text="Choose your name, costume, hat and ride" if kind!="open" else "Open seat · Join with a controller or select to add a CPU"
 buttons[index].set_meta("participant",card)
 if is_instance_valid(seat_controls):seat_controls.refresh_card(index)

func _scale() -> float:return card_height/RACING_CARD_HEIGHT if panel.get_meta("racing_format",false) else 1.0

func _team_name(card: Dictionary) -> String:
 if not panel.get_meta("team_format",true):return ""
 var roster: Dictionary={}
 for entry in cards:
  if entry.get("type","") in ["human","bot"]: roster[str(entry.get("id",""))]={"bot":entry.type=="bot"}
 var assignments: Dictionary=load("res://party/greenville_cup.gd").assign(roster)
 return ("Blue" if int(assignments.get(str(card.get("id","")),0))==0 else "Gold")+" · "

func _render_garage(index: int,shown: bool):
 var garage: Control=buttons[index].get_node("Content/Summary/Garage")
 garage.visible=shown
 if not shown:return
 var vehicle:=str(cards[index].get("vehicle","bike"))
 var profile: Dictionary=load("res://party/vehicle_rules.gd").race_profile(vehicle)
 var wheels: TextureRect=garage.get_node("WheelsColumn/WheelsRow/WheelsPreview")
 wheels.custom_minimum_size.y=62*dp*_scale()
 vehicle_previews.request(wheels,vehicle)
 var stats: Control=garage.get_node("StatsColumn/VehicleStats");stats.compact=_scale()<ROOMY_SCALE;stats.set_vehicle(vehicle)
 # Compact bars drop the hop pips, so the count moves under the model.
 garage.get_node("WheelsColumn/VehicleName").text=str(profile.name)+("\n"+stats.hop_text(vehicle) if stats.compact else "")
 var perk: Label=garage.get_node("StatsColumn/WheelsStats")
 perk.text=str(profile.perk);perk.add_theme_color_override("font_color",Color("b9d3c6"))
 perk.tooltip_text=str(profile.perk)+"\n"+load("res://party/vehicle_picker.gd").stat_line(vehicle)
 for arrow in garage.get_node("WheelsColumn/WheelsRow").get_children():
  if arrow is Button:arrow.disabled=buttons[index].disabled

func _render_badge(index: int):
 var card: Dictionary=cards[index];var kind:=str(card.get("type","open"))
 if kind=="open":_badge(index,"",PAPER,false);return
 if kind=="bot":_badge(index,"CPU · "+str(card.get("difficulty","normal")).capitalize(),Color("a9bdc3"),false);return
 var id:=str(card.get("id",""))
 if is_instance_valid(seat_controls) and seat_controls.drafts.has(index) or _editing==index and is_instance_valid(editor):
  _badge(index,"Choosing…",CHOOSING_COLOR,false)
 elif is_instance_valid(seat_controls) and seat_controls.ready_seats.get(id,false):_badge(index,"Ready",READY_COLOR,true)
 else:_badge(index,device_name(index),Color("b6cabd"),false)

func _card_style(index: int,kind: String) -> StyleBoxFlat:
 var ready: bool=kind=="bot" or kind=="human" and is_instance_valid(seat_controls) and seat_controls.ready_seats.get(str(cards[index].get("id","")),false)
 var key:="%d%s%s" % [index,kind,ready]
 if not _card_styles.has(key):
  var style:=StyleBoxFlat.new()
  style.bg_color=Color("173c32") if kind=="human" else Color("1f3438") if kind=="bot" else Color("10201b")
  var tint: Color=party.COLORS[index] if kind!="open" else Color("315044")
  style.border_color=tint
  style.set_border_width_all(2 if ready and kind=="human" else 1)
  style.border_width_left=roundi(CARD_TAB*dp) if kind!="open" else 1
  style.set_corner_radius_all(roundi(10*dp))
  if kind=="open":style.border_color=Color(tint,.7)
  _card_styles[key]=style
 return _card_styles[key]

func cycle_ride(index: int,direction: int):
 if buttons[index].disabled or cards[index].get("type","")=="open":return
 var selected:=VEHICLES.find(str(cards[index].get("vehicle","bike")))
 cards[index].vehicle=VEHICLES[posmod(selected+direction,VEHICLES.size())]
 if not seat_controls.drafts.has(index):save_card(index)
 _render_card(index)

func save_card(index: int):
 var edited: Dictionary=cards[index]
 var own: Node=party.main.me() if party.main.has_method("me") else null
 var own_id: String=party._id(own) if own else "1"
 var id:=str(edited.get("id",""))
 var key: String=id if id.begins_with("local") or id.begins_with("bot") else "1" if id==own_id else ""
 if key=="":return
 var name: String=PROFILES.clean(edited.get("name",""),"Player %d" % (index+1))
 edited.name=name;edited.name_edited=true;edited.appearance_edited=true
 _saved_profiles[key]={"name":name,"appearance":edited.appearance,"vehicle":edited.get("vehicle","bike"),"build":edited.get("build","balanced")}
 PROFILES.save(key,name,edited.appearance,edited.get("vehicle","bike"),edited.get("build","balanced"))
 party.set_profile(id,name,edited.appearance)
 var actor: Node=party._riders().get(id)
 if actor:party.choose_loadout(actor,{"vehicle":edited.get("vehicle","bike"),"build":"balanced"})
 elif party._authority():party.loadouts[id]=party.normalized_config({"vehicle":edited.get("vehicle","bike"),"build":"balanced"})

func config() -> Array:
 return cards.map(func(card):
  var out: Dictionary=card.duplicate(true)
  out.erase("name_edited")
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
 choice.hide()
 var picker=load("res://party/lobby_choice.gd").new()
 row.add_child(picker);picker.setup(choice,dp)
 parent.add_child(row)
 return choice

func edit(index: int):
 if editor: return
 if seat_controls.pending():return
 var own: Node=party.main.me() if party.main.has_method("me") else null
 var own_id: String=party._id(own) if own else "1"
 if cards[index].get("type","")=="human" and str(cards[index].get("id","")).is_valid_int() and str(cards[index].id)!=own_id: return
 _editing=index
 panel.set_meta("editor_device",party.main.coop.host_device() if party.main.get("coop") else -1)
 var card: Dictionary=cards[index].duplicate(true)
 var look:=PLAYER.normalize(card.get("appearance",{}))
 if not look.has("gear"): look.gear={}
 _old_back=panel.get_meta("on_back");panel.set_meta("on_back",close_editor);lobby.hide()
 editor=VBoxContainer.new();editor.name="ParticipantEditor";editor.add_theme_constant_override("separation",roundi(10*dp));margin.add_child(editor)
 var heading:=Label.new();heading.text="Make it yours";heading.add_theme_font_size_override("font_size",roundi(26*dp));editor.add_child(heading)
 var scroll:=ScrollContainer.new();scroll.name="ParticipantScroll";scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.follow_focus=true;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;editor.add_child(scroll)
 var layout:=BoxContainer.new();layout.name="RiderColumns";layout.size_flags_horizontal=Control.SIZE_EXPAND_FILL;layout.add_theme_constant_override("separation",roundi(24*dp));scroll.add_child(layout)
 var portrait_column:=VBoxContainer.new();portrait_column.name="RiderPortrait";portrait_column.add_theme_constant_override("separation",roundi(8*dp));layout.add_child(portrait_column)
 var portrait_panel:=PanelContainer.new();portrait_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL;portrait_column.add_child(portrait_panel)
 var portrait_style:=StyleBoxFlat.new();portrait_style.bg_color=Color("224b40");portrait_style.border_color=party.COLORS[index];portrait_style.set_border_width_all(1);portrait_style.set_corner_radius_all(roundi(12*dp));portrait_panel.add_theme_stylebox_override("panel",portrait_style)
 var preview:=TextureRect.new();preview.name="PlayerPreview";preview.custom_minimum_size=Vector2(0,340*dp);preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;portrait_panel.add_child(preview)
 var preview_name:=Label.new();preview_name.text=PROFILES.clean(card.get("name",""),"Player %d" % (index+1));preview_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;preview_name.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;preview_name.add_theme_font_size_override("font_size",roundi(22*dp));portrait_column.add_child(preview_name)
 var fields:=VBoxContainer.new();fields.size_flags_horizontal=Control.SIZE_EXPAND_FILL;fields.add_theme_constant_override("separation",roundi(10*dp));layout.add_child(fields)
 var name_label:=Label.new();name_label.text="Player name · A to type on controller";name_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;fields.add_child(name_label)
 var name_input:=LineEdit.new();name_input.name="PlayerName";name_input.placeholder_text="Your name";name_input.max_length=18;name_input.custom_minimum_size.y=46*dp;name_input.text=PROFILES.clean(card.get("name",""),"Player %d" % (index+1) if card.type=="human" else load("res://party/party_bots.gd").NAMES[index]);fields.add_child(name_input)
 name_input.set_meta("controller_keyboard_title","Player name")
 name_input.text_changed.connect(func(value):preview_name.text=PROFILES.clean(value,"Player %d" % (index+1)))
 var costumes: Array=[{"id":"","name":"Casual","outfit":"casual","hat":""}];costumes.append_array(GEAR.PARTY_ITEMS.filter(func(entry): return entry.slot=="costume"))
 var selected:=0
 for i in costumes.size():
  if costumes[i].id==GEAR.equipped(look,"costume"): selected=i
 var costume:=_choice(fields,"Costume","CostumeChoice",costumes.map(func(entry): return entry.name),selected)
 var hats: Array=[{"id":"","name":"No hat"}]
 for entry in GEAR.items().values():
  if entry.get("slot","")=="head" and str(entry.id).begins_with("party_hat_"): hats.append(entry)
 selected=0
 for i in hats.size():
  if hats[i].id==GEAR.equipped(look,"head"): selected=i
 var hat:=_choice(fields,"Hat","HatChoice",hats.map(func(entry): return entry.name),selected)
 var refresh_preview:=func(): portraits.request(preview,look,true)
 var body:=_choice(fields,"Body type","BodyChoice",["Male","Female"],0 if look.build=="male" else 1)
 var skin_options: Array=PLAYER.wardrobe().skin_tones
 var skin:=_choice(fields,"Skin tone","SkinChoice",skin_options.map(func(entry):return entry.display),int(look.skin_tone))
 var hair_options: Array=PLAYER.wardrobe().hair
 var hair:=_choice(fields,"Hair","HairChoice",hair_options.map(func(entry):return entry.display),PLAYER.ids("hair").find(look.hair))
 var color_options: Array=PLAYER.wardrobe().hair_colours
 var hair_color:=_choice(fields,"Hair color","HairColorChoice",color_options.map(func(entry):return entry.display),int(look.hair_colour))
 body.item_selected.connect(func(choice):look.build="male" if choice==0 else "female";look.assign(PLAYER.normalize(look));refresh_preview.call())
 skin.item_selected.connect(func(choice):look.skin_tone=choice;refresh_preview.call())
 hair.item_selected.connect(func(choice):look.hair=hair_options[choice].id;refresh_preview.call())
 hair_color.item_selected.connect(func(choice):look.hair_colour=choice;refresh_preview.call())
 costume.item_selected.connect(func(choice):
  var entry: Dictionary=costumes[choice]
  look.gear.erase("costume");look.gear.erase("head")
  if entry.id!="": look.gear.costume=entry.id
  if entry.hat!="": look.gear.head=entry.hat
  look.outfit=entry.outfit
  for i in hats.size():
   if hats[i].id==entry.hat: hat.select(i);hat.item_selected.emit(i)
  refresh_preview.call())
 hat.item_selected.connect(func(choice):
  look.gear.erase("head")
  if hats[choice].id!="": look.gear.head=hats[choice].id
  refresh_preview.call())
 refresh_preview.call()
 var ride: Control
 if panel.get_meta("racing_format",false):
  ride=load("res://party/vehicle_picker.gd").new()
  ride.name="Ride";fields.add_child(ride)
  ride.setup(vehicle_previews,dp,str(card.get("vehicle","bike")))
  ride.name="Ride";fields.move_child(ride,name_input.get_index()+1) # wheels are the Cup's main choice
 var type: OptionButton
 var difficulty: OptionButton
 if card.type!="human":
  type=_choice(fields,"Seat","Type",["Open seat","CPU player"],1 if card.type=="bot" else 0)
  difficulty=_choice(fields,"CPU difficulty","Difficulty",["Easy","Normal","Hard"],DIFFICULTIES.find(card.get("difficulty","normal")));difficulty.disabled=type.selected==0
  difficulty.get_parent().get_node("DifficultyPicker").refresh()
  type.item_selected.connect(func(choice):
   difficulty.disabled=choice==0
   difficulty.get_parent().get_node("DifficultyPicker").refresh())
 var appearance:=Button.new();appearance.name="Wardrobe";appearance.text="More looks · Face, hair and outfits";appearance.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;appearance.custom_minimum_size.y=46*dp;fields.add_child(appearance)
 appearance.pressed.connect(func():
  if is_instance_valid(wardrobe): return
  wardrobe=load("res://ui/wardrobe.gd").new(party.main.menus,look,{"new_game":true,"party_mode":true});panel.remove_from_group("coop_join_panel");editor.hide()
  var return_editor:=func():
   if is_instance_valid(wardrobe): wardrobe.queue_free()
   wardrobe=null
   if is_instance_valid(panel): panel.add_to_group("coop_join_panel")
   if is_instance_valid(editor): editor.show();refresh_preview.call();appearance.grab_focus()
  wardrobe.done.connect(func(chosen):
   look.assign(chosen)
   if not look.has("gear"): look.gear={}
   return_editor.call())
  wardrobe.cancelled.connect(return_editor);party._menu_layer.add_child(wardrobe);wardrobe.add_to_group("coop_join_panel")
  for control in wardrobe.find_children("*","Button",true,false):
   if control.text=="Start game": control.text="Use this look")
 var note:=Label.new();note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;note.text="All looks play the same. Names and outfits are remembered for Party Mode.";note.add_theme_font_size_override("font_size",roundi(14*dp));editor.add_child(note)
 var footer:=HBoxContainer.new();editor.add_child(footer)
 var apply:=Button.new();apply.name="ApplyParticipant";apply.text="Ready";apply.custom_minimum_size.y=48*dp;apply.size_flags_horizontal=Control.SIZE_EXPAND_FILL;footer.add_child(apply)
 apply.pressed.connect(func():
  var edited: Dictionary=card.duplicate(true)
  if card.type!="human": edited.type="bot" if type.selected==1 else "open";edited.difficulty=DIFFICULTIES[difficulty.selected]
  edited.name=PROFILES.clean(name_input.text,"Player %d" % (index+1) if edited.type=="human" else load("res://party/party_bots.gd").NAMES[index]);edited.name_edited=true
  edited.vehicle=ride.vehicle() if is_instance_valid(ride) else card.get("vehicle","bike");edited.build="balanced";edited.appearance=PLAYER.normalize(look);edited.appearance_edited=true
  if cards[index].get("type","")!="human" or cards[index].get("id","")==card.get("id",""):
   cards[index]=edited
   var key: String=str(edited.id) if str(edited.id).begins_with("local") or str(edited.id).begins_with("bot") else "1" if str(edited.id)==own_id else ""
   if edited.type=="bot": key="bot%d" % (index+1)
   if key!="": _saved_profiles[key]={"name":edited.name,"appearance":edited.appearance,"vehicle":edited.vehicle,"build":edited.build};PROFILES.save(key,edited.name,edited.appearance,edited.vehicle,edited.build)
   party.set_profile(str(edited.id),edited.name,edited.appearance)
   var actor: Node=party._riders().get(str(edited.id))
   if actor: party.choose_loadout(actor,{"vehicle":edited.vehicle,"build":"balanced"})
   elif party._authority() and edited.type=="human": party.loadouts[str(edited.id)]=party.normalized_config({"vehicle":edited.vehicle,"build":"balanced"})
   if edited.type=="human":seat_controls.ready_seats[str(edited.id)]=true
   refresh()
  close_editor())
 var back:=Button.new();back.text="Back";back.custom_minimum_size.y=48*dp;footer.add_child(back);back.pressed.connect(close_editor)
 fit_editor();party._touch_targets(editor,dp);name_input.grab_focus()

func fit_editor():
 if not is_instance_valid(editor):return
 var columns: BoxContainer=editor.find_child("RiderColumns",true,false)
 if columns==null:return
 columns.vertical=(panel.get_viewport().get_visible_rect().size.x-32*dp)/dp<700
 var portrait: Control=columns.get_node("RiderPortrait")
 portrait.custom_minimum_size.x=0 if columns.vertical else 260*dp
 var preview: TextureRect=portrait.find_child("PlayerPreview",true,false)
 preview.custom_minimum_size.y=(220 if columns.vertical else 340)*dp

func close_editor():
 if not editor: return
 editor.queue_free()
 editor=null
 panel.set_meta("on_back",_old_back)
 lobby.show()
 buttons[clampi(_editing,0,5)].grab_focus()
 _editing=-1
