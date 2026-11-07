extends "res://../tools/render_b57_party_camera.gd"
var saved_time: Dictionary
func wait_world(at: Vector3,seconds:=8.0):
 var start:=Time.get_ticks_msec()
 var world: Node=host.get_node("World")
 while Time.get_ticks_msec()-start<seconds*1000:
  world.terrain.stream(Vector2(at.x,at.z)); world.stream([Vector2(at.x,at.z)],2.0)
  await frames(3)
  if Time.get_ticks_msec()-start>2500 and world.ring_progress(Vector2(at.x,at.z),100,true)>=.999: break
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots=ProjectSettings.globalize_path("res://../build/b78-review/gameplay")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(); host._offline(); await frames()
 if host.menus.title_ui: host.menus.hide_title()
 if host.cutscenes: host.cutscenes.set_process(false)
 root.disable_3d=false; host.get_node("World").visible=true
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 host.env.set_hour(14.5); host.env.frozen=false; saved_time=host.env.state()
 party=host.competitive_party(); host.set_physics_process(false)
 for kind in ["crown_chase","manhunt","ctf","soccer","bumper","rabbit_rally","baseball","platform_climb","jetpack_race"]:
  start(kind)
  await wait_world(host.me().global_position)
  var module=party._game_module()
  var camera:=Camera3D.new(); host.add_child(camera); camera.fov=62; camera.far=3000
  var player: Node3D=host.me()
  if kind in ["crown_chase","ctf","soccer"]:
   var center: Vector3=party._ground(Vector2(-950,-455))
   camera.position=center+Vector3(60,55,70); camera.look_at(center)
  elif kind=="manhunt":
   camera.position=player.global_position+Vector3(7,8,13); camera.look_at(player.global_position+Vector3(0,1,-10))
  elif kind=="bumper":
   camera.position=party.TOWER+Vector3(29,34,34); camera.look_at(party.TOWER)
  elif kind=="platform_climb":
   var center:=Vector3(-950,module.floor_y,-455)
   var index:=0
   for actor in party._riders().values():
    actor.position=center+Vector3((index%3-1)*9,4+(index/3)*5,(index%2)*8); index+=1
   camera.position=center+Vector3(41,35,48); camera.look_at(center+Vector3.UP*5)
  elif kind=="rabbit_rally":
   var direction: Vector3=-player.global_basis.z
   camera.position=player.global_position-direction*15+Vector3.UP*9; camera.look_at(party.rings[1]+Vector3.UP*2)
  elif kind=="baseball":
   camera.position=player.global_position+module.field.basis*Vector3(5,4,10); camera.look_at(module.plate(2)-module.field.basis.z*8)
   party.state.elapsed=1.8; module.tick(.01,party._riders())
  else:
   var direction: Vector3=-player.global_basis.z
   camera.position=player.global_position-direction*7+Vector3.UP*4; camera.look_at(party.rings[0])
  camera.make_current(); await capture(kind)
  party._hud.hide(); await frames(2)
  await RenderingServer.frame_post_draw
  var preview: Image=root.get_texture().get_image(); preview.resize(640,400,Image.INTERPOLATE_LANCZOS)
  preview.save_png(shots.path_join(kind+"-preview.png")); party._hud.show()
  camera.free()
  # Actual physical simulation for bots and the human, with ordinary Party tick ownership.
  for actor in party._riders().values(): actor.set_physics_process(true)
  party.set_physics_process(true)
  var start_ms:=Time.get_ticks_msec()
  while Time.get_ticks_msec()-start_ms<4500: await frames(2)
  freeze()
  for id in party._riders():
   var actor: Node3D=party._riders()[id]
   check(actor.global_position.is_finite(),kind+" finite moving rider "+id)
   if kind=="baseball": check(actor.global_position.distance_to(module.plate(party.state.roster.keys().find(id)))<3,"batter stays at plate "+id)
  if kind=="platform_climb": check(player.velocity.y!=0 or player.global_position.y>module.floor_y+2,"live trampoline repeatedly launches rider")
  party.stop_round(); await frames(2)
  check(host.env.season==saved_time.season and host.env.frozen==saved_time.frozen and absf(host.env.hour-float(saved_time.hour))<.03,"round restores the exploration clock "+kind)
 # Lobby uses the newly rendered previews after source copies them into assets.
 party.open_menu(); await capture("lobby"); party._close_menu()
 print("B78_NATIVE_RESULT failures=",failures)
 host.queue_free(); await frames(3)
 quit(failures)
