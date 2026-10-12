extends SceneTree
# Actual streamed gameplay scenes for Party lobby thumbnails. Run on a native display,
# with an isolated XDG_DATA_HOME; this fixture writes settings only in that scratch profile.
# godot --path game --resolution 1280x720 -s ../tools/render_party_previews.gd -- --out=/tmp/srs-party-previews --quality=High
var host: Node
var world: Node
var party: Node
var out := "/tmp/srs-party-previews"
var quality := "High"
var settle_seconds := 4.0
var only := ""
var include_hud := false
var include_motion := false
var capture_camera: Camera3D
func _initialize(): call_deferred("run")
func frames(count: int):
	for _i in count: await process_frame
func fail(message: String):
	push_error(message)
	quit(1)
func hide_overlays():
	if is_instance_valid(party):
		for label in party.find_children("*","Label3D",true,false): label.visible=false
	for layer in root.find_children("*","CanvasLayer",true,false): layer.visible = false
	if host.coop.get("_p1_tag") and is_instance_valid(host.coop._p1_tag): host.coop._p1_tag.visible = false
	for member in host.coop.members:
		if member.get("tag") and is_instance_valid(member.tag): member.tag.visible = false
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
		if arg=="--hud": include_hud=true
		if arg=="--motion": include_motion=true
		if arg.begins_with("--quality="): quality = arg.trim_prefix("--quality=")
		if arg.begins_with("--settle="): settle_seconds = float(arg.trim_prefix("--settle="))
	if DisplayServer.get_name()=="headless":
		fail("Party previews need a native display and rendered viewport.")
		return
	DirAccess.make_dir_recursive_absolute(out)
	load("res://ui/display_prefs.gd").write("fullscreen",false)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.size=Vector2i(1280,800)
	load("res://world/env.gd").save_quality(quality)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await frames(2)
	host._offline()
	await frames(3)
	# Offline display settings may reapply fullscreen; enforce the capture after boot.
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280,800))
	root.size=Vector2i(1280,800)
	if host.menus.title_ui: host.menus.hide_title()
	world = host.get_node("World")
	root.disable_3d = false
	world.visible = true
	host.env.set_hour(14.5)
	host.env.frozen = true
	host.env.set_render_resolution("1080p")
	host.env.apply(quality)
	# A real second local rider with its normal player model, camera, and loadout.
	host.local_coop().join(77,0)
	await frames(3)
	if host.local_riders().size()!=2:
		fail("Expected two actual local riders for Party previews.")
		return
	party = host.competitive_party()
	host.set_physics_process(false)
	host.coop.set_process(false)
	host.coop.set_physics_process(false)
	party.set_physics_process(false)
	if host.cutscenes: host.cutscenes.set_process(false)
	for rider in host.local_riders(): rider.set_physics_process(false)
	capture_camera = Camera3D.new()
	capture_camera.name = "PartyPreviewCamera"
	capture_camera.far = 3000.0
	capture_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	host.add_child(capture_camera)
	for kind in party.CIRCUIT:
		if only!="" and kind not in only.split(","): continue
		var seats: Array=[]
		for rider in host.local_riders(): seats.append({"type":"human","id":party._id(rider),"vehicle":"bike","build":"balanced"})
		while seats.size()<6: seats.append({"type":"bot","vehicle":"bike","build":"balanced","difficulty":"normal"})
		if not party.start_round(kind,"unity" if kind in ["ctf","soccer","jetpack_race","jetpack_battle","manhunt","crown_chase","bulldog"] else "falls",{"participants":seats,"arena_camera":"shared","vehicle":"bike","build":"balanced"}):
			fail("Cannot start "+kind+": "+party.notice)
			return
		party.state.phase = "playing"
		if kind=="shootout":
			var player_ids: Array = party.state.roster.keys()
			party.state.roster[player_ids[0]].weapon = "foam"
			party.state.roster[player_ids[1]].weapon = "paint"
		party._prepare()
		party.set_physics_process(false)
		party._arena_camera.set_physics_process(false)
		for rider in party._riders().values():
			rider.set_physics_process(false)
			rider.reset_physics_interpolation()
		host.coop.shared=true
		# Remove every co-op render surface so this is one full native viewport.
		host.coop._set_split(false)
		host.coop._split_fx(false)
		root.disable_3d = false
		var riders: Array = host.local_riders()
		if kind=="race":
			var start: Vector3 = party._ground(party.COURSES["falls"].points[0])
			var next: Vector3 = party._ground(party.COURSES["falls"].points[1])
			var forward: Vector3 = (next-start).normalized()
			forward.y = 0.0
			forward = forward.normalized()
			var right := Vector3(-forward.z,0,forward.x)
			for index in 2:
				var at: Vector3 = start-forward*4.0+right*(float(index)-0.5)*1.2
				riders[index].global_position = host.ground(Vector2(at.x,at.z))
				riders[index].rotation.y = atan2(-forward.x,-forward.z)
			var center: Vector3 = (riders[0].global_position+riders[1].global_position)*0.5
			capture_camera.fov = 60.0
			capture_camera.global_position = center-forward*8.0+Vector3.UP*4.0
			capture_camera.look_at(center+forward*6.0+Vector3.UP*1.0)
		elif kind in ["ctf","soccer"]:
			var module=party._game_module()
			var center: Vector3=host.ground(Vector2(-950,-455))
			var all_riders: Dictionary=party._riders()
			var index:=0
			for id in all_riders:
				var rider: Node=all_riders[id]
				var side: float=-1.0 if int(party.state.roster[id].team)==0 else 1.0
				rider.global_position=host.ground(Vector2(center.x+side*(3+floorf(index/2.0)*4),center.z+(index%3-1)*3))
				rider.rotation.y=-PI/2 if side<0 else PI/2
				index+=1
			if kind=="ctf":
				var own_id: String=party._id(host.me())
				host.me().global_position=module._base(1)
				module.tick(0.01,all_riders)
				host.me().global_position=center+Vector3(4,0,-1)
				module.tick(0.01,all_riders)
				module.sync_visuals()
				print("PARTY_PREVIEW_FLAG carrier=",party.state.team_game.flags[1].carrier," expected=",own_id)
			else:
				host.me().global_position=center+Vector3(-1,0,0)
				host.me().rotation.y=-PI/2
				module.action(party._id(host.me()),"use")
				module.tick(0.06,all_riders)
			capture_camera.fov=56
			capture_camera.global_position=center+Vector3(-10,19,31)
			capture_camera.look_at(center+Vector3(0,1,0))
		elif kind in ["manhunt","crown_chase","bulldog"]:
			var module=party._game_module()
			var center: Vector3=party._ground(module.CENTER)
			var all_riders: Array=party._riders().values()
			party.state.playground.headstart=0.0
			party.state.elapsed=8.0
			party._prepare()
			for index in all_riders.size():
				var rider: Node=all_riders[index]
				var offset:=Vector2(-9+index*3.6,(-2.5 if index%2==0 else 2.5))
				if kind=="bulldog": offset=Vector2(-14+index*5.3,(-10.0 if index%2==0 else 10.0))
				rider.global_position=party._ground(module.CENTER+offset)-Vector3.UP*1.2
				rider.rotation.y=-PI/2 if index%2==0 else PI/2
				rider.speed=4.0
				rider.throttle=1.0
				rider._animate(.1)
				if rider.rider_anim:
					rider.rider_anim.play("motion/run")
					rider.rider_anim.advance(.2+index*.1)
			if kind=="manhunt": module._tag(party._id(all_riders[3]))
			if kind=="crown_chase":
				party.state.playground.holder=party._id(all_riders[2])
				all_riders[2].global_position=center+Vector3(0,-1.2,-1)
				host.me().global_position=center+Vector3(-2,-1.0,1.8)
				host.me().rotation.y=atan2(-2.0,2.8)
				module.action(party._id(host.me()),"use")
				host.me()._dive_t=.275
				host.me()._post_visual(0.0)
			if kind=="bulldog": module._wave_tick(.01,party._riders())
			module.sync_visuals()
			capture_camera.fov=56
			capture_camera.global_position=center+(Vector3(21,23,26) if kind=="bulldog" else Vector3(8,6.5,12) if kind=="crown_chase" else Vector3(10,9,14))
			capture_camera.look_at(center+Vector3(0,.6,0))
		elif kind in ["jetpack_race","jetpack_battle"]:
			var center: Vector3=party._ground(Vector2(-950,-455))
			var all_riders: Array=party._riders().values()
			for index in all_riders.size():
				var rider: Node=all_riders[index]
				rider.global_position=center+Vector3((index%3-1)*4,12+floorf(index/3.0)*3,7+floorf(index/3.0)*4)
				rider.rotation.y=PI
				if "jet_fire" in rider: rider.jet_fire=1.0
				if rider.has_method("_animate"): rider._animate(0.0)
			if kind=="jetpack_battle":
				party._shot(all_riders[0].global_position+Vector3.UP,Vector3(0,0,1),"foam")
				party._shot(all_riders[1].global_position+Vector3.UP,Vector3(-1,0,0),"paint")
			capture_camera.fov=62
			capture_camera.global_position=center+Vector3(0,19,28)
			capture_camera.look_at(center+Vector3(0,13,3 if kind=="jetpack_race" else 7))
		else:
			# Frame actual players at the heart of the arena instead of fitting the whole map.
			var center: Vector3 = party.TOWER if kind=="bumper" else party._ground(party.SHOOTOUT_CENTER)
			for index in 2:
				var offset := Vector3(-2.0 if index==0 else 2.0,0,0)
				var at: Vector3 = center+offset
				riders[index].global_position = at if kind=="bumper" else host.ground(Vector2(at.x,at.z))
				var target: Vector3 = center-offset
				var direction: Vector3 = target-riders[index].global_position
				riders[index].rotation.y = atan2(-direction.x,-direction.z)
			capture_camera.fov = 52.0
			capture_camera.global_position = center+(Vector3(14,12,18) if kind=="bumper" else Vector3(10,7,14))
			capture_camera.look_at(center+Vector3.UP)
		for rider in riders: rider.reset_physics_interpolation()
		# Small station text cannot be read in a lobby thumbnail; retain the actual station models.
		if is_instance_valid(party._world):
			for label in party._world.find_children("*","Label3D",true,false): label.visible = false
		capture_camera.make_current()
		capture_camera.reset_physics_interpolation()
		host.me().cam.global_transform = capture_camera.global_transform
		host.me().cam_xf = capture_camera.global_transform
		hide_overlays()
		var begin := Time.get_ticks_msec()
		var ready := false
		while Time.get_ticks_msec()-begin<45000:
			await frames(2)
			var position: Vector3 = host.me().global_position
			ready = world.ring_progress(Vector2(position.x,position.z),100.0,true)>=0.999
			if ready and Time.get_ticks_msec()-begin>=settle_seconds*1000.0: break
		hide_overlays()
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(1280,800)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280,800))
		capture_camera.make_current()
		await frames(5)
		await RenderingServer.frame_post_draw
		var captured: Image = root.get_texture().get_image()
		var path := out.path_join(kind+".png")
		var error := captured.save_png(path)
		if error!=OK:
			fail("Failed to save "+path+": "+error_string(error))
			return
		if include_hud:
			party._hud.visible=true
			party._hud_text()
			await frames(5)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(kind+"_hud.png"))
			party._finish()
			party.state.next_in=120.0
			party._show_result_controls()
			await frames(5)
			party._hud_text()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(kind+"_results.png"))
		print("PARTY_PREVIEW ",JSON.stringify({"kind":kind,"path":path,"size":[captured.get_width(),captured.get_height()],"near_ready":ready,"riders":party.state.roster.size(),"humans":host.local_riders().size(),"cpus":party._bots.actors.size(),"single_view":not root.disable_3d and not host.coop._split,"camera":str(root.get_camera_3d().get_path()),"quality":quality}))
		if include_motion and kind=="crown_chase": await capture_motion()
		party.stop_round()
		await frames(3)
	print("PARTY_PREVIEWS COMPLETE ",out)
	quit(0)

