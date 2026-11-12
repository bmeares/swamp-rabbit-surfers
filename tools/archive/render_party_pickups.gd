extends "res://../tools/check_party_world.gd"
# ARCHIVED b93: extends check_party_world.gd (archived b93): ring-race / weapon-rack pickup stations no longer exist; Cup pickups render in render_cup_items_finish
# Native full-frame review of actual Party pickup models and contextual prompts.
func capture_pickup(id: String, station: Dictionary):
 host.me().global_position=station.at+Vector3(-3,0,0)
 if not await ensure_at(Vector2(station.at.x,station.at.z)): return
 host.me().global_position=station.at+Vector3(-3,0,0)
 party._station_prompts()
 party._hud_text()
 party._arena_camera.set_process(false)
 party._arena_camera.set_physics_process(false)
 audit_camera.global_position=station.at+Vector3(4.8,2.7,5.5)
 audit_camera.look_at(station.at+Vector3.UP*.8)
 audit_camera.current=true
 var until:=Time.get_ticks_msec()+6000
 while Time.get_ticks_msec()<until:
  DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
  root.size=Vector2i(1280,800)
  await frames(2)
 await RenderingServer.frame_post_draw
 var image: Image=root.get_texture().get_image()
 check(image.get_size()==Vector2i(1280,800),"native pickup framebuffer "+id)
 image.save_png(shots.path_join(id+".png"))
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 if shots=="": shots="res://../build/party-pickups-review"
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://world/env.gd").save_quality("Basic")
 load("res://world/env.gd").save_render_resolution("1080p")
 host=load("res://main.tscn").instantiate()
 root.add_child(host)
 await frames(2)
 host._offline()
 await frames(3)
 if host.menus.title_ui: host.menus.hide_title()
 root.disable_3d=false
 host.set_process(false)
 host.set_physics_process(false)
 w=host.get_node("World")
 party=host.competitive_party()
 party.set_physics_process(false)
 audit_camera=Camera3D.new()
 audit_camera.fov=58
 root.add_child(audit_camera)
 load("res://ui/input_prompts.gd").last_device="pad"
 for rider in host.local_riders(): rider.set_physics_process(false)
 party.start_round("race","falls",{"participants":[{"type":"human","id":str(host.me().name)},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]})
 party.state.phase="playing"
 await capture_pickup("picnic_controller",party.stations[1])
 load("res://ui/input_prompts.gd").last_device="kb"
 await capture_pickup("picnic_keyboard",party.stations[1])
 party.stop_round()
 party.start_round("shootout","falls",{"participants":[{"type":"human","id":str(host.me().name)},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]})
 party.state.phase="playing"
 load("res://ui/input_prompts.gd").last_device="pad"
 await capture_pickup("foam_loan",party.stations[0])
 await capture_pickup("bike_loan",party.stations[1])
 await capture_pickup("skates_loan",party.stations[3])
 await capture_pickup("scooter_loan",party.stations[5])
 party.stop_round()
 print("PARTY_PICKUPS failures=",fails)
 quit(1 if fails else 0)
