extends SceneTree
# First-mission ride, measured from the first controllable frame, then repeated.
# Run the exported content pack with an isolated XDG_DATA_HOME and native GPU.
const ROUTE := [Vector2(139,-600),Vector2(158,-600),Vector2(111,-361),Vector2(36,-210),Vector2(-40,49)]
var host: Node
var output := "/tmp/srs-b68"
var samples: Array = []
var active := false
var lap := 0
var previous := 0
var distance := 0.0
var total := 0.0
var route: Array = []
var checks: Array = []
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks.append({"okay":ok,"label":label})
	print("B68_CHECK ", "PASS " if ok else "FAIL ",label)
func frame(ms: float, spans: Dictionary):
	if active: samples.append({"lap":lap,"ms":ms,"spans":spans.duplicate(),"pipes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)})
func shot(label: String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(label+".png"))
func view_key():
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_V
	event.keycode=KEY_V
	event.pressed=true
	Input.parse_input_event(event)
	for i in 4: await process_frame
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	await process_frame
func view_pad():
	var event:=InputEventJoypadButton.new()
	event.button_index=JOY_BUTTON_DPAD_LEFT
	event.pressed=true
	Input.parse_input_event(event)
	for i in 4: await process_frame
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	await process_frame
func run():
	if DisplayServer.get_name()=="headless": quit(77); return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(output)
	create_timer(900).timeout.connect(func(): quit(3))
	host=load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	await process_frame
	host.save={"new_slot":true,"bucks":1000,"owned":[],"free_play":false,"time":{"hour":14.5,"frozen":true}}
	var start:=Time.get_ticks_msec()
	await host.begin(false)
	var load_ms:=Time.get_ticks_msec()-start
	host.env.set_hour(14.5)
	host.env.frozen=true
	var rider: Node3D=host.me()
	host.content.start_quest("q_mike_pizza")
	if host.lifestyle.director.panel: host.lifestyle.director.finish()
	if "--review-opening" in OS.get_cmdline_user_args():
		host.cutscenes.start_opening()
		var seen:=-1
		while host.cutscenes.active():
			await process_frame
			if host.cutscenes.line_i!=seen and host.cutscenes.phase=="world":
				seen=host.cutscenes.line_i
				await create_timer(2.7 if seen==0 else 1.0).timeout
				await shot("opening_%02d" % seen)
				host.cutscenes.view.advanced.emit()
		await create_timer(1).timeout
		rider.mode="bike"
		var feel=load("res://player/feel_prefs.gd")
		feel.set_first_person(false)
		for i in 4: await process_frame
		await view_key()
		check(feel.first_person(),"V toggles first person during gameplay")
		await create_timer(.5).timeout  # let the mounted pose and eye anchor settle before the still
		await shot("bike_forward")
		await view_pad()
		check(not feel.first_person(),"D-pad left toggles back to third person")
		await shot("bike_third_person")
		await view_key()
		rider.cam_pitch=.35
		for i in 4: await process_frame
		await shot("bike_down")
		host.lifestyle.actions.start(host.lifestyle.actions.ITEMS[6])
		await create_timer(1).timeout
		check(host.lifestyle.actions.active=="Drink a coffee" and rider.cam.global_position.distance_to(rider.global_position)>2,"coffee uses an outside body camera")
		await shot("action")
		host.lifestyle.actions.stop()
		for i in 4: await process_frame
		check(feel.first_person() and rider.visual.get_meta("first_person_active",false),"ending coffee restores first person")
		feel.set_first_person(false)
		if "--review-only" in OS.get_cmdline_user_args():
			FileAccess.open(output.path_join("review.json"),FileAccess.WRITE).store_string(JSON.stringify(checks))
			quit(0 if checks.all(func(c):return c.okay) else 1)
			return
	rider.mode="bike"
	rider.set_physics_process(false)
	route=ROUTE.duplicate()
	var back:=ROUTE.duplicate()
	back.reverse()
	route.append_array(back.slice(1))
	for i in range(1,route.size()): total+=route[i-1].distance_to(route[i])
	var telemetry:=root.get_node("PerfTelemetry")
	telemetry.on_frame=frame
	telemetry.hitch_ms=50
	for pass_i in 2:
		lap=pass_i
		active=true
		distance=0
		previous=Time.get_ticks_usec()
		while distance<total:
			var left:=distance
			var leg:=1
			while leg<route.size()-1 and left>route[leg-1].distance_to(route[leg]):
				left-=route[leg-1].distance_to(route[leg]); leg+=1
			var at: Vector2=route[leg-1].lerp(route[leg],clampf(left/route[leg-1].distance_to(route[leg]),0,1))
			rider.global_position=host.ground(at,false,true,rider.global_position.y)+Vector3.UP*.08
			rider.velocity=Vector3.ZERO
			var d: Vector2=route[leg]-route[leg-1]
			rider.rotation.y=atan2(-d.x,-d.y)
			rider.speed=12.0
			rider._follow_cam(1.0/60.0)
			await process_frame
			var now:=Time.get_ticks_usec()
			distance+=minf(float(now-previous)/1000000.0,.1)*12
			previous=now
		active=false
		print("B68_LAP ",pass_i," complete")
	var report:={"version":ProjectSettings.get_setting("application/config/version"),"load_ms":load_ms,"device":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"quality":host.env.quality,"checks":checks,"laps":[],"samples":samples}
	for pass_i in 2:
		var frames: Array=samples.filter(func(s):return s.lap==pass_i).map(func(s):return s.ms)
		frames.sort()
		var sum:=0.0
		for ms in frames: sum+=ms
		report.laps.append({"lap":pass_i,"frames":frames.size(),"fps":frames.size()*1000.0/sum,"p95_ms":frames[int(frames.size()*.95)],"p99_ms":frames[int(frames.size()*.99)],"max_ms":frames[-1],"over_50_ms":frames.filter(func(ms):return ms>=50).size(),"over_100_ms":frames.filter(func(ms):return ms>=100).size()})
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report))
	report.erase("samples")
	print("B68_DECK_RESULT ",JSON.stringify(report))
	quit(0)
