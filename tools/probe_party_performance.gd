extends SceneTree
func _initialize(): call_deferred("run")
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
 load("res://world/env.gd").save_quality("High")
 var host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 host._offline()
 if host.menus.title_ui: host.menus.hide_title()
 host.set_free_play(true)
 root.disable_3d=false; host.get_node("World").visible=true
 host.env.set_render_resolution("Auto")
 root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
 var party: Node=host.competitive_party()
 party.start_round("shootout","unity",{"participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}],"score_target":30,"duration":120,"course_vote":false})
 await create_timer(8).timeout
 root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
 await create_timer(1).timeout
 var times: Array[float]=[]
 var draws:=0.0; var primitives:=0.0
 var start:=Time.get_ticks_usec(); var last:=start
 while Time.get_ticks_usec()-start<10000000:
  await process_frame
  draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
  primitives+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
  var now:=Time.get_ticks_usec(); times.append((now-last)/1000.0); last=now
 var elapsed: float=(last-start)/1000000.0
 times.sort()
 print("PARTY_PERF ",JSON.stringify({"quality":"High","scale":root.scaling_3d_scale,"draws_mean":draws/times.size(),"primitives_mean":primitives/times.size(),"viewport":str(root.size),"participants":party.state.roster.size(),"bots":party._bots.actors.size(),"frames":times.size(),"fps":times.size()/elapsed,"p50_ms":times[times.size()/2],"p95_ms":times[int(times.size()*.95)],"max_ms":times[-1],"phase":party.state.phase}))
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("/tmp/srs-party-perf-b56.png")
 var valid: bool=not root.disable_3d and primitives/times.size()>10000
 party.stop_round(); host.queue_free(); await process_frame; quit(0 if valid else 1)
