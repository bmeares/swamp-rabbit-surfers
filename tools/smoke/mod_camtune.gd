extends RefCounted
# b40 CAMTUNE (docs/CHECKPOINT-b40-camtune.md): the calmer stick / camera numbers, the Camera sensitivity setting, the
# canopy cam (no dip, no duck, normal height under a crown, the shader clearance switched on) and the tutorial coming up
# on a new story slot even when this device finished it before. The full new-game tutorial run is tools/check_b40_tutorial.gd.

func run(s) -> void:
	var host: Node = s.host
	await _resolution(s,host)
	var PL = load("res://player/player.gd")
	var FEEL = load("res://player/feel_prefs.gd")
	var roll_deg: float = PL.CAM_ROLL * float(PL.LEAN_MAX.bike)
	s.check(PL.CAMTUNE_ON and roll_deg <= 1.0 and PL.FOV_KICK <= 4.0 and float(PL.LEAN_MAX.bike) <= 12.0,
		"calm camera: roll %.2f deg at full bike lean, FOV kick %.1f deg, bike lean %.0f deg" % [roll_deg, PL.FOV_KICK, PL.LEAN_MAX.bike])
	s.check(absf(PL.stick_curve(1.0) - 1.0) < 0.001 and PL.stick_curve(0.5) < 0.32 and PL.stick_curve(-0.5) > -0.32 and PL.stick_curve(0.0) == 0.0,
		"stick curve: full tilt 1, half tilt %.2f (keys unchanged)" % PL.stick_curve(0.5))
	s.check(absf(PL.steer_speed_k(2.0) - 1.0) < 0.001 and absf(PL.steer_speed_k(18.0) - PL.STEER_AT_SPEED) < 0.001,
		"wheels steer x%.2f at speed, x1 when slow" % PL.steer_speed_k(18.0))
	s.check(absf(FEEL.camera_sensitivity() - FEEL.CAM_SENS_DEFAULT) < 0.001, "camera sensitivity defaults to %.2f" % FEEL.CAM_SENS_DEFAULT)
	var fps: Node3D=host.me()
	var original_yaw: float=fps.rotation.y
	var original_mode: String=fps.mode
	var original_speed: float=fps.speed
	fps.mode="walk"
	fps.speed=0.0
	FEEL.set_first_person(true)
	fps._mouse_look=Vector2(20,0)
	fps._follow_cam(1.0/60.0)
	s.check(not is_equal_approx(fps.rotation.y,original_yaw) and is_zero_approx(fps.cam_yaw),"First-person mouse look turns the stationary rider")
	FEEL.set_first_person(false)
	fps.rotation.y=original_yaw
	fps.mode=original_mode
	fps.speed=original_speed
	fps._follow_cam(1.0/60.0)
	var v: Control = host.menus._settings(false)
	var sl := v.find_child("CameraSensitivity", true, false)
	s.check(sl is HSlider and absf(sl.value - FEEL.camera_sensitivity()) < 0.001, "Settings: a Camera sensitivity slider")
	v.free()
	var sh: String = FileAccess.get_file_as_string("res://world/canopy.gdshader")
	s.check(sh.contains("clear_on") and not sh.contains("discard;"), "canopy shader: camera clearance, still opaque (no discard)")
	# under a crown: the follow cam keeps its height and pitch (no dip / duck)
	var p: Node3D = host.me()
	var w: Node = s.w
	var tree := -1
	if w and w.has_method("trees_near"):
		var near: PackedInt32Array = w.trees_near(Vector2(p.global_position.x, p.global_position.z), 200.0)
		for i in near:
			var sp: String = w.tree_species[i] if i < w.tree_species.size() else ""
			if sp.ends_with("_mature") and not sp.begins_with("loblolly"):
				tree = i
				break
	if tree < 0:
		s.note("no mature broadleaf tree within 200 m of the rider: canopy cam step skipped")
	else:
		var tp: Vector2 = w.tree_spots[tree]
		var at: Vector3 = host.ground(tp + Vector2(1.2, 0.0))
		p.global_position = at + Vector3.UP * 0.05
		p.velocity = Vector3.ZERO
		p._cam_fresh = true
		await s.frames(30)
		var dy: float = p.cam_xf.origin.y - p.global_position.y
		var CAN = load("res://world/canopy.gd")
		var mat_on := true
		for m in CAN.mats.values(): mat_on = mat_on and float(m.get_shader_parameter("clear_on")) == 1.0
		s.check(p._canopy_dip == 0.0 and p._canopy_duck == 0.0 and (p._canopy_cap < 0.0 or p._canopy_cap >= float(p.CAM_DIST.get(p.mode, 4.5)) * (1.0 - p.CANOPY_PULL) - 0.01),
			"under a %s: no dip, no duck, arm %.1f m, lens %.1f m up" % [w.tree_species[tree], p._cam_arm, dy])
		s.check(CAN.mats.is_empty() or mat_on, "canopy clearance on for the follow cam (%d materials)" % CAN.mats.size())
	# the tutorial: a new story slot gets it even when this device finished it once (b39 skipped it then)
	var ob = host.lifestyle.guide.onboarding
	var old_stage: String = ob.stage
	s.write_json(ob.DEVICE_FILE, {"tutorial": "done"})
	s.fresh_story_save()
	host.save.erase("first_steps")
	s.c.start_quest("q_mike_pizza")
	ob.auto_check = false
	ob.stage = ""
	ob.fresh = true
	for i in 3: ob.tick(0.5)
	s.check(ob.stage == "tips", "tutorial: a new story slot starts the four tips even after an earlier device run (%s)" % ob.stage)
	var prior_party: bool=host.party_session
	var prior_index: int=ob.index
	ob.panel.show()
	host.party_session=true
	ob.tick(2.0)
	s.check(not ob.panel.visible and not ob.wanted() and ob.stage=="tips" and ob.index==prior_index and not host.save.has("first_steps"),"Party hides tutorial cards and freezes Story tutorial progress without marking it skipped")
	s.check(not load("res://ui/info_cards.gd").free_exploration(host),"Party session suppresses exploration cards between rounds too")
	host.party_session=prior_party
	var competition: Node=host.competitive_party()
	var old_round: Dictionary=competition.state
	competition.state={"phase":"playing"}
	ob.panel.show();ob.tick(2.0)
	s.check(not ob.panel.visible and not ob.wanted(),"embedded Party rounds also suppress tutorial cards")
	competition.state=old_round
	ob.stage = "done" if old_stage == "" else old_stage
	ob.panel.hide()
	ob.auto_check = true
	DirAccess.remove_absolute(ob.DEVICE_FILE)

