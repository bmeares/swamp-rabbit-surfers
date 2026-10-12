extends "res://../tools/render_party_ui.gd"
# Lightweight native viewport fixture: custom editor, six ballots and final podium.
var capture_party: Node
func _initialize(): call_deferred("b54_ui_run")
func hold_viewport():
 if DisplayServer.get_name()=="headless": return
 var start:=Time.get_ticks_msec()
 var stable:=0
 while Time.get_ticks_msec()-start<6000:
  if DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_WINDOWED:
   DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
   stable=0
  if root.size!=capture_size:
   root.size=capture_size
   stable=0
  await process_frame
  if root.size==capture_size and DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_WINDOWED: stable+=1
  else: stable=0
  if stable>=10 and Time.get_ticks_msec()-start>=1000: break
 ok(root.size==capture_size and DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_WINDOWED,"fixture window settles at requested physical viewport")
func capture(name: String):
 await hold_viewport()
 if capture_party and capture_party.state.get("phase","")=="results": capture_party._hud_text()
 await settle()
 var metadata: Dictionary={"name":name,"requested":[capture_size.x,capture_size.y],"window":[root.size.x,root.size.y],"logical":[root.get_visible_rect().size.x,root.get_visible_rect().size.y],"design_canvas":[root.content_scale_size.x,root.content_scale_size.y],"scale_factor":root.content_scale_factor,"final_transform":str(root.get_final_transform())}
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  var frame: Image=root.get_texture().get_image()
  metadata.framebuffer=[frame.get_width(),frame.get_height()]
  ok(frame.get_size()==capture_size,"native framebuffer matches requested capture "+name)
  frame.save_png(out.path_join(name+".png"))
  var actual:=Rect2(Vector2.ZERO,Vector2(frame.get_size()))
  var party: Node=capture_party
  if party:
   var transform: Transform2D=root.get_final_transform()
   var card: Control=party.panel if party.panel else party._result_card
   ok(actual.encloses(transform*card.get_global_rect()),"rendered card fits actual framebuffer "+name)
   if "--touch" in OS.get_cmdline_user_args() and mini(capture_size.x,capture_size.y)>=390:
    if party.panel:
     var body_pixels: float=party.panel.theme.default_font_size*transform.y.length()
     ok(body_pixels>=14.0,"touch body text remains at least 14 physical pixels "+name)
     for button in party.panel.find_children("*","Button",true,false):
      if button.is_visible_in_tree():
       ok((transform*button.get_global_rect()).size.y>=40,"touch editor target remains at least 40 physical pixels "+name)
    else:
     for row in party._vote_rows.values():
      ok((transform*row.get_global_rect()).size.y>=40,"touch ballot target remains at least 40 physical pixels "+name)
 print("B54_UI_VIEWPORT ",JSON.stringify(metadata))
 captures.append(name)
 print("PARTY_UI ",name)
func b54_ui_run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
 if out=="": out="/tmp/srs-b54-party-ui"
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.mode=Window.MODE_WINDOWED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 # Isolated fixture preference prevents delayed DisplayPrefs readiness from restoring fullscreen.
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 var w:=Fixture.new()
 root.add_child(w)
 w.menus=load("res://ui/menus.gd").new()
 for i in range(1,7):
  var rider:=Rider.new()
  rider.name=str(i)
  rider.coop_index=i if i>1 else 0
  w.players.add_child(rider)
 var party:=PARTY.new()
 party.main=w
 w.add_child(party)
 capture_party=party
 party.set_physics_process(false)
 var playlist: Array=[]
 for i in 12: playlist.append({"kind":"shootout" if i==0 else "bumper" if i==2 else "race","course":"downtown"})
 for scale_name in ["Standard","Large","Larger"]:
  load("res://ui/ui_size.gd").apply(root,scale_name)
  for physical in [Vector2i(1280,800),Vector2i(640,360),Vector2i(390,844),Vector2i(844,390)]:
   DisplayServer.window_set_size(physical)
   root.size=physical
   capture_size=physical
   await settle()
   party._last_config=PARTY.normalized_config({"playlist":playlist})
   party.open_menu()
   await settle()
   var view:=Rect2(Vector2.ZERO,root.get_visible_rect().size)
   ok(view.encloses(party.panel.get_global_rect()),"custom editor panel fits %s %s" % [scale_name,physical])
   var editor: Control=party.panel.find_child("CustomPlaylist",true,false)
   ok(editor!=null and editor.visible,"custom twelve-stage editor restores selection")
   var custom_start: Button=party.panel.find_child("StartParty",true,false)
   ok(custom_start!=null and custom_start.is_visible_in_tree() and custom_start.text=="Start custom Cup","custom editor has one explicit start action")
   for button in party.panel.find_children("*","Button",true,false):
    if not button is OptionButton and button.text in ["Ring race","Rooftop bumper bikes","Toy shootout"]:
     ok(not button.is_visible_in_tree(),"individual game starts hide in custom format")
   var shootout_course: OptionButton=editor.get_child(1).get_child(2)
   var bumper_course: OptionButton=editor.get_child(3).get_child(2)
   var race_course: OptionButton=editor.get_child(2).get_child(2)
   ok(shootout_course.disabled and shootout_course.text=="Unity Park arena" and bumper_course.disabled and bumper_course.text=="Falls Tower arena" and not race_course.disabled,"course selectors distinguish race courses from fixed arenas")
   for child in editor.get_children():
    if child is Control and child.visible:
     ok(child.size.x<=party.panel.size.x-16,"custom stage row fits editor width %s %s" % [scale_name,physical])
   await capture("custom_%s_%dx%d" % [scale_name,physical.x,physical.y])
   party._close_menu()
   party.start_round("shootout","falls",{"playlist":playlist})
   party.state.phase="playing"
   party._finish()
   party._show_result_controls()
   await settle()
   party._hud_text()
   await settle()
   view=Rect2(Vector2.ZERO,root.get_visible_rect().size)
   ok(party._vote_rows.size()==6,"six riders receive separate ballot controls")
   ok(view.encloses(party._result_card.get_global_rect()),"vote results card fits %s %s" % [scale_name,physical])
   ok(view.encloses(party._results_scroll.get_global_rect()),"vote action bounds fit %s %s" % [scale_name,physical])
   ok(not party._label.get_global_rect().intersects(party._results_scroll.get_global_rect()),"scoreboard and ballots do not overlap %s %s" % [scale_name,physical])
   await capture("vote_%s_%dx%d" % [scale_name,physical.x,physical.y])
   party.stop_round()
 w.menus.free()
 FileAccess.open(out.path_join("capture_manifest.json"),FileAccess.WRITE).store_string(JSON.stringify({"captures":captures,"failures":fails}))
 print("B54_PARTY_UI ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
