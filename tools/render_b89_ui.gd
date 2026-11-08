extends SceneTree
var host: Node
var party: Node
var output:="/tmp/srs-b89-ui"
var failures:=0
var checks:=0
var captures: Array=[]
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("B89_UI_NATIVE ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func frames(count:=3):
 for index in count:await process_frame
func capture(label: String):
 await frames(5);await RenderingServer.frame_post_draw
 var path:=output.path_join(label+".png")
 check(root.get_texture().get_image().save_png(path)==OK,"capture "+label);captures.append(path)
func run():
 if DisplayServer.get_name()=="headless" or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(64);return
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(output)
 load("res://world/env.gd").save_quality("Ultra")
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://player/feel_prefs.gd").set_first_person(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames(4)
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);await frames(4)
 check(host.menus.title_ui.get_node_or_null("Menu/QuickParty")!=null,"direct Quick Party is available")
 await capture("title-1280")
 await host.begin_quick_party();party=host.competitive_party()
 check(host.world_ready and party.state.phase=="countdown","actual quick entry reaches ready scene")
 await create_timer(4).timeout
 party.stop_round();host.coop.join(71,0);await frames(4)
 var cards: Array=[]
 for actor in host.local_riders():cards.append({"id":party._id(actor),"type":"human","name":"River" if cards.is_empty() else "Clover"})
 check(cards.size()==2,"two independent local riders")
 check(party.start_round("soccer","unity",{"format":"practice","warmup":true,"participants":cards,"arena_camera":"shared"}),"hands-on warmup begins")
 await create_timer(1.0).timeout
 await capture("soccer-warmup")
 var coach: Control=party._hud.get_node("WarmupCoach")
 check(coach.showing() and coach.progress_labels.size()==2,"warmup shows individual action progress")
 coach.begin_match();await create_timer(3.6).timeout
 var rider: Node3D=host.me()
 Input.action_press("move_forward",.6)
 await create_timer(1.4).timeout
 rider.dive(Vector2(-rider.global_basis.z.x,-rider.global_basis.z.z)*8)
 await create_timer(.55).timeout
 Input.action_release("move_forward")
 var recorded: Array=party.moments().frames.duplicate(false)
 check(recorded.size()>=4,"native physics motion recorded for replay")
 party._finish();await frames(2)
 if is_instance_valid(party._replay):party._replay.finish()
 var replay: Node=load("res://party/moment_replay.gd").new();replay.name="ReviewReplay";replay.party=party;party.add_child(replay)
 var transform_before: Transform3D=rider.global_transform
 replay.begin({"frames":recorded,"actor":party._id(rider),"title":"Movement review","interval":.14})
 check(replay.active() and root.disable_3d,"replay has exclusive world rendering")
 await capture("physical-highlight")
 await create_timer(1.2).timeout
 await capture("physical-highlight-impact")
 replay.finish();await frames(3)
 check(not replay.active() and rider.visible and rider.global_position.distance_to(transform_before.origin)<.25,"skip restores unchanged gameplay and visibility")
 await capture("results")
 party.open_menu();await frames(10)
 var panel: Control=party.panel
 panel.get_meta("participant_cards").edit(0);await frames(30)
 await capture("saved-rider-editor")
 var report: Dictionary={"rendered":true,"checks":checks,"failures":failures,"captures":captures,"scope":"Actual native UI and recorded physical-motion rendering; scripted transitions, not human play or performance evidence."}
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 if is_instance_valid(party._replay):party._replay.finish()
 replay.finish();party._close_menu();paused=false;host.free();await frames(3)
 print("B89_UI_NATIVE_RESULT checks=",checks," failures=",failures)
 quit(1 if failures else 0)
