extends "res://../tools/render_b54_party_ui.gd"
# Full native framebuffer captures; isolated lightweight lobby, without world loading.
# tools/run_check.sh render_party_lobby (layout); native godot -s ../tools/render_party_lobby.gd -- --out=/tmp/party-lobby [--touch]
func _initialize(): call_deferred("lobby_run")

func lobby_run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
 if out=="": out="/tmp/srs-party-lobby"
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 root.mode=Window.MODE_WINDOWED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 var w:=Fixture.new()
 w.name="Main"
 root.add_child(w)
 w.menus=load("res://ui/menus.gd").new()
 var party:=PARTY.new()
 party.main=w
 w.add_child(party)
 capture_party=party
 party.set_physics_process(false)
 for count in [1,2,6]:
  for old in w.players.get_children(): old.free()
  for i in range(1,count+1):
   var rider:=Rider.new()
   rider.name=str(i)
   rider.coop_index=i if i>1 else 0
   w.players.add_child(rider)
  for physical in [Vector2i(1280,800),Vector2i(390,844),Vector2i(844,390)]:
   capture_size=physical
   root.size=physical
   if DisplayServer.get_name()!="headless": DisplayServer.window_set_size(physical)
   load("res://ui/ui_size.gd").apply(root,"Standard")
   await hold_viewport()
   party._last_config={}
   party.open_menu()
   await settle()
   var view:=root.get_visible_rect().grow(1)
   var start: Button=party.panel.find_child("StartParty",true,false)
   var options: Button=party.panel.find_child("OptionsToggle",true,false)
   var advanced: Control=party.panel.find_child("Options",true,false)
   var scroll: ScrollContainer=party.panel.find_child("LobbyScroll",true,false)
   var count_label: Label=party.panel.find_child("Players",true,false)
   ok(view.encloses(party.panel.get_global_rect()),"lobby panel fits %s, %d players" % [physical,count])
   ok(view.encloses(start.get_global_rect()),"Start remains visible without scrolling %s" % physical)
   ok(count_label.text.begins_with("%d / 6 human players" % count),"player count reflects lobby roster")
   ok(not advanced.visible,"advanced settings start collapsed")
   if physical==Vector2i(1280,800):
    ok(scroll.get_child(0).size.y<=scroll.size.y+1,"Deck overview fits without scrolling (%s content, %s visible)" % [scroll.get_child(0).size,scroll.size])
   var preview: TextureRect=party.panel.find_child("GameplayPreview",true,false)
   var picker: OptionButton=party.panel.find_child("GameChoice",true,false)
   ok(preview!=null and preview.texture!=null,"lobby displays a real gameplay screenshot")
   for index in PARTY.CIRCUIT.size():
    picker.selected=index
    picker.item_selected.emit(index)
    ok(preview.texture!=null and preview.texture.resource_path.ends_with("/%s.png" % PARTY.CIRCUIT[index]),"game selection updates its gameplay preview")
   picker.selected=0
   picker.item_selected.emit(0)
   await capture("lobby_%dp_%dx%d" % [count,physical.x,physical.y])
   options.button_pressed=true
   await settle()
   ok(advanced.is_visible_in_tree() and view.encloses(start.get_global_rect()),"expanded options preserve pinned Start")
   await capture("options_%dp_%dx%d" % [count,physical.x,physical.y])
   var format: OptionButton=party.panel.find_child("CircuitFormat",true,false)
   format.selected=2
   format.item_selected.emit(2)
   await settle()
   var editor: Control=party.panel.find_child("CustomPlaylist",true,false)
   ok(editor.is_visible_in_tree() and start.text=="Start custom Cup","custom playlist remains available")
   scroll.scroll_vertical=int(editor.position.y)
   await capture("custom_%dp_%dx%d" % [count,physical.x,physical.y])
   party._close_menu()
   await settle()
 # Larger Deck preferences must retain the primary action.
 for scale_name in ["Large","Larger"]:
  root.size=Vector2i(1280,800)
  capture_size=root.size
  load("res://ui/ui_size.gd").apply(root,scale_name)
  party._last_config={}
  party.open_menu()
  await settle()
  var start: Control=party.panel.find_child("StartParty",true,false)
  ok(root.get_visible_rect().grow(1).encloses(start.get_global_rect()),"Start fits Deck "+scale_name)
  await capture("lobby_deck_"+scale_name)
  party._close_menu()
 # The visible primary button must launch the selected game and format.
 for mode in [0,1,2]:
  party._last_config={}
  party.open_menu()
  var format: OptionButton=party.panel.find_child("CircuitFormat",true,false)
  format.selected=mode
  format.item_selected.emit(mode)
  var game: OptionButton=party.panel.find_child("GameChoice",true,false)
  game.selected=1
  var start: Button=party.panel.find_child("StartParty",true,false)
  start.pressed.emit()
  ok(not party.state.is_empty() and not is_instance_valid(party.panel),"primary action launches mode %d" % mode)
  if not party.state.is_empty():
   ok(party.state.kind==("race" if mode==2 else "bumper"),"game choice or first playlist stage launches")
   ok(int(party.state.config.circuit_rounds)==(6 if mode==1 else 2 if mode==2 else 0),"primary preserves selected format")
  party.stop_round()
 w.menus.free()
 FileAccess.open(out.path_join("capture_manifest.json"),FileAccess.WRITE).store_string(JSON.stringify({"captures":captures,"failures":fails}))
 print("PARTY_LOBBY ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
