extends SceneTree
# Native GPU benchmark. Always run with a temporary XDG_DATA_HOME (see docs/PERF.md).
# -- --quality=Ultra --seconds=35 --cap=120 --output=/absolute/report.json
# Camera follows a ground-level rider; frame samples use wall time, not engine maxima.
const ROUTE = [Vector2(-25,66),Vector2(140,-495),Vector2(-166,-282),Vector2(-448,-301),Vector2(-730,-409),Vector2(-1008,-543),Vector2(-1347,-939),Vector2(-1811,-2149)]
class Mark extends Node:
	var data: Dictionary
	var first := false
	func _process(_dt):
		if first: data.start = Time.get_ticks_usec()
		else: data.process = Time.get_ticks_usec() - data.get("start", Time.get_ticks_usec())
	func _physics_process(_dt):
		if first: data.physics_start = Time.get_ticks_usec()
		else: data.physics = data.get("physics", 0) + Time.get_ticks_usec() - data.get("physics_start", Time.get_ticks_usec())
var host: Node
var chase: Camera3D
var world: Node
var marks := {}
var report := {}
var output := "user://logs/world_profile.json"
var seconds := 35.0
var quality := "Ultra"
var cap := 120
var width := 1920
var height := 1080
var render_resolution := "Native"
var sample_on := false
var spans := {}
var frame_spans := {}
var ablations := true
var timing_only := false
var light_profile := false
var cars_only := false
var bridge_only := false
func _initialize(): call_deferred("run")
func pct(values: Array, q: float) -> float:
	if values.is_empty(): return 0.0
	var sorted := values.duplicate(); sorted.sort()
	return snappedf(float(sorted[mini(sorted.size()-1,int(sorted.size()*q))]),.001)
func mean(values: Array) -> float:
	return values.reduce(func(a,b): return a+b,0.0)/maxi(1,values.size())
func pipes() -> Array:
	var values := []
	for kind in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		values.append(RenderingServer.get_rendering_info(kind))
	return values
