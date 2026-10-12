extends SceneTree
func _initialize(): call_deferred("run")
func frames(count: int):
 for i in count: await process_frame
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 var host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(2); host._offline(); await frames(3)
 if host.menus.title_ui: host.menus.hide_title()
 var world=host.get_node("World"); root.disable_3d=false; world.visible=true
 host.env.set_hour(14.5); host.env.frozen=true; host.env.set_render_resolution("Auto")
 var party: Node=host.competitive_party()
 var seats: Array=[{"type":"human","id":"1"}]
 while seats.size()<6: seats.append({"type":"bot","difficulty":"normal"})
 party.start_round("manhunt","unity",{"participants":seats,"duration":120,"arena_camera":"shared"})
 var started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-started<45000:
  await frames(2)
  if world.ring_progress(Vector2(-950,-455),100,true)>=.999 and Time.get_ticks_msec()-started>6000: break
 root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 await create_timer(1.0).timeout
 var visuals: Dictionary={}; var phases: Dictionary={}
 for id in party._bots.actors:
  var rider: Node=party._bots.actors[id]
  visuals[id]=rider.visual.get_instance_id()
  phases[id]=rider.rider_anim.current_animation_position
 var times: Array[float]=[]; var draws:=0.0; var primitives:=0.0; var moving_frames:=0; var animated_frames:=0; var resets:=0
 var begin:=Time.get_ticks_usec(); var last:=begin
 while Time.get_ticks_usec()-begin<10000000:
  await process_frame
  var moving:=0; var animated:=0
  for id in party._bots.actors:
   var rider: Node=party._bots.actors[id]
   if rider.visual.get_instance_id()!=visuals.get(id,0): resets+=1; visuals[id]=rider.visual.get_instance_id()
   if Vector2(rider.velocity.x,rider.velocity.z).length()>.5:
    moving+=1
    if rider.rider_anim.current_animation_position>.02: animated+=1
  if moving>0: moving_frames+=1
  if animated>0: animated_frames+=1
  draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
  primitives+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
  var now:=Time.get_ticks_usec(); times.append((now-last)/1000.0); last=now
 times.sort()
 var elapsed: float=(last-begin)/1000000.0
 print("MANHUNT_NATIVE ",JSON.stringify({"quality":"High","viewport":str(root.size),"scale":root.scaling_3d_scale,"participants":party.state.roster.size(),"bots":party._bots.actors.size(),"phase":party.state.phase,"fps":times.size()/elapsed,"p50_ms":times[times.size()/2],"p95_ms":times[int(times.size()*.95)],"max_ms":times[-1],"draws_mean":draws/times.size(),"primitives_mean":primitives/times.size(),"moving_frames":moving_frames,"animated_frames":animated_frames,"visual_resets":resets,"frames":times.size()}))
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("/tmp/srs-b59-manhunt-follow.png")
 var proof:=Camera3D.new(); host.add_child(proof)
 var center: Vector3=host.ground(Vector2(-950,-455))
 proof.position=center+Vector3(25,27,30); proof.look_at(center+Vector3.UP); proof.make_current()
 await frames(4); await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("/tmp/srs-b59-manhunt-six.png")
 var valid: bool=party.state.roster.size()==6 and moving_frames>0 and animated_frames>0 and resets==0
 party.stop_round(); host.queue_free(); await frames(2); quit(0 if valid else 1)
