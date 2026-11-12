extends SceneTree
# ARCHIVED b93: the b80 copy of the lobby / touch audit for trail_sprint and market_relay (unreachable) and the three-event Cup lobby; see check_b91_lobby, check_b88_lobby, check_b93_touch_kinds
# Headless real-widget/input checks. Native rendering separately reviews gameplay imagery.
const SIZES:=[Vector2i(1280,800),Vector2i(390,844),Vector2i(844,390),Vector2i(640,360)]
const KINDS:=["trail_sprint","soccer","baseball","market_relay","manhunt"]
var failures:=0
var checks:=0
var pending_previews: Dictionary={}
var main: Node3D
var party: Node
var fixture: Script
var touch: Control
var tags: Node
class LocalViews extends Node:
 var members: Array=[]
 var shared:=true
 var _party_view:=-1
 var _p1: Dictionary={}
 var _layout: Node
 func _init(): _layout=load("res://coop/coop.gd").new()
 func active() -> bool: return not members.is_empty()
 func effective_shared() -> bool: return shared if _party_view<0 else _party_view==1
 func host_device() -> int: return -1
 func set_party_view(value: int): _party_view=value
 func _rects(count: int,size: Vector2) -> Array: return _layout._rects(count,size)
 func _exit_tree(): if is_instance_valid(_layout): _layout.free()
class World extends Node3D:
 var players:=Node3D.new()
 var party: Node
 var coop: Node
 var menus: Node
 var save: Dictionary={"free_play":true}
 var content=null
 var lifestyle=null
 var cutscenes=null
 var world_missions=null
 var trial: Dictionary={}
 var ride: Dictionary={}
 var env=null
 var freecam=null
 var travel_pending:=false
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var msg:=""
 var lmx: Dictionary={"fluor_field":Transform3D.IDENTITY}
 func _ready(): players.name="Players"; add_child(players)
 func me() -> Node: return players.get_node_or_null("1")
 func local_riders() -> Array: return players.get_children()
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3: return Vector3(xz.x,0,xz.y)
 func recover_stuck(_rider=null) -> bool: return false
 func free_play() -> bool: return true
