extends RefCounted
const DIFF = preload("res://content/difficulty.gd")
const PLAYER = preload("res://player/player.gd")
const KIT = preload("res://content/char_kit.gd")

func run(s):
	var main = s.host
	var c = s.c
	var p = main.me()
	s.fresh_story_save()
	var wx = s.root.get_node("Weather")
	var cs = main._ensure_cutscenes()
	var old_hour: float = main.env.hour
	var old_frozen: bool = main.env.frozen
	wx.force("thunderstorm")
	main.env.set_hour(22.0)
	main.env.frozen = false
	c.st().quests["q_knox_district"] = {"step": 0}
	wx._process_body(0.2)  # the weather takes about twelve steps a second
	s.check(main.env.hour == 14.0 and main.env.frozen and wx.state == "clear" and wx.wetness == 0.0 and not wx.rain_fx.emitting and s.root.get_node("Audio").rain == 0.0, "Final mission immediately clears storms and holds daytime")
	c.st().quests.erase("q_knox_district")
	cs.playing = "post:q_knox_district"
	wx._process_body(0.2)  # the weather takes about twelve steps a second
	s.check(main.env.hour == 14.0 and wx.state == "clear", "Final conversation keeps sunny daylight after mission removal")
	cs.playing = "finale"
	wx._process_body(0.2)  # the weather takes about twelve steps a second
	s.check(main.env.hour == 14.0 and wx.state == "clear", "Finale keeps sunny daylight")
	cs._tour_kids({"kids": 4, "look": [p.global_position.x, p.global_position.z]})
	s.check(is_instance_valid(cs._kids_audio) and cs._kids_audio.stream != null and cs._kids_audio.bus == "Ambience", "Splashpad children have their own giggling audio")
	cs._clear_kids()
	s.check(cs._kids_audio == null, "Splashpad audio stops with the scene")
	cs.playing = ""
	wx._process_body(0.2)  # the weather takes about twelve steps a second
	s.check(main.env.hour == 22.0 and not main.env.frozen and wx.forced == "thunderstorm", "Normal clock and weather resume after the finale")
	main.env.set_hour(old_hour)
	main.env.frozen = old_frozen
	wx.force(null)
	s.check(s.root.get_node("Events").BEDS.is_empty(), "Markets and festivals have no ambient crowd audio beds")
	var rain_bus := AudioServer.get_bus_index("Rain")
	s.check(rain_bus >= 0 and AudioServer.get_bus_effect(rain_bus, 0).cutoff_hz == 2200.0 and AudioServer.get_bus_volume_db(rain_bus) <= -5.0, "Rain audio is quieter and filters scratchy high frequencies")
	var audio = s.root.get_node("Audio")
	audio.loop_db.tire_asphalt = -12.0
	audio._loops(0.1)
	s.check(audio.loops.tire_asphalt.playing, "Ground tire regression starts actual playback")
	audio._stop_ground_rider_loops()
	s.check(not audio.loops.tire_asphalt.playing and audio.loop_w.tire_asphalt == 0.0, "Ground contact loss stops tire playback immediately")
	audio.target.crowd_stadium = 1.0
	audio._fade_beds(0.01)
	s.check(not audio.target.has("crowd_stadium"), "Ambient stadium crowd cannot start through the bed mixer")
	var kept_save: Dictionary = main.save.duplicate(true)
	main.save={"new_slot":true,"free_play":true}
	s.check(not main.should_play_opening(), "A new Free Play slot skips the opening scene")
	main.save.free_play=false
	s.check(main.should_play_opening(), "A new Story slot retains its opening scene")
	main.save=kept_save
	var was_party: bool=main.party_session
	var home: Node=main.get_node_or_null("Home")
	var explorer: Node=s.root.get_node("Interact").get("explore")
	var home_save: Dictionary=main.save.duplicate(true)
	var home_econ: Dictionary=main.econ.duplicate(true)
	main.party_session=true
	if home: home._slow_tick()
	s.check(home!=null and main.save==home_save and main.econ==home_econ and not home._quiet(), "Party preparation never grants cottage keys, changes home data or schedules housing prompts")
	explorer.main=main;explorer.toast.show();explorer._process(0);explorer.show_toast("Your cottage","Housing prompt","Suppressed during Party")
	s.check(not explorer.toast.visible, "Party clears existing exploration toasts and rejects new housing overlays")
	main.party_session=was_party
	var lobby: Control=main.competitive_party().open_menu()
	s.check(lobby.find_child("InviteOnline",true,false)!=null and lobby.find_child("LobbyColumns",true,false)!=null and lobby.find_child("StartParty",true,false)!=null and lobby.find_child("CircuitFormat",true,false).item_count==3 and lobby.find_child("CircuitFormat",true,false).get_item_text(0).begins_with("Party Games") and lobby.find_child("CircuitFormat",true,false).get_item_text(1).begins_with("Greenville Cup") and lobby.find_child("CircuitFormat",true,false).get_item_text(2).begins_with("Practice") and lobby.find_child("CupSeason",true,false)==null, "Party lobby exposes online invitations, roster and start together")
	main.competitive_party()._close_menu()
	var party_sound = preload("res://party/audio.gd")
	var ben_audio: Dictionary=s.raw("res://assets/v3/audio/missions/manifest.json")
	s.check(ResourceLoader.exists(party_sound.PARTY_TRACK) and party_sound.PARTY_TRACK.ends_with("gymnopedie.ogg") and ResourceLoader.exists(party_sound.BEN_TRACK) and party_sound.BEN_TRACK.ends_with("liebestraume.ogg") and is_zero_approx(party_sound.PARTY_TRACK_DB) and absf(float(ben_audio.gymnopedie.measured_integrated_lufs)+18.0)<.3 and absf(float(ben_audio.liebestraume.measured_integrated_lufs)+18.0)<.3, "Party plays both normalized Ben Lord recordings at unity gain")
	s.check(party_sound.BEN_TRACKS.size()==2 and party_sound.BEN_TRACKS.all(func(path): return ResourceLoader.exists(path) and str(path).get_file() in ["liebestraume.ogg","gymnopedie.ogg"]), "Every Party round selects supplied Ben Lord recordings")
	s.check(not main.env.world_env.camera_attributes.dof_blur_far_enabled and not main.env.world_env.camera_attributes.dof_blur_near_enabled, "World lettering stays in focus against both buildings and sky")
	var rolling = preload("res://player/rolling.gd")
	var coast: float = rolling.step(10,0,14,22,Vector3.UP,Vector3.FORWARD,1.0/60)
	s.check(coast > 9.9 and coast < 10 and rolling.step(10,-1,14,22,Vector3.UP,Vector3.FORWARD,1.0/60) < 9.5, "Wheels preserve released momentum while pull-back input brakes decisively")
	var music_muted := AudioServer.is_bus_mute(AudioServer.get_bus_index("Music"))
	s.root.get_tree().paused = true
	audio._menu_audio(main)
	s.check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Rain")) and AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("UI")) and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) == music_muted, "Pause silences every gameplay bus and keeps the music and the menu's own clicks")
	s.root.get_tree().paused = false
	main.menus.title_ui = Control.new()
	audio._menu_audio(main)
	s.check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambience")), "Main menu silences lingering rain and ambience")
	main.menus.title_ui.free()
	main.menus.title_ui = null
	audio._menu_audio(main)
	s.check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Rain")), "Gameplay sound returns after closing menus")
	# Spatial focus must skip same-row controls when Down is pressed.
	var box := Control.new()
	s.root.add_child(box)
	var controls: Array[Control] = []
	for at in [Vector2(0, 0), Vector2(110, 0), Vector2(0, 60), Vector2(110, 60)]:
		var button := Button.new()
		box.add_child(button)
		button.position = at
		button.size = Vector2(90, 40)
		controls.append(button)
	s.check(ControllerUI._directional_neighbor(controls[0], controls, Vector2.DOWN) == controls[2] and ControllerUI._directional_neighbor(controls[0], controls, Vector2.RIGHT) == controls[1], "Down moves to the next row; Right moves across")
	var token_root := Node3D.new()
	s.root.add_child(token_root)
	var token := preload("res://explore/glint.gd").ear_mesh(token_root)
	s.check(token.get_node_or_null("RabbitHead") != null and token.find_children("RabbitEar*", "MeshInstance3D", false, false).size() == 2, "Collectible and shop token has a rabbit head and two ears")
	box.queue_free()
	token_root.queue_free()
	var look := PLAYER.normalize({"hair": "crop", "face": "oval"})
	var body := PLAYER.wardrobe_rider(look)
	var face: MeshInstance3D = body.find_child("face_oval", true, false)
	var hair: MeshInstance3D = body.find_child("hair_crop", true, false)
	s.check(face != null and face.visible and face.mesh.has_meta("preserved_head_detail") and hair.mesh.has_meta("preserved_head_detail"), "Face and crop hair retain authored polygons at gameplay distance")
	body.free()
	var npc = c.npc_body(c.npc("steve_eager"))
	var ap: AnimationPlayer = npc.get_meta("anim")
	var wave := ap.get_animation("wave")
	var wrists := 0
	var stable := true
	for track in wave.get_track_count():
		if wave.track_get_type(track) == Animation.TYPE_ROTATION_3D and str(wave.track_get_path(track)).contains(":hand."):
			wrists += 1
			for key in wave.track_get_key_count(track):
				stable = stable and (wave.track_get_key_value(track, key) as Quaternion).is_equal_approx(Quaternion.IDENTITY)
	s.check(wrists == 2 and stable, "Waving wrists follow their forearms without twisting")
	npc.free()
	var data = s.raw("res://explore/secrets.json")
	var counts := []
	for level in 3:
		DIFF.set_level(main, level)
		counts.append(data.ears.filter(func(e): return DIFF.pickup_available(main, e)).size() + data.caches.filter(func(e): return DIFF.pickup_available(main, e)).size())
	s.check(counts[0] > counts[1] and counts[1] > counts[2], "Easy has the most world pickups; Medium has more than Hard")
	for row in data.ears + data.caches:
		if not row.has("max_difficulty"): continue
		var at := Vector2(row.pos[0], row.pos[2])
		if s.w._wet_at(at) or not s.w._poly_at(at).is_empty():
			print("PICKUP_SUGGEST ", row.id, " ", main._travel_open_xz(at))
		s.check(not s.w._wet_at(at) and s.w._poly_at(at).is_empty(), "Bonus pickup is dry and outside buildings: " + row.id)
	var hard_yard: Vector2 = Vector2(573, -1357) + Vector2(-30, -13)   # b93: moved onto level ground in McPherson Park
	var yard_clear := true
	for x in [-8.0, 0.0, 8.0]:
		for z in [-8.0, 0.0, 8.0]:
			var point := hard_yard + Vector2(x, z)
			yard_clear = yard_clear and main.FOCUS.contains(point) and not s.w._wet_at(point) and s.w._poly_at(point).is_empty()
	s.check(yard_clear and DIFF.places().daycare_morrah.xz == [573.0, -1357.0], "Tina's Hard daycare yard sits on dry open lawn safely inside the city")
	var hop := {"activity": "hop", "course": [[0, 2, 0], [10, 4, 8]], "collect": [[10, 4, 8]]}
	var gaps := []
	for level in 3:
		DIFF.set_level(main, level)
		var scaled = main.world_missions.tiered(hop)
		gaps.append(Vector2(scaled.course[1][0], scaled.course[1][2]).length())
		s.check(scaled.collect[0] == scaled.course[1], "Pennant moves with its platform on " + DIFF.name(level))
	s.check(gaps[0] > Vector2(10, 8).length() and gaps[0] < gaps[1] and gaps[1] < gaps[2] and hop.course[1] == [10, 4, 8], "Platform gaps grow by difficulty without changing source courses")
	for id in ["main_bridge_eugenia_stairs", "main_bridge_falls_tower_stairs"]:
		var report: Dictionary = s.w.get_children().filter(func(n): return n is FallsDistrict)[0].tier_report.get(id, {})
		print("BRIDGE_STAIR_REPORT ", id, " ", report)
		s.check(not report.is_empty() and report.steps > 0 and report.max_riser <= 0.181, "Bridge stairs have walkable risers: " + id)
		if not report.is_empty():
			var bottom := Vector2(report.bottom[0], report.bottom[2])
			s.check(not s.w._wet_at(bottom) and s.w._poly_at(bottom).is_empty(), "Bridge stairs land on dry open ground: " + id)
	var stair_scene = s.w.get_children().filter(func(n): return n is FallsDistrict)[0]
	var tread_mesh: MeshInstance3D = stair_scene.get_node("Main_Street_bridge_stair_treads")
	var arrays := tread_mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var matches := true
	for index in range(0, vertices.size(), 6):
		# Each quad's centre: collision and ground profile stay within one riser.
		var center := Vector3.ZERO
		for j in 6: center += vertices[index + j] / 6.0
		var ground: float = s.w._falls_bench_y(Vector2(center.x, center.z))
		var query := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.3, center - Vector3.UP * 0.3)
		query.collision_mask = 1
		var hit := tread_mesh.get_world_3d().direct_space_state.intersect_ray(query)
		var ok := is_finite(ground) and absf(ground - center.y) <= 0.181 and (not is_equal_approx(vertices[index].y, vertices[index+1].y) or not hit.is_empty())
		if not ok: print("STAIR_MISMATCH ", index, " center=", center, " ground=", ground, " hit=", hit.get("position"))
		matches = matches and ok
	s.check(matches, "Both bridge stairways have matching tread collision and ground profiles")
	DIFF.set_level(main, 0)
	var spec := {"activity": "timed_route", "time_limit": 1.0, "checkpoints": []}
	s.check(is_inf(main.world_missions.tiered(spec).time_limit), "Easy timed routes have no deadline")
	main.cutscenes.mark("meet:q_mike_pizza")   # Mike has said hello at his oven: a restart beside him would play that scene first (content/first_ride.gd)
	c.start_quest("q_mike_pizza")
	s.clear_ui()
	p.mode = "bike"
	p.global_position.y += 3.0
	p.ground_for_conversation()
	s.check(absf(p.global_position.y - main.ground(Vector2(p.global_position.x, p.global_position.z), false, true, p.global_position.y).y) < 0.01 and p.visual.position.y == 0, "Conversation grounds a bike rider and clears visual offsets")
	c.st().quests.q_mike_pizza.n = 1.0
	c._mission_hit(1.0)
	s.check(not c._mission_resetting and c.st().quests.q_mike_pizza.n == 1.0, "Easy car hits keep mission progress")
	for level in [1, 2]:
		DIFF.set_level(main, level)
		c.st().quests.q_mike_pizza.step = 1
		c.st().quests.q_mike_pizza.n = 1.0
		p.parked = false
		p.knock(Vector2(1, 0))
		s.check(c._mission_resetting and c.st().quests.q_mike_pizza.step == 1, "Car hit waits for the fall before resetting on " + DIFF.name(level))
		main.menus.open_pause()
		s.check(not s.root.get_tree().paused and main.menus.pause_ui == null, "Pause cannot freeze a covered mission restart")
		var covered_parked := [true]
		var reset_done: bool=await s.until(func():
			if c._mission_resetting and c.st().quests.q_mike_pizza.step == 0: covered_parked[0] = covered_parked[0] and p.parked
			return not c._mission_resetting, 30.0)
		s.check(covered_parked[0], "Panel cleanup keeps the rider parked while retry collision loads")
		var giver = c.npcs.get("main_st_mike")
		s.check(reset_done and c.st().quests.q_mike_pizza.step == 0 and giver and Vector2(p.global_position.x - giver.global_position.x, p.global_position.z - giver.global_position.z).length() < 12, "Car hit restarts at the mission NPC on " + DIFF.name(level))
		s.check(not p.parked and c.find_children("Cutscene", "CanvasLayer", false, false).is_empty(), "Completed retry removes its fade and returns control")
		# The first retry may still be loading its destination after 20 seconds.
		# Wait for the whole retry and resume play before forcing another timer.
		await s.until(func(): return not p.parked and not ControllerUI.blocks_gameplay(), 2.0)
		c.st().quests.q_mike_pizza.elapsed = DIFF.mission_seconds(main, c.data.quests.q_mike_pizza) + 1
		c._mission_clock(p, 0.1)
		await s.until(func(): return not c._mission_resetting, 20.0)
		s.check(not c._mission_resetting and c.st().quests.q_mike_pizza.elapsed < 10, "Expired mission restarts on " + DIFF.name(level))
	s.fresh_story_save()
