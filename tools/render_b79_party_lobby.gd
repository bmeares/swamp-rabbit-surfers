extends SceneTree
# Fresh native renderer: waits for all actual wardrobe portraits, then captures
# the final source thumbnails and pinned lobby actions without a world boot.
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("LOBBY79_NATIVE ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(n:=3):
 for i in n: await process_frame
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 var shots:=ProjectSettings.globalize_path("res://../build/b79-review/lobby-final")
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd"); var fx=load("res://../tools/party_bots_fixture.gd")
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 for config in [[1,Vector2i(1280,800)],[2,Vector2i(1280,800)],[6,Vector2i(1280,800)],[1,Vector2i(390,844)],[6,Vector2i(844,390)]]:
  root.size=config[1]; DisplayServer.window_set_size(config[1]); await frames(8)
  var main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
  for i in int(config[0]):
   var actor=fx.Human.new(); actor.name=str(i+1); actor.coop_index=i+1 if i>0 else 0; main.players.add_child(actor); actor.set_multiplayer_authority(1)
   actor.appearance=actor.normalize({"build":"female" if i%2 else "male","outfit":"rainshell" if i%2 else "casual"})
  var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false); party._last_config={}; party.open_menu()
  var cards=party.panel.get_meta("participant_cards"); var deadline:=Time.get_ticks_msec()+30000
  while Time.get_ticks_msec()<deadline and (cards.portraits.busy or not cards.portraits.queue.is_empty()): await process_frame
  await frames(5)
  var active:=0; var ready:=0
  for i in cards.cards.size():
   if cards.cards[i].type=="open": continue
   active+=1
   var portrait: TextureRect=cards.buttons[i].get_node("Content/Portrait")
   if portrait.texture!=null:
    var image: Image=portrait.texture.get_image()
    if image!=null and not image.is_empty() and image.get_used_rect().get_area()>800: ready+=1
  check(active==ready and active==mini(6,int(config[0])+3),"every active human/CPU has actual nonempty portrait: "+str(config))
  var view:=root.get_visible_rect().grow(1); var start: Control=party.panel.find_child("StartParty",true,false)
  check(view.encloses(party.panel.get_global_rect()) and view.encloses(start.get_global_rect()),"actual native lobby and Start fit: "+str(config))
  check(party.panel.find_child("CircuitFormat",true,false).selected==1 and "8 rounds" in start.text,"fresh process shows actual eight-round default")
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(shots.path_join("lobby-"+str(config[0])+"humans-"+str(config[1].x)+"x"+str(config[1].y)+".png"))
  party._close_menu(); main.free(); await frames(3)
 print("LOBBY79_NATIVE_RESULT failures=",failures); quit(failures)