func _initialize(): call_deferred("run")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1
 print("GREENVILLE_UI ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value: failures+=1
func frames(count:=3):
 for index in count: await process_frame
func setup(count: int):
 main=World.new(); main.name="Main"; root.add_child(main); current_scene=main
 main.menus=load("res://ui/menus.gd").new(); main.menus.main=main; main.add_child(main.menus); main.menus.set_process(false)
 main.coop=LocalViews.new(); main.add_child(main.coop)
 for index in count:
  var rider=fixture.Human.new(); rider.name="1" if index==0 else "local%d" % (index+1); rider.coop_index=0 if index==0 else index+1
  main.players.add_child(rider); rider.set_multiplayer_authority(1)
  if index>0: main.coop.members.append({"index":index+1,"device":index,"rider":rider,"appearance":rider.appearance})
 var floor_body:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(5000,1,5000); shape.shape=box; floor_body.position.y=-.5; floor_body.add_child(shape); main.add_child(floor_body)
 party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 tags=load("res://party/participant_labels.gd").new(); tags.party=party; party.add_child(tags); tags.set_process(false)
func freeze():
 party.set_physics_process(false)
 if is_instance_valid(party._bots):
  party._bots.set_physics_process(false)
  for bot in party._bots.actors.values(): bot.set_physics_process(false)
func clear():
 if is_instance_valid(touch): touch.free()
 paused=false; party.stop_round(); main.free(); await frames(1)
func texts(node: Node) -> Array:
 var result: Array=[]
 if node is Label or node is BaseButton: result.append(str(node.text))
 for child in node.get_children(): result.append_array(texts(child))
 return result
func preview_check(preview: TextureRect,kind: String):
 if preview.texture==null and kind in ["trail_sprint","market_relay"] and not ResourceLoader.exists("res://ui/party_previews/"+kind+".png"):
  pending_previews[kind]=true; return
 check(preview.texture!=null and preview.texture.resource_path.ends_with("/"+kind+".png"),"preview uses current event "+kind)
 if preview.texture==null: return
 var image: Image=preview.texture.get_image()
 check(image!=null and not image.is_empty() and image.get_size().x>=300,"preview contains actual image pixels "+kind)
 if image==null or image.is_empty(): return
 if image.is_compressed(): image.decompress()
 var low:=1.0; var high:=0.0; var sum:=0.0; var count:=0
 for y in range(0,image.get_height(),maxi(1,image.get_height()/20)):
  for x in range(0,image.get_width(),maxi(1,image.get_width()/20)):
   var pixel:=image.get_pixel(x,y); var value: float=pixel.get_luminance(); low=minf(low,value); high=maxf(high,value); sum+=value; count+=1
 check(high-low>.08 and sum/maxi(1,count)>.025,"preview is neither black nor a flat placeholder "+kind)
func hud_check(kind: String,label: String):
 party._hud_text(); await frames(2); party._hud_text(); await frames(1)
 var area: Rect2=party.local_hud_area().grow(1)
 check(area.encloses(party._play_card.get_global_rect()),label+" HUD card fits its actual camera area",{"area":area,"card":party._play_card.get_global_rect()})
 check(area.encloses(party._play_clock.get_global_rect()) and area.encloses(party._label.get_global_rect()),label+" clock and score text stay visible",{"clock":party._play_clock.get_global_rect(),"score":party._label.get_global_rect(),"area":area})
 check(party._label.get_theme_font_size("font_size")>=14,label+" gameplay text keeps readable size")
 if party.state.phase=="playing":
  check("Blue" in party._label.text and "Gold" in party._label.text,label+" scores identify both teams in words")
  var entries: Array=party._play_controls.entries
  var expected: String={"soccer":"Kick","baseball":"Swing","market_relay":"Pick up / Pass"}.get(kind,"")
  if expected!="": check(entries.any(func(entry):return entry[1]==expected),label+" primary hint names actual "+expected)
  check(party._play_controls._rows.all(func(row):return row.key!="Fire" and row.key!=row.text),label+" hints have no Fire/Swing or duplicate action labels")
func tap(name: String,index: int):
 var event:=InputEventScreenTouch.new(); event.index=index; event.pressed=true; event.position=touch.button(name).c; touch._unhandled_input(event)
func untap(name: String,index: int):
 var event:=InputEventScreenTouch.new(); event.index=index; event.pressed=false; event.position=touch.button(name).c; touch._unhandled_input(event)
func touch_case(kind: String,size: Vector2i):
 root.size=size; await frames(1)
 check(party.start_round(kind,"downtown" if kind in ["market_relay","manhunt"] else "unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"touch audit starts "+kind)
 freeze(); party.state.phase="playing"; party._prepare(); party._clock=12
 touch._layout(); touch._process(.016)
 var stamp:=kind+" "+str(size)
 var primary: String={"soccer":"Kick","baseball":"Swing","manhunt":"Dive"}.get(kind,"")
 check(touch._bell_caption()==primary,stamp+" primary caption matches action",touch._bell_caption())
 if kind=="market_relay":
  check(touch._shown(touch.button("use")) and touch._use_caption() in ["Pick up","Pass"] and not touch._shown(touch.button("bell")),stamp+" basket uses F without an extra primary action")
  tap("use",3); check(Input.is_action_pressed("use") and not Input.is_action_pressed("gear"),stamp+" real basket touch enters F"); untap("use",3)
 if kind=="baseball":
  check(touch._shown(touch.button("bell")) and ["use","mode","jump","sprint"].all(func(name):return not touch._shown(touch.button(name))),stamp+" fixed batting station hides movement and Dive")
  var down:=InputEventScreenTouch.new(); down.index=8; down.pressed=true; down.position=touch.stick_home; touch._unhandled_input(down)
  var drag:=InputEventScreenDrag.new(); drag.index=8; drag.position=touch.stick_home+Vector2(0,-55); touch._unhandled_input(drag)
  check(touch.stick_touch<0 and not Input.is_action_pressed("move_forward"),stamp+" hidden joystick cannot move batter")
  down.pressed=false; touch._unhandled_input(down)
 else:
  check(touch._shown(touch.button("sprint")),stamp+" Sprint stays available")
  tap("sprint",4); check(Input.is_action_pressed("sprint"),stamp+" real touch activates Sprint"); untap("sprint",4)
 if kind in ["soccer","market_relay"]:
  check(touch._mode_caption()=="Dive" and touch._shown(touch.button("mode")),stamp+" optional Dive stays separate")
  tap("mode",5); check(Input.is_action_pressed("bell") and not Input.is_action_pressed("gear"),stamp+" Dive cannot kick/swing at once"); untap("mode",5)
 if primary!="":
  await frames(1)
  var actor: Node3D=main.me()
  var count_key: String="swing_seq" if kind=="baseball" else "kicks"
  var before: int=party.state.roster["1"].get(count_key,0)
  if kind=="soccer": actor.position=party._game_module().ball_start()+Vector3(0,-.5,1.5)
  tap("bell",2)
  check(Input.is_action_pressed("bell" if primary=="Dive" else "gear") and not Input.is_action_pressed("cycle_mode"),stamp+" primary touch uses bound gameplay action")
  if kind in ["baseball","soccer"]:
   actor._drive(.016)
   check(int(party.state.roster["1"].get(count_key,0))==before+1,stamp+" one touch dispatches exactly one owned "+primary)
  untap("bell",2)
  if kind=="baseball":
   await frames(1)
   actor.position.y=0; actor.velocity=Vector3.DOWN; actor.move_and_slide()
   Input.action_press("jump"); Input.action_press("move_forward")
   actor._drive(.016)
   check(bool(actor.party_stats.get("stationary",false)) and actor.velocity.y<=.01 and Vector2(actor.velocity.x,actor.velocity.z).length()<.01,stamp+" keyboard jump/move cannot escape fixed batting station")
   Input.action_release("jump"); Input.action_release("move_forward")
 var safe:=root.get_visible_rect().grow(1)
 var geometry:=true
 var overlaps: Array=[]
 var hit_regions:=true
 for button in touch.buttons:
  if not touch._shown(button): continue
  hit_regions=hit_regions and touch._hit(button.c).get("name","")==button.name
  for delta in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
   hit_regions=hit_regions and touch._hit(button.c+delta*button.r*.7).get("name","")==button.name
  var fits: bool=safe.encloses(Rect2(button.c-Vector2.ONE*button.r,Vector2.ONE*button.r*2))
  geometry=geometry and fits
  if not fits: overlaps.append({"button":button.name,"outside":button.c,"radius":button.r})
  if kind!="baseball" and button.name!="pause":
   var distance: float=button.c.distance_to(touch.stick_home); var limit: float=touch.STICK_R+button.r-2
   geometry=geometry and distance>=limit
   if distance<limit: overlaps.append({"button":button.name,"stick_distance":distance,"minimum":limit,"center":button.c,"stick":touch.stick_home})
 check(geometry,stamp+" visible controls fit and avoid movement stick",overlaps)
 check(hit_regions,stamp+" every visible button owns its center and inner hit region")
 var hold:= "bell" if primary!="" else "use"
 tap(hold,6); paused=true; await frames(1)
 check(not Input.is_action_pressed("gear") and not Input.is_action_pressed("bell") and not Input.is_action_pressed("use") and touch.stick_touch<0,stamp+" pausing releases held gameplay inputs")
 paused=false; untap(hold,6)
 party.state.phase="results"; touch._process(.016)
 check(touch.buttons.filter(func(button):return touch._shown(button)).size()==1 and touch._shown(touch.button("pause")),stamp+" results retain only Pause")
 touch._release_all(); party.stop_round(); await frames(1)
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 for humans in range(1,7):
  await setup(humans)
  for size in SIZES:
   root.size=size; await frames(1); party._last_config={}; party.open_menu(); await frames(4); party._fit_lobby_panel(); await frames(2)
   var panel: Control=party.panel; var cards=panel.get_meta("participant_cards")
   var format: OptionButton=panel.find_child("CircuitFormat",true,false); var picker: OptionButton=panel.find_child("GameChoice",true,false)
   var start: Button=panel.find_child("StartParty",true,false); var preview: TextureRect=panel.find_child("GameplayPreview",true,false)
   var stamp: String="%d humans %s" % [humans,str(size)]; var view:=root.get_visible_rect().grow(1)
   check(format.item_count==2 and format.selected==0 and picker.disabled and "Five events" in start.text,stamp+" Cup is the default first format")
   check(view.encloses(panel.get_global_rect()) and view.encloses(start.get_global_rect()),stamp+" lobby and actual Start fit",{"view":view,"panel":panel.get_global_rect(),"start":start.get_global_rect()})
   if humans==1 and size==Vector2i(390,844) and panel.size.x>view.size.x:
    for control: Control in panel.find_children("*","Control",true,false):
     if control.get_combined_minimum_size().x>view.size.x-32: print("GREENVILLE_UI_MINIMUM ",control.get_path()," min=",control.get_combined_minimum_size())
   check(cards.cards.size()==6 and cards.cards.filter(func(card):return card.type=="human").size()==humans,stamp+" all human seats remain assigned")
   var portraits:=true
   for index in 6:
    var portrait: TextureRect=cards.buttons[index].get_node("Content/Portrait")
    portraits=portraits and portrait.visible==(cards.cards[index].type!="open") and (cards.cards[index].type=="open" or portrait.get_meta("portrait_key","")!="")
   check(portraits,stamp+" active portraits requested and open seats stay clean")
   var forbidden:=false
   for text in texts(panel):
    if ["Mayhem","Quick Party","Custom playlist","8 rounds","6 rounds","Chaos","Gentle collisions","Extra hop"].any(func(word):return word.to_lower() in text.to_lower()): forbidden=true
   check(not forbidden and panel.find_child("CustomPlaylist",true,false)==null,stamp+" lobby omits retired chaos formats and settings")
   var settings: CheckButton=panel.find_child("OptionsToggle",true,false)
   settings.button_pressed=true; await frames(2); party._fit_lobby_panel(); await frames(1)
   check(view.encloses(panel.get_global_rect()) and view.encloses(start.get_global_rect()),stamp+" expanded Match settings remain on screen",{"panel":panel.get_global_rect(),"start":start.get_global_rect()})
   settings.button_pressed=false; await frames(1)
   format.select(1); format.item_selected.emit(1); await frames(1)
   check(not picker.disabled and "Play " in start.text,stamp+" Practice is the second explicit format")
   for index in KINDS.size():
    picker.select(index); picker.item_selected.emit(index)
    if humans==1 and size==SIZES[0]: preview_check(preview,KINDS[index])
   format.select(0); format.item_selected.emit(0)
   start.pressed.emit(); await frames(2); freeze()
   check(not paused and party.state.get("config",{}).get("format","")=="cup" and party.state.config.playlist.size()==5 and party.state.config.circuit_rounds==5,stamp+" actual Start launches advertised five-event Cup")
   await hud_check("trail_sprint",stamp+" countdown")
   party.state.phase="playing"; party._prepare(); await hud_check("trail_sprint",stamp+" shared")
   tags.sync(party.state.roster,party._riders(),main.local_riders())
   var legible: bool=tags.labels.size()==party.state.roster.size()
   for id in tags.labels:
    var tag: Label3D=tags.labels[id]; legible=legible and tag.fixed_size and tag.font_size>=30 and tag.modulate==[Color("70baf0"),Color("e8c547")][party.team_of(str(id))]
   check(legible,stamp+" fixed-size player tags retain Cup team colors")
   party.stop_round(); await frames(1)
  root.size=Vector2i(1280,800); await frames(1); party._last_config={}; party.open_menu(); await frames(4)
  var same_panel: Control=party.panel
  for size in [Vector2i(1280,800),Vector2i(390,844),Vector2i(844,390),Vector2i(1280,800)]:
   root.size=size; await frames(4); party._fit_lobby_panel(); await frames(3)
   var view:=root.get_visible_rect().grow(1); var start: Control=party.panel.find_child("StartParty",true,false)
   check(party.panel==same_panel and view.encloses(party.panel.get_global_rect()) and view.encloses(start.get_global_rect()),"%d humans same open lobby resizes to %s" % [humans,str(size)],{"panel":party.panel.get_global_rect(),"start":start.get_global_rect(),"density":party.panel.get_meta("participant_cards").dp})
  party._close_menu(); await frames(1)
  await clear()
 await setup(6)
 for kind in ["soccer","baseball","market_relay"]:
  check(party.start_round(kind,"unity",{"format":"practice","participants":main.local_riders().map(func(rider):return {"type":"human","id":party._id(rider)})}),"six-human HUD starts "+kind)
  freeze(); party.state.phase="playing"; party._prepare()
  for size in SIZES:
   root.size=size; await frames(1); await hud_check(kind,kind+" six shared "+str(size))
  party.stop_round(); await frames(1)
 await clear(); await setup(1)
 touch=load("res://ui/touch_controls.gd").new(); root.add_child(touch)
 for size in SIZES:
  for kind in KINDS: await touch_case(kind,size)
 await clear()
 if not pending_previews.is_empty(): print("GREENVILLE_UI_PENDING_THUMBNAILS ",pending_previews.keys())
 print("GREENVILLE_UI_RESULT checks=",checks," failures=",failures); quit(failures)
