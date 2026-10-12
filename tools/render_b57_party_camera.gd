extends SceneTree
# Native actual-world evidence with synthetic controllers and frozen riders.
# godot --path game --resolution 1280x800 -s ../tools/render_b57_party_camera.gd -- --shots=/absolute/path
var host: Node
var party: Node
var shots := ""
var failures := 0
var evidence := {"synthetic_controllers":true,"stationary_riders":true,"modes":{}}
func _initialize(): call_deferred("run")
func frames(count := 4):
 for i in count: await process_frame
func check(condition: bool, label: String):
 print("PARTY_CAMERA_NATIVE ", "PASS " if condition else "FAIL ", label)
 if not condition: failures += 1
func capture(label: String):
 await frames(6)
 if DisplayServer.get_name() != "headless":
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(shots.path_join(label+".png"))
func freeze():
 host.set_physics_process(false)
 if host.coop: host.coop.set_physics_process(false)
 party.set_physics_process(false)
 if party._arena_camera: party._arena_camera.set_physics_process(false)
 for rider in party._riders().values(): rider.set_physics_process(false)
func follow(rider: Node):
 rider._cam_fresh = true
 rider._follow_cam(1.0/60)
 rider.cam.reset_physics_interpolation()
func start(kind: String):
 check(party.start_round(kind,"unity",{"arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}),kind+" starts")
 party.state.phase="playing"; party._prepare(); freeze()
 party._hud_text()
func run():
 if DisplayServer.get_name() == "headless":
  push_error("Native camera capture requires a display; use check_b57_party_camera.gd for headless camera tests.")
  quit(1); return
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 if shots=="": shots=ProjectSettings.globalize_path("res://../build/b57-audit/camera")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen", false)
 if DisplayServer.get_name() != "headless": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.size = Vector2i(1280, 800)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames()
 host._offline(); await frames()
 # Startup applies remembered display defaults; enforce the review size afterward.
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.size=Vector2i(1280,800)
 await frames()
 if host.menus.title_ui: host.menus.hide_title()
 root.disable_3d=false; host.get_node("World").visible=true
 host.env.set_hour(14.5); host.env.frozen=true
 host.env.set_render_resolution("1080p"); host.env.apply("High")
 evidence.window=[root.size.x, root.size.y]
 evidence.quality="High"; evidence.render_resolution="1080p"
 if host.cutscenes: host.cutscenes.set_process(false)
 party=host.competitive_party(); freeze()
 # Staging control before the match.
 party.open_menu()
 var staging: OptionButton=party.panel.find_child("ArenaCamera",true,false)
 check(staging!=null and staging.item_count==2,"staging offers single/shared and split")
 var more: Button=party.panel.find_child("OptionsToggle",true,false)
 more.button_pressed=true; more.toggled.emit(true)
 await frames()
 var scroll: ScrollContainer=party.panel.find_child("LobbyScroll",true,false)
 scroll.ensure_control_visible(staging)
 await capture("staging-camera")
 party._close_menu()
 for kind in ["ctf","jetpack_battle"]:
  start(kind)
  var human: Node=host.me()
  if kind=="jetpack_battle": human.global_position+=Vector3.UP*35
  follow(human)
  var begin:=Time.get_ticks_msec()
  while DisplayServer.get_name()!="headless" and Time.get_ticks_msec()-begin<20000:
   await frames(2)
   var position: Vector3=human.global_position
   if host.get_node("World").ring_progress(Vector2(position.x,position.z),100,true)>=0.999 and Time.get_ticks_msec()-begin>4000: break
  check(not party._arena_camera.enabled() and root.get_camera_3d()==human.cam,"solo "+kind+" uses actual human follow camera")
  var distance: float=human.cam.global_position.distance_to(human.global_position)
  check(distance<9,"solo "+kind+" camera remains close")
  evidence.modes[kind+"-solo"]={"distance":distance,"roster":party.state.roster.size(),"human_count":party._arena_camera.human_riders().size(),"altitude":human.global_position.y}
  await capture(kind+"-solo")
  party.stop_round()
 host.local_coop().join(77,0); await frames()
 check(host.local_riders().size()==2,"two actual local humans spawn")
 start("shootout")
 var humans: Array=host.local_riders()
 var center: Vector3=humans[0].global_position
 humans[0].global_position=center+Vector3(-3,0,0); humans[1].global_position=center+Vector3(3,0,0)
 for rider in humans: follow(rider)
 for bot in party._bots.actors.values(): bot.global_position=center+Vector3(70,0,70)
 party._arena_camera.sync(); party._arena_camera.frame()
 check(party._arena_camera.enabled() and not host.coop.split_active(),"two humans plus distant CPUs share one actual view")
 var shared_distance: float=party._arena_camera.camera.global_position.distance_to(center) if party._arena_camera.enabled() else INF
 check(shared_distance<20,"distant CPUs do not enlarge shared frame")
 evidence.modes.shared={"distance":shared_distance,"roster":party.state.roster.size(),"humans":humans.size(),"split":host.coop.split_active()}
 await capture("shootout-shared-two-humans-cpus")
 paused=true
 host.menus._open_pause_touch()
 var choice: OptionButton=host.menus.pause_ui.find_child("PartyCamera",true,false)
 check(choice!=null,"pause exposes camera choice directly")
 await capture("pause-camera-shared")
 choice.select(1); choice.item_selected.emit(1)
 check(paused and not party._arena_camera.enabled() and host.coop.split_active(),"pause selection applies split immediately while paused")
 await capture("pause-camera-split")
 host.menus.close_pause()
 await capture("shootout-split-two-humans-cpus")
 evidence.modes.split={"split":host.coop.split_active(),"root_3d_disabled":root.disable_3d,"rendered_views":2}
 party.set_camera_view("shared")
 humans[0].global_position=center+Vector3(-3,0,0); humans[1].global_position=center+Vector3(3,0,0)
 var bot_index:=0
 for bot in party._bots.actors.values():
  bot.global_position=center+Vector3(-6+bot_index*4,0,-4)
  bot_index+=1
 party._arena_camera.frame()
 for id in party.state.roster: party.state.roster[id].points=0
 var winner: String=party._id(humans[0])
 party.state.roster[winner].points=3
 party._finish()
 var celebration_started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-celebration_started<500: await process_frame
 check(party.state.phase=="results" and party._result_ranking()[0]==winner,"human victory snapshot starts celebration")
 await capture("victory-shared-human-winner")
 evidence.modes.victory={"winner":winner,"headline":party.result_headline(),"human_count":humans.size(),"cpu_count":party._bots.actors.size()}
 var file:=FileAccess.open(shots.path_join("camera-evidence.json"),FileAccess.WRITE)
 file.store_string(JSON.stringify(evidence,"  "))
 party.stop_round()
 host.queue_free(); await frames()
 quit(failures)
