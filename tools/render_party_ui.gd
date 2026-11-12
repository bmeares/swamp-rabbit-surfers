extends "res://../tools/check_party.gd"
# Small native UI fixture; no world load/import/cache mutations.
# godot --path game -s ../tools/render_party_ui.gd -- --out=/tmp/party-ui [--touch]
class Fixture extends World:
 var menus: Node
 var lifestyle: Node
 var bell_calls := 0
 var locals: Array=[]
 func local_riders() -> Array: return players.get_children()+locals
 func me() -> Node: return players.get_node_or_null("1")
 func ring_bell_action(): bell_calls+=1
 func map_block_reason() -> String: return "Party round"
var out := ""
var captures := []
var capture_size:=Vector2i(1280,800)
func _initialize(): call_deferred("capture_run")
func settle():
 for i in 5: await process_frame
func capture(name: String):
 await settle()
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  var frame: Image = root.get_texture().get_image()
  # Some native backends retain the original swapchain extent after a fixture window resize.
  # Save the rendered logical UI region so each artifact matches its requested dimensions.
  var logical_size := capture_size.min(frame.get_size())
  frame.get_region(Rect2i(Vector2i.ZERO,logical_size)).save_png(out.path_join(name+".png"))
 captures.append(name)
 print("PARTY_UI ",name)