func capture_motion():
	for label in party.find_children("Participant_*","Label3D",true,false): label.visible=true
	var rider: Node3D=host.me()
	var center: Vector3=party._ground(Vector2(-950,-455))-Vector3.UP*1.2
	rider.global_position=center+Vector3(0,0,2)
	rider.rotation.y=.2
	rider.speed=0.0
	rider._dive_t=0.0
	rider.visual.rotation=Vector3.ZERO
	rider._animate(0.0)
	capture_camera.global_position=rider.global_position+Vector3(4,2.8,5)
	capture_camera.look_at(rider.global_position+Vector3.UP*.8)
	capture_camera.make_current()
	party.apply_effect(party._id(rider),"bonk",Vector3.ZERO,Vector2.RIGHT*5,"")
	var pose: Node=rider.get_node("PartyBonkPose")
	pose.set_process(false)
	var last:=0.0
	for instant in [.12,.45,1.35,1.899]:
		pose._process(instant-last)
		last=instant
		await frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("motion_bonk_"+str(instant)+".png"))
	pose.finish()
	rider.knock_t=0.0
	rider._animate(0.0)
	party.apply_effect(party._id(rider),"dive",Vector3.ZERO,Vector2(0,-10),"")
	rider._dive_t=.275
	rider._post_visual(0.0)
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("motion_dive.png"))
	print("PARTY_MOTION_NATIVE full_knock_duration=1.9 screenshots=5 size=",root.size)