func _resolution(s,host: Node):
	var holder:=Control.new();holder.scale=Vector2(1.5,1.5);host.add_child(holder)
	var box:=SubViewportContainer.new();box.stretch=true;holder.add_child(box)
	var port:=SubViewport.new();port.render_target_update_mode=SubViewport.UPDATE_DISABLED;box.add_child(port)
	var rect:=Rect2(0,0,400,200)
	preload("res://ui/viewport_pixels.gd").fit(box,rect)
	await s.frames(2)
	var physical: Transform2D=s.root.get_final_transform()*holder.get_global_transform_with_canvas()
	var expected: Vector2=(physical*rect.end).round()-(physical*rect.position).round()
	s.check((Vector2(port.size)-expected).abs().x<=1 and (Vector2(port.size)-expected).abs().y<=1,"split/replay viewport uses actual displayed pixels through canvas/UI scaling")
	holder.free()
	var viewport: Viewport=host.get_viewport()
	var prior_scale:=viewport.scaling_3d_scale
	var prior_mode:=viewport.scaling_3d_mode
	var prior_choice: String=host.env.render_resolution
	host.env.render_resolution="Auto";viewport.scaling_3d_scale=.7
	var cinematic: Node=load("res://ui/cutscene_player.gd").new();host.add_child(cinematic)
	host.env._sync_cinematic_resolution()
	s.check(is_equal_approx(viewport.scaling_3d_scale,1.0),"Auto cinematics restore native 3D resolution after a lowered gameplay scale")
	cinematic.free();host.env._sync_cinematic_resolution()
	s.check(is_equal_approx(viewport.scaling_3d_scale,.7),"cinematic exit restores the prior gameplay resolution")
	viewport.scaling_3d_scale=prior_scale;viewport.scaling_3d_mode=prior_mode;host.env.render_resolution=prior_choice
