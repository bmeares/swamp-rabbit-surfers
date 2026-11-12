extends SceneTree
# ARCHIVED b93: iterates bumper, cart_race, crown_chase, delivery_disaster, hot_potato, jetpack_race, rabbit_rally; see check_b91_lobby, check_b88_lobby, check_b93_touch_kinds
# Real lobby widgets and real touch/pad InputEvents against current game actions.
var failures:=0
var main: Node
var party: Node
var touch: Control
var fixture: Script
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("PARTY_UI79 ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(n:=3):
 for i in n: await process_frame
func setup(n: int):
 var sports=load("res://../tools/check_b80_sports.gd")
 main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
 for i in n:
  var rider=fixture.Human.new(); rider.name=str(i+1); rider.coop_index=i+1 if i>0 else 0; main.players.add_child(rider); rider.set_multiplayer_authority(1)
 party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
func clear():
 party.stop_round(); main.free(); await frames(1)
func tap(name: String,index: int):
 var event:=InputEventScreenTouch.new(); event.index=index; event.pressed=true; event.position=touch.button(name).c; touch._unhandled_input(event)
func untap(name: String,index: int):
 var event:=InputEventScreenTouch.new(); event.index=index; event.pressed=false; event.position=touch.button(name).c; touch._unhandled_input(event)
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 for n in range(1,7):
  await setup(n)
  for size in [Vector2i(1280,800),Vector2i(390,844),Vector2i(844,390),Vector2i(640,360)]:
   root.size=size; party._last_config={}; party.open_menu(); await frames(4); party._fit_lobby_panel(); await frames(2)
   var panel: Control=party.panel; var cards=panel.get_meta("participant_cards")
   var format: OptionButton=panel.find_child("CircuitFormat",true,false); var picker: OptionButton=panel.find_child("GameChoice",true,false)
   var start: Button=panel.find_child("StartParty",true,false); var preview: TextureRect=panel.find_child("GameplayPreview",true,false)
   var view:=root.get_visible_rect().grow(1)
   check(format.selected==1 and "8 rounds" in start.text and picker.disabled,"default eight-round format matches pinned action "+str(n)+" humans "+str(size))
   check(view.encloses(panel.get_global_rect()) and view.encloses(start.get_global_rect()),"lobby and Start fit "+str(n)+" seats "+str(size))
   check(cards.cards.size()==6 and cards.cards.filter(func(card): return card.type=="human").size()==n and cards.cards.filter(func(card): return card.type=="bot").size()==mini(3,6-n),"six seats retain every human and default available CPU rivals")
   var correct_portraits:=true
   for i in 6:
    var portrait: TextureRect=cards.buttons[i].get_node("Content/Portrait")
    correct_portraits=correct_portraits and portrait.visible==(cards.cards[i].type!="open") and (cards.cards[i].type=="open" or portrait.get_meta("portrait_key","")!="")
   check(correct_portraits and preview.texture!=null,"active seats request portraits; open seats hide empty thumbnails")
   format.selected=3; format.item_selected.emit(3); await frames(1)
   check("6 rounds" in start.text and picker.disabled,"Quick Party action advertises actual six rounds")
   format.selected=2; format.item_selected.emit(2); await frames(1)
   check(panel.find_child("CustomPlaylist",true,false).is_visible_in_tree() and panel.find_child("OptionsToggle",true,false).button_pressed,"custom format exposes its actual ordered stage editor")
   format.selected=0; format.item_selected.emit(0)
   check(not picker.disabled,"Practice enables the game selector")
   var previews:=true; var missing_previews: Array=[]
   for i in party.CIRCUIT.size():
    picker.selected=i; picker.item_selected.emit(i)
    var good: bool=preview.texture!=null and preview.texture.resource_path.ends_with("/"+str(party.CIRCUIT[i])+".png")
    if not good: missing_previews.append(str(party.CIRCUIT[i]))
    previews=previews and good
   check(previews,"every selectable game has its own nonempty preview "+str(missing_previews))
   party._close_menu(); await frames(1)
  await clear()
 await setup(1)
 for format_id in [1,3,4]:
  party._last_config={}; party.open_menu(); await frames(2)
  var format: OptionButton=party.panel.find_child("CircuitFormat",true,false); format.selected=format_id; format.item_selected.emit(format_id)
  party.panel.find_child("StartParty",true,false).pressed.emit(); await frames(2)
  var expected:=8 if format_id==1 else 6
  check(party.state.config.playlist.size()==expected and party.state.config.duration==45 and party.state.config.circuit_rounds==expected and not paused,"visible Start launches advertised format with actual short-round rules")
  party.stop_round(); await frames(1)
 touch=load("res://ui/touch_controls.gd").new(); root.add_child(touch); root.size=Vector2i(844,390); touch._layout()
 check(party.start_round("soccer","unity",{"participants":[{"type":"human","id":"1"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]}),"actual Soccer starts for touch control audit")
 party.state.phase="playing"; party._prepare()
 check(main.me().mode=="walk" and main.me().allowed==["walk"] and touch._mode_caption()=="Dive" and touch._shown(touch.button("mode")),"Soccer starts on foot with actual touch Dive available")
 party.stop_round()
 var expected: Dictionary={"crown_chase":"Dive","hot_potato":"Pass","delivery_disaster":"Pass","cart_race":"Turbo","platform_climb":"Fire","bumper":"Item","baseball":"Swing","soccer":"Kick","jetpack_race":"","rabbit_rally":"Item","manhunt":"Dive"}
 for kind in party.CIRCUIT:
  main.me().mode="jetpack" if kind=="jetpack_race" else "bike" if kind in ["bumper","rabbit_rally"] else "longboard" if kind=="cart_race" else "walk"
  party.state={"kind":kind,"phase":"playing","config":{"items":true},"roster":{"1":{"eliminated":false}}}
  var caption: String=expected[kind]
  check(touch._bell_caption()==caption and touch._shown(touch.button("bell"))==(caption!=""),"touch primary matches "+kind+" action")
  if caption!="":
   tap("bell",2)
   var action: String="bell" if caption=="Dive" else "gear"
   check(Input.is_action_pressed(action) and not Input.is_action_pressed("cycle_mode"),"real touch press enters "+caption+" action without cycling wheels")
   untap("bell",2); check(not Input.is_action_pressed(action),"touch release clears actual held action")
  var dive: bool=kind in ["baseball","soccer","platform_climb","hot_potato","delivery_disaster"]
  check(touch._shown(touch.button("mode"))==dive,"separate touch Dive availability matches on-foot "+kind)
  if dive:
   tap("mode",3); check(Input.is_action_pressed("bell") and not Input.is_action_pressed("gear") and not Input.is_action_pressed("cycle_mode"),"touch Dive keeps swing/kick/pass and wheel actions separate"); untap("mode",3)
  if kind in ["crown_chase","soccer","baseball","platform_climb","hot_potato","delivery_disaster"]:
   check(touch._use_caption()=="Grab / Throw","touch F action advertises actual grab/throw")
   tap("use",4); check(Input.is_action_pressed("use"),"Grab/Throw touch reaches the same action as F"); untap("use",4)
 party.state={"kind":"bumper","phase":"playing","config":{"items":false},"roster":{"1":{"eliminated":true}}}
 touch._process(.016)
 check(touch._bell_caption()=="Mischief" and touch._shown(touch.button("bell")) and not touch._shown(touch.button("jump")),"eliminated touch player retains harmless Mischief even with items off")
 tap("bell",2); check(Input.is_action_pressed("gear"),"Mischief uses the actual ghost action trigger"); untap("bell",2)
 party.state.phase="results"; touch._process(.016)
 check(touch.buttons.filter(func(button): return touch._shown(button)).size()==1 and touch._shown(touch.button("pause")) and not Input.is_action_pressed("gear"),"results release touch inputs and show only Pause")
 touch.free(); party.state={}; await clear()
 # Real Y events, narrowed P1 bindings and real prefix/device-isolated P2 actions.
 await setup(2)
 var coop=load("res://coop/coop.gd").new(); coop._claim_host(1); coop._make_actions(2,7)
 var a: Node3D=main.players.get_child(0); var b: Node3D=main.players.get_child(1); b.input_prefix="p2_"
 check(party.start_round("baseball","unity",{"participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]}),"pad dive proof starts actual two-human baseball")
 party.state.phase="playing"; party._prepare(); party._clock=5
 var event:=InputEventJoypadButton.new(); event.device=7; event.button_index=JOY_BUTTON_Y; event.pressed=true; Input.parse_input_event(event.duplicate()); Input.flush_buffered_events()
 a._mode_input(.016); b._mode_input(.016)
 check(b._dive_t>0 and a._dive_t==0 and b.mode=="walk" and not b._mode_armed,"actual P2 Y dives only its owner and never opens wheels")
 event.pressed=false; Input.parse_input_event(event.duplicate()); Input.flush_buffered_events(); await frames(1)
 event.device=1; event.pressed=true; Input.parse_input_event(event.duplicate()); Input.flush_buffered_events(); a._mode_input(.016)
 check(a._dive_t>0 and a.mode=="walk","actual P1 Y reaches Party dive")
 event.pressed=false; Input.parse_input_event(event.duplicate()); Input.flush_buffered_events(); await frames(1)
 a._dive_t=0; party._clock=10; paused=true; event.pressed=true; Input.parse_input_event(event.duplicate()); Input.flush_buffered_events(); a._mode_input(.016); check(a._dive_t==0,"paused Y cannot trigger a hidden dive"); event.pressed=false; Input.parse_input_event(event.duplicate()); Input.flush_buffered_events(); paused=false
 touch=load("res://ui/touch_controls.gd").new(); root.add_child(touch); touch._layout()
 a._dive_t=0; a.knock_t=0; a.party_locked=false; party.state.roster["1"].dive_ready=0; party._clock=12
 tap("mode",3); a._drive(.016); check(a._dive_t>0,"real touch Dive dispatch reaches actual player belly-flop physics"); untap("mode",3); touch.free()
 coop._drop_actions(2); coop._widen_p1(); Engine.remove_meta("coop_host_device"); coop.free(); await clear()
 print("PARTY_UI79_RESULT failures=",failures); quit(failures)
