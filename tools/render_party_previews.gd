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
var capture_camera: Camera3D
func _initialize(): call_deferred("run")
func frames(count: int):
	for _i in count: await process_frame
func fail(message: String):
	push_error(message)
	quit(1)
func hide_overlays():
	for layer in root.find_children("*","CanvasLayer",true,false): layer.visible = false
	if host.coop.get("_p1_tag") and is_instance_valid(host.coop._p1_tag): host.coop._p1_tag.visible = false
	for member in host.coop.members:
		if member.get("tag") and is_instance_valid(member.tag): member.tag.visible = false
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
		if arg.begins_with("--quality="): quality = arg.trim_prefix("--quality=")
		if arg.begins_with("--settle="): settle_seconds = float(arg.trim_prefix("--settle="))
	if DisplayServer.get_name()=="headless":
		fail("Party previews need a native display and rendered viewport.")
		return
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality(quality)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await frames(2)
	host._offline()
	await frames(3)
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
	for kind in ["race","bumper","shootout"]:
		if only!="" and kind not in only.split(","): continue
		if not party.start_round(kind,"falls",{"arena_camera":"shared","vehicle":"bike","build":"balanced"}):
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
		for rider in host.local_riders():
			rider.set_physics_process(false)
			rider.reset_physics_interpolation()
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
		capture_camera.make_current()
		await frames(3)
		await RenderingServer.frame_post_draw
		var captured: Image = root.get_texture().get_image()
		var path := out.path_join(kind+".png")
		var error := captured.save_png(path)
		if error!=OK:
			fail("Failed to save "+path+": "+error_string(error))
			return
		print("PARTY_PREVIEW ",JSON.stringify({"kind":kind,"path":path,"size":[captured.get_width(),captured.get_height()],"near_ready":ready,"riders":host.local_riders().size(),"single_view":not root.disable_3d and not host.coop._split,"camera":str(root.get_camera_3d().get_path()),"quality":quality}))
		party.stop_round()
		await frames(3)
	print("PARTY_PREVIEWS COMPLETE ",out)
	quit(0)
