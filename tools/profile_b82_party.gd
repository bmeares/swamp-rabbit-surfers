extends SceneTree
# Real title-to-Party bootstrap and sustained gameplay; isolated userdata required.
var host: Node
var party: Node
var output := "/tmp/srs-b82-profile"
var kind := "soccer"
var quality := "Ultra"
var resolution := "Native"
var count := 6
var samples: Array = []
var sampling := false
var report: Dictionary = {}
func _initialize(): call_deferred("run")
func frame(ms: float, spans: Dictionary):
 if not sampling: return
 samples.append({"ms":ms,"spans":spans.duplicate(),"gpu":RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),"render_cpu":RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)})
func mean(values: Array) -> float:
 return values.reduce(func(a,b):return a+b,0.0)/maxi(1,values.size())
func percentile(values: Array, fraction: float) -> float:
 if values.is_empty(): return 0.0
 var ordered:=values.duplicate();ordered.sort()
 return float(ordered[mini(ordered.size()-1,int(ordered.size()*fraction))])
func measure(label: String, seconds: float):
 samples.clear();sampling=true
 var began:=Time.get_ticks_usec()
 await create_timer(seconds).timeout
 sampling=false
 var elapsed: float=(Time.get_ticks_usec()-began)/1000000.0
 var times:=samples.map(func(row):return row.ms)
 var sums: Dictionary={}
 for row in samples:
  for key in row.spans: sums[key]=float(sums.get(key,0))+float(row.spans[key])
 for key in sums: sums[key]/=maxi(1,samples.size())
 var result: Dictionary={"label":label,"frames":samples.size(),"seconds":elapsed,"fps":samples.size()/maxf(.001,elapsed),"p50_ms":percentile(times,.5),"p95_ms":percentile(times,.95),"p99_ms":percentile(times,.99),"max_ms":percentile(times,1),"over_50ms":times.filter(func(ms):return ms>50).size(),"over_100ms":times.filter(func(ms):return ms>100).size(),"gpu_mean_ms":mean(samples.map(func(row):return row.gpu)),"render_cpu_mean_ms":mean(samples.map(func(row):return row.render_cpu)),"draws_mean":mean(samples.map(func(row):return row.draws)),"primitives_mean":mean(samples.map(func(row):return row.primitives)),"spans_mean_ms":sums,"nodes":root.get_tree().get_node_count(),"phase":party.state.get("phase",""),"scale":root.scaling_3d_scale,"camera_view":party.camera_view()}
 report.cases.append(result)
 print("B82_CASE ",JSON.stringify(result))
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(label+".png"))
 save_report()
func save_report():
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
  elif arg.begins_with("--kind="): kind=arg.trim_prefix("--kind=")
  elif arg.begins_with("--quality="): quality=arg.trim_prefix("--quality=")
  elif arg.begins_with("--resolution-choice="): resolution=arg.trim_prefix("--resolution-choice=")
  elif arg.begins_with("--players="): count=clampi(int(arg.trim_prefix("--players=")),2,6)
 DirAccess.make_dir_recursive_absolute(output)
 if DisplayServer.get_name()=="headless": quit(77);return
 root.show()
 root.grab_focus()
 var focus_wait:=Time.get_ticks_msec()
 while not FileAccess.file_exists(output.path_join("focus-ready")):
  if Time.get_ticks_msec()-focus_wait>30000: push_error("Benchmark never gained Gamescope focus");quit(3);return
  await create_timer(.05).timeout
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 root.size=Vector2i(1280,800)
 load("res://world/env.gd").save_quality(quality)
 load("res://ui/display_prefs.gd").write("render_resolution",resolution)
 var perf: Node=root.get_node("PerfTelemetry");perf.on_frame=frame
 RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await process_frame;await process_frame
 seed(8201)
 host.begin_party();party=host.competitive_party()
 var cards: Array=[{"type":"human","id":"1"}]
 for index in count-1: cards.append({"type":"bot","difficulty":"normal"})
 var config: Dictionary={"format":"practice","season":"summer","duration":120,"participants":cards,"arena_camera":"shared"}
 report={"quality":quality,"resolution":resolution,"participants":count,"renderer":RenderingServer.get_current_rendering_method(),"version":ProjectSettings.get_setting("application/config/version"),"engine":Engine.get_version_info().string,"cases":[]}
 var began:=Time.get_ticks_msec()
 print("B82_LOADING_BEGIN kind=",kind," at=",began)
 var started: bool=await host.launch_party(kind,"unity",config)
 report.load_ms=Time.get_ticks_msec()-began
 report.ready=started and host.world_ready and host.me()!=null and party.state.get("phase","")=="countdown"
 print("B82_LOADING_END ",JSON.stringify({"load_ms":report.load_ms,"ready":report.ready,"nodes":get_node_count()}))
 save_report()
 if not report.ready: quit(2);return
 # First-event costs belong to the test; don't hide them behind a long warmup.
 await measure(kind+"-first-20s",20.0)
 await measure(kind+"-steady-20s",20.0)
 var next: String="baseball" if kind=="soccer" else "soccer"
 var transition:=Time.get_ticks_msec()
 party.start_round(next,"unity",config)
 report.transition_ms=Time.get_ticks_msec()-transition
 await measure(next+"-first-20s",20.0)
 await measure(next+"-steady-20s",20.0)
 report.completed=true;save_report()
 print("B82_PROFILE_COMPLETE ",output)
 party.stop_round();perf.on_frame=Callable()
 host.queue_free();await process_frame;quit(0)
