extends "res://../tools/render_b57_party_camera.gd"
func settle(at: Vector3):
 var start:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-start<15000:
  await frames(3)
  if Time.get_ticks_msec()-start>4000 and host.get_node("World").ring_progress(Vector2(at.x,at.z),90,true)>=.999: break
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots=ProjectSettings.globalize_path("res://../build/b77-review")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames()
 host.save={"bucks":1000,"owned":[],"found":[],"free_play":true,"new_slot":true}
 await host.begin(false)
 await frames()
 check(not host.cutscenes or not host.cutscenes.active(),"fresh Free Play has no opening sequence")
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 host.env.set_hour(14.5); host.env.frozen=true
 party=host.competitive_party()
 party.open_menu(); await capture("party-lobby")
 var format: OptionButton=party.panel.find_child("CircuitFormat",true,false)
 check(format.selected==(4 if party._last_config.get("crew_team",false) else 3),"recommended party or remembered team cup is selected")
 format.selected=4; format.item_selected.emit(4); await capture("team-picnic-lobby")
 party._close_menu()
 # Actual local input membership and a shared game camera, no physical-controller claim.
 host.local_coop().join(77,0); await frames()
 check(party.start_round("ctf","unity",{"crew_team":true,"duration":90,"playlist":party.PLAYLIST.team_picnic(),"participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"},{"type":"bot"},{"type":"bot"}]}),"local cooperative match starts")
 party.state.phase="playing"; party._prepare(); await settle(host.me().global_position)
 for id in party._riders():
  var actor: Node3D=party._riders()[id]
  print("B77_POSITION ",id," ",actor.global_position)
  check(absf(actor.global_position.y-host.ground(Vector2(actor.global_position.x,actor.global_position.z)).y)<12,"party rider remains near the arena ground: "+id)
 print("B77_CONFIG ",party.state.config," arena=",party._arena_camera.enabled()," fallback=",party._arena_camera.fallback_reason," current=",root.get_camera_3d().global_position)
 party._hud_text(); await capture("cooperative-ctf")
 party.stop_round(); host.coop.leave_all()
 var rider: Node3D=host.me()
 rider.set_physics_process(false)
 var terrain: Node=host.get_node("World").terrain
 var lake: Vector2=Vector2(-3600,-9200)
 rider.position=Vector3(lake.x,terrain.height(lake.x,lake.y)+1,lake.y)
 host.get_node("World").stream_focus=lake
 var camera:=Camera3D.new(); host.add_child(camera)
 camera.position=Vector3(-3520,terrain.height(-3520,-9080)+65,-9080)
 camera.look_at(Vector3(-3620,terrain.height(-3620,-9200),-9200)); camera.make_current()
 await settle(rider.position); await capture("furman-water")
 camera.free()
 rider.position=host.ground(Vector2(-20,50))+Vector3.UP
 follow(rider); await settle(rider.position)
 var photo: Node=root.get_node("Interact").explore.photo
 if photo.enter():
  photo.focal=photo.MM_MIN
  await frames(30)
  check(is_equal_approx(photo.cam.fov,65.0),"photo wide angle renders at gameplay FOV")
  check(not photo.chrome.get_node("WideAngle").get_global_rect().intersects(photo.chrome.get_node("HidePlayer").get_global_rect()),"photo controls do not overlap")
  await capture("wide-photo")
  photo.exit(); await frames(30)
 print("B77_RENDER failures=",failures)
 quit(failures)