func capture_run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
 if out=="": out="/tmp/srs-party-ui"
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 var w:=Fixture.new()
 w.name="Main"
 root.add_child(w)
 w.menus=load("res://ui/menus.gd").new()
 var a:=Rider.new()
 a.name="1"
 w.players.add_child(a)
 var b:=Rider.new()
 b.name="2"
 b.coop_index=2
 w.add_child(b)
 w.locals.append(b)
 for id in range(3,7):
  var rider:=Rider.new()
  rider.name=str(id)
  rider.coop_index=id
  w.add_child(rider)
  w.locals.append(rider)
 var party: Node=PARTY.new()
 party.main=w
 w.add_child(party)
 party.set_physics_process(false)
 var touch: Control=load("res://ui/touch_controls.gd").new()
 var layer:=CanvasLayer.new()
 layer.layer=8
 w.add_child(layer)
 layer.add_child(touch)
 touch.visible="--touch" in OS.get_cmdline_user_args()
 var prompts=load("res://ui/input_prompts.gd")
 for device in ["kb","pad"]:
  prompts.last_device=device
  for size in [Vector2i(1280,800),Vector2i(640,360),Vector2i(390,844),Vector2i(844,390)]:
   DisplayServer.window_set_size(size)
   root.size=size
   capture_size=size
   await settle()
   party.open_menu()
   await settle()
   ok(party.panel.size.x<=root.size.x-30 and party.panel.size.y<=root.size.y-30,"responsive menu %s %s" % [device,size])
   await capture("menu_%s_%dx%d" % [device,size.x,size.y])
   party._close_menu()
  for size in [Vector2i(1920,1080),Vector2i(1280,800),Vector2i(390,844),Vector2i(844,390)]:
   DisplayServer.window_set_size(size)
   root.size=size
   capture_size=size
   for kind in ["race","bumper","shootout"]:
    party.start_round(kind,"falls",{"circuit_rounds":6,"twist":"extra_hop"})
    for phase in ["countdown","playing"]:
     party.state.phase=phase
     party._hud_text()
     await settle()
     if not party.local_hud_area().encloses(party._label.get_global_rect()): print("HUD_GEOMETRY ",phase," ",kind," area=",party.local_hud_area()," label=",party._label.get_global_rect()," card=",party._play_card.get_global_rect())
     ok(party._label.text.split("\n").size()<=2 and party.local_hud_area().encloses(party._label.get_global_rect()),"compact P1 %s HUD stays in six-player pane %s %s %s" % [phase,device,size,kind])
   if size==Vector2i(1920,1080): await capture("compact_six_%s" % device)
  party.stop_round()
  party.start_round("shootout","falls",{"circuit_rounds":6})
  party.state.stage_number=6
  party.state.phase="playing"
  party._finish()
  party._show_result_controls()
  for size in [Vector2i(390,844),Vector2i(844,390)]:
   root.size=size
   DisplayServer.window_set_size(size)
   capture_size=size
   party._hud_text()
   await settle()
   party._hud_text()
   await settle()
   ok(party._results_controls.get_child(0).text=="Restart cup" and not party._label.get_global_rect().intersects(party._results_controls.get_global_rect()) and party._results_controls.get_global_rect().end.y<=size.y,"cup podium and restart fit %s %s" % [device,size])
   ok(Rect2(Vector2.ZERO,Vector2(size)).encloses(party._result_card.get_global_rect()) and party._result_card.get_global_rect().encloses(party._label.get_global_rect()) and party._result_card.mouse_filter==Control.MOUSE_FILTER_IGNORE,"cup card fits and preserves gameplay input %s %s" % [device,size])
   await capture("cup_podium_%s_%dx%d" % [device,size.x,size.y])
  party.stop_round()
  party.start_round("shootout")
  party.state.phase="playing"
  party._hud_text()
  if "--touch" in OS.get_cmdline_user_args(): ok(party.fire_prompt()=="Tap Fire","touch prompt names the visible fire control")
  ok(touch._shown(touch.button("bell")) and touch._shown(touch.button("use")),"touch fire and pickup visible on foot")
  ok(not touch._shown(touch.button("map")) and not touch._shown(touch.button("mode")),"touch exploration chips hidden during round")
  var tap:=InputEventScreenTouch.new()
  tap.pressed=true
  tap.index=1
  tap.position=touch.button("bell").c
  touch.visible=true
  touch._unhandled_input(tap)
  ok(Input.is_action_pressed("bell") and w.bell_calls==0,"touch bell reaches gameplay fire action")
  tap.pressed=false
  touch._unhandled_input(tap)
  ok(not Input.is_action_pressed("bell"),"touch release clears fire action")
  touch.visible="--touch" in OS.get_cmdline_user_args()
  await capture("hud_%s" % device)
  party._finish()
  ok(not paused and party.state.next_in==4,"six-player results keep automatic clock running")
  party._show_result_controls()
  for size in [Vector2i(390,844),Vector2i(844,390)]:
   DisplayServer.window_set_size(size)
   root.size=size
   capture_size=size
   party._hud_text()
   await settle()
   party._hud_text()
   await settle()
   ok(not party._label.get_global_rect().intersects(party._results_controls.get_global_rect()),"results scoreboard and controls do not overlap %s %s" % [device,size])
   print("RESULT_GEOMETRY ",size," controls=",party._results_controls.get_global_rect()," scroll=",party._results_scroll.get_global_rect()," card=",party._result_card.get_global_rect())
   ok(Rect2(Vector2.ZERO,Vector2(size)).encloses(party._results_scroll.get_global_rect()),"results controls fit viewport %s %s" % [device,size])
   ok(Rect2(Vector2.ZERO,Vector2(size)).encloses(party._result_card.get_global_rect()) and party._result_card.get_global_rect().encloses(party._results_scroll.get_global_rect()),"round card contains controls inside viewport %s %s" % [device,size])
   await capture("results_hud_%s_%dx%d" % [device,size.x,size.y])
  ok(touch._shown(touch.button("pause")) and touch.buttons.filter(func(button): return touch._shown(button)).size()==1 and touch._party_results(),"results hide gameplay buttons and joystick while retaining pause")
  party.open_menu()
  party._physics_process(5)
  ok(party.state.next_in==4,"results menu deliberately pauses next stage")
  await capture("results_%s" % device)
  party.stop_round()
 w.menus.free()
 FileAccess.open(out.path_join("capture_manifest.json"),FileAccess.WRITE).store_string(JSON.stringify({"captures":captures,"failures":fails}))
 print("PARTY_UI_CHECK ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