func run():
	if DisplayServer.get_name() == "headless": quit(1); return
	for arg in OS.get_cmdline_user_args():
		var val: String = arg.get_slice("=",1)
		if arg.begins_with("--quality="): quality=val
		elif arg.begins_with("--seconds="): seconds=float(val)
		elif arg.begins_with("--cap="): cap=int(val)
		elif arg.begins_with("--width="): width=int(val)
		elif arg.begins_with("--height="): height=int(val)
		elif arg.begins_with("--render="): render_resolution=val
		elif arg.begins_with("--output="): output=val
		elif arg=="--no-ablations": ablations=false
		elif arg=="--timing-only": timing_only=true
		elif arg=="--light-profile": light_profile=true
		elif arg=="--cars-only": cars_only=true
		elif arg=="--bridge-only": bridge_only=true
	if light_profile:
		root.get_node("PerfTelemetry")._measure=false
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),false)
	seed(24601)
	load("res://ui/display_prefs.gd").write("fullscreen",false)
	load("res://world/env.gd").save_quality(quality)
	load("res://world/env.gd").save_render_resolution(render_resolution)
	host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
	await host.begin(false)
	world=host.get_node("World")
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(width,height)); root.size=Vector2i(width,height)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=cap
	host.env.set_render_resolution(render_resolution); host.env.set_hour(14.5); host.env.frozen=true
	host.me().set_physics_process(false)
	host.me().physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	chase=Camera3D.new(); chase.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	host.add_child(chase); chase.make_current()
	for first in [true,false]:
		var marker:=Mark.new(); marker.data=marks; marker.first=first
		marker.process_priority=-1000000 if first else 1000000
		marker.process_physics_priority=marker.process_priority
		root.add_child(marker)
	root.get_node("PerfTelemetry").on_frame=func(_ms, values):
		frame_spans=values
		if sample_on:
			for key in values: spans[key]=spans.get(key,0.0)+values[key]
	if timing_only: root.get_node("PerfTelemetry").set_process(false)
	report={"header":root.get_node("PerfTelemetry").header(),"version":ProjectSettings.get_setting("application/config/version"),"quality":quality,"route":ROUTE.map(func(p): return [p.x,p.y]),"phases":{}}
	if bridge_only:
		host.content.st().done.append("q_shannon_tour")
		host.content.spawn_npcs()
		var mary_position: Vector3=host.content.npcs.mary_mcgowan.global_position
		await host.teleport(mary_position+Vector3(-2,.3,2),true)
		await create_timer(8.0).timeout
		chase.global_position=Vector3(30,5,-9); chase.look_at(Vector3(-23,4.5,-49))
		await create_timer(3.0).timeout
		root.get_texture().get_image().save_png(output.get_base_dir().path_join("bridge.png"))
		# A separate diagnostic view removes vegetation to expose all three arches.
		var trees:=[]
		for node in world.find_children("nature_*","MultiMeshInstance3D",true,false):
			if node.visible: trees.append(node); node.visible=false
		await create_timer(1.0).timeout
		root.get_texture().get_image().save_png(output.get_base_dir().path_join("bridge_clear.png"))
		for node in trees:
			if is_instance_valid(node): node.visible=true
		mary_position=host.content.npcs.mary_mcgowan.global_position
		var target: Vector3=mary_position+Vector3.UP
		chase.global_position=target+Vector3(-5,1,7); chase.look_at(target)
		await create_timer(3.0).timeout
		root.get_texture().get_image().save_png(output.get_base_dir().path_join("mary.png"))
		report.mary_position=[mary_position.x,mary_position.y,mary_position.z]
		finish(); return
	if cars_only:
		await place(Vector2(111.5,-360.8))
		# Let streaming settle before changing visuals; otherwise later phases can
		# include additional buildings and invalidate the isolated comparison.
		await create_timer(30.0).timeout
		await measure("cars_visible",15.0)
		var traffic: Node3D=root.get_node("Crowd").traffic
		var parked:=[]
		for node in world.find_children("parked_*","MultiMeshInstance3D",true,false):
			if node.visible: parked.append(node); node.visible=false
		traffic.visible=false
		report.car_ablation={"moving":traffic.cars.size(),"parked_batches":parked.size(),"simulation_running":root.get_node("Crowd").is_physics_processing()}
		await create_timer(2.0).timeout
		await measure("no_car_visuals",15.0)
		traffic.visible=true
		for node in parked:
			if is_instance_valid(node): node.visible=true
		await create_timer(2.0).timeout
		await measure("cars_restored",15.0)
		finish(); return
	await place(ROUTE[0])
	await measure("idle",8.0)
	await measure("ride",seconds,24.3)
	await place(ROUTE[0])
	await measure("fast",seconds,60.0)
	await place(Vector2(111.5,-360.8))
	await measure("main_street",8.0)
	if not ablations:
		finish(); return
	root.scaling_3d_scale=.5
	await create_timer(2.0).timeout
	await measure("half_resolution",8.0)
	root.scaling_3d_scale=1.0
	host.env.sun.shadow_enabled=false; host.env.moon.shadow_enabled=false
	await create_timer(2.0).timeout
	await measure("no_shadows",8.0)
	host.env.apply(quality)
	var nature_visible:=[]
	for node in world.find_children("nature_*","MultiMeshInstance3D",true,false):
		if node.visible: nature_visible.append(node); node.visible=false
	await create_timer(2.0).timeout
	await measure("no_nature",8.0)
	for node in nature_visible:
		if is_instance_valid(node): node.visible=true
	host.env.world_env.environment.sdfgi_enabled=false
	await create_timer(2.0).timeout
	await measure("no_sdfgi",8.0)
	finish()
func finish():
	# Use the game's own immediate Quit path. Godot 4.8 beta can crash while
	# tearing down large skinned worlds; teardown is not part of frame timing.
	report.complete=true
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("WORLD_PROFILE_DONE ",output)
	host.quit_now()
func place(at: Vector2):
	host.teleport(host.ground(at))
	while host.travel_pending: await process_frame
	host.me().rotation.y=0.0
	var until:=Time.get_ticks_msec()+8000
	while Time.get_ticks_msec()<until:
		follow_camera()
		await process_frame
