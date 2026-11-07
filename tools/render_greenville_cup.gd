extends "res://../tools/render_b57_party_camera.gd"
# Native actual-city evidence. Run with isolated XDG_DATA_HOME on the review GPU.
# -- --shots=/absolute/output [--only=trail_sprint,market_relay]
# Preview PNGs are written under OUTPUT/previews; source assets are never overwritten.
const EVENTS:=["trail_sprint","soccer","baseball","market_relay","manhunt"]
var selected: Array=[]
var manifest: Array=[]
func freeze():
 super.freeze()
 if is_instance_valid(party._bots): party._bots.set_physics_process(false)
 var box: Node=party.toybox(); box.set_physics_process(false)
 for body in box._bodies.values():
  if is_instance_valid(body): box._set_frozen(body,true)
func boot():
 if DisplayServer.get_name()=="headless": push_error("Use the native review display for Greenville captures."); return false
 shots=ProjectSettings.globalize_path("res://../build/b80-review/greenville")
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
  if arg.begins_with("--only="): selected=arg.trim_prefix("--only=").split(",")
 DirAccess.make_dir_recursive_absolute(shots.path_join("previews"))
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 load("res://player/feel_prefs.gd").set_first_person(false)
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(); host._offline(); host.party_session=true; await frames()
 if host.menus.title_ui: host.menus.hide_title()
 if host.cutscenes: host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 root.disable_3d=false; host.get_node("World").visible=true
 party=host.competitive_party(); freeze()
 return true
func humans(count: int):
 party.stop_round(); host.local_coop().leave_all(); await frames(3)
 while host.local_riders().size()<count:
  var joined: Dictionary=host.local_coop().join(70+host.local_riders().size(),0)
  check(not joined.is_empty(),"join actual local rider "+str(host.local_riders().size()))
  if joined.is_empty(): return false
  await frames(3)
 freeze(); return true
func crew() -> Array:
 var cards: Array=[]
 for rider in host.local_riders(): cards.append({"type":"human","id":party._id(rider)})
 while cards.size()<maxi(4,host.local_riders().size()): cards.append({"type":"bot","difficulty":"normal"})
 return cards
func wait_city():
 var world: Node=host.get_node("World"); var at: Vector3=host.me().position; var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<20000:
  world.terrain.stream(Vector2(at.x,at.z)); world.stream([Vector2(at.x,at.z)],2)
  await frames(3)
  if Time.get_ticks_msec()-began>2000 and world.ring_progress(Vector2(at.x,at.z),100,true)>=.999: break
func begin_event(kind: String,view:="shared"):
 check(party.start_round(kind,"downtown" if kind in ["market_relay","manhunt"] else "unity",{"format":"practice","arena_camera":view,"participants":crew()}),"native actual-city start "+kind)
 freeze(); await wait_city()
 party.state.phase="playing"; party._prepare()
 party.toybox().set_physics_process(true)
 for rider in party._riders().values(): rider.set_physics_process(true)
 party._bots.set_physics_process(true); party.set_physics_process(true)
 for index in 65: await physics_frame
 freeze()
 for id in party._riders(): check(party._riders()[id].position.is_finite(),kind+" finite actual moving actor "+str(id))
 party._hud_text()
func preview(kind: String):
 var player: Node3D=host.me(); var center: Vector3=player.position
 var module: RefCounted=party._game_module()
 var camera:=Camera3D.new(); camera.fov=62; camera.far=3000; host.add_child(camera)
 var offset:=Vector3(11,8,16); var target:=center+Vector3.UP*1.2
 if kind=="soccer": center=module.ball_start(); offset=Vector3(-31,25,36); target=center
 elif kind=="baseball": offset=module.baseball().field.basis*Vector3(12,8,16); target=center-module.baseball().field.basis.z*12+Vector3.UP
 elif kind=="trail_sprint":
  var objective: Dictionary=module.guidance_target(party._id(player)); var forward: Vector3=objective.get("at",center-player.global_basis.z*12)-center; forward.y=0
  if forward.length_squared()<.1: forward=-player.global_basis.z
  forward=forward.normalized(); offset=-forward*7+Vector3.UP*2.8+forward.cross(Vector3.UP)*1.5; target=center+forward*6+Vector3.UP
 elif kind=="market_relay":
  var forward: Vector3=module.points[1]-module.points[0]; forward.y=0
  if forward.length_squared()<.1: forward=-player.global_basis.z
  forward=forward.normalized(); offset=-forward*7+Vector3.UP*3; target=center+forward*7+Vector3.UP*1.2
 elif kind=="greenville_race": offset=player.global_basis.z*6+Vector3.UP*3;target=center-player.global_basis.z*8+Vector3.UP*1.2
 elif kind=="manhunt": offset=Vector3(7,5,11); target=center-player.global_basis.z*7+Vector3.UP
 host.coop.set_party_view(1); host.coop._process(0); root.disable_3d=false
 var coop_processing: bool=host.coop.is_processing()
 host.coop.set_process(false) # Its regular pill refresh would re-show P2 after CanvasLayers are hidden.
 camera.position=center+offset; camera.look_at(target); camera.make_current(); camera.reset_physics_interpolation()
 var hidden: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false): hidden.append({"ref":weakref(layer),"visible":layer.visible}); layer.visible=false
 for control: Control in host.coop.find_children("*","Control",true,false): hidden.append({"ref":weakref(control),"visible":control.visible}); control.visible=false
 await frames(8); await RenderingServer.frame_post_draw
 var image: Image=root.get_texture().get_image(); check(image!=null and not image.is_empty(),kind+" captures actual framebuffer")
 if image and not image.is_empty():
  image.save_png(shots.path_join(kind+"-city.png")); image.resize(640,400,Image.INTERPOLATE_LANCZOS)
  var path:=shots.path_join("previews").path_join(kind+".png"); check(image.save_png(path)==OK,kind+" writes640x400preview")
  manifest.append({"kind":kind,"path":path,"size":[640,400],"humans":host.local_riders().size(),"venue":party.state.venue,"camera":str(camera.global_transform)})
  FileAccess.open(shots.path_join("manifest.json"),FileAccess.WRITE).store_string(JSON.stringify(manifest,"  "))
  print("GREENVILLE_PREVIEW_READY ",path)
 for row in hidden:
  var layer=row.ref.get_ref()
  if is_instance_valid(layer): layer.visible=row.visible
 host.coop.set_process(coop_processing)
 camera.free(); party._arena_camera.sync(); party._hud_text()
func run():
 if not await boot(): quit(1); return
 if not await humans(2): quit(1); return
 for kind in EVENTS:
  if not selected.is_empty() and kind not in selected: continue
  await begin_event(kind); await preview(kind); party.stop_round(); await frames(3)
 party._last_config={}; party.open_menu()
 var cards=party.panel.get_meta("participant_cards"); var deadline:=Time.get_ticks_msec()+25000
 while Time.get_ticks_msec()<deadline and (cards.portraits.busy or not cards.portraits.queue.is_empty()): await process_frame
 await capture("current-lobby-2humans"); party._close_menu()
 print("GREENVILLE_RENDER_RESULT failures=",failures)
 party.stop_round(); host.coop.leave_all(); host.queue_free(); await frames(4); quit(failures)
