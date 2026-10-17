extends SceneTree
# Native GPU stress route, identical script for the previous and current builds.
const ROUTE = [Vector2(-40,49),Vector2(36,-210),Vector2(116,-326),Vector2(-108,-151),Vector2(-700,300),Vector2(-321,905),Vector2(400,300),Vector2(900,-150),Vector2(-40,49)]
var host: Node
func _initialize(): call_deferred("run")
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("Low")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await host.begin(false)
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=120
 host.env.set_render_resolution("720p"); host.env.set_hour(14.5); host.env.frozen=true
 host.me().set_physics_process(false)
 var world: Node=host.get_node("World")
 host.teleport(host.ground(ROUTE[0]))
 while host.travel_pending: await process_frame
 for i in 120: await process_frame
 var total:=0.0
 for i in range(1,ROUTE.size()): total+=ROUTE[i-1].distance_to(ROUTE[i])
 var samples: Array[float]=[]
 var cpu: Array[float]=[]
 var start:=Time.get_ticks_usec(); var previous:=start
 while Time.get_ticks_usec()-start<30000000:
  var traveled:=total*float(Time.get_ticks_usec()-start)/30000000.0
  var leg:=1
  while leg<ROUTE.size()-1 and traveled>ROUTE[leg-1].distance_to(ROUTE[leg]):
   traveled-=ROUTE[leg-1].distance_to(ROUTE[leg]); leg+=1
  var at: Vector2=ROUTE[leg-1].lerp(ROUTE[leg],clampf(traveled/ROUTE[leg-1].distance_to(ROUTE[leg]),0,1))
  host.me().global_position=host.ground(at,false,true,host.me().global_position.y)+Vector3.UP*.3
  host.me().velocity=Vector3.ZERO
  await process_frame
  var now:=Time.get_ticks_usec(); samples.append(float(now-previous)/1000.0); previous=now
  cpu.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
 samples.sort(); cpu.sort()
 var slow:=0
 for frame in samples:
  if frame>33.3: slow+=1
 print("B64_STREAM_GPU ",JSON.stringify({"version":ProjectSettings.get_setting("application/config/version"),"frames":samples.size(),"fps":samples.size()/30.0,"p50_ms":samples[samples.size()/2],"p95_ms":samples[int(samples.size()*.95)],"p99_ms":samples[int(samples.size()*.99)],"max_ms":samples[-1],"over_33_ms":slow,"cpu_p95_ms":cpu[int(cpu.size()*.95)],"stream_metrics":world.get("stream_frame_metrics"),"distance_m":total}))
 quit(0)