func follow_camera():
	var target: Vector3=host.me().global_position+Vector3.UP*1.6
	chase.global_position=target+host.me().global_basis.z*6.0+Vector3.UP*2.0
	chase.look_at(target,Vector3.UP)
	chase.make_current()
func ride(distance: float):
	var leg:=1
	while leg<ROUTE.size()-1 and distance>ROUTE[leg-1].distance_to(ROUTE[leg]):
		distance-=ROUTE[leg-1].distance_to(ROUTE[leg]); leg+=1
	var a: Vector2=ROUTE[leg-1]; var b: Vector2=ROUTE[leg]
	var at:=a.lerp(b,clampf(distance/a.distance_to(b),0,1))
	host.me().global_position=host.ground(at,false,true,host.me().global_position.y)+Vector3.UP*.3
	host.me().rotation.y=atan2(-(b-a).x,-(b-a).y)
	host.me().velocity=Vector3.ZERO
	host.me().speed=24.3
func measure(label: String, duration: float, speed := 0.0):
	var frames:=[]; var cpu:=[]; var physics:=[]; var gpu:=[]; var render_cpu:=[]; var draws:=[]; var prims:=[]; var hitches:=[]
	spans={}; sample_on=true
	var vp:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp,not timing_only and not light_profile)
	var pipeline0:=pipes()
	var start:=Time.get_ticks_usec(); var previous:=start
	print("WORLD_PROFILE_BEGIN ",label)
	while Time.get_ticks_usec()-start<duration*1000000.0:
		if speed>0: ride(speed*float(Time.get_ticks_usec()-start)/1000000.0)
		# A dedicated chase camera keeps this deterministic without depending on
		# the normal physics callback (disabled while the route controls position).
		follow_camera()
		var cam:=root.get_camera_3d()
		if cam==null or not cam.global_transform.is_finite() or not host.me().global_position.is_finite() or cam.global_position.distance_to(host.me().global_position)>30.0:
			push_error("Benchmark camera lost the rider"); quit(1); return
		await process_frame
		var now:=Time.get_ticks_usec(); var ms:=float(now-previous)/1000.0; previous=now
		frames.append(ms); cpu.append(marks.get("process",0)/1000.0); physics.append(marks.get("physics",0)/1000.0); marks.physics=0
		if not timing_only and not light_profile:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp)+RenderingServer.get_frame_setup_time_cpu())
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		if ms>33.3: hitches.append({"ms":ms,"spans":frame_spans.duplicate(),"pos":[host.me().global_position.x,host.me().global_position.z]})
	sample_on=false
	var pipeline1:=pipes()
	for i in pipeline1.size(): pipeline1[i]-=pipeline0[i]
	var avg_spans:={}
	for key in spans: avg_spans[key]=spans[key]/frames.size()
	hitches.sort_custom(func(a,b): return a.ms>b.ms)
	var result:={"fps":1000.0/mean(frames),"frames":frames.size(),"p50_ms":pct(frames,.5),"p95_ms":pct(frames,.95),"p99_ms":pct(frames,.99),"max_ms":pct(frames,1.0),"over_33_ms":hitches.size(),"over_100_ms":frames.filter(func(ms): return ms>100).size(),"process_mean_ms":mean(cpu),"process_p95_ms":pct(cpu,.95),"physics_mean_ms":mean(physics),"gpu_mean_ms":mean(gpu),"render_cpu_mean_ms":mean(render_cpu),"draws_p95":pct(draws,.95),"prims_p95":pct(prims,.95),"pipelines_canvas_mesh_surface_draw_specialization":pipeline1,"spans_mean_ms":avg_spans,"hitches":hitches.slice(0,20),"window":[root.size.x,root.size.y],"scale":root.scaling_3d_scale}
	report.phases[label]=result
	print("WORLD_PROFILE ",label," ",JSON.stringify(result))
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	if label in ["idle","main_street"]:
		var shot:=root.get_texture().get_image()
		result.output_px=[shot.get_width(),shot.get_height()]
		shot.save_png(output.get_base_dir().path_join(label+".png"))
